"""Primary retrieval metric: hit rate @1/@3 and MRR@10 on the labelled query set.

    python -m eval.hit_rate                      # hybrid, with lang filter
    python -m eval.hit_rate --mode vector        # compare retrievers
    python -m eval.hit_rate --no-lang-filter     # harder: search both languages
    python -m eval.hit_rate --out eval/results/hybrid.json

A query is a hit@k if ANY of its expected entry ids is in the top k.

Your own queries: put them in eval/own_queries.jsonl (same format as retrieval_eval.jsonl,
see eval/own_queries.example.jsonl). If that file exists it is loaded automatically and the
results gain a `by_source` block (claude = written by Claude from the library, gramcast = written by Claude from Gramcast's code, own = written by you), so the
two are never averaged together unnoticed.

Off-topic queries (eval/offtopic_queries.jsonl) have no expected entry; the right answer is
"No matching snippets". They are reported separately as `offtopic`: how many returned nothing.
"""
from __future__ import annotations

import argparse
import json
import statistics
from pathlib import Path

from rag import config
from rag.search import search


def load(path: Path, source: str = "claude") -> list[dict]:
    return [{"source": source, **json.loads(l)} for l in path.read_text().splitlines() if l.strip()]


def evaluate_offtopic(queries: list[dict], mode: str) -> dict:
    rows = [{"id": q["id"], "query": q["query"], "returned": [h.entry_id for h in search(q["query"], k=5, lang=q.get("lang"), mode=mode)]}
            for q in queries]
    return {"n": len(rows), "returned_nothing": sum(not r["returned"] for r in rows),
            "avg_results": round(statistics.fmean(len(r["returned"]) for r in rows), 2) if rows else 0,
            "leaks": [r for r in rows if r["returned"]]}


def evaluate(queries: list[dict], mode: str, lang_filter: bool) -> dict:
    rows = []
    for q in queries:
        hits = search(q["query"], k=10, lang=q["lang"] if lang_filter else None, mode=mode)
        ids = [h.entry_id for h in hits]
        rank = next((i + 1 for i, e in enumerate(ids) if e in q["expected"]), None)
        rows.append({**q, "rank": rank, "top3": ids[:3]})

    def summary(rs: list[dict]) -> dict:
        n = len(rs)
        return {
            "n": n,
            "hit@1": round(sum(r["rank"] == 1 for r in rs) / n, 3),
            "hit@3": round(sum(bool(r["rank"]) and r["rank"] <= 3 for r in rs) / n, 3),
            "mrr@10": round(statistics.fmean(1 / r["rank"] if r["rank"] else 0 for r in rs), 3),
        }

    return {
        "mode": mode, "lang_filter": lang_filter, "embedder": config.EMBEDDER, "model": config.EMBED_MODEL,
        "all": summary(rows),
        "by_lang": {l: summary([r for r in rows if r["lang"] == l]) for l in sorted({r["lang"] for r in rows})},
        "by_source": {s: summary([r for r in rows if r["source"] == s]) for s in sorted({r["source"] for r in rows})},
        "misses@3": [{"id": r["id"], "query": r["query"], "expected": r["expected"], "got": r["top3"]}
                     for r in rows if not (r["rank"] and r["rank"] <= 3)],
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--set", default="eval/retrieval_eval.jsonl")
    ap.add_argument("--own", default="eval/own_queries.jsonl", help="your own queries, loaded if the file exists")
    ap.add_argument("--gramcast", default="eval/gramcast_queries.jsonl",
                    help="queries written by Claude from Gramcast's code (source: gramcast), loaded if the file exists")
    ap.add_argument("--offtopic", default="eval/offtopic_queries.jsonl")
    ap.add_argument("--mode", choices=["hybrid", "vector", "text"], default="hybrid")
    ap.add_argument("--no-lang-filter", action="store_true")
    ap.add_argument("--out")
    a = ap.parse_args()
    queries = load(Path(a.set))
    if Path(a.gramcast).exists():
        queries += load(Path(a.gramcast), source="gramcast")
    if Path(a.own).exists():
        queries += load(Path(a.own), source="own")
    res = evaluate(queries, a.mode, not a.no_lang_filter)
    if Path(a.offtopic).exists():
        res["offtopic"] = evaluate_offtopic(load(Path(a.offtopic)), a.mode)
    if config.EMBEDDER == "hash":
        res["warning"] = "hash embedder: smoke test only, not a measure of retrieval quality"
    text = json.dumps(res, indent=2)
    if a.out:
        Path(a.out).parent.mkdir(parents=True, exist_ok=True)
        Path(a.out).write_text(text)
    print(json.dumps({k: res[k] for k in ("mode", "lang_filter", "embedder", "all", "by_lang", "by_source", "offtopic") if k in res}, indent=2))
    print(f"{len(res['misses@3'])} misses at k=3 (see --out file for details)")


if __name__ == "__main__":
    main()
