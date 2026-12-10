#!/usr/bin/env bash
# Enable (or remove) the snippets MCP server for the project you run this from, through the armature-rag plugin.
#   cd /path/to/your/project && /path/to/bc-guides-factory/capabilities/rag/scripts/mcp-add.sh
#   cd /path/to/your/project && /path/to/bc-guides-factory/capabilities/rag/scripts/mcp-add.sh --remove
# Uses Claude Code's local scope (.claude/settings.local.json): private to you, so nobody else who
# clones the project is affected. An older direct 'snippets' registration is removed.
. "$(dirname "$0")/_common.sh"
need claude "Install Claude Code: https://docs.claude.com/en/docs/claude-code"
market="$(cd "$ROOT/../../plugins" && pwd)"
plugin=armature-rag@armature
target="$CALLER_PWD"
cd "$target"
if claude mcp get snippets >/dev/null 2>&1; then
  claude mcp remove snippets -s local >/dev/null && say "Removed the older direct MCP server 'snippets' from $target"
fi
if [ "${1:-}" = "--remove" ]; then
  if claude mcp get plugin:armature-rag:snippets >/dev/null 2>&1; then
    claude plugin uninstall "$plugin" --scope local >/dev/null && say "Removed the $plugin plugin from $target"
  else
    say "The $plugin plugin is not enabled in $target"
  fi
  exit 0
fi
if claude mcp get plugin:armature-rag:snippets >/dev/null 2>&1; then
  say "The $plugin plugin is already enabled here ($target)"
else
  say "Enabling the $plugin plugin in $target (local scope)"
  claude plugin marketplace add "$market" >/dev/null
  claude plugin install "$plugin" --scope local
fi
