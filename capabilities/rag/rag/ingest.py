"""Ingest library/ into Postgres: parse headers, chunk with tree-sitter, embed, upsert.

    python -m rag.ingest                 # ingest ./library
    python -m rag.ingest --path other/   # another folder
    python -m rag.ingest --force         # re-embed even if unchanged
    python -m rag.ingest --prune         # delete entries no longer on disk
    python -m rag.ingest --learnings ~/proj [--project-name N] [--prune]
        # one-way copy of ~/proj/docs/plan/learnings.md (read only); --prune drops this
        # project's learnings that were removed from the file. Never touches library entries.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from psycopg.types.json import Jsonb

from . import config
from .chunking import Chunk, chunk_code, token_estimate
from .db import connect
from .embed import embed_documents
from .learnings import id_prefix, load_learnings, project_name
from .library import Entry, load_library


def embed_text(e: Entry, code: str) -> str:
    # Title and when_to_use go into every chunk's embedding so a split chunk
    # (e.g. just the tests module) still carries the entry's intent.
    return f"{e.title}\n{e.when_to_use}\nframework: {', '.join(e.framework)}\n\n{code}"


def stamped_hash(content_hash: str) -> str:
    """Content hash plus what produced the vectors. Changing either the embedder or the model
    makes every stored hash stale, so the next ingest re-embeds instead of mixing vector spaces."""
    return f"{content_hash}:{config.EMBEDDER}:{config.EMBED_MODEL}"


SCHEMA_002 = Path(__file__).resolve().parent.parent / "sql" / "002_learning_kind.sql"
SCHEMA_003 = Path(__file__).resolve().parent.parent / "sql" / "003_source_ref.sql"


def ingest(root: Path, force: bool = False, prune: bool = False) -> dict:
    # Library prune must never delete learnings: they come from a project file, not library/.
    return _sync(load_library(root), force, ("DELETE FROM entries WHERE kind <> 'learning' AND NOT (id = ANY(%s))", ()) if prune else None)


def ingest_learnings(project_dir: Path, project: str | None = None, force: bool = False, prune: bool = False) -> dict:
    """One-way copy of the project's learnings.md into the RAG. Reads the file, never writes it."""
    name = project_name(project_dir, project)
    entries = load_learnings(project_dir, name)  # raises on a missing or unsafe file, before any prune
    prefix = id_prefix(name)
    stmt = ("DELETE FROM entries WHERE kind = 'learning' AND starts_with(id, %s) AND NOT (id = ANY(%s))", (prefix,))
    return _sync(entries, force, stmt if prune else None, migrate=True)


def _sync(entries: list[Entry], force: bool, prune_stmt: tuple[str, tuple] | None, migrate: bool = False) -> dict:
    stats = {"seen": len(entries), "updated": 0, "unchanged": 0, "verified_updated": 0, "chunks": 0, "pruned": 0}
    with connect() as conn, conn.cursor() as cur:
        if migrate:
            cur.execute(SCHEMA_002.read_text())  # idempotent: allows kind 'learning' and lang 'text'
        cur.execute(SCHEMA_003.read_text())  # idempotent; alters the table only if the columns are missing
        cur.execute("SELECT id, content_hash, verified_at::text FROM entries")
        existing = {r[0]: (r[1], r[2]) for r in cur.fetchall()}
        for e in entries:
            old_hash, old_verified = existing.get(e.id, (None, None))
            if not force and old_hash == stamped_hash(e.content_hash):
                stats["unchanged"] += 1
                if old_verified != e.verified_at:
                    # Only the verified date moved (tests were re-run): no re-embedding needed.
                    cur.execute("UPDATE entries SET verified_at = %s WHERE id = %s", (e.verified_at, e.id))
                    stats["verified_updated"] += 1
                continue
            chunks = [Chunk(0, None, e.code.strip(), token_estimate(e.code))] if e.lang == "text" else chunk_code(e.code, e.lang)
            vecs = embed_documents([embed_text(e, c.code) for c in chunks])
            cur.execute(
                """
                INSERT INTO entries (id, kind, lang, framework, title, when_to_use, deps,
                                     source, source_ref, source_quote, verified_at, content_hash, updated_at)
                VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s, now())
                ON CONFLICT (id) DO UPDATE SET
                    kind=EXCLUDED.kind, lang=EXCLUDED.lang, framework=EXCLUDED.framework,
                    title=EXCLUDED.title, when_to_use=EXCLUDED.when_to_use, deps=EXCLUDED.deps,
                    source=EXCLUDED.source, source_ref=EXCLUDED.source_ref,
                    source_quote=EXCLUDED.source_quote, verified_at=EXCLUDED.verified_at,
                    content_hash=EXCLUDED.content_hash, updated_at=now()
                """,
                (e.id, e.kind, e.lang, e.framework, e.title, e.when_to_use, Jsonb(e.deps),
                 str(e.path), e.source_ref, e.source_quote, e.verified_at, stamped_hash(e.content_hash)),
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
        if prune_stmt:
            sql, lead = prune_stmt
            cur.execute(sql, (*lead, [e.id for e in entries]))
            stats["pruned"] = cur.rowcount
        conn.commit()
    return stats


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--path", default="library")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--prune", action="store_true")
    ap.add_argument("--learnings", metavar="PROJECT_DIR", help="copy PROJECT_DIR/docs/plan/learnings.md (read only)")
    ap.add_argument("--project-name", help="id prefix for learnings (default: the folder name)")
    a = ap.parse_args()
    if a.learnings:
        try:
            result = ingest_learnings(Path(a.learnings), a.project_name, a.force, a.prune)
        except ValueError as e:
            raise SystemExit(f"error: {e}") from None
    else:
        result = ingest(Path(a.path), a.force, a.prune)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
