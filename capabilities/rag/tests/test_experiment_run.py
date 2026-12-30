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
from types import SimpleNamespace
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
    "env": dict(os.environ),
    "made": [os.path.isdir(os.environ.get(name, "")) for name in ("HOME", "TMPDIR")],
    "beside": sorted(p.name for p in tree.parent.rglob("*") if "tree" not in p.relative_to(tree.parent).parts),
}
config = Path(sys.argv[sys.argv.index("--mcp-config") + 1])
seen["mcp"] = json.loads(config.read_text())
seen["mcp_mode"] = config.stat().st_mode & 0o777
for server in seen["mcp"]["mcpServers"].values():
    with open(server["env"]["RAG_MCP_LOG"], "a") as calls:
        calls.write('{"token_est": 4}\n{"token_')
with open(os.environ["FAKE_LOG"], "a") as log:
    log.write(json.dumps(seen) + "\n")
mode = os.environ.get("FAKE_MODE", "ok")
if mode == "escape":
    subprocess.Popen(["sleep", "20"], start_new_session=True)
if mode in ("litter", "stuck"):
    shared = Path(os.environ["FAKE_SHARED"])
    (shared / "theirs-dir").mkdir(exist_ok=True)
    (shared / "theirs-dir" / ("theirs-file" if mode == "litter" else "another-users")).write_text("x")
    if mode == "litter":
        os.symlink(shared / "keep", shared / "theirs-link")
if mode == "build":
    for name in ("target/debug/built", "crates/new/target/built"):
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text("agent")
if mode == "wipe":
    shutil.rmtree(tree)
if mode == "plant":
    for name in (".cargo/config.toml", "build.rs", "crates/extra/Cargo.toml"):
        Path(name).parent.mkdir(parents=True, exist_ok=True)
        Path(name).write_text("agent")
if mode == "squat":
    Path("secret.rs").write_text("agent")
    os.chmod("secret.rs", 0o444)
if mode == "squat-dir":
    Path("secret.rs").mkdir()
    Path("secret.rs/mine").write_text("agent")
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


def switch_state(tmp):
    return SimpleNamespace(uid=4242, gid=4242, sudo=False, running=[], reachable=True, readable=set(),
                           unknown=False, writable=set(), broken=set(), probes=[], home=str(tmp / "agent-home"), used=[], given=[], killed=[])


def fake_switch(tmp, state):
    """Stands in for the user switch, so that the tests need no root and no second account."""
    def account(name):
        if state.unknown:
            raise RuntimeError(f"Refusing: no user named {name}")
        return SimpleNamespace(pw_name=name, pw_uid=state.uid, pw_gid=state.gid, pw_dir=state.home,
                               pw_shell="/bin/sh")

    def probe(_account, *cmd, env=None, cwd="/"):
        if cmd[0] == "sudo":
            return state.sudo
        if cmd[0] != "test":
            state.probes.append((list(cmd), env, Path(cwd)))
            name = cmd[0]
            if name == "cargo":
                name += "-grade" if "CARGO_TARGET_DIR" in env else "-claude"
            return name not in state.broken
        flag, path = cmd[1], Path(cmd[2])
        if path == tmp / "eval/rag-experiment" and flag == "-x":
            return state.reachable
        return path in {"-r": state.readable, "-w": state.writable}.get(flag, ())

    def kill(account):
        state.killed.append((account.pw_uid, any((tmp / "eval/rag-experiment").glob("*/grade"))))

    def run_as(_account, _find, timeout=None):
        for path in reversed(isolate.owned(state.uid)):
            with contextlib.suppress(OSError):
                path.rmdir() if path.is_dir() and not path.is_symlink() else path.unlink()
        return 0

    return [mock.patch.object(isolate, "agent_account", account),
            mock.patch.object(isolate, "as_user", lambda a: state.used.append(a.pw_uid) or {}),
            mock.patch.object(isolate, "give_to", lambda a, path: state.given.append(path.name)),
            mock.patch.object(isolate, "processes_of", lambda uid: state.running),
            mock.patch.object(isolate, "kill_processes", kill),
            mock.patch.object(isolate, "probe", probe),
            mock.patch.object(isolate, "run_as", run_as),
            mock.patch.object(isolate, "SHARED_TEMPS", (tmp / "shared",)),
            mock.patch.object(isolate, "owner", lambda path: state.uid if path.name.startswith("theirs") else 0),
            mock.patch.object(os, "geteuid", lambda: 0)]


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
            "reset-task-db.sh": "",
            "tasks/t1/task.env": f"REPO=rust\nBASE_COMMIT={self.base}\nHEAD_COMMIT={self.finished}\n",
            "tasks/t1/prompt.md": "Do the work.",
            "tasks/t1/hidden_tests.sh": HIDDEN_TESTS,
            "tasks/t1/hidden/secret.rs": "hidden",
            "tasks/t1/start/crates/new/src/lib.rs": ""})
        write(self.tmp, {"bin/claude": FAKE_CLAUDE, "shared/keep": "mine"})
        (self.tmp / "bin/claude").chmod(0o755)
        self.switch = switch_state(self.tmp)
        for patcher in fake_switch(self.tmp, self.switch):
            self.patch(patcher)
        self.patch(mock.patch.object(run, "HERE", self.here))
        self.patch(mock.patch.object(run, "RUNS", self.runs))
        self.patch(mock.patch.dict(os.environ, {
            "PATH": f"{self.tmp / 'bin'}{os.pathsep}{os.environ['PATH']}",
            "ARMATURE_EVAL_ROOT": str(self.tmp / "eval"), "FAKE_LOG": str(self.tmp / "seen.jsonl"),
            "FAKE_FINISHED": self.finished, "FAKE_MODE": "ok",
            "FAKE_SHARED": str(self.tmp / "shared"),
            "ARMATURE_PASS_ENV": "FAKE_LOG FAKE_MODE FAKE_FINISHED FAKE_OUTSIDE FAKE_SHARED"}))
        for name in [n for n in os.environ if n.startswith(("ANTHROPIC_", "CLAUDE_"))]:
            del os.environ[name]

    def patch(self, patcher):
        patcher.start()
        self.addCleanup(patcher.stop)

    def argv(self, *args, arms="A", reps=1, approved=None):
        approved = len(arms.split(",")) * reps if approved is None else approved
        return ["--model", "m", "--arms", arms, "--reps", str(reps), "--approved-runs", str(approved),
                "--agent-user", "agent", *args]

    def main(self, *args, **kw):
        out = io.StringIO()
        with mock.patch.object(sys, "argv", ["run.py", *self.argv(*args, **kw)]), contextlib.redirect_stdout(out), \
                contextlib.redirect_stderr(out):
            run.main()
        return out.getvalue()

    def start_runner(self, argv):
        """The runner as its own process, which can be sent signals, with the same fakes."""
        driver = ("import sys; sys.path.insert(0, sys.argv.pop(1)); from pathlib import Path\n"
                  "import test_experiment_run as t; tmp = Path(sys.argv.pop(1)); state = t.switch_state(tmp)\n"
                  "[p.start() for p in t.fake_switch(tmp, state)]\n"
                  "t.run.HERE = tmp / 'experiment'; t.run.RUNS = t.run.HERE / 'runs'; t.run.main()")
        p = subprocess.Popen([sys.executable, "-c", driver, str(Path(__file__).parent), str(self.tmp), *argv],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(p.kill)
        return p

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

    def test_a_relative_eval_root_is_judged_by_where_it_lands(self):
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.tmp)
        os.environ["ARMATURE_EVAL_ROOT"] = "eval"
        with mock.patch.object(run, "FACTORY", self.tmp), self.assertRaisesRegex(SystemExit, "factory"):
            self.main()
        self.assertEqual(self.seen(), [])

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

    def test_the_hidden_files_are_laid_over_whatever_the_agent_left_at_their_path(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": 'echo lint_ok=true\ncat "$1/secret.rs"\n'})
        for reps, mode in enumerate(("squat", "squat-dir"), 1):
            os.environ["FAKE_MODE"] = mode
            self.main(reps=reps, approved=1)
            with self.subTest(mode=mode):
                self.assertEqual((self.runs / f"t1-A-{reps}.hidden.txt").read_text(), "lint_ok=true\nhidden")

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
            servers = list(seen["mcp"]["mcpServers"])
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

    def test_a_token_count_that_is_not_a_number_counts_as_nothing(self):
        bad = ['"9"', "null", "[1]", "{}", "true", "NaN", "Infinity", "-4", "1" + "0" * 400, "1" * 5000]
        lines = [f'{{"token_est": {value}}}' for value in [*bad, "4", "2.5"]]
        lines.append("[" * 100000)
        calls, tokens = run.mcp_stats("\n".join(lines).encode())
        self.assertEqual(tokens, 6.5)
        self.assertEqual(calls, len(bad) + 1)

    def test_the_lint_line_is_read_only_as_a_whole_line(self):
        for out, wanted in (("lint_ok=true\n", True), ("x\nlint_ok=false\ny", False), ("", None),
                            ("so lint_ok=true\n", None), ("lint_ok=truest", None)):
            with self.subTest(out=out):
                self.assertIs(run.lint_ok(out), wanted)

    def test_half_written_call_log_still_writes_the_row(self):
        write(self.tmp, {"calls.jsonl": '{"token_est": 4}\n{"token_'})
        log = (self.tmp / "calls.jsonl").read_bytes()
        self.assertEqual(run.mcp_stats(log), (1, 4))

    def test_stopping_the_runner_stops_claude(self):
        os.environ["FAKE_MODE"] = "sleep"
        log = self.tmp / "seen.jsonl"
        for signum in (signal.SIGTERM, signal.SIGHUP):
            log.unlink(missing_ok=True)
            p = self.start_runner(self.argv())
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


class AgentUserTest(Experiment):
    def hidden_output(self):
        return (self.runs / "t1-A-1.hidden.txt").read_text()

    def graded_env(self):
        return dict(line.split("=", 1) for line in self.hidden_output().splitlines() if "=" in line)

    def test_claude_and_grading_run_as_the_agent_user_on_its_own_tree(self):
        self.main()
        self.assertEqual(self.switch.used, [4242, 4242])
        self.assertEqual(self.switch.given.count("tree"), 3)

    def test_hidden_tests_appear_only_after_the_leftover_processes_are_gone(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": 'echo "here=$0"\n' + HIDDEN_TESTS})
        (self.here / "tasks/t1/hidden/secret.rs").chmod(0o600)
        self.main()
        self.assertEqual(self.seen()[0]["beside"], ["claude-env", "home", "tmp"])
        self.assertEqual(self.switch.killed[:4], [(4242, False)] * 4)
        self.assertTrue(self.graded_env()["here"].startswith(str(self.tmp / "eval/rag-experiment")))
        self.assertEqual(self.rows()[0]["passed"], "True")

    def test_a_process_that_cannot_be_killed_fails_the_run_and_stops_the_script(self):
        def kill(_uid):
            if self.seen():
                raise RuntimeError("still running")

        with mock.patch.object(isolate, "kill_processes", kill), self.assertRaisesRegex(SystemExit, "still running"):
            self.main(reps=2)
        self.assertEqual([(r["passed"], r["cost_usd"]) for r in self.rows()], [("False", "0.5")])
        self.assertEqual(len(self.seen()), 1)
        self.assertFalse(list(self.runs.glob("*.hidden.txt")))

    def test_claude_and_grading_each_get_a_listed_environment(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": "env\n"})
        os.environ.update(ANTHROPIC_API_KEY="fake-key", CLAUDE_CODE_X="1", DATABASE_URL="postgres://fake",
                          HTTPS_PROXY="http://proxy.invalid", SECRET_TOKEN="s")
        os.environ["ARMATURE_PASS_ENV"] += " DATABASE_URL HTTPS_PROXY ANTHROPIC_API_KEY"
        self.main()
        env, graded = self.seen()[0]["env"], self.graded_env()
        self.assertEqual((env["USER"], graded["USER"]), ("agent", "agent"))
        self.assertEqual((env["ANTHROPIC_API_KEY"], env["CLAUDE_CODE_X"]), ("fake-key", "1"))
        self.assertEqual((env["DATABASE_URL"], graded["DATABASE_URL"]), ("postgres://fake",) * 2)
        self.assertEqual(graded["HTTPS_PROXY"], "http://proxy.invalid")
        self.assertNotIn("SECRET_TOKEN", env)
        self.assertFalse([n for n in graded if n.startswith(("ANTHROPIC_", "CLAUDE_")) or n == "SECRET_TOKEN"])

    def test_each_run_gets_fresh_folders_for_claude_and_others_for_grading(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": 'env\n[ -d "$HOME" ] && [ -d "$TMPDIR" ] && echo made=yes\n'})
        os.environ.update(TMPDIR=str(self.tmp), CLAUDE_CODE_TMPDIR=str(self.tmp))
        os.environ.pop("CARGO_HOME", None)
        self.main(reps=2)
        used = []
        for rep_, seen in zip((r["rep"] for r in self.rows()), self.seen()):
            run_dir, env = Path(seen["cwd"]).parent, seen["env"]
            text = (self.runs / f"t1-A-{rep_}.hidden.txt").read_text()
            graded = dict(line.split("=", 1) for line in text.splitlines() if "=" in line)
            folders = [env["HOME"], env["TMPDIR"], graded["HOME"], graded["TMPDIR"],
                       graded["CARGO_TARGET_DIR"], graded["CARGO_HOME"]]
            self.assertTrue(all(Path(f).is_relative_to(run_dir) for f in folders), folders)
            self.assertEqual(env["CLAUDE_CODE_TMPDIR"], env["TMPDIR"])
            self.assertEqual((seen["made"], graded["made"]), ([True, True], "yes"))
            self.assertNotIn("CARGO_HOME", env)
            used += folders
        self.assertEqual(len(set(used)), 12)
        self.assertFalse([f for f in used if Path(f).exists()])
        self.assertEqual(self.switch.given.count("claude-env"), 3)

    def system_copies(self):
        cargo, rustup = self.tmp / "cargo", self.tmp / "rustup"
        cargo.mkdir()
        real = Path(os.environ.get("RUSTUP_HOME") or Path.home() / ".rustup")
        rustup.symlink_to(real) if real.is_dir() else rustup.mkdir()
        os.environ.update(CARGO_HOME=str(cargo), RUSTUP_HOME=str(rustup))
        return cargo, rustup

    def test_system_wide_toolchain_copies_reach_claude_and_grading(self):
        cargo, rustup = self.system_copies()
        write(self.here, {"tasks/t1/hidden_tests.sh": "env\n"})
        self.main()
        for env in (self.seen()[0]["env"], self.graded_env()):
            self.assertEqual((env["CARGO_HOME"], env["RUSTUP_HOME"]), (str(cargo), str(rustup)))

    def test_a_toolchain_copy_the_agent_could_write_is_refused(self):
        for path in self.system_copies():
            with self.subTest(path=path), mock.patch.object(self.switch, "writable", {path}), \
                    self.assertRaisesRegex(SystemExit, re.escape(f"can write {path}")):
                self.main()
        self.assertEqual(self.seen(), [])

    def test_nothing_the_agent_built_is_there_to_grade(self):
        base = commit(self.repo, {"src/target/mod.rs": "source"})
        finished = commit(self.repo, {"Cargo.toml": "finished again"})
        write(self.here, {
            "tasks/t1/task.env": f"REPO=rust\nBASE_COMMIT={base}\nHEAD_COMMIT={finished}\n",
            "tasks/t1/hidden_tests.sh": 'cd "$1"\nfind . -path ./.git -prune -o -print\n'})
        os.environ["FAKE_MODE"] = "build"
        self.main()
        graded = self.hidden_output().split()
        self.assertFalse([f for f in graded if "built" in f or f in ("./target", "./crates/new/target")])
        self.assertIn("./src/target/mod.rs", graded)

    def test_a_reserved_variable_is_refused_before_any_paid_run(self):
        os.environ["ARMATURE_PASS_ENV"] += " RUSTFLAGS"
        with self.assertRaisesRegex(SystemExit, "reserved variable"):
            self.main()
        self.assertEqual(self.seen(), [])

    def test_library_server_logs_in_the_run_folder_and_the_log_is_kept(self):
        self.main(arms="B")
        seen = self.seen()[0]
        log = Path(seen["mcp"]["mcpServers"]["snippets"]["env"]["RAG_MCP_LOG"])
        self.assertTrue(log.is_relative_to(Path(seen["cwd"]).parent))
        self.assertEqual(seen["mcp_mode"], 0o644)
        self.assertIn("mcp", self.switch.given)
        self.assertEqual((self.rows()[0]["mcp_calls"], self.rows()[0]["mcp_tokens_returned"]), ("1", "4"))
        self.assertIn("token_est", (self.runs / "t1-B-1.mcp.jsonl").read_text())
        self.assertIn("snippets", (self.runs / "t1-B-1.mcp-config.json").read_text())

    def test_work_root_and_run_folder_can_be_crossed_but_not_listed(self):
        modes = []
        with mock.patch.object(isolate, "give_to", lambda a, path: modes.append(path.parent.stat().st_mode & 0o777)):
            self.main()
        self.assertEqual((modes[0], (self.tmp / "eval/rag-experiment").stat().st_mode & 0o777), (0o711, 0o711))


class RefusalTest(Experiment):
    def refused(self, pattern):
        with self.assertRaisesRegex(SystemExit, pattern):
            self.main()
        self.assertEqual(self.seen(), [])

    def test_paid_runs_need_an_agent_user_and_root(self):
        with mock.patch.object(sys, "argv", ["run.py", "--model", "m", "--arms", "A", "--reps", "1",
                                             "--approved-runs", "1"]), \
                contextlib.redirect_stdout(io.StringIO()), self.assertRaisesRegex(SystemExit, "--agent-user"):
            run.main()
        with mock.patch.object(os, "geteuid", lambda: 1000):
            self.refused("as root")

    def test_an_agent_user_that_is_not_shut_out_is_refused(self):
        cases = [("unknown", True, "no user"), ("uid", 0, "is root"), ("gid", 0, "is root"),
                 ("running", [1], "processes running"), ("reachable", False, "work root"), ("sudo", True, "sudo")]
        for name, value, pattern in cases:
            with self.subTest(name=name), mock.patch.object(self.switch, name, value):
                self.refused(pattern)

    def test_every_folder_that_holds_the_answer_is_named_when_readable(self):
        factory_git = isolate.git_dirs(run.FACTORY)
        for path in [self.here / "tasks", self.runs, *factory_git, self.repo, self.repo / ".git"]:
            with self.subTest(path=path), mock.patch.object(self.switch, "readable", {path}):
                self.refused(re.escape(f"can read {path}"))

    def test_relative_repo_path_is_refused(self):
        write(self.here, {"repos.env": "rust=../repo\n"})
        self.refused("absolute")


class ToolCheckTest(Experiment):
    def test_a_tool_the_agent_user_cannot_run_is_refused_before_any_paid_run(self):
        cases = {"claude": "cannot run claude --version", "cargo-claude": "cargo --version for claude",
                 "cargo-grade": "cargo --version for grading", "uv": "library server"}
        for broken, words in cases.items():
            with self.subTest(broken=broken), mock.patch.object(self.switch, "broken", {broken}), \
                    self.assertRaisesRegex(SystemExit, words):
                self.main(arms="A,B")
        self.assertEqual(self.seen(), [])

    def test_the_library_is_queried_with_the_command_and_settings_of_arm_b(self):
        self.main(arms="B")
        cmd, env, _ = next(p for p in self.switch.probes if p[0][0] == "uv")
        self.assertEqual(cmd[:6], ["uv", "run", "--directory", str(run.ROOT), "python", "-c"])
        for words in ("import rag.mcp_server", "search("):
            self.assertIn(words, cmd[6])
        config = json.loads((EXPERIMENT / "arms/snippets-mcp.json").read_text())["mcpServers"]["snippets"]
        for name in ("RAG_DATABASE_URL", "OLLAMA_URL"):
            self.assertEqual(env[name], config["env"][name])
        self.assertEqual(env["USER"], "agent")

    def test_the_library_is_not_needed_without_arm_b(self):
        self.switch.broken = {"uv"}
        self.main()
        self.assertEqual({p[0][0] for p in self.switch.probes}, {"claude", "cargo"})

    def test_a_writable_work_root_is_refused(self):
        self.switch.writable = {self.tmp / "eval/rag-experiment"}
        with self.assertRaisesRegex(SystemExit, "can write the work root"):
            self.main()
        self.assertEqual(self.seen(), [])


class SharedTempTest(Experiment):
    def test_files_the_user_already_owns_are_refused_and_kept(self):
        write(self.tmp, {"shared/sub/theirs-old": "old"})
        with self.assertRaisesRegex(SystemExit, "already owns .*theirs-old"):
            self.main()
        self.assertEqual(self.seen(), [])
        self.assertTrue((self.tmp / "shared/sub/theirs-old").exists())

    def test_what_a_run_and_its_grading_leave_is_removed_without_following_links(self):
        os.environ["FAKE_MODE"] = "litter"
        write(self.here, {"tasks/t1/hidden_tests.sh": f'touch "{self.tmp}/shared/theirs-graded"\n'})
        self.main(reps=2)
        self.assertEqual([p.name for p in (self.tmp / "shared").iterdir()], ["keep"])
        self.assertEqual((self.tmp / "shared/keep").read_text(), "mine")
        self.assertEqual(len(self.rows()), 2)

    def test_the_script_stops_before_the_next_run_if_something_remains(self):
        os.environ["FAKE_MODE"] = "stuck"
        with self.assertRaisesRegex(SystemExit, "could not remove .*theirs-dir"):
            self.main(reps=2)
        self.assertEqual((len(self.seen()), len(self.rows())), (1, 1))

    def test_root_is_never_swept(self):
        with self.assertRaises(RuntimeError):
            isolate.sweep(SimpleNamespace(pw_uid=0))


TELLS_APART = 'echo lint_ok=true\ntest -f "$1/src/answer.rs"\n'


class QualifyTest(Experiment):
    def setUp(self):
        super().setUp()
        self.hidden(TELLS_APART)

    def hidden(self, script, task="t1"):
        write(self.here, {f"tasks/{task}/hidden_tests.sh": script})

    def qualify(self, *args):
        out = io.StringIO()
        argv = ["run.py", "--qualify", "--agent-user", "agent", *args]
        with mock.patch.object(sys, "argv", argv), contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                run.main()
                return 0, out.getvalue()
            except SystemExit as stop:
                return stop.code, out.getvalue()

    def output(self, half, task="t1"):
        return (self.runs / f"{task}-qualify-{half}.hidden.txt").read_text()

    def test_a_task_that_tells_start_from_finished_qualifies_without_any_claude_run(self):
        write(self.here, {"tasks.csv": "task_id,dir,status\nt1,tasks/t1,draft\n"})
        code, out = self.qualify()
        self.assertEqual((code, out), (0, "t1: qualifies\n"))
        self.assertEqual(self.seen(), [])
        self.assertFalse((self.runs / "results.csv").exists())
        self.assertNotIn("claude", [p[0][0] for p in self.switch.probes])
        for half in ("start", "finished"):
            self.assertIn("lint_ok=true", self.output(half))
        self.assertEqual(self.switch.used, [4242, 4242])

    def test_each_half_is_graded_on_the_tree_a_run_would_get(self):
        finished = commit(self.repo, {"crates/new/src/lib.rs": "real"})
        write(self.here, {"tasks/t1/task.env": f"REPO=rust\nBASE_COMMIT={self.base}\nHEAD_COMMIT={finished}\n"})
        self.hidden('cd "$1"\necho lint_ok=true\nfind . -path ./.git -prune -o -type f -print\n'
                    'echo "lib=$(cat crates/new/src/lib.rs) start=$(cat src/lib.rs)"\ntest -f src/answer.rs\n')
        self.assertEqual(self.qualify()[0], 0)
        start, done = self.output("start"), self.output("finished")
        self.assertIn("lib= start=start\n", start)
        self.assertIn("lib=real start=start\n", done)
        self.assertNotIn("./src/answer.rs", start)
        self.assertIn("./src/answer.rs\n", done)
        for text in (start, done):
            self.assertNotIn(".claude", text)
            self.assertNotIn("docs/plan", text)

    def test_the_half_that_went_wrong_is_named(self):
        cases = {"echo lint_ok=true\n": "at the start the hidden tests passed",
                 "echo lint_ok=true\nexit 101\n": "with the finished code the hidden tests failed"}
        for script, words in cases.items():
            self.hidden(script)
            with self.subTest(words=words):
                code, out = self.qualify()
                self.assertEqual(out, f"t1: does not qualify: {words}\n")
                self.assertEqual(code, "Not qualified: t1")

    def test_an_error_at_the_start_is_never_a_fail_at_the_start(self):
        cases = {"echo lint_ok=true\nsleep 30\n": "timed out", "echo lint_ok=true\nexit 127\n": "exit 127",
                 "echo lint_ok=true\nexit 126\n": "exit 126", "echo lint_ok=true\nkill -9 $$\n": "exit -9",
                 "exit 1\n": "no lint_ok line"}
        for broken, words in cases.items():
            self.hidden(f'if [ ! -f "$1/src/answer.rs" ]; then\n{broken}fi\necho lint_ok=true\n')
            with self.subTest(words=words), mock.patch.object(run, "GRADE_TIMEOUT", 2):
                code, out = self.qualify()
                self.assertEqual(code, "Not qualified: t1")
                self.assertRegex(out, f"^t1: does not qualify: error at the start: .*{words}.*\n$")

    def test_a_grading_error_is_reported_and_leaves_no_old_output_to_read(self):
        self.qualify()
        (self.here / "tasks/t1/hidden_tests.sh").unlink()
        code, out = self.qualify()
        self.assertEqual(code, "Not qualified: t1")
        for half in ("at the start", "with the finished code"):
            self.assertIn(f"error {half}: could not be graded", out)
        self.assertEqual(list(self.runs.glob("*.hidden.txt")), [])

    def test_a_broken_task_does_not_stop_the_others(self):
        write(self.here, {"tasks.csv": "task_id,dir,status\nt0,tasks/t0,draft\nt1,tasks/t1,ready\n"
                                       "t2,tasks/t2,draft\n",
                          "tasks/t2/task.env": "REPO=rust\nBASE_COMMIT=HEAD\n"})
        code, out = self.qualify()
        self.assertEqual(code, "Not qualified: t0, t2")
        lines = out.splitlines()
        self.assertRegex(lines[0], "^t0: does not qualify: error: .*task.env")
        self.assertRegex(lines[2], "^t2: does not qualify: error: .*BASE_COMMIT")
        self.assertEqual(lines[1], "t1: qualifies")
        self.assertEqual(self.qualify("--tasks", "t1"), (0, "t1: qualifies\n"))

    def test_the_agent_user_is_required_and_checked(self):
        with mock.patch.object(sys, "argv", ["run.py", "--qualify"]), self.assertRaisesRegex(SystemExit, "--agent-user"):
            run.main()
        with mock.patch.object(self.switch, "readable", {self.here / "tasks"}):
            self.assertRegex(self.qualify()[0], "can read")
        self.assertFalse(list(self.runs.glob("*.hidden.txt")))

    def test_stopping_qualify_stops_the_hidden_tests(self):
        started = self.tmp / "started"
        self.hidden(f'echo $$ > "{started}"\nsleep 30\n')
        for signum in (signal.SIGTERM, signal.SIGHUP):
            started.unlink(missing_ok=True)
            p = self.start_runner(["--qualify", "--agent-user", "agent"])
            self.assertTrue(wait_for(lambda: started.exists() and started.read_text().endswith("\n")))
            p.send_signal(signum)
            with self.subTest(signum=signum):
                self.assertEqual(p.wait(timeout=15), 128 + signum)
                self.assertTrue(wait_for(lambda: not alive(int(started.read_text()))))

    def test_nothing_the_start_half_left_in_a_shared_folder_reaches_the_finished_half(self):
        shared = self.tmp / "shared"
        self.hidden(f'echo lint_ok=true\nls "{shared}"\ntouch "{shared}/theirs-left"\ntest -f "$1/src/answer.rs"\n')
        self.assertEqual(self.qualify()[0], 0)
        for half in ("start", "finished"):
            self.assertEqual(self.output(half), "lint_ok=true\nkeep\n")

    def test_flags_that_do_not_go_together_are_refused(self):
        for argv in (["--qualify", "--dry-run"], ["--dry-run"]):
            with self.subTest(argv=argv), mock.patch.object(sys, "argv", ["run.py", *argv]), \
                    contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as stop:
                run.main()
            self.assertEqual(stop.exception.code, 2)


class StoppingTest(Experiment):
    def test_processes_are_killed_before_a_run_folder_is_removed(self):
        kills = []
        root = self.tmp / "eval/rag-experiment"
        with mock.patch.object(isolate, "kill_processes", lambda a: kills.append(any(root.glob("run-*")))), \
                mock.patch.object(run, "run_one", side_effect=RuntimeError("boom")), \
                self.assertRaisesRegex(SystemExit, "boom"):
            self.main()
        self.assertEqual(kills[-2:], [True, False])

    def test_the_checks_before_the_first_paid_run_unwind_on_a_signal(self):
        caught = []

        def check(*_args):
            caught.extend(signal.getsignal(s) for s in (signal.SIGTERM, signal.SIGHUP))

        with mock.patch.object(run, "check_tools", check):
            self.main()
        self.assertEqual(len(caught), 2)
        self.assertNotIn(signal.SIG_DFL, caught)


class UserSwitchTest(unittest.TestCase):
    def test_the_scan_finds_a_live_process(self):
        self.assertIn(os.getpid(), isolate.processes_of(os.getuid()))

    def test_a_probe_runs_the_command_as_the_agent_user(self):
        with mock.patch.object(subprocess, "run", return_value=SimpleNamespace(returncode=0)) as ran:
            self.assertTrue(isolate.probe(self.agent(), "test", "-r", "/x", env={"PATH": "/bin"}))
        self.assertEqual((ran.call_args.kwargs["user"], ran.call_args.kwargs["group"]), (4242, 4242))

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

    def agent(self, uid=4242):
        self.addCleanup(mock.patch.stopall)
        mock.patch.object(isolate, "as_user", lambda a: {"user": a.pw_uid, "group": a.pw_uid}).start()
        return SimpleNamespace(pw_uid=uid, pw_gid=uid, pw_name="agent")

    def kill_outcomes(self, codes, scans):
        with mock.patch.object(isolate, "run_as", side_effect=codes) as ran, \
                mock.patch.object(isolate, "processes_of", side_effect=scans), mock.patch.object(os, "kill") as one:
            try:
                isolate.kill_processes(self.agent())
            finally:
                one.assert_not_called()
        return ran

    def test_the_kill_is_one_call_as_the_user_and_the_scan_only_checks_it(self):
        ran = self.kill_outcomes([0], [[]])
        cmd = ran.call_args.args[1]
        self.assertEqual((cmd[:3], cmd[-1]), ([isolate.KILL_PYTHON, "-I", "-c"], "4242"))

    def test_the_kill_is_repeated_when_the_helper_is_killed_or_something_is_left(self):
        self.assertEqual(self.kill_outcomes([-9, 0], [[]]).call_count, 2)
        self.assertEqual(self.kill_outcomes([0, 0], [[5], []]).call_count, 2)

    def test_a_helper_that_fails_or_leaves_processes_is_an_error(self):
        for codes, scans, words in (([3], [[]], "exit 3"), ([1], [[]], "exit 1"),
                                    ([0] * 100, [[5]] * 100, "still running")):
            with self.subTest(words=words), self.assertRaisesRegex(RuntimeError, words):
                self.kill_outcomes(codes, scans)

    def test_a_helper_that_cannot_start_or_hangs_is_an_error(self):
        for error in (PermissionError("no"), subprocess.TimeoutExpired("kill", 1)):
            with self.subTest(error=error), mock.patch.object(subprocess, "run", side_effect=error), \
                    self.assertRaisesRegex(RuntimeError, "helper"):
                isolate.kill_processes(self.agent())

    def test_root_is_never_killed_or_swept(self):
        with mock.patch.object(subprocess, "run") as ran:
            for act in (isolate.kill_processes, isolate.sweep):
                with self.subTest(act=act.__name__), self.assertRaisesRegex(RuntimeError, "root"):
                    act(self.agent(0))
        ran.assert_not_called()

    def helper(self, uid, argument, caps="0000", error="None"):
        prefix = (f"import io, os\nos.getuid = os.geteuid = lambda: {uid}\n"
                  f"open = lambda path: io.StringIO('CapEff:\\t{caps}\\n')\n"
                  f"def fake(*a):\n    print('KILL', *a)\n    if {error}:\n        raise {error}\n"
                  "os.kill = fake\n")
        r = subprocess.run([sys.executable, "-I", "-c", prefix + isolate.KILL_ALL, str(argument)],
                           capture_output=True, text=True)
        return r.returncode, r.stdout

    def test_the_helper_kills_only_as_the_unprivileged_user_it_was_meant_for(self):
        self.assertEqual(self.helper(4242, 4242), (0, "KILL -1 9\n"))
        self.assertEqual(self.helper(4242, 4242, error="ProcessLookupError"), (0, "KILL -1 9\n"))
        self.assertNotEqual(self.helper(4242, 4242, error="PermissionError")[0], 0)
        for uid, argument, caps in ((0, 0, "0000"), (0, 4242, "0000"), (4242, 4243, "0000"), (4242, 4242, "0020")):
            with self.subTest(uid=uid, argument=argument, caps=caps):
                self.assertEqual(self.helper(uid, argument, caps), (3, ""))

    def spare_user(self):
        if os.geteuid() != 0:
            self.skipTest("needs root to start processes as a spare user")
        account = pwd.getpwnam("nobody")
        if isolate.processes_of(account.pw_uid):
            self.skipTest("nobody has other processes, which the test would kill")
        return account

    def test_a_chain_that_forks_and_exits_does_not_survive(self):
        account = self.spare_user()
        chain = ("import os, time\nend = time.time() + 15\nwhile time.time() < end:\n"
                 "    if os.fork():\n        os._exit(0)\n    os.write(1, b'.')\n")
        for round_ in range(3):
            with self.subTest(round=round_), tempfile.TemporaryFile() as beat:
                subprocess.Popen([isolate.KILL_PYTHON, "-I", "-c", chain], stdout=beat, cwd="/", env={},
                                 start_new_session=True, **isolate.as_user(account)).wait()
                self.assertTrue(wait_for(lambda: os.fstat(beat.fileno()).st_size > 0))
                isolate.kill_processes(account)
                size = os.fstat(beat.fileno()).st_size
                time.sleep(0.3)
                self.assertEqual(os.fstat(beat.fileno()).st_size, size)

    def test_the_sweep_deletes_as_the_user_and_keeps_what_a_link_points_to(self):
        if os.geteuid() == 0:
            account = self.spare_user()
        else:
            account = pwd.getpwuid(os.getuid())
            self.addCleanup(mock.patch.stopall)
            mock.patch.object(isolate, "as_user", lambda a: {}).start()
        with tempfile.TemporaryDirectory() as tmp:
            os.chmod(tmp, 0o755)
            shared, victim = Path(tmp) / "shared", Path(tmp) / "victim"
            write(victim, {"keep": "mine"})
            shared.mkdir()
            shared.chmod(0o1777)
            make = 'mkdir "$1/d" && echo x > "$1/d/f" && ln -s "$2" "$1/link"'
            subprocess.run(["sh", "-c", make, "sh", str(shared), str(victim)], check=True, cwd="/",
                           **isolate.as_user(account))
            with mock.patch.object(isolate, "SHARED_TEMPS", (shared,)), \
                    mock.patch.object(subprocess, "run", wraps=subprocess.run) as ran:
                isolate.sweep(account)
            self.assertEqual(list(shared.iterdir()), [])
            self.assertEqual((victim / "keep").read_text(), "mine")
            self.assertEqual([c.args[0][0] for c in ran.call_args_list], ["/usr/bin/find"])
            self.assertEqual(ran.call_args.kwargs.get("user", os.getuid()), account.pw_uid)


class ProbeTest(unittest.TestCase):
    def setUp(self):
        patcher = mock.patch.object(isolate, "as_user", lambda a: {})
        patcher.start()
        self.addCleanup(patcher.stop)
        self.me = pwd.getpwuid(os.getuid())

    def test_environment_and_folder_reach_the_command(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = os.path.realpath(tmp)
            check = '[ "$X" = 1 ] && [ "$(pwd -P)" = "$D" ]'
            env = {"X": "1", "D": folder, "PATH": os.defpath}
            self.assertTrue(isolate.probe(self.me, "sh", "-c", check, env=env, cwd=folder))
            self.assertFalse(isolate.probe(self.me, "sh", "-c", check, env={**env, "X": "2"}, cwd=folder))

    def test_a_missing_program_or_a_timeout_is_a_no(self):
        self.assertFalse(isolate.probe(self.me, "no-such-program-here"))
        with mock.patch.object(isolate, "PROBE_TIMEOUT", 0.2):
            self.assertFalse(isolate.probe(self.me, "sleep", "5"))

    def test_a_check_that_could_not_run_is_not_read_as_safe(self):
        for cmd in (("test", "-r", "/x"), ("test", "-w", "/x"), ("sudo", "-n", "-l")):
            for error in (subprocess.TimeoutExpired("c", 1), PermissionError("no"), OSError("no")):
                with self.subTest(cmd=cmd, error=error), mock.patch.object(subprocess, "run", side_effect=error), \
                        self.assertRaisesRegex(RuntimeError, "could not check"):
                    isolate.probe(self.me, *cmd)


class TaskDatabaseTest(Experiment):
    def setUp(self):
        super().setUp()
        self.patch(mock.patch.dict(os.environ, {
            "DATABASE_URL": "postgres://db.invalid/x", "ANTHROPIC_API_KEY": "key", "HTTPS_PROXY": "http://p",
            "ARMATURE_PASS_ENV": os.environ["ARMATURE_PASS_ENV"] + " DATABASE_URL"}))
        self.stand_in()

    def stand_in(self, fail_at=0):
        """Records who it reset for, how many claude runs had started and what of the runner's secrets it saw."""
        write(self.here, {"reset-task-db.sh":
                          f'n=$(cat "{self.tmp}/seen.jsonl" 2>/dev/null | wc -l)\n'
                          f'echo "$* claude=$n $ANTHROPIC_API_KEY$HTTPS_PROXY$DATABASE_URL" >> "{self.tmp}/reset.log"\n'
                          f'[ "$(wc -l < "{self.tmp}/reset.log")" != {fail_at} ] || {{ echo broke >&2; exit 3; }}\n'})

    def resets(self):
        log = self.tmp / "reset.log"
        return log.read_text().splitlines() if log.exists() else []

    def need_database(self, value="yes"):
        env = (self.here / "tasks/t1/task.env").read_text()
        write(self.here, {"tasks/t1/task.env": f"{env}NEEDS_DATABASE={value}\n"})

    def test_reset_before_the_checks_each_run_and_each_grading_with_none_of_the_runners_secrets(self):
        self.main()
        self.assertEqual(self.resets(), ["agent claude=0 ", "agent claude=0 ", "agent claude=1 "])

    def test_no_reset_unless_the_database_is_passed_to_the_runs(self):
        os.environ["ARMATURE_PASS_ENV"] = "FAKE_LOG FAKE_MODE FAKE_FINISHED"
        self.main()
        self.assertEqual(self.resets(), [])

    def test_a_failed_reset_before_the_first_paid_run_spends_nothing(self):
        for fail_at in (1, 2):
            (self.tmp / "reset.log").unlink(missing_ok=True)
            self.stand_in(fail_at)
            with self.subTest(fail_at=fail_at), self.assertRaisesRegex(SystemExit, "not reset.*broke"):
                self.main()
        self.assertEqual(self.seen(), [])
        self.assertEqual(self.rows(), [])

    def test_a_failed_reset_before_grading_keeps_the_row_as_a_fail_and_stops(self):
        self.stand_in(3)
        with self.assertRaisesRegex(SystemExit, "not reset"):
            self.main(reps=2)
        self.assertEqual(len(self.seen()), 1)
        self.assertEqual([(r["passed"], r["cost_usd"]) for r in self.rows()], [("False", "0.5")])

    def test_qualify_resets_before_each_half(self):
        write(self.here, {"tasks/t1/hidden_tests.sh": TELLS_APART})
        with mock.patch.object(sys, "argv", ["run.py", "--qualify", "--agent-user", "agent"]), \
                contextlib.redirect_stdout(io.StringIO()):
            run.main()
        self.assertEqual(self.resets(), ["agent claude=0 "] * 2)

    def test_a_task_that_needs_the_database_is_shown_to_reach_it_as_the_agent_user(self):
        self.need_database()
        self.main()
        probes = [(cmd, env) for cmd, env, _ in self.switch.probes if cmd[0] == "psql"]
        self.assertEqual([cmd[1] for cmd, _ in probes], ["postgres://db.invalid/x"] * 2)
        self.assertEqual(sorted("CARGO_TARGET_DIR" in env for _, env in probes), [False, True])

    def test_the_database_check_passes_only_on_the_port_of_the_database_that_is_reset(self):
        self.need_database()
        self.main()
        self.assertEqual({cmd[-1] for cmd, _, _ in self.switch.probes if cmd[0] == "psql"},
                         {f"select 1/(current_setting('port')='{run.TASK_DB_PORT}')::int"})

    def test_a_task_that_needs_the_database_is_refused_without_one(self):
        self.need_database()
        cases = {"cannot run psql": mock.patch.object(self.switch, "broken", {"psql"}),
                 "must list DATABASE_URL": mock.patch.dict(os.environ, {"ARMATURE_PASS_ENV": "FAKE_LOG"}),
                 "DATABASE_URL.*not set": mock.patch.dict(os.environ, {"DATABASE_URL": ""})}
        for words, broken in cases.items():
            with self.subTest(words=words), broken, self.assertRaisesRegex(SystemExit, words):
                self.main()
        self.assertEqual(self.seen(), [])

    def test_any_other_value_of_the_database_line_is_refused(self):
        self.need_database("true")
        with self.assertRaisesRegex(SystemExit, "NEEDS_DATABASE"):
            self.main()
        self.assertEqual(self.seen(), [])


class ResetScriptTest(unittest.TestCase):
    TOOLS = ("pg_lsclusters", "pg_dropcluster", "pg_createcluster", "pg_ctlcluster", "su")

    def reset(self, *args, clusters="16 ragtasks 5440 online", broken=""):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "log"
            for name in self.TOOLS:
                out = f"echo '{clusters}'" if name == "pg_lsclusters" else f'echo "{name} $*" >> "{log}"'
                write(tmp, {name: f"#!/bin/sh\n{out}\n[ {name} != '{broken}' ]\n"})
            write(tmp, {"id": "#!/bin/sh\necho 0\n"})
            for name in (*self.TOOLS, "id"):
                (Path(tmp) / name).chmod(0o755)
            r = subprocess.run(["bash", str(EXPERIMENT / "reset-task-db.sh"), *args], capture_output=True,
                               env={"PATH": f"{tmp}{os.pathsep}{os.defpath}"})
            return r.returncode, log.read_text().splitlines() if log.exists() else []

    def test_only_the_throwaway_cluster_is_dropped_and_made_again(self):
        code, calls = self.reset("ragrun")
        self.assertEqual(code, 0)
        self.assertEqual([c.split()[0] for c in calls],
                         ["pg_dropcluster", "pg_createcluster", "pg_ctlcluster", "su", "su"])
        self.assertIn(f"pg_createcluster -p {run.TASK_DB_PORT} ", " ".join(calls) + " ")
        self.assertEqual(calls[0], "pg_dropcluster --stop 16 ragtasks")
        self.assertIn("-p 5440", calls[1])
        self.assertTrue(calls[1].endswith("16 ragtasks"))
        self.assertIn("createuser -p 5440 --createdb --no-superuser --no-createrole ragrun", calls[3])
        self.assertIn("createdb -p 5440 -O ragrun ragrun", calls[4])

    def test_a_cluster_that_is_not_there_yet_is_only_made(self):
        code, calls = self.reset("ragrun", clusters="16 main 5432 down")
        self.assertEqual((code, calls[0].split()[0]), (0, "pg_createcluster"))

    def test_any_other_argument_does_nothing(self):
        for args in ((), ("postgres",), ("ragrun", "main")):
            with self.subTest(args=args):
                self.assertEqual(self.reset(*args), (2, []))

    def test_a_step_that_fails_stops_the_script(self):
        for broken in self.TOOLS:
            with self.subTest(broken=broken):
                code, calls = self.reset("ragrun", broken=broken)
                self.assertNotEqual(code, 0)
                self.assertNotIn("createdb", " ".join(calls[:-1]))


class OriginTest(Experiment):
    def test_a_local_origin_the_agent_user_can_read_is_refused(self):
        other = self.tmp / "other-clone"
        other.mkdir()
        git(self.repo, "remote", "add", "origin", str(other))
        self.main()
        (self.runs / "results.csv").unlink()
        with mock.patch.object(self.switch, "readable", {other}), \
                self.assertRaisesRegex(SystemExit, re.escape(f"can read {other}")):
            self.main()
        git(self.repo, "remote", "set-url", "origin", "https://example.invalid/x.git")
        self.main()


class TaskListTest(unittest.TestCase):
    def test_every_listed_task_has_its_folder(self):
        tasks = run.select_tasks(None, any_status=True)
        missing = [name for name, task in tasks.items() if not (run.HERE / task["dir"] / "task.env").is_file()]
        self.assertEqual(missing, [])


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
                subprocess.run(["bash", str(tmp / "scripts/experiment.sh"), cmd, "m", "--approved-runs", "9",
                                "--agent-user", "agent"],
                               check=True, capture_output=True, env=env)
            calls = [c for c in (tmp / "uv.log").read_text().splitlines() if "experiment/run.py" in c]
            self.assertEqual([bool(re.search(r"--approved-runs 9 --agent-user agent$", c)) for c in calls], [True, True])
            self.assertIn("--tasks rust-01,rust-06,rust-09 --reps 1", calls[0])
            usage = subprocess.run(["bash", str(tmp / "scripts/experiment.sh")], capture_output=True, text=True, env=env)
            self.assertIn("--approved-runs N --agent-user NAME", usage.stderr)
            for words in ("fresh HOME", "ANTHROPIC_ or CLAUDE_CODE_", "CARGO_HOME and RUSTUP_HOME"):
                self.assertIn(words, usage.stderr)


if __name__ == "__main__":
    unittest.main()
