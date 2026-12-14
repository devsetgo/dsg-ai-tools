#!/usr/bin/env bash
# Launches Docker's Docker Hub MCP server (Docker image mcp/dockerhub,
# pinned by digest because it only publishes a `latest` tag: replace the
# digest to update) over stdio for the plugin's mcp/servers.json.
# Settings come from the plugin's options, falling back to your
# environment:
#   token     DSG_DOCKERHUB_TOKEN or HUB_PAT_TOKEN (optional: without one
#             it searches and reads public images only)
#   username  DSG_DOCKERHUB_USER  or DOCKERHUB_USERNAME (the token's owner)
# The token reaches docker by name (-e HUB_PAT_TOKEN), never on its
# command line. DSG_DOCKERHUB_IMAGE overrides the image.
# The public image predates hub-mcp 0.19.0, which fixed an unauthenticated
# HTTP transport (GHSA-j65h-q28x-6rhf). This script runs it over stdio
# only and publishes no ports, so that code path never starts; still,
# move to a newer digest once Docker publishes one.

set -u
# An unset plugin option can arrive as its literal ${user_config.*}
# placeholder; treat that as empty.
pick() { case "${1:-}" in '${'*|'') echo "${2:-}" ;; *) echo "$1" ;; esac; }
token="$(pick "${DSG_DOCKERHUB_TOKEN:-}" "${HUB_PAT_TOKEN:-}")"
user="$(pick "${DSG_DOCKERHUB_USER:-}" "${DOCKERHUB_USERNAME:-}")"

if ! command -v docker >/dev/null 2>&1; then
  echo "dsg-ai-tools dockerhub: docker not found; the Docker Hub MCP server runs as a container." >&2
  exit 1
fi
# The username becomes a docker argument, so allow only what Docker Hub
# usernames can contain.
case "$user" in
  *[!A-Za-z0-9._-]*) echo "dsg-ai-tools dockerhub: invalid username." >&2; exit 1 ;;
esac

docker_args=()
server_args=(--transport=stdio)
if [ -n "$token" ]; then
  export HUB_PAT_TOKEN="$token"
  docker_args+=(-e HUB_PAT_TOKEN)
fi
[ -n "$user" ] && server_args+=("--username=$user")
image="${DSG_DOCKERHUB_IMAGE:-mcp/dockerhub@sha256:76454af4edfd21571d9740113104d0d9f707220453d1c8f7c9971b21848d4248}"
exec docker run -i --rm --init ${docker_args[@]+"${docker_args[@]}"} "$image" "${server_args[@]}"
