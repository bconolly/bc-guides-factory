#!/usr/bin/env bash
# Register (or remove) the snippets MCP server with Claude Code for the project you run this from.
#   cd /path/to/your/project && /path/to/bc-guides-factory/capabilities/rag/scripts/mcp-add.sh
#   cd /path/to/your/project && /path/to/bc-guides-factory/capabilities/rag/scripts/mcp-add.sh --remove
# Uses Claude Code's local scope: private to you, not written to the project's .mcp.json, so nobody
# else who clones the project is affected.
. "$(dirname "$0")/_common.sh"
need claude "Install Claude Code: https://docs.claude.com/en/docs/claude-code"
target="$CALLER_PWD"
cd "$target"
if [ "${1:-}" = "--remove" ]; then
  if claude mcp get snippets >/dev/null 2>&1; then
    claude mcp remove snippets -s local >/dev/null && say "Removed MCP server 'snippets' from $target"
  else
    say "MCP server 'snippets' is not registered in $target"
  fi
  exit 0
fi
if claude mcp get snippets >/dev/null 2>&1; then
  say "MCP server 'snippets' already registered here ($target)"
else
  say "Registering MCP server 'snippets' in $target (local scope)"
  claude mcp add snippets -s local \
    -e RAG_DATABASE_URL="$RAG_DATABASE_URL" -e OLLAMA_URL="$OLLAMA_URL" -e RAG_EMBED_MODEL="$RAG_EMBED_MODEL" \
    -- uv run --directory "$ROOT" python -m rag.mcp_server
fi
