#!/usr/bin/env bash
# Exercises install.sh and hooks/rules-link.sh against throwaway HOMEs.
# install.sh cases drive the real Claude Code CLI (plugin commands make no
# model calls and need no login), installing this checkout as a local
# directory marketplace. Set CLAUDE_BIN if `claude` isn't on PATH.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
CLAUDE_BIN="${CLAUDE_BIN:-$(command -v claude || true)}"
[ -n "$CLAUDE_BIN" ] || fail "claude CLI not found; set CLAUDE_BIN"
export CLAUDE_BIN DSG_MARKETPLACE_SOURCE="$REPO_DIR"
unset CLAUDE_CONFIG_DIR DSG_SUBAGENT_MODEL DSG_RULES_NO_LINK
# Don't let a parent Claude Code session's environment leak into the CLI.
unset CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT CLAUDE_PLUGIN_ROOT

HOOK="$REPO_DIR/hooks/rules-link.sh"
ID=dsg-ai-tools@dsg-ai-tools
newhome() { rm -rf "$WORK/h"; mkdir -p "$WORK/h"; export HOME="$WORK/h"; }
inst() { "$REPO_DIR/install.sh" "$@" >"$WORK/out" 2>&1; }
js() { python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))" "$@"; }

echo "== fresh install: plugin enabled, auto-update on, rules linked"
newhome
inst || { cat "$WORK/out"; fail "install failed"; }
S="$HOME/.claude/settings.json"
[ "$(js "$S" "d['enabledPlugins']['$ID']")" = True ] || fail "not enabled"
[ "$(js "$S" "d['extraKnownMarketplaces']['dsg-ai-tools']['autoUpdate']")" = True ] || fail "autoUpdate not set"
L="$HOME/.claude/rules/dsg-ai-tools"
[ -L "$L" ] || fail "rules link missing"
[ -f "$L/task-routing.md" ] || fail "rules link doesn't resolve to global/rules"
inst --check || { cat "$WORK/out"; fail "--check failed after install"; }

echo "== re-run is a no-op that succeeds"
before="$(cat "$S")"
inst || { cat "$WORK/out"; fail "re-run failed"; }
[ "$(cat "$S")" = "$before" ] || fail "re-run changed settings.json"

echo "== user's own rules and settings are left alone"
echo mine > "$HOME/.claude/rules/mine.md"
python3 - "$S" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["model"] = "opus"; json.dump(d, open(sys.argv[1], "w"))
PY
inst || fail "install with user files failed"
[ "$(cat "$HOME/.claude/rules/mine.md")" = mine ] || fail "user rule changed"
[ "$(js "$S" "d['model']")" = opus ] || fail "user setting lost"

echo "== --check fails when the rules link is missing"
rm "$L"
! inst --check || fail "--check passed without the rules link"

echo "== a symlinked rules dir is refused, not written into"
newhome
mkdir -p "$WORK/elsewhere" "$HOME/.claude"
ln -s "$WORK/elsewhere" "$HOME/.claude/rules"
! inst || fail "install passed with a symlinked rules dir"
grep -q "is a symlink" "$WORK/out" || fail "no explanation for symlinked rules dir"
[ -z "$(ls -A "$WORK/elsewhere")" ] || fail "wrote into the symlinked rules dir's target"
rm -rf "$WORK/elsewhere"

echo "== CLAUDE_CONFIG_DIR is honored"
newhome
CLAUDE_CONFIG_DIR="$WORK/h/cfg" inst || { cat "$WORK/out"; fail "install with CLAUDE_CONFIG_DIR failed"; }
[ -L "$WORK/h/cfg/rules/dsg-ai-tools" ] || fail "rules link not under CLAUDE_CONFIG_DIR"
[ ! -e "$HOME/.claude/settings.json" ] || fail "wrote to ~/.claude despite CLAUDE_CONFIG_DIR"

echo "== no CLI: fails when not installed, succeeds when already installed"
newhome
! CLAUDE_BIN= PATH=/usr/bin:/bin inst || fail "passed with no CLI and nothing installed"
grep -q "claude CLI not found" "$WORK/out" || fail "no CLI message"
inst || fail "install failed"
CLAUDE_BIN= PATH=/usr/bin:/bin inst || { cat "$WORK/out"; fail "failed with no CLI but installed"; }
grep -q "already installed" "$WORK/out" || fail "didn't report the existing install"

echo "== DSG_SUBAGENT_MODEL: set, check, ignore junk, unset"
DSG_SUBAGENT_MODEL=sonnet inst || fail "set failed"
[ "$(js "$S" "d['env']['CLAUDE_CODE_SUBAGENT_MODEL']")" = sonnet ] || fail "not set"
DSG_SUBAGENT_MODEL=sonnet inst --check || fail "check failed"
inst || fail "plain re-run failed"
[ "$(js "$S" "d['env']['CLAUDE_CODE_SUBAGENT_MODEL']")" = sonnet ] || fail "plain re-run removed it"
DSG_SUBAGENT_MODEL='bad;model' inst || fail "junk value failed the install"
[ "$(js "$S" "d['env']['CLAUDE_CODE_SUBAGENT_MODEL']")" = sonnet ] || fail "junk value applied"
DSG_SUBAGENT_MODEL=unset inst || fail "unset failed"
[ "$(js "$S" "'env' in d")" = False ] || fail "empty env block left behind"

echo "== rules-link hook: relative link into the cache, re-pointed per version"
newhome
C="$HOME/.claude"
for v in 1.0 2.0; do mkdir -p "$C/plugins/cache/dsg-ai-tools/dsg-ai-tools/$v/global/rules"; done
CLAUDE_PLUGIN_ROOT="$C/plugins/cache/dsg-ai-tools/dsg-ai-tools/1.0" "$HOOK" >"$WORK/out"
[ ! -s "$WORK/out" ] || fail "hook printed output"
[ "$(readlink "$C/rules/dsg-ai-tools")" = ../plugins/cache/dsg-ai-tools/dsg-ai-tools/1.0/global/rules ] \
  || fail "not a relative link: $(readlink "$C/rules/dsg-ai-tools")"
CLAUDE_PLUGIN_ROOT="$C/plugins/cache/dsg-ai-tools/dsg-ai-tools/2.0" "$HOOK"
[ "$(readlink "$C/rules/dsg-ai-tools")" = ../plugins/cache/dsg-ai-tools/dsg-ai-tools/2.0/global/rules ] \
  || fail "not re-pointed to the new version"

echo "== rules-link hook: config dir reached through a symlink still gets a relative link"
ln -s "$C" "$WORK/h/linked"
CLAUDE_CONFIG_DIR="$WORK/h/linked" CLAUDE_PLUGIN_ROOT="$(cd "$C" && pwd -P)/plugins/cache/dsg-ai-tools/dsg-ai-tools/1.0" "$HOOK"
case "$(readlink "$C/rules/dsg-ai-tools")" in ../*) ;; *) fail "absolute link through symlinked config dir";; esac

echo "== rules-link hook: leaves a non-symlink alone, opt-out removes its link"
CLAUDE_PLUGIN_ROOT="$C/plugins/cache/dsg-ai-tools/dsg-ai-tools/1.0" DSG_RULES_NO_LINK=1 "$HOOK"
[ ! -e "$C/rules/dsg-ai-tools" ] || fail "opt-out didn't remove the link"
mkdir "$C/rules/dsg-ai-tools"
CLAUDE_PLUGIN_ROOT="$C/plugins/cache/dsg-ai-tools/dsg-ai-tools/1.0" "$HOOK"
[ -d "$C/rules/dsg-ai-tools" ] && [ ! -L "$C/rules/dsg-ai-tools" ] || fail "replaced a user directory"

echo "== rules-link hook: no plugin root is a silent no-op"
env -u CLAUDE_PLUGIN_ROOT "$HOOK" || fail "non-zero exit"

echo "install tests OK"
