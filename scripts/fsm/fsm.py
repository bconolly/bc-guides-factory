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
import subprocess
import sys
from urllib.parse import quote
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
MACHINES = os.path.join(ROOT, "docs", "machines")
EXPORT_REL = "docs/plan/fsm-history.jsonl"
EXPORT_DEFAULT = os.path.join(ROOT, *EXPORT_REL.split("/"))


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
HEX64 = re.compile(r"[0-9a-f]{64}")
STAMP = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
PATH_ARG = re.compile(r"[^\x00-\x1f\x7f]{1,4096}")
SQLITE_MAGIC = b"SQLite format 3\x00"
MAX_EXPORT_BYTES = 64 * 1024 * 1024
TOKEN_SHAPES = [re.compile(p) for p in (
    r"[A-Za-z0-9+/_=-]{32,}", r"gh[pousr]_", r"github_pat_", r"\bsk-", r"AKIA", r"xox[abprs]-",
    r"Bearer\s", r"-----BEGIN", r"https?://\S*\?")]
ATTRS = {
    "base": HEX40, "head": HEX40, "code": re.compile(r"PASS|CHANGES"),
    "sec": re.compile(r"PASS|CHANGES"), "turn": re.compile(r"[0-4]"), "quote": NOTE,
}
STORED_ATTRS = dict(ATTRS, code_head=HEX40, sec_head=HEX40, accepted=re.compile(r"yes"))
IMPORT_ATTRS = {"base", "turn", "head", "code", "sec", "quote", "accepted"}
ATTR_WRITERS = {"code": {"code-reviewer", "owner"}, "sec": {"security-reviewer", "owner"}, "quote": {"owner"}}
CLEARS_VERDICTS = {"reviewers_called", "changes", "changes_turn4"}
VERDICT_KEYS = ("code", "sec", "code_head", "sec_head")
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


def check_note(text, label="note"):
    """A note never holds a 40-character run, so no secret can hide in one; a commit id is only ever kept as the
    base or head attr, whose pattern admits nothing else."""
    check_text(text, NOTE, label)
    if any(p.search(text) for p in TOKEN_SHAPES):
        raise Refused("%s looks like a token, key or presigned URL" % label)
    return text


ARITY = {"init": 0, "add": 2, "transition": 3, "export": 0, "verify": 0, "rebuild": 0, "progress": 0, "state": 1,
         "import-progress": 0}
FLAGS_FOR = {"init": (), "add": ("--role",), "transition": ("--role", "--note", "--attr"),
             "export": ("--out",), "verify": ("--in", "--base"), "rebuild": ("--in",), "progress": ("--out",), "state": (),
             "import-progress": ("--in",)}
USAGE = "usage: init | add <machine> <id> [--role <role>] | transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value] | export [--out <file>] | verify [--in <file>] [--base <git-ref>] | rebuild [--in <file>] | progress [--out <file>] | state <machine> | import-progress [--in <file>]"


def parse_args(argv):
    """Return a request dict; unknown or repeated flags are refused."""
    pos, flags, attrs, i = [], {}, {}, 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--role", "--note", "--attr", "--out", "--in", "--base"):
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
    if cmd not in ARITY or len(pos) != ARITY[cmd] + 1 or set(flags) - set(FLAGS_FOR[cmd]) or (attrs and cmd != "transition"):
        raise Refused(USAGE)
    if cmd == "transition" and "--role" not in flags:
        raise Refused(USAGE)
    req = {"cmd": cmd, "attrs": attrs, "note": check_note(flags.get("--note", "")), "role": "none"}
    if "--role" in flags:
        req["role"] = check_text(flags["--role"], NAME, "role")
    for flag in ("--out", "--in"):
        if flag in flags:
            req["path"] = check_text(flags[flag], PATH_ARG, "path")
    if "--base" in flags:
        req["base"] = check_text(flags["--base"], GIT_REF, "base")
    if cmd in ("add", "transition", "state"):
        req["machine"] = check_text(pos[1], NAME, "machine")
    if cmd in ("add", "transition"):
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


def _owner_quote(c):
    return c["role"] == "owner" and bool(c["given"].get("quote"))


GUARDS = {
    "base_is_40_hex": lambda c: "base" in c["attrs"],
    "head_is_40_hex": lambda c: "head" in c["given"],
    "turn_is_4": lambda c: c["turn"] == 4,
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
    "turn_is_4": {"turn"}, "turn_at_most_3": {"turn"}, "turn_at_most_4_or_owner_quote": {"turn", "quote"},
    "owner_quote": {"quote"}, "both_verdicts_recorded": set(), "code_verdict_given": {"code"}, "sec_verdict_given": {"sec"}, "code_pass": set(), "sec_pass": set(),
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


def _check_given(ev, role, given, turn):
    """Allowed attrs come from GUARD_INPUTS: guards that only read a verdict allow none, so a stored verdict
    is written only by the event that records both. Refuse attrs the event does not take, verdicts and quotes from the wrong role, and a made-up turn."""
    allowed = set().union(*(GUARD_INPUTS[g] for g in ev["guards"]))
    for key, val in given.items():
        if key not in allowed:
            raise Refused("attr %s is not accepted by event %r" % (key, ev["event"]))
        if key in ATTR_WRITERS and role not in ATTR_WRITERS[key]:
            raise Refused("role %r may not write attr %s" % (role, key))
    if "turn" in given and int(given["turn"]) != turn:
        raise Refused("the turn is counted by the engine (%d), not supplied" % turn)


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


def transition(conn, doc, item, event, role, note, given):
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
        reviews = conn.execute("SELECT COUNT(*) FROM history WHERE machine = ? AND item = ? AND event = 'reviewers_done'",
                               (doc["machine"], item)).fetchone()[0]
        turn = _reviews_before_import(conn, doc["machine"], item) + reviews + (1 if current == doc["initial"] else 0)
        _check_given(ev, role, given, turn)
        if event in CLEARS_VERDICTS:
            stored = {k: v for k, v in stored.items() if k not in VERDICT_KEYS}
        merged = dict(stored, **{k: v for k, v in given.items() if k != "turn"})
        if event in REVIEWER_HEAD:
            if "head" in given:
                merged[REVIEWER_HEAD[event]] = merged.pop("head")
            if "head" in stored:
                merged["head"] = stored["head"]
        ctx = {"attrs": merged, "given": given, "stored": stored, "role": role, "turn": turn}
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


def _check_import_row(row, cur, attrs, doc, seen):
    """Imported rows come from outside the table, so they are only believed at the very start of the history: a
    first row names a state of the table and carries the base and turn of the old progress row; a continuation
    only extends the note of the item whose row came just before."""
    if row["role"] != IMPORT_ROLE:
        raise Refused("an imported row must carry the role %s" % IMPORT_ROLE)
    if seen["live"]:
        raise Refused("an imported row cannot follow a row the engine wrote")
    last = seen["last"]
    if row["event"] == "imported":
        ok = (cur is None and row["from_state"] == "-" and row["to_state"] in doc["states"]
              and {"base", "turn"} <= set(attrs) <= IMPORT_ATTRS)
    else:
        ok = (cur is not None and row["from_state"] == row["to_state"] == cur[0] and row["attrs"] == cur[1]
              and last["event"] in IMPORT_EVENTS and last["item"] == row["item"])
    if not ok:
        raise Refused("%s is not a valid imported row here" % row["event"])


def _check_row_move(row, states, tables, seen):
    """The row must be a move the table allows from the state the earlier rows left this item in."""
    if row["event"] in IMPORT_EVENTS and row["machine"] != PROGRESS_MACHINE:
        raise Refused("an imported row must be for the %s machine" % PROGRESS_MACHINE)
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
        if name == "quote":
            check_note(val, "attr quote")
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
    prev, states, tables, seen = GENESIS, {}, {}, {"live": False, "last": None}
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
        seen["last"] = row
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
