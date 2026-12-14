#!/usr/bin/env bash
# Installs the dsg-ai-tools Claude Code plugin for this user, so its skills,
# hooks and global rules are available in every project:
#   1. `claude plugin install` from the dsg-ai-tools marketplace (user
#      scope), with marketplace autoUpdate on, so later releases arrive
#      without re-running this.
#   2. Links the plugin's global/rules into <config dir>/rules/dsg-ai-tools
#      right away (hooks/rules-link.sh keeps it current at every session
#      start after that), so the first session already has the rules.
#   3. Opt-in: DSG_SUBAGENT_MODEL=<model> sets CLAUDE_CODE_SUBAGENT_MODEL
#      (default model for unassigned sub-agents); =unset removes it.
#
# Run by VS Code's dotfiles feature after cloning this repo, or by hand.
# `install.sh --check` verifies everything without changing anything.
#
# DSG_MARKETPLACE_SOURCE overrides where the plugin comes from (default
# devsetgo/dsg-ai-tools on GitHub). Point it at a local clone to develop
# the plugin: a directory marketplace loads in place, so edits apply at
# the next session start or /reload-plugins.
# CLAUDE_BIN overrides which `claude` binary is used.
# Honors CLAUDE_CONFIG_DIR, like Claude Code itself.
set -euo pipefail

if [ -z "${HOME:-}" ]; then
  echo "error: \$HOME is not set -- can't determine where to install to." >&2
  exit 1
fi

MODE=install
case "${1:-}" in
  "") ;;
  --check) MODE=check ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"
SOURCE="${DSG_MARKETPLACE_SOURCE:-devsetgo/dsg-ai-tools}"
NAME=dsg-ai-tools
ID="$NAME@$NAME"
failures=0

fail() { echo "error: $*" >&2; failures=$((failures + 1)); }
have_python() { command -v python3 >/dev/null 2>&1; }
settings() { python3 "$REPO_DIR/scripts/settings_json.py" "$@"; }

# A dotfiles run happens before VS Code installs its extensions' PATH
# entries, so also look for the CLI bundled with the VS Code extension.
find_claude() {
  local c
  if [ -n "${CLAUDE_BIN:-}" ]; then echo "$CLAUDE_BIN"; return; fi
  if c="$(command -v claude 2>/dev/null)"; then echo "$c"; return; fi
  [ -x "$HOME/.local/bin/claude" ] && { echo "$HOME/.local/bin/claude"; return; }
  c="$(ls -d "$HOME"/.vscode*/extensions/anthropic.claude-code-*/resources/native-binary/claude 2>/dev/null \
    | sort -V | tail -n1)"
  [ -n "$c" ] && [ -x "$c" ] && echo "$c"
}

# The directory the plugin loads from: the folder itself for a local
# directory marketplace, otherwise its versioned cache copy. Empty when
# it isn't installed.
plugin_root() {
  have_python || return 0
  python3 - "$CLAUDE_DIR/plugins/installed_plugins.json" "$ID" "${DSG_MARKETPLACE_SOURCE:-}" <<'PY'
import json, os, sys
path, pid, src = sys.argv[1:4]
try:
    entries = json.load(open(path))["plugins"].get(pid, [])
except (OSError, ValueError, KeyError, AttributeError):
    sys.exit(0)
for e in entries:
    if e.get("scope") == "user":
        if src and os.path.isdir(src):
            print(os.path.abspath(src))
        else:
            print(e.get("installPath", ""))
        break
PY
}

CLAUDE="$(find_claude || true)"

if [ "$MODE" = install ]; then
  mkdir -p "$CLAUDE_DIR"
  if [ -n "$CLAUDE" ]; then
    "$CLAUDE" plugin install "$NAME" --marketplace "$SOURCE" --scope user \
      || fail "'claude plugin install $NAME --marketplace $SOURCE' failed."
  elif [ -n "$(plugin_root)" ]; then
    # e.g. a devcontainer sharing the host's config dir: already installed.
    echo "claude CLI not found, but $ID is already installed in $CLAUDE_DIR."
  else
    fail "claude CLI not found (set CLAUDE_BIN, or install Claude Code and re-run)."
  fi
fi

root="$(plugin_root)"

if [ "$MODE" = check ]; then
  if [ -n "$root" ] && [ -d "$root" ]; then echo "ok: $ID installed ($root)"
  else fail "$ID is not installed (run install.sh)."; fi
fi

if ! have_python; then
  echo "warning: python3 not found -- can't check or update $SETTINGS (autoUpdate, DSG_SUBAGENT_MODEL)." >&2
elif [ -n "$root" ]; then
  if [ "$MODE" = check ]; then
    settings check "$SETTINGS" "enabledPlugins.$ID" true \
      && echo "ok: $ID enabled" || fail "$ID is not enabled in $SETTINGS."
    settings check "$SETTINGS" "extraKnownMarketplaces.$NAME.autoUpdate" true \
      && echo "ok: $NAME marketplace auto-updates" \
      || echo "warning: $NAME marketplace autoUpdate is off in $SETTINGS (re-run install.sh)." >&2
  # update, not set: an entry with no source would be rejected.
  elif settings update "$SETTINGS" "extraKnownMarketplaces.$NAME.autoUpdate" true; then
    echo "$NAME marketplace set to auto-update"
  else
    echo "warning: couldn't turn on autoUpdate for $NAME in $SETTINGS." >&2
  fi
fi

# Global rules link.
link="$CLAUDE_DIR/rules/$NAME"
if [ -n "$root" ] && [ "${DSG_RULES_NO_LINK:-}" != 1 ]; then
  if [ -L "$CLAUDE_DIR/rules" ]; then
    fail "$CLAUDE_DIR/rules is a symlink ($(readlink "$CLAUDE_DIR/rules")); remove it so the plugin's rules can be linked inside it."
  elif [ "$MODE" = install ]; then
    "$REPO_DIR/hooks/rules-link.sh" "$root"
    if [ -L "$link" ]; then echo "Linked global rules: $link -> $(readlink "$link")"
    else fail "couldn't link global rules at $link (is something else there?)."; fi
  elif [ -L "$link" ] && [ "$(cd "$link" 2>/dev/null && pwd -P)" = "$(cd "$root/global/rules" && pwd -P)" ]; then
    echo "ok: global rules linked at $link"
  else
    fail "global rules link $link is missing or stale (re-run install.sh, or start a session)."
  fi
fi

# Opt-in: default model for sub-agents that aren't assigned one some other
# way (a per-call model or an agent definition's model still wins). Off
# unless DSG_SUBAGENT_MODEL is set, because a model preference is personal
# rather than a convention. With it unset, an existing value is left alone,
# so a dotfiles re-run without the variable never undoes it;
# DSG_SUBAGENT_MODEL=unset removes it.
if [ -n "${DSG_SUBAGENT_MODEL:-}" ] && have_python; then
  key=env.CLAUDE_CODE_SUBAGENT_MODEL
  case "$DSG_SUBAGENT_MODEL" in
    *[!A-Za-z0-9._-]*)
      echo "warning: DSG_SUBAGENT_MODEL='$DSG_SUBAGENT_MODEL' isn't a model alias or ID; ignoring it." >&2 ;;
    unset)
      [ "$MODE" = install ] && settings unset "$SETTINGS" "$key" \
        && echo "CLAUDE_CODE_SUBAGENT_MODEL removed from $SETTINGS" ;;
    *)
      value="\"$DSG_SUBAGENT_MODEL\""
      if [ "$MODE" = check ]; then
        settings check "$SETTINGS" "$key" "$value" \
          && echo "ok: CLAUDE_CODE_SUBAGENT_MODEL=$DSG_SUBAGENT_MODEL" \
          || echo "warning: CLAUDE_CODE_SUBAGENT_MODEL isn't $DSG_SUBAGENT_MODEL in $SETTINGS (re-run install.sh)" >&2
      else
        settings set "$SETTINGS" "$key" "$value" \
          && echo "CLAUDE_CODE_SUBAGENT_MODEL=$DSG_SUBAGENT_MODEL set in $SETTINGS" \
          || echo "warning: couldn't set CLAUDE_CODE_SUBAGENT_MODEL in $SETTINGS (left unchanged)." >&2
      fi ;;
  esac
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures problem(s) -- see errors above." >&2
  exit 1
fi
