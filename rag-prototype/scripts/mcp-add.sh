#!/usr/bin/env bash
# Register the snippets MCP server with Claude Code for the repo you run this from.
#   cd /path/to/your/project && /path/to/rag-prototype/scripts/mcp-add.sh
. "$(dirname "$0")/_common.sh"
need claude "Install Claude Code: https://docs.claude.com/en/docs/claude-code"
target="$CALLER_PWD"
cd "$target"
if claude mcp get snippets >/dev/null 2>&1; then
  say "MCP server 'snippets' already registered here ($target)"
else
  say "Registering MCP server 'snippets' in $target"
  claude mcp add snippets \
    -e RAG_DATABASE_URL="$RAG_DATABASE_URL" -e OLLAMA_URL="$OLLAMA_URL" -e RAG_EMBED_MODEL="$RAG_EMBED_MODEL" \
    -- uv run --directory "$ROOT" python -m rag.mcp_server
fi
