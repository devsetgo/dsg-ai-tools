---
name: handoff
description: Save the work in flight to TODO_TASKS.md's In progress section so a fresh session picks it up, then suggest /clear. Use when a task ends in a long session, before switching to unrelated work, or before a break.
---

# Handoff

Every turn resends the whole conversation, so a long session costs more
per step than a fresh one (see the `usage-report` skill: cache reads of
large prompts are usually the biggest cost). This skill writes down what
the next session needs, so the user can `/clear` or start a new session
without re-explaining anything. The `tasks-context` SessionStart hook
loads that section into every new session in this project.

Run it in the main session: it needs this conversation, so never fork it
or hand it to a sub-agent.

## Steps

1. **Collect what's in flight**, from this conversation:
   - the goal, in the user's words where they gave them
   - what's done, with pointers: branch, commits, PR and issue numbers,
     files
   - decisions made and why, so the next session doesn't reopen them
   - facts learned that the repo doesn't record (a tool's quirk, a
     limit, what was tried and failed)
   - the next step, specific enough to start on; open questions and
     anything waiting on the user
   - anything still running: background tasks, watches, CI runs. A new
     session can't see them, so say what to check instead (for example,
     the PR's checks).

   Leave out what git, the code, `CLAUDE.md` or the rest of
   `TODO_TASKS.md` already records, and the history of how you got here.
2. **Write the section.** Follow the In progress format in
   `../_shared/task-list.md`, relative to this skill's directory:
   `TODO_TASKS.md` in the project root, with `## In progress` directly
   under the `# TODO Tasks` title. Replace the section's old content
   rather than appending to it, merging in anything from it that's still
   true. Leave every other section alone. Keep it under about 40 lines
   (the hook stops at 80), as short notes under bold labels such as
   **Goal**, **Done**, **Decisions**, **Facts**, **Next** and **Waiting
   on**. Make sure `.gitignore` covers `TODO_TASKS.md`.

   If nothing is in flight, delete the section instead, and say that a
   fresh session needs no handoff.
3. **Check what the next session will get.** Run the hook as a new
   session would and read its output:

   ```sh
   CLAUDE_PROJECT_DIR="$PWD" bash <this skill's directory>/../../hooks/tasks-context.sh
   ```

   If it prints nothing, is truncated, or leaves out the next step, fix
   the section and run it again.
4. **Hand over.** Tell the user, in a few lines:
   - that the state is saved, and what the next step is
   - that `/clear` (or a new session in this project) continues from it
     at a fraction of the cost per turn
   - anything they must do first, such as merging a PR or checking a
     background job

   Don't run `/clear` yourself, and don't commit `TODO_TASKS.md`: it's a
   local file.
