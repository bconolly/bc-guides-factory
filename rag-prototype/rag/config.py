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
