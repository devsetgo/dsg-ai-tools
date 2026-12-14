---
name: k8s-check
description: Review changed Kubernetes manifests, Helm charts and Kustomize overlays for unpinned images, missing resource limits and probes, root or privileged pods, and plain-text secrets. Use standalone or as part of pr-check.
context: fork
model: sonnet
background: false
---

# Kubernetes Check

Reviews Kubernetes config in the diff: YAML with `apiVersion:` and
`kind:`, Helm charts (`Chart.yaml`, `values*.yaml`, `templates/`), and
Kustomize (`kustomization.yaml` and its overlays). Anything else in the
diff is out of scope.

Forked run: first read `../_shared/finding-format.md` (relative to this
skill's directory) for the scope, arguments, and how to report.

If the diff touches none of those files, end with `Not applicable: no
Kubernetes config changed`.

## Steps

1. **Render first.** Review what will actually be applied:
   `helm template <chart>` for a changed chart (with the changed values
   file), `kubectl kustomize <dir>` for an overlay. Then run, if
   installed, `kubeconform -strict -summary` (schema) and `kube-linter
   lint` (or `kube-score score`) on the rendered output. All of these are
   optional: if one isn't installed, review the source by reading and
   say so in the line on what was checked. Don't report a missing tool
   as a finding, don't install anything, and never run anything against
   a cluster (no `kubectl apply`, not even `--dry-run=server`).
2. **Images.** Flag `latest` or untagged images and
   `imagePullPolicy: Always` paired with a fixed tag. Prefer a version
   tag or digest.
3. **Resources.** Each container needs CPU and memory `requests`, and a
   memory `limit`. Flag missing ones.
4. **Probes.** A long-running container needs a `readinessProbe`, and
   usually a `livenessProbe`. Flag a liveness probe identical to the
   readiness one on a slow-starting app (it restarts during startup;
   suggest a `startupProbe`).
5. **Security context.** Flag `privileged: true`, `runAsUser: 0` or no
   `runAsNonRoot: true`, `allowPrivilegeEscalation` not set to `false`,
   added capabilities, and `hostNetwork`/`hostPID`/`hostPath` without a
   clear reason.
6. **Secrets.** Flag credentials in `env.value`, ConfigMaps, or a
   committed `Secret` with real `data`/`stringData` (base64 isn't
   encryption). Suggest `secretKeyRef`, Sealed Secrets, SOPS, or an
   external secrets operator. Never repeat a value; show at most its
   first four characters.
7. **Availability and API versions.** Flag a multi-replica Deployment
   without a PodDisruptionBudget or anti-affinity when the project uses
   them elsewhere, and deprecated or removed `apiVersion`s
   (`extensions/v1beta1`, `policy/v1beta1` PodSecurityPolicy, and the
   like).
8. **Helm.** A changed `templates/` or `values.yaml` should come with a
   `Chart.yaml` `version` bump; leave the wider version consistency to
   `version-check`.

## Output

Findings with file:line (the source file, not the rendered output), the
problem, and a concrete fix. See `../_shared/finding-format.md` for the
standalone-vs-delegated reporting convention.
