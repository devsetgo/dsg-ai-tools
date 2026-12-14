#!/usr/bin/env bash
# headersHelper for the plugin's GitHub MCP server (mcp/servers.json): prints the
# request headers as JSON on stdout. Claude Code runs it when it connects,
# so no GitHub token is ever stored by this plugin; it reuses the one you
# already have, from the first of:
#   $GITHUB_TOKEN, $GH_TOKEN, `gh auth token` (gh 2.17+), or the
#   oauth_token in gh's hosts.yml (older gh versions keep it there).
#
# Optional settings, read from the environment (set them in the "env"
# block of ~/.claude/settings.json; Claude Code passes neither plugin
# options nor a server "env" block to an HTTP server's headersHelper):
#   DSG_GITHUB_TOOLSETS  comma-separated GitHub MCP toolsets, e.g.
#                        repos,issues,pull_requests,actions (empty: the
#                        server's default set)
#   DSG_GITHUB_READONLY  "true" to expose only read-only tools

set -u
toolsets="${DSG_GITHUB_TOOLSETS:-}"
readonly_="${DSG_GITHUB_READONLY:-}"

token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
# Only trust gh's output when it succeeds: a gh too old to have
# `auth token` exits non-zero but still prints its usage text.
if [ -z "$token" ] && out="$(gh auth token 2>/dev/null)"; then token="$out"; fi
if [ -z "$token" ]; then
  hosts="${GH_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/gh}/hosts.yml"
  [ -r "$hosts" ] && token="$(awk '
    /^[^ \t]/ { in_gh = ($0 ~ /^github\.com:/) }
    in_gh && $1 == "oauth_token:" { print $2; exit }' "$hosts")"
fi
if [ -z "$token" ]; then
  echo "dsg-ai-tools github: no GitHub token found; run 'gh auth login' or set GITHUB_TOKEN." >&2
  exit 1
fi

# Everything goes into JSON unescaped, so allow only characters that
# GitHub tokens and toolset names actually use.
case "$token$toolsets" in
  *[!A-Za-z0-9_,-]*)
    echo "dsg-ai-tools github: token or toolsets contain unexpected characters." >&2
    exit 1 ;;
esac

printf '{"Authorization":"Bearer %s"' "$token"
[ -n "$toolsets" ] && printf ',"X-MCP-Toolsets":"%s"' "$toolsets"
[ "$readonly_" = true ] && printf ',"X-MCP-Readonly":"true"'
printf '}\n'
