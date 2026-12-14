#!/usr/bin/env bash
# Exercises the MCP launch scripts in mcp/ with fake `gh` and `docker`
# commands, so no network, GitHub login, or Docker is needed.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
GH="$REPO_DIR/mcp/github-headers.sh"
SONAR="$REPO_DIR/mcp/sonarqube.sh"
mkdir -p "$WORK/bin" "$WORK/home"
unset GITHUB_TOKEN GH_TOKEN GH_CONFIG_DIR XDG_CONFIG_HOME DSG_GITHUB_TOOLSETS DSG_GITHUB_READONLY
unset SONARQUBE_TOKEN SONARQUBE_ORG SONARQUBE_URL DSG_SONAR_TOKEN DSG_SONAR_ORG DSG_SONAR_URL DSG_SONAR_IMAGE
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
env | grep -E '^SONARQUBE_' | sort > "$WORK_DIR/docker-env"
SH
chmod +x "$WORK/bin/gh" "$WORK/bin/docker"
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

echo "== sonarqube: no token, or no docker, fails with a message"
! DSG_SONAR_TOKEN='${user_config.sonar_token}' "$SONAR" >"$WORK/out" 2>&1 || fail "ran without a token"
grep -q "no token" "$WORK/out" || fail "no token message"
rm "$WORK/bin/docker"
! DSG_SONAR_TOKEN=t PATH="$WORK/bin" /bin/bash "$SONAR" >"$WORK/out" 2>&1 || fail "ran without docker"
grep -q "docker not found" "$WORK/out" || fail "no docker message"

echo "mcp script tests OK"
