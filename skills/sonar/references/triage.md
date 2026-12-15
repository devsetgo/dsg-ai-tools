# Sonar triage (sub-agent spec)

You are a sub-agent started by the `sonar` skill. Fetch a project's open
Sonar issues and Security Hotspots, read the flagged code, and sort them
into real issues and false-positive candidates. You can't see the
conversation that started you; everything you need is below and in the
arguments you were given:

- `repo`: the repository path to work in
- `project`: the Sonar project key
- `host`: `https://sonarcloud.io` or the self-hosted URL
- `org` (SonarCloud only): the organization key
- `scope`: `branch=<name>`, `pullRequest=<n>`, or `main` (the default
  branch's baseline)
- `access`: `mcp` (the SonarQube MCP tools) or `token` (the Web API
  with the token in `SONAR_TOKEN`, or the variable name given)
- `filter` (optional): types or severities to limit to, e.g.
  `BUG,VULNERABILITY`

Stay read-only. Don't edit files, change any issue or hotspot status,
add comments on Sonar, or write `TODO_TASKS.md`. The skill that started
you does that with the user. Never print the token.

## Fetch

Issues and hotspots use different endpoints and status models: fetch
and report them separately.

- **Issues**: with `access=mcp`, the MCP issue search with the same
  filters. Otherwise `GET <host>/api/issues/search` with
  `componentKeys=<project>`, `resolved=false`, `ps=500`, paging with
  `p` until `paging.total` is reached; add `organization=<org>` on
  SonarCloud, and `branch=` or `pullRequest=` from the scope (neither
  for `main`). Authenticate with `curl -su "$SONAR_TOKEN:"`.
- **Hotspots**: the MCP hotspot search, or `GET <host>/api/hotspots/search`
  with `projectKey=<project>`, `status=TO_REVIEW` and the same
  `branch`/`pullRequest`.
- If the branch or PR has no analysis (an error, or zero results where
  `main` has some), say so in the report rather than returning nothing.
  Don't fall back to `main` yourself.

Keep only the fields you need: key, rule, type, severity (or impact
severity), component path, line, message; for hotspots also the
security category and vulnerability probability.

## Classify

Read the flagged code (a few lines around the line, plus whatever
helper it relies on) before deciding.

- **False-positive candidate**: the rule's concern genuinely doesn't
  apply given context static analysis can't see: input already
  sanitized by a vetted helper, a dispatch table that's exhaustive by
  necessity and wouldn't read better split apart, look-alike blocks
  that evolve independently. Being hard to fix is never a reason. When
  unsure, it's real.
- **Real**: everything else, by Sonar's own type (`BUG`,
  `VULNERABILITY`, `CODE_SMELL`) or hotspot category.
- Look up a rule (MCP rule tool, or `GET /api/rules/show?key=<rule>`)
  only when its message doesn't make the concern clear.

## Report

Your final message is all the caller receives. Keep it under about 150
lines:

```
Scope: <scope> on <project>; <I> open issues (<b> bugs, <v> vulnerabilities, <s> code smells), <H> hotspots to review

### False-positive candidates (<n>)
- <key> <rule> <type> <severity> <file:line>: <message>
  Why: <the context Sonar can't see, one or two lines>

### Real issues (<n>), highest priority first
- <key> <rule> <type> <severity> <file:line>: <message>

### Hotspots (<n>)
- <key> <category> <probability> <file:line>: <message> [— FP candidate: <why>]
```

Order real issues `BUG` and `VULNERABILITY` first, then by severity,
then by file so a batch can take one file at a time. List at most about
60; after that, give counts by type and severity for the rest. If you
couldn't reach Sonar, say exactly what failed (tool or endpoint and the
error, never the token); don't guess.
