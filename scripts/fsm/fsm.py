"""State machine engine. Usage:
  fsm.py init                                  create the database (the only way it is created)
  fsm.py add <machine> <id> [--role <role>]    register an item in the table's initial state
  fsm.py transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value ...]

Why this exists: the table in docs/machines/<machine>.json is the only source of truth, so every
move goes through here, is checked against it, and is recorded in one SQLite transaction (the
state row and an append-only history row), or not at all.

Safety rules: every argument is checked with a strict full-match pattern before use, SQL uses bound
parameters only, nothing is run through a shell or evaluated, and a refused call changes nothing.
Each event accepts only the attrs its guards read or record, a verdict or quote only from the roles that
own it, and the review turn is counted from history, never taken from the caller.
Each reviewer's head is kept under its own key, so reviewers_done can check the two agree.
Exit codes: 0 done, 1 refused (the reason is printed as `refused: ...`).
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
ATTR_WRITERS = {"code": {"code-reviewer", "owner"}, "sec": {"security-reviewer", "owner"}, "quote": {"owner"}}
CLEARS_VERDICTS = {"reviewers_called", "changes", "changes_turn4"}
VERDICT_KEYS = ("code", "sec", "code_head", "sec_head")
REVIEWER_HEAD = {"code_returned": "code_head", "security_returned": "sec_head"}
MISSING_DB = "database is missing; run fsm.sh init (new project) or fsm.sh rebuild"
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


ARITY = {"init": 0, "add": 2, "transition": 3}
FLAGS_FOR = {"init": (), "add": ("--role",), "transition": ("--role", "--note", "--attr")}
USAGE = "usage: init | add <machine> <id> [--role <role>] | transition <machine> <id> <event> --role <role> [--note <text>] [--attr key=value]"


def parse_args(argv):
    """Return a request dict; unknown or repeated flags are refused."""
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
    cmd = pos[0] if pos else None
    if cmd not in ARITY or len(pos) != ARITY[cmd] + 1 or set(flags) - set(FLAGS_FOR[cmd]) or (attrs and cmd != "transition"):
        raise Refused(USAGE)
    if cmd == "transition" and "--role" not in flags:
        raise Refused(USAGE)
    req = {"cmd": cmd, "attrs": attrs, "note": check_note(flags.get("--note", "")), "role": "none"}
    if "--role" in flags:
        req["role"] = check_text(flags["--role"], NAME, "role")
    if cmd != "init":
        req["machine"] = check_text(pos[1], NAME, "machine")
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
    "turn_at_most_3_or_owner_quote": lambda c: c["turn"] <= 3 or _owner_quote(c),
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
    "turn_is_4": {"turn"}, "turn_at_most_3": {"turn"}, "turn_at_most_3_or_owner_quote": {"turn", "quote"},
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


def open_db(path, create=False):
    """Open the database; only `init` (create=True) may create it, so a lost file is never silently restarted."""
    try:
        if os.path.islink(path):
            raise Refused("database path is a symlink")
        size = os.path.getsize(path) if os.path.exists(path) else 0
        if size == 0 and not create:
            raise Refused(MISSING_DB)
        if size:
            with open(path, "rb") as fh:
                if fh.read(16) != b"SQLite format 3\x00":
                    raise Refused("database file is corrupt (not a SQLite file)")
        else:
            os.makedirs(os.path.dirname(os.path.abspath(path)), mode=0o700, exist_ok=True)
            os.close(os.open(path, os.O_CREAT | os.O_WRONLY, 0o600))
        conn = sqlite3.connect(path, timeout=5, isolation_level=None)
        conn.executescript(SCHEMA)
        return conn
    except (OSError, sqlite3.Error) as exc:
        raise Refused("database is missing, unreadable, corrupt or not writable: %s" % exc)


def _now():
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _record(conn, doc, item, event, old, new, role, note, attrs):
    """Write the state row and one history row; the caller owns the transaction."""
    blob = json.dumps(attrs, sort_keys=True)
    conn.execute("INSERT INTO state (machine, item, state, attrs) VALUES (?, ?, ?, ?) "
                 "ON CONFLICT (machine, item) DO UPDATE SET state = excluded.state, attrs = excluded.attrs",
                 (doc["machine"], item, new, blob))
    return conn.execute("INSERT INTO history (ts, machine, item, event, from_state, to_state, role, note, attrs) "
                        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                        (_now(), doc["machine"], item, event, old, new, role, note, blob)).lastrowid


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


def transition(conn, doc, item, event, role, note, given):
    """Check and apply one move inside one transaction; any refusal rolls back."""
    def work():
        row = conn.execute("SELECT state, attrs FROM state WHERE machine = ? AND item = ?", (doc["machine"], item)).fetchone()
        if row is None:
            raise Refused("%s %r is not registered; run fsm.sh add %s %s" % (doc["machine"], item, doc["machine"], item))
        current, stored = row[0], _stored_attrs(row[1], item)
        if current not in doc["states"]:
            raise Refused("recorded state %r is not in the table" % current)
        ev = next((e for e in doc["events"] if e["from"] == current and e["event"] == event), None)
        if ev is None:
            raise Refused("event %r is not allowed from state %r" % (event, current))
        if role not in ev["roles"]:
            raise Refused("role %r may not fire %r" % (role, event))
        reviews = conn.execute("SELECT COUNT(*) FROM history WHERE machine = ? AND item = ? AND event = 'reviewers_done'",
                               (doc["machine"], item)).fetchone()[0]
        turn = reviews + (1 if current == doc["initial"] else 0)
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


def main(argv):
    conn = None
    try:
        req = parse_args(argv)
        if req["cmd"] == "init":
            path = db_path()
            conn = open_db(path, create=True)
            print("initialized %s" % path)
            return 0
        doc = load_table(req["machine"])
        conn = open_db(db_path())
        if req["cmd"] == "add":
            print(register(conn, doc, req["item"], req["role"]))
        else:
            print(transition(conn, doc, req["item"], req["event"], req["role"], req["note"], req["attrs"]))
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
