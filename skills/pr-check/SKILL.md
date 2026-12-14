---
name: pr-check
description: Run a pre-PR standards review — test coverage gaps, security, documentation freshness, comment quality, schema-migration coverage, ignore-file hygiene, dependency audit, error handling, secrets/config drift, changelog freshness, API contract breakage, and Docker/Kubernetes config. Use before opening a PR. For cutting an actual release, use `release-check` instead.
---

# PR Readiness Check

A standards gate to run before opening a PR, scoped to the current diff.
For the separate moment of cutting a release — which should look at
everything accumulated since the last tag, not just one diff — use the
`release-check` skill instead. It combines delegated review (existing
Claude Code skills) with a handful of checks that are typically
project-specific. Report a pass/fail/n-a summary, then turn any failures
into `TODO_TASKS.md` entries to work through one at a time. Don't fix
anything automatically unless asked; this produces a worklist, not an
auto-fixer.

## Before running any checks

Look for this project's own standards docs (commonly named `CLAUDE.md`,
`CONTRIBUTING.md`, `PROJECT_STATUS.md`, or similar) and read them first.
Project-specific conventions found there (test safety rules, naming
patterns, what "done" means for this repo) take precedence over the
generic guidance below.

## How delegated checks run

The focused `*-check` skills run as forked sub-agents on `sonnet`
(set in their own frontmatter; see `../_shared/finding-format.md`,
relative to this skill's directory). Each one checks the diff in its own
context, and only its findings come back here. That keeps their diffs
and grep output out of this session.

- **Before delegating,** record:
  - The base: `git merge-base HEAD origin/<default>`, worked out as the
    standalone case in `finding-format.md` describes (including the
    fallback when there's no `origin` remote).
  - The paths of the standards docs found above.
- **Use the plugin-qualified name** for every Skill call to this
  plugin's skills: `dsg-ai-tools:<name>`, e.g. `dsg-ai-tools:coverage-check`.
  This file names them bare for readability.
- **Invoke each `*-check`** with the arguments `delegated-from=pr-check
  base=<sha> category="<checklist item name>" docs=<comma-separated
  paths>`. A forked check can't see this conversation, so anything it
  needs has to be in those arguments.
- **Start all the delegated `*-check` skills in one turn,** as
  several Skill calls in a single message, so they don't run one after
  another. Then do the inline items (6, 7) and the built-in
  `security-review` and `code-review` delegations. Those last two run as
  they always have.
- **Take each check's findings as returned.** Don't redo its work inline
  to double-check it, because that pulls the noise back in.
  - A check that ends with `Not applicable: <reason>` is `N/A`.
  - A finding like `<tool> not run: <reason>` is a `FAIL`, never a
    `PASS`.
  - If a check fails or returns nothing usable, invoke it once more. If
    it fails again, report that item as `FAIL` with "check didn't
    complete".

## Checklist

1. **Test coverage gaps** — delegate to the `coverage-check` skill.

2. **Security** — delegate to the `security-review` skill/command if
   available in this environment; otherwise perform a manual pass for the
   OWASP-top-10-shaped issues (injection, auth bypass, secrets in code,
   unsafe deserialization, SSRF, etc.) on the changed files.

3. **Correctness / simplification** — delegate to the `code-review`
   skill/command if available; otherwise review the diff directly for
   correctness bugs and obvious simplification opportunities.

4. **Documentation freshness** — delegate to the `doc-check` skill.

5. **Comment coverage** — delegate to the `comment-check` skill.

6. **Schema/migration coverage** — if this project uses a migration tool
   (Alembic, Django migrations, Prisma, etc.) and the diff changes a
   database schema, confirm a migration was generated/committed for it.
   If the project has no migration tooling yet (e.g. a dev-only
   create-tables-on-boot pattern), note that this check is only
   meaningful once real migrations exist — don't fail the check on a
   project that hasn't adopted migrations yet.

7. **Ignore-file hygiene** — check whether the diff introduces new
   generated artifacts, local-only files, or secrets-adjacent files that
   `.gitignore`/`.dockerignore` don't yet cover.

8. **Dependency audit** — delegate to the `dep-check` skill.

9. **Error handling** — delegate to the `error-check` skill.

10. **Secrets & config drift** — delegate to the `secrets-check` skill.

11. **Changelog freshness** — delegate to the `changelog-check` skill.
    Expect `Not applicable` on repos using Release Drafter or similar
    automation; that's correct behavior, not a skipped check.

12. **API contract breakage** — delegate to the `api-check`
    skill. `FAIL` only on a `BREAKING` finding; `NON-BREAKING` items are
    informational. `N/A` if the diff doesn't touch a public API/schema/
    library contract.

13. **Docker config** — delegate to the `docker-check` skill, but only
    when the diff touches a Dockerfile, compose file or `.dockerignore`.
    Otherwise mark it `N/A` without starting the check.

14. **Kubernetes config** — delegate to the `k8s-check` skill, but only
    when the diff touches Kubernetes manifests, a Helm chart or
    Kustomize files. Otherwise mark it `N/A` without starting the check.

Once the PR is ready to commit, use the separate `commit` skill
to draft the commit message/PR title — it's a drafting step, not a
pass/fail item, so it isn't part of this checklist.

## Output format

First, report each of the 14 items as one line: `PASS` / `FAIL` / `N/A`
plus a one-sentence reason. This summary is printed to the conversation,
not the task list file.

Then merge findings into the shared `TODO_TASKS.md` worklist — see
`../_shared/task-list.md` for the file location, structure, dedup
rules, and the cleanup pass to run every time (including runs with zero
new findings). Tag each item `[pr-check, <date>, <severity>]` per that
convention. Defer to a delegated check's own severity call when it makes
one (e.g. `dep-check`'s vulnerability severity, `api-check`'s
breaking/non-breaking classification); otherwise default by kind:
secrets/security findings → `critical`, broken functionality or a breaking
contract change → `high`, missing test coverage, error-handling gaps, or
container/Kubernetes config issues → `medium`, docs/comments/ignore-file
hygiene → `low`.

After updating the file, stop — don't start fixing issues unless asked.
Findings are meant to be worked through one at a time (with the user, or
in a follow-up turn): pick an item, fix it, re-run the relevant check to
confirm, then check it off (`- [x]`). Don't batch-fix the whole list in
one pass.
