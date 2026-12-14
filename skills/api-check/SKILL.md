---
name: api-check
description: Classify API/schema changes in the diff as breaking or non-breaking — required vs optional fields, type changes, removed/renamed fields or endpoints, changed defaults or validation. Use before opening a PR that touches a public API, schema, or library contract.
context: fork
model: sonnet
background: false
---

# API Contract Check

Determine whether changes to a public contract are breaking for existing
consumers — not just whether the code compiles or the tests pass.

"Contract" here means any interface external callers depend on: a REST/
GraphQL API, an RPC/protobuf schema, a public library's exported types and
functions, an event/message schema, or a database schema other services
query directly.

Forked run: first read `../_shared/finding-format.md` (relative to this
skill's directory) for the scope, arguments, and how to report.

## Steps

1. Identify what the contract actually is in this project: an OpenAPI/
   Swagger spec, GraphQL SDL, protobuf/gRPC `.proto` files, a public
   library's exported symbols, or a hand-maintained API doc. If none of
   those exist, treat the actual request/response handling code as the de
   facto contract.

2. Diff the contract at `base` against `HEAD` (see `finding-format.md`),
   not just the new version in isolation. If no public contract changed,
   end with `Not applicable: no public contract touched`. Otherwise
   classify each change:

   **Breaking:**
   - a required field/parameter added (existing callers didn't send it)
   - a field, parameter, endpoint, or method removed or renamed
   - a field's type narrowed or changed (e.g. `string` → `bool`,
     nullable → non-nullable)
   - an optional field made required, or a field callers already treat as
     always-present made optional/nullable
   - a default value changed in a way that changes existing callers'
     observed behavior
   - validation tightened so a previously-accepted input is now rejected
   - status/error-code semantics changed for an existing case

   **Non-breaking:**
   - a new optional field or parameter added
   - a new endpoint or method added
   - a new enum value added — *if* consumers are expected to handle
     unknown values gracefully; call out this assumption explicitly, it
     doesn't always hold
   - a type widened (e.g. `int32` → `int64`, non-nullable → nullable)
   - validation relaxed so a previously-rejected input is now accepted

3. For genuinely ambiguous cases (e.g. a required field added to a
   request body with no known existing consumers yet), state the
   ambiguity and the assumption made rather than silently picking a side.

## Output

A list of contract changes, each tagged `BREAKING` or `NON-BREAKING`,
with: the symbol/field/endpoint, what changed, and who it affects. For
`BREAKING` items, suggest a mitigation where one is straightforward
(version the endpoint, add the field with a backward-compatible default,
deprecate-then-remove over two releases). When delegated, include the
`BREAKING`/`NON-BREAKING` tag as each finding's classification.
`NON-BREAKING` items are informational, so a caller shouldn't fail its
gate on them. Report per `../_shared/finding-format.md`.
