import contextlib
import csv
import io
import os
import random
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "experiment"))
import analyse  # noqa: E402

BASE = {"task_id": "t1", "rep": "1", "is_error": "False", "cost_usd": "1.0", "input_tokens": "1",
        "cache_creation_tokens": "1", "cache_read_tokens": "1", "output_tokens": "1",
        "num_turns": "3", "mcp_calls": "0"}


def run_analyse(rows, with_lint=True, args=()):
    fields = list(BASE) + ["arm", "passed"] + (["lint_ok"] if with_lint else [])
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "results.csv"
        with open(path, "w", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=fields, extrasaction="ignore")
            w.writeheader()
            w.writerows({**BASE, **r} for r in rows)
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["analyse.py", "--results", str(path), *args]
        try:
            with contextlib.redirect_stdout(out):
                analyse.main()
        finally:
            sys.argv = argv
        return out.getvalue()


class LintRateTest(unittest.TestCase):
    def test_rate(self):
        rs = [{"lint_ok": "True"}, {"lint_ok": "False"}, {"lint_ok": "True"}, {"lint_ok": "True"}]
        self.assertEqual(analyse.lint_rate(rs), 0.75)

    def test_missing_or_empty_is_none(self):
        self.assertIsNone(analyse.lint_rate([{}, {"lint_ok": ""}]))

    def test_report_shows_lint_per_arm(self):
        out = run_analyse([
            {"arm": "A", "passed": "True", "lint_ok": "True"},
            {"arm": "A", "passed": "True", "lint_ok": "False"},
            {"arm": "B", "passed": "True", "lint_ok": "True"},
        ])
        self.assertIn("lint=50%", out)
        self.assertIn("lint=100%", out)
        self.assertIn("'lint_rate': 0.5", out)

    def test_old_file_without_lint_column(self):
        out = run_analyse([{"arm": "A", "passed": "True"}, {"arm": "B", "passed": "True"}], with_lint=False)
        self.assertIn("lint=-", out)
        self.assertIn("'lint_rate': None", out)


def arm(name, task="t1", passed="True", cost="1.0", **more):
    return {"arm": name, "task_id": task, "passed": passed, "cost_usd": cost, **more}


def winning_rows():
    return [arm("A", cost="1.0"), arm("B", cost="0.5", mcp_calls="2"), arm("C", cost="0.9")]


class EarlyWarningTest(unittest.TestCase):
    def test_library_runs_that_never_called_the_library_are_counted(self):
        out = run_analyse([arm("A"), arm("B", mcp_calls="2"), arm("B", rep="2"), arm("B", rep="3", mcp_calls="")])
        self.assertIn("Arm B runs that never called the library: 2 of 3", out)

    def test_tasks_an_arm_never_passed_are_named_as_left_out(self):
        rows = [arm(a, t) for t in ("t1", "t2", "t3", "t4") for a in ("A", "B")]
        rows[2]["passed"] = rows[5]["passed"] = "False"
        out = run_analyse(rows[:-1])
        self.assertIn("left out of the paired comparison because arm A or B never passed them: 3 of 4 (t2, t3, t4)", out)
        self.assertIn("Paired tasks with passes in A and B: 1", out)

    def test_go_without_a_missing_cost(self):
        out = run_analyse(winning_rows())
        self.assertIn("\nGO\n", out)
        self.assertNotIn("WARNING", out)

    def test_an_empty_cost_is_warned_about_and_blocks_go(self):
        for name in ("A", "B", "C"):
            out = run_analyse(winning_rows() + [arm(name, passed=str(name == "B"), cost="", rep="2")])
            with self.subTest(arm=name):
                self.assertIn(f"WARNING: 1 run(s) have an empty cost (capped or timed out): t1 {name} 2", out)
                self.assertNotIn("\nGO\n", out)
                self.assertIn("NO-GO", out)
                self.assertIn("cost -20% True | pass rate held True | beats C True", out)

    def test_missing_tokens_block_go_under_the_token_metric(self):
        rows = [arm("A", output_tokens="9"), arm("B"), arm("C", output_tokens="5")]
        self.assertIn("\nGO\n", run_analyse(rows, args=("--metric", "tokens")))
        out = run_analyse(rows + [arm("B", passed="False", output_tokens="", rep="2")], args=("--metric", "tokens"))
        self.assertIn("t1 B 2", out)
        self.assertNotIn("\nGO\n", out)


class RowOrderPropertyTest(unittest.TestCase):
    def test_the_order_of_result_rows_never_changes_the_analysis(self):
        seed = int(os.environ.get("RAG_ANALYSE_SEED") or random.randrange(2**32))
        rng = random.Random(seed)
        for case in range(200):
            rows = [arm(name, f"t{t}", rng.choice(("True", "True", "False")),
                        rng.choice(("", "0.1", "0.2", "0.3", "0.7", "1.9")), rep=str(rep),
                        mcp_calls=rng.choice(("0", "1", "")), lint_ok=rng.choice(("True", "False", "")),
                        num_turns=rng.choice(("3", "8", "")))
                    for t in range(rng.randint(1, 4)) for name in rng.sample(("A", "B", "C"), rng.randint(1, 3))
                    for rep in range(1, rng.randint(2, 5))]
            args = ("--metric", rng.choice(("cost", "tokens")))
            first = run_analyse(rows, args=args)
            rng.shuffle(rows)
            with self.subTest(replay=f"RAG_ANALYSE_SEED={seed}", case=case):
                self.assertEqual(run_analyse(rows, args=args), first)


if __name__ == "__main__":
    unittest.main()
