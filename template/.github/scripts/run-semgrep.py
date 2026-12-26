#!/usr/bin/env python3
"""Run Semgrep and tell a new high-severity finding from a scan that did not run.

Usage: run-semgrep.py [BASE_SHA]

With BASE_SHA, a finding that is not on that commit and is of high severity blocks. Without it,
findings are only reported.
Exit 0: nothing blocks. Exit 1: a blocking finding. Exit 2: the scan did not finish (fails closed).
Only the rule id, severity, path and line are printed: matched code can hold a secret, and Semgrep's
messages and errors can copy code. Details: docs/security-checks.md.

Semgrep runs without --error, so findings leave its exit code at 0 and any other code means the
scan did not finish. A severity that PASSING does not list blocks, so a new name for a high one
cannot pass. TIME_LIMIT is under the workflow's step limit, so a slow scan still says why it failed.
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
    from ci_text import say
except Exception as err:
    print(f"run-semgrep: cannot load ci_text.py ({type(err).__name__})", file=sys.stderr)
    sys.exit(2)

SEMGREP = "semgrep==1.189.0"
SCAN = ["scan", "--config", "p/default", "--json", "--metrics=off", "--disable-nosem",
        "--exclude", ".github/semgrep"]
PASSING = {"INFO", "LOW", "MEDIUM", "WARNING"}
TIME_LIMIT = 540


class Unfinished(Exception):
    """Why there is no result. It is printed, so it never holds anything Semgrep wrote, and only the
    type of any other error is printed."""


def semgrep(args, deadline):
    """What one Semgrep run writes to stdout. It and every process it starts stop by `deadline`.

    stdout is a file, not a pipe, so a process left behind cannot hold the read open.
    """
    command = ["pipx", "run", "--spec", SEMGREP, "semgrep", *args]
    with tempfile.TemporaryFile() as out:
        child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=out,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            code = child.wait(max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            raise Unfinished("over the time limit") from None
        finally:
            with contextlib.suppress(ProcessLookupError):
                os.killpg(child.pid, signal.SIGKILL)
        if code:
            raise Unfinished(f"Semgrep exit {code}")
        out.seek(0)
        return out.read()


def read_report(raw):
    """The findings, and the files read only in part, from Semgrep's JSON."""
    try:
        report = json.loads(raw)
        results, errors = report["results"], report["errors"]
        found = [(r["check_id"], r["extra"]["severity"], r["path"], r["start"]["line"]) for r in results]
        levels = [error["level"] for error in errors]
        part = [error["path"] for error in errors if isinstance(error.get("path"), str)]
        whole = isinstance(results, list) and isinstance(errors, list) and all(
            isinstance(rule, str) and isinstance(severity, str) and isinstance(path, str) and type(line) is int
            for rule, severity, path, line in found)
    except (ValueError, KeyError, TypeError, AttributeError):
        whole = False
    if not whole:
        raise Unfinished("its output could not be read")
    if any(level not in ("warn", "info") for level in levels):
        raise Unfinished("Semgrep reported an error")
    return found, dict.fromkeys(part)


def report(found, part, gated):
    """Print the findings and return the exit code."""
    blocked = 0
    for rule, severity, path, line in found:
        blocks = gated and severity not in PASSING
        blocked += blocks
        say(f"{'BLOCKED' if blocks else 'found  '}  {rule} ({severity}) {path}:{line}")
    for path in part:
        say(f"partly read  {path}")
    if not gated:
        say(f"{len(found)} finding{'' if len(found) == 1 else 's'}, reported only.")
    elif not blocked:
        say("no new high-severity finding.")
    else:
        many, them = ("s", "them") if blocked > 1 else ("", "it")
        say(f"{blocked} new high-severity finding{many}. Fix {them}, or ask the owner to review {them}.")
    return 1 if blocked else 0


def scan(argv):
    """An empty argument is an error, so a lost workflow variable cannot turn the gate into a report.
    ARMATURE_SEMGREP_TIMEOUT, in seconds, can only shorten the time limit.
    """
    if len(argv) > 1 or (argv and not re.fullmatch("[0-9a-f]{40}|[0-9a-f]{64}", argv[0])):
        raise Unfinished("usage: run-semgrep.py [BASE_SHA], where BASE_SHA is a full commit id")
    limit = min(TIME_LIMIT, float(os.environ.get("ARMATURE_SEMGREP_TIMEOUT", TIME_LIMIT)))
    deadline = time.monotonic() + limit
    baseline = ["--baseline-commit", argv[0]] if argv else []
    return report(*read_report(semgrep(SCAN + baseline, deadline)), bool(argv))


def run(argv):
    """The exit code. Any error is 2, because Python's own exit code for one would read as a finding."""
    try:
        return scan(argv)
    except BaseException as err:
        why = str(err) if isinstance(err, Unfinished) else f"unexpected error: {type(err).__name__}"
        say(f"run-semgrep: the scan did not finish ({why}). This is not a finding, and not a pass.", sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
