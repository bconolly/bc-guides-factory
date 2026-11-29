"""Hybrid retrieval: pgvector (HNSW, cosine) + Postgres full-text, fused by RRF.

    python -m rag.search "axum handler that returns JSON errors" --lang rust -k 3
    python -m rag.search "zod form" --mode text      # text-only, no Ollama needed
"""
from __future__ import annotations

import argparse
import json
import re
from dataclasses import asdict, dataclass, field

from . import config
from .db import connect
from .embed import embed_query
from .learnings import project_slug

RRF_K = 60          # standard RRF constant
CANDIDATES = 20     # top-N from each retriever before fusion

STOPWORDS = set("a an and are as at be by for from how i in is it of on or that the to use with when what".split())


@dataclass
class Hit:
    entry_id: str
    title: str
    kind: str
    lang: str
    framework: list[str]
    when_to_use: str
    verified_at: str | None
    symbol: str | None
    code: str
    token_est: int
    score: float
    vec_rank: int | None
    text_rank: int | None
    vec_sim: float | None = None   # cosine similarity of the best vector candidate, if any
    deps: dict = field(default_factory=dict)  # for a learning: date, scope, project


def to_or_tsquery(q: str) -> str:
    # OR the terms: natural-language queries rarely contain every word in a snippet.
    toks = [t for t in re.findall(r"[A-Za-z0-9_]+", q.lower()) if t not in STOPWORDS]
    return " | ".join(dict.fromkeys(toks))


LANG_ALIASES = {"rust": "rust", "rs": "rust",
                "ts": "ts", "tsx": "ts", "typescript": "ts", "js": "ts", "jsx": "ts",
                "javascript": "ts", "react": "ts", "text": "text"}
KINDS = ("template", "snippet", "test_pattern", "convention", "learning")


def normalise_lang(lang: str | None) -> str | None:
    """The library tags React/TypeScript entries `ts`. Agents often send `react` or `tsx`;
    accept those, and refuse unknown values instead of silently matching nothing."""
    if not lang:
        return None
    try:
        return LANG_ALIASES[lang.strip().lower()]
    except KeyError:
        raise ValueError(f"Unknown lang {lang!r}. Use 'rust', 'ts' (React/TypeScript) or 'text'.") from None


def normalise_kind(kind: str | None) -> str | None:
    if not kind:
        return None
    if kind not in KINDS:
        raise ValueError(f"Unknown kind {kind!r}. Use one of: {', '.join(KINDS)}.")
    return kind


def query_terms(q: str) -> list[str]:
    return to_or_tsquery(q).split(" | ") if to_or_tsquery(q) else []


def search(query: str, k: int = 3, lang: str | None = None, kind: str | None = None,
           framework: str | None = None, mode: str = "hybrid",
           min_vec_sim: float | None = None, project: str | None = None) -> list[Hit]:
    """Hybrid search. A hit is dropped unless it matched >= config.MIN_TEXT_TERMS distinct query
    terms or its cosine similarity is >= min_vec_sim (default config.MIN_VECTOR_SIM)."""
    min_sim = config.MIN_VECTOR_SIM if min_vec_sim is None else min_vec_sim
    lang, kind = normalise_lang(lang), normalise_kind(kind)
    where, params = ["TRUE"], {}
    if lang:
        where.append("e.lang = %(lang)s"); params["lang"] = lang
    if kind:
        where.append("e.kind = %(kind)s"); params["kind"] = kind
    if framework:
        where.append("%(fw)s = ANY(e.framework)"); params["fw"] = framework
    if project:  # only learnings carry a project, in deps
        where.append("e.kind = 'learning' AND e.deps->>'project' = %(project)s"); params["project"] = project_slug(project)
    filt = " AND ".join(where)
    use_vec, use_text = mode in ("hybrid", "vector"), mode in ("hybrid", "text")
    params |= {"n": CANDIDATES, "rrf": RRF_K,
               "qv": embed_query(query) if use_vec else None,
               "qt": to_or_tsquery(query) or "x_no_terms_x", "min_sim": min_sim,
               "terms": query_terms(query), "min_terms": min(config.MIN_TEXT_TERMS, len(query_terms(query)))}

    # Metadata filter is applied inside each retriever, before ranking.
    # Note: with a filter, HNSW may return fewer than n rows (pgvector >= 0.8
    # offers hnsw.iterative_scan to fix that; at library sizes in the hundreds
    # a sequential scan is fast anyway).
    sql = f"""
    WITH vec AS (
        SELECT c.id, row_number() OVER (ORDER BY c.embedding <=> %(qv)s::vector) AS r,
               1 - (c.embedding <=> %(qv)s::vector) AS sim
        FROM chunks c JOIN entries e ON e.id = c.entry_id
        WHERE {filt} AND {'TRUE' if use_vec else 'FALSE'}
        ORDER BY c.embedding <=> %(qv)s::vector LIMIT %(n)s
    ), txt AS (
        SELECT c.id, row_number() OVER (ORDER BY ts_rank_cd(c.search_text, q) DESC) AS r,
               (SELECT count(*) FROM unnest(%(terms)s::text[]) t WHERE c.search_text @@ to_tsquery('simple', t)) AS nterms
        FROM chunks c JOIN entries e ON e.id = c.entry_id, to_tsquery('simple', %(qt)s) q
        WHERE {filt} AND {'TRUE' if use_text else 'FALSE'} AND c.search_text @@ q
        ORDER BY ts_rank_cd(c.search_text, q) DESC LIMIT %(n)s
    ), fused AS (
        SELECT coalesce(vec.id, txt.id) AS id, vec.r AS vr, txt.r AS tr, vec.sim AS vs, txt.nterms AS tn,
               coalesce(1.0/(%(rrf)s + vec.r), 0) + coalesce(1.0/(%(rrf)s + txt.r), 0) AS score
        FROM vec FULL OUTER JOIN txt ON vec.id = txt.id
    ), best AS (   -- one chunk per entry: the best-scoring one
        SELECT DISTINCT ON (c.entry_id) c.entry_id, f.*, c.symbol, c.code, c.token_est
        FROM fused f JOIN chunks c ON c.id = f.id
        ORDER BY c.entry_id, f.score DESC
    )
    SELECT b.entry_id, e.title, e.kind, e.lang, e.framework, e.when_to_use,
           e.verified_at::text, b.symbol, b.code, b.token_est, b.score, b.vr, b.tr, b.vs, e.deps
    FROM best b JOIN entries e ON e.id = b.entry_id
    WHERE b.tn >= %(min_terms)s OR b.vs >= %(min_sim)s
    ORDER BY b.score DESC LIMIT %(k)s
    """
    params["k"] = k
    with connect() as conn, conn.cursor() as cur:
        if not use_vec:
            sql = sql.replace("%(qv)s::vector", "NULL::vector")
        cur.execute(sql, params)
        return [Hit(*row[:10], float(row[10]), row[11], row[12], None if row[13] is None else float(row[13]), row[14] or {}) for row in cur.fetchall()]


def within_budget(hits: list[Hit], budget: int | None = None) -> list[Hit]:
    """Keep hits in rank order until the token budget is spent (always keep the first)."""
    budget = budget or config.RESULT_TOKEN_BUDGET
    out, used = [], 0
    for h in hits:
        if out and used + h.token_est > budget:
            break
        out.append(h); used += h.token_est
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("query")
    ap.add_argument("-k", type=int, default=3)
    ap.add_argument("--lang", help="rust or ts (react, tsx also accepted)")
    ap.add_argument("--kind", choices=list(KINDS))
    ap.add_argument("--framework")
    ap.add_argument("--project", help="learnings only: project name")
    ap.add_argument("--mode", choices=["hybrid", "vector", "text"], default="hybrid")
    ap.add_argument("--min-sim", type=float, help="cosine similarity floor for vector-only hits (default RAG_MIN_VECTOR_SIM)")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    hits = search(a.query, a.k, a.lang, a.kind, a.framework, a.mode, a.min_sim, a.project)
    if a.json:
        print(json.dumps([asdict(h) for h in hits], indent=2, default=str))
        return
    if not hits:
        print("No matching snippets.")
    for i, h in enumerate(hits, 1):
        print(f"{i}. [{h.score:.4f} v={h.vec_rank} t={h.text_rank} sim={'-' if h.vec_sim is None else f'{h.vec_sim:.2f}'}] {h.entry_id} - {h.title} (~{h.token_est} tok)")


if __name__ == "__main__":
    main()
