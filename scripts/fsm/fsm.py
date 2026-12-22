"""State machine engine. Usage:
  fsm.py init                                  create the database (the only way it is created)
  fsm.py add <machine> <id> [--role <role>]    register an item in the table's initial state
  fsm.py transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value ...]
  fsm.py export [--out <file>]                 write the history as JSONL (default docs/plan/fsm-history.jsonl)
  fsm.py verify [--in <file>] [--base <git-ref>]  check the chain, the export, every move and every stored state
  fsm.py rebuild [--in <file>]                 recreate a missing database from a verified export
  fsm.py progress [--out <file>]               print (or write) the task rows for docs/plan/progress.md
  fsm.py state <machine>                       one short line per item that is not in a terminal state
  fsm.py import-progress [--in <file>]         once, into a new database: record the rows of an old progress file
  fsm.py import-progress --add-missing <commit> --role owner --attr quote=<words>
                                               append only the rows of docs/plan/progress.md at <commit> that the record lacks
  fsm.py check                                 verify, and require progress.md to equal the view generated from the database

Why this exists: the table in docs/machines/<machine>.json is the only source of truth, so every
move goes through here, is checked against it, and is recorded in one SQLite transaction (the
state row and an append-only history row), or not at all.

Safety rules: every argument is checked with a strict full-match pattern before use, SQL uses bound
parameters only, nothing is run through a shell or evaluated, and a refused call changes nothing.
Each event accepts only the attrs its guards read or record, a verdict or quote only from the roles that
own it, and the review turn is counted from history, never taken from the caller.
Each reviewer's head is kept under its own key, so reviewers_done can check the two agree.
Tamper evidence: each history row stores prev_hash and hash, where hash is SHA-256 over the compact JSON
array [seq, ts, machine, item, event, from_state, to_state, role, note, attrs, prev_hash] and the first
prev_hash is 64 zeros. A direct edit to the database file is still possible, but verify finds it by
recomputing every hash, replaying every row against the table (state continuity, event, target and role),
comparing the stored state with the replayed one, and comparing the database with the export file in the
working tree byte for byte. A history rewritten and re-hashed consistently, with the export regenerated, passes
that, so `verify --base <git-ref>` also requires the export committed at that ref to be a byte prefix of the
current one (a ref without the file is an empty history); run it in CI against the base of the change.
Verify is read-only and exits non-zero naming the first bad seq. Every write (add, transition) first replays the
whole history and refuses a database that fails. Rebuild refuses to overwrite any existing file, builds the new
database under a temporary name, verifies it and compares it with the export bytes, then links it into place.
Views: after the commit, every add and transition rewrites the export and progress.md. The export is always
rewritten. progress.md is rewritten only when the live progress hook accepts the generated rows; a failed slice
whose fix task has no row yet is refused by the hook, so the call still succeeds and reports `view pending` on
stderr, progress.md keeps its last accepted text, and `check` fails with `view pending` until the fix row exists.
Adding missing rows: for the progress file of another branch, on the owner's say-so. It is read from a commit, never
from a file path, so an uncommitted file cannot be taken in. An item held by both must render as the same line, and
one that differs refuses the whole file, so the record is never overwritten from a file. The added rows go on the end
of the chain (and so of progress.md) as imported rows that record the source commit and the owner's quote, which is
what lets them follow rows the engine wrote; they are still accepted only for an item with no earlier row, and no
event takes either from a caller.
The schema version is PRAGMA user_version; any other version is refused.
Exit codes: 0 done, 1 refused (the reason is printed as `refused: ...`).
"""
import errno
import hashlib
import importlib.util
import json
import os
import re
import sqlite3
import stat
import shutil
import subprocess
import sys
import tempfile
from urllib.parse import quote
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
MACHINES = os.path.join(ROOT, "docs", "machines")
EXPORT_REL = "docs/plan/fsm-history.jsonl"
EXPORT_DEFAULT = os.path.join(ROOT, *EXPORT_REL.split("/"))
PROGRESS_REL = "docs/plan/progress.md"


def _load_lint():
    spec = importlib.util.spec_from_file_location("fsm_lint", os.path.join(HERE, "lint.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


LINT = _load_lint()
NAME, IDENT = LINT.NAME, LINT.IDENT
ITEM = re.compile(r"[A-Za-z0-9._-]{1,64}")
HEX40 = re.compile(r"[0-9a-f]{40}")
GIT_REF = re.compile(r"[A-Za-z0-9_][A-Za-z0-9._/~^-]{0,199}")
NOTE_MAX = 200
NOTE = re.compile(r"[\x20-\x7e]{0,%d}" % NOTE_MAX)
IMPORT_EVENTS = {"imported", "imported_more"}
IMPORT_ROLE = "owner"
PROGRESS_MACHINE = "task"
SLICE_MACHINE = "slice"
DAY = re.compile(r"[0-9]{2}/[0-9]{2}/[0-9]{4}")
HEX64 = re.compile(r"[0-9a-f]{64}")
STAMP = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
PATH_ARG = re.compile(r"[^\x00-\x1f\x7f]{1,4096}")
SQLITE_MAGIC = b"SQLite format 3\x00"
MAX_EXPORT_BYTES = 64 * 1024 * 1024
SECRET_PATTERNS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "secret-patterns.txt")
ENGINE_SHAPES = [re.compile(p) for p in (
    r"[A-Za-z0-9+/_=-]{32,}", r"gh[pousr]_", r"github_pat_", r"\bsk-", r"AKIA", r"xox[abprs]-",
    r"Bearer\s", r"-----BEGIN", r"https?://\S*\?")]
PROGRESS_HOOK = os.path.join(ROOT, ".claude", "hooks", "progress-check.sh")


def _closed_pattern():
    """The `closed:` list form, read from the progress hook so the hook stays the one place that defines the id
    token. A hook that is missing or has no token line gives a pattern that matches nothing, so no list is
    accepted without it."""
    try:
        with open(PROGRESS_HOOK, encoding="utf-8") as f:
            token = re.search(r'tok = "([^"]+)"', f.read()).group(1)
        return re.compile("none|%s(?:, %s)*" % (token, token))
    except (OSError, UnicodeError, AttributeError, re.error):
        return re.compile(r"(?!)")


CLOSED = _closed_pattern()
ATTRS = {
    "base": HEX40, "head": HEX40, "code": re.compile(r"PASS|CHANGES"),
    "sec": re.compile(r"PASS|CHANGES"), "turn": re.compile(r"[0-4]"), "quote": NOTE, "plan_hash": HEX40,
    "closed": CLOSED, "cause": ITEM,
}
DONE_ATTRS = {"closed", "cause"}
ADDED_ATTRS = {"added_from": HEX40, "added_quote": NOTE}
STORED_ATTRS = dict(ATTRS, code_head=HEX40, sec_head=HEX40, accepted=re.compile(r"yes"), **ADDED_ATTRS)
IMPORT_ATTRS = {"base", "turn", "head", "code", "sec", "quote", "accepted"} | DONE_ATTRS | set(ADDED_ATTRS)
IMPORT_SHAPE = {PROGRESS_MACHINE: ({"base", "turn"}, IMPORT_ATTRS), SLICE_MACHINE: ({"turn"}, {"turn", "quote"} | set(ADDED_ATTRS))}
ATTR_WRITERS = {"code": {"code-reviewer", "owner"}, "sec": {"security-reviewer", "owner"}, "quote": {"owner"}}
COUNTED_EVENTS = {"task": ("reviewers_done",), "slice": ("fix_round", "fix_round_4")}
COUNTS_FROM_ONE = {"slice"}
CLEARS_VERDICTS = {"reviewers_called", "changes", "changes_turn4"}
VERDICT_KEYS = ("code", "sec", "code_head", "sec_head")
DROPS_QUOTE = {"plan_changed"}
REVIEWER_HEAD = {"code_returned": "code_head", "security_returned": "sec_head"}
MISSING_DB = "database is missing; run fsm.sh init (new project) or fsm.sh rebuild"
EMPTY_DB = "database file is empty; new project: fsm.sh init; otherwise remove it and run fsm.sh rebuild"
SCHEMA_VERSION = 1
GENESIS = "0" * 64
HISTORY_FIELDS = ("seq", "ts", "machine", "item", "event", "from_state", "to_state", "role", "note", "attrs",
                  "prev_hash", "hash")
SCHEMA = """
CREATE TABLE state (machine TEXT NOT NULL, item TEXT NOT NULL, state TEXT NOT NULL,
  attrs TEXT NOT NULL, PRIMARY KEY (machine, item));
CREATE TABLE history (seq INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT NOT NULL,
  machine TEXT NOT NULL, item TEXT NOT NULL, event TEXT NOT NULL, from_state TEXT NOT NULL,
  to_state TEXT NOT NULL, role TEXT NOT NULL, note TEXT NOT NULL, attrs TEXT NOT NULL,
  prev_hash TEXT NOT NULL, hash TEXT NOT NULL);
CREATE TRIGGER history_no_update BEFORE UPDATE ON history
  BEGIN SELECT RAISE(ABORT, 'history is append-only'); END;
CREATE TRIGGER history_no_delete BEFORE DELETE ON history
  BEGIN SELECT RAISE(ABORT, 'history is append-only'); END;
PRAGMA user_version = %d;
""" % SCHEMA_VERSION


class Refused(Exception):
    pass


def check_text(text, pattern, label):
    """Full-match so a trailing newline cannot slip past a `$`-style anchor."""
    if not isinstance(text, str) or not pattern.fullmatch(text):
        raise Refused("%s has characters or a length that is not allowed" % label)
    return text


def shared_secret_shapes():
    """The patterns the installers also read. A file that is missing, unreadable or empty refuses every note, so a
    broken install never lets a secret through."""
    try:
        with open(SECRET_PATTERNS, encoding="ascii") as f:
            lines = [ln for ln in f.read().splitlines() if ln and not ln.startswith("#")]
        shapes = [re.compile(ln) for ln in lines]
    except (OSError, ValueError, re.error):
        raise Refused("the secret-pattern file cannot be read, so no note can be checked") from None
    if not shapes:
        raise Refused("the secret-pattern file holds no pattern, so no note can be checked")
    return shapes


def check_note(text, label="note"):
    """A note never holds a 40-character run, so no secret can hide in one; a commit id is only ever kept as the
    base or head attr, whose pattern admits nothing else."""
    check_text(text, NOTE, label)
    if any(p.search(text) for p in ENGINE_SHAPES + shared_secret_shapes()):
        raise Refused("%s looks like a token, key or presigned URL" % label)
    return text


ARITY = {"init": 0, "add": 2, "transition": 3, "show": 2, "export": 0, "verify": 0, "rebuild": 0, "progress": 0, "state": 1,
         "import-progress": 0, "check": 0}
FLAGS_FOR = {"init": (), "add": ("--role",), "transition": ("--role", "--note", "--attr"), "show": (),
             "export": ("--out",), "verify": ("--in", "--base"), "rebuild": ("--in",), "progress": ("--out",), "state": (),
             "import-progress": ("--in", "--add-missing", "--role", "--attr"), "check": ()}
USAGE = "usage: init | add <machine> <id> [--role <role>] | transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value] | export [--out <file>] | verify [--in <file>] [--base <git-ref>] | rebuild [--in <file>] | progress [--out <file>] | state <machine> | show <machine> <id> | import-progress [--in <file> | --add-missing <commit> --role owner --attr quote=<words>] | check"


def parse_args(argv):
    """Return a request dict; unknown or repeated flags are refused."""
    pos, flags, attrs, i = [], {}, {}, 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--role", "--note", "--attr", "--out", "--in", "--base", "--add-missing"):
            if i + 1 >= len(argv):
                raise Refused("%s needs a value" % arg)
            value, i = argv[i + 1], i + 2
            if arg == "--attr":
                key, sep, val = value.partition("=")
                if not sep or key not in ATTRS or key in attrs:
                    raise Refused("--attr must be key=value, with a known key given once")
                attrs[key] = check_note(val, "attr %s" % key) if key == "quote" else check_text(val, ATTRS[key], "attr %s" % key)
            elif arg in flags:
                raise Refused("%s given twice" % arg)
            else:
                flags[arg] = value
        elif arg.startswith("-"):
            raise Refused("unknown flag")
        else:
            pos, i = pos + [arg], i + 1
    cmd = pos[0] if pos else None
    adding = "--add-missing" in flags
    taken = {"transition": set(ATTRS), "import-progress": {"quote"} if adding else set()}.get(cmd, set())
    if cmd not in ARITY or len(pos) != ARITY[cmd] + 1 or set(flags) - set(FLAGS_FOR[cmd]) or set(attrs) - taken \
            or (adding and "--in" in flags) or (cmd == "import-progress" and "--role" in flags and not adding):
        raise Refused(USAGE)
    if cmd == "transition" and "--role" not in flags:
        raise Refused(USAGE)
    req = {"cmd": cmd, "attrs": attrs, "note": check_note(flags.get("--note", "")), "role": "none"}
    if "--role" in flags:
        req["role"] = check_text(flags["--role"], NAME, "role")
    for flag in ("--out", "--in"):
        if flag in flags:
            req["path"] = check_text(flags[flag], PATH_ARG, "path")
    if adding:
        req["commit"] = check_text(flags["--add-missing"], GIT_REF, "commit")
    if "--base" in flags:
        req["base"] = check_text(flags["--base"], GIT_REF, "base")
    if cmd in ("add", "transition", "state", "show"):
        req["machine"] = check_text(pos[1], NAME, "machine")
    if cmd in ("add", "transition", "show"):
        req["item"] = check_text(pos[2], ITEM, "id")
    if cmd == "transition":
        req["event"] = check_text(pos[3], IDENT, "event")
    return req


def load_table(machine):
    try:
        doc = LINT.read_table(os.path.join(MACHINES, machine + ".json"))
    except ValueError:
        raise Refused("unknown machine %r" % machine)
    problems = LINT.lint(doc)
    if problems or doc["machine"] != machine:
        raise Refused("machine table %r is invalid: %s" % (machine, "; ".join(problems) or "name mismatch"))
    unknown = {g for ev in doc["events"] for g in ev["guards"]} - set(GUARDS)
    if unknown:
        raise Refused("table names guards the engine does not implement: %s" % sorted(unknown))
    return doc


HEAD_CHECK_ALLOWED = frozenset({"docs/plan/progress.md", "docs/plan/deferred.md"})
HEAD_CHECK_MODES = frozenset({"000000", "100644"})
GIT_TIMEOUT = 30
GIT_BASE = ["git", "--no-replace-objects", "-c", "core.fsmonitor=false", "-c", "core.pager=cat", "--no-optional-locks"]
COMMIT_ID = re.compile(r"[0-9a-f]{40,64}")


def _git(*args):
    """The one place the engine runs git: an argument list and no shell, in the repository the tables belong to
    (ROOT), never the process's directory. A repository can configure a program to run on diff or status
    (external diff, fsmonitor), so those are switched off, and replace refs and grafts are ignored so a local
    `git replace` cannot change what a commit holds. Every GIT_* variable is dropped, because GIT_DIR and its
    kin would point git at another repository; only GIT_CEILING_DIRECTORIES is kept, since it can only narrow
    the search."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_") or k == "GIT_CEILING_DIRECTORIES"}
    env["GIT_NO_REPLACE_OBJECTS"] = "1"
    try:
        return subprocess.run(GIT_BASE + ["-C", ROOT, *args], capture_output=True, timeout=GIT_TIMEOUT, env=env)
    except (OSError, subprocess.SubprocessError):
        raise Refused("git could not be run, so the head cannot be checked") from None


def resolve_commit(ref):
    """The full commit id `ref` names, or None when git does not know it as a commit."""
    found = _git("rev-parse", "--verify", "--quiet", ref + "^{commit}")
    commit = found.stdout.decode("ascii", "replace").strip()
    return commit if found.returncode == 0 and COMMIT_ID.fullmatch(commit) else None


class Repo:
    """The port to the repository: the only place the engine learns what HEAD is. Both methods raise Refused
    when the answer cannot be had, so a guard never reads a failure as a pass. Each answer is a snapshot taken
    at the time of the move: HEAD can move afterwards, and the head check does not stop that."""

    def head(self):
        raise NotImplementedError

    def changes_since(self, base):
        """The (path, old mode, new mode) of each path that differs between base and HEAD; refuses unless base
        is a commit that HEAD descends from."""
        raise NotImplementedError


def only_allowed_changes(changes):
    """The build-slice skill's head check (SKILL.md, "Head check, before any done"): after the reviewed head only
    HEAD_CHECK_ALLOWED may change, and only as plain files, so a commit that turns one into a symlink or a
    submodule does not pass."""
    return all(p in HEAD_CHECK_ALLOWED and old in HEAD_CHECK_MODES and new in HEAD_CHECK_MODES
               for p, old, new in changes)


class GitRepo(Repo):
    """Reads HEAD and the changes since a base through _git."""

    def head(self):
        commit = resolve_commit("HEAD")
        if commit is None:
            raise Refused("git gave no commit id for HEAD")
        return commit

    def changes_since(self, base):
        if not HEX40.fullmatch(base):
            raise Refused("head is not a commit id")
        ancestor = _git("merge-base", "--is-ancestor", base, "HEAD")
        if ancestor.returncode == 1:
            raise Refused("head %s is not an ancestor of HEAD" % base[:12])
        if ancestor.returncode != 0:
            raise Refused("git could not answer (exit %d), so the head cannot be checked" % ancestor.returncode)
        out = _git("diff", "--raw", "-z", "--no-renames", "--no-ext-diff", "--no-textconv", base, "HEAD", "--")
        if out.returncode != 0:
            raise Refused("git could not answer (exit %d), so the head cannot be checked" % out.returncode)
        parts = out.stdout.split(b"\0")
        changes = []
        for meta, path in zip(parts[0::2], parts[1::2]):
            fields = meta.decode("ascii", "replace").lstrip(":").split()
            if len(fields) != 5:
                raise Refused("git gave a change line that cannot be read")
            changes.append((path.decode("utf-8", "replace"), fields[0], fields[1]))
        if len(parts) % 2 != 1 or parts[-1]:
            raise Refused("git gave a change line that cannot be read")
        return changes


def _owner_quote(c):
    return c["role"] == "owner" and bool(c["given"].get("quote"))


def _plan_hash_differs(c):
    """A plan_changed with the hash already recorded is not a change, so it must not move the plan to stale."""
    given = c["given"].get("plan_hash")
    return given is not None and given != c["stored"].get("plan_hash")


GUARDS = {
    "plan_hash_is_40_hex": lambda c: "plan_hash" in c["given"],
    "plan_hash_differs": _plan_hash_differs,
    "base_is_40_hex": lambda c: "base" in c["attrs"],
    "head_is_40_hex": lambda c: "head" in c["given"],
    "head_is_current": lambda c: c["given"].get("head") is not None and c["given"]["head"] == c["repo"].head(),
    "head_changes_allowed": lambda c: c["given"].get("head") is not None
        and only_allowed_changes(c["repo"].changes_since(c["given"]["head"])),
    "turn_is_3": lambda c: c["turn"] == 3,
    "turn_is_4": lambda c: c["turn"] == 4,
    "turn_at_most_2": lambda c: c["turn"] <= 2,
    "turn_at_most_3": lambda c: c["turn"] <= 3,
    "turn_at_most_4_or_owner_quote": lambda c: c["turn"] <= 3 or (c["turn"] == 4 and _owner_quote(c)),
    "owner_quote": _owner_quote,
    "code_verdict_given": lambda c: "code" in c["given"],
    "sec_verdict_given": lambda c: "sec" in c["given"],
    "both_verdicts_recorded": lambda c: "code" in c["attrs"] and "sec" in c["attrs"]
        and c["attrs"].get("code_head") == c["attrs"].get("sec_head") == c["given"].get("head") is not None,
    "code_pass": lambda c: c["attrs"].get("code") == "PASS",
    "sec_pass": lambda c: c["attrs"].get("sec") == "PASS",
    "head_unchanged": lambda c: c["given"].get("head") is not None and c["given"]["head"] == c["stored"].get("head"),
}
GUARD_INPUTS = {
    "base_is_40_hex": {"base"}, "head_is_40_hex": {"head"}, "head_unchanged": {"head"},
    "head_is_current": {"head"}, "head_changes_allowed": {"head"},
    "turn_is_3": {"turn"}, "turn_is_4": {"turn"}, "turn_at_most_2": {"turn"}, "turn_at_most_3": {"turn"}, "turn_at_most_4_or_owner_quote": {"turn", "quote"},
    "owner_quote": {"quote"}, "plan_hash_is_40_hex": {"plan_hash"}, "plan_hash_differs": {"plan_hash"}, "both_verdicts_recorded": set(), "code_verdict_given": {"code"}, "sec_verdict_given": {"sec"}, "code_pass": set(), "sec_pass": set(),
}
assert set(GUARDS) == set(GUARD_INPUTS)


def db_path():
    path = os.environ.get("FSM_DB")
    if path:
        return path
    try:
        out = subprocess.run(["git", "rev-parse", "--absolute-git-dir"], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        out = None
    if out is None or out.returncode != 0 or not out.stdout.strip():
        raise Refused("not in a git repository and FSM_DB is not set, so there is no place for the database")
    return os.path.join(out.stdout.strip(), "fsm.db")


def _open_regular(path, label):
    """Open without following a link or blocking on a FIFO, then check the descriptor itself, so a swap
    after the check cannot change what was checked. Returns (fd, fstat); the caller closes the fd.
    A missing file raises FileNotFoundError."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        raise
    except OSError as exc:
        what = "is a symlink" if exc.errno == errno.ELOOP else "cannot be opened (%s)" % exc.strerror
        raise Refused("%s path %s" % (label, what))
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode):
        os.close(fd)
        raise Refused("%s path is not a regular file" % label)
    return fd, info


def _inspect_file(path, label, readonly=True):
    """Returns (size, first 16 bytes); (0, b"") when absent."""
    try:
        fd, info = _open_regular(path, label)
    except FileNotFoundError:
        return 0, b""
    try:
        if not readonly and info.st_size:
            os.fchmod(fd, 0o600)
        return info.st_size, os.read(fd, 16)
    finally:
        os.close(fd)


def open_db(path, create=False, readonly=False):
    """Open the database; only `init` (create=True) may create it, so a lost file is never silently restarted.
    A read-only open never writes, and any schema version but the current one is refused."""
    try:
        size, magic = _inspect_file(path, "database", readonly)
        if size == 0 and not create:
            raise Refused(EMPTY_DB if os.path.lexists(path) else MISSING_DB)
        if size and magic != SQLITE_MAGIC:
            raise Refused("database file is corrupt (not a SQLite file)")
        if not size:
            os.makedirs(os.path.dirname(os.path.abspath(path)), mode=0o700, exist_ok=True)
            os.close(os.open(path, os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW, 0o600))
        target = "file:%s?mode=ro" % quote(os.path.abspath(path)) if readonly else path
        conn = sqlite3.connect(target, timeout=5, isolation_level=None, uri=readonly)
        if readonly:
            conn.execute("PRAGMA trusted_schema=OFF")
        if not size:
            conn.executescript(SCHEMA)
        version = conn.execute("PRAGMA user_version").fetchone()[0]
        if version != SCHEMA_VERSION:
            conn.close()
            raise Refused("database schema version %d is not supported (expected %d); keep a copy, remove it and run fsm.sh rebuild"
                          % (version, SCHEMA_VERSION))
        return conn
    except (OSError, sqlite3.Error) as exc:
        raise Refused("database is missing, unreadable, corrupt or not writable: %s" % exc)


def _now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def row_hash(row):
    """SHA-256 over a JSON array, so no field value can shift into its neighbour."""
    body = [row[k] for k in HISTORY_FIELDS[:10]] + [row["prev_hash"]]
    return hashlib.sha256(json.dumps(body, separators=(",", ":")).encode("utf-8")).hexdigest()


def _insert_row(conn, row):
    conn.execute("INSERT INTO history (%s) VALUES (%s)" % (", ".join(HISTORY_FIELDS), ", ".join("?" * len(HISTORY_FIELDS))),
                 [row[k] for k in HISTORY_FIELDS])


def _record(conn, doc, item, event, old, new, role, note, attrs):
    """Write the state row and one chained history row; the caller owns the transaction. The whole database is
    replayed first, so a new row never chains onto a tampered history or state."""
    check_database(conn)
    blob = json.dumps(attrs, sort_keys=True)
    conn.execute("INSERT INTO state (machine, item, state, attrs) VALUES (?, ?, ?, ?) "
                 "ON CONFLICT (machine, item) DO UPDATE SET state = excluded.state, attrs = excluded.attrs",
                 (doc["machine"], item, new, blob))
    last = conn.execute("SELECT seq, hash FROM history ORDER BY seq DESC LIMIT 1").fetchone()
    row = {"seq": last[0] + 1 if last else 1, "ts": _now(), "machine": doc["machine"], "item": item, "event": event,
           "from_state": old, "to_state": new, "role": role, "note": note, "attrs": blob,
           "prev_hash": last[1] if last else GENESIS}
    row["hash"] = row_hash(row)
    _insert_row(conn, row)
    return row["seq"]


def _atomic(conn, work):
    conn.execute("BEGIN IMMEDIATE")
    try:
        result = work()
        conn.execute("COMMIT")
        return result
    except BaseException:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise


def register(conn, doc, item, role):
    def work():
        if conn.execute("SELECT 1 FROM state WHERE machine = ? AND item = ?", (doc["machine"], item)).fetchone():
            raise Refused("%s %s is already registered" % (doc["machine"], item))
        _record(conn, doc, item, "add", "-", doc["initial"], role, "", {})
        return "%s %s: registered at %s" % (doc["machine"], item, doc["initial"])
    return _atomic(conn, work)


def _stored_attrs(blob, item):
    try:
        stored = json.loads(blob)
    except ValueError:
        stored = None
    if not isinstance(stored, dict):
        raise Refused("recorded attrs for %s are corrupt" % item)
    return stored


def closed_problem(value, turn):
    """Why a closed: list cannot sit on a done row of this turn, or None. The form is the hook's; a token names a
    review turn no later than the row's, and an owner-accepted one names the row's own."""
    if not CLOSED.fullmatch(value):
        return "must be none or ids like code-1@2f"
    for token in value.split(", "):
        at = int(token.partition("@")[2][:-1]) if token != "none" else 0
        if at > turn or (token.endswith("a") and at != turn):
            return "turn is above the row turn %d, or an a is not at it" % turn
    return None


def _check_given(ev, role, given, turn, terminal):
    """Allowed attrs come from GUARD_INPUTS: guards that only read a verdict allow none, so a stored verdict
    is written only by the event that records both. Refuse attrs the event does not take, verdicts and quotes from the wrong role, and a made-up turn.
    The events that end in a terminal state also take the closing fields of a done row."""
    allowed = set().union(*(GUARD_INPUTS[g] for g in ev["guards"])) | (DONE_ATTRS if ev["to"] in terminal else set())
    for key, val in given.items():
        if key not in allowed:
            raise Refused("attr %s is not accepted by event %r" % (key, ev["event"]))
        if key in ATTR_WRITERS and role not in ATTR_WRITERS[key]:
            raise Refused("role %r may not write attr %s" % (role, key))
    if "turn" in given and int(given["turn"]) != turn:
        raise Refused("the turn is counted by the engine (%d), not supplied" % turn)
    problem = closed_problem(given["closed"], turn) if "closed" in given else None
    if problem:
        raise Refused("closed turn: %s" % problem)


def _reviews_before_import(conn, machine, item):
    """The engine counts reviews it saw; an imported item arrived with its turn already counted, so the turns
    counted before the import are added, and the guards then agree with the turn that is shown. An item
    imported while a review is still open has had one review fewer than its turn."""
    row = conn.execute("SELECT to_state, attrs FROM history WHERE machine = ? AND item = ? AND event = 'imported'",
                       (machine, item)).fetchone()
    if row is None:
        return 0
    try:
        turn = int(_stored_attrs(row[1], item)["turn"])
    except (KeyError, ValueError):
        raise Refused("the imported row of %s is corrupt" % item)
    return max(0, turn - (row[0] in IN_REVIEW_STATES))


def _event_count(conn, machine, item, events):
    """How many times the item has fired any of these events: the review turns of a task, the fix rounds of a slice."""
    marks = ", ".join("?" * len(events))
    return conn.execute("SELECT COUNT(*) FROM history WHERE machine = ? AND item = ? AND event IN (%s)" % marks,
                        (machine, item) + tuple(events)).fetchone()[0]


def _rounds_done(conn, machine, item):
    """The reviews of a task, or the fix rounds of a slice: those counted before an import and those seen since."""
    return _reviews_before_import(conn, machine, item) + _event_count(conn, machine, item, COUNTED_EVENTS.get(machine, ()))


def transition(conn, doc, item, event, role, note, given, repo):
    """Check and apply one move inside one transaction; any refusal rolls back."""
    def work():
        row = conn.execute("SELECT state, attrs FROM state WHERE machine = ? AND item = ?", (doc["machine"], item)).fetchone()
        if row is None:
            raise Refused("%s %r is not registered; run fsm.sh add %s %s" % (doc["machine"], item, doc["machine"], item))
        current, stored = row[0], _stored_attrs(row[1], item)
        stored.pop("turn", None)
        if current not in doc["states"]:
            raise Refused("recorded state %r is not in the table" % current)
        ev = next((e for e in doc["events"] if e["from"] == current and e["event"] == event), None)
        if ev is None:
            raise Refused("event %r is not allowed from state %r" % (event, current))
        if role not in ev["roles"]:
            raise Refused("role %r may not fire %r" % (role, event))
        first = current == doc["initial"] or doc["machine"] in COUNTS_FROM_ONE
        turn = _rounds_done(conn, doc["machine"], item) + first
        _check_given(ev, role, given, turn, doc["terminal"])
        if event in CLEARS_VERDICTS:
            stored = {k: v for k, v in stored.items() if k not in VERDICT_KEYS}
        if event in DROPS_QUOTE:
            stored.pop("quote", None)
        merged = dict(stored, **{k: v for k, v in given.items() if k != "turn"})
        if event in REVIEWER_HEAD:
            if "head" in given:
                merged[REVIEWER_HEAD[event]] = merged.pop("head")
            if "head" in stored:
                merged["head"] = stored["head"]
        ctx = {"attrs": merged, "given": given, "stored": stored, "role": role, "turn": turn, "repo": repo}
        unmet = [g for g in ev["guards"] if not GUARDS[g](ctx)]
        if unmet:
            raise Refused("guard not met: %s" % ", ".join(unmet))
        seq = _record(conn, doc, item, event, current, ev["to"], role, note, merged)
        return "%s %s: %s -> %s (history #%d)" % (doc["machine"], item, current, ev["to"], seq)
    return _atomic(conn, work)


def _check_row_shape(row):
    if not isinstance(row, dict) or set(row) != set(HISTORY_FIELDS):
        raise Refused("row does not have exactly the history fields")
    if type(row["seq"]) is not int or any(not isinstance(row[k], str) for k in HISTORY_FIELDS[1:]):
        raise Refused("row has a field of the wrong type")
    for key, pattern in (("ts", STAMP), ("machine", NAME), ("item", ITEM), ("event", IDENT), ("role", NAME),
                         ("prev_hash", HEX64), ("hash", HEX64)):
        check_text(row[key], pattern, key)
    check_note(row["note"])


def can_finish(state, attrs, held_state, held_attrs, held_turn, terminal):
    """Whether an imported row may finish an item the record holds unfinished, one rule for the importer and the
    replay. The progress hook takes a done row with no verdicts once the owner is quoted, so what the engine's own
    routes to done record is asked for here: the same base, a head, both verdicts, an owner acceptance unless both
    passed, and a turn neither below the record's nor before any build."""
    accepted = attrs.get("accepted") == "yes" and bool(attrs.get("quote", "").strip())
    return (state in terminal and held_state not in terminal
            and "base" in held_attrs and attrs.get("base") == held_attrs["base"]
            and {"head", "code", "sec"} <= set(attrs)
            and (attrs["code"] == attrs["sec"] == "PASS" or accepted)
            and int(attrs.get("turn", "0")) >= max(1, held_turn))


def _finishes(row, cur, attrs, doc, earlier):
    """The one case where an item with earlier rows takes another imported row."""
    if row["machine"] != PROGRESS_MACHINE or row["from_state"] != cur[0] or not set(ADDED_ATTRS) <= set(attrs) <= IMPORT_ATTRS:
        return False
    turn = summarize(earlier, PROGRESS_MACHINE)[row["item"]]["turn"]
    return can_finish(row["to_state"], attrs, cur[0], json.loads(cur[1]), turn, doc["terminal"])


def _check_import_row(row, cur, attrs, doc, seen):
    """Imported rows come from outside the table, so they are only believed at the very start of the history, or
    later when they record their source commit and the owner's quote, and then only for an item with no earlier
    row or to finish an unfinished one. A first row names a state of the table and carries the base and turn of the
    old progress row (a slice row, its turn only, and its date as the note); a continuation only extends the note
    of the item whose row came just before."""
    if row["role"] != IMPORT_ROLE:
        raise Refused("an imported row must carry the role %s" % IMPORT_ROLE)
    if seen["live"] and not set(ADDED_ATTRS) <= set(attrs):
        raise Refused("an imported row cannot follow a row the engine wrote")
    last = seen["earlier"][-1] if seen["earlier"] else None
    if row["event"] == "imported" and cur is not None:
        ok = _finishes(row, cur, attrs, doc, seen["earlier"])
    elif row["event"] == "imported":
        needed, allowed = IMPORT_SHAPE[row["machine"]]
        ok = (row["from_state"] == "-" and row["to_state"] in doc["states"]
              and needed <= set(attrs) <= allowed
              and (row["machine"] != SLICE_MACHINE
                   or (DAY.fullmatch(row["note"]) is not None and slice_row_ok(row["to_state"], attrs))))
    else:
        ok = (cur is not None and row["machine"] != SLICE_MACHINE and row["from_state"] == row["to_state"] == cur[0] and row["attrs"] == cur[1]
              and last["event"] in IMPORT_EVENTS and last["item"] == row["item"])
    if not ok:
        raise Refused("%s is not a valid imported row here" % row["event"])


def _check_row_move(row, states, tables, seen):
    """The row must be a move the table allows from the state the earlier rows left this item in."""
    if row["event"] in IMPORT_EVENTS and row["machine"] not in IMPORT_SHAPE:
        raise Refused("an imported row must be for the %s or %s machine" % (PROGRESS_MACHINE, SLICE_MACHINE))
    doc = tables.get(row["machine"]) or tables.setdefault(row["machine"], load_table(row["machine"]))
    key, cur = (row["machine"], row["item"]), states.get((row["machine"], row["item"]))
    try:
        attrs = json.loads(row["attrs"])
    except ValueError:
        attrs = None
    if not isinstance(attrs, dict):
        raise Refused("attrs are not a JSON object")
    for name, val in attrs.items():
        if name not in STORED_ATTRS:
            raise Refused("attr %s is not one the engine records" % name)
        check_text(val, STORED_ATTRS[name], "attr %s" % name)
        if name in ("quote", "added_quote"):
            check_note(val, "attr %s" % name)
    if row["event"] in IMPORT_EVENTS:
        _check_import_row(row, cur, attrs, doc, seen)
        return
    if row["event"] == "add":
        if cur is not None or (row["from_state"], row["to_state"]) != ("-", doc["initial"]) or attrs:
            raise Refused("add is not a first registration at the initial state")
        return
    ev = next((e for e in doc["events"] if e["from"] == row["from_state"] and e["event"] == row["event"]), None)
    if cur is None or cur[0] != row["from_state"]:
        raise Refused("item is not in state %r here" % row["from_state"])
    if ev is None or ev["to"] != row["to_state"] or row["role"] not in ev["roles"]:
        raise Refused("event %r by %r to %r is not in the table" % (row["event"], row["role"], row["to_state"]))
    if key not in states:
        raise Refused("item was never registered")


def replay(rows):
    """Check the chain, every row's fields and legality; return {(machine, item): (state, attrs, last seq)}."""
    prev, states, tables, seen = GENESIS, {}, {}, {"live": False, "earlier": []}
    for pos, row in enumerate(rows, 1):
        try:
            _check_row_shape(row)
            if row["seq"] != pos:
                raise Refused("seq is %d, expected %d (row removed, inserted or reordered)" % (row["seq"], pos))
            if row["prev_hash"] != prev:
                raise Refused("prev_hash does not match the row before")
            if row["hash"] != row_hash(row):
                raise Refused("hash does not match the row's content")
            _check_row_move(row, states, tables, seen)
        except Refused as exc:
            raise Refused("verify failed at seq %d: %s" % (pos, exc))
        seen["live"] = seen["live"] or row["event"] not in IMPORT_EVENTS
        seen["earlier"].append(row)
        states[(row["machine"], row["item"])] = (row["to_state"], row["attrs"], pos)
        prev = row["hash"]
    return states


def read_history(conn):
    cols = ", ".join(HISTORY_FIELDS)
    return [dict(zip(HISTORY_FIELDS, r)) for r in conn.execute("SELECT %s FROM history ORDER BY seq" % cols)]


def check_database(conn):
    """Replay the history and require the stored state rows to equal the replayed ones."""
    rows = read_history(conn)
    states = replay(rows)
    stored = {(m, i): (st, a) for m, i, st, a in conn.execute("SELECT machine, item, state, attrs FROM state")}
    for key in sorted(set(stored) | set(states), key=lambda k: states.get(k, (0, 0, 10 ** 9))[2]):
        want = states.get(key)
        if want is None or stored.get(key) != want[:2]:
            raise Refused("verify failed at seq %s: stored state of %s %s disagrees with its history"
                          % (want[2] if want else "-", key[0], key[1]))
    return rows, states


def export_text(rows):
    return "".join(json.dumps(r, ensure_ascii=True, separators=(",", ":")) + "\n" for r in rows)


def read_text_file(path, label="export"):
    try:
        fd, _ = _open_regular(path, label)
    except FileNotFoundError:
        raise Refused("%s file is missing: %s" % (label, path))
    try:
        data = os.read(fd, MAX_EXPORT_BYTES + 1)
    finally:
        os.close(fd)
    return _decode_export(data, label)


def read_export(path):
    return read_text_file(path)


def _decode_export(data, label="export"):
    if len(data) > MAX_EXPORT_BYTES:
        raise Refused("%s file is too large" % label)
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        raise Refused("%s file is not UTF-8" % label)


def parse_export(text):
    rows = []
    for n, line in enumerate(_lines(text), 1):
        try:
            rows.append(json.loads(line))
        except (ValueError, RecursionError):
            raise Refused("verify failed at seq %d: export line is not valid JSON" % n)
    return rows


def _lines(text):
    lines = text.split("\n")
    if lines[-1] == "":
        lines.pop()
    return lines


def compare_export(rows, text):
    """Name the first seq where the export and the database part ways."""
    want = export_text(rows)
    if text == want:
        return
    if text + "\n" == want:
        raise Refused("verify failed: export does not end with a newline")
    got, exp = _lines(text), _lines(want)
    for pos, (g, w) in enumerate(zip(got, exp), 1):
        if g != w:
            raise Refused("verify failed at seq %d: export differs from the database" % pos)
    if len(got) < len(exp):
        raise Refused("verify failed at seq %d: export is missing this row" % (len(got) + 1))
    if len(got) > len(exp):
        raise Refused("verify failed at seq %d: export has an extra row" % (len(exp) + 1))
    raise Refused("verify failed: export differs from the database")


def committed_file(commit, rel, label):
    """The bytes of `rel` as committed at `commit`, or None when that commit has no such path."""
    listed = _git("ls-tree", "--name-only", commit, "--", rel)
    if listed.returncode != 0:
        raise Refused("%s could not be read" % label)
    if not listed.stdout.strip():
        return None
    shown = _git("show", "%s:%s" % (commit, rel))
    if shown.returncode != 0:
        raise Refused("%s could not be read" % label)
    return shown.stdout


def committed_export(ref):
    """The export as committed at `ref`, read with an argv list and no shell; a ref where the file does not
    exist is an empty history. That is safe only when the caller passes a trusted base from outside the change
    (for example the pull request's base commit in CI), never a ref the change can choose. The ref was already
    matched against GIT_REF, so it cannot start with a dash."""
    commit = resolve_commit(ref)
    if commit is None:
        raise Refused("base %s is not a commit" % ref)
    data = committed_file(commit, EXPORT_REL, "the export at base %s" % ref)
    return "" if data is None else _decode_export(data)


def require_prefix(base_text, text, ref):
    """Rows already committed at `ref` must still be the first rows of the history, unchanged."""
    if text.startswith(base_text) and (not base_text or base_text.endswith("\n")):
        return
    have, now = base_text.split("\n"), text.split("\n")
    pos = next((n for n, (a, b) in enumerate(zip(have, now), 1) if a != b), min(len(have), len(now)))
    raise Refused("verify failed at seq %d: the history committed at %s is not a prefix of this one (rows were "
                  "removed or rewritten since)" % (pos, ref))


def _checked_history():
    """Open read-only, replay and cross-check the database, close it; returns (rows, states)."""
    conn = open_db(db_path(), readonly=True)
    try:
        return check_database(conn)
    finally:
        conn.close()


def cmd_verify(req):
    rows, states = _checked_history()
    text = read_export(req.get("path") or EXPORT_DEFAULT)
    compare_export(rows, text)
    if "base" in req:
        require_prefix(committed_export(req["base"]), text, req["base"])
    return "ok: %d history rows, %d items; chain, export, moves and stored states agree" % (len(rows), len(states))


def _write_atomic(path, text):
    """Temp file in the same directory, then rename; a symlink or directory at the target is refused."""
    path = os.path.abspath(path)
    if os.path.islink(path):
        raise Refused("path is a symlink")
    if not os.path.isdir(os.path.dirname(path)):
        raise Refused("directory does not exist")
    tmp = "%s.tmp%d" % (path, os.getpid())
    try:
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    except OSError as exc:
        raise Refused("file could not be written: %s" % exc.strerror)
    try:
        try:
            os.fchmod(fd, 0o644)
            os.write(fd, text.encode("utf-8"))
            os.fsync(fd)
        finally:
            os.close(fd)
        os.replace(tmp, path)
    except OSError as exc:
        raise Refused("file could not be written: %s" % exc.strerror)
    finally:
        if os.path.lexists(tmp):
            os.unlink(tmp)


def cmd_export(req):
    path = req.get("path")
    rows, _ = _checked_history()
    _write_atomic(path or EXPORT_DEFAULT, export_text(rows))
    return "exported %d history rows to %s" % (len(rows), path or EXPORT_DEFAULT)


def cmd_rebuild(req):
    """Build in a temp file beside the target, verify it against the export, then link it into place."""
    path, target = req.get("path"), db_path()
    _inspect_file(target, "database")
    if os.path.lexists(target):
        raise Refused("a database already exists at %s; remove it deliberately before rebuilding" % target)
    text = read_export(path or EXPORT_DEFAULT)
    rows = parse_export(text)
    states = replay(rows)
    compare_export(rows, text)
    os.makedirs(os.path.dirname(os.path.abspath(target)), mode=0o700, exist_ok=True)
    tmp = "%s.rebuild%d" % (target, os.getpid())
    conn = None
    try:
        os.close(os.open(tmp, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600))
        conn = sqlite3.connect(tmp, isolation_level=None)
        conn.executescript(SCHEMA)
        _atomic(conn, lambda: ([_insert_row(conn, r) for r in rows], [conn.execute(
            "INSERT INTO state (machine, item, state, attrs) VALUES (?, ?, ?, ?)", (m, i, v[0], v[1]))
            for (m, i), v in states.items()]))
        conn.close()
        conn = open_db(tmp, readonly=True)
        compare_export(check_database(conn)[0], text)
        conn.close()
        os.link(tmp, target)
    except FileExistsError:
        raise Refused("a database already exists at %s; remove it deliberately before rebuilding" % target)
    except OSError as exc:
        raise Refused("database could not be rebuilt: %s" % exc.strerror)
    finally:
        if conn is not None:
            conn.close()
        for leftover in (tmp, tmp + "-journal"):
            if os.path.lexists(leftover):
                os.unlink(leftover)
    return "rebuilt %d history rows and %d items into %s" % (len(rows), len(states), target)


TURN_EVENTS = {"developer_returned", "developer_returned_turn4"}
IN_REVIEW_STATES = {"built", "reviewing"}
CELL_ESCAPES = (("&", "&amp;"), ("|", "&#124;"), ("`", "&#96;"), ('"', "&quot;"), (":", "&#58;"))
SLICE_ROW_STATES = {"judged-fail", "accepted"}
SLICE_FIX_ROUNDS = 3


def slice_row_ok(state, attrs):
    """One rule for an imported slice row, shared by the importer and the replay: a state the progress view
    prints, an owner quote exactly when it is accepted, and a turn no higher than the fix rounds the table allows."""
    return (state in SLICE_ROW_STATES and ("quote" in attrs) == (state == "accepted")
            and attrs.get("turn", "").isdigit() and int(attrs["turn"]) <= SLICE_FIX_ROUNDS)
PROGRESS_HEAD = "# Progress\n\n| Task | Status | Turn | Verdicts |\n|---|---|---|---|\n"


def cell_text(text):
    """Escape what would break a markdown row or let free text pass for a hook key (`closed:`, `base:`, `msg:`);
    html.unescape reverses it."""
    for raw, entity in CELL_ESCAPES:
        text = text.replace(raw, entity)
    return text


def summarize(rows, machine):
    """Per item, in order of registration: its turn (developer returns), whether the owner accepted, its last note,
    the history position of its first row and of the first move into a state that has a slice row, and the time of
    its last row."""
    items = {}
    for row in rows:
        if row["machine"] != machine:
            continue
        info = items.setdefault(row["item"], {"turn": 0, "accepted": False, "note": "", "first": row["seq"], "shown": None})
        info["ts"], info["last"] = row["ts"], row["event"]
        if row["to_state"] in SLICE_ROW_STATES and info["shown"] is None:
            info["shown"] = row["seq"]
        if row["event"] in IMPORT_EVENTS:
            attrs = json.loads(row["attrs"])
            info["turn"], info["accepted"] = int(attrs["turn"]), attrs.get("accepted") == "yes"
            info["note"] = (info["note"] if row["event"] == "imported_more" else "") + row["note"]
            continue
        info["turn"] += row["event"] in TURN_EVENTS
        info["accepted"] = info["accepted"] or row["event"] == "owner_accepted"
        info["note"] = row["note"] or info["note"]
    return items


def _msg_cell(attrs):
    return ['msg: "%s"' % cell_text(attrs["quote"])] if "quote" in attrs else []


def progress_cell(attrs, info):
    parts = ["%s: %s" % (k, attrs[k]) for k in ("base", "head", "code", "sec") if k in attrs]
    if info["accepted"]:
        parts.append("owner accepted")
    quote = _msg_cell(attrs)
    note = ["note: " + cell_text(info["note"])] if info["note"] else []
    closing = ["%s: %s" % (k, attrs[k]) for k in ("cause", "closed") if k in attrs]
    return ", ".join(parts + (note + closing + quote if closing else quote + note))


def _read_summary(machine):
    rows, states = _checked_history()
    return states, summarize(rows, machine)


def _task_line(item, info, state, attrs):
    return "| %s | %s | %d | %s |\n" % (item, state, info["turn"], progress_cell(attrs, info)) if "base" in attrs else None


def _slice_line(item, info, state, attrs):
    """The three-cell row the hooks read: the date of the last move, and the owner quote of an acceptance."""
    if state not in SLICE_ROW_STATES:
        return None
    day = info["note"] if info["last"] in IMPORT_EVENTS else "%s/%s/%s" % (info["ts"][8:10], info["ts"][5:7], info["ts"][:4])
    cell = ", ".join([day] + (_msg_cell(attrs) if state == "accepted" else []))
    return "| slice %s | %s | %s |\n" % (item, state, cell)


HOOK_TIMEOUT = 30
HOOK_PROBLEMS = re.compile(r"structure problems: ([\x20-\x7e]{1,300})\. Fix the rows")


def check_with_hook(text, hook=None):
    """Refuse `text` when the live progress hook would block it, so the hook is the only copy of its rules. The
    hook runs as an argv list in a private temp project that is always removed, with only PATH and its project
    directory in its environment. A missing or broken hook refuses; it never lets the text through."""
    hook = hook or PROGRESS_HOOK
    if not os.path.isfile(hook):
        raise Refused("the progress hook is missing, so the progress rows cannot be checked")
    project = tempfile.mkdtemp(prefix="fsm-hook-")
    try:
        os.makedirs(os.path.join(project, "docs", "plan"), mode=0o700)
        with open(os.path.join(project, "docs", "plan", "progress.md"), "w", encoding="utf-8") as f:
            f.write(text)
        done = subprocess.run(["bash", hook], capture_output=True, text=True, timeout=HOOK_TIMEOUT, cwd=project,
                              stdin=subprocess.DEVNULL,
                              env={"PATH": os.environ.get("PATH", ""), "CLAUDE_PROJECT_DIR": project})
    except (OSError, UnicodeError, subprocess.SubprocessError):
        raise Refused("the progress hook could not be run, so the progress rows cannot be checked") from None
    finally:
        shutil.rmtree(project, ignore_errors=True)
    out = done.stdout.strip()
    if done.returncode == 0 and not out:
        return
    problems = HOOK_PROBLEMS.search(out) if done.returncode == 0 and '"decision":"block"' in out else None
    raise Refused("the progress hook would block these rows: %s" % (problems.group(1) if problems else
                  "it did not give a clean answer"))


def _view_entries(rows, states):
    """(position, (machine, item), line) for every item that has a progress row."""
    entries = []
    for machine, make, position in ((PROGRESS_MACHINE, _task_line, "first"), (SLICE_MACHINE, _slice_line, "shown")):
        for item, info in summarize(rows, machine).items():
            state, blob, _ = states[(machine, item)]
            line = make(item, info, state, json.loads(blob))
            if line:
                entries.append((info[position], (machine, item), line))
    return entries


def render_progress(rows, states):
    """Rows the Stop hooks parse, task and slice rows merged in history order: a task at its registration, a slice
    at its first move into a judged-fail or accepted state. A task with no base yet has no row, because the hooks
    refuse a row without one. Returns the file text and the number of rows, or refuses when the hook would block."""
    lines = [line for _, _, line in sorted(_view_entries(rows, states))]
    text = PROGRESS_HEAD + "".join(lines)
    check_with_hook(text)
    return text, len(lines)


def cmd_progress(req):
    rows, states = _checked_history()
    text, count = render_progress(rows, states)
    if req.get("path"):
        _write_atomic(req["path"], text)
        return "wrote %d rows to %s" % (count, req["path"])
    return text.rstrip("\n")


def cmd_state(req):
    doc = load_table(req["machine"])
    states, items = _read_summary(doc["machine"])
    shows_turn = bool(TURN_EVENTS & {e["event"] for e in doc["events"]})
    lines = ["%s %s%s" % (item, states[(doc["machine"], item)][0], " turn %d" % info["turn"] if shows_turn else "")
             for item, info in items.items()
             if states[(doc["machine"], item)][0] not in doc["terminal"]]
    return "\n".join(lines) or "no open %s items" % doc["machine"]


def cmd_show(req):
    """Read-only view of one item: its state and each recorded attr whose key the engine knows and whose value
    still matches that key's pattern, so nothing else reaches the terminal. The history is replayed first."""
    doc = load_table(req["machine"])
    _, states = _checked_history()
    entry = states.get((doc["machine"], req["item"]))
    if entry is None:
        raise Refused("%s %r is not registered" % (doc["machine"], req["item"]))
    attrs = json.loads(entry[1])
    lines = ["%s %s: %s" % (doc["machine"], req["item"], entry[0])]
    lines += ["%s=%s" % (k, attrs[k]) for k in sorted(STORED_ATTRS)
              if isinstance(attrs.get(k), str) and STORED_ATTRS[k].fullmatch(attrs[k])]
    return "\n".join(lines)


PROGRESS_ROW = re.compile(r"\| (\S+) \| (\S+) \| (\d+) \| (.*) \|")
OWNER_QUOTE = re.compile(r'msg: "([^"]*)"')
FIELD_PART = re.compile(r"(base|head|code|sec|cause): (\S+)")
CLOSED_AT = re.compile(r"(?:^|,[ ]*)closed: ")
SLICE_ROW = "| slice "
FIX_ROW = re.compile(r"(%s)-fix([0-9]{1,3})" % ITEM.pattern)
SLICE_ROW_FORM = re.compile(r'\| slice (%s) \| (\S+) \| (%s)(?:, msg: "([^"|]*)")? \|' % (ITEM.pattern, DAY.pattern))
PROGRESS_DEFAULT = os.path.join(ROOT, *PROGRESS_REL.split("/"))


def split_cell(cell):
    """Cut a note into pieces of at most NOTE_MAX characters, only between its comma-separated parts, so no part
    is ever cut and the pieces joined give the note back byte for byte."""
    parts = cell.split(", ")
    chunks, cur = [], parts[0]
    for part in parts[1:]:
        piece = ", " + part
        if len(cur) + len(piece) <= NOTE_MAX:
            cur += piece
        else:
            chunks.append(cur)
            cur = piece
    chunks.append(cur)
    for chunk in chunks:
        if len(chunk) > NOTE_MAX:
            raise Refused("a part of a cell is longer than %d characters; shorten it in the file first" % NOTE_MAX)
        check_note(chunk, "cell")
    return chunks


def take_closed(cell, item):
    """Cut the last `closed:` list out of a done row's cell, read as the hook reads it: every owner quote is
    masked first (same length, so offsets carry over), then the last `closed:` at the start or after a comma runs
    up to the next `, msg:` or the end. Text inside a quote is never read as the list. A list the form refuses is
    refused here, because the hook would block the row; the turn is left to the hook."""
    masked = OWNER_QUOTE.sub(lambda m: "msg:" + "_" * (m.end() - m.start() - 4), cell)
    found = list(CLOSED_AT.finditer(masked))
    if not found:
        return cell, None
    last = found[-1]
    cut = masked.find(", msg:", last.end())
    end = len(cell) if cut < 0 else cut
    value = cell[last.end():end].rstrip(", \t")
    if not CLOSED.fullmatch(value):
        raise Refused("the closed: list of %s must be none or ids like code-1@2f" % item)
    return cell[:last.start()] + cell[end:], value


def parse_cell(cell, item, state):
    """Split a verdicts cell into the fields the progress renderer prints (a commit id only straight after base: or
    head:, the first owner quote, `owner accepted`, `cause:` and, on a done row, `closed:`) and the rest as one
    note. The hooks look for these words anywhere in a cell, so any part that names an owner acceptance counts as
    one, as it does for them."""
    attrs, notes = {}, []
    if state == "done":
        cell, closed = take_closed(cell, item)
        if closed is not None:
            attrs["closed"] = closed
    quote = OWNER_QUOTE.search(cell)
    if quote:
        attrs["quote"] = check_note(quote.group(1), "owner quote")
        cell = cell[:quote.start()] + cell[quote.end():]
    for part in (p.strip() for p in cell.split(", ")):
        if "owner accepted" in part:
            attrs["accepted"] = "yes"
        field = FIELD_PART.fullmatch(part)
        if field and field.group(1) not in attrs and ATTRS[field.group(1)].fullmatch(field.group(2)):
            attrs[field.group(1)] = field.group(2)
        elif part and part != "owner accepted":
            notes.append(part)
    return attrs, ", ".join(notes)


def parse_slice_row(line, number):
    """A slice row has three cells: its id, a state the progress view prints, and the date of the last move with
    the owner quote of an acceptance. The date is kept as the note, so the row is printed back as it was."""
    m = SLICE_ROW_FORM.fullmatch(line)
    if m is None:
        raise Refused("cannot read the slice row on line %d" % number)
    item, state, day, quote = m.groups()
    check_text(item, ITEM, "slice id")
    attrs = {"turn": "0"}
    if quote is not None:
        attrs["quote"] = check_note(quote, "owner quote")
    if not slice_row_ok(state, attrs):
        raise Refused("the slice row on line %d must be judged-fail without a quote or accepted with one" % number)
    return {"machine": SLICE_MACHINE, "item": item, "state": state, "attrs": attrs, "chunks": [day]}


def parse_progress(text, states, known_tasks=()):
    """Rows of the old progress file as dicts, in file order, and how many of them are slice rows; anything that
    does not parse is refused, never skipped. known_tasks are task ids counted as fix rows besides the file's own."""
    rows, seen, slices = [], set(), 0
    for number, line in enumerate(text.split("\n"), 1):
        if line.lstrip().startswith("|") and not line.startswith("|"):
            raise Refused("line %d is an indented table row, which the hooks read but the import would not" % number)
        if not line.startswith("|") or line in PROGRESS_HEAD.split("\n"):
            continue
        if line.startswith(SLICE_ROW):
            row = parse_slice_row(line, number)
            if (SLICE_MACHINE, row["item"]) in seen:
                raise Refused("duplicate id %s" % row["item"])
            seen.add((SLICE_MACHINE, row["item"]))
            rows.append(row)
            slices += 1
            continue
        m = PROGRESS_ROW.fullmatch(line)
        if m is None or "|" in m.group(4):
            raise Refused("cannot read the progress row on line %d" % number)
        item, state, turn, cell = m.groups()
        check_text(item, ITEM, "id")
        check_text(state, NAME, "state of %s" % item)
        check_text(turn, ATTRS["turn"], "turn of %s" % item)
        if state not in states:
            raise Refused("state of %s is not a state of the table" % item)
        if (PROGRESS_MACHINE, item) in seen:
            raise Refused("duplicate id %s" % item)
        if state in IN_REVIEW_STATES and int(turn) == 0:
            raise Refused("row %s is %s at turn 0, but a built row has had at least one build" % (item, state))
        attrs, note = parse_cell(cell, item, state)
        if "base" not in attrs:
            raise Refused("row %s has no base, which the hooks require" % item)
        seen.add((PROGRESS_MACHINE, item))
        rows.append({"machine": PROGRESS_MACHINE, "item": item, "state": state, "attrs": dict(attrs, turn=turn), "chunks": split_cell(note)})
    _count_fix_rounds(rows, known_tasks)
    return rows, slices


def _count_fix_rounds(rows, known_tasks):
    """A slice that already has n fix rows has had n fix rounds, so it is imported at turn n and the engine's
    count (turn = 1 + fix rounds) carries on from there; a fix row beyond the last round is refused."""
    fixes = {}
    for item in [r["item"] for r in rows if r["machine"] == PROGRESS_MACHINE] + list(known_tasks):
        m = FIX_ROW.fullmatch(item)
        if m:
            fixes[m.group(1)] = max(fixes.get(m.group(1), 0), int(m.group(2)))
    for row in rows:
        if row["machine"] == SLICE_MACHINE:
            row["attrs"]["turn"] = str(fixes.get(row["item"], 0))
            if not slice_row_ok(row["state"], row["attrs"]):
                raise Refused("slice %s has fix rows beyond the %d fix rounds the table allows" % (row["item"], SLICE_FIX_ROUNDS))


def _import_tables(doc, rows):
    docs = {PROGRESS_MACHINE: doc}
    if any(row["machine"] == SLICE_MACHINE for row in rows):
        docs[SLICE_MACHINE] = load_table(SLICE_MACHINE)
    return docs


def _record_imported(conn, docs, rows, mark):
    """Write each old row through the engine's own record step; the caller owns the transaction."""
    for row in rows:
        first, rest, table = row["chunks"][0], row["chunks"][1:], docs[row["machine"]]
        attrs = dict(row["attrs"], **mark)
        _record(conn, table, row["item"], "imported", row.get("held_state", "-"), row["state"], IMPORT_ROLE, first, attrs)
        for chunk in rest:
            _record(conn, table, row["item"], "imported_more", row["state"], row["state"], IMPORT_ROLE, chunk, attrs)


def import_progress(conn, doc, rows):
    """One transaction, so a refusal leaves nothing."""
    docs = _import_tables(doc, rows)

    def work():
        if conn.execute("SELECT 1 FROM history LIMIT 1").fetchone():
            raise Refused("history is not empty; import runs once, on a database that has just been created")
        _record_imported(conn, docs, rows, {})
        check_database(conn)
    return _atomic(conn, work)


def _parsed_line(row):
    """The progress line a parsed row would give once imported, so a file's row and a record's are compared in the
    one form the view prints."""
    info = {"turn": int(row["attrs"]["turn"]), "accepted": row["attrs"].get("accepted") == "yes",
            "note": "".join(row["chunks"]), "last": "imported"}
    make = _slice_line if row["machine"] == SLICE_MACHINE else _task_line
    return make(row["item"], info, row["state"], row["attrs"])


def _check_new_fix_rows(conn, held_states, new_rows):
    """A slice the record holds counts its fix rounds from its own history, which an added fix row does not move,
    so a fix row beyond that count on a slice still open would give the slice an extra round."""
    terminal = load_table(SLICE_MACHINE)["terminal"]
    for row in new_rows:
        m = FIX_ROW.fullmatch(row["item"]) if row["machine"] == PROGRESS_MACHINE else None
        entry = held_states.get((SLICE_MACHINE, m.group(1))) if m else None
        if entry is None or entry[0] in terminal:
            continue
        rounds = _rounds_done(conn, SLICE_MACHINE, m.group(1))
        if int(m.group(2)) > rounds:
            raise Refused("row %s would not be counted in the fix rounds of slice %s, which the record holds at "
                          "%d" % (row["item"], m.group(1), rounds))


def _new_rows(added):
    """The rows of an add whose items the record lacked, as against those that finished one it held."""
    return [row for row in added if "held_state" not in row]


def add_missing(conn, doc, text, source):
    """Append the rows of `text` whose items the record lacks, and those that finish an item it holds unfinished,
    and return them in file order (a finishing one carries held_state). Everything is read, checked and written in
    one transaction, and the resulting view must pass the progress hook, or nothing is written. A line the view
    already prints is not parsed again; it is blanked, so later line numbers stay true."""
    def work():
        history, states = check_database(conn)
        held = {key: line for _, key, line in _view_entries(history, states)}
        same = {line.rstrip("\n") for line in held.values()}
        unread = "\n".join("" if line in same else line for line in text.split("\n"))
        rows, _ = parse_progress(unread, doc["states"], [item for machine, item in states if machine == PROGRESS_MACHINE])
        turns = summarize(history, PROGRESS_MACHINE)
        added = []
        for row in rows:
            key = (row["machine"], row["item"])
            if key not in states:
                added.append(row)
                continue
            if held.get(key) == _parsed_line(row):
                continue
            state, blob, _ = states[key]
            if row["machine"] != PROGRESS_MACHINE or not can_finish(
                    row["state"], row["attrs"], state, json.loads(blob), turns[row["item"]]["turn"], doc["terminal"]):
                raise Refused("%s differs between the file and the record, so nothing was added" % row["item"])
            added.append(dict(row, held_state=state))
        if added:
            _check_new_fix_rows(conn, states, _new_rows(added))
            _record_imported(conn, _import_tables(doc, added), added, source)
            render_progress(*check_database(conn))
        return added
    return _atomic(conn, work)


def cmd_add_missing(doc, req):
    """The owner's role and words are declared by the caller, as on every owner event; the rows come only from a
    commit, and both are kept on each row."""
    words = req["attrs"].get("quote", "")
    if req["role"] != IMPORT_ROLE or not words.strip():
        raise Refused("only the owner may add rows: give --role owner and --attr quote=<the owner's words>")
    ref = req["commit"]
    commit = resolve_commit(ref)
    if commit is None or not HEX40.fullmatch(commit):
        raise Refused("%s is not a commit" % ref)
    data = committed_file(commit, PROGRESS_REL, "the progress file at %s" % ref)
    if data is None:
        raise Refused("commit %s has no %s" % (commit[:12], PROGRESS_REL))
    text = _decode_export(data, "progress")
    check_with_hook(text)
    cmd_verify({})
    conn = open_db(db_path())
    try:
        added = add_missing(conn, doc, text, {"added_from": commit, "added_quote": words})
    finally:
        conn.close()
    if added:
        report_pending()
    new = _new_rows(added)
    slices = sum(row["machine"] == SLICE_MACHINE for row in new)
    finished = len(added) - len(new)
    done = ", finished %d held unfinished" % finished if finished else ""
    return "added %d progress rows, %d of them slice rows%s" % (len(new), slices, done)


def cmd_import_progress(req):
    doc = load_table(PROGRESS_MACHINE)
    if "commit" in req:
        return cmd_add_missing(doc, req)
    text = read_text_file(req.get("path") or PROGRESS_DEFAULT, "progress")
    rows, slices = parse_progress(text, doc["states"])
    check_with_hook(text)
    conn = open_db(db_path())
    try:
        import_progress(conn, doc, rows)
        return "imported %d progress rows, %d of them slice rows" % (len(rows), slices)
    finally:
        conn.close()


def refresh_views():
    """Rewrite the export, then progress.md, from the committed history. The export is always written. progress.md
    is written only when the hook accepts the rows; any refusal comes back as text, because the move itself is
    already committed and cannot be taken back."""
    try:
        rows, states = _checked_history()
        _write_atomic(EXPORT_DEFAULT, export_text(rows))
        _write_atomic(PROGRESS_DEFAULT, render_progress(rows, states)[0])
    except (Refused, sqlite3.Error) as exc:
        return str(exc)
    return None


def report_pending():
    pending = refresh_views()
    if pending:
        print("view pending: %s" % pending, file=sys.stderr)


def cmd_check(req):
    """Verify, then require progress.md to equal the rows generated from the database."""
    summary = cmd_verify({})
    rows, states = _checked_history()
    try:
        text, _ = render_progress(rows, states)
    except Refused as exc:
        raise Refused("view pending: %s" % exc)
    if read_text_file(PROGRESS_DEFAULT, "progress") != text:
        raise Refused("progress.md differs from the view generated from the database; edit the database through "
                      "fsm.sh, never the file")
    return summary.replace("chain, export, moves and stored states agree", "chain, export, moves, stored states and progress.md agree")


HISTORY_CMDS = {"check": cmd_check, "import-progress": cmd_import_progress, "export": cmd_export, "verify": cmd_verify, "rebuild": cmd_rebuild, "progress": cmd_progress,
                "state": cmd_state, "show": cmd_show}


def main(argv):
    conn = None
    try:
        req = parse_args(argv)
        if req["cmd"] == "init":
            path = db_path()
            conn = open_db(path, create=True)
            print("initialized %s" % path)
            return 0
        if req["cmd"] in HISTORY_CMDS:
            print(HISTORY_CMDS[req["cmd"]](req))
            return 0
        doc = load_table(req["machine"])
        conn = open_db(db_path())
        if req["cmd"] == "add":
            print(register(conn, doc, req["item"], req["role"]))
        else:
            print(transition(conn, doc, req["item"], req["event"], req["role"], req["note"], req["attrs"], GitRepo()))
        report_pending()
        return 0
    except Refused as exc:
        print("refused: %s" % exc, file=sys.stderr)
    except sqlite3.Error as exc:
        print("refused: database error, nothing was written: %s" % exc, file=sys.stderr)
    finally:
        if conn is not None:
            conn.close()
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
