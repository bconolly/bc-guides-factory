import contextlib
import csv
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "experiment"))
import analyse  # noqa: E402

BASE = {"task_id": "t1", "rep": "1", "is_error": "False", "cost_usd": "1.0", "input_tokens": "1",
        "cache_creation_tokens": "1", "cache_read_tokens": "1", "output_tokens": "1",
        "num_turns": "3", "mcp_calls": "0"}


def run_analyse(rows, with_lint=True):
    fields = list(BASE) + ["arm", "passed"] + (["lint_ok"] if with_lint else [])
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "results.csv"
        with open(path, "w", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=fields, extrasaction="ignore")
            w.writeheader()
            w.writerows({**BASE, **r} for r in rows)
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["analyse.py", "--results", str(path)]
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


if __name__ == "__main__":
    unittest.main()
