# dsg-ai-tools

A Claude Code plugin (with its own one-plugin marketplace) of reusable
skills, hooks, and global rules, installed once per user and available in
every project. Nothing in here should be
specific to any one project — if a skill needs project-specific content, that
belongs in the target project's own `CLAUDE.md`, not here.

## Conventions

- Skill names carry no prefix: the plugin namespaces them
  (`dsg-ai-tools:pr-check`). Prose may use bare names; a skill that
  invokes another of this plugin's skills uses the qualified name.
- One directory per skill under `skills/<skill-name>/`, with a `SKILL.md`
  containing YAML frontmatter (`name`, `description`) followed by the
  instructions body. Follow the existing skills for tone and structure.
- Keep skills generic and reusable. Don't bake in assumptions about a
  specific stack, team, or repo — those change per project; this repo is
  shared across all of them.
- Prefer delegating to other Claude Code skills/commands where they already
  exist (e.g. `security-review`, `code-review`) rather than reimplementing
  that logic here.
- Update the skills index in `README.md` whenever a skill is added, renamed,
  or removed.
- A `*-check` skill (a review skill that surfaces findings rather than
  performing an action) should follow `skills/_shared/finding-format.md`
  for its Output section instead of restating the standalone-vs-delegated
  convention inline — link to it. If that convention changes, it should
  only need editing in one place. It also sets `context: fork`,
  `model: sonnet` and `background: false` in its frontmatter, plus one
  body line pointing the forked sub-agent at that doc, which defines its
  scope and arguments. A fork sees no conversation, so an orchestrator
  must pass everything a check needs (base, category, docs) as
  arguments, and start independent checks in one turn. Checks are
  read-only and never give a verdict. They end with `Not applicable:
  <reason>` when they don't apply, and report a tool that couldn't run
  as a finding. The orchestrators (`pr-check`, `release-check`)
  end in `-check` but run inline, so they're exempt from the fork fields.
- Skills run inside other projects, so reference shared docs as
  `../_shared/<file>.md` (relative to the skill's directory), never
  `skills/_shared/...`. The linter enforces this.
- An orchestrator skill (e.g. `pr-check`, `release-check`)
  delegates to focused single-purpose skills rather than inlining their
  logic; only keep a check inline when it's genuinely too
  small/project-specific to reuse elsewhere (e.g. ignore-file hygiene).
- Any skill that turns findings into a worklist — an orchestrator's FAIL
  items (`pr-check`, `release-check`), or a backlog-working
  skill's open items (`sonar`) — writes to the single shared
  `TODO_TASKS.md` (in the target repo, not this one). Follow
  `skills/_shared/task-list.md`'s file/structure/cleanup convention rather
  than spawning a per-skill task file. Any new skill with a worklist added
  later should use the same file, not a new one.

- `global/rules/` holds only instructions that apply to every project —
  no stack-, team-, or repo-specific rules (those go in the target
  project's own `CLAUDE.md`). Everything there is in context on every
  turn of every session, so keep each file short; use `paths:`
  frontmatter for rules that only matter when certain files are touched.
  They load through the rules link (see Layout) rather than a
  `CLAUDE.md`, so each user's own `~/.claude/CLAUDE.md` stays theirs.

## Layout

- `skills/` — one subdirectory per skill (`SKILL.md` + any supporting files).
- `skills/_shared/` — reference docs linked from multiple skills' bodies;
  not a skill itself (no `SKILL.md`, not independently invokable).
- `agents/` — reusable subagent definitions, if/when added.
- `global/rules/` — every-project instruction files. Plugins can't ship
  always-loaded rules, so `hooks/rules-link.sh` keeps one relative
  symlink, `<config>/rules/dsg-ai-tools`, pointing at the installed
  copy's `global/rules/`, re-pointed every session because the cache
  path changes per version. It must only ever touch that one link.
- `hooks/` — `hooks.json` (the plugin's SessionStart hooks, run via
  `${CLAUDE_PLUGIN_ROOT}`), `rules-link.sh`, and `tasks-context.sh` (loads
  `TODO_TASKS.md`'s `## In progress` section). Opt-outs (`DSG_*_NO_*`)
  are checked at run time in the scripts. Hooks must never block or fail
  a session: keep network calls in detached background jobs, and keep
  output small, because it lands in every session's context.
- `mcp/` — the plugin's MCP servers: `servers.json` (referenced from
  `plugin.json`'s `mcpServers`; not a root `.mcp.json`, which would also
  become this repo's own project MCP config), `github-headers.sh` (the
  GitHub server's `headersHelper`: reuses the user's GitHub login, stores
  nothing), `sonarqube.sh` and `dockerhub.sh` (run pinned Docker images;
  tokens come from sensitive plugin options and reach docker by name
  only), and `kubernetes.sh` (runs the pinned `kubernetes-mcp-server`
  via npx/uvx with `kubernetes/config.toml`: read-only, Secrets denied;
  `k8s_mode` adds the `no-delete/` or `full/` drop-in). Claude Code
  passes neither plugin options nor a server's `env` block to an HTTP
  server's `headersHelper`, so GitHub settings are plain `DSG_GITHUB_*`
  env vars. Every wrapper fails fast with a one-line reason (no token,
  no Docker, no kubeconfig) rather than starting a broken server.
- `.claude-plugin/` — `plugin.json` (its `version` must equal `VERSION`;
  the linter checks) and `marketplace.json` (plugin source `./`).
- `VERSION` + `bumpcalver.toml` — the current release version and the
  BumpCalver config that bumps it and `plugin.json` (see Repo automation).
- `install.sh` — runs `claude plugin install` from the marketplace (user
  scope), turns on its `autoUpdate`, links the global rules right away
  via `rules-link.sh`, and sets the opt-in `CLAUDE_CODE_SUBAGENT_MODEL`
  from `DSG_SUBAGENT_MODEL` (via `scripts/settings_json.py`, which edits
  one settings.json key and leaves the rest). `DSG_MARKETPLACE_SOURCE`
  points it at a local clone for development. Run by VS Code's dotfiles
  feature; must stay safe to re-run.
- `.claude/CLAUDE.md` — this file. It's here rather than at the root
  because a plugin-root `CLAUDE.md` fails `plugin validate --strict`.

## Repo automation

- `.github/workflows/skill-lint.yml` — `check_skills.py` validates:
  - every `skills/*/SKILL.md` has `name`/one-line `description`
    frontmatter matching its directory;
  - `*-check` skills (except the orchestrators) carry the fork fields
    and the `finding-format.md` pointer;
  - shared-doc references are `../_shared/...` and resolve;
  - `README.md`'s skill table matches `skills/`, and its relative links
    and `#anchors` resolve;
  - `plugin.json`'s version matches `VERSION`, and every script
    `hooks.json` or `mcp/servers.json` runs exists and is executable.

  A second job installs the Claude Code CLI (no API key: plugin commands
  make no model calls) and runs `claude plugin validate --strict .`,
  then `test_install.sh` (the real CLI installing this checkout into
  throwaway HOMEs, plus `rules-link.sh` cases) and
  `test_tasks_context.sh` (sample `TODO_TASKS.md` files) and
  `test_mcp.sh` (the `mcp/` scripts against fake `gh`, `docker`,
  `npx` and `uvx`) and `test_usage_report.py` (the usage-report script
  against made-up session logs with known costs), then `check_token_budget.sh`: fails when `claude plugin details`
  reports an always-on cost (mostly skill descriptions, paid by every
  session in every project) over `DSG_TOKEN_BUDGET` (default 2000). Keep
  descriptions tight; raise the budget only deliberately, in the PR that
  needs it.
- `.github/workflows/lib-refs.yml` — weekly (and on demand), runs
  `check_lib_refs.py`: fails when a `skills/devsetgo-libs/references/*.md`
  file's "Written for version" is behind its library's latest GitHub
  release. Refresh a stale one by following `.github/lib-reference-spec.md`.
  Not run on PRs, since it depends on other repos' releases.
- `.github/dependabot.yml` — one grouped weekly PR into `dev` bumping
  the workflows' actions, titled `ci:` and labeled `github actions`.
  It can't see the other pins, so bump those by hand: the CLI in
  `skill-lint.yml`, and the connector versions in `mcp/sonarqube.sh`,
  `mcp/dockerhub.sh` (a digest) and `mcp/kubernetes.sh`.
- `.github/workflows/pins.yml` — weekly (and on demand), runs
  `check_pins.py`: fails when one of those hand pins is behind upstream
  (npm `latest`; for a Docker image, a different digest from its
  `latest` tag). It reads each pin from the file that holds it, so a
  new hand pin only needs a line in its `CHECKS` list. Not run on PRs.
- `.github/workflows/release-drafter.yml` +
  `.github/release-drafter.yml` — drafts a categorized changelog from
  merged PRs, visible in the GitHub Releases tab.
  PR titles in Conventional Commits style (`feat:`, `fix:`, `chore:`,
  etc.) get autolabeled correctly regardless of branch name; see the
  `commit` skill for drafting those. Since Release Drafter v7 the
  autolabeler is a separate `release-drafter/autolabeler` action, run as
  its own job on `pull_request` (including `edited`, so a retitle
  relabels), skipping fork PRs; the drafter job only runs on push to
  `main`. Not `pull_request_target`: GitHub blocks it on public repos by
  default, which shows only as a `startup_failure` (the reason is an
  annotation on the run page). Keep the
  `title:` autolabeler rules — PRs here come from `dev`, so `branch:`
  rules alone never match.
- Releases follow the same flow as the other devsetgo projects, with no
  release workflow. Versioning is CalVer via BumpCalver (`YYYY.MM.DD.N`;
  the build number counts releases that UTC day), never SemVer.
  1. Run `release-check`.
  2. On `dev`, run `bumpcalver --build`. It rewrites `VERSION` and
     `.claude-plugin/plugin.json`.
  3. Merge that as a "Prepare release `<version>`" PR.
  4. Publish the Release Drafter draft with exactly that version as its
     tag. The tag is bare, with no `v`, and must match `VERSION`.

  Installs track `main`: marketplace auto-update installs a new version
  once a bumped `plugin.json` reaches it.
- `.github/workflows/ai_pr_assistant.yml` — runs `devsetgo/ai-pr-assistant`
  (OpenAI, `OPENAI_API_KEY` repo secret) to fill in PR descriptions
  ("smart": keeps a good one, extends or replaces a thin one), titles,
  labels, and breaking-change flags. It's tuned not to fight Release
  Drafter's title-based autolabeler: titles are only suggested in the
  action log, never applied (`smart` rewrote a correct `ci:` title into
  unprefixed prose), labels come from Release
  Drafter's category labels and are only added to an unlabeled PR, and
  the action's `breaking-change` label is mapped in
  `release-drafter.yml`. Keep those in sync if either side's labels
  change. It follows the fleet's standard ai-pr-assistant workflow
  (pinned release tag, no `continue-on-error`) except for those three
  inputs, which are marked in the file.
- Workflow: changes go on `dev`, opened as a PR into `main` (see
  `pr-check`/`release-check` for the review gates to run against
  that PR before merging).
