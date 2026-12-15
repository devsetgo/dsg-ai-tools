#!/usr/bin/env python3
"""Token use and API-equivalent cost from Claude Code's local session logs.

Reads <config>/projects/**/*.jsonl (the main sessions and their
subagents/ transcripts), counts each API response once, prices it with
../references/prices.json, and prints a markdown report. Standard library
only; reads local files and sends nothing anywhere.

Attribution:
  - project: the session's working directory (cwd).
  - forked skill: a sub-agent whose first prompt starts "Base directory
    for this skill: .../skills/<name>" (skills with context: fork).
  - sub-agent: any other sub-agent, labeled from its .meta.json.
  - main: the session itself, including inline skills, which share its
    context; those are only counted (invocations), not costed.
Claude Code's own per-session total (its cost-state records) is shown
beside the estimate as a cross-check.
"""
import argparse
import collections
import datetime as dt
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PRICES_PATH = os.path.join(HERE, "..", "references", "prices.json")
SKILL_BASE = re.compile(r"Base directory for this skill:\s*(\S+)")
KINDS = ("input", "cache_write_5m", "cache_write_1h", "cache_read", "output")


def config_dir():
    return os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")


def parse_since(args):
    if args.since:
        return dt.datetime.fromisoformat(args.since).replace(tzinfo=dt.timezone.utc)
    return dt.datetime.now(dt.timezone.utc) - dt.timedelta(days=args.days)


def parse_ts(value):
    try:
        return dt.datetime.fromisoformat(value.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return None


def skill_label(path):
    """'.../plugins/cache/<market>/<plugin>/<ver>/skills/<name>' -> 'plugin:name'."""
    parts = path.rstrip("/").split("/")
    name = parts[-1]
    if "cache" in parts and "plugins" in parts:
        i = parts.index("cache")
        if len(parts) > i + 2:
            return f"{parts[i + 2]}:{name}"
    return name


def tokens(usage):
    cc = usage.get("cache_creation") or {}
    w1h = cc.get("ephemeral_1h_input_tokens")
    w5m = cc.get("ephemeral_5m_input_tokens")
    total_w = usage.get("cache_creation_input_tokens") or 0
    if w1h is None and w5m is None:  # older logs: no TTL split, assume 5m
        w5m, w1h = total_w, 0
    return {
        "input": usage.get("input_tokens") or 0,
        "cache_write_5m": w5m or 0,
        "cache_write_1h": w1h or 0,
        "cache_read": usage.get("cache_read_input_tokens") or 0,
        "output": usage.get("output_tokens") or 0,
    }


def price(model, usage, tok, prices):
    """API-equivalent USD for one response, split by token type, or None
    for an unknown model."""
    p = prices["models"].get(model)
    if p is None:
        return None
    rates = dict(p)
    prompt = tok["input"] + tok["cache_write_5m"] + tok["cache_write_1h"] + tok["cache_read"]
    if "over_100k" in p and prompt > 100_000:
        rates.update(p["over_100k"])
    if usage.get("speed") == "fast" and "fast" in p:
        f = p["fast"]
        rates.update(
            input=f["input"],
            output=f["output"],
            cache_write_5m=f["input"] * 1.25,
            cache_write_1h=f["input"] * 2.0,
            cache_read=f["input"] * f["cache_read_multiplier"],
        )
    geo = prices["geo_us_multiplier"] if usage.get("inference_geo") == "us" else 1.0
    usd = {k: tok[k] * rates[k] / 1_000_000 * geo for k in KINDS}
    searches = (usage.get("server_tool_use") or {}).get("web_search_requests") or 0
    if searches:
        usd["web_search"] = searches * prices["web_search_per_1000"] / 1000
    return usd


class Bucket:
    __slots__ = ("cost", "kind_cost", "calls", "tok", "runs")

    def __init__(self):
        self.cost = 0.0
        self.kind_cost = collections.Counter()
        self.calls = 0
        self.tok = collections.Counter()
        self.runs = set()

    def add(self, cost, tok, run=None):
        self.cost += sum(cost.values())
        self.kind_cost.update(cost)
        self.calls += 1
        self.tok.update(tok)
        if run:
            self.runs.add(run)


def first_prompt(path):
    with open(path, errors="replace") as fh:
        for line in fh:
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if d.get("type") != "user":
                continue
            c = (d.get("message") or {}).get("content")
            if isinstance(c, list):
                c = " ".join(x.get("text", "") for x in c if isinstance(x, dict))
            return c if isinstance(c, str) else ""
    return ""


def classify(path):
    """('main'|'skill'|'agent', label) for a transcript file."""
    if os.sep + "subagents" + os.sep not in path:
        return "main", None
    m = SKILL_BASE.search(first_prompt(path)[:2000])
    if m:
        return "skill", skill_label(m.group(1))
    meta = path[: -len(".jsonl")] + ".meta.json"
    label = "sub-agent"
    try:
        with open(meta) as fh:
            info = json.load(fh)
        label = info.get("description") or info.get("agentType") or label
    except (OSError, ValueError):
        pass
    return "agent", label


def collect(args, prices):
    since = parse_since(args)
    root = os.path.join(config_dir(), "projects")
    files = glob.glob(os.path.join(root, "*", "*.jsonl")) + glob.glob(
        os.path.join(root, "*", "*", "subagents", "*.jsonl")
    )
    seen = set()
    data = {
        "total": Bucket(),
        "project": collections.defaultdict(Bucket),
        # cwd -> "main"/"sub" -> model -> cost: for per-project model defaults
        "project_models": collections.defaultdict(lambda: {"main": collections.Counter(), "sub": collections.Counter()}),
        "model": collections.defaultdict(Bucket),
        "where": collections.defaultdict(Bucket),
        "skill": collections.defaultdict(Bucket),
        "agent": collections.defaultdict(Bucket),
        "session": collections.defaultdict(Bucket),
        "day": collections.defaultdict(Bucket),
        "inline_skills": collections.Counter(),
        "titles": {},
        "session_project": {},
        "cc_cost": {},
        "unknown_models": collections.Counter(),
    }
    for path in sorted(files):
        try:
            if dt.datetime.fromtimestamp(os.path.getmtime(path), dt.timezone.utc) < since:
                continue
        except OSError:
            continue
        where, label = classify(path)
        run = os.path.basename(path)
        with open(path, errors="replace") as fh:
            for line in fh:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                kind = d.get("type")
                sid = d.get("sessionId")
                if kind == "ai-title" and sid:
                    data["titles"][sid] = d.get("aiTitle") or ""
                    continue
                if kind == "cost-state" and sid and where == "main":
                    total = d.get("totalCostUSD") or 0.0
                    data["cc_cost"][sid] = max(data["cc_cost"].get(sid, 0.0), total)
                    continue
                if kind != "assistant":
                    continue
                msg = d.get("message") or {}
                usage = msg.get("usage")
                model = msg.get("model")
                if not usage or not model or model.startswith("<"):
                    continue
                ts = parse_ts(d.get("timestamp"))
                if ts is None or ts < since:
                    continue
                cwd = d.get("cwd") or "?"
                if args.project and args.project.lower() not in cwd.lower():
                    continue
                if where == "main":
                    for block in msg.get("content") or []:
                        if (
                            isinstance(block, dict)
                            and block.get("type") == "tool_use"
                            and block.get("name") == "Skill"
                        ):
                            data["inline_skills"][(block.get("input") or {}).get("skill", "?")] += 1
                key = msg.get("id") or d.get("requestId") or d.get("uuid")
                if key in seen:  # one response is logged once per content block
                    continue
                seen.add(key)
                tok = tokens(usage)
                cost = price(model, usage, tok, prices)
                if cost is None:
                    data["unknown_models"][model] += 1
                    cost = {}
                data["total"].add(cost, tok)
                data["project"][cwd].add(cost, tok, sid)
                data["model"][model].add(cost, tok)
                data["project_models"][cwd]["main" if where == "main" else "sub"][model] += sum(cost.values())
                data["where"][{"main": "main session", "skill": "forked skills", "agent": "sub-agents"}[where]].add(cost, tok)
                if where == "skill":
                    data["skill"][label].add(cost, tok, run)
                elif where == "agent":
                    data["agent"][label].add(cost, tok, run)
                if sid:
                    data["session"][sid].add(cost, tok)
                    data["session_project"][sid] = cwd
                data["day"][ts.date().isoformat()].add(cost, tok)
    # inline skill counts include forked ones (both start with a Skill call)
    for name in list(data["inline_skills"]):
        if name in data["skill"]:
            del data["inline_skills"][name]
    return data


def fmt_tok(n):
    for unit, size in (("M", 1_000_000), ("k", 1_000)):
        if n >= size:
            return f"{n / size:.1f}{unit}"
    return str(n)


def short_path(path):
    home = os.path.expanduser("~")
    return "~" + path[len(home):] if path.startswith(home) else path


def table(title, rows, header):
    out = [f"## {title}", "", "| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    out += ["| " + " | ".join(str(c) for c in r) + " |" for r in rows]
    return out + [""]


def report(data, args):
    t = data["total"]
    if not t.calls:
        return "No Claude Code usage found for that period" + (
            f" and project filter '{args.project}'." if args.project else "."
        )
    tok = t.tok
    prompt_tokens = sum(tok[k] for k in ("input", "cache_write_5m", "cache_write_1h", "cache_read"))
    hit = tok["cache_read"] / prompt_tokens if prompt_tokens else 0
    cc_total = sum(data["cc_cost"].get(s, 0.0) for s in data["session"])
    period = args.since or f"last {args.days} days"
    lines = [
        f"# Claude Code usage, {period}" + (f", projects matching '{args.project}'" if args.project else ""),
        "",
        f"- **Estimated cost (API-equivalent):** ${t.cost:,.2f} over {len(data['session'])} session{'s' if len(data['session']) != 1 else ''} and {t.calls:,} API calls",
        f"- **Claude Code's own total for those sessions:** ${cc_total:,.2f}"
        + (" (cross-check: it's saved only now and then, so a recent session can read low, and it also"
           " counts calls the logs don't keep, such as compaction summaries)" if cc_total else " (not recorded)"),
        f"- **Tokens:** {fmt_tok(tok['input'])} input, {fmt_tok(tok['cache_read'])} cache reads, "
        f"{fmt_tok(tok['cache_write_5m'])} 5-minute + {fmt_tok(tok['cache_write_1h'])} 1-hour cache writes, {fmt_tok(tok['output'])} output",
        f"- **Cache hit rate:** {hit:.0%} of prompt tokens were cache reads; "
        f"average prompt {fmt_tok(prompt_tokens // t.calls)} tokens per call",
        "",
    ]
    names = {"input": "Uncached input", "cache_read": "Cache reads", "cache_write_5m": "Cache writes (5-minute)",
             "cache_write_1h": "Cache writes (1-hour)", "output": "Output (includes thinking)", "web_search": "Web searches"}
    kinds = [[names[k], f"${v:,.2f}", f"{v / t.cost:.0%}" if t.cost else "-"]
             for k, v in sorted(t.kind_cost.items(), key=lambda kv: -kv[1]) if v]
    lines += table("Cost by token type", kinds, ["Type", "Cost", "Share"])
    if data["unknown_models"]:
        lines += [
            "**Unpriced models** (add them to references/prices.json): "
            + ", ".join(f"{m} ({n} calls)" for m, n in data["unknown_models"].most_common()),
            "",
        ]

    def share(b):
        return f"{b.cost / t.cost:.0%}" if t.cost else "-"

    def rows(group, label=lambda k: k, extra=None):
        items = sorted(group.items(), key=lambda kv: -kv[1].cost)[: args.top]
        out = []
        for k, b in items:
            row = [label(k), f"${b.cost:,.2f}", share(b), f"{b.calls:,}"]
            if extra:
                row += extra(k, b)
            out.append(row)
        return out

    lines += table("By project", rows(data["project"], short_path, lambda k, b: [len(b.runs)]),
                   ["Project", "Cost", "Share", "Calls", "Sessions"])
    lines += table("By model", rows(data["model"], extra=lambda k, b: [fmt_tok(b.tok["output"])]),
                   ["Model", "Cost", "Share", "Calls", "Output"])
    lines += table("Where it ran", rows(data["where"]), ["Context", "Cost", "Share", "Calls"])

    def mix(costs):
        total = sum(costs.values())
        if not total:
            return "-"
        return ", ".join(f"{m.removeprefix('claude-')} {c / total:.0%}" for m, c in costs.most_common(3) if c)

    top_projects = sorted(data["project"].items(), key=lambda kv: -kv[1].cost)[: args.top]
    model_rows = []
    for cwd, b in top_projects:
        pm = data["project_models"][cwd]
        sub_cost = sum(pm["sub"].values())
        model_rows.append([short_path(cwd), mix(pm["main"]), mix(pm["sub"]),
                           f"{sub_cost / b.cost:.0%}" if b.cost else "-"])
    lines += table("Models by project (share of cost)", model_rows,
                   ["Project", "Main session", "Sub-agents and forked skills", "Delegated"])
    if data["skill"]:
        lines += table(
            "Forked skills",
            rows(data["skill"], extra=lambda k, b: [len(b.runs), f"${b.cost / max(len(b.runs), 1):,.3f}"]),
            ["Skill", "Cost", "Share", "Calls", "Runs", "Per run"],
        )
    if data["agent"]:
        lines += table("Other sub-agents", rows(data["agent"], extra=lambda k, b: [len(b.runs)]),
                       ["Sub-agent", "Cost", "Share", "Calls", "Runs"])
    if data["inline_skills"]:
        lines += table(
            "Inline skills (run in the main session; cost included there)",
            [[k, n] for k, n in data["inline_skills"].most_common(args.top)],
            ["Skill", "Invocations"],
        )

    def session_label(sid):
        title = data["titles"].get(sid) or sid[:8]
        return f"{title} ({os.path.basename(data['session_project'].get(sid, '?'))})"

    lines += table(
        "Top sessions",
        rows(data["session"], session_label,
             lambda k, b: [fmt_tok((b.tok["input"] + b.tok["cache_read"] + b.tok["cache_write_5m"] + b.tok["cache_write_1h"]) // b.calls),
                           f"${data['cc_cost'][k]:,.2f}" if k in data["cc_cost"] else "-"]),
        ["Session", "Cost", "Share", "Calls", "Avg prompt", "Claude Code's last total"],
    )
    days = sorted(data["day"].items())
    lines += table("By day", [[d, f"${b.cost:,.2f}", f"{b.calls:,}"] for d, b in days], ["Day", "Cost", "Calls"])
    lines += [
        f"Prices: {PRICES_SOURCE} as of {PRICES_AS_OF}. On a Pro or Max plan this measures usage against "
        "your plan's limits, not a bill.",
    ]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--days", type=int, default=30, help="look back this many days (default 30)")
    ap.add_argument("--since", help="start date, YYYY-MM-DD (overrides --days)")
    ap.add_argument("--project", help="only projects whose path contains this text")
    ap.add_argument("--top", type=int, default=10, help="rows per table (default 10)")
    ap.add_argument("--json", action="store_true", help="print totals as JSON instead of markdown")
    args = ap.parse_args()
    with open(PRICES_PATH) as fh:
        prices = json.load(fh)
    global PRICES_SOURCE, PRICES_AS_OF
    PRICES_SOURCE, PRICES_AS_OF = prices["_source"], prices["_as_of"]
    data = collect(args, prices)
    if args.json:
        out = {
            group: {k: {"cost": round(b.cost, 4), "calls": b.calls, "tokens": dict(b.tok),
                        "cost_by_type": {x: round(v, 4) for x, v in b.kind_cost.items()}}
                    for k, b in data[group].items()}
            for group in ("project", "model", "where", "skill", "agent", "day")
        }
        t = data["total"]
        out["total"] = {"cost": round(t.cost, 4), "calls": t.calls, "tokens": dict(t.tok),
                        "cost_by_type": {x: round(v, 4) for x, v in t.kind_cost.items()}}
        out["claude_code_total"] = round(sum(data["cc_cost"].get(s, 0.0) for s in data["session"]), 4)
        out["unknown_models"] = dict(data["unknown_models"])
        out["project_models"] = {cwd: {w: {m: round(c, 4) for m, c in pm[w].items()} for w in ("main", "sub")}
                                 for cwd, pm in data["project_models"].items()}
        json.dump(out, sys.stdout, indent=2)
        print()
    else:
        print(report(data, args))


if __name__ == "__main__":
    main()
