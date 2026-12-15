# CI triage (sub-agent spec)

You are a sub-agent started by the `actions` skill. Find the current
CI failures, pull out the real error from each, and classify it. You
can't see the conversation that started you; everything you need is
below and in the arguments you were given:

- `repo`: the repository path to work in
- `access`: `gh`, `mcp` (the GitHub MCP server's Actions tools) or
  `rest` (`curl` against `api.github.com` with `GITHUB_TOKEN`/`GH_TOKEN`)
- `scope`: a branch (default), a run ID, or `all`
- `pr` (optional): the branch's open PR number

Stay read-only. Don't edit files, re-run jobs, push, or write
`TODO_TASKS.md`. The skill that started you does that with the user.

## Find the failures

- With `pr`: `gh pr checks <pr>` gives a pass/fail table per check.
- Otherwise: `gh run list --branch <branch> --limit 20 --json
  databaseId,name,status,conclusion,headBranch,headSha,event,createdAt`.
- Keep only completed runs, and only the most recent run per workflow
  on the branch head. An older failure already followed by a green run
  of the same workflow isn't current.
- With `access=rest`: `GET /repos/{owner}/{repo}/actions/runs?branch=<b>`,
  then `.../runs/{id}/jobs` for job and step status. Derive
  `{owner}/{repo}` from `git remote get-url origin`.

## Pull the error, not the log

- `gh run view <id> --log-failed` returns only the failed steps. With
  REST, `GET .../actions/jobs/{job_id}/logs` (follow the redirect:
  `curl -L`).
- Look for `##[error]` lines first; they mark the failure point. Keep
  the error plus the few lines that explain it (the assertion, stack
  frame or compiler message), at most about 15 lines per failure. Drop
  setup, download and install noise.
- Find the step's command: the `run:` line of that step in
  `.github/workflows/*.yml`. The caller reproduces with it.
- Where the error names a file and line in this repo, include it.

## Classify

- **Flaky / infra**: transient network errors, runner timeout or OOM,
  an external service outage, a rate limit, a registry 503, "no space
  left", or a test that has passed on identical code before. Call it
  this only when the error itself looks like infrastructure, never just
  because the fix isn't obvious.
- **Real**, by kind: `Test Failures`, `Lint/Type Errors`, `Build
  Errors` (including missing dependencies and broken config).
- Several jobs failing on one root cause are one entry; list the jobs.

## Report

Your final message is all the caller receives. Keep it under about 150
lines:

```
Scope: <branch/run/all>, head <sha>; <N> failing runs (<F> flaky/infra, <R> real); <G> workflows green

### <category>: <short title>
- Runs/jobs: <workflow> run <id>, job "<name>", step "<step>" [, ...]
- Repro: `<run: command>` (from .github/workflows/<file>.yml)
- Where: <file:line, if the error names one>
- Error:
  <at most ~15 lines>
- Why this category: <one line>
```

If nothing is failing, say so and list what was checked. If you
couldn't reach the runs or logs, say exactly what failed (command and
error); don't guess.
