"""Analyse runs/results.csv against the decision rule fixed in the spec (22/11/2026):

  GO if arm B lowers median cost per PASSING task by >= 20% against A,
  B's pass rate is not lower than A's, and B beats C. Compared per task (paired).

    python experiment/analyse.py [--results experiment/runs/results.csv]
"""
from __future__ import annotations

import argparse
import csv
import statistics
from collections import defaultdict
from pathlib import Path


def f(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", default=str(Path(__file__).parent / "runs/results.csv"))
    a = ap.parse_args()
    rows = list(csv.DictReader(open(a.results)))
    if not rows:
        raise SystemExit("no runs yet")

    by = defaultdict(list)  # (task, arm) -> rows
    for r in rows:
        by[(r["task_id"], r["arm"])].append(r)
    tasks = sorted({r["task_id"] for r in rows})
    arms = sorted({r["arm"] for r in rows})

    def cell(task, arm):
        rs = by.get((task, arm), [])
        passing = [f(r["cost_usd"]) for r in rs if r["passed"] == "True" and f(r["cost_usd"]) is not None]
        return {
            "n": len(rs),
            "pass_rate": sum(r["passed"] == "True" for r in rs) / len(rs) if rs else None,
            # cost per passing task = total spend / passes (a failed run's spend still counts)
            "cost_per_pass": (sum(f(r["cost_usd"]) or 0 for r in rs) / max(1, sum(r["passed"] == "True" for r in rs))
                              if rs and any(r["passed"] == "True" for r in rs) else None),
            "median_cost_passing": statistics.median(passing) if passing else None,
            "median_turns": statistics.median([f(r["num_turns"]) or 0 for r in rs]) if rs else None,
            "mcp_calls": sum(int(r["mcp_calls"] or 0) for r in rs),
        }

    print("Per task (cost per passing run in USD, pass rate, median turns)")
    print("task".ljust(12) + "".join(f"{arm:>28}" for arm in arms))
    table = {t: {arm: cell(t, arm) for arm in arms} for t in tasks}
    for t in tasks:
        line = t.ljust(12)
        for arm in arms:
            c = table[t][arm]
            cp = f"{c['cost_per_pass']:.3f}" if c["cost_per_pass"] is not None else "  -  "
            pr = f"{c['pass_rate']:.0%}" if c["pass_rate"] is not None else "-"
            line += f"{cp:>12} {pr:>6} t={c['median_turns'] or '-':<6}"
        print(line)

    def overall(arm):
        rs = [r for r in rows if r["arm"] == arm]
        return {
            "pass_rate": sum(r["passed"] == "True" for r in rs) / len(rs),
            "median_cost_per_pass": statistics.median(
                [table[t][arm]["cost_per_pass"] for t in tasks if table[t][arm]["cost_per_pass"] is not None] or [float("nan")]),
        }

    summ = {arm: overall(arm) for arm in arms}
    print("\nOverall:", {k: {m: round(v, 4) for m, v in d.items()} for k, d in summ.items()})

    if {"A", "B"} <= set(arms):
        # Paired: tasks where both A and B have at least one pass.
        pairs = [(table[t]["A"]["cost_per_pass"], table[t]["B"]["cost_per_pass"]) for t in tasks
                 if table[t]["A"]["cost_per_pass"] and table[t]["B"]["cost_per_pass"]]
        rel = [(b - a_) / a_ for a_, b in pairs]
        med_change = statistics.median(rel) if rel else None
        print(f"\nPaired tasks with passes in A and B: {len(pairs)}")
        if med_change is not None:
            print(f"Median per-task change in cost per pass, B vs A: {med_change:+.1%}")
            wins = sum(r < 0 for r in rel)
            print(f"B cheaper on {wins}/{len(rel)} tasks")
        cond_cost = med_change is not None and med_change <= -0.20
        cond_pass = summ["B"]["pass_rate"] >= summ["A"]["pass_rate"]
        cond_c = ("C" in arms and summ["B"]["median_cost_per_pass"] < summ["C"]["median_cost_per_pass"]
                  and summ["B"]["pass_rate"] >= summ["C"]["pass_rate"])
        print(f"\nDecision rule: cost -20% {cond_cost} | pass rate held {cond_pass} | beats C {cond_c}")
        print("GO" if cond_cost and cond_pass and cond_c else "NO-GO (or not enough data)")
        if "C" in arms and not cond_c and cond_cost:
            print("Note: if C matches B, a better CLAUDE.md is the cheaper answer.")


if __name__ == "__main__":
    main()
