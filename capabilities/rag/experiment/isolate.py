"""What keeps a run apart from the answer, using the shared shell guards in capabilities/_lib and replay.sh."""
from __future__ import annotations

import contextlib
import os
import pwd
import re
import shutil
import signal
import stat
import subprocess
import time
from pathlib import Path

LIB = Path(__file__).resolve().parents[2] / "_lib"
REPLAY = LIB.parent / "benchmark/replay.sh"
WORK_ROOT_SCRIPT = '''source "$1"
factory=$(resolve "$2") || exit 2
root=$(resolve "$EVAL_ROOT/rag-experiment") || exit 2
check_root_dir "$root" "the work root"
printf %s "$root"'''
CLAUDE_ENV_SCRIPT = '''source "$1"
claude_env "$2" || exit 1
printf '%s\\0' "${CLAUDE_ENV[@]}"'''
GRADE_ENV_SCRIPT = '''ARMATURE_PASS_ENV=$3
source "$1"
grade_env "$2" || exit 1
printf '%s\\0' "${GRADE_ENV[@]}"'''
MODEL_PREFIXES = ("ANTHROPIC_", "CLAUDE_")
TOOLCHAIN_HOMES = ("CARGO_HOME", "RUSTUP_HOME")
SHARED_TEMPS = (Path("/tmp"), Path("/var/tmp"), Path("/dev/shm"))
KILL_PYTHON, FIND = "/usr/bin/python3", "/usr/bin/find"
KILL_ALL = '''import os, signal, sys
uid = int(sys.argv[1])
capabilities = int(open("/proc/self/status").read().split("CapEff:")[1].split()[0], 16)
if uid == 0 or os.getuid() != uid or os.geteuid() != uid or capabilities:
    sys.exit(3)
try:
    os.kill(-1, signal.SIGKILL)
except ProcessLookupError:
    pass
'''
CHECKS = ("test", "sudo")
PROBE_TIMEOUT, KILL_TIMEOUT, SWEEP_TIMEOUT = 300, 30, 300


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
    if not root.is_dir():
        root.mkdir(parents=True)
        root.chmod(0o711)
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
    """Leaves only the finished commit's build and test settings, no links and nothing built."""
    pattern = manifest_re()
    names = git(repo, "ls-tree", "-r", "-z", "--name-only", commit).decode().split("\0")
    sources = {parent.as_posix() for name in names for parent in Path(name).parents}
    for folder, dirs, files in os.walk(tree):
        for name in list(dirs):
            path = Path(folder, name)
            if name == "target" and not path.is_symlink() and path.relative_to(tree).as_posix() not in sources:
                shutil.rmtree(path)
                dirs.remove(name)
        for name in dirs + files:
            path = Path(folder, name)
            if path.is_symlink() or (name in files and pattern.search(path.relative_to(tree).as_posix())):
                path.unlink()
    lay(repo, commit, tree, pattern.search)


def agent_account(name: str) -> pwd.struct_passwd:
    try:
        return pwd.getpwnam(name)
    except KeyError:
        raise RuntimeError(f"Refusing: no user named {name}") from None


def as_user(account: pwd.struct_passwd) -> dict:
    """The Popen arguments that start a process as that user."""
    return {"user": account.pw_uid, "group": account.pw_gid,
            "extra_groups": os.getgrouplist(account.pw_name, account.pw_gid)}


def give_to(account: pwd.struct_passwd, folder: Path) -> None:
    inside = [Path(d, n) for d, dirs, files in os.walk(folder) for n in dirs + files]
    for path in (folder, *inside):
        os.lchown(path, account.pw_uid, account.pw_gid)


def owner(path: Path) -> int:
    return path.lstat().st_uid


def processes_of(uid: int) -> list[int]:
    found = []
    for entry in Path("/proc").iterdir():
        if not entry.name.isdigit():
            continue
        with contextlib.suppress(OSError):
            fields = dict(line.split(":", 1) for line in (entry / "status").read_text().splitlines() if ":" in line)
            if str(uid) in fields["Uid"].split() and not fields["State"].strip().startswith("Z"):
                found.append(int(entry.name))
    return found


def run_as(account: pwd.struct_passwd, cmd: list[str], timeout: float) -> int:
    """Runs one of the runner's own helpers as the agent user. Negative status: a signal ended it."""
    try:
        return subprocess.run(cmd, cwd="/", env={}, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, timeout=timeout, **as_user(account)).returncode
    except (OSError, subprocess.SubprocessError) as error:
        raise RuntimeError(f"Stopping: the helper {cmd[0]} did not run as {account.pw_name}: {error}") from None


def kill_processes(account: pwd.struct_passwd) -> None:
    """One kill(-1) in the kernel, as the agent user: a scan misses a process that keeps forking and exiting."""
    if account.pw_uid == 0:
        raise RuntimeError("Refusing to kill the processes of root")
    for _ in range(100):
        code = run_as(account, [KILL_PYTHON, "-I", "-c", KILL_ALL, str(account.pw_uid)], KILL_TIMEOUT)
        if code > 0:
            raise RuntimeError(f"Stopping: the kill helper failed with exit {code}")
        if code == 0 and not processes_of(account.pw_uid):
            return
        time.sleep(0.05)
    raise RuntimeError("processes of the agent user are still running")


def probe(account: pwd.struct_passwd, *cmd: str, env: dict | None = None, cwd: Path | str = "/") -> bool:
    """Whether the command succeeds when the agent user runs it. For a check, "no" means safe, so it must have run."""
    env = env or {"PATH": os.defpath, "HOME": account.pw_dir}
    try:
        return subprocess.run(cmd, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, timeout=PROBE_TIMEOUT, **as_user(account)).returncode == 0
    except FileNotFoundError:
        return False
    except (OSError, subprocess.TimeoutExpired) as error:
        if cmd[0] in CHECKS:
            raise RuntimeError(f"Refusing: could not check `{' '.join(cmd)}` as {account.pw_name}: {error}") from None
        return False


def require(account: pwd.struct_passwd, what: str, cmd: list[str], env: dict, cwd: Path) -> None:
    if not probe(account, *cmd, env=env, cwd=cwd):
        raise RuntimeError(f"Refusing: {account.pw_name} cannot run {what}, so paid runs would fail")


def owned(uid: int) -> list[Path]:
    """What the user owns in the shared temp folders, parents first. Never follows a link."""
    found = []
    for top in SHARED_TEMPS:
        for folder, dirs, files in os.walk(top):
            for name in dirs + files:
                with contextlib.suppress(FileNotFoundError):
                    if owner(Path(folder, name)) == uid:
                        found.append(Path(folder, name))
    return found


def sweep(account: pwd.struct_passwd) -> None:
    """Deletes as the agent user, so a folder swapped for a link reaches nothing that user could not."""
    uid = account.pw_uid
    if uid == 0:
        raise RuntimeError("Refusing to remove the files of root")
    if owned(uid):
        run_as(account, [FIND, *map(str, SHARED_TEMPS), "-xdev", "-mindepth", "1", "-uid", str(uid), "-delete"],
               SWEEP_TIMEOUT)
    left = owned(uid)
    if left:
        raise RuntimeError(f"Stopping: could not remove {left[0]}, left by the agent user. Remove it before another run")


def clean_up(account: pwd.struct_passwd) -> None:
    kill_processes(account)
    sweep(account)


def git_dirs(path: Path) -> list[Path]:
    out = git(path, "rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir")
    return list(dict.fromkeys(Path(line) for line in out.decode().splitlines()))


def protected_paths(tasks: Path, runs: Path, factory: Path, repos: dict) -> list[Path]:
    """Everything that holds the answer or the results."""
    paths = [tasks, runs]
    if os.path.lexists(factory / ".git"):
        paths += git_dirs(factory)
    for repo in map(Path, repos.values()):
        if not repo.is_absolute():
            raise RuntimeError(f"Refusing: a path in repos.env is not absolute: {repo}")
        paths.append(repo)
        if repo.exists():
            paths += git_dirs(repo)
    return paths


def check_agent(name: str, protected: list[Path], root: Path) -> pwd.struct_passwd:
    if os.geteuid() != 0:
        raise RuntimeError("Refusing: start paid runs as root, so that they can switch to --agent-user")
    account = agent_account(name)
    if account.pw_uid == 0 or 0 in os.getgrouplist(name, account.pw_gid):
        raise RuntimeError(f"Refusing: {name} is root or in its group")
    if processes_of(account.pw_uid):
        raise RuntimeError(f"Refusing: {name} has processes running, which a run would kill. Use a user kept for runs")
    if not probe(account, "test", "-x", str(root)):
        raise RuntimeError(f"Refusing: {name} cannot reach the work root {root}. Set ARMATURE_EVAL_ROOT")
    if probe(account, "test", "-w", str(root)):
        raise RuntimeError(f"Refusing: {name} can write the work root {root}")
    left = owned(account.pw_uid)
    if left:
        raise RuntimeError(f"Refusing: {name} already owns {left[0]}. Remove it, as runs delete what that user owns there")
    if probe(account, "sudo", "-n", "-l"):
        raise RuntimeError(f"Refusing: {name} can use sudo without a password")
    for variable in TOOLCHAIN_HOMES:
        copy = os.environ.get(variable)
        if copy and not (os.path.isabs(copy) and os.path.isdir(copy)):
            raise RuntimeError(f"Refusing: {variable} must be the absolute path of a folder: {copy}")
        if copy and probe(account, "test", "-w", copy):
            raise RuntimeError(f"Refusing: {name} can write {copy} ({variable}), so one run could change the next")
    for path in protected:
        if probe(account, "test", "-r", str(path)) or probe(account, "test", "-x", str(path)):
            raise RuntimeError(f"Refusing: {name} can read {path}. Remove that access and start again")
    return account


def shell_env(script: str, *args: object) -> dict[str, str]:
    return dict(pair.split("=", 1) for pair in shared(script, *args).decode().split("\0") if pair)


def identity(account: pwd.struct_passwd) -> dict[str, str]:
    return {"USER": account.pw_name, "LOGNAME": account.pw_name, "SHELL": account.pw_shell}


def claude_environment(tree: Path, account: pwd.struct_passwd, folder: Path) -> dict[str, str]:
    """A new HOME and TMPDIR in `folder`, so that one run leaves nothing for the next."""
    env = shell_env(CLAUDE_ENV_SCRIPT, LIB / "claude-run.sh", tree)
    for name in ("XDG_CONFIG_HOME", "XDG_DATA_HOME"):
        env.pop(name, None)
    home, tmp = folder / "home", folder / "tmp"
    home.mkdir(parents=True)
    tmp.mkdir()
    return {**env, **identity(account), "HOME": str(home), "TMPDIR": str(tmp), "CLAUDE_CODE_TMPDIR": str(tmp)}


def grade_environment(folder: Path, account: pwd.struct_passwd) -> dict[str, str]:
    """grade_env refuses proxy names, but grading fetches crates, so listed proxies are added after it."""
    listed = os.environ.get("ARMATURE_PASS_ENV", "").split()
    proxies = [n for n in listed if n.lower().endswith("_proxy")]
    names = [n for n in listed if n not in proxies and not n.startswith(MODEL_PREFIXES)]
    env = shell_env(GRADE_ENV_SCRIPT, LIB / "grade-env.sh", folder, " ".join(names))
    env.update({n: os.environ[n] for n in [*proxies, *TOOLCHAIN_HOMES] if os.environ.get(n)})
    return {**env, **identity(account), "CARGO_TARGET_DIR": str(folder / "target")}


def stage_hidden(tdir: Path, dest: Path) -> None:
    dest.mkdir()
    shutil.copy(tdir / "hidden_tests.sh", dest)
    if (tdir / "hidden").is_dir():
        shutil.copytree(tdir / "hidden", dest / "hidden")
    for path in (dest, *dest.rglob("*")):
        path.chmod(0o755 if path.is_dir() else 0o644)


def read_regular(path: Path) -> bytes:
    """A file a run could have replaced: never follows a link or waits on a pipe."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError:
        return b""
    with os.fdopen(fd, "rb") as f:
        return f.read() if stat.S_ISREG(os.fstat(fd).st_mode) else b""
