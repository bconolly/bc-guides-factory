import contextlib
import csv
import io
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

EXPERIMENT = Path(__file__).resolve().parent.parent / "experiment"
sys.path.insert(0, str(EXPERIMENT))
import run  # noqa: E402

FAKE_CLAUDE = r'''#!/usr/bin/env python3
import json, os, shutil, subprocess, sys, time
from pathlib import Path

def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True)

tree = Path.cwd()
seen = {
    "argv": sys.argv[1:],
    "cwd": str(tree),
    "files": {str(p.relative_to(tree)): p.read_text() for p in tree.rglob("*")
              if p.is_file() and ".git" not in p.relative_to(tree).parts},
    "commits": git("rev-list", "--all", "--count").stdout.strip(),
    "remotes": git("remote").stdout.strip(),
    "status": git("status", "--porcelain").stdout,
    "has_finished": git("cat-file", "-e", os.environ["FAKE_FINISHED"] + "^{commit}").returncode == 0,
}
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(json.dumps(seen) + "\n")
mode = os.environ.get("FAKE_MODE", "ok")
if mode == "sleep":
    time.sleep(30)
if mode == "tamper":
    Path("Cargo.toml").write_text("agent")
    shutil.rmtree("crates/new")
    os.symlink(os.environ["FAKE_OUTSIDE"], "crates/new")
if mode == "cap":
    print(json.dumps({"is_error": True, "subtype": "error_max_budget_usd", "total_cost_usd": 2.01}))
    sys.exit(1)
if mode == "garbage":
    print("boom")
    sys.exit(1)
print(json.dumps({"is_error": False, "total_cost_usd": 0.5, "num_turns": 3, "usage": {"input_tokens": 7}}))
'''

HIDDEN_TESTS = '''cp "$(dirname "$0")/hidden/secret.rs" "$1/secret.rs"
echo lint_ok=true
grep -q finished "$1/Cargo.toml"
'''


def write(root, files):
    for name, text in files.items():
        path = Path(root) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)


def git(repo, *args):
    cmd = ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@invalid",
           "-c", "commit.gpgsign=false", *args]
    return subprocess.run(cmd, check=True, capture_output=True, text=True).stdout.strip()


def commit(repo, files):
    write(repo, files)
    git(repo, "add", "-A", "-f")
    git(repo, "commit", "-q", "-m", "c")
    return git(repo, "rev-parse", "HEAD")


class Experiment(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name).resolve()
        self.repo = self.tmp / "repo"
        self.repo.mkdir()
        git(self.repo, "init", "-q")
        self.base = commit(self.repo, {
            "Cargo.toml": "base", "src/lib.rs": "start", "CLAUDE.md": "rules\n",
            ".claude/settings.json": "{}", "docs/plan/plan.md": "plan", "docs/api.md": "api",
            "crates/x/.claude/y": "nested"})
        self.finished = commit(self.repo, {
            "Cargo.toml": "finished", "Cargo.lock": "lock", "crates/new/Cargo.toml": "new",
            "src/answer.rs": "the answer"})
        self.here = self.tmp / "experiment"
        self.runs = self.here / "runs"
        shutil.copytree(EXPERIMENT / "arms", self.here / "arms")
        write(self.here, {
            "tasks.csv": "task_id,dir,status\nt1,tasks/t1,ready\n",
            "repos.env": f"rust={self.repo}\n",
            "arms/static_snippets.md": "static entry\n",
            "tasks/t1/task.env": f"REPO=rust\nBASE_COMMIT={self.base}\nHEAD_COMMIT={self.finished}\n",
            "tasks/t1/prompt.md": "Do the work.",
            "tasks/t1/hidden_tests.sh": HIDDEN_TESTS,
            "tasks/t1/hidden/secret.rs": "hidden",
            "tasks/t1/start/crates/new/src/lib.rs": ""})
        write(self.tmp, {"bin/claude": FAKE_CLAUDE})
        (self.tmp / "bin/claude").chmod(0o755)
        self.patch(mock.patch.object(run, "HERE", self.here))
        self.patch(mock.patch.object(run, "RUNS", self.runs))
        self.patch(mock.patch.dict(os.environ, {
            "PATH": f"{self.tmp / 'bin'}{os.pathsep}{os.environ['PATH']}",
            "ARMATURE_EVAL_ROOT": str(self.tmp / "eval"), "FAKE_LOG": str(self.tmp / "seen.jsonl"),
            "FAKE_FINISHED": self.finished, "FAKE_MODE": "ok"}))

    def patch(self, patcher):
        patcher.start()
        self.addCleanup(patcher.stop)

    def main(self, *args, arms="A", reps=1, approved=None):
        approved = len(arms.split(",")) * reps if approved is None else approved
        argv = ["run.py", "--model", "m", "--arms", arms, "--reps", str(reps),
                "--approved-runs", str(approved), *args]
        out = io.StringIO()
        with mock.patch.object(sys, "argv", argv), contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(out):
            run.main()
        return out.getvalue()

    def seen(self):
        log = self.tmp / "seen.jsonl"
        return [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []

    def rows(self):
        with (self.runs / "results.csv").open() as f:
            return list(csv.DictReader(f))


class CleanStartTest(Experiment):
    def test_one_commit_without_the_answer(self):
        self.main()
        seen = self.seen()[0]
        self.assertFalse(seen["has_finished"])
        self.assertEqual((seen["commits"], seen["remotes"], seen["status"]), ("1", "", ""))
        self.assertEqual(seen["files"], {
            "Cargo.toml": "finished", "Cargo.lock": "lock", "crates/new/Cargo.toml": "new",
            "crates/new/src/lib.rs": "", "src/lib.rs": "start", "CLAUDE.md": "rules\n",
            "docs/api.md": "api"})

    def test_static_arm_is_part_of_the_one_commit(self):
        self.main(arms="C")
        seen = self.seen()[0]
        self.assertEqual(seen["files"]["CLAUDE.md"], "rules\nstatic entry\n")
        self.assertEqual(seen["status"], "")

    def test_tree_is_outside_the_factory_and_removed_after(self):
        self.main()
        tree = Path(self.seen()[0]["cwd"])
        self.assertTrue(tree.is_relative_to(self.tmp / "eval"))
        self.assertFalse(tree.parent.exists())

    def test_work_root_never_loses_files_it_did_not_make(self):
        write(self.tmp, {"eval/rag-experiment/keep": "mine"})
        self.main()
        self.assertEqual((self.tmp / "eval/rag-experiment/keep").read_text(), "mine")

    def test_work_root_inside_a_git_repo_is_refused(self):
        os.environ["ARMATURE_EVAL_ROOT"] = str(self.repo / "eval")
        with self.assertRaisesRegex(SystemExit, "git repository"):
            self.main()
        self.assertEqual(self.seen(), [])

    def test_work_root_inside_the_factory_is_refused(self):
        with mock.patch.object(run, "FACTORY", self.tmp), self.assertRaisesRegex(SystemExit, "factory"):
            self.main()
        self.assertEqual(self.seen(), [])

    def test_commit_ids_are_checked_before_any_run(self):
        for key in ("BASE_COMMIT", "HEAD_COMMIT"):
            good = {"BASE_COMMIT": self.base, "HEAD_COMMIT": self.finished}
            for bad in ("HEAD", "--output=x", self.base[:12], ""):
                env = "".join(f"{k}={v}\n" for k, v in {**good, key: bad}.items())
                write(self.here, {"tasks/t1/task.env": "REPO=rust\n" + env})
                with self.subTest(key=key, bad=bad), self.assertRaisesRegex(SystemExit, key):
                    self.main()
        self.assertEqual(self.seen(), [])

    def test_manifests_are_put_back_before_grading(self):
        outside = self.tmp / "outside"
        outside.mkdir()
        os.environ.update(FAKE_MODE="tamper", FAKE_OUTSIDE=str(outside))
        self.main()
        self.assertEqual(self.rows()[0]["passed"], "True")
        self.assertEqual(list(outside.iterdir()), [])


def flag(argv, name):
    return argv[argv.index(name) + 1]


class ToolRulesTest(Experiment):
    def test_library_arm_adds_only_the_tools_of_the_server_it_starts(self):
        self.main(arms="A,B,C")
        allowed, built_in, configs = {}, set(), {}
        for seen in self.seen():
            argv = seen["argv"]
            cfg = Path(flag(argv, "--mcp-config"))
            servers = list(json.loads(cfg.read_text())["mcpServers"])
            arm = "B" if servers else "A" if "static entry" not in seen["files"]["CLAUDE.md"] else "C"
            allowed[arm], configs[arm] = flag(argv, "--allowedTools").split(","), servers
            built_in.add((flag(argv, "--tools"), flag(argv, "--disallowedTools"),
                          flag(argv, "--permission-mode"), flag(argv, "--setting-sources")))
            self.assertIn("--strict-mcp-config", argv)
        self.assertEqual(configs, {"A": [], "B": ["snippets"], "C": []})
        self.assertEqual(allowed["A"], allowed["C"])
        self.assertEqual(allowed["B"], allowed["A"] + ["mcp__snippets__search_snippets",
                                                       "mcp__snippets__get_snippet"])
        server = (EXPERIMENT.parent / "rag/mcp_server.py").read_text()
        for tool in ("search_snippets", "get_snippet"):
            self.assertRegex(server, rf"def {tool}\(")
        self.assertEqual(built_in, {("Bash,Read,Edit,Write,Glob,Grep", "WebFetch,WebSearch,Task,Agent",
                                     "acceptEdits", "project")})
        for rule in allowed["A"]:
            self.assertRegex(rule, r"^Bash\((cargo (build|check|clippy|fmt|test|nextest run|tree)"
                                   r"|ls|cat|head|tail|grep|wc|git (status|diff|log)):\*\)$")


class CapsTest(Experiment):
    def test_every_run_has_a_budget_and_a_turn_cap(self):
        self.main()
        self.main("--max-budget-usd", "5", reps=2, approved=1)
        argv = [s["argv"] for s in self.seen()]
        self.assertEqual([flag(a, "--max-budget-usd") for a in argv], ["2.0", "5.0"])
        self.assertEqual([flag(a, "--max-turns") for a in argv], ["40", "40"])

    def test_bad_budget_is_refused(self):
        for bad in ("x", "0", "-1", "5.01", "nan", "inf", ""):
            with self.subTest(bad=bad), self.assertRaises(SystemExit):
                self.main(f"--max-budget-usd={bad}")
        self.assertEqual(self.seen(), [])

    def test_bad_turn_cap_is_refused(self):
        env = (self.here / "tasks/t1/task.env").read_text()
        for bad in ("0", "41", "-1", "many"):
            write(self.here, {"tasks/t1/task.env": f"{env}MAX_TURNS={bad}\n"})
            with self.subTest(bad=bad), self.assertRaisesRegex(SystemExit, "MAX_TURNS"):
                self.main()
        self.assertEqual(self.seen(), [])

    def test_capped_run_is_a_fail_with_its_cost_and_the_next_one_runs(self):
        os.environ["FAKE_MODE"] = "cap"
        self.main(reps=2)
        self.assertEqual([(r["passed"], r["is_error"], r["cost_usd"]) for r in self.rows()],
                         [("False", "True", "2.01")] * 2)

    def test_timed_out_or_unreadable_run_is_a_fail_with_no_cost(self):
        for reps, mode in enumerate(("sleep", "garbage"), 1):
            os.environ["FAKE_MODE"] = mode
            with self.subTest(mode=mode), mock.patch.object(run, "CLAUDE_TIMEOUT", 2):
                self.main(reps=reps, approved=1)
                row = self.rows()[-1]
                self.assertEqual((row["passed"], row["is_error"], row["cost_usd"]), ("False", "True", ""))

    def test_grading_that_times_out_is_a_fail_and_the_next_one_runs(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": "echo lint_ok=true\nsleep 30\n"})
        with mock.patch.object(run, "GRADE_TIMEOUT", 1):
            self.main(reps=2)
        self.assertEqual([(r["passed"], r["cost_usd"]) for r in self.rows()], [("False", "0.5")] * 2)


class ApprovalTest(Experiment):
    def test_paid_runs_need_the_exact_number_still_to_do(self):
        for wrong in ([], ["--approved-runs", "1"], ["--approved-runs", "3"]):
            argv = ["run.py", "--model", "m", "--arms", "A", "--reps", "2", *wrong]
            with self.subTest(wrong=wrong), mock.patch.object(sys, "argv", argv), \
                    contextlib.redirect_stdout(io.StringIO()), \
                    self.assertRaisesRegex(SystemExit, "--approved-runs 2"):
                run.main()
        self.assertEqual(self.seen(), [])

    def test_dry_run_needs_no_approval_and_runs_nothing(self):
        with mock.patch.object(sys, "argv", ["run.py", "--model", "m", "--dry-run"]), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            run.main()
        self.assertIn("9 runs planned, 9 to do", out.getvalue())
        self.assertEqual(self.seen(), [])

    def test_resume_counts_only_what_is_left(self):
        self.main()
        self.assertIn("2 runs planned, 1 to do", self.main(reps=2, approved=1))
        self.assertEqual(sorted(r["rep"] for r in self.rows()), ["1", "2"])


class PlanPropertyTest(unittest.TestCase):
    def test_each_run_once_and_a_resume_never_repeats_one(self):
        rng = random.Random(7)
        for case in range(300):
            tasks = [f"t{n}" for n in rng.sample(range(50), rng.randint(0, 6))]
            arms = rng.sample(run.ARMS, rng.randint(1, 3))
            reps = rng.randint(1, 4)
            plan = run.plan_runs(tasks, arms, reps, rng.randint(0, 999))
            wanted = {(t, a, r) for t in tasks for a in arms for r in range(1, reps + 1)}
            with self.subTest(case=case):
                self.assertEqual(sorted(plan), sorted(wanted))
                recorded = rng.sample(plan, rng.randint(0, len(plan)))
                rows = [{"task_id": t, "arm": a, "rep": str(r)} for t, a, r in recorded]
                todo = run.pending(plan, rows)
                self.assertEqual(len(todo), len(set(todo)))
                self.assertEqual(set(todo), wanted - set(recorded))

    def test_arms_and_reps_that_would_repeat_or_drop_runs_are_refused(self):
        for bad in (["--arms", "A,A"], ["--arms", "D"], ["--reps", "0"]):
            with self.subTest(bad=bad), mock.patch.object(sys, "argv", ["run.py", "--model", "m", "--dry-run", *bad]), \
                    contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                run.main()


class ScriptTest(unittest.TestCase):
    def test_experiment_sh_passes_the_approved_count_through(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            for name in ("_common.sh", "experiment.sh"):
                write(tmp, {f"scripts/{name}": (EXPERIMENT.parent / "scripts" / name).read_text()})
            write(tmp, {"experiment/tasks.csv": "a,b,c,d,e,f,status\n1,2,3,4,5,6,ready\n",
                        "experiment/repos.env": "rust=/r\n",
                        "bin/uv": '#!/bin/sh\necho "$@" >> "$UV_LOG"\necho 1\n', "bin/claude": "#!/bin/sh\n"})
            for name in ("uv", "claude"):
                (tmp / "bin" / name).chmod(0o755)
            env = {**os.environ, "PATH": f"{tmp / 'bin'}{os.pathsep}{os.environ['PATH']}",
                   "UV_LOG": str(tmp / "uv.log"), "RAG_EMBEDDER": "hash"}
            for cmd in ("pilot", "full"):
                subprocess.run(["bash", str(tmp / "scripts/experiment.sh"), cmd, "m", "--approved-runs", "9"],
                               check=True, capture_output=True, env=env)
            calls = [c for c in (tmp / "uv.log").read_text().splitlines() if "experiment/run.py" in c]
            self.assertEqual([bool(re.search(r"--approved-runs 9$", c)) for c in calls], [True, True])
            usage = subprocess.run(["bash", str(tmp / "scripts/experiment.sh")], capture_output=True, text=True, env=env)
            self.assertIn("--approved-runs", usage.stderr)


if __name__ == "__main__":
    unittest.main()
