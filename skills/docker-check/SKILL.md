---
name: docker-check
description: Review changed Dockerfiles, compose files and .dockerignore for unpinned or bloated base images, root users, leaked secrets, cache-busting layer order and missing healthchecks. Use standalone or as part of pr-check.
context: fork
model: sonnet
background: false
---

# Docker Check

Reviews container build and run config in the diff: `Dockerfile`,
`*.Dockerfile`, `Containerfile`, `docker-compose*.yml`/`compose*.yaml`,
`.dockerignore`, and devcontainer Dockerfiles. Anything else in the diff
is out of scope.

Forked run: first read `../_shared/finding-format.md` (relative to this
skill's directory) for the scope, arguments, and how to report.

If the diff touches none of those files, end with `Not applicable: no
Docker files changed`.

## Steps

1. **Tools, if installed.** Run `hadolint <file>` on changed Dockerfiles
   and `docker compose -f <file> config -q` on changed compose files, and
   fold their output into the findings. They're optional: if one isn't
   installed, review by reading and say so in the line on what was
   checked. Don't report a missing tool as a finding and don't install
   anything.
2. **Base images.** Flag `FROM` lines that use `latest` or no tag. A
   version tag is fine; a digest (`@sha256:`) is better for release
   builds. Flag a full OS or SDK image used as the final stage when a
   slim, distroless, or multi-stage build would do.
3. **User.** The final stage should switch to a non-root `USER`. Flag
   `privileged: true`, `cap_add`, or a mounted Docker socket in compose
   unless the service clearly needs it.
4. **Secrets.** Flag secrets passed through `ARG` or `ENV`, `COPY` of
   `.env`, keys or credential files, and tokens in compose
   `environment:`. Suggest BuildKit `--mount=type=secret` at build time
   and `env_file:` or orchestrator secrets at run time. Never repeat a
   value; show at most its first four characters.
5. **Layers and cache.** Flag dependency manifests copied after the
   source (each code change then reinstalls everything), package-manager
   caches left in the image (`apt-get` without cleaning lists, `pip`
   without `--no-cache-dir`), and `ADD` where `COPY` would do.
6. **`.dockerignore`.** If a changed Dockerfile copies the build context
   (`COPY . .`), check `.dockerignore` excludes `.git`, `.env*`,
   dependency folders and build output.
7. **Runtime.** Flag a long-running service with no `HEALTHCHECK` (or
   compose `healthcheck:`), shell-form `CMD`/`ENTRYPOINT` (signals don't
   reach the app), and compose `depends_on` that waits on start rather
   than `condition: service_healthy` where order matters.

## Output

Findings with file:line, the problem, and a concrete fix (the corrected
line where that's short). See `../_shared/finding-format.md` for the
standalone-vs-delegated reporting convention.
