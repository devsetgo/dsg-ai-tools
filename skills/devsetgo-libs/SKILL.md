---
name: devsetgo-libs
description: Correct usage of DevSetGo's libraries — pydantic-schemaforms, devsetgo_lib (dsg_lib), bumpcalver, and the ai-pr-assistant GitHub Action. Use when code imports or configures one of them, or when adding one to a project.
---

# DevSetGo libraries

Version-checked guidance for four libraries, one reference file each.
Read only the file for the library at hand; each one costs context.

| Library | Recognize it by | Reference |
|---|---|---|
| pydantic-schemaforms | `import pydantic_schemaforms` / `from pydantic_schemaforms ...`; dependency `pydantic-schemaforms` | [references/pydantic-schemaforms.md](references/pydantic-schemaforms.md) |
| devsetgo_lib | `import dsg_lib` / `from dsg_lib ...`; dependency `devsetgo-lib` or `devsetgo_lib` | [references/devsetgo-lib.md](references/devsetgo-lib.md) |
| bumpcalver | `[tool.bumpcalver]` in `pyproject.toml`, a `bumpcalver.toml`, or `bumpcalver` as a dependency | [references/bumpcalver.md](references/bumpcalver.md) |
| ai-pr-assistant | `uses: devsetgo/ai-pr-assistant@...` in `.github/workflows/` | [references/ai-pr-assistant.md](references/ai-pr-assistant.md) |

## Steps

1. **Identify the library** from the code you're working on or the
   user's request, using the table above. If none of them is involved,
   this skill doesn't apply.
2. **Read its reference file.** Each starts with the version it was
   written for.
3. **Check the version the project actually uses**: the installed
   package (`pip show <name>`, or the lock file), or the `@ref` in the
   workflow for ai-pr-assistant.
   - Same or older minor/date version than the reference: follow the
     reference, but don't use an API the reference marks as newer than
     the project's version.
   - Newer than the reference: the reference may be stale. Where it
     matters, confirm a name or signature against the installed
     package's source, or the library's docs or changelog, before relying
     on it, and say so.
4. **Prefer the library's own helpers** over reimplementing what it
   already provides; the reference lists the main ones.
5. **Adding one to a project:** follow the reference's "Add it" section,
   including extras and config, and pin a version the way the project
   pins its other dependencies.

If a reference turns out to be wrong for the version in use, tell the
user what differed, so the reference in the dsg-ai-tools plugin can be
fixed.
