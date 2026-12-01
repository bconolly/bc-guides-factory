"""Settings from environment variables, with defaults matching docker-compose.yml."""
import os

DATABASE_URL = os.environ.get(
    "RAG_DATABASE_URL", f"postgresql://rag:rag@localhost:{os.environ.get('RAG_DB_PORT', '5433')}/rag"
)
OLLAMA_URL = os.environ.get("OLLAMA_URL", "http://localhost:11434")
EMBED_MODEL = os.environ.get("RAG_EMBED_MODEL", "nomic-embed-text")
EMBED_DIM = int(os.environ.get("RAG_EMBED_DIM", "768"))
# "ollama" for real use. "hash" is an offline smoke-test embedder only (see embed.py).
EMBEDDER = os.environ.get("RAG_EMBEDDER", "ollama")
# Chunks larger than this (rough tokens) are split at tree-sitter item boundaries.
MAX_CHUNK_TOKENS = int(os.environ.get("RAG_MAX_CHUNK_TOKENS", "1200"))
# Cap on what one search_snippets call returns to Claude Code.
RESULT_TOKEN_BUDGET = int(os.environ.get("RAG_RESULT_TOKEN_BUDGET", "3000"))
# Relevance floor. A result is kept only if it matched at least MIN_TEXT_TERMS distinct
# query terms in the text index (a single generic word such as "module" or "list" is not
# enough; queries with fewer terms need all of them), or its cosine similarity (1 - cosine distance) to the query is at least this value. RRF scores cannot be
# used for this: they depend on rank alone, so the best vector-only result always scores
# 1/61 whether or not it is relevant. 0 disables the floor.
# 0.65 is set from one real run (nomic-embed-text, 23/11/2026): the 8 off-topic queries peaked at
# 0.626 and the first guess of 0.55 let fillers through (0.55 to 0.59). Only 8 off-topic samples,
# so re-run `python -m eval.calibrate_threshold` after adding queries of your own.
MIN_VECTOR_SIM = float(os.environ.get("RAG_MIN_VECTOR_SIM", "0.65"))
MIN_TEXT_TERMS = int(os.environ.get("RAG_MIN_TEXT_TERMS", "3"))

# search_snippets (MCP) returns the top-ranked entries with no minimum score, so extra
# results are often unrelated (about 500 tokens each). Default to 2 and cap at 3.
MCP_DEFAULT_K = int(os.environ.get("RAG_MCP_DEFAULT_K", "2"))
MCP_MAX_K = int(os.environ.get("RAG_MCP_MAX_K", "3"))


def clamp_k(k: int) -> int:
    return max(1, min(k, MCP_MAX_K))
