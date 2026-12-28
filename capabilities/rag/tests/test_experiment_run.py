import contextlib
import csv
import io
import json
import os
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
import json, os, subprocess, sys, time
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
    Path("crates/new/Cargo.toml").unlink()
    Path("crates/new").rmdir()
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

    def main(self, *args, arms="A", reps=1):
        argv = ["run.py", "--model", "m", "--arms", arms, "--reps", str(reps), *args]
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


if __name__ == "__main__":
    unittest.main()
