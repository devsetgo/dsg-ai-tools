# bumpcalver

Written for version 2026.10.18.1. Docs: https://devsetgo.github.io/bumpcalver/. Source: https://github.com/devsetgo/bumpcalver.

## What it's for

BumpCalver is a Python CLI (`bumpcalver`) that computes a calendar-based
version (for example `2026.10.18.003`) and writes it into every file in a
project that carries a version string. It can count builds per day, add
pre-release suffixes, mix a semver prefix with the date (hybrid), optionally
create a git tag and commit, and undo a bump. It is configured by a TOML
file, not imported as a library.

## Recognize it in a project

- A `[tool.bumpcalver]` table (plus `[[tool.bumpcalver.file]]` entries) in `pyproject.toml`.
- A standalone `bumpcalver.toml` with top-level keys and `[[file]]` entries.
- `bumpcalver` in dependencies or dev-dependencies, or `pip install bumpcalver` in CI/Makefile/docs.
- `bumpcalver-history.json` and a `.bumpcalver/` directory (backups) in the repo root or `.gitignore`.

## Add it to a project

```bash
pip install bumpcalver        # Python >= 3.10; installs the `bumpcalver` command
```

Config location: `pyproject.toml` is used if it exists, otherwise `bumpcalver.toml`.
The two forms nest differently.

```toml
# pyproject.toml
[tool.bumpcalver]
version_format = "{current_date}.{build_count:03}"
date_format = "%Y.%m.%d"
timezone = "UTC"
git_tag = false
auto_commit = false

[[tool.bumpcalver.file]]
path = "src/mypkg/__init__.py"
file_type = "python"
variable = "__version__"
```

```toml
# bumpcalver.toml (flat: no "tool.bumpcalver" prefix)
version_format = "{current_date}.{build_count:03}"
date_format = "%Y.%m.%d"
timezone = "UTC"

[[file]]
path = "VERSION"
file_type = "text"
```

Every target file must already contain a version value in the right shape:
bumpcalver replaces existing values, it never creates files or inserts keys.
Add to `.gitignore`:

```gitignore
.bumpcalver/
bumpcalver-history.json
```

Verify before the first real run: `bumpcalver --build --dry-run`.

## Core usage

```bash
bumpcalver                      # date-only version (no build counter)
bumpcalver --build              # use {build_count}: increments within one date, resets on a new date
bumpcalver --build --dry-run    # preview; writes nothing, no git
bumpcalver --build --json 2>/dev/null | jq -r .version   # one JSON object on stdout, logs on stderr
bumpcalver --build --timezone UTC          # override config timezone
bumpcalver --build --git-tag --auto-commit # override config (also --no-git-tag / --no-auto-commit)
bumpcalver --config-file path/to/bumpcalver.toml   # or env BUMPCALVER_CONFIG
bumpcalver --list-history       # recent operations
bumpcalver --undo               # undo latest bump (restores backups; reverts its git tag/commit)
bumpcalver --undo-id <id>       # undo a specific operation
bumpcalver --version            # also -V
```

Pre-release suffixes (at most one of the four per run; combine with `--build`):

```bash
bumpcalver --build --beta       # 2026.10.18.003.beta   (config: beta_format, default ".beta")
bumpcalver --build --rc         # ... .rc               (config: rc_format, default ".rc")
bumpcalver --build --release    # ... .release          (config: release_format, default ".release")
bumpcalver --build --custom dev # appends ".dev"
```

A suffix format may hold a counter placeholder, for example
`beta_format = ".beta{n}"`; the count increments if the current version in the
first file has the same base and prefix, else starts at 1.

Hybrid semver + calendar: put `{major}`, `{minor}`, `{patch}` in `version_format`
and integer `major`/`minor`/`patch` keys in the config.

```toml
version_format = "{major}.{minor}.{current_date}.{build_count}"
date_format = "%y%m%d"
major = 1
minor = 0
```

`bumpcalver --bump major|minor|patch --build` increments that component
(resetting lower ones) and rewrites those integers in the config file.

Config keys (top level of `[tool.bumpcalver]` or of `bumpcalver.toml`), defaults:

| key | default |
|---|---|
| `version_format` | `"{current_date}-{build_count:03}"` |
| `date_format` | `"%Y.%m.%d"` (strftime; also `%q` = quarter 1-4, e.g. `"%y.Q%q"`) |
| `timezone` | `"America/New_York"` (IANA name) |
| `git_tag`, `auto_commit` | `false`, `false` |
| `major`, `minor`, `patch` | `0` |
| `beta_format`, `rc_format`, `release_format` | `".beta"`, `".rc"`, `".release"` |
| `[changelog]` | `enabled=false`, `path="CHANGELOG.md"`, `heading="## Latest Changes"`, `ai_provider="none"` (`"openai"` allowed), `ai_model` |

Changelog flags: `--update-changelog/--no-update-changelog`, `--changelog-ai-provider none|openai`, `--changelog-ai-model`.

`[[file]]` entries: `path` and `file_type` are always needed; other keys per type.
Optional on any entry: `version_standard = "python"` (PEP 440-normalizes the value written; any other value is a passthrough).

| `file_type` | per-type key | `variable` means |
|---|---|---|
| `python` | `variable` | assignment name, e.g. `__version__` |
| `toml` | `variable` | dot path, e.g. `project.version` |
| `yaml` | `variable` | dot path, e.g. `configuration.version` |
| `json` | `variable` | plain top-level key only, e.g. `version` |
| `xml` | `variable` | ElementTree `find()` path, e.g. `metadata/version` |
| `dockerfile` | `variable` + `directive = "ARG"` or `"ENV"` | variable name |
| `makefile` | `variable` | variable name, e.g. `APP_VERSION` |
| `properties` | `variable` | key in `key=value` file |
| `env` | `variable` | key in a `.env` file |
| `setup.cfg` | `variable` | `section.key` or a bare key |
| `text` | none | ignored; the whole file is the version |
| `regex` | `pattern` | unused; `pattern` needs exactly one capture group, e.g. `pattern = 'VERSION = "(.+?)"'` |

Third-party handlers can add file types via the `bumpcalver.handlers` entry-point group.

```toml
[[tool.bumpcalver.file]]
path = "Dockerfile"
file_type = "dockerfile"
variable = "VERSION"
directive = "ARG"
```

## Gotchas

- Nesting: `[[tool.bumpcalver.file]]` in a standalone `bumpcalver.toml` (or `[[file]]` in pyproject) silently yields no files. The tool prints "No files specified in the configuration."
- If `pyproject.toml` exists in the directory, `bumpcalver.toml` is ignored, even when pyproject has no `[tool.bumpcalver]` table.
- The key is `file_type`, not `type`. Valid values are exactly the twelve above (plus plugins). An unknown value fails at handler lookup.
- The build counter is read from the FIRST `[[file]]` entry only, and the version there must parse against `version_format`/`date_format`. Put the most reliable file first. A mismatch prints a message and restarts the count at 1. The count resets to 1 whenever the formatted date differs from today's.
- `--build` is required for `{build_count}`; without it the date-only version is used and `{build_count}` is never filled in.
- Timezone decides "today": the default is `America/New_York`, so a bump late in the evening in UTC-5 can carry yesterday's UTC date and vice versa. Pin `timezone` explicitly (e.g. `"UTC"`); an unknown name silently falls back to the default with a printed warning.
- `{build_count:03}` pads to at least 3 digits; Python version normalization (`version_standard = "python"`) strips leading zeros, so a file using it will not equal one that does not.
- Git: `git_tag` and `auto_commit` both default to false. `auto_commit` only acts when `git_tag` is also true; it then stages the updated files and commits `Bump version to <v>` before tagging. Tag name is the bare version (no `v`). Git failures are swallowed (printed, run still succeeds), and an existing tag is skipped.
- No-op guard: if every file already holds the computed version, nothing is written, no backup, no tag.
- `--beta/--rc/--release/--custom` are mutually exclusive. The `--help` text says `-beta`, but the real separator comes from the `*_format` keys (default dot-prefixed).
- Undo flags cannot be combined with bump options, `--dry-run`, `--config-file` or `--json`. History and backups live in the current directory (or the config file's directory on a bump), so run undo from the project root.
- `--bump` edits `major`/`minor`/`patch` lines in `pyproject.toml`/`bumpcalver.toml` by regex, so they must be plain `key = <int>` lines.
- `json` takes no dot paths; `toml`/`yaml` do. XML loses comments that sit before the root element on write.
- Version-specific: in 2026.5.24.1 `file_type = "text"` files were backed up but not rewritten. The current source rewrites them (content becomes `<version>\n`); use 2026.10.18.1 or later when relying on `text`.

## Where to look for more

- Docs (https://devsetgo.github.io/bumpcalver/): `quickstart`, `cli-reference`, `calendar-versioning-guide`, `hybrid-versioning-guide`, `timezones`, `undo`, `development-guide` (custom handlers), `ai-instructions`.
- Repo `examples/`: sample configs per file type (Dockerfile, package.json, Cargo.toml, setup.cfg, version.rb, ...).
- Source in `src/bumpcalver/`: `cli.py` (flags and flow), `config.py` (keys and defaults), `handlers.py` (file types, `_HANDLER_REGISTRY`), `utils.py` (formats, build count, suffixes), `git_utils.py`, `backup_utils.py` and `undo_utils.py`, `changelog.py`.
- `python -m bumpcalver.ai_instructions generic` prints guidance bundled with the installed version.
