"""State machine engine. Usage: python3 -I fsm.py transition <machine> <id> <event> --role <role>
[--note <text>] [--attr key=value ...]

Why this exists: the table in docs/machines/<machine>.json is the only source of truth, so every
move goes through here, is checked against it, and is recorded in one SQLite transaction (the
state row and an append-only history row), or not at all.

Safety rules: every argument is checked with a strict full-match pattern before use, SQL uses bound
parameters only, nothing is run through a shell or evaluated, and a refused call changes nothing.
Exit codes: 0 moved, 1 refused (the reason is printed as `refused: ...`).
"""
import importlib.util
import json
import os
import re
import sqlite3
import subprocess
import sys
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
MACHINES = os.path.join(os.path.dirname(os.path.dirname(HERE)), "docs", "machines")


def _load_lint():
    spec = importlib.util.spec_from_file_location("fsm_lint", os.path.join(HERE, "lint.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


LINT = _load_lint()
NAME, IDENT = LINT.NAME, LINT.IDENT
ITEM = re.compile(r"[A-Za-z0-9._-]{1,64}")
HEX40 = re.compile(r"[0-9a-f]{40}")
NOTE = re.compile(r"[\x20-\x7e]{0,200}")
TOKEN_SHAPES = [re.compile(p) for p in (
    r"[A-Za-z0-9+/_=-]{32,}", r"gh[pousr]_", r"github_pat_", r"\bsk-", r"AKIA", r"xox[abprs]-",
    r"Bearer\s", r"-----BEGIN", r"https?://\S*\?")]
ATTRS = {
    "base": HEX40, "head": HEX40, "code": re.compile(r"PASS|CHANGES"),
    "sec": re.compile(r"PASS|CHANGES"), "turn": re.compile(r"[0-4]"), "quote": NOTE,
}
SCHEMA = """
CREATE TABLE IF NOT EXISTS state (machine TEXT NOT NULL, item TEXT NOT NULL, state TEXT NOT NULL,
  attrs TEXT NOT NULL, PRIMARY KEY (machine, item));
CREATE TABLE IF NOT EXISTS history (seq INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT NOT NULL,
  machine TEXT NOT NULL, item TEXT NOT NULL, event TEXT NOT NULL, from_state TEXT NOT NULL,
  to_state TEXT NOT NULL, role TEXT NOT NULL, note TEXT NOT NULL, attrs TEXT NOT NULL);
CREATE TRIGGER IF NOT EXISTS history_no_update BEFORE UPDATE ON history
  BEGIN SELECT RAISE(ABORT, 'history is append-only'); END;
CREATE TRIGGER IF NOT EXISTS history_no_delete BEFORE DELETE ON history
  BEGIN SELECT RAISE(ABORT, 'history is append-only'); END;
"""


class Refused(Exception):
    pass


def check_text(text, pattern, label):
    """Full-match so a trailing newline cannot slip past a `$`-style anchor."""
    if not isinstance(text, str) or not pattern.fullmatch(text):
        raise Refused("%s has characters or a length that is not allowed" % label)
    return text


def check_note(text, label="note"):
    check_text(text, NOTE, label)
    if any(p.search(text) for p in TOKEN_SHAPES):
        raise Refused("%s looks like a token, key or presigned URL" % label)
    return text


def parse_args(argv):
    """Return (machine, item, event, role, note, attrs); unknown or repeated flags are refused."""
    pos, flags, attrs, i = [], {}, {}, 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--role", "--note", "--attr"):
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
    if len(pos) != 4 or pos[0] != "transition" or "--role" not in flags:
        raise Refused("usage: transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value]")
    machine = check_text(pos[1], NAME, "machine")
    item = check_text(pos[2], ITEM, "id")
    event = check_text(pos[3], IDENT, "event")
    role = check_text(flags["--role"], NAME, "role")
    return machine, item, event, role, check_note(flags.get("--note", "")), attrs


def load_table(machine):
    path = os.path.join(MACHINES, machine + ".json")
    try:
        with open(path, "rb") as fh:
            raw = fh.read(LINT.MAX_BYTES + 1)
        if len(raw) > LINT.MAX_BYTES:
            raise ValueError("file too large")
        doc = json.loads(raw.decode("utf-8"), object_pairs_hook=LINT._pairs)
    except (OSError, ValueError, RecursionError):
        raise Refused("unknown machine %r" % machine)
    problems = LINT.lint(doc)
    if problems or doc["machine"] != machine:
        raise Refused("machine table %r is invalid: %s" % (machine, "; ".join(problems) or "name mismatch"))
    unknown = {g for ev in doc["events"] for g in ev["guards"]} - set(GUARDS)
    if unknown:
        raise Refused("table names guards the engine does not implement: %s" % sorted(unknown))
    return doc


def _turn(c):
    return int(c["attrs"]["turn"]) if "turn" in c["attrs"] else None


def _owner_quote(c):
    return c["role"] == "owner" and bool(c["attrs"].get("quote"))


GUARDS = {
    "base_is_40_hex": lambda c: "base" in c["attrs"],
    "head_is_40_hex": lambda c: "head" in c["attrs"],
    "turn_is_4": lambda c: _turn(c) == 4,
    "turn_at_most_3": lambda c: _turn(c) is not None and _turn(c) <= 3,
    "turn_at_most_3_or_owner_quote": lambda c: GUARDS["turn_at_most_3"](c) or _owner_quote(c),
    "owner_quote": _owner_quote,
    "both_verdicts_recorded": lambda c: "code" in c["attrs"] and "sec" in c["attrs"],
    "code_pass": lambda c: c["attrs"].get("code") == "PASS",
    "sec_pass": lambda c: c["attrs"].get("sec") == "PASS",
    "head_unchanged": lambda c: c["given"].get("head") is not None and c["given"]["head"] == c["stored"].get("head"),
}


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


def open_db(path):
    """Open or create the database, refusing anything that is not a SQLite file of ours."""
    try:
        if os.path.islink(path):
            raise Refused("database path is a symlink")
        parent = os.path.dirname(os.path.abspath(path))
        os.makedirs(parent, mode=0o700, exist_ok=True)
        if os.path.exists(path):
            with open(path, "rb") as fh:
                if fh.read(16) not in (b"SQLite format 3\x00", b""):
                    raise Refused("database file is corrupt (not a SQLite file)")
        else:
            os.close(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
        conn = sqlite3.connect(path, timeout=5, isolation_level=None)
        conn.executescript(SCHEMA)
        return conn
    except (OSError, sqlite3.Error) as exc:
        raise Refused("database is missing, unreadable, corrupt or not writable: %s" % exc)


def transition(conn, doc, item, event, role, note, given):
    """Check and apply one move inside one transaction; any refusal rolls back."""
    conn.execute("BEGIN IMMEDIATE")
    try:
        row = conn.execute("SELECT state, attrs FROM state WHERE machine = ? AND item = ?", (doc["machine"], item)).fetchone()
        current, stored = (row[0], json.loads(row[1])) if row else (doc["initial"], {})
        if current not in doc["states"]:
            raise Refused("recorded state %r is not in the table" % current)
        ev = next((e for e in doc["events"] if e["from"] == current and e["event"] == event), None)
        if ev is None:
            raise Refused("event %r is not allowed from state %r" % (event, current))
        if role not in ev["roles"]:
            raise Refused("role %r may not fire %r" % (role, event))
        merged = dict(stored, **given)
        ctx = {"attrs": merged, "given": given, "stored": stored, "role": role}
        unmet = [g for g in ev["guards"] if not GUARDS[g](ctx)]
        if unmet:
            raise Refused("guard not met: %s" % ", ".join(unmet))
        attrs = json.dumps(merged, sort_keys=True)
        ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        conn.execute("INSERT INTO state (machine, item, state, attrs) VALUES (?, ?, ?, ?) "
                     "ON CONFLICT (machine, item) DO UPDATE SET state = excluded.state, attrs = excluded.attrs",
                     (doc["machine"], item, ev["to"], attrs))
        cur = conn.execute("INSERT INTO history (ts, machine, item, event, from_state, to_state, role, note, attrs) "
                           "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                           (ts, doc["machine"], item, event, current, ev["to"], role, note, attrs))
        conn.execute("COMMIT")
        return "%s %s: %s -> %s (history #%d)" % (doc["machine"], item, current, ev["to"], cur.lastrowid)
    except BaseException:
        if conn.in_transaction:
            conn.execute("ROLLBACK")
        raise


def main(argv):
    conn = None
    try:
        machine, item, event, role, note, attrs = parse_args(argv)
        doc = load_table(machine)
        conn = open_db(db_path())
        print(transition(conn, doc, item, event, role, note, attrs))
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
