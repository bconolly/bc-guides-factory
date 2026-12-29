"""Experiment runner: tasks x arms (A control, B RAG MCP, C static CLAUDE.md) x reps.

    python experiment/run.py --model <model-id> --dry-run          # print the plan only
    python experiment/run.py --model <model-id> --tasks rust-01,rust-06 --reps 1 --approved-runs 6
    python experiment/run.py --model <model-id> --approved-runs N  # N = the number still to do
    python experiment/run.py --qualify --agent-user NAME [--tasks rust-01]  # no claude, no cost

--qualify takes tasks of any status. A task qualifies only if its hidden tests fail on the tree a run
starts from and pass on the finished code, both graded as a paid run is. Output: runs/<task>-qualify-*.

If ARMATURE_PASS_ENV lists DATABASE_URL, the task database is made afresh by reset-task-db.sh before the
checks, each run and each grading, so nothing in it passes from one to the next.

Per run it: builds a one-commit copy of the task's BASE_COMMIT outside this checkout
(under ARMATURE_EVAL_ROOT, default ~/.armature-eval), applies the arm,
runs claude and then the hidden tests as --agent-user, each with a fresh HOME and TMPDIR,
runs `claude -p <prompt> --output-format json`, saves the JSON, runs hidden tests and
appends one row to runs/results.csv. A run that hits its budget, turn cap or time limit is
a failed row, with an empty cost when none was reported. Runs are shuffled (seeded) so time-of-day drift
and API variance are spread across arms. Already-finished runs are skipped, so the
script can be resumed.

CHECK BEFORE A FULL RUN: flags below match Claude Code's CLI as documented when this
was written; run `claude --help` and adjust run_one if any have changed.
"""
from __future__ import annotations

import argparse
import contextlib
import csv
import io
import json
import os
import random
import re
import shutil
import signal
import subprocess
import tarfile
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import isolate  # noqa: E402

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
RUNS = HERE / "runs"
FACTORY = HERE.parents[2]
MANIFESTS = ("Cargo.toml", "Cargo.lock")
COMMIT_RE = re.compile(r"[0-9a-f]{40}")
CLAUDE_TIMEOUT = GRADE_TIMEOUT = 60 * 60
MAX_TURNS, DEFAULT_BUDGET_USD = 40, "2"
CAPS = ("error_max_budget_usd", "error_max_turns")
LINT_LINE = re.compile(r"^lint_ok=(true|false)$", re.M)
KILL_WAIT = 30
RESET_TIMEOUT = 5 * 60
RESET_PATH = "/usr/sbin:/usr/bin:/sbin:/bin"
TASK_DB_PORT = 5440  # of the cluster reset-task-db.sh makes; a test holds the two together
TOOLS = "Bash,Read,Edit,Write,Glob,Grep"
DENIED_TOOLS = "WebFetch,WebSearch,Task,Agent"
BASH_COMMANDS = ("cargo build", "cargo check", "cargo clippy", "cargo fmt", "cargo test", "cargo nextest run",
                 "cargo tree", "ls", "cat", "head", "tail", "grep", "wc", "git status", "git diff", "git log")
LIBRARY_TOOLS = ("search_snippets", "get_snippet")
LIBRARY_CHECK = 'import rag.mcp_server; from rag.search import search; search("error handling", k=1)'
ARMS = ("A", "B", "C")
FIELDS = ["task_id", "arm", "rep", "passed", "lint_ok", "is_error", "cost_usd", "input_tokens",
          "cache_creation_tokens", "cache_read_tokens", "output_tokens", "num_turns", "duration_ms",
          "mcp_calls", "mcp_tokens_returned", "model"]


class DatabaseNotReset(RuntimeError):
    pass


class RowThenStop(RuntimeError):
    """A paid run whose row must still be written, after which no run can be trusted."""

    def __init__(self, row: dict, cause: Exception):
        super().__init__(str(cause))
        self.row = row


def database_listed() -> bool:
    return "DATABASE_URL" in os.environ.get("ARMATURE_PASS_ENV", "").split()


def reset_database(account) -> None:
    """Runs as root with a bare environment: none of the runner's proxies or keys reach the postgres user."""
    if not database_listed():
        return
    try:
        done = subprocess.run(["bash", str(HERE / "reset-task-db.sh"), account.pw_name], cwd="/",
                              env={"PATH": RESET_PATH}, stdin=subprocess.DEVNULL, capture_output=True,
                              timeout=RESET_TIMEOUT)
    except (OSError, subprocess.SubprocessError) as error:
        raise DatabaseNotReset(f"Stopping: the task database was not reset: {error}") from None
    if done.returncode:
        raise DatabaseNotReset("Stopping: the task database was not reset: "
                               + " ".join(done.stderr.decode(errors="replace").split()))


def read_env(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def run_bounded(cmd: list[str], cwd: Path, timeout: float, env: dict, account) -> tuple[int | None, str, str]:
    """Exit code (None on timeout), stdout and stderr. Files, not pipes, so a child that outlives the run cannot hold it."""
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        p = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=err,
                             start_new_session=True, **isolate.as_user(account))
        try:
            code = p.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            code = None
        finally:
            with contextlib.suppress(ProcessLookupError):
                os.killpg(p.pid, signal.SIGKILL)
            with contextlib.suppress(RuntimeError):
                isolate.kill_processes(account)
            p.wait(timeout=KILL_WAIT)
        out.seek(0)
        err.seek(0)
        return code, out.read().decode(errors="replace"), err.read().decode(errors="replace")


@contextlib.contextmanager
def exit_on_signals():
    """Makes SIGTERM and SIGHUP unwind, so that a paid claude is killed with the runner."""
    signals = (signal.SIGTERM, signal.SIGHUP)

    def leave(signum, _frame):
        for s in signals:
            signal.signal(s, signal.SIG_IGN)
        raise SystemExit(128 + signum)

    before = [signal.signal(s, leave) for s in signals]
    try:
        yield
    finally:
        for s, handler in zip(signals, before):
            signal.signal(s, handler)


@contextlib.contextmanager
def run_folder(root: Path, prefix: str, account):
    """A new folder for one run, removed only once the agent user has nothing running."""
    with tempfile.TemporaryDirectory(prefix=prefix, dir=root, ignore_cleanup_errors=True) as tmp:
        folder = Path(tmp)
        folder.chmod(0o711)
        try:
            yield folder
        finally:
            isolate.kill_processes(account)


def prepare_work(tree: Path, repo: str, tenv: dict, tdir: Path, arm: str, finished: bool = False) -> None:
    """The tree a run starts from, or with `finished` the finished code, which the start files must not overwrite."""
    tree.mkdir()
    tar = isolate.git(repo, "archive", "--format=tar", tenv["HEAD_COMMIT" if finished else "BASE_COMMIT"])
    with tarfile.open(fileobj=io.BytesIO(tar)) as archive:
        archive.extractall(tree, filter="data")
    leave_out(tree)
    isolate.lay(repo, tenv["HEAD_COMMIT"], tree, lambda name: Path(name).name in MANIFESTS)
    if not finished:
        overlay(tdir / "start", tree)
    if arm == "C":
        add_static(tree)
    isolate.git(tree, "init", "-q", "--template=")
    isolate.git(tree, "add", "-A", "-f")
    isolate.git(tree, "commit", "-q", "-m", "start")


def overlay(folder: Path, tree: Path) -> None:
    """Writes every file under `folder` at the same path in the tree, over whatever is there."""
    for f in folder.rglob("*"):
        if f.is_file():
            isolate.put(tree, f.relative_to(folder).as_posix(), f.read_bytes())


def leave_out(tree: Path) -> None:
    """Armature's hooks and plan files never reach a run."""
    found = [Path(folder, name) for folder, dirs, files in os.walk(tree) for name in dirs + files if name == ".claude"]
    for path in [*found, tree / "docs/plan"]:
        if path.is_dir() and not path.is_symlink():
            shutil.rmtree(path)
        else:
            path.unlink(missing_ok=True)


def add_static(tree: Path) -> None:
    md = tree / "CLAUDE.md"
    old = md.read_bytes() if md.is_file() else b""
    isolate.put(tree, "CLAUDE.md", old + (HERE / "arms/static_snippets.md").read_bytes())


def check_task(task: dict, repos: dict) -> None:
    tdir = HERE / task["dir"]
    tenv = read_env(tdir / "task.env")
    for key in ("BASE_COMMIT", "HEAD_COMMIT"):
        if not COMMIT_RE.fullmatch(tenv.get(key, "")):
            raise SystemExit(f"Refusing: {task['task_id']}: {key} in task.env must be 40 lower-case hex characters")
    turns = tenv.get("MAX_TURNS", str(MAX_TURNS))
    if not (turns.isdecimal() and 1 <= int(turns) <= MAX_TURNS):
        raise SystemExit(f"Refusing: {task['task_id']}: MAX_TURNS in task.env must be from 1 to {MAX_TURNS}")
    if tenv.get("REPO") not in repos:
        raise SystemExit(f"Refusing: {task['task_id']}: REPO in task.env is not a key in repos.env")
    if tenv.get("NEEDS_DATABASE", "yes") != "yes":
        raise SystemExit(f"Refusing: {task['task_id']}: NEEDS_DATABASE in task.env must be yes or left out")


def apply_arm(arm: str, run_dir: Path, account) -> tuple[Path, list[str], Path | None]:
    """The MCP config, the arm's own tools and, for arm B, the MCP call log path."""
    if arm != "B":
        return HERE / "arms/empty-mcp.json", [], None
    log = run_dir / "mcp/calls.jsonl"
    log.parent.mkdir()
    isolate.give_to(account, log.parent)
    cfg = (HERE / "arms/snippets-mcp.json").read_text()
    cfg = cfg.replace("${RAG_PROTOTYPE_DIR}", str(ROOT)).replace("${RAG_MCP_LOG}", str(log))
    resolved = run_dir / "mcp-config.json"
    resolved.write_text(cfg)
    resolved.chmod(0o644)
    (server,) = json.loads(cfg)["mcpServers"]
    return resolved, [f"mcp__{server}__{tool}" for tool in LIBRARY_TOOLS], log


def token_count(value) -> float:
    """The agent can write the log: anything but a plain number of a believable size counts as nothing."""
    return value if type(value) in (int, float) and 0 <= value < 1e12 else 0


def mcp_stats(log: bytes) -> tuple[int, float]:
    records = []
    for line in log.decode(errors="replace").splitlines():
        with contextlib.suppress(ValueError, RecursionError):
            records.append(json.loads(line))
    records = [r for r in records if isinstance(r, dict)]
    return len(records), sum(token_count(r.get("token_est")) for r in records)


def parse_result(stdout: str) -> dict:
    try:
        out = json.loads(stdout)
    except json.JSONDecodeError:
        out = None
    return out if isinstance(out, dict) else {"is_error": True}


def reported(out: dict, usage: dict) -> bool:
    return bool(out.get("total_cost_usd")) or any(v for k, v in usage.items() if k.endswith("_tokens"))


def run_hidden(tdir: Path, repo: str, commit: str, run_dir: Path, run_id: str, account) -> tuple[int | None, str]:
    """Grades run_dir/tree: the hidden tests' exit code (None on timeout) and what they printed.

    The task's hidden/ folder mirrors tree paths and is laid here, because the script's own copy, made as the
    agent user, fails on what a run left in the way."""
    isolate.kill_processes(account)
    reset_database(account)
    tree = run_dir / "tree"
    isolate.reset_for_grading(repo, commit, tree)
    overlay(tdir / "hidden", tree)
    isolate.give_to(account, tree)
    isolate.stage_hidden(tdir, run_dir / "grade")
    env = isolate.grade_environment(run_dir / "grade-env", account)
    isolate.give_to(account, run_dir / "grade-env")
    code, out, err = run_bounded(["bash", str(run_dir / "grade/hidden_tests.sh"), str(tree)], run_dir,
                                 GRADE_TIMEOUT, env, account)
    (RUNS / f"{run_id}.hidden.txt").write_text(out + err)
    return code, out


def grade(tdir: Path, repo: str, commit: str, run_dir: Path, run_id: str, account) -> tuple[bool, str]:
    """Never raises for what a run did to its tree: the run is paid for, so its row must still be written.

    A database that was not reset is the one error raised."""
    try:
        code, out = run_hidden(tdir, repo, commit, run_dir, run_id, account)
        return code == 0, out
    except DatabaseNotReset:
        raise
    except Exception as error:
        print(f"WARNING: {run_id} could not be graded and counts as a fail: {error}", file=sys.stderr)
        return False, ""


def claude_command(tdir: Path, tenv: dict, model: str, mcp_config: Path, arm_tools: list[str], budget: float) -> list[str]:
    allowed = [f"Bash({c}:*)" for c in BASH_COMMANDS] + arm_tools
    return ["claude", "-p", (tdir / "prompt.md").read_text(), "--output-format", "json", "--model", model,
            "--permission-mode", "acceptEdits", "--setting-sources", "project",
            "--tools", TOOLS, "--disallowedTools", DENIED_TOOLS, "--allowedTools", ",".join(allowed),
            "--mcp-config", str(mcp_config), "--strict-mcp-config",
            "--max-budget-usd", str(budget), "--max-turns", tenv.get("MAX_TURNS", str(MAX_TURNS))]


def keep_library_files(mcp_config: Path, log: Path | None, run_id: str) -> tuple[int, int]:
    """Copies arm B's config and call log out of the run folder, and counts the calls."""
    if not log:
        return 0, 0
    calls = isolate.read_regular(log)
    (RUNS / f"{run_id}.mcp.jsonl").write_bytes(calls)
    (RUNS / f"{run_id}.mcp-config.json").write_bytes(mcp_config.read_bytes())
    return mcp_stats(calls)


def run_one(run_dir: Path, task: dict, arm: str, rep: int, model: str, repos: dict, budget: float, account) -> dict:
    tdir = HERE / task["dir"]
    tenv = read_env(tdir / "task.env")
    run_id = f"{task['task_id']}-{arm}-{rep}"
    repo = repos[tenv["REPO"]]
    tree = run_dir / "tree"
    prepare_work(tree, repo, tenv, tdir, arm)
    mcp_config, arm_tools, log = apply_arm(arm, run_dir, account)
    isolate.give_to(account, tree)

    cmd = claude_command(tdir, tenv, model, mcp_config, arm_tools, budget)
    env = isolate.claude_environment(tree, account, run_dir / "claude-env")
    isolate.give_to(account, run_dir / "claude-env")
    reset_database(account)
    code, stdout, stderr = run_bounded(cmd, tree, CLAUDE_TIMEOUT, env, account)
    (RUNS / f"{run_id}.json").write_text(stdout or "{}")
    if stderr:
        (RUNS / f"{run_id}.stderr.txt").write_text(stderr)
    out = parse_result(stdout)
    usage = out.get("usage") if isinstance(out.get("usage"), dict) else {}
    if code is not None and out.get("subtype") not in CAPS and not reported(out, usage):
        raise SystemExit(f"Stopping: claude exited {code} for {run_id} with no cost or usage reported (sign-in or "
                         f"allowance problem?). No row was written; see {RUNS / run_id}.json and .stderr.txt")
    is_error = code != 0 or bool(out.get("is_error")) or str(out.get("subtype", "")).startswith("error")

    calls, mcp_tok = keep_library_files(mcp_config, log, run_id)
    broken = None
    try:
        tests_passed, hidden_out = grade(tdir, repo, tenv["HEAD_COMMIT"], run_dir, run_id, account)
    except DatabaseNotReset as error:
        tests_passed, hidden_out, broken = False, "", error
    row = {
        "task_id": task["task_id"], "arm": arm, "rep": rep,
        "passed": tests_passed and not is_error,
        "lint_ok": lint_ok(hidden_out) is True,
        "is_error": is_error,
        "cost_usd": out.get("total_cost_usd"),
        "input_tokens": usage.get("input_tokens"),
        "cache_creation_tokens": usage.get("cache_creation_input_tokens"),
        "cache_read_tokens": usage.get("cache_read_input_tokens"),
        "output_tokens": usage.get("output_tokens"),
        "num_turns": out.get("num_turns"),
        "duration_ms": out.get("duration_ms"),
        "mcp_calls": calls, "mcp_tokens_returned": mcp_tok, "model": model,
    }
    if broken:
        raise RowThenStop(row, broken)
    return row


def plan_runs(task_ids: list[str], arms: list[str], reps: int, seed: int) -> list[tuple[str, str, int]]:
    plan = [(t, arm, rep) for t in task_ids for arm in arms for rep in range(1, reps + 1)]
    random.Random(seed).shuffle(plan)
    return plan


def pending(plan: list[tuple[str, str, int]], recorded: list[dict]) -> list[tuple[str, str, int]]:
    done = {(r["task_id"], r["arm"], r["rep"]) for r in recorded}
    return [(t, arm, rep) for t, arm, rep in plan if (t, arm, str(rep)) not in done]


def lint_ok(out: str) -> bool | None:
    """What the script's lint_ok line says, or None if it printed none."""
    found = LINT_LINE.search(out)
    return found and found[1] == "true"


def hidden_outcome(code: int | None, out: str) -> str:
    """"passed" or "failed" only if the script got as far as a verdict, otherwise why it is an error."""
    if code is None:
        return "the hidden tests timed out"
    if lint_ok(out) is None:
        return f"the script printed no lint_ok line (exit {code})"
    if code < 0 or code >= 126:  # the shell's codes for a command that could not run, and signals
        return f"the script could not run (exit {code})"
    return "passed" if code == 0 else "failed"


def grade_half(task: dict, finished: bool, repos: dict, root: Path, account) -> str:
    tdir = HERE / task["dir"]
    tenv = read_env(tdir / "task.env")
    run_id = f"{task['task_id']}-qualify-{'finished' if finished else 'start'}"
    (RUNS / f"{run_id}.hidden.txt").unlink(missing_ok=True)
    repo = repos[tenv["REPO"]]
    try:
        with run_folder(root, "qualify-", account) as folder:
            prepare_work(folder / "tree", repo, tenv, tdir, "A", finished)
            return hidden_outcome(*run_hidden(tdir, repo, tenv["HEAD_COMMIT"], folder, run_id, account))
    except Exception as error:
        return f"could not be graded: {' '.join(str(error).split())}"
    finally:
        isolate.clean_up(account)


def qualify_task(task: dict, repos: dict, root: Path, account) -> str:
    """What stops the task from qualifying, or nothing."""
    problems = []
    for where, finished, wanted in (("at the start", False, "failed"), ("with the finished code", True, "passed")):
        got = grade_half(task, finished, repos, root, account)
        if got not in ("passed", "failed"):
            problems.append(f"error {where}: {got}")
        elif got != wanted:
            problems.append(f"{where} the hidden tests {got}")
    return "; ".join(problems)


def task_error(task: dict, repos: dict) -> str:
    try:
        check_task(task, repos)
    except (SystemExit, OSError) as error:
        return f"error: {error}"
    return ""


def budget_usd(text: str) -> float:
    with contextlib.suppress(ValueError):
        if 0 < float(text) <= isolate.run_cap():
            return float(text)
    raise argparse.ArgumentTypeError(f"must be a number above 0 and at most {isolate.run_cap():g}")


def arm_list(text: str) -> list[str]:
    arms = text.split(",")
    if len(set(arms)) != len(arms) or not set(arms) <= set(ARMS):
        raise argparse.ArgumentTypeError(f"must be different arms out of {','.join(ARMS)}")
    return arms


def positive_int(text: str) -> int:
    if not (text.isdecimal() and int(text) > 0):
        raise argparse.ArgumentTypeError("must be a whole number from 1")
    return int(text)


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", help="pin one model id for every run")
    ap.add_argument("--qualify", action="store_true", help="check the tasks, with no claude run")
    ap.add_argument("--tasks", help="comma-separated task ids (default: all with status=ready; --qualify: all)")
    ap.add_argument("--arms", type=arm_list, default=",".join(ARMS))
    ap.add_argument("--reps", type=positive_int, default=3)
    ap.add_argument("--seed", type=int, default=20261122)
    ap.add_argument("--max-budget-usd", type=budget_usd, default=DEFAULT_BUDGET_USD, help="per run")
    ap.add_argument("--approved-runs", type=int, help="paid runs the owner approved: must equal the number to do")
    ap.add_argument("--agent-user", help="user kept for the runs, that cannot read the tasks, results or source repos")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    if a.qualify and a.dry_run:
        ap.error("--qualify has no --dry-run")
    if not (a.qualify or a.model):
        ap.error("the following arguments are required: --model")
    return a


def select_tasks(wanted: str | None, any_status: bool = False) -> dict[str, dict]:
    with (HERE / "tasks.csv").open() as f:
        tasks = list(csv.DictReader(f))
    if not wanted:
        return {t["task_id"]: t for t in tasks if any_status or t["status"] == "ready"}
    keep = set(wanted.split(","))
    unknown = keep - {t["task_id"] for t in tasks}
    if unknown:
        raise SystemExit(f"Unknown task ids in --tasks: {sorted(unknown)}")
    tasks = [t for t in tasks if t["task_id"] in keep]
    draft = [t["task_id"] for t in tasks if t["status"] != "ready"]
    if draft and not any_status:  # e.g. the pilot's default tasks: never spend money on a half-written task
        raise SystemExit(f"Refusing: not status=ready in tasks.csv: {draft}. Finish them first (README, Experiment step 1).")
    return {t["task_id"]: t for t in tasks}


def agent_name(a: argparse.Namespace) -> str:
    if not a.agent_user:
        raise SystemExit("Refusing: paid runs and --qualify need --agent-user NAME, a user kept for the runs")
    return a.agent_user


def local_origins(repos: dict) -> list[Path]:
    """Where a repo was cloned from, when that is a folder on this computer and so another copy of the answer."""
    found = []
    for repo in filter(Path.exists, map(Path, repos.values())):
        url = isolate.git(repo, "config", "--default", "", "--get", "remote.origin.url").decode().strip()
        url = url.removeprefix("file://")
        if url and ":" not in url.split("/")[0]:
            found.append((repo / url).resolve())
    return found


def set_up(repos: dict, agent_user: str):
    """The work root and the agent account, once that user is shown to be shut out of the answers."""
    root = isolate.work_root(FACTORY)
    RUNS.mkdir(exist_ok=True)
    protected = isolate.protected_paths(HERE / "tasks", RUNS, FACTORY, repos) + local_origins(repos)
    return root, isolate.check_agent(agent_user, protected, root)


def qualify(agent_user: str, tasks: dict) -> None:
    repos = read_env(HERE / "repos.env")
    root, account = set_up(repos, agent_user)
    broken = {task_id: task_error(task, repos) for task_id, task in tasks.items()}
    failed = []
    with exit_on_signals():
        for task_id, task in tasks.items():
            problem = broken[task_id] or qualify_task(task, repos, root, account)
            print(f"{task_id}: " + (f"does not qualify: {problem}" if problem else "qualifies"), flush=True)
            if problem:
                failed.append(task_id)
    if failed:
        raise SystemExit(f"Not qualified: {', '.join(failed)}")


def run_experiment() -> None:
    a = parse_args()
    if a.qualify:
        qualify(agent_name(a), select_tasks(a.tasks, any_status=True))
        return
    tasks = select_tasks(a.tasks)
    plan = plan_runs(list(tasks), a.arms, a.reps, a.seed)
    results = RUNS / "results.csv"
    recorded = []
    if results.exists():
        with results.open() as f:
            recorded = list(csv.DictReader(f))
    todo = pending(plan, recorded)
    print(f"{len(plan)} runs planned, {len(todo)} to do")
    if a.dry_run:
        for run in todo:
            print(*run)
        return
    if not todo:
        return
    if a.approved_runs != len(todo):
        raise SystemExit(f"Refusing: these runs cost money. Once the owner approves them, pass --approved-runs {len(todo)}")

    agent_name(a)
    run_paid(a, tasks, todo, results)


def check_tools(tasks: list[dict], arms: list[str], repos: dict, root: Path, account) -> None:
    """Refuses before the first paid run what would make runs fail or leave arm B without its library."""
    reset_database(account)
    for task in tasks:
        with run_folder(root, "check-", account) as check:
            tdir = HERE / task["dir"]
            tenv = read_env(tdir / "task.env")
            tree = check / "tree"
            prepare_work(tree, repos[tenv["REPO"]], tenv, tdir, "A")
            isolate.give_to(account, tree)
            env = isolate.claude_environment(tree, account, check / "claude-env")
            isolate.give_to(account, check / "claude-env")
            grading = isolate.grade_environment(check / "grade-env", account)
            isolate.give_to(account, check / "grade-env")
            isolate.require(account, "claude --version", ["claude", "--version"], env, tree)
            isolate.require(account, "cargo --version for claude", ["cargo", "--version"], env, tree)
            isolate.require(account, "cargo --version for grading", ["cargo", "--version"], grading, tree)
            if tenv.get("NEEDS_DATABASE"):
                check_database(task["task_id"], (env, grading), tree, account)
            if "B" in arms:
                config = json.loads(apply_arm("B", check, account)[0].read_text())
                (server,) = config["mcpServers"].values()
                args = server["args"][:server["args"].index("-m")]
                isolate.require(account, "the library server (uv, the database and Ollama)",
                                [server["command"], *args, "-c", LIBRARY_CHECK], {**env, **server["env"]}, tree)


def check_database(task_id: str, environments: tuple[dict, ...], tree: Path, account) -> None:
    if not database_listed():
        raise RuntimeError(f"Refusing: {task_id} needs the database, so ARMATURE_PASS_ENV must list DATABASE_URL")
    for env in environments:
        url = env.get("DATABASE_URL")
        if not url:
            raise RuntimeError(f"Refusing: {task_id} needs the database, and DATABASE_URL is not set and exported")
        # Dividing by zero fails the check on another port, whose server is never wiped. The host is not checked.
        isolate.require(account, f"psql against DATABASE_URL on port {TASK_DB_PORT}",
                        ["psql", url, "-Atc", f"select 1/(current_setting('port')='{TASK_DB_PORT}')::int"], env, tree)


def run_paid(a: argparse.Namespace, tasks: dict, todo: list, results: Path) -> None:
    repos = read_env(HERE / "repos.env")
    for t in tasks.values():
        check_task(t, repos)
    if "C" in a.arms and not (HERE / "arms/static_snippets.md").exists():
        raise SystemExit("Build arm C first: python experiment/arms/build_static_claude_md.py")
    root, account = set_up(repos, a.agent_user)
    with exit_on_signals():
        try:
            check_tools([tasks[t] for t in dict.fromkeys(t for t, _, _ in todo)], a.arms, repos, root, account)
        finally:
            isolate.clean_up(account)
        new_file = not results.exists()
        with results.open("a", newline="") as f:
            w = csv.DictWriter(f, fieldnames=FIELDS, lineterminator="\n")
            if new_file:
                w.writeheader()
            for i, (task_id, arm, rep) in enumerate(todo, 1):
                print(f"[{i}/{len(todo)}] {task_id} arm {arm} rep {rep}", flush=True)
                try:
                    with run_folder(root, "run-", account) as folder:
                        w.writerow(run_one(folder, tasks[task_id], arm, rep, a.model, repos, a.max_budget_usd, account))
                        f.flush()
                except RowThenStop as stop:
                    w.writerow(stop.row)
                    f.flush()
                    raise
                finally:
                    isolate.clean_up(account)


def main() -> None:
    try:
        run_experiment()
    except RuntimeError as error:
        raise SystemExit(str(error)) from None


if __name__ == "__main__":
    main()
