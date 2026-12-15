---
name: usage-report
description: Report Claude Code token use and API-equivalent cost from local session logs, by project, model, session, sub-agent and skill, with the biggest savings to make, and set a project's default models. Use to see where usage goes, to check that cost controls work, or to pick models per project.
---

# Usage Report

Measures where Claude Code's tokens go on this machine, so cost control
is based on numbers rather than guesses. Everything comes from Claude
Code's own session logs under `<config>/projects/` (`CLAUDE_CONFIG_DIR`
or `~/.claude`). Nothing is sent anywhere.

## Steps

1. Run the script from this skill's directory. Pass along what the user
   asked for: a period (`--days N`, default 30, or `--since
   YYYY-MM-DD`), one project (`--project <text in its path>`), or more
   rows (`--top N`).

   ```sh
   python3 <this skill's directory>/scripts/usage_report.py [options]
   ```

   Run it as is: don't read the session logs yourself, because the
   script exists to keep them out of this conversation.
2. Show the report as printed. Its cost is API-equivalent at the prices
   in `references/prices.json`. On a Pro or Max plan it measures use of
   the plan's limits, not a bill; say so once.
3. If the report lists unpriced models, or `prices.json`'s `_as_of` date
   is more than about three months old, say that the estimate may be
   off and that the prices need refreshing from the `_source` page.
4. End with at most five recommendations, biggest saving first. Each
   one names the line of the report that supports it (a session, a
   share, a number) and says what to do. Use the signals below, and
   skip any that the numbers don't support.
5. If the user asks for a project's default models, or a recommendation
   calls for them, set them as described in
   [Per-project models](#per-project-models).

## Reading the report

- **Cache reads are the largest share, and the average prompt is large**
  (over about 100k tokens). Every call resends the whole conversation,
  so long sessions cost more per step. Start a new session (or `/clear`)
  between unrelated tasks, and keep the plan in `TODO_TASKS.md`'s
  `## In progress` section so the next session picks it up. Name the
  top sessions with the largest average prompt.
- **1-hour cache writes are a large share.** Each rewrite of the cached
  prefix pays the 2x write price: compaction, switching model mid-session,
  changing MCP servers or tools mid-session, or coming back after more
  than an hour. Suggest fewer of those, and finishing a task before a
  long break.
- **The main session does nearly all the spending, on the most expensive
  model.** Reading-heavy work (log triage, broad searches, bulk edits)
  belongs in sub-agents on a cheaper model, per the task-routing rule;
  `CLAUDE_CODE_SUBAGENT_MODEL` sets their default. Point to the sessions
  where that applies.
- **Output is a large share.** Output includes thinking. Lower effort
  for routine work; keep high effort for hard problems.
- **A sub-agent or forked skill costs much more per run than the rest.**
  Name it, and suggest narrowing what it reads or giving it a cheaper
  model.
- **The estimate and Claude Code's own total differ by more than about
  15%.** Claude Code's total is saved only now and then, so it reads
  low for a session still running. It also counts calls the logs don't
  keep, such as compaction summaries, so it reads high for sessions
  that compacted often. Mention a large gap only if it changes a
  recommendation.

## Per-project models

Two settings choose a project's models:

- `model`: the main session's model.
- `env.CLAUDE_CODE_SUBAGENT_MODEL`: the model for sub-agents that don't
  name one. A model named per call or in an agent's definition still
  wins, so forked `*-check` skills keep `model: sonnet`. It doesn't
  change the built-in Explore and Plan agents, and forks always use the
  main model.

1. Base the proposal on the project's row in "Models by project" (run
   with `--project <text in its path>` if it isn't listed). Suggest
   aliases (`opus`, `sonnet`, `haiku`), which follow new releases,
   rather than dated model IDs.
   - Main session: keep `opus` for design, debugging and unfamiliar
     code. Suggest `sonnet` for a project whose work is mostly routine,
     such as docs, small edits or config.
   - Sub-agents: `sonnet` by default, or `haiku` when delegated work there
     is purely mechanical. Suggest one when "Delegated" is low, so
     delegating becomes cheap.
2. Show the user the values and the file before writing anything. The
   file is `<project>/.claude/settings.local.json`, which is personal and
   not committed. Use the shared `.claude/settings.json` only if the user
   asks to set the models for everyone on the project.
3. Write each approved value with the plugin's settings helper. It
   changes only the named key and leaves a file it can't parse
   untouched (exit 3):

   ```sh
   python3 <this skill's directory>/../../scripts/settings_json.py set <project>/.claude/settings.local.json model '"sonnet"'
   python3 <this skill's directory>/../../scripts/settings_json.py set <project>/.claude/settings.local.json env.CLAUDE_CODE_SUBAGENT_MODEL '"haiku"'
   ```

   `unset <file> <key>` removes a setting again. If you write
   `settings.local.json`, check that git ignores it (`git check-ignore`).
   If it doesn't, add it to `.gitignore`.
4. Say that the change applies from the next session in that project.
   `/model` or `--model` still overrides it for one session. Local
   settings override the shared project file, which overrides
   `~/.claude/settings.json`.

## Limits

- Inline skills run in the main session's context, so the report counts
  their invocations but can't separate their cost. Forked skills
  (`context: fork`) and sub-agents are costed exactly.
- Only this machine's logs are read. A devcontainer that shares
  `~/.claude` (see the `devcontainer` skill) writes to the same logs;
  other machines don't.
- Claude Code deletes old session logs (the `cleanupPeriodDays` setting,
  30 days by default), which limits how far back the report can go.
