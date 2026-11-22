"""Secondary evaluation with Giskard v3 (giskard-checks).

Per labelled query it builds two scenarios:
  hit:<id>    deterministic FnCheck - an expected entry is in the top 3 (no LLM needed)
  judge:<id>  optional LLMJudge - is the top result a correct, usable starting point?

    python -m eval.giskard_eval                                   # deterministic only
    python -m eval.giskard_eval --judge anthropic/<model-id>      # also LLM judge
                                                                  # (needs ANTHROPIC_API_KEY)
Telemetry to Giskard is disabled here unless you set GISKARD_TELEMETRY_DISABLED=0.

The hit-rate script (eval/hit_rate.py) is the primary metric; this adds an
LLM view of usefulness, which costs API tokens (one judge call per query).
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path

os.environ.setdefault("GISKARD_TELEMETRY_DISABLED", "1")

from giskard.checks import LLMJudge, Scenario, Suite, from_fn, set_default_generator  # noqa: E402

from rag.search import search  # noqa: E402

JUDGE_PROMPT = """You are reviewing a code-snippet retrieval system used by a coding agent.
Developer request: {{ trace.last.inputs }}

Top retrieved snippet:
{{ trace.last.outputs.top }}

Would this snippet give the developer a correct and directly usable starting point for
their request (right language, right library, right pattern)? Minor adaptation is fine.
Return passed=true if yes, passed=false if it is the wrong pattern or misleading."""


def retrieve(q: dict):
    def run(inputs: str) -> dict:
        hits = search(inputs, k=3, lang=q["lang"])
        top = f"{hits[0].title}\n{hits[0].code}" if hits else "(nothing returned)"
        return {"ids": [h.entry_id for h in hits], "top": top}
    return run


def build_suite(queries: list[dict], judge: bool) -> Suite:
    suite = Suite(name="snippet-retrieval")
    for q in queries:
        expected = set(q["expected"])
        suite.append(
            Scenario(f"hit:{q['id']}")
            .interact(inputs=q["query"], outputs=retrieve(q))
            .check(from_fn(lambda trace, e=expected: bool(e & set(trace.last.outputs["ids"])),
                           name="expected entry in top 3"))
        )
        if judge:
            suite.append(
                Scenario(f"judge:{q['id']}")
                .interact(inputs=q["query"], outputs=retrieve(q))
                .check(LLMJudge(name="top result is usable", prompt=JUDGE_PROMPT))
            )
    return suite


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--set", default="eval/retrieval_eval.jsonl")
    ap.add_argument("--judge", help="provider/model for the LLM judge, e.g. anthropic/<model-id>")
    ap.add_argument("--limit", type=int, help="only the first N queries (judge runs cost money)")
    ap.add_argument("--out", default="eval/results/giskard.json")
    a = ap.parse_args()

    queries = [json.loads(l) for l in Path(a.set).read_text().splitlines() if l.strip()][: a.limit]
    if a.judge:
        set_default_generator(a.judge)
    result = build_suite(queries, judge=bool(a.judge)).run_sync()

    rows = [{"scenario": r.scenario_name, "passed": r.passed} for r in result.results]
    summary = {}
    for kind in ("hit", "judge"):
        rs = [r for r in rows if r["scenario"].startswith(kind + ":")]
        if rs:
            summary[kind] = {"n": len(rs), "pass_rate": round(sum(r["passed"] for r in rs) / len(rs), 3)}
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(json.dumps({"summary": summary, "scenarios": rows}, indent=2))
    print(json.dumps(summary, indent=2))
    print("failed:", [r["scenario"] for r in rows if not r["passed"]])


if __name__ == "__main__":
    main()
