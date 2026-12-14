#!/usr/bin/env bash
# Fails when the plugin's always-on context cost (what every session pays,
# mostly skill names and descriptions) exceeds the budget, so a new or
# wordier skill can't quietly raise the cost of every session in every
# project. Installs this checkout into a throwaway config and reads
# `claude plugin details`. MCP tool schemas aren't counted: Claude Code
# loads them only when a task needs them.
#
# Raise DSG_TOKEN_BUDGET deliberately, in the same PR as the skill that
# needs it. Set CLAUDE_BIN if `claude` isn't on PATH.
set -euo pipefail

BUDGET="${DSG_TOKEN_BUDGET:-2000}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLAUDE_BIN="${CLAUDE_BIN:-$(command -v claude || true)}"
[ -n "$CLAUDE_BIN" ] || { echo "claude CLI not found; set CLAUDE_BIN" >&2; exit 1; }
CFG="$(mktemp -d)"
trap 'rm -rf "$CFG"' EXIT
unset CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT CLAUDE_PLUGIN_ROOT

export CLAUDE_CONFIG_DIR="$CFG"
"$CLAUDE_BIN" plugin install dsg-ai-tools --marketplace "$REPO_DIR" --scope user >/dev/null
details="$(cd "$CFG" && "$CLAUDE_BIN" plugin details dsg-ai-tools)"
echo "$details" | sed -n '/Projected token cost/,$p'

tokens="$(echo "$details" | sed -n 's/.*Always-on:[^0-9]*\([0-9,]*\).*/\1/p' | head -n1 | tr -d ,)"
[ -n "$tokens" ] || { echo "couldn't read the always-on cost from 'claude plugin details'" >&2; exit 1; }
if [ "$tokens" -gt "$BUDGET" ]; then
  echo "FAIL: always-on cost ~$tokens tokens exceeds the budget of $BUDGET (DSG_TOKEN_BUDGET)." >&2
  echo "Shorten skill descriptions, or raise the budget deliberately in this PR." >&2
  exit 1
fi
echo "token budget OK: ~$tokens of $BUDGET always-on tokens"
