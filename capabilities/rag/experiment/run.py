"""Experiment runner: tasks x arms (A control, B RAG MCP, C static CLAUDE.md) x reps.

    python experiment/run.py --model <model-id> --dry-run          # print the plan only
    python experiment/run.py --model <model-id> --tasks rust-01,react-01 --reps 1   # pilot
    python experiment/run.py --model <model-id>                    # full: 24 x 3 x 3 = 216

Per run it: builds a one-commit copy of the task's BASE_COMMIT outside this checkout
(under ARMATURE_EVAL_ROOT, default ~/.armature-eval), applies the arm,
runs `claude -p <prompt> --output-format json`, saves the JSON, runs hidden tests and
appends one row to runs/results.csv. Runs are shuffled (seeded) so time-of-day drift
and API variance are spread across arms. Already-finished runs are skipped, so the
script can be resumed.

CHECK BEFORE A FULL RUN: flags below match Claude Code's CLI as documented when this
was written; run `claude --help` and adjust CLAUDE_FLAGS if any have changed.
"""
from __future__ import annotations

import argparse
import csv
import io
import json
import os
import random
import re
import shutil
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


def sh(cmd: list[str], cwd: Path | None = None, **kw) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=cwd, text=True, capture_output=True, **kw)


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
    if tenv.get("REPO") not in repos:
        raise SystemExit(f"Refusing: {task['task_id']}: REPO in task.env is not a key in repos.env")


def apply_arm(arm: str, run_id: str) -> tuple[list[str], Path | None]:
    """Returns extra claude flags and, for arm B, the MCP call log path."""
    if arm == "B":
        log = RUNS / f"{run_id}.mcp.jsonl"
        cfg = (HERE / "arms/snippets-mcp.json").read_text()
        cfg = cfg.replace("${RAG_PROTOTYPE_DIR}", str(ROOT)).replace("${RAG_MCP_LOG}", str(log))
        resolved = RUNS / f"{run_id}.mcp-config.json"
        resolved.write_text(cfg)
        return ["--mcp-config", str(resolved), "--strict-mcp-config",
                "--allowedTools", "mcp__plugin_armature-rag_snippets__search_snippets,mcp__plugin_armature-rag_snippets__get_snippet"], log
    # A and C: explicitly no MCP servers, so user-level servers cannot leak in.
    return ["--mcp-config", str(HERE / "arms/empty-mcp.json"), "--strict-mcp-config"], None


def mcp_stats(log: Path | None) -> tuple[int, int]:
    if not log or not log.exists():
        return 0, 0
    recs = [json.loads(l) for l in log.read_text().splitlines() if l.strip()]
    return len(recs), sum(r.get("token_est", 0) for r in recs)


def run_one(tree: Path, task: dict, arm: str, rep: int, model: str, repos: dict, permission_mode: str) -> dict:
    tdir = HERE / task["dir"]
    tenv = read_env(tdir / "task.env")
    run_id = f"{task['task_id']}-{arm}-{rep}"
    repo = repos[tenv["REPO"]]
    prepare_work(tree, repo, tenv, tdir, arm)
    arm_flags, log = apply_arm(arm, run_id)

    cmd = ["claude", "-p", (tdir / "prompt.md").read_text(), "--output-format", "json",
           "--model", model, "--permission-mode", permission_mode,
           "--max-turns", tenv.get("MAX_TURNS", "40"), *arm_flags]
    r = sh(cmd, cwd=tree, timeout=60 * 60)
    (RUNS / f"{run_id}.json").write_text(r.stdout or "{}")
    if r.stderr:
        (RUNS / f"{run_id}.stderr.txt").write_text(r.stderr)
    try:
        out = json.loads(r.stdout)
    except json.JSONDecodeError:
        out = {"is_error": True}
    usage = out.get("usage") or {}

    lay_manifests(repo, tenv["HEAD_COMMIT"], tree)
    ht = sh(["bash", str(tdir / "hidden_tests.sh"), str(tree)], timeout=30 * 60)
    (RUNS / f"{run_id}.hidden.txt").write_text(ht.stdout + ht.stderr)
    calls, mcp_tok = mcp_stats(log)
    return {
        "task_id": task["task_id"], "arm": arm, "rep": rep,
        "passed": ht.returncode == 0,
        "lint_ok": "lint_ok=true" in ht.stdout,
        "is_error": bool(out.get("is_error")) or r.returncode != 0,
        "cost_usd": out.get("total_cost_usd"),
        "input_tokens": usage.get("input_tokens"),
        "cache_creation_tokens": usage.get("cache_creation_input_tokens"),
        "cache_read_tokens": usage.get("cache_read_input_tokens"),
        "output_tokens": usage.get("output_tokens"),
        "num_turns": out.get("num_turns"),
        "duration_ms": out.get("duration_ms"),
        "mcp_calls": calls, "mcp_tokens_returned": mcp_tok, "model": model,
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", required=True, help="pin one model id for every run")
    ap.add_argument("--tasks", help="comma-separated task ids (default: all with status=ready)")
    ap.add_argument("--arms", default="A,B,C")
    ap.add_argument("--reps", type=int, default=3)
    ap.add_argument("--seed", type=int, default=20261122)
    ap.add_argument("--permission-mode", default="acceptEdits",
                    help="acceptEdits needs allowed Bash rules in the repo's .claude/settings.json "
                         "for cargo/npm; bypassPermissions only inside a throwaway VM or container")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    tasks = list(csv.DictReader((HERE / "tasks.csv").open()))
    if a.tasks:
        keep = set(a.tasks.split(","))
        unknown = keep - {t["task_id"] for t in tasks}
        if unknown:
            raise SystemExit(f"Unknown task ids in --tasks: {sorted(unknown)}")
        tasks = [t for t in tasks if t["task_id"] in keep]
        draft = [t["task_id"] for t in tasks if t["status"] != "ready"]
        if draft:  # e.g. the pilot's default tasks: never spend money on a half-written task
            raise SystemExit(f"Refusing: not status=ready in tasks.csv: {draft}. Finish them first (README, Experiment step 1).")
    else:
        tasks = [t for t in tasks if t["status"] == "ready"]
    plan = [(t, arm, rep) for t in tasks for arm in a.arms.split(",") for rep in range(1, a.reps + 1)]
    random.Random(a.seed).shuffle(plan)

    repos = read_env(HERE / "repos.env")
    for t in tasks:
        check_task(t, repos)
    RUNS.mkdir(exist_ok=True)
    results = RUNS / "results.csv"
    done = set()
    if results.exists():
        done = {(r["task_id"], r["arm"], r["rep"]) for r in csv.DictReader(results.open())}
    todo = [(t, arm, rep) for t, arm, rep in plan if (t["task_id"], arm, str(rep)) not in done]
    print(f"{len(plan)} runs planned, {len(todo)} to do")
    if a.dry_run:
        for t, arm, rep in todo:
            print(t["task_id"], arm, rep)
        return

    root = work_root()
    new_file = not results.exists()
    with results.open("a", newline="") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS, lineterminator="\n")
        if new_file:
            w.writeheader()
        for i, (t, arm, rep) in enumerate(todo, 1):
            print(f"[{i}/{len(todo)}] {t['task_id']} arm {arm} rep {rep}", flush=True)
            with tempfile.TemporaryDirectory(prefix="run-", dir=root, ignore_cleanup_errors=True) as tmp:
                w.writerow(run_one(Path(tmp) / "tree", t, arm, rep, a.model, repos, a.permission_mode))
                f.flush()


if __name__ == "__main__":
    main()
