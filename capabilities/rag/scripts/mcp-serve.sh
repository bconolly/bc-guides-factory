#!/usr/bin/env bash
. "$(dirname "$0")/_common.sh"
exec uv run --quiet python -m rag.mcp_server
