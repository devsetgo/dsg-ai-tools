#!/usr/bin/env bash
# Launches SonarSource's SonarQube MCP server (Docker image
# sonarsource/sonarqube-mcp:1.34.0.5518, pinned: bump the tag to update)
# over stdio for the plugin's mcp/servers.json. Settings come from the plugin's
# options (DSG_SONAR_* below), each falling back to the matching
# SONARQUBE_* variable in your environment:
#   token  DSG_SONAR_TOKEN or SONARQUBE_TOKEN (required)
#   org    DSG_SONAR_ORG   or SONARQUBE_ORG   (SonarQube Cloud)
#   url    DSG_SONAR_URL   or SONARQUBE_URL   (self-hosted server)
# The values reach docker by name (-e NAME), never on its command line,
# so the token doesn't show up in process listings.
# DSG_SONAR_IMAGE overrides the image.

set -u
# An unset plugin option can arrive as its literal ${user_config.*}
# placeholder; treat that as empty.
pick() { case "${1:-}" in '${'*|'') echo "${2:-}" ;; *) echo "$1" ;; esac; }
export SONARQUBE_TOKEN="$(pick "${DSG_SONAR_TOKEN:-}" "${SONARQUBE_TOKEN:-}")"
org="$(pick "${DSG_SONAR_ORG:-}" "${SONARQUBE_ORG:-}")"
url="$(pick "${DSG_SONAR_URL:-}" "${SONARQUBE_URL:-}")"

if [ -z "$SONARQUBE_TOKEN" ]; then
  echo "dsg-ai-tools sonarqube: no token. Set sonar_token with 'claude plugin configure dsg-ai-tools', or export SONARQUBE_TOKEN." >&2
  exit 1
fi
if ! command -v docker >/dev/null 2>&1; then
  echo "dsg-ai-tools sonarqube: docker not found; the SonarQube MCP server runs as a container." >&2
  exit 1
fi

args=(-e SONARQUBE_TOKEN)
[ -n "$org" ] && { export SONARQUBE_ORG="$org"; args+=(-e SONARQUBE_ORG); }
[ -n "$url" ] && { export SONARQUBE_URL="$url"; args+=(-e SONARQUBE_URL); }
exec docker run -i --rm --init "${args[@]}" "${DSG_SONAR_IMAGE:-sonarsource/sonarqube-mcp:1.34.0.5518}"
