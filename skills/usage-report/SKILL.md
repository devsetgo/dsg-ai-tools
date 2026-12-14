---
name: usage-report
description: Report Claude Code token use and API-equivalent cost from local session logs, by project, model, session, sub-agent and skill, with the biggest savings to make. Use to see where usage goes or to check that cost controls work.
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

## Limits

- Inline skills run in the main session's context, so the report counts
  their invocations but can't separate their cost. Forked skills
  (`context: fork`) and sub-agents are costed exactly.
- Only this machine's logs are read. A devcontainer that shares
  `~/.claude` (see the `devcontainer` skill) writes to the same logs;
  other machines don't.
- Claude Code deletes old session logs (the `cleanupPeriodDays` setting,
  30 days by default), which limits how far back the report can go.
