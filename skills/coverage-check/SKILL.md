---
name: coverage-check
description: Identify test coverage gaps in changed code (not just overall percentage), ruling out dead code and unreachable branches first, prioritized by risk. Use standalone or as part of pr-check.
context: fork
model: sonnet
background: false
---

# Test Coverage Check

Find meaningful test coverage gaps in the *changed* code — not a general
crusade for 100% coverage.

Forked run: first read `../_shared/finding-format.md` (relative to this
skill's directory) for the scope, arguments, and how to report.

## Steps

1. Run the project's test suite with coverage enabled (e.g. `pytest --cov`,
   `go test -cover`, `jest --coverage`, or whatever this project's own test
   command is — check `CONTRIBUTING.md`/`CLAUDE.md`/CI config before
   guessing). If there's no test suite or coverage tooling, or the suite
   can't run here (it needs services or credentials, or it hangs), report
   that as a finding (see `finding-format.md`), and judge gaps by reading
   the changed code against the existing tests. Never report a failing or
   skipped suite as covered.
2. Diff coverage against the changed lines only. Intersect the coverage
   report's missing lines with the changed ranges from `git diff -U0
   <base> HEAD`. A drop in overall
   percentage is not itself a finding; an uncovered branch in a changed
   function is.
3. Before flagging a gap, rule it out:
   - **Dead code** — grep for real callers. If nothing calls it, recommend
     deletion instead of a test.
   - **Unreachable in this environment** — a branch gated by config/driver
     that can't fire locally (e.g. a cloud-only code path) isn't a gap,
     it's untestable here; note it as such rather than flagging it.
4. Prioritize remaining gaps by risk, not line count: auth, data writes,
   money/security-adjacent logic, and anything touching external state
   outweigh a large but low-stakes helper function.

## Output

A list of gaps, each with: file:line, what's untested, why it matters
(risk category), and a concrete suggestion (what test to add, or "delete —
unused" for dead code). See `../_shared/finding-format.md` for the
standalone-vs-delegated reporting convention.
