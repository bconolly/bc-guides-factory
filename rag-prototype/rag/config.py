"""Settings from environment variables, with defaults matching docker-compose.yml."""
import os

DATABASE_URL = os.environ.get("RAG_DATABASE_URL", "postgresql://rag:rag@localhost:5433/rag")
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
# 0.55 is a starting guess for nomic-embed-text, NOT a measured value: calibrate it with
# `python -m eval.calibrate_threshold` against your own queries before relying on it.
MIN_VECTOR_SIM = float(os.environ.get("RAG_MIN_VECTOR_SIM", "0.55"))
MIN_TEXT_TERMS = int(os.environ.get("RAG_MIN_TEXT_TERMS", "2"))
