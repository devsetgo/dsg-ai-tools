---
name: fleet
description: Work across every repo a fleet hub's repos.yml lists. Subcommand dependabot sweeps open Dependabot PRs, merges the green ones on your OK and triages the red ones. Use from a hub repo.
---

# Fleet

Runs one job across many repos from a hub: a repo whose `repos.yml`
lists them. The hub session stays thin. Each repo's work goes to its own
sub-agent on a cheaper model, and only short reports come back. No repo
names live in this skill; `repos.yml` holds them.

## Arguments

`<subcommand> [repo names…] [hub=<path>]`

- `subcommand`: `dependabot`. `rollout` (one change, branch + PR per
  repo) and `drift` (config and version drift across repos) are
  planned but not built yet: say so if asked for one, and stop. With no
  subcommand, list these and stop.
- Repo names limit the run to those entries; by default it covers all.
- `hub`: the hub's path. Default: the current directory, then its
  parents, up to the first one holding `repos.yml`. If none does, say
  so and stop.

## repos.yml

Read it directly; it is short. The fields this skill uses, per entry
under `repos:`:

- `name`, `github` (`owner/name`), `path` (the local clone, `~` allowed)
- `python` (optional): the version to run that repo's code with
- `uses` (optional): other fleet repos it depends on

Ignore fields you don't know. If an entry lacks `github`, skip it and
say so in the report.

## Rules for every subcommand

- Check `gh auth status` first. If it fails, say so and stop: every
  subcommand needs GitHub.
- Before changing a repo, its own `CLAUDE.md` applies (branch flow,
  commit style, checks), and so does the hub's `CLAUDE.md`.
- Anything that shows outside this machine (merging, commenting,
  re-running jobs, pushing, opening PRs) waits for the user's OK. Show
  the full list first and take one OK for that list, not one per item.
- Run a repo's code with that repo's Python: in its devcontainer
  (`devcontainer exec --workspace-folder <path> …`), or else with
  `uv run --python <python> …`. Never the system Python.
- Start the per-repo sub-agents in one turn, so they run in parallel.

## dependabot

1. **Count.** For each repo in scope, one call:
   `gh pr list -R <github> --author app/dependabot --state open --json number --jq length`.
   Repos with 0 are clean; they appear only as a count in the report.
2. **Inspect.** For each repo with open PRs, start a sub-agent with the
   Agent tool, `model: sonnet`, and this prompt: "Follow the spec in
   `<this skill's directory>/references/dependabot.md`. Arguments:
   github=<owner/name> path=<clone> python=<version or none>
   fleet=<comma-separated names of all fleet repos>." It is read-only.
   If the Agent tool isn't available, follow the spec yourself, one
   repo at a time.
3. **Report.** One table across repos, worst first:

   | Repo | PR | Update | Jump | State | Next |
   |---|---|---|---|---|---|

   `State` is the sub-agent's class (`ready`, `ready-major`, `red`,
   `unchecked`, `pending`, `conflict`, `blocked`). Under the table, one short block
   per `red` PR with its error excerpt and category, and a note for
   each `ready-major` (what the changelog says breaks). End with
   counts: repos clean, PRs ready, red, waiting.
4. **Merge on OK.** Propose merging every `ready` PR, and the
   `ready-major` ones the user picks. After the OK, per repo and one PR
   at a time:
   - Merge method: what the repo's `CLAUDE.md` says, otherwise the
     first one the repo allows of merge commit, squash, rebase
     (`gh api repos/<github> --jq '{allow_merge_commit,allow_squash_merge,allow_rebase_merge}'`).
   - `gh api -X PUT repos/<github>/pulls/<n>/merge -f merge_method=<m>`.
   - Merging one PR can put the repo's next one into conflict or rerun
     its checks. Before each further merge in the same repo, re-read
     that PR's state (`gh pr view <n> -R <github> --json mergeStateStatus,statusCheckRollup`)
     and skip it if it's no longer clean; Dependabot rebases it on its
     own.
   - A refused merge (review required, branch protection) is reported
     with GitHub's message, not retried another way.
5. **Red PRs.** For each, offer what the sub-agent's category calls
   for, and do it only on the user's OK:
   - flaky/infra: re-run the failed jobs (`gh run rerun <id> --failed -R <github>`)
   - conflict: comment `@dependabot rebase` on the PR
   - a real failure: the fix is code in that repo. Hand it to a
     sub-agent that works in the clone, following that repo's
     `CLAUDE.md` and the `dsg-ai-tools:actions` way of working
     (reproduce locally with the workflow's command, then fix). The
     fix goes on its own branch and PR into the PR's base, never onto
     Dependabot's branch (Dependabot stops updating a branch someone
     else pushed to). Show the PR list before opening any.
   - unchecked (no CI ran on it): offer to run the repo's tests on
     the PR branch locally, in a sub-agent with the repo's Python (a
     throwaway worktree of the clone, never its working tree), and
     treat the result as its checks. Merging it untested is the user's
     call, never proposed by default.
   - a major update the code doesn't support yet: the same, or close
     the PR with `@dependabot ignore this major version` if the user
     says to.

### Keeping TODO_TASKS.md current

Follow `../_shared/task-list.md`, writing to the hub's `TODO_TASKS.md`.
Specifics:

- Only PRs left open after this run get items, under `Fleet —
  Dependabot`, one per PR:
  `<repo>#<n> — <next step> (<update>) [fleet, <date>, <severity>]`.
- Severity: a red PR on a security update `high`; any other red PR,
  `conflict` or `unchecked` `medium`; `ready-major` the user deferred `low`. Leave
  `pending` PRs out; they need nothing yet.
- Cleanup: an item whose PR is now merged or closed is removed.

### Output

The table and blocks from step 3, then what was merged, re-run or
commented on, and "N merged, M remaining in TODO_TASKS.md".
