# dsg-ai-tools
DevSetGo's Claude Code plugin: review gates, focused code checks, backlog
fixers, commit and issue helpers, and global rules. Install it once and
it's available in every project.

Everything here is generic and reusable across projects. See
[.claude/CLAUDE.md](.claude/CLAUDE.md) for conventions.

## Setup

Install the plugin for your user (any machine with Claude Code):

```sh
claude plugin install dsg-ai-tools --marketplace devsetgo/dsg-ai-tools
```

Or clone this repo and run `./install.sh`, which does that and also:
- turns on auto-update for the marketplace, so new releases install
  themselves at session start;
- links the [global rules](#global-rules) right away, so your first
  session has them (a hook keeps the link current after that).

To get it in every devcontainer, add this to your VS Code user settings
on the host (`Preferences: Open User Settings (JSON)`):

```json
{
  "dotfiles.repository": "devsetgo/dsg-ai-tools",
  "dotfiles.targetPath": "~/dsg-ai-tools",
  "dotfiles.installCommand": "install.sh"
}
```

`install.sh` honors `CLAUDE_CONFIG_DIR`, like Claude Code itself. It
finds the `claude` CLI on `PATH`, in `~/.local/bin`, or bundled with the
VS Code extension (set `CLAUDE_BIN` to override). Run
`./install.sh --check` to verify everything without changing anything.

Skills are namespaced by the plugin: run them as `/dsg-ai-tools:pr-check`,
`/dsg-ai-tools:commit`, and so on, or just describe the task and let
Claude pick the skill.

## Hooks

The plugin registers two `SessionStart` hooks. Neither delays a session
or ever fails one.

- **rules-link** keeps one symlink, `~/.claude/rules/dsg-ai-tools`,
  pointing at the installed plugin's `global/rules/`. Plugins can't ship
  always-loaded rules, and this way they load as real user rules,
  `paths:` frontmatter included. Your own files in `~/.claude/rules/`
  are never touched. Rule changes from an update apply from the session
  after it. Set `DSG_RULES_NO_LINK=1` to remove the link and keep it
  removed.
- **tasks-context** loads the `## In progress` section of the project's
  `TODO_TASKS.md` (only that section, capped at 80 lines) into every
  session, including after `/clear` and compaction, so unfinished work
  carries across sessions and devcontainer rebuilds. It's silent when
  there's no such section. The [in-progress](global/rules/in-progress.md)
  rule tells Claude to keep that section current. Set
  `DSG_TASKS_NO_CONTEXT=1` to turn it off.

## Connectors

The plugin adds four MCP servers. Claude Code loads MCP tool definitions
only when a task needs them, so they add little to a session that doesn't
use them. A server that can't start on a machine (no Docker, no
kubeconfig) says why in `/mcp`, and the rest of the plugin is unaffected;
turn off one you don't use there.

### GitHub

GitHub's hosted MCP server (issues, pull requests, Actions, code search
and more). It needs no setup and stores no token: each time it connects,
[mcp/github-headers.sh](mcp/github-headers.sh) reuses the GitHub login you
already have, from `GITHUB_TOKEN`, `GH_TOKEN`, `gh auth token`, or gh's
`hosts.yml` (older gh versions keep the token there).

To narrow it, set these in the `env` block of `~/.claude/settings.json`:

```json
"env": {
  "DSG_GITHUB_TOOLSETS": "repos,issues,pull_requests,actions",
  "DSG_GITHUB_READONLY": "true"
}
```

`DSG_GITHUB_READONLY` alone roughly halves the tool count (about 46 to 25).

### SonarQube

SonarSource's SonarQube MCP server (issues, hotspots, quality gates,
coverage), run as the `sonarsource/sonarqube-mcp` Docker image (its
version is pinned in `mcp/sonarqube.sh`), so it needs Docker. Give it a
token once per machine, in Claude Code:

```
/plugin configure dsg-ai-tools@dsg-ai-tools
```

Set `sonar_token`, plus `sonar_org` for SonarQube Cloud or `sonar_url` for
a self-hosted server. Every project then uses them. Claude Code keeps the
token in `~/.claude/.credentials.json`, the file that holds your Claude
login, so a devcontainer that shares `~/.claude` (see the `devcontainer`
skill) can use it too, exactly as it uses your login. To keep the token
out of that file, leave `sonar_token` empty and export `SONARQUBE_TOKEN`
(and `SONARQUBE_ORG` or `SONARQUBE_URL`) in your shell instead. Without a
token, the server reports that it couldn't start; the rest of the plugin
is unaffected.

### Docker Hub

Docker's Docker Hub MCP server (search images and tags, compare
versions, list your repositories, find Docker Hardened Images), run as
the `mcp/dockerhub` Docker image, pinned by digest in
[mcp/dockerhub.sh](mcp/dockerhub.sh). It works without setup for public
images. For your own and private repositories, set `dockerhub_token` (a
Docker personal access token; read-only scope is enough unless you want
it to create repositories) and `dockerhub_username` with
`/plugin configure dsg-ai-tools@dsg-ai-tools`, or export `HUB_PAT_TOKEN`
and `DOCKERHUB_USERNAME`.

### Kubernetes

The Kubernetes MCP server from the `containers` project (pods, events,
logs, resources, Helm releases; works with OpenShift too), run with
`npx` (or `uvx`) at the version pinned in
[mcp/kubernetes.sh](mcp/kubernetes.sh). It uses your kubeconfig
(`KUBECONFIG` or `~/.kube/config`) and its current context, so check
which cluster that points at. `k8s_mode` in `/plugin configure` sets
what it may do:

| `k8s_mode` | Tools |
|---|---|
| `read-only` (default) | read and list only (16 tools) |
| `no-delete` | also create and update (18) |
| `full` | also delete (24) |

Every mode refuses Secrets, so their values never reach the transcript.
These modes are guardrails; the real limit is the RBAC of the identity
in your kubeconfig, so for a shared or production cluster give it a
read-only service account.

## Developing

Point the installer at your clone, and the plugin loads from it in place,
so edits apply at the next session start or after `/reload-plugins`:

```sh
DSG_MARKETPLACE_SOURCE=~/dsg-ai-tools ./install.sh
```

For a one-off session instead, run `claude --plugin-dir ~/dsg-ai-tools`.
Before a PR, run `claude plugin validate --strict .`,
`python3 .github/scripts/check_skills.py`, and the tests in
`.github/scripts/`. CI runs all of them, plus
`check_token_budget.sh`, which fails if the plugin's always-on cost (what
every session pays, mostly skill descriptions) exceeds its budget.

## Releases

Releases use calendar versioning via
[BumpCalver](https://github.com/devsetgo/bumpcalver): `YYYY.MM.DD.N`,
where `N` counts releases cut that UTC day. The current version is in
[VERSION](VERSION), and `.claude-plugin/plugin.json` carries the same
version; Claude Code compares it to decide when to update. To cut one:

1. On `dev`, run `bumpcalver --build`. It rewrites `VERSION` and
   `plugin.json`.
2. Open and merge it as a "Prepare release `<version>`" PR.
3. Publish the Release Drafter draft from the Releases tab, with that
   exact version as the tag.

Installs track `main`: auto-update picks up a new version once the
bumped `plugin.json` reaches `main`.

## Global rules

Files in [global/rules/](global/rules/) load into every Claude Code
session on every project, alongside (not replacing) your own
`~/.claude/CLAUDE.md`. They cost context on every turn, so keep them
short and generic. Start a new session after installing, then run
`/memory` to confirm they're listed.

- **[task-routing](global/rules/task-routing.md)** — when to work inline,
  delegate to a cheaper fresh sub-agent, or fork, sized by how long the
  work's output would sit in the main context.
- **[in-progress](global/rules/in-progress.md)** — keep the plan,
  decisions, and next step for unfinished work under `## In progress` in
  `TODO_TASKS.md`, which the tasks-context hook loads at session
  start, and offer the `handoff` skill and a fresh session when a task
  ends in a long one.

### Default sub-agent model (opt-in)

The task-routing rule names a model whenever it delegates. To also give
any sub-agent that isn't assigned one a cheaper default, install with
`DSG_SUBAGENT_MODEL` set:

```sh
DSG_SUBAGENT_MODEL=sonnet ./install.sh
```

This sets `CLAUDE_CODE_SUBAGENT_MODEL` in the `env` block of
`~/.claude/settings.json`, leaving the rest of the file alone. A model
passed per call, or set in an agent's definition, still wins. It doesn't
change the built-in Explore and Plan agents, and forks always use the
main model. It's off unless you set it, because a model preference is
personal. Re-running `install.sh` without the variable leaves an existing
value alone, and `DSG_SUBAGENT_MODEL=unset ./install.sh` removes it.

### Models per project

To give one project its own models, ask the `usage-report` skill: it
shows which models each project uses and, once you approve, writes
`model` (the main session) and `env.CLAUDE_CODE_SUBAGENT_MODEL` (the
sub-agent default) to that project's `.claude/settings.local.json`.
That file is personal and not committed. Project settings take precedence over
`~/.claude/settings.json`, so this also overrides `DSG_SUBAGENT_MODEL`
for that project.

## Skills

### Gates

Run before opening a PR or cutting a release. Each orchestrates the
focused checks below, reports a `PASS`/`FAIL`/`N/A` line per item, and
writes failures to the shared `TODO_TASKS.md` worklist rather than
fixing anything automatically.

**[pr-check](skills/pr-check/SKILL.md)** — pre-PR standards gate
scoped to the current diff. Runs test coverage, security,
correctness/simplification, documentation freshness, comment coverage,
schema/migration coverage, ignore-file hygiene, dependency audit, error
handling, secrets/config drift, changelog freshness, API contract, and
Docker/Kubernetes config checks in one pass, delegating each to its own
focused skill where one exists.

**[release-check](skills/release-check/SKILL.md)** — pre-release
gate for the moment of cutting an actual release, distinct from
`pr-check`'s per-diff scope: it looks at everything accumulated
since the last release tag instead. Checks version-bump consistency,
changelog freshness, API contract breakage (cross-checked against the
version bump), a full — not diff-only — dependency audit, and, if
Release Drafter is configured, that its accumulated draft notes are
complete and correctly categorized.

### Focused checks

Each finds one specific class of issue and reports it — never fixes
automatically. Usable standalone or delegated from `pr-check`/
`release-check`; see [finding-format.md](skills/_shared/finding-format.md) for the
shared reporting convention they all follow. Each runs as a forked
sub-agent on `sonnet` (`context: fork`), so its diff and search output
stay out of your session and only its findings come back. The gates
start them in parallel.

**[api-check](skills/api-check/SKILL.md)** — classifies changes
to a public API/schema/library contract as breaking or non-breaking:
required-vs-optional fields, type narrowing, removed/renamed symbols,
changed defaults or validation. Flags genuinely ambiguous cases
explicitly instead of silently picking a side, and suggests a mitigation
(versioning, a backward-compatible default, a deprecation window) for
confirmed breaking changes.

**[changelog-check](skills/changelog-check/SKILL.md)** — keeps
`CHANGELOG.md` current for user-facing changes, but first checks whether
Release Drafter (or an equivalent action) already generates release
notes from PR metadata, and reports it as not applicable rather than
hand-editing a file that automation owns. Otherwise it returns the
missing entries as ready-to-paste text with the section each belongs in,
matching the file's format. It never edits the file itself.

**[comment-check](skills/comment-check/SKILL.md)** — spot-checks
new or changed functions for a missing *why* comment — a workaround, a
subtle invariant, a hidden constraint — on genuinely tricky logic.
Doesn't demand comments on self-explanatory code, and doesn't credit a
comment that only restates *what* the code already makes obvious.

**[coverage-check](skills/coverage-check/SKILL.md)** — finds
test coverage gaps in the *changed* code specifically, not overall
percentage. Rules out dead code (recommending deletion instead of a
test) and branches unreachable in the current environment before
flagging anything, then prioritizes what's left by risk — auth, data
writes, security-adjacent logic — over raw line count.

**[dep-check](skills/dep-check/SKILL.md)** — audits dependencies
the diff actually added or bumped for known vulnerabilities, license
conflicts with the project's own license, dependencies added but never
imported, and apparently abandoned packages. Runs the ecosystem's own
audit tool (`npm audit`, `pip-audit`, `cargo audit`, etc.) when one's
available rather than re-deriving vulnerability data itself.

**[doc-check](skills/doc-check/SKILL.md)** — checks whether new
settings, endpoints, tables, or non-obvious behavior changes in the diff
are reflected anywhere in the project's own standards docs (`CLAUDE.md`,
`CONTRIBUTING.md`, a `docs/` folder). Ignores purely internal refactors
with no externally-visible effect.

**[docker-check](skills/docker-check/SKILL.md)** — reviews changed
Dockerfiles, compose files and `.dockerignore`: `latest` or untagged base
images, root users, secrets passed through `ARG`/`ENV` or copied in,
layer order that reinstalls dependencies on every code change, and
missing healthchecks. Uses `hadolint` and `docker compose config` when
they're installed.

**[error-check](skills/error-check/SKILL.md)** — flags swallowed
exceptions (empty catches, bare `except: pass`), overly broad catches
that absorb unrelated bugs, inconsistent logging between similar error
paths, and error responses that leak internals (stack traces, SQL, file
paths) to external callers. Leaves deliberate, documented pass-through
alone.

**[k8s-check](skills/k8s-check/SKILL.md)** — reviews changed Kubernetes
manifests, Helm charts and Kustomize overlays, rendered first so it sees
what will be applied: unpinned images, missing resource requests, limits
and probes, root or privileged pods, plain-text secrets, and deprecated
API versions. Uses `kubeconform` and `kube-linter` when they're
installed, and never touches a cluster.

**[secrets-check](skills/secrets-check/SKILL.md)** — scans the
diff for hardcoded secrets/config values and checks for drift between an
`.env.example`-style template and the env vars actually read by code, in
either direction (an undocumented new var, or a stale entry nothing
references anymore). A lighter, config-focused complement to full secret
scanning, not a replacement for it.

**[version-check](skills/version-check/SKILL.md)** — checks that
a version bump was applied consistently everywhere a project declares
its version: manifests, source constants, Docker/Helm labels, API specs.
Recognizes a BumpCalver (`[tool.bumpcalver]`) config as the authoritative
list of tracked files for CalVer projects, instead of guessing manifest
locations generically.

### Backlog cleanup

Finds open issues in an external system, tells real problems apart from
false positives or flaky noise, and fixes what's real in reviewable
batches — keeping `TODO_TASKS.md` current on what's fixed versus
remaining.

**[actions](skills/actions/SKILL.md)** — pulls failing GitHub
Actions runs for a branch/PR via the `gh` CLI (REST API fallback if `gh`
isn't installed), isolates the actual error from the log using GitHub's
own `##[error]` annotations instead of dumping the whole run, and
classifies each failure as flaky/infra (recommend a re-run) or real
(test/lint/build) before fixing the real ones — reproducing locally with
the workflow's own command first, no more copy-pasting logs into chat.
Only the latest completed run per workflow counts, and re-runs and pushes
each wait for your yes.

**[sonar](skills/sonar/SKILL.md)** — pulls open SonarQube/
SonarCloud issues and hotspots for a branch or the whole project via the
API, classifies genuine false positives with a recorded justification
(only after user confirmation, since dismissing one is visible on the
team's shared dashboard), and fixes real issues — bugs, vulnerabilities,
code smells — in batches of roughly 10-15, testing after each.

### Issue tracking

**[issue-todo](skills/issue-todo/SKILL.md)** — converts unchecked
`TODO_TASKS.md` entries into GitHub Issues via the `gh` CLI, grouped by
category and severity (critical/high items get their own issue, medium/low
items in the same category batch into one checklist issue). Always shows
the proposed title, body, grouping, and labels and waits for confirmation
before creating anything, since opening issues is visible to the whole
team; matching labels are only ever attached if they already exist in the
repo. Converted entries stay in `TODO_TASKS.md`, marked `→ #<n>`, so the
skills that write to the list don't re-add them.

**[issue-new](skills/issue-new/SKILL.md)** — turns a plan already
worked out in conversation (a new feature, enhancement, or bug fix) into a
single titled, labeled GitHub Issue with a detailed description drawn from
that plan — same label-matching and mandatory-confirmation rules as
`issue-todo`, but drafted directly from the conversation instead of a
`TODO_TASKS.md` entry.

### Config maintenance

**[devcontainer](skills/devcontainer/SKILL.md)** — sets up a
project's devcontainer to share the host's Claude Code data, so memory,
transcripts, settings, login, and this plugin survive rebuilds and carry
between WSL/the host and the container. Bind-mounts the host's config
dir at the same absolute path, and points the
container at the host's project folder with
`CLAUDE_CODE_PROJECT_DIR_NAME` (or mounts the workspace at its host path
when the folder name is over that variable's 64-character limit).
Optionally migrates data out of the current container first, and ends
with an acceptance checklist.

### Across repos

**[fleet](skills/fleet/SKILL.md)** — works across every repo a hub
repo's `repos.yml` lists (name, GitHub `owner/name`, local clone, Python
version, which fleet repos it uses), so no repo names live in the
plugin. One skill with subcommands, so it costs one description.
`dependabot` counts open Dependabot PRs per repo, starts a `sonnet`
sub-agent for each repo that has some, and reports one table: ready,
ready with a major jump (with what its release notes say breaks),
red (with the triaged error), pending, conflicting or blocked. Green
ones are merged one at a time on your OK, and red ones get a re-run, a
rebase or a fix on its own branch and PR, also on your OK. `rollout`
and `drift` are planned.

### Libraries, connectors and usage

**[devsetgo-libs](skills/devsetgo-libs/SKILL.md)** — version-checked
guidance for DevSetGo's own libraries: pydantic-schemaforms, devsetgo_lib
(`dsg_lib`), bumpcalver, and the ai-pr-assistant GitHub Action. One
skill with a reference file per library, so a session pays for a short
description and reads only the reference for the library in use. It
compares the project's installed version with the version each reference
was written for, and checks the source when the project is newer.

**[connectors](skills/connectors/SKILL.md)** — suggests MCP servers that
would speed up work on the current project, from what it actually uses
(SDKs, compose services, config templates, issue keys, docs links). It
matches signals to official vendor servers in a curated catalog, falls
back to the official MCP registry, verifies each setup command against
the vendor's docs, and lists at most five with the reason, cost, auth,
and the exact `claude mcp add` command. It runs as a forked sub-agent on
`sonnet`, so its scanning stays out of your session, and nothing is
installed without your yes.

**[usage-report](skills/usage-report/SKILL.md)** — shows where Claude
Code's tokens go on this machine, from its own session logs: estimated
API-equivalent cost by project, model, session, sub-agent and forked
skill, cost by token type (cache reads, cache writes, output), and
Claude Code's own recorded total as a cross-check. It ends with the few
changes that would save the most, and can set a project's default
models ([Models per project](#models-per-project)). A bundled script does the counting,
so the logs never enter your session, and nothing is sent anywhere.
Prices live in `references/prices.json`, with their source and date.

**[handoff](skills/handoff/SKILL.md)** — saves the work in flight (goal,
what's done, decisions, facts the repo doesn't record, the next step) to
`TODO_TASKS.md`'s `## In progress` section, checks it by running the
tasks-context hook the way a new session would, then suggests `/clear`.
The next session starts from that section instead of resending a long
conversation on every turn, which is where most usage goes.

### Commit & release authoring

**[commit](skills/commit/SKILL.md)** — drafts a commit message
or PR title that correctly signals breaking vs feature vs fix, matching
whatever this repo's release automation actually reads (Release
Drafter's autolabeler patterns, or Conventional Commits), then creates
the commit itself. Asks once per repo (remembered via `git config`)
whether to include an AI co-author attribution trailer, and always asks
for confirmation before pushing, no matter how many times it's already
been confirmed earlier in the same session.
