import contextlib
import csv
import io
import json
import os
import pwd
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

EXPERIMENT = Path(__file__).resolve().parent.parent / "experiment"
sys.path.insert(0, str(EXPERIMENT))
import isolate  # noqa: E402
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
    "pid": os.getpid(),
}
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(json.dumps(seen) + "\n")
mode = os.environ.get("FAKE_MODE", "ok")
if mode == "escape":
    subprocess.Popen(["sleep", "20"], start_new_session=True)
if mode == "wipe":
    shutil.rmtree(tree)
if mode == "plant":
    for name in (".cargo/config.toml", "build.rs", "crates/extra/Cargo.toml"):
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text("agent")
if mode == "link":
    os.symlink(os.environ["FAKE_OUTSIDE"], ".cargo")
if mode == "free":
    print(json.dumps({"is_error": True, "total_cost_usd": 0, "usage": {"input_tokens": 0, "output_tokens": 0}}))
    sys.exit(1)
if mode in ("sleep", "escape"):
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


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return True


def wait_for(check, seconds=15):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if check():
            return True
        time.sleep(0.05)
    return False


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
            "src/answer.rs": "the answer", "build.rs": "finished build"})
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

    def argv(self, *args, arms="A", reps=1, approved=None):
        approved = len(arms.split(",")) * reps if approved is None else approved
        return ["--model", "m", "--arms", arms, "--reps", str(reps), "--approved-runs", str(approved), *args]

    def main(self, *args, **kw):
        out = io.StringIO()
        with mock.patch.object(sys, "argv", ["run.py", *self.argv(*args, **kw)]), contextlib.redirect_stdout(out), \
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

    def test_nothing_the_agent_left_can_steer_the_grading(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": 'cd "$1"\necho lint_ok=true\n'
                          'find . -path ./.git -prune -o -type f -print | sort\ncat build.rs\n'})
        write(self.tmp, {"outside/config.toml": "linked"})
        os.environ["FAKE_OUTSIDE"] = str(self.tmp / "outside")
        for reps, mode in enumerate(("plant", "link"), 1):
            os.environ["FAKE_MODE"] = mode
            self.main(reps=reps, approved=1)
            graded = (self.runs / f"t1-A-{reps}.hidden.txt").read_text()
            with self.subTest(mode=mode):
                self.assertNotIn("config.toml", graded)
                self.assertNotIn("crates/extra", graded)
                self.assertIn("./build.rs\n", graded)
                self.assertIn("finished build", graded)
        self.assertEqual((self.tmp / "outside/config.toml").read_text(), "linked")

    def test_work_root_holding_the_factory_is_refused(self):
        with mock.patch.object(run, "FACTORY", self.tmp / "eval/rag-experiment/factory"):
            (self.tmp / "eval/rag-experiment/factory").mkdir(parents=True)
            with self.assertRaisesRegex(SystemExit, "factory"):
                self.main()
        self.assertEqual(self.seen(), [])

    def test_work_root_inside_a_bare_repository_is_refused(self):
        git(self.tmp, "init", "-q", "--bare", "bare.git")
        os.environ["ARMATURE_EVAL_ROOT"] = str(self.tmp / "bare.git" / "eval")
        with self.assertRaisesRegex(SystemExit, "git repository"):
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

    def test_budget_ceiling_is_the_shared_spend_cap(self):
        lib = EXPERIMENT.parent.parent / "_lib/spend.sh"
        cap = re.search(r"^SPEND_RUN_CAP_USD=(\S+)$", lib.read_text(), re.M).group(1)
        self.assertEqual(run.budget_usd(cap), float(cap))
        with mock.patch.object(run.isolate, "run_cap", return_value=1.0), self.assertRaises(SystemExit):
            self.main()
        self.assertEqual(self.seen(), [])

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

    def test_timed_out_run_is_a_fail_with_no_cost(self):
        os.environ["FAKE_MODE"] = "sleep"
        with mock.patch.object(run, "CLAUDE_TIMEOUT", 2):
            self.main()
        row = self.rows()[-1]
        self.assertEqual((row["passed"], row["is_error"], row["cost_usd"]), ("False", "True", ""))

    def test_a_child_that_escapes_the_group_cannot_hold_the_runner(self):
        os.environ["FAKE_MODE"] = "escape"
        began = time.monotonic()
        with mock.patch.object(run, "CLAUDE_TIMEOUT", 2):
            self.main()
        self.assertLess(time.monotonic() - began, 15)

    def test_a_run_that_reports_nothing_stops_the_script_without_a_row(self):
        for mode in ("garbage", "free"):
            os.environ["FAKE_MODE"] = mode
            with self.subTest(mode=mode), self.assertRaisesRegex(SystemExit, "no cost or usage"):
                self.main(reps=2)
            self.assertEqual(self.rows(), [])
        self.assertEqual(len(self.seen()), 2)

    def test_tree_deleted_by_the_agent_still_writes_the_row(self):
        os.environ["FAKE_MODE"] = "wipe"
        self.main(reps=2)
        self.assertEqual([(r["passed"], r["cost_usd"]) for r in self.rows()], [("False", "0.5")] * 2)

    def test_half_written_call_log_still_writes_the_row(self):
        write(self.tmp, {"calls.jsonl": '{"token_est": 4}\n{"token_'})
        log = (self.tmp / "calls.jsonl").read_bytes()
        self.assertEqual(run.mcp_stats(log), (1, 4))

    def test_stopping_the_runner_stops_claude(self):
        driver = ("import sys; sys.path.insert(0, sys.argv.pop(1)); from pathlib import Path\n"
                  "import run; run.HERE = Path(sys.argv.pop(1)); run.RUNS = run.HERE / 'runs'; run.main()")
        os.environ["FAKE_MODE"] = "sleep"
        log = self.tmp / "seen.jsonl"
        for signum in (signal.SIGTERM, signal.SIGHUP):
            log.unlink(missing_ok=True)
            p = subprocess.Popen([sys.executable, "-c", driver, str(EXPERIMENT), str(self.here), *self.argv()],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.addCleanup(p.kill)
            self.assertTrue(wait_for(lambda: log.exists() and log.read_text().endswith("\n")))
            pid = self.seen()[0]["pid"]
            p.send_signal(signum)
            with self.subTest(signum=signum):
                self.assertEqual(p.wait(timeout=15), 128 + signum)
                self.assertTrue(wait_for(lambda: not alive(pid)))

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
        seed = int(os.environ.get("RAG_PLAN_SEED") or random.randrange(2**32))
        rng = random.Random(seed)
        for case in range(300):
            tasks = [f"t{n}" for n in rng.sample(range(50), rng.randint(0, 6))]
            arms = rng.sample(run.ARMS, rng.randint(1, 3))
            reps = rng.randint(1, 4)
            plan = run.plan_runs(tasks, arms, reps, rng.randint(0, 999))
            wanted = {(t, a, r) for t in tasks for a in arms for r in range(1, reps + 1)}
            with self.subTest(replay=f"RAG_PLAN_SEED={seed}", case=case):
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


class UserSwitchTest(unittest.TestCase):
    def test_a_worktree_has_both_of_its_git_folders_protected(self):
        with tempfile.TemporaryDirectory() as tmp:
            main = Path(tmp).resolve() / "main"
            main.mkdir()
            git(main, "init", "-q")
            commit(main, {"a": "a"})
            git(main, "worktree", "add", "-q", "../wt")
            self.assertEqual(isolate.git_dirs(main.parent / "wt"), [main / ".git/worktrees/wt", main / ".git"])

    def test_switch_hands_popen_the_user_and_its_groups(self):
        me = pwd.getpwuid(os.getuid())
        self.assertEqual(isolate.as_user(me), {"user": me.pw_uid, "group": me.pw_gid,
                                               "extra_groups": os.getgrouplist(me.pw_name, me.pw_gid)})

    def test_tree_is_given_without_following_links(self):
        me = pwd.getpwuid(os.getuid())
        with tempfile.TemporaryDirectory() as tmp:
            write(tmp, {"tree/a/b": "x"})
            os.symlink("/etc/passwd", Path(tmp) / "tree/link")
            with mock.patch.object(os, "lchown") as chown:
                isolate.give_to(me, Path(tmp) / "tree")
        self.assertEqual(sorted(Path(c.args[0]).name for c in chown.call_args_list), ["a", "b", "link", "tree"])

    def test_leftover_processes_are_found_and_killed(self):
        self.assertIn(os.getpid(), isolate.processes_of(os.getuid()))
        child = subprocess.Popen(["sleep", "30"])
        self.addCleanup(child.kill)
        with mock.patch.object(isolate, "processes_of", side_effect=[[child.pid], []]):
            isolate.kill_processes(4242)
        self.assertEqual(child.wait(timeout=10), -signal.SIGKILL)
        with self.assertRaises(RuntimeError):
            isolate.kill_processes(0)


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
