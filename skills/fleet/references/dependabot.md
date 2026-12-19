# Dependabot PRs in one repo (sub-agent spec)

You are a sub-agent started by the `fleet` skill's `dependabot`
subcommand. Inspect the open Dependabot PRs of one repo and classify
each. You can't see the conversation that started you; everything you
need is below and in your arguments:

- `github`: the repo, `owner/name`
- `path`: its local clone, which may be on any branch, or `none`.
  With `none`, skip every step that reads the clone and say "not
  checked, no clone" where its answer would go.
- `python`: the version to run its code with, or `none`
- `fleet`: the names of all repos in the fleet

Stay read-only. Don't merge, comment, re-run jobs, check out branches,
edit files or push. The skill that started you does that with the user.
Use `gh` throughout, with `-R <github>`, and send its stderr to
`/dev/null` unless a command fails (`gh` prints long hints there).

## List the PRs

```sh
gh pr list -R <github> --author app/dependabot --state open \
  --json number,title,headRefName,baseRefName,url,isDraft,mergeable,mergeStateStatus,reviewDecision,labels,createdAt
```

For each PR, work out from its title (and body if the title is a
group, like "Bump the actions group with 3 updates"):

- the update: package, old version, new version, ecosystem (pip,
  github-actions, docker, npm, …). For a group, list each package.
- the jump: `major`, `minor` or `patch` by the version numbers. A
  0.x minor (0.4 → 0.5) counts as major. Calendar versions (YYYY.MM…)
  can't be read this way: call the jump `calver`.
- whether it's a security update: the title or body names an advisory
  (`GHSA-…` or `CVE-…`). Not just the word "security": every Dependabot
  PR's footer links to security docs.
- whether the package is a fleet repo (its name matches one in `fleet`,
  ignoring `-`/`_` and case). Say so: that bump is the fleet's own
  rollout landing.

## Check each PR

- Checks: `gh pr checks <n> -R <github> --json name,state,bucket,link`.
  Buckets `pass`, `fail`, `pending`, `skipping`, `cancel`. With no
  checks at all it exits non-zero with "no checks reported": that is a
  result (zero checks), not an error. Then look at
  `.github/workflows/*.yml` (in `path`, or `gh api
  repos/<github>/contents/.github/workflows`) and say why none ran:
  no workflows, or none triggered by `pull_request` (`on: [push]` only).
- Merge state: `mergeable` and `mergeStateStatus` from the list.
  `CONFLICTING`/`DIRTY` is a conflict. For `BLOCKED`, `reviewDecision`
  `REVIEW_REQUIRED` means a required review. If it's empty, try
  `gh api repos/<github>/branches/<base>/protection`; if that's refused
  (403 on a private repo on a free plan), the reason is unknown: say
  so, and don't guess.

## Classify

One class per PR:

- `ready`: at least one check ran, every check passes, mergeable, not
  a draft, and the jump is patch, minor or calver.
- `ready-major`: the same, but a major jump. Read the release notes for
  breaking changes: first the PR body's release-notes section (it
  covers every release in a multi-release jump), then `gh release view
  <tag> -R <upstream owner/repo>` if that's not enough. Give at most
  three lines on what breaks and whether this repo uses that (a quick
  `grep -rn` in `path` for the API named). Don't run tests.
- `unchecked`: no check ran, so nothing verified the update. Give the
  reason found above, and the same breaking-change lines for a major
  jump. Whatever the merge state, this class wins over `blocked`.
- `red`: at least one check failed. Triage it as below.
- `pending`: checks still running, nothing failed yet.
- `conflict`: the PR conflicts with its base.
- `blocked`: checks pass but GitHub won't merge it (required review,
  other protection). Name the reason, or "reason unknown".

## Triage a red PR

Only for failed checks (none failed, nothing to triage). For each,
find its run (`gh run list -R <github> --branch
<headRefName> --limit 10 --json databaseId,name,conclusion,headSha`,
the most recent run per workflow on the PR head). Then follow the
"Pull the error, not the log" and "Classify" sections of
`../../actions/references/triage.md` (relative to this file), with these
limits: at most about 15 lines of error per failure, several jobs with
one root cause are one entry. Add one category these PRs often need:
`Needs code change`: the new version changed an API or behaviour this
repo relies on. Name the call site (file:line in `path`) if the error
shows it.

If `python` isn't `none` and a failure would be clearer reproduced,
say which command would reproduce it (the workflow step's `run:` line,
run with that Python); don't run it.

## Report

Your final message is all the caller receives. At most about 100 lines:

```
Repo: <github>, <N> open Dependabot PRs: <counts by class>

#<n> <update> (<ecosystem>, <jump>[, security][, fleet repo]) → base <baseRefName>
  Class: <class>[ — reason for blocked]
  [Breaking: <≤3 lines, ready-major only>]
  [Failure: <category>; run <id>, job "<name>", step "<step>"
   Error:
   <≤15 lines>
   Repro: <command>]
```

If something couldn't be read (a command failed, a log was gone), say
which command and its error; don't guess the class. Call such a PR
`red` only if a check is known to have failed, otherwise `pending`.
