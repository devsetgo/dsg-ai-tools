# Refreshing a devsetgo-libs reference

The `devsetgo-libs` skill reads one reference file per library from
`skills/devsetgo-libs/references/`. When the weekly `lib-refs` workflow
reports one as stale, or a library changes in a way its reference should
reflect, regenerate that file with this spec.

Ask Claude in this repo, for example: "Refresh the bumpcalver reference
following .github/lib-reference-spec.md, from ~/bumpcalver." It's a good
job for a sub-agent on a cheaper model: it reads a lot and returns one
file. Review the result as described at the end.

## Inputs

- The library's repo at the release being documented (a local clone on
  that tag, or the default branch right after the release).
- Sources, in order of authority: the package source; then `action.yml`
  for a GitHub Action; then the README, `docs/`, any existing AI
  guidance (`CLAUDE.md`, `ai/`, `*AI_INSTRUCTIONS*`, `docs/ai*`), the
  changelog and migration notes, and `examples/`.

## The file

Write only `skills/devsetgo-libs/references/<library>.md`, 100–220 lines
of plain Markdown, in this order:

1. `# <library>` and one line:
   `Written for version <version>. Docs: <docs URL>. Source: https://github.com/<owner>/<repo>.`
   The version must equal the release tag without any leading `v`, or
   `.github/scripts/check_lib_refs.py` will keep reporting it as stale.
   Omit `Docs:` if the project states no docs URL.
2. `## What it's for` — 2–4 sentences.
3. `## Recognize it in a project` — import names, dependency names,
   config files or workflow references.
4. `## Add it to a project` — install, extras or inputs, minimal setup.
5. `## Core usage` (or `## Configuration` for an Action) — the APIs or
   options used most, each with a short, correct example.
6. `## Gotchas` — mistakes an AI assistant would likely make: wrong
   import paths, renamed or deprecated APIs, version differences,
   surprising defaults, and any place the docs disagree with the source.
7. `## Where to look for more` — specific doc pages and source modules.

Rules:
- Every name you mention (class, function, parameter, import path,
  CLI flag, config key, action input and its default) must be verified
  against the source. When the docs disagree, follow the source and say
  so under Gotchas.
- Don't invent anything; leave out what you can't verify.
- Keep it generic: nothing about a particular application.

## Review before committing

- Check every code identifier in the file exists in the library's
  source (a scripted grep over the backticked names is enough; expect
  only example variables and prose words to miss).
- `python3 .github/scripts/check_lib_refs.py` passes.
- `.github/scripts/check_token_budget.sh` still passes (references don't
  count toward it, but a changed SKILL.md does).
