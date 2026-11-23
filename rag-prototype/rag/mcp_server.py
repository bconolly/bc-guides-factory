"""MCP server exposing the snippet library to Claude Code (stdio).

Register (from the repo you are coding in):
    claude mcp add snippets -- uv run --directory /path/to/rag-prototype python -m rag.mcp_server

Tools:
    search_snippets(query, lang?, kind?, framework?, k=2, max 3) -> best matches, capped by token budget
    get_snippet(entry_id) -> every chunk of one entry
"""
from __future__ import annotations

import json
import os
import time
from pathlib import Path

from mcp.server.mcpserver import MCPServer

from . import config
from .db import connect
from .search import search, within_budget

server = MCPServer("snippets")
# Optional log of every call, so the experiment can count retrieval calls and tokens added.
LOG = os.environ.get("RAG_MCP_LOG")


def _log(record: dict) -> None:
    if LOG:
        with Path(LOG).open("a") as f:
            f.write(json.dumps(record) + "\n")


def _fmt(h) -> str:
    verified = f"verified {h.verified_at}" if h.verified_at else "NOT verified"
    fence = "rust" if h.lang == "rust" else "tsx"
    return (f"### {h.title}\nid: {h.entry_id} | {h.kind} | {', '.join(h.framework)} | {verified}\n"
            f"When to use: {h.when_to_use}\n```{fence}\n{h.code}\n```")


@server.tool()
def search_snippets(query: str, lang: str | None = None, kind: str | None = None,
                    framework: str | None = None, k: int = config.MCP_DEFAULT_K) -> str:
    """Search the vetted Rust and React/shadcn snippet library before writing boilerplate.

    Use for: axum/tokio/sqlx/serde/clap patterns, error types, test patterns (Rust #[test],
    Vitest + React Testing Library), shadcn Form/Table/Dialog, TanStack Query.
    lang: "rust" or "ts" (React/TSX is "ts"; "react" and "tsx" are accepted). kind: template | snippet | test_pattern | convention.
    Returns up to k matches (default 2, at most 3) as code, within a fixed token budget.
    Results are ranked, not filtered by relevance: ignore any that do not fit the task.
    """
    t0 = time.time()
    try:
        hits = within_budget(search(query, k=config.clamp_k(k), lang=lang, kind=kind, framework=framework))
    except ValueError as e:  # bad lang/kind value: tell the agent instead of returning nothing
        _log({"tool": "search_snippets", "query": query, "lang": lang, "kind": kind, "error": str(e)})
        return str(e)
    _log({"tool": "search_snippets", "query": query, "lang": lang, "kind": kind,
          "ids": [h.entry_id for h in hits], "token_est": sum(h.token_est for h in hits),
          "ms": round((time.time() - t0) * 1000)})
    if not hits:
        return "No matching snippets. Proceed without the library."
    return "\n\n".join(_fmt(h) for h in hits)


@server.tool()
def get_snippet(entry_id: str) -> str:
    """Return every chunk of one library entry, by id (from search_snippets)."""
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT code FROM chunks WHERE entry_id = %s ORDER BY ordinal", (entry_id,))
        rows = [r[0] for r in cur.fetchall()]
    _log({"tool": "get_snippet", "id": entry_id, "token_est": sum(len(r) for r in rows) // 3})
    return "\n\n".join(rows) if rows else f"No entry {entry_id!r}."


if __name__ == "__main__":
    server.run()
