#!/usr/bin/env python3
"""Runs skills/usage-report/scripts/usage_report.py against made-up session
logs with known answers: duplicate records counted once, forked-skill and
sub-agent attribution, Haiku's over-100k price, fast mode, unknown
models, and the date window."""
import json
import os
import shutil
import subprocess
import sys
import tempfile

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCRIPT = os.path.join(REPO, "skills", "usage-report", "scripts", "usage_report.py")
NOW = "2026-12-14T12:00:00.000Z"


def msg(mid, model, ts=NOW, sid="s1", speed="standard", content=None, **usage):
    u = {
        "input_tokens": usage.get("inp", 0),
        "cache_read_input_tokens": usage.get("read", 0),
        "cache_creation_input_tokens": usage.get("w1h", 0) + usage.get("w5m", 0),
        "cache_creation": {"ephemeral_1h_input_tokens": usage.get("w1h", 0),
                           "ephemeral_5m_input_tokens": usage.get("w5m", 0)},
        "output_tokens": usage.get("out", 0),
        "speed": speed,
        "inference_geo": "global",
    }
    return {"type": "assistant", "sessionId": sid, "cwd": "/work/proj-a", "timestamp": ts,
            "message": {"id": mid, "model": model, "usage": u, "content": content or []}}


def write(path, records):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        for r in records:
            fh.write(json.dumps(r) + "\n")


def main():
    cfg = tempfile.mkdtemp()
    try:
        check(cfg)
    finally:
        shutil.rmtree(cfg)


def check(cfg):
    proj = os.path.join(cfg, "projects", "-work-proj-a")
    skill_call = [{"type": "tool_use", "name": "Skill", "input": {"skill": "dsg-ai-tools:commit"}}]
    main_msg = msg("m1", "claude-opus-5-5", inp=10, read=1_000_000, w1h=100_000, out=10_000, content=skill_call)
    write(os.path.join(proj, "s1.jsonl"), [
        {"type": "ai-title", "sessionId": "s1", "aiTitle": "Test session"},
        main_msg,
        main_msg,  # same response logged again for another content block
        msg("m2", "claude-haiku-5-5", inp=200_000, out=1_000),
        msg("m3", "claude-opus-5-5", speed="fast", inp=1_000, out=1_000),
        msg("m4", "claude-future-9", inp=1_000, out=1_000),
        msg("m5", "claude-opus-5-5", ts="2020-01-01T00:00:00Z", inp=1_000_000),
        {"type": "cost-state", "sessionId": "s1", "totalCostUSD": 1.0},
        {"type": "cost-state", "sessionId": "s1", "totalCostUSD": 1.5},
    ])
    sub = os.path.join(proj, "s1", "subagents")
    write(os.path.join(sub, "agent-1.jsonl"), [
        {"type": "user", "sessionId": "s1", "message": {"content":
            "Base directory for this skill: /h/.claude/plugins/cache/dsg-ai-tools/dsg-ai-tools/1/skills/doc-check\n# Doc"}},
        msg("k1", "claude-sonnet-5-5", inp=1_000, out=1_000),
    ])
    write(os.path.join(sub, "agent-2.jsonl"), [
        {"type": "user", "sessionId": "s1", "message": {"content": "Find the config files"}},
        msg("g1", "claude-sonnet-5-5", inp=2_000, out=0),
    ])
    with open(os.path.join(sub, "agent-2.meta.json"), "w") as fh:
        json.dump({"agentType": "Explore", "description": "Find config"}, fh)

    env = dict(os.environ, CLAUDE_CONFIG_DIR=cfg)
    run = lambda *a: subprocess.run([sys.executable, SCRIPT, "--since", "2026-12-01", *a],
                                    env=env, capture_output=True, text=True, check=True).stdout
    data = json.loads(run("--json"))
    failures = []

    def expect(label, got, want):
        if abs(got - want) > 1e-6:
            failures.append(f"{label}: got {got}, want {want}")

    opus = 10 * 4 / 1e6 + 1_000_000 * 0.20 / 1e6 + 100_000 * 8 / 1e6 + 10_000 * 20 / 1e6
    haiku_over = 200_000 * 0.50 / 1e6 + 1_000 * 2.50 / 1e6
    fast = 1_000 * 8 / 1e6 + 1_000 * 40 / 1e6
    skill = 1_000 * 2 / 1e6 + 1_000 * 10 / 1e6
    agent = 2_000 * 2 / 1e6
    expect("total", data["total"]["cost"], round(opus + haiku_over + fast + skill + agent, 4))
    expect("forked skill", data["skill"]["dsg-ai-tools:doc-check"]["cost"], round(skill, 4))
    expect("sub-agent", data["agent"]["Find config"]["cost"], round(agent, 4))
    expect("cache reads", data["total"]["cost_by_type"]["cache_read"], 0.2)
    expect("claude code total", data["claude_code_total"], 1.5)
    if data["total"]["calls"] != 6:
        failures.append(f"calls: got {data['total']['calls']}, want 6 (duplicate or old record counted?)")
    pm = data["project_models"]["/work/proj-a"]
    expect("project main opus", pm["main"]["claude-opus-5-5"], round(opus + fast, 4))
    expect("project sub sonnet", pm["sub"]["claude-sonnet-5-5"], round(skill + agent, 4))
    if data["unknown_models"] != {"claude-future-9": 1}:
        failures.append(f"unknown models: {data['unknown_models']}")

    md = run()
    for needle in ("Test session (proj-a)", "dsg-ai-tools:commit", "Unpriced models", "Cost by token type",
                   "Models by project", "sonnet-5-5 100%"):
        if needle not in md:
            failures.append(f"markdown report lacks {needle!r}")
    if "No Claude Code usage found" not in run("--project", "nothing-matches"):
        failures.append("empty filter not reported")

    if failures:
        print("FAIL:\n  " + "\n  ".join(failures))
        sys.exit(1)
    print("usage report tests OK")


if __name__ == "__main__":
    main()
