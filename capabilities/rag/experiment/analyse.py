"""Analyse runs/results.csv against the decision rule fixed in the spec (22/11/2026):

  GO if arm B lowers median cost per PASSING task by >= 20% against A,
  B's pass rate is not lower than A's, and B beats C. Compared per task (paired).

    python experiment/analyse.py [--results experiment/runs/results.csv] [--metric cost|tokens|fresh]

--metric picks what "cost" means in the rule (no API key needed for tokens/fresh):
  cost    total_cost_usd reported by `claude -p` (default; may be notional on a subscription)
  tokens  input + cache creation + cache read + output tokens
  fresh   input + cache creation + output tokens (leaves out cache reads)
"""
from __future__ import annotations

import argparse
import csv
import statistics
from collections import defaultdict
from pathlib import Path

MIN_SAVING = 0.20
FLOAT_DIVISION_ERROR = 1e-9


def f(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def metric_value(r, metric):
    """One run's cost under the chosen metric, or None if the fields are missing."""
    if metric == "cost":
        return f(r["cost_usd"])
    parts = [f(r["input_tokens"]), f(r["cache_creation_tokens"]), f(r["output_tokens"])]
    if metric == "tokens":
        parts.append(f(r["cache_read_tokens"]))
    if any(p is None for p in parts):
        return None
    return sum(parts)


def lint_rate(rs):
    """Share of runs with lint_ok == "True", or None if the column is missing/empty (old results files)."""
    vals = [r.get("lint_ok") for r in rs if r.get("lint_ok") not in (None, "")]
    return sum(v == "True" for v in vals) / len(vals) if vals else None


def fmt_pct(x):
    return f"{x:.0%}" if x is not None else "-"


def missing_warning(rows, metric):
    """Names the runs with no figure and what they do to the result, or None. The file's order does not show."""
    missing = [r for r in rows if r["_m"] is None]
    if not missing:
        return None
    runs = sorted(f"{r['task_id']} {r['arm']} {r['rep']}" for r in missing)
    arms = sorted({r["arm"] for r in missing})
    what = "an empty cost" if metric == "cost" else f"empty {metric} fields"
    flattered = f"arm {arms[0]} look cheaper than it was" if len(arms) == 1 else f"arms {', '.join(arms)} look cheaper than they were"
    return (f"WARNING: {len(runs)} run(s) have {what} (capped or timed out): {', '.join(runs)}\n"
            f"They count as 0, which makes {flattered}.")


def warn_unused_library(rows):
    library = [r for r in rows if r["arm"] == "B"]
    if library:
        unused = sum(int(r["mcp_calls"] or 0) == 0 for r in library)
        print(f"Arm B runs that never called the library: {unused} of {len(library)}")


def report_left_out(tasks, paired):
    left = [t for t in tasks if t not in paired]
    print(f"Tasks left out of the paired comparison (arm A or B never passed them, or has no figure for a pass): "
          f"{len(left)} of {len(tasks)}" + (f" ({', '.join(left)})" if left else ""))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--metric", choices=["cost", "tokens", "fresh"], default="cost")
    ap.add_argument("--results", default=str(Path(__file__).parent / "runs/results.csv"))
    a = ap.parse_args()
    rows = list(csv.DictReader(open(a.results)))
    for r in rows:
        r["_m"] = metric_value(r, a.metric)
    if not rows:
        raise SystemExit("no runs yet")

    by = defaultdict(list)  # (task, arm) -> rows
    for r in rows:
        by[(r["task_id"], r["arm"])].append(r)
    tasks = sorted({r["task_id"] for r in rows})
    arms = sorted({r["arm"] for r in rows})

    def cell(task, arm):
        rs = by.get((task, arm), [])
        passing = [r["_m"] for r in rs if r["passed"] == "True" and r["_m"] is not None]
        return {
            "n": len(rs),
            "pass_rate": sum(r["passed"] == "True" for r in rs) / len(rs) if rs else None,
            # cost per passing task = total spend / passes (a failed run's spend still counts)
            "cost_per_pass": (sum(r["_m"] or 0 for r in rs) / max(1, sum(r["passed"] == "True" for r in rs))
                              if rs and any(r["passed"] == "True" for r in rs) else None),
            "median_cost_passing": statistics.median(passing) if passing else None,
            "median_turns": statistics.median([f(r["num_turns"]) or 0 for r in rs]) if rs else None,
            "mcp_calls": sum(int(r["mcp_calls"] or 0) for r in rs),
            "lint_rate": lint_rate(rs),
        }

    unit = "USD" if a.metric == "cost" else "tokens"
    print(f"Per task ({a.metric} per passing run in {unit}, pass rate, lint pass rate, median turns)")
    print("task".ljust(12) + "".join(f"{arm:>40}" for arm in arms))
    table = {t: {arm: cell(t, arm) for arm in arms} for t in tasks}
    for t in tasks:
        line = t.ljust(12)
        for arm in arms:
            c = table[t][arm]
            cp = (f"{c['cost_per_pass']:.3f}" if a.metric == "cost" else f"{c['cost_per_pass']:.0f}") if c["cost_per_pass"] is not None else "  -  "
            pr = fmt_pct(c["pass_rate"])
            line += f"{cp:>12} {pr:>6} lint={fmt_pct(c['lint_rate']):<5} t={c['median_turns'] or '-':<6}"
        print(line)

    def overall(arm):
        rs = [r for r in rows if r["arm"] == arm]
        return {
            "pass_rate": sum(r["passed"] == "True" for r in rs) / len(rs),
            "lint_rate": lint_rate(rs),
            "median_cost_per_pass": statistics.median(
                [table[t][arm]["cost_per_pass"] for t in tasks if table[t][arm]["cost_per_pass"] is not None] or [float("nan")]),
        }

    summ = {arm: overall(arm) for arm in arms}
    warning = missing_warning(rows, a.metric)
    if warning:
        print(warning)
    warn_unused_library(rows)
    print("\nOverall:", {k: {m: (round(v, 4) if v is not None else None) for m, v in d.items()} for k, d in summ.items()})
    print("(lint_rate is reported only; it is not part of the decision rule.)")

    if {"A", "B"} <= set(arms):
        # Paired: tasks where both A and B have at least one pass.
        paired = [t for t in tasks if table[t]["A"]["cost_per_pass"] and table[t]["B"]["cost_per_pass"]]
        rel = [table[t]["B"]["cost_per_pass"] / table[t]["A"]["cost_per_pass"] - 1 for t in paired]
        med_change = statistics.median(rel) if rel else None
        print(f"\nPaired tasks with passes in A and B: {len(paired)}")
        report_left_out(tasks, paired)
        if med_change is not None:
            print(f"Median per-task change in {a.metric} per pass, B vs A: {med_change:+.1%}")
            wins = sum(r < 0 for r in rel)
            print(f"B cheaper on {wins}/{len(rel)} tasks")
        cond_cost = med_change is not None and med_change <= -MIN_SAVING + FLOAT_DIVISION_ERROR
        cond_pass = summ["B"]["pass_rate"] >= summ["A"]["pass_rate"]
        cond_c = ("C" in arms and summ["B"]["median_cost_per_pass"] < summ["C"]["median_cost_per_pass"]
                  and summ["B"]["pass_rate"] >= summ["C"]["pass_rate"])
        print(f"\nDecision rule: cost -20% {cond_cost} | pass rate held {cond_pass} | beats C {cond_c}")
        print("GO" if cond_cost and cond_pass and cond_c else "NO-GO (or not enough data)")
        if warning:
            print(warning)
        if "C" in arms and not cond_c and cond_cost:
            print("Note: if C matches B, a better CLAUDE.md is the cheaper answer.")


if __name__ == "__main__":
    main()
