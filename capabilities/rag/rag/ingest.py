"""Ingest library/ into Postgres: parse headers, chunk with tree-sitter, embed, upsert.

    python -m rag.ingest                 # ingest ./library
    python -m rag.ingest --path other/   # another folder
    python -m rag.ingest --force         # re-embed even if unchanged
    python -m rag.ingest --prune         # delete entries no longer on disk
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from psycopg.types.json import Jsonb

from . import config
from .chunking import chunk_code
from .db import connect
from .embed import embed_documents
from .library import Entry, load_library


def embed_text(e: Entry, code: str) -> str:
    # Title and when_to_use go into every chunk's embedding so a split chunk
    # (e.g. just the tests module) still carries the entry's intent.
    return f"{e.title}\n{e.when_to_use}\nframework: {', '.join(e.framework)}\n\n{code}"


def ingest(root: Path, force: bool = False, prune: bool = False) -> dict:
    entries = load_library(root)
    stats = {"seen": len(entries), "updated": 0, "unchanged": 0, "verified_updated": 0, "chunks": 0, "pruned": 0}
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, content_hash, verified_at::text FROM entries")
        existing = {r[0]: (r[1], r[2]) for r in cur.fetchall()}
        for e in entries:
            old_hash, old_verified = existing.get(e.id, (None, None))
            if not force and old_hash == e.content_hash + f":{config.EMBEDDER}":
                stats["unchanged"] += 1
                if old_verified != e.verified_at:
                    # Only the verified date moved (tests were re-run): no re-embedding needed.
                    cur.execute("UPDATE entries SET verified_at = %s WHERE id = %s", (e.verified_at, e.id))
                    stats["verified_updated"] += 1
                continue
            chunks = chunk_code(e.code, e.lang)
            vecs = embed_documents([embed_text(e, c.code) for c in chunks])
            cur.execute(
                """
                INSERT INTO entries (id, kind, lang, framework, title, when_to_use, deps,
                                     source, verified_at, content_hash, updated_at)
                VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s, now())
                ON CONFLICT (id) DO UPDATE SET
                    kind=EXCLUDED.kind, lang=EXCLUDED.lang, framework=EXCLUDED.framework,
                    title=EXCLUDED.title, when_to_use=EXCLUDED.when_to_use, deps=EXCLUDED.deps,
                    source=EXCLUDED.source, verified_at=EXCLUDED.verified_at,
                    content_hash=EXCLUDED.content_hash, updated_at=now()
                """,
                (e.id, e.kind, e.lang, e.framework, e.title, e.when_to_use, Jsonb(e.deps),
                 str(e.path), e.verified_at, e.content_hash + f":{config.EMBEDDER}"),
            )
            cur.execute("DELETE FROM chunks WHERE entry_id = %s", (e.id,))
            for c, v in zip(chunks, vecs):
                cur.execute(
                    "INSERT INTO chunks (entry_id, ordinal, symbol, code, token_est, embedding)"
                    " VALUES (%s,%s,%s,%s,%s,%s)",
                    (e.id, c.ordinal, c.symbol, c.code, c.token_est, v),
                )
            stats["updated"] += 1
            stats["chunks"] += len(chunks)
        if prune:
            cur.execute("DELETE FROM entries WHERE NOT (id = ANY(%s))", ([e.id for e in entries],))
            stats["pruned"] = cur.rowcount
        conn.commit()
    return stats


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--path", default="library")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--prune", action="store_true")
    a = ap.parse_args()
    print(json.dumps(ingest(Path(a.path), a.force, a.prune), indent=2))


if __name__ == "__main__":
    main()
