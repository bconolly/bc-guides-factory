"""Experiment runner: tasks x arms (A control, B RAG MCP, C static CLAUDE.md) x reps.

    python experiment/run.py --model <model-id> --dry-run          # print the plan only
    python experiment/run.py --model <model-id> --tasks rust-01,rust-06 --reps 1 --approved-runs 6
    python experiment/run.py --model <model-id> --approved-runs N  # N = the number still to do

Per run it: builds a one-commit copy of the task's BASE_COMMIT outside this checkout
(under ARMATURE_EVAL_ROOT, default ~/.armature-eval), applies the arm,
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
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
RUNS = HERE / "runs"
FACTORY = HERE.parents[2]
MANIFESTS = ("Cargo.toml", "Cargo.lock")
LEFT_OUT = (":(exclude,glob)**/.claude/**", ":(exclude,glob)docs/plan/**")
COMMIT_RE = re.compile(r"[0-9a-f]{40}")
CLAUDE_TIMEOUT = GRADE_TIMEOUT = 60 * 60
MAX_TURNS, DEFAULT_BUDGET_USD, MAX_BUDGET_USD = 40, 2.0, 5.0
TOOLS = "Bash,Read,Edit,Write,Glob,Grep"
DENIED_TOOLS = "WebFetch,WebSearch,Task,Agent"
BASH_COMMANDS = ("cargo build", "cargo check", "cargo clippy", "cargo fmt", "cargo test", "cargo nextest run",
                 "cargo tree", "ls", "cat", "head", "tail", "grep", "wc", "git status", "git diff", "git log")
LIBRARY_TOOLS = ("search_snippets", "get_snippet")
ARMS = ("A", "B", "C")
FIELDS = ["task_id", "arm", "rep", "passed", "lint_ok", "is_error", "cost_usd", "input_tokens",
          "cache_creation_tokens", "cache_read_tokens", "output_tokens", "num_turns", "duration_ms",
          "mcp_calls", "mcp_tokens_returned", "model"]


def read_env(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def run_bounded(cmd: list[str], cwd: Path | None, timeout: float) -> tuple[int | None, str, str]:
    """Exit code (None on timeout), stdout and stderr; leaves no process of the group behind."""
    p = subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         text=True, errors="replace", start_new_session=True)

    def kill() -> None:
        with contextlib.suppress(ProcessLookupError):
            os.killpg(p.pid, signal.SIGKILL)

    try:
        try:
            out, err = p.communicate(timeout=timeout)
            return p.returncode, out, err
        except subprocess.TimeoutExpired:
            kill()
            out, err = p.communicate()
            return None, out, err
    finally:
        kill()


def git(repo: Path | str, *args: str) -> bytes:
    cmd = ["git", "-C", str(repo), "-c", "core.hooksPath=" + os.devnull, "-c", "commit.gpgsign=false",
           "-c", "core.autocrlf=false", "-c", "user.name=experiment", "-c", "user.email=experiment@invalid", *args]
    return subprocess.run(cmd, check=True, capture_output=True).stdout


def work_root() -> Path:
    base = Path(os.environ.get("ARMATURE_EVAL_ROOT") or Path.home() / ".armature-eval")
    if not base.is_absolute():
        raise SystemExit("Refusing: ARMATURE_EVAL_ROOT must be an absolute path")
    root = (base / "rag-experiment").resolve()
    if root.is_relative_to(FACTORY.resolve()):
        raise SystemExit(f"Refusing: the work root is inside the factory checkout: {root}")
    if any(os.path.lexists(p / ".git") for p in (root, *root.parents)):
        raise SystemExit(f"Refusing: the work root is inside a git repository: {root}")
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    return root


def put(tree: Path, rel: str, data: bytes) -> None:
    """Writes tree/rel without following any link a run may have left there."""
    path = tree
    *parents, name = Path(rel).parts
    for part in parents:
        path /= part
        if path.is_symlink() or (path.exists() and not path.is_dir()):
            path.unlink()
        path.mkdir(exist_ok=True)
    path /= name
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    else:
        path.unlink(missing_ok=True)
    path.write_bytes(data)


def lay_manifests(repo: str, commit: str, tree: Path) -> None:
    for name in git(repo, "ls-tree", "-r", "-z", "--name-only", commit).decode().split("\0"):
        if Path(name).name in MANIFESTS:
            put(tree, name, git(repo, "cat-file", "blob", f"{commit}:{name}"))


def prepare_work(tree: Path, repo: str, tenv: dict, tdir: Path, arm: str) -> None:
    tree.mkdir()
    tar = git(repo, "archive", "--format=tar", tenv["BASE_COMMIT"], "--", ".", *LEFT_OUT)
    with tarfile.open(fileobj=io.BytesIO(tar)) as archive:
        archive.extractall(tree, filter="data")
    lay_manifests(repo, tenv["HEAD_COMMIT"], tree)
    start = tdir / "start"
    for f in start.rglob("*"):
        if f.is_file():
            put(tree, f.relative_to(start).as_posix(), f.read_bytes())
    if arm == "C":
        add_static(tree)
    git(tree, "init", "-q", "--template=")
    git(tree, "add", "-A", "-f")
    git(tree, "commit", "-q", "-m", "start")


def add_static(tree: Path) -> None:
    md = tree / "CLAUDE.md"
    old = md.read_bytes() if md.is_file() else b""
    put(tree, "CLAUDE.md", old + (HERE / "arms/static_snippets.md").read_bytes())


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


def apply_arm(arm: str, run_id: str) -> tuple[Path, list[str], Path | None]:
    """The MCP config, the arm's own tools and, for arm B, the MCP call log path."""
    if arm != "B":
        return HERE / "arms/empty-mcp.json", [], None
    log = RUNS / f"{run_id}.mcp.jsonl"
    log.unlink(missing_ok=True)
    cfg = (HERE / "arms/snippets-mcp.json").read_text()
    cfg = cfg.replace("${RAG_PROTOTYPE_DIR}", str(ROOT)).replace("${RAG_MCP_LOG}", str(log))
    resolved = RUNS / f"{run_id}.mcp-config.json"
    resolved.write_text(cfg)
    (server,) = json.loads(cfg)["mcpServers"]
    return resolved, [f"mcp__{server}__{tool}" for tool in LIBRARY_TOOLS], log


def mcp_stats(log: Path | None) -> tuple[int, int]:
    if not log or not log.exists():
        return 0, 0
    recs = [json.loads(l) for l in log.read_text().splitlines() if l.strip()]
    return len(recs), sum(r.get("token_est", 0) for r in recs)


def parse_result(stdout: str) -> dict:
    try:
        out = json.loads(stdout)
    except json.JSONDecodeError:
        out = None
    return out if isinstance(out, dict) else {"is_error": True}


def run_one(tree: Path, task: dict, arm: str, rep: int, model: str, repos: dict, budget: float) -> dict:
    tdir = HERE / task["dir"]
    tenv = read_env(tdir / "task.env")
    run_id = f"{task['task_id']}-{arm}-{rep}"
    repo = repos[tenv["REPO"]]
    prepare_work(tree, repo, tenv, tdir, arm)
    mcp_config, arm_tools, log = apply_arm(arm, run_id)
    allowed = [f"Bash({c}:*)" for c in BASH_COMMANDS] + arm_tools

    cmd = ["claude", "-p", (tdir / "prompt.md").read_text(), "--output-format", "json", "--model", model,
           "--permission-mode", "acceptEdits", "--setting-sources", "project",
           "--tools", TOOLS, "--disallowedTools", DENIED_TOOLS, "--allowedTools", ",".join(allowed),
           "--mcp-config", str(mcp_config), "--strict-mcp-config",
           "--max-budget-usd", str(budget), "--max-turns", tenv.get("MAX_TURNS", str(MAX_TURNS))]
    code, stdout, stderr = run_bounded(cmd, tree, CLAUDE_TIMEOUT)
    (RUNS / f"{run_id}.json").write_text(stdout or "{}")
    if stderr:
        (RUNS / f"{run_id}.stderr.txt").write_text(stderr)
    out = parse_result(stdout)
    usage = out.get("usage") or {}
    is_error = code != 0 or bool(out.get("is_error")) or str(out.get("subtype", "")).startswith("error")

    lay_manifests(repo, tenv["HEAD_COMMIT"], tree)
    graded, hidden_out, hidden_err = run_bounded(["bash", str(tdir / "hidden_tests.sh"), str(tree)], None, GRADE_TIMEOUT)
    (RUNS / f"{run_id}.hidden.txt").write_text(hidden_out + hidden_err)
    calls, mcp_tok = mcp_stats(log)
    return {
        "task_id": task["task_id"], "arm": arm, "rep": rep,
        "passed": graded == 0 and not is_error,
        "lint_ok": "lint_ok=true" in hidden_out,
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


def plan_runs(task_ids: list[str], arms: list[str], reps: int, seed: int) -> list[tuple[str, str, int]]:
    plan = [(t, arm, rep) for t in task_ids for arm in arms for rep in range(1, reps + 1)]
    random.Random(seed).shuffle(plan)
    return plan


def pending(plan: list[tuple[str, str, int]], recorded: list[dict]) -> list[tuple[str, str, int]]:
    done = {(r["task_id"], r["arm"], r["rep"]) for r in recorded}
    return [(t, arm, rep) for t, arm, rep in plan if (t, arm, str(rep)) not in done]


def budget_usd(text: str) -> float:
    with contextlib.suppress(ValueError):
        if 0 < float(text) <= MAX_BUDGET_USD:
            return float(text)
    raise argparse.ArgumentTypeError(f"must be a number above 0 and at most {MAX_BUDGET_USD:g}")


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
    ap.add_argument("--model", required=True, help="pin one model id for every run")
    ap.add_argument("--tasks", help="comma-separated task ids (default: all with status=ready)")
    ap.add_argument("--arms", type=arm_list, default=",".join(ARMS))
    ap.add_argument("--reps", type=positive_int, default=3)
    ap.add_argument("--seed", type=int, default=20261122)
    ap.add_argument("--max-budget-usd", type=budget_usd, default=DEFAULT_BUDGET_USD, help="per run")
    ap.add_argument("--approved-runs", type=int, help="paid runs the owner approved: must equal the number to do")
    ap.add_argument("--dry-run", action="store_true")
    return ap.parse_args()


def select_tasks(wanted: str | None) -> dict[str, dict]:
    with (HERE / "tasks.csv").open() as f:
        tasks = list(csv.DictReader(f))
    if not wanted:
        return {t["task_id"]: t for t in tasks if t["status"] == "ready"}
    keep = set(wanted.split(","))
    unknown = keep - {t["task_id"] for t in tasks}
    if unknown:
        raise SystemExit(f"Unknown task ids in --tasks: {sorted(unknown)}")
    tasks = [t for t in tasks if t["task_id"] in keep]
    draft = [t["task_id"] for t in tasks if t["status"] != "ready"]
    if draft:  # e.g. the pilot's default tasks: never spend money on a half-written task
        raise SystemExit(f"Refusing: not status=ready in tasks.csv: {draft}. Finish them first (README, Experiment step 1).")
    return {t["task_id"]: t for t in tasks}


def main() -> None:
    a = parse_args()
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

    repos = read_env(HERE / "repos.env")
    for t in tasks.values():
        check_task(t, repos)
    if "C" in a.arms and not (HERE / "arms/static_snippets.md").exists():
        raise SystemExit("Build arm C first: python experiment/arms/build_static_claude_md.py")
    root = work_root()
    RUNS.mkdir(exist_ok=True)
    new_file = not results.exists()
    with results.open("a", newline="") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS, lineterminator="\n")
        if new_file:
            w.writeheader()
        for i, (task_id, arm, rep) in enumerate(todo, 1):
            print(f"[{i}/{len(todo)}] {task_id} arm {arm} rep {rep}", flush=True)
            with tempfile.TemporaryDirectory(prefix="run-", dir=root, ignore_cleanup_errors=True) as tmp:
                w.writerow(run_one(Path(tmp) / "tree", tasks[task_id], arm, rep, a.model, repos, a.max_budget_usd))
                f.flush()


if __name__ == "__main__":
    main()
