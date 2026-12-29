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
