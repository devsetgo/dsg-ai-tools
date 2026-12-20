# ai-pr-assistant

Written for version 26.12.06-003. Docs: https://devsetgo.github.io/ai-pr-assistant/. Source: https://github.com/devsetgo/ai-pr-assistant.

## What it's for

A Docker-based GitHub Action that reads a pull request's diff and uses an LLM (OpenAI, Azure OpenAI, or Claude via the direct Anthropic API) to fill in the PR description. Optionally it also proposes or applies a better title, picks labels from an allowed list, and flags likely breaking changes. Every extra feature is opt-in; by default it only fills a blank description. It is a heuristic helper: breaking-change detection is judged by the model from the diff alone.

## Recognize it in a project

Look in `.github/workflows/*.yml` for a step like:

```yaml
- uses: devsetgo/ai-pr-assistant@v26.12.06-003   # a release tag, or @main
```

It was previously published as `devsetgo/openai-pr-description` (GitHub redirects the old name) and is a fork-descendant of `platisd/openai-pr-description`; both older names use the same input names.

Releases use CalVer `YY.MM.DD-NNN` (this one is `26.12.06-003`). Each release is tagged with exactly that version, bare, and also as `v<version>` (for example `26.12.06-003` and `v26.12.06-003`). There is no floating `v1` tag. Pin to a final release tag for reproducible runs, or use `@main` for the latest. Don't pin to beta or rc tags. Check the Releases page for the newest tag rather than trusting the one in an existing workflow.

## Add it to a repository

1. Create an API key at the provider and store it as a repository secret (`OPENAI_API_KEY` for OpenAI, `ANTHROPIC_API_KEY` for Claude).
2. Add `.github/workflows/ai-pr-assistant.yml`:

```yaml
name: AI PR Assistant

on:
  pull_request:
    types: [opened, synchronize, reopened]

permissions:
  contents: read
  pull-requests: write
  issues: write          # needed for labels and breaking-change detection

jobs:
  ai-pr-assistant:
    runs-on: ubuntu-latest
    # Dependabot and fork PRs get no repository secrets, so skip Dependabot.
    if: github.actor != 'dependabot[bot]'
    steps:
      - uses: devsetgo/ai-pr-assistant@v26.12.06-003
        with:
          github_token: ${{ secrets.GITHUB_TOKEN }}
          openai_api_key: ${{ secrets.OPENAI_API_KEY }}
```

For Claude, replace the key line with:

```yaml
          provider: anthropic
          anthropic_api_key: ${{ secrets.ANTHROPIC_API_KEY }}
```

The action works through the GitHub API, so the repository doesn't have to be checked out. The Release Drafter example workflow still has an `actions/checkout` step; it isn't required by the action.

When the secret isn't set, `${{ secrets.X }}` expands to an empty string. The action then exits with an error ("fails early with a clear message") because the selected provider's key is empty. The step is red, not skipped. To make a missing secret a silent no-op, add `continue-on-error: true` to the step, as the example workflow does. An unknown `provider` value also fails the run.

## Configuration

Defaults below are copied from `action.yml`. All inputs are strings in YAML, so quote numbers when in doubt. The action has no declared outputs.

Required and provider:

| Input | Default | Notes |
| --- | --- | --- |
| `github_token` | (required) | Pass `${{ secrets.GITHUB_TOKEN }}`. |
| `provider` | `openai` | `openai` (also Azure OpenAI) or `anthropic`. |
| `openai_api_key` | `''` | Needed when `provider` is `openai`. |
| `anthropic_api_key` | `''` | Needed when `provider` is `anthropic`. |
| `openai_model` | `gpt-6.1-terra` | Any chat/completions-compatible model. |
| `anthropic_model` | `claude-haiku-5-5` | Ignored unless `provider: anthropic`. |
| `azure_endpoint` | `''` | Setting it switches OpenAI to Azure. |
| `azure_openai_api_version` | `''` | Azure only. |

Behavior:

| Input | Default | Notes |
| --- | --- | --- |
| `overwrite_description` | `never` | `never` fills only a blank description; `always` regenerates each run; `smart` lets the model keep, extend or replace the existing one. `true`/`false` still work as `always`/`never`. |
| `description_style` | `rich` | `rich` (emoji headings, callouts) or `plain`. Structured mode only. |
| `generate_title` | `false` | Ask the model for a better title. |
| `overwrite_title` | `never` | Needs `generate_title`. `never` only prints the proposed title in the action log; `always` applies it; `smart` applies it only if the current title is a placeholder or judged vague or wrong. |
| `enable_labels` | `false` | Model picks labels from `label_taxonomy`; missing labels are created in the repo. |
| `overwrite_labels` | `never` | Needs `enable_labels`. `never` labels only a PR that has none; `always` makes taxonomy labels match the model; `smart` changes only what is clearly wrong or missing. Labels outside the taxonomy and `breaking-change` are never removed. |
| `label_taxonomy` | `bug,feature,enhancement,documentation,dependencies,refactor,test,chore` | Comma-separated allowed labels. |
| `detect_breaking_changes` | `false` | Runs the model on every push. If it finds one: a `> [!CAUTION]` note at the top of the description and a `breaking-change` label, regardless of the `overwrite_*` and `enable_labels` inputs. Needs `issues: write`. |
| `allowed_users` | `''` | Comma-separated logins (case-insensitive); empty runs for everyone. Other authors are a successful no-op. |
| `attribution` | `true` | Appends a "Created using devsetgo/ai-pr-assistant with <model>" footer. |
| `pull_request_id` | `''` | Normally extracted from the event. |

Tuning:

| Input | Default | Notes |
| --- | --- | --- |
| `max_tokens` | `6000` | Output ceiling; reasoning/thinking models spend part of it before writing. |
| `max_diff_tokens` | `6000` | Diff budget sent to the model (approximate for Claude). |
| `exclude_patterns` | `*.lock,package-lock.json,yarn.lock,pnpm-lock.yaml,*.min.js,*.svg,*.png,*.jpg,*.jpeg,*.gif,*.ico,dist/*,build/*` | Globs removed from the diff. Setting it replaces the list. |
| `temperature` | `0.6` | Ignored for reasoning models and always for Claude. |
| `sample_prompt`, `sample_response` | `''` | Classic mode only. |
| `completion_prompt` | `''` | Overrides the final prompt. |

Classic mode (plain description only) is used when `generate_title`, `enable_labels` and `detect_breaking_changes` are all off and no `smart` mode is set. Any of those switches to structured mode, one schema-constrained request returning description, title, labels and breaking-change verdict.

## Working with Release Drafter or other title-based labelers

Release Drafter's autolabeler reads Conventional Commits PR titles (`feat:`, `fix:`, `ci:`). The action's own title style is Title Case with a category prefix such as `Enhancement: Add Dark Mode Toggle`, which the autolabeler won't match. To avoid fighting it, as in the example workflow:

- Titles: `generate_title: true` with `overwrite_title: never`. The suggestion appears in the action log and the title is not changed. `smart` rewrote a correct `ci: ...` title into plain prose; an unprefixed title is invisible to the autolabeler. Or leave `generate_title` off.
- Labels: set `label_taxonomy` to the labels Release Drafter's categories use, and `overwrite_labels: never` so the AI only labels PRs that have no labels yet and never overrides the autolabeler.
- Breaking changes: `detect_breaking_changes: true` adds the `breaking-change` label. Map that label to a Breaking Changes category in `release-drafter.yml`, and keep the two in sync if either side's labels change.
- Descriptions: `overwrite_description: smart` keeps a good description and extends or replaces a thin one.
- The autolabeler runs on `pull_request_target` and its job reacts to `edited`; if the action ever applies a title, that retitle will trigger a relabel.

Example `with:` block from that setup:

```yaml
overwrite_description: smart
generate_title: true
overwrite_title: never
enable_labels: true
overwrite_labels: never
label_taxonomy: 'feature,enhancement,bug,docs,code improvements,github actions,chore,dependencies'
detect_breaking_changes: true
```

## Gotchas

- Permissions: description and title updates need `pull-requests: write`; `enable_labels` and `detect_breaking_changes` also need `issues: write` (labels live on the issue object). A `403` means the token lacks write access; fix the job `permissions:` block or the repo's Workflow permissions setting.
- Fork PRs and Dependabot PRs do not receive repository secrets on `pull_request`, so the API key is empty and the run fails. Skip them with `if: github.actor != 'dependabot[bot]'` or `continue-on-error`. Don't switch to `pull_request_target` just to get secrets; that runs with secrets against untrusted PR content. The docs don't recommend it.
- Missing key is an error, not a skip (see above). `openai_api_key` is no longer `required` in `action.yml`; the key check happens at run time.
- Input names that do not exist: `model`, `api_key`, `openai_key`, `labels`, `title`, `breaking_changes`, `enable_title`, `style`, `max_diff`. Use the names in the Configuration tables.
- `overwrite_title` and `overwrite_labels` do nothing without `generate_title` and `enable_labels`, respectively.
- `smart` and `always` modes re-run the model on every push (`synchronize`), costing a request each time. `detect_breaking_changes` does the same.
- With `overwrite_description: never`, an existing description is left alone, but title, label and breaking-change features still run if enabled.
- Default models: `gpt-6.1-terra` (OpenAI) and `claude-haiku-5-5` (Claude). Older docs and migration notes mention `gpt-5-mini` or `gpt-4o-mini`; follow `action.yml`. `gpt-5-mini` was retired on Dec 11, 2026.
- The 26.12.06-003 release is marked breaking in the changelog: the default Claude model changed to `claude-haiku-5-5`, which thinks before answering. If a workflow sets `max_tokens` well below 6000, raise it, or runs may fail with an "empty description" message.
- `max_tokens` default was 1000 in the upstream project and 2000 in an earlier devsetgo release; it is 6000 now.
- `temperature`, `openai_model` and the Azure inputs have no effect with `provider: anthropic`.
- `overwrite_*` accept `always`, `never`, `smart`; `true`/`false` are legacy aliases. Before 26.10.31-001 they were booleans only, and `overwrite_labels` did not exist.
- The generated description ends with an attribution footer unless `attribution: false`.
- Docs examples use `@main` while the real release tags are CalVer; prefer a pinned tag in production workflows.
- `docs/SETUP.md` says a release tag looks like `26.09.18-001`; the real tags follow the same pattern, such as `26.12.06-003`.

## Where to look for more

- Full input reference, classic vs structured mode, permissions: https://devsetgo.github.io/ai-pr-assistant/CONFIGURATION/ (repo: `docs/CONFIGURATION.md`).
- Secrets, fork/Dependabot limits, full-capability workflow, versioning and pinning: `docs/SETUP.md`.
- Model choices, pricing, retirement dates: `docs/MODELS.md`.
- 403s, labels not applied, 400 errors on `temperature`, empty or cut-off output: `docs/TROUBLESHOOTING.md`.
- Moving from `platisd/openai-pr-description`, and behavior changes in defaults: `docs/MIGRATING.md`.
- What changed per release: `CHANGELOG.md`.
- The authoritative inputs and defaults: `action.yml` in the repo root.
