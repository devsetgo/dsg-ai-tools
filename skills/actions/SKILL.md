---
name: actions
description: Pull failing GitHub Actions runs for a branch/PR via the gh CLI (or the REST API if gh isn't available), pull out the actual error from the log instead of the whole dump, tell flaky/infra failures apart from real ones, and fix the real ones in batches — keeping TODO_TASKS.md current. Use instead of copy-pasting failed-run logs into chat.
---

# GitHub Actions Failure Triage

Connects to the run directly instead of you copy-pasting log output into
the conversation. Pulls the failing step(s), isolates the actual error
from surrounding noise, tells a real code problem apart from a flaky/
infra failure, and fixes what's actually broken.

## Before running

1. Check for `gh` (GitHub CLI) and that it's authenticated (`gh auth
   status`). If `gh` isn't installed, use the GitHub MCP server's
   Actions tools when they're available (the dsg-ai-tools plugin
   provides one, authenticated with the user's existing GitHub login);
   otherwise fall back to the REST API directly
   with `curl` against `api.github.com`, authenticated with a
   `GITHUB_TOKEN`/`GH_TOKEN` env var (same endpoints `gh` wraps under the
   hood) — don't ask the user to install anything just to answer "why did
   CI fail." Treat "`gh` is installed but not authenticated" (`gh auth
   status` fails) the same way as `gh` missing.
2. Confirm this is a GitHub-hosted repo with Actions workflows
   (`.github/workflows/*.yml`) — if there are none, this skill doesn't
   apply.

## Triage in a sub-agent

Failed-run logs are long, and anything read here is resent on every
later turn. So the fetching and classifying run in a sub-agent on a
cheaper model, and only its short report comes back.

1. Work out the inputs:
   - `access`: `gh`, `mcp` or `rest`, from "Before running"
   - `scope`: the current branch by default; the user may give another
     branch, a run ID, or `all` (every workflow's most recent run)
   - `pr`: the branch's open PR number, if there is one
2. Start one sub-agent with the Agent tool, `model: sonnet`, and this
   prompt: "Follow the spec in `<this skill's directory>/references/triage.md`.
   Arguments: repo=<path> access=<…> scope=<…> pr=<n or none>." Wait for
   it; it reads the logs so this session doesn't.
3. Take its report as the worklist: each failure with its category,
   runs and jobs, the repro command, the file and line, and the error
   excerpt. Don't re-read the full logs here to double-check it; if one
   entry is unclear, read just that job's failed log.

If the Agent tool isn't available, follow the spec yourself, keeping
only the excerpts it describes.

A flaky or infra failure needs no code fix: recommend re-running the
job (`gh run rerun <id> --failed`). Re-running is outward-facing, so ask
the user first.

## Fixing real failures, in batches

Reproduce the failure locally first, using the repro command from the
triage report (the step's `run:` line) — that feedback loop is much faster than
pushing and waiting for CI to re-run for every attempted fix. Commit
fixes locally once the repro is clean, and ask the user before every
push — an explicit yes each time, like `commit`.

Don't try to fix every failing job across every workflow in one pass if
there are several unrelated ones. Batch by workflow or by root cause
(several jobs failing on the same underlying issue count as one batch);
fix, reproduce locally, then move to the next batch.

## Keeping TODO_TASKS.md current

Follow `../_shared/task-list.md` for the shared file, structure, and
cleanup convention. Specifics for this skill:

- Tag each item `[actions, <date>, <severity>]` and include the
  run/job ID in the item text (e.g. `... (run 123456789, job "test")`).
- Group items under `CI — Flaky/Infra (re-run only)`, `CI — Test
  Failures`, `CI — Lint/Type Errors`, and `CI — Build Errors`. Severity
  follows the category: `Build Errors` and `Test Failures` → `high` (they
  block merge), `Lint/Type Errors` → `medium`, `Flaky/Infra` → `low` (no
  code fix needed, just a re-run).
- Cleanup pass: re-check whether the latest run for that branch/workflow
  now succeeds (`gh run list --branch <branch> --workflow <name> --limit
  1 --json conclusion`); if it's green, remove the item — that's a more
  direct signal than re-grepping code.

## Output

Report counts up front (failing runs found, how many classified
flaky/infra vs real, by category), then the same shape as `sonar`:
"N fixed this run, M flagged flaky (re-run recommended), K remaining in
`TODO_TASKS.md`."
