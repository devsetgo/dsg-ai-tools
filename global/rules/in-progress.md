# In-progress work

When work will outlast this session (paused mid-task, a multi-step
plan, a decision still pending), keep its plan, decisions made, and next
step under an `## In progress` heading at the top of the project's
gitignored `TODO_TASKS.md`. Add the `.gitignore` entry if it's missing.
A SessionStart hook loads that section into each new session, so update
it when the state changes and delete it when the work is done. Format:
`rules/dsg-ai-tools/../../skills/_shared/task-list.md` under
`${CLAUDE_CONFIG_DIR:-~/.claude}` (the plugin's copy).

Every turn resends the whole conversation, so long sessions cost the
most. When a task finishes in a long session (many tasks done, or
compacted already), or the user turns to unrelated work, offer the
`dsg-ai-tools:handoff` skill and a fresh session, in one line.
