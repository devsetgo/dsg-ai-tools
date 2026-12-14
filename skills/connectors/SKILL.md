---
name: connectors
description: Suggest MCP connectors (servers) that would speed up work on this project, based on what it uses (services, databases, trackers, cloud, frameworks), with what each enables, its cost, and the exact setup command. Use when asked which connectors or MCP servers to add, or when a task keeps needing an external service Claude can't reach.
context: fork
model: sonnet
background: false
---

# Suggest connectors for this project

You run as a forked sub-agent on a cheaper model, so the scanning stays
out of the main session: do steps 1–5 and return the suggestions. Don't
run `claude mcp add` yourself; the main session adds a server only after
the user says yes.

Finds the external services this project depends on and suggests the
MCP servers that would let Claude work with them directly. Suggests
only; never installs a server or writes a secret without the user's
explicit yes.

## 1. Collect signals (read-only)

Look for what the project talks to. Never open `.env` or other secret
files; `.env.example`-style templates are fine.

- **Dependencies:** package manifests and lock files (SDKs such as
  `sentry-sdk`, `stripe`, `boto3`, `@supabase/supabase-js`, database
  drivers, `playwright`).
- **Services:** `docker-compose*.yml` services, Helm/Kubernetes
  manifests, Terraform providers.
- **Config templates:** env var names in `.env.example` and similar
  (`DATABASE_URL`, `SENTRY_DSN`, `STRIPE_SECRET_KEY`, ...).
- **Workflow:** CI files, and issue keys or tracker links in recent
  commit messages, branch names, PR templates and docs (`PROJ-123`
  suggests Jira, `ENG-123` with linear.app links suggests Linear).
- **Docs and design links** in the README and docs folder (Notion,
  Confluence, Figma).

## 2. See what's already connected

Run `claude mcp list` (it also lists plugin servers such as
`plugin:dsg-ai-tools:github`, `plugin:dsg-ai-tools:sonarqube`,
`plugin:dsg-ai-tools:dockerhub` and `plugin:dsg-ai-tools:kubernetes`) and
read the project's `.mcp.json` if there is one. Don't suggest anything
already connected; if a connected server is failing, report that
instead.

## 3. Match signals to connectors

Use [references/catalog.md](references/catalog.md) first: it maps
signals to official vendor servers.

For a signal the catalog doesn't cover, search the official MCP
registry: `https://registry.modelcontextprotocol.io/v0/servers?search=<term>`
(results are under `servers[].server`, with `remotes` for hosted servers
and `packages` for local ones). Search matches loosely, so only consider
an entry whose name or `repository` belongs to the vendor itself (e.g. a
`io.github.<vendor>/...` name or the vendor's GitHub org). Label anything
else as community-maintained, and suggest it only when nothing official
exists and the user's need is clear.

## 4. Verify before suggesting

Endpoints and install commands change. For every connector you're going
to suggest, open the vendor docs page from the catalog (or the registry
entry's repository) and take the current URL or command from there, not
from memory or the catalog alone.

## 5. Suggest, ranked

At most five, ranked by how much they'd help with work this project
actually does. For each:

- **Why:** the signal you found, as `file:line` or file name.
- **What it enables:** one line, in terms of this project's work.
- **Cost:** tool definitions load only when a task needs them, but each
  server still adds its tool names to every session. Mention a
  read-only or narrower mode when the server offers one.
- **Auth:** OAuth in the browser, an API key, or none. Never ask for a
  key in chat.
- **Command:** the exact `claude mcp add ...` from step 4, with a scope:
  - `--scope user` for a personal account the user would want in every
    project (a tracker, docs, error tracking);
  - `--scope project` only for servers the whole team should share. That
    writes `.mcp.json`, which gets committed, so a secret must be an env
    var reference (`${VAR}`), never the value itself.

End with the ones you considered and rejected, one line each, so the
user sees what was ruled out. Close by noting that each server is added
only on the user's yes, after which `claude mcp list` should show it
connected.

If you find nothing worth adding, say so; that's a fine outcome.
