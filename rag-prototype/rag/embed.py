"""Embedding clients.

nomic-embed-text expects task prefixes: "search_document: " for stored text and
"search_query: " for queries. Without them retrieval quality drops.
"""
from __future__ import annotations

import hashlib
import math
import re

import httpx

from . import config


def _ollama(texts: list[str]) -> list[list[float]]:
    # /api/embed accepts a list of inputs and returns {"embeddings": [[...], ...]}
    resp = httpx.post(
        f"{config.OLLAMA_URL}/api/embed",
        json={"model": config.EMBED_MODEL, "input": texts},
        timeout=120,
    )
    resp.raise_for_status()
    vecs = resp.json()["embeddings"]
    if vecs and len(vecs[0]) != config.EMBED_DIM:
        raise RuntimeError(
            f"{config.EMBED_MODEL} returned {len(vecs[0])} dims but the schema expects "
            f"{config.EMBED_DIM}. Change vector(768) in sql/001_schema.sql and RAG_EMBED_DIM."
        )
    return vecs


def _hash(texts: list[str]) -> list[list[float]]:
    """Hashed bag-of-identifiers vector. NOT a semantic embedding.

    Exists only so the pipeline (SQL, HNSW, RRF, evals) can be smoke-tested
    without Ollama. Never judge retrieval quality from it.
    """
    out = []
    for t in texts:
        v = [0.0] * config.EMBED_DIM
        for tok in re.findall(r"[a-z0-9_]+", t.lower()):
            h = int.from_bytes(hashlib.blake2b(tok.encode(), digest_size=8).digest(), "big")
            v[h % config.EMBED_DIM] += 1.0 if (h >> 63) else -1.0
        n = math.sqrt(sum(x * x for x in v)) or 1.0
        out.append([x / n for x in v])
    return out


def _embed(texts: list[str]) -> list[list[float]]:
    if config.EMBEDDER == "ollama":
        return _ollama(texts)
    if config.EMBEDDER == "hash":
        return _hash(texts)
    raise ValueError(f"Unknown RAG_EMBEDDER {config.EMBEDDER!r}")


def embed_documents(texts: list[str], batch: int = 16) -> list[list[float]]:
    out: list[list[float]] = []
    for i in range(0, len(texts), batch):
        out += _embed(["search_document: " + t for t in texts[i : i + batch]])
    return out


def embed_query(text: str) -> list[float]:
    return _embed(["search_query: " + text])[0]
