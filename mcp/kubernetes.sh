#!/usr/bin/env bash
# Launches the Kubernetes MCP server (containers/kubernetes-mcp-server,
# npm package pinned below: bump the version to update) over stdio for
# the plugin's mcp/servers.json. It uses your kubeconfig ($KUBECONFIG, or
# ~/.kube/config) and its current context.
#
# DSG_K8S_MODE (the plugin's k8s_mode option) picks what it may do:
#   read-only  (default) only tools marked read-only
#   no-delete  also create and update, but no delete or other destructive tools
#   full       everything
# Every mode refuses Secrets, so their values never reach the transcript.
# Kubernetes RBAC on your kubeconfig's identity is the real limit; these
# modes are guardrails on top of it.

set -u
VERSION=0.2.0
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mode="${DSG_K8S_MODE:-}"
case "$mode" in '${'*|'') mode=read-only ;; esac

args=(--config "$here/kubernetes/config.toml")
case "$mode" in
  read-only) ;;
  no-delete|full) args+=(--config-dir "$here/kubernetes/$mode") ;;
  *) echo "dsg-ai-tools kubernetes: unknown k8s_mode '$mode' (use read-only, no-delete or full)." >&2; exit 1 ;;
esac

kubeconfig="${KUBECONFIG:-$HOME/.kube/config}"
if [ ! -e "${kubeconfig%%:*}" ]; then
  echo "dsg-ai-tools kubernetes: no kubeconfig at ${kubeconfig%%:*}; set up cluster access (or KUBECONFIG) first." >&2
  exit 1
fi

if command -v npx >/dev/null 2>&1; then
  exec npx -y "kubernetes-mcp-server@$VERSION" "${args[@]}"
elif command -v uvx >/dev/null 2>&1; then
  exec uvx "kubernetes-mcp-server@$VERSION" "${args[@]}"
fi
echo "dsg-ai-tools kubernetes: needs npx (Node.js) or uvx (uv) to run kubernetes-mcp-server." >&2
exit 1
