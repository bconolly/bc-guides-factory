#!/usr/bin/env python3
"""Run Semgrep and tell a new high-severity finding from a scan that did not run.

Usage: run-semgrep.py [BASE_SHA]
With BASE_SHA, a high-severity finding that is not on that commit blocks. Without it, report only.
Exit 0: nothing blocks. Exit 1: a blocking finding. Exit 2: the scan did not finish (fails closed).
Only the rule id, severity, path and line are printed: matched code can hold a secret, and Semgrep's
messages and errors can copy code. Details: docs/security-checks.md.

Without --error, findings leave Semgrep's exit code at 0, so any other code means it did not finish.
An unlisted severity blocks. A warning can mean a rule did not run on a file, so only one for a file
read in part (PARSE_ERRORS) passes, and the per rule timeout is raised from 5 seconds. pipx and pip
run code they find in their working folder, so Semgrep is installed from an empty one, not from the
pull request's checkout. TIME_LIMIT and GRACE together end inside the workflow's step limit.
"""

import contextlib
import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
try:
    from ci_text import repo_top, say
except Exception as err:
    print(f"run-semgrep: cannot load ci_text.py ({type(err).__name__})", file=sys.stderr)
    sys.exit(2)

SEMGREP = "semgrep==1.189.0"
SCAN = ["scan", "--config", "p/default", "--json", "--metrics=off", "--disable-nosem",
        "--timeout", "30", "--exclude", ".github/semgrep"]
PASSING = {"INFO", "LOW", "MEDIUM", "WARNING"}
PARSE_ERRORS = {"Lexical error", "Syntax error", "Other syntax error", "AST builder error", "PartialParsing"}
TIME_LIMIT = 530
GRACE = 10
AGAIN = ("Run the job again. If it fails again, check that the checkout has full history (fetch-depth: 0) "
         "and that semgrep.dev is reachable.")


class Unfinished(Exception):
    """Why there is no result. It is printed, so it never holds anything Semgrep wrote."""


def stop(child):
    """Stop `child` and every process it started. SIGINT comes first: for the base scan Semgrep moves
    the checkout to that commit, and it can only move it back if it is not killed outright.
    """
    with contextlib.suppress(ProcessLookupError):
        if child.poll() is None:
            os.killpg(child.pid, signal.SIGINT)
            with contextlib.suppress(subprocess.TimeoutExpired):
                child.wait(GRACE)
        os.killpg(child.pid, signal.SIGKILL)


def output(command, deadline, folder, env, failed):
    """What `command` writes to a file, not a pipe: a process left behind cannot hold the read open."""
    with tempfile.TemporaryFile() as out:
        child = subprocess.Popen(command, cwd=folder, env=env, stdin=subprocess.DEVNULL, stdout=out,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            code = child.wait(max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            raise Unfinished("over the time limit") from None
        finally:
            stop(child)
        if code:
            raise Unfinished(f"{failed} {code}")
        out.seek(0)
        return out.read()


@contextlib.contextmanager
def installed(deadline):
    """A runner for the pinned Semgrep at the top of the repository. `semgrep` finds `pysemgrep` on PATH."""
    top = repo_top()
    with tempfile.TemporaryDirectory() as tools:
        programs = os.path.join(tools, "bin")
        env = {**os.environ, "PIPX_HOME": os.path.join(tools, "home"), "PIPX_BIN_DIR": programs,
               "PIPX_MAN_DIR": os.path.join(tools, "man"), "PYTHONSAFEPATH": "1",
               "PATH": programs + os.pathsep + os.environ.get("PATH", os.defpath)}
        output(["pipx", "install", SEMGREP], deadline, tools, env, "Semgrep could not be installed, pipx exit")
        yield lambda args: output([os.path.join(programs, "semgrep"), *args], deadline, top, env, "Semgrep exit")


def read_report(raw):
    """The findings, the files read only in part and the count of files scanned, from Semgrep's JSON.
    An error's type with details is a list that starts with its name.
    """
    try:
        report = json.loads(raw)
        results, errors, scanned = report["results"], report["errors"], report["paths"]["scanned"]
        found = [(r["check_id"], r["extra"]["severity"], r["path"], r["start"]["line"]) for r in results]
        notes = [(error["level"], error.get("type"), error.get("path")) for error in errors]
        whole = all(isinstance(value, list) for value in (results, errors, scanned)) and all(
            isinstance(rule, str) and isinstance(severity, str) and isinstance(path, str) and type(line) is int
            for rule, severity, path, line in found)
    except (ValueError, KeyError, TypeError, AttributeError):
        whole = False
    if not whole:
        raise Unfinished("its output could not be read")
    if any(level not in ("warn", "info") for level, _, _ in notes):
        raise Unfinished("Semgrep reported an error")
    part = {}
    for _, kind, path in notes:
        kind = kind[0] if isinstance(kind, list) and kind else kind
        if not (isinstance(kind, str) and kind in PARSE_ERRORS and isinstance(path, str)):
            raise Unfinished("Semgrep could not check a file or run a rule")
        part[path] = None
    return found, part, len(scanned)


def report(found, part, scanned, gated):
    """Print the findings and return the exit code."""
    blocked = 0
    for rule, severity, path, line in found:
        blocks = gated and severity not in PASSING
        blocked += blocks
        say(f"{'BLOCKED' if blocks else 'found  '}  {rule} ({severity}) {path}:{line}")
    for path in part:
        say(f"not fully checked  {path}")
    say(f"{scanned} file{'' if scanned == 1 else 's'} scanned.")
    if not gated:
        summary = f"{len(found)} finding{'' if len(found) == 1 else 's'}, reported only."
    elif not blocked:
        summary = f"no new high-severity finding{' in what was checked' if part else ''}."
    else:
        many, them = ("s", "them") if blocked > 1 else ("", "it")
        summary = f"{blocked} new high-severity finding{many}. Fix {them}, or ask the owner to review {them}."
    say(summary + (" Findings in the files not fully checked can be missed." if part else ""))
    return 1 if blocked else 0


def scan(argv):
    """An empty argument is an error, so a lost workflow variable cannot turn the gate into a report.
    ARMATURE_SEMGREP_TIMEOUT, in seconds, can only shorten the time limit. SIGINT is reset because a
    child inherits an ignored one.
    """
    if len(argv) > 1 or (argv and not re.fullmatch("[0-9a-f]{40}|[0-9a-f]{64}", argv[0])):
        raise Unfinished("usage: run-semgrep.py [BASE_SHA], where BASE_SHA is a full commit id")
    limit = min(TIME_LIMIT, float(os.environ.get("ARMATURE_SEMGREP_TIMEOUT", TIME_LIMIT)))
    deadline = time.monotonic() + limit
    signal.signal(signal.SIGINT, signal.default_int_handler)
    baseline = ["--baseline-commit", argv[0]] if argv else []
    with installed(deadline) as semgrep:
        raw = semgrep(SCAN + baseline)
    return report(*read_report(raw), bool(argv))


def run(argv):
    """The exit code. Any error is 2, because Python's own exit code for one would read as a finding."""
    try:
        return scan(argv)
    except BaseException as err:
        why = str(err) if isinstance(err, Unfinished) else f"unexpected error: {type(err).__name__}"
        say(f"run-semgrep: the scan did not finish ({why}). This is not a finding, and not a pass.", sys.stderr)
        say(AGAIN, sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
