#!/usr/bin/env bash
# SessionStart hook (and run once by install.sh): keeps one symlink,
#   <config dir>/rules/dsg-ai-tools -> <this plugin>/global/rules
# so Claude Code loads the plugin's global rules as real user rules in
# every project. Plugins can't ship always-loaded rules themselves, and
# rules injected as hook context are weaker: they don't survive
# compaction and don't support `paths:` frontmatter.
#
# The plugin cache path changes with every version, so the link is
# re-pointed each session; rules from an update apply from the session
# after it. The link is relative when the plugin lives under the config
# dir, so it still resolves in a devcontainer that mounts the host's
# config dir at a different path.
#
# Touches only that one link: the user's own rules are never changed.
# Silent and exit 0 in every case, because hook stdout lands in the
# session's context and a hook must never block a session.
# DSG_RULES_NO_LINK=1 removes the link and keeps it removed.
#
# usage: rules-link.sh [PLUGIN_ROOT]   (default: $CLAUDE_PLUGIN_ROOT)

root="${1:-${CLAUDE_PLUGIN_ROOT:-}}"
cfg="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
rules="$cfg/rules"
link="$rules/dsg-ai-tools"

[ -n "$root" ] && [ -d "$root/global/rules" ] || exit 0

# A rules dir that is itself a symlink points somewhere this hook doesn't
# own (another tool's checkout, say); writing into it would put the link
# there, so leave it alone.
[ -L "$rules" ] && exit 0

if [ "${DSG_RULES_NO_LINK:-}" = 1 ]; then
  [ -L "$link" ] && rm -f "$link"
  exit 0
fi

# Something other than a symlink at that name belongs to the user.
[ -e "$link" ] && [ ! -L "$link" ] && exit 0

target="$root/global/rules"
for base in "$cfg" "$(cd "$cfg" 2>/dev/null && pwd -P)"; do
  case "$target" in
    "$base"/*) target="../${target#"$base"/}"; break ;;
  esac
done

[ "$(readlink "$link" 2>/dev/null)" = "$target" ] && exit 0
mkdir -p "$rules" 2>/dev/null && ln -sfn "$target" "$link" 2>/dev/null
exit 0
