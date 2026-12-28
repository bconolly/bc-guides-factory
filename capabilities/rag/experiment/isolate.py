"""What keeps a run apart from the answer, using the shared shell guards in capabilities/_lib and replay.sh."""
from __future__ import annotations

import os
import re
import shutil
import subprocess
from pathlib import Path

LIB = Path(__file__).resolve().parents[2] / "_lib"
REPLAY = LIB.parent / "benchmark/replay.sh"
WORK_ROOT_SCRIPT = '''source "$1"
factory=$(resolve "$2") || exit 2
case "$EVAL_ROOT" in /*) ;; *) refuse "the eval root must be an absolute path" ;; esac
root=$(resolve "$EVAL_ROOT/rag-experiment") || exit 2
check_root_dir "$root" "the work root"
printf %s "$root"'''


def shared(script: str, *args: object) -> bytes:
    r = subprocess.run(["bash", "-c", script, "_", *map(str, args)], capture_output=True)
    if r.returncode:
        raise RuntimeError(r.stderr.decode(errors="replace").strip() or f"a shared shell helper exited {r.returncode}")
    return r.stdout


def git(repo: Path | str, *args: str) -> bytes:
    return shared('source "$1"; shift; gitx "$@"', LIB / "git-safe.sh", "-C", repo,
                  "-c", "user.name=experiment", "-c", "user.email=experiment@invalid", *args)


def manifest_re() -> re.Pattern:
    return re.compile(shared('source "$1"; printf %s "$GRADE_MANIFEST_RE"', LIB / "git-safe.sh").decode())


def run_cap() -> float:
    return float(shared('source "$1"; printf %s "$SPEND_RUN_CAP_USD"', LIB / "spend.sh"))


def work_root(factory: Path) -> Path:
    root = Path(shared(WORK_ROOT_SCRIPT, REPLAY, factory).decode())
    root.mkdir(parents=True, exist_ok=True)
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


def lay(repo: str, commit: str, tree: Path, wanted) -> None:
    for name in git(repo, "ls-tree", "-r", "-z", "--name-only", commit).decode().split("\0"):
        if name and wanted(name):
            put(tree, name, git(repo, "cat-file", "blob", f"{commit}:{name}"))


def reset_for_grading(repo: str, commit: str, tree: Path) -> None:
    """Leaves only the finished commit's build and test settings, and no links."""
    pattern = manifest_re()
    for folder, dirs, files in os.walk(tree):
        for name in dirs + files:
            path = Path(folder, name)
            if path.is_symlink() or (name in files and pattern.search(path.relative_to(tree).as_posix())):
                path.unlink()
    lay(repo, commit, tree, pattern.search)
