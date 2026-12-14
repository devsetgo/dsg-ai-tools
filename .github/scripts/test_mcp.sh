#!/usr/bin/env bash
# Exercises the MCP launch scripts in mcp/ with fake `gh`, `docker`,
# `npx` and `uvx` commands, so no network, GitHub login, Docker, or
# cluster is needed.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
GH="$REPO_DIR/mcp/github-headers.sh"
SONAR="$REPO_DIR/mcp/sonarqube.sh"
HUB="$REPO_DIR/mcp/dockerhub.sh"
K8S="$REPO_DIR/mcp/kubernetes.sh"
mkdir -p "$WORK/bin" "$WORK/home"
unset GITHUB_TOKEN GH_TOKEN GH_CONFIG_DIR XDG_CONFIG_HOME DSG_GITHUB_TOOLSETS DSG_GITHUB_READONLY
unset SONARQUBE_TOKEN SONARQUBE_ORG SONARQUBE_URL DSG_SONAR_TOKEN DSG_SONAR_ORG DSG_SONAR_URL DSG_SONAR_IMAGE
unset HUB_PAT_TOKEN DOCKERHUB_USERNAME DSG_DOCKERHUB_TOKEN DSG_DOCKERHUB_USER DSG_DOCKERHUB_IMAGE KUBECONFIG DSG_K8S_MODE
export HOME="$WORK/home" PATH="$WORK/bin:/usr/bin:/bin"

# fake gh: FAKE_GH=ok prints a token; FAKE_GH=old mimics a gh without
# `auth token` (usage text on stdout, non-zero exit).
cat > "$WORK/bin/gh" <<'SH'
#!/usr/bin/env bash
case "${FAKE_GH:-none}" in
  ok)  echo gho_fromghcli ;;
  old) echo "Work seamlessly with GitHub from the command line. USAGE gh <command>"; exit 1 ;;
  *)   exit 1 ;;
esac
SH
# fake docker: records its args and the env vars it was told to pass.
cat > "$WORK/bin/docker" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$WORK_DIR/docker-args"
env | grep -E '^(SONARQUBE_|HUB_PAT_TOKEN)' | sort > "$WORK_DIR/docker-env"
SH
# fake npx and uvx: record which ran and with what args.
for tool in npx uvx; do
  printf '#!/usr/bin/env bash\necho %s > "$WORK_DIR/runner"\nprintf "%%s\\n" "$@" > "$WORK_DIR/runner-args"\n' "$tool" > "$WORK/bin/$tool"
done
chmod +x "$WORK/bin/gh" "$WORK/bin/docker" "$WORK/bin/npx" "$WORK/bin/uvx"
export WORK_DIR="$WORK"

echo "== github: token from GITHUB_TOKEN, then GH_TOKEN"
[ "$(GITHUB_TOKEN=ghp_a GH_TOKEN=ghp_b "$GH")" = '{"Authorization":"Bearer ghp_a"}' ] || fail "GITHUB_TOKEN"
[ "$(GH_TOKEN=ghp_b "$GH")" = '{"Authorization":"Bearer ghp_b"}' ] || fail "GH_TOKEN"

echo "== github: gh auth token, ignoring an old gh's usage text"
[ "$(FAKE_GH=ok "$GH")" = '{"Authorization":"Bearer gho_fromghcli"}' ] || fail "gh auth token"
mkdir -p "$HOME/.config/gh"
cat > "$HOME/.config/gh/hosts.yml" <<'YML'
ghe.example.com:
    oauth_token: gho_wronghost
github.com:
    user: someone
    oauth_token: gho_fromhostsyml
    git_protocol: https
YML
[ "$(FAKE_GH=old "$GH")" = '{"Authorization":"Bearer gho_fromhostsyml"}' ] || fail "hosts.yml fallback with old gh"

echo "== github: toolsets and read-only headers"
out="$(GH_TOKEN=t DSG_GITHUB_TOOLSETS=repos,issues DSG_GITHUB_READONLY=true "$GH")"
[ "$out" = '{"Authorization":"Bearer t","X-MCP-Toolsets":"repos,issues","X-MCP-Readonly":"true"}' ] || fail "headers: $out"
python3 -c 'import json,sys; json.loads(sys.argv[1])' "$out" || fail "not valid JSON"

echo "== github: rejects characters that could break the JSON"
! GH_TOKEN=t DSG_GITHUB_TOOLSETS='repos"x' "$GH" >/dev/null 2>&1 || fail "accepted a quote in toolsets"
! GH_TOKEN='t"x' "$GH" >/dev/null 2>&1 || fail "accepted a quote in the token"

echo "== github: no token anywhere fails with a message"
rm "$HOME/.config/gh/hosts.yml"
! "$GH" >"$WORK/out" 2>&1 || fail "succeeded without a token"
grep -q "no GitHub token" "$WORK/out" || fail "no explanation"

echo "== sonarqube: token passed by name, never as a docker argument"
DSG_SONAR_TOKEN=s3cret DSG_SONAR_ORG=acme "$SONAR"
grep -qx -- '-e' "$WORK/docker-args" || fail "no -e flags"
grep -qx 'SONARQUBE_TOKEN' "$WORK/docker-args" || fail "token not passed by name"
! grep -q s3cret "$WORK/docker-args" || fail "token value on docker's command line"
grep -qx 'SONARQUBE_TOKEN=s3cret' "$WORK/docker-env" || fail "token not in docker's environment"
grep -qx 'SONARQUBE_ORG=acme' "$WORK/docker-env" || fail "org not passed"
! grep -q SONARQUBE_URL "$WORK/docker-args" || fail "empty url passed"
grep -qx 'sonarsource/sonarqube-mcp:1.34.0.5518' "$WORK/docker-args" || fail "default image not used"

echo "== sonarqube: unset plugin options fall back to SONARQUBE_* variables"
DSG_SONAR_TOKEN='${user_config.sonar_token}' DSG_SONAR_URL='${user_config.sonar_url}' \
  SONARQUBE_TOKEN=envtok SONARQUBE_URL=https://sonar.example.test "$SONAR"
grep -qx 'SONARQUBE_TOKEN=envtok' "$WORK/docker-env" || fail "env token fallback"
grep -qx 'SONARQUBE_URL=https://sonar.example.test' "$WORK/docker-env" || fail "env url fallback"

echo "== dockerhub: token passed by name, username as a server argument"
DSG_DOCKERHUB_TOKEN=dckr_s3cret DSG_DOCKERHUB_USER=some.user "$HUB"
grep -qx 'HUB_PAT_TOKEN' "$WORK/docker-args" || fail "hub token not passed by name"
! grep -q dckr_s3cret "$WORK/docker-args" || fail "hub token value on docker's command line"
grep -qx 'HUB_PAT_TOKEN=dckr_s3cret' "$WORK/docker-env" || fail "hub token not in docker's environment"
grep -qx -- '--username=some.user' "$WORK/docker-args" || fail "username not passed"
grep -qx -- '--transport=stdio' "$WORK/docker-args" || fail "not stdio"
grep -q '^mcp/dockerhub@sha256:' "$WORK/docker-args" || fail "default image not pinned by digest"

echo "== dockerhub: no token runs anonymously; bad username refused"
DSG_DOCKERHUB_TOKEN='${user_config.dockerhub_token}' DSG_DOCKERHUB_USER='${user_config.dockerhub_username}' "$HUB"
! grep -q HUB_PAT_TOKEN "$WORK/docker-args" || fail "empty token passed"
! grep -q -- '--username' "$WORK/docker-args" || fail "empty username passed"
HUB_PAT_TOKEN=envtok DOCKERHUB_USERNAME=envuser "$HUB"
grep -qx 'HUB_PAT_TOKEN=envtok' "$WORK/docker-env" || fail "env token fallback"
grep -qx -- '--username=envuser' "$WORK/docker-args" || fail "env username fallback"
! DSG_DOCKERHUB_USER='x --privileged' "$HUB" >"$WORK/out" 2>&1 || fail "accepted a bad username"
grep -q "invalid username" "$WORK/out" || fail "no username message"

echo "== kubernetes: read-only by default, mode directories otherwise"
mkdir -p "$HOME/.kube" && : > "$HOME/.kube/config"
DSG_K8S_MODE='${user_config.k8s_mode}' "$K8S"
[ "$(cat "$WORK/runner")" = npx ] || fail "npx not used"
grep -qx 'kubernetes-mcp-server@[0-9.]*' "$WORK/runner-args" || fail "version not pinned"
grep -qx "$REPO_DIR/mcp/kubernetes/config.toml" "$WORK/runner-args" || fail "base config not passed"
! grep -q -- '--config-dir' "$WORK/runner-args" || fail "read-only added a mode dir"
for m in no-delete full; do
  DSG_K8S_MODE=$m "$K8S"
  grep -qx "$REPO_DIR/mcp/kubernetes/$m" "$WORK/runner-args" || fail "$m dir not passed"
  [ -f "$REPO_DIR/mcp/kubernetes/$m/mode.toml" ] || fail "$m/mode.toml missing"
done
grep -qx 'read_only = true' "$REPO_DIR/mcp/kubernetes/config.toml" || fail "base config not read-only"
grep -qx 'kind = "Secret"' "$REPO_DIR/mcp/kubernetes/config.toml" || fail "Secrets not denied"

echo "== kubernetes: bad mode, missing kubeconfig, uvx fallback, no runner"
! DSG_K8S_MODE=yolo "$K8S" >"$WORK/out" 2>&1 || fail "accepted an unknown mode"
grep -q "unknown k8s_mode" "$WORK/out" || fail "no mode message"
! KUBECONFIG="$WORK/nope" "$K8S" >"$WORK/out" 2>&1 || fail "ran without a kubeconfig"
grep -q "no kubeconfig" "$WORK/out" || fail "no kubeconfig message"
# Only the fakes plus what they need, so a real npx/uvx on the runner is never found.
mkdir -p "$WORK/core" && ln -s "$(command -v dirname)" "$(command -v bash)" "$WORK/core/"
rm "$WORK/bin/npx"
PATH="$WORK/bin:$WORK/core" /bin/bash "$K8S"
[ "$(cat "$WORK/runner")" = uvx ] || fail "uvx fallback not used"
rm "$WORK/bin/uvx"
! PATH="$WORK/bin:$WORK/core" /bin/bash "$K8S" >"$WORK/out" 2>&1 || fail "ran without npx or uvx"
grep -q "needs npx" "$WORK/out" || fail "no runner message"

echo "== sonarqube: no token, or no docker, fails with a message"
! DSG_SONAR_TOKEN='${user_config.sonar_token}' "$SONAR" >"$WORK/out" 2>&1 || fail "ran without a token"
grep -q "no token" "$WORK/out" || fail "no token message"
rm "$WORK/bin/docker"
! DSG_DOCKERHUB_TOKEN=t PATH="$WORK/bin" /bin/bash "$HUB" >"$WORK/out" 2>&1 || fail "hub ran without docker"
grep -q "docker not found" "$WORK/out" || fail "no hub docker message"
! DSG_SONAR_TOKEN=t PATH="$WORK/bin" /bin/bash "$SONAR" >"$WORK/out" 2>&1 || fail "ran without docker"
grep -q "docker not found" "$WORK/out" || fail "no docker message"

echo "mcp script tests OK"
