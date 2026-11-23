"""Help choose RAG_MIN_VECTOR_SIM from your own data (needs real embeddings).

For every labelled query it records the cosine similarity of the best *expected* entry
(what the floor must not cut) and, for every off-topic query, the highest similarity of
anything returned (what the floor must cut). If the two ranges do not overlap, any value
between them works; the script prints the gap. If they overlap, no single floor separates
them and you are choosing a trade-off.

    python -m eval.calibrate_threshold

With RAG_EMBEDDER=hash the numbers are meaningless; the script refuses.
"""
from __future__ import annotations

import statistics
from pathlib import Path

from rag import config
from rag.search import search

from .hit_rate import load


def main() -> None:
    if config.EMBEDDER == "hash":
        raise SystemExit("Refusing: hash embedder similarities are not semantic. Use real embeddings.")
    labelled = load(Path("eval/retrieval_eval.jsonl"))
    if Path("eval/own_queries.jsonl").exists():
        labelled += load(Path("eval/own_queries.jsonl"), source="own")
    off = load(Path("eval/offtopic_queries.jsonl"))

    # min_vec_sim=-1 and vector mode: see raw similarities, ignoring the floor.
    pos = []
    for q in labelled:
        sims = [h.vec_sim for h in search(q["query"], k=10, lang=q["lang"], mode="vector", min_vec_sim=-1)
                if h.entry_id in q["expected"]]
        if sims:
            pos.append((max(sims), q))
    neg = [max((h.vec_sim for h in search(q["query"], k=5, lang=q.get("lang"), mode="vector", min_vec_sim=-1)), default=0.0)
           for q in off]
    ps = sorted(p for p, _ in pos)
    print(f"on-topic (best expected entry): n={len(ps)} min={ps[0]:.3f} p10={ps[len(ps)//10]:.3f} "
          f"median={statistics.median(ps):.3f}")
    print(f"off-topic (best returned):      n={len(neg)} max={max(neg):.3f} median={statistics.median(neg):.3f}")
    print(f"current floor RAG_MIN_VECTOR_SIM={config.MIN_VECTOR_SIM}")
    if max(neg) < ps[0]:
        print(f"Separable: any floor in ({max(neg):.3f}, {ps[0]:.3f}) cuts all off-topic and no on-topic hit.")
    else:
        cut = sum(p < max(neg) for p in ps)
        print(f"Overlap: a floor at {max(neg):.3f} would cut {cut} of {len(ps)} on-topic vector hits. "
              "Remember a text match keeps a hit regardless of the floor.")


if __name__ == "__main__":
    main()
