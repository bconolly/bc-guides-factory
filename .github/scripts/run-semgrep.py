#!/usr/bin/env python3
"""Run Semgrep and tell a new high-severity finding from a scan that did not run.

Usage: run-semgrep.py [BASE_SHA]
With BASE_SHA, a high-severity finding that is not on that commit blocks. Without it, report only.
Rules in .github/semgrep/ run too, once each of them has a test that passes.
Exit 0: nothing blocks. Exit 1: a blocking finding. Exit 2: the scan did not finish (fails closed).
Only the rule id, severity, path and line are printed: matched code can hold a secret, and Semgrep's
messages and errors can copy code. Details: docs/security-checks.md.

Without --error, findings leave Semgrep's exit code at 0, so any other code means it did not finish.
An unlisted severity blocks. A warning can mean a rule did not run on a file, so only one for a file
read in part (PARSE_ERRORS) passes, and the per rule timeout is raised from 5 seconds. pipx and pip
run code they find in their working folder, so Semgrep is installed from an empty one, not from the
pull request's checkout. TIME_LIMIT and GRACE together end inside the workflow's step limit.
"""

import collections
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
RULES = ".github/semgrep"
SCAN = ["scan", "--config", "p/default", "--json", "--metrics=off", "--disable-nosem",
        "--timeout", "30", "--exclude", RULES]
PASSING = {"INFO", "LOW", "MEDIUM", "WARNING"}
PARSE_ERRORS = {"Lexical error", "Syntax error", "Other syntax error", "AST builder error", "PartialParsing"}
NAMED_ERRORS = {"Timeout", "Out of memory", "Stack overflow", "Fixpoint timeout", "Too many matches"}
TIME_LIMIT = 530
GRACE = 10
AGAIN = ("Run the job again. If it fails again, check that the checkout has full history (fetch-depth: 0) "
         "and that semgrep.dev is reachable. If every run fails like this, see docs/security-checks.md.")
RULE_HELP = f"Fix the rule or its test in {RULES}: see docs/security-checks.md."
FILE_HELP = ("Running the job again will not help if the same file or rule fails every time: "
             "see docs/security-checks.md.")


LIST_RULES = """
import json, os, pathlib, sys
from ruamel.yaml import YAML
from semgrep.config_resolver import read_config_folder
from semgrep.rule_lang import prepend_rule_path

sys.path[:] = filter(None, sys.path)
os.chdir(sys.argv[1])
found = []
for _, text, path in read_config_folder(pathlib.Path(sys.argv[2])):
    try:
        found += [[path, prepend_rule_path(path, rule["id"]), str(rule["id"]), rule.get("mode")]
                  for rule in YAML(typ="safe", pure=True).load(text)["rules"]]
    except Exception:
        found.append([path, None, None, None])
print(json.dumps(found))
"""


class Unfinished(Exception):
    """Why there is no result, and what to do. Both are printed, so they never hold anything Semgrep wrote."""

    def __init__(self, why, advice=AGAIN):
        super().__init__(why)
        self.advice = advice


def stop(child):
    """Stop `child` and the processes in its group. A process that started its own session is not
    stopped, and neither is anything when this script itself gets a SIGTERM. SIGINT comes first: for
    the base scan Semgrep moves the checkout to that commit, and it can only move it back if it is not
    killed outright. A second interrupt during that wait must not leave it running.
    """
    try:
        if child.poll() is None:
            with contextlib.suppress(ProcessLookupError, subprocess.TimeoutExpired):
                os.killpg(child.pid, signal.SIGINT)
                child.wait(GRACE)
    finally:
        with contextlib.suppress(ProcessLookupError):
            os.killpg(child.pid, signal.SIGKILL)


def output(command, deadline, folder, env, failed, accept=0, advice=AGAIN):
    """The exit code (0 or `accept`) and the output, by file: a process left behind cannot hold it open."""
    with tempfile.TemporaryFile() as out:
        child = subprocess.Popen(command, cwd=folder, env=env, stdin=subprocess.DEVNULL, stdout=out,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            code = child.wait(max(0, deadline - time.monotonic()))
        except subprocess.TimeoutExpired:
            raise Unfinished("over the time limit") from None
        finally:
            stop(child)
        if code not in (0, accept):
            raise Unfinished(f"{failed} {code}", advice)
        out.seek(0)
        return code, out.read()


@contextlib.contextmanager
def installed(top, deadline):
    """A runner for the pinned Semgrep in `top`, and a lister of the rules it loads from RULES, run by its
    Python from outside the checkout. `semgrep` finds `pysemgrep` on PATH.
    """
    with tempfile.TemporaryDirectory() as tools:
        programs = os.path.join(tools, "bin")
        env = {**os.environ, "PIPX_HOME": os.path.join(tools, "home"), "PIPX_BIN_DIR": programs,
               "PIPX_MAN_DIR": os.path.join(tools, "man"), "PYTHONSAFEPATH": "1",
               "PATH": programs + os.pathsep + os.environ.get("PATH", os.defpath)}
        output(["pipx", "install", SEMGREP], deadline, tools, env, "Semgrep could not be installed, pipx exit")

        def semgrep(args, failed="Semgrep exit", **how):
            return output([os.path.join(programs, "semgrep"), *args], deadline, top, env, failed, **how)

        def list_rules():
            python = os.path.join(env["PIPX_HOME"], "venvs", "semgrep", "bin", "python")
            return output([python, "-I", "-c", LIST_RULES, top, RULES], deadline, tools, env,
                          "the local rules could not be listed, Semgrep's Python exit", advice=RULE_HELP)[1]

        yield semgrep, list_rules


def parsed(raw, pick):
    """`pick` applied to Semgrep's JSON. None, or an error while picking, means it could not be read."""
    try:
        got = pick(json.loads(raw))
    except (ValueError, KeyError, TypeError, AttributeError, IndexError):
        got = None
    if got is None:
        raise Unfinished("its output could not be read")
    return got


def read_report(raw):
    """The findings, the files read only in part and the count of files scanned, from Semgrep's JSON.
    An error's type with details is a list that starts with its name; only a NAMED_ERRORS one is printed.
    """
    def pick(report):
        results, errors, scanned = report["results"], report["errors"], report["paths"]["scanned"]
        found = [(r["check_id"], r["extra"]["severity"], r["path"], r["start"]["line"]) for r in results]
        notes = [(error["level"], error.get("type"), error.get("path")) for error in errors]
        whole = all(isinstance(value, list) for value in (results, errors, scanned)) and all(
            isinstance(rule, str) and isinstance(severity, str) and isinstance(path, str) and type(line) is int
            for rule, severity, path, line in found)
        return (found, notes, len(scanned)) if whole else None

    found, notes, scanned = parsed(raw, pick)
    if any(level not in ("warn", "info") for level, _, _ in notes):
        raise Unfinished("Semgrep reported an error")
    part, missed, unchecked = {}, {}, False
    for _, kind, path in notes:
        kind = kind[0] if isinstance(kind, list) and kind else kind
        kind = kind if isinstance(kind, str) else ""
        if kind in PARSE_ERRORS and isinstance(path, str):
            part[path] = None
            continue
        unchecked = True
        if isinstance(path, str):
            missed[f"{path} ({kind})" if kind in NAMED_ERRORS else path] = None
    if unchecked:
        for line in missed:
            say(f"not checked  {line}")
        raise Unfinished("Semgrep could not check a file or run a rule", FILE_HELP)
    return found, part, scanned


def has_local_rules(top):
    """Whether RULES holds a rule file. A folder that cannot be read is an error, not an empty one. A link is
    refused: its target can lie outside the protected paths, and Semgrep skips a linked folder.
    """
    def unreadable(err):
        if not isinstance(err, FileNotFoundError):
            raise err

    walked = list(os.walk(os.path.join(top, RULES), onerror=unreadable))
    paths = [os.path.join(parent, name) for parent, folders, files in walked for name in folders + files]
    links = [os.path.relpath(path, top) for path in [os.path.join(top, RULES), *paths] if os.path.islink(path)]
    refuse("link", links, "the local rules folder holds a link")
    return any(name.endswith((".yml", ".yaml")) for _, _, names in walked for name in names)


def refuse(label, names, why):
    """Stop, naming each of `names`, when there are any."""
    for name in sorted(set(names)):
        say(f"{label}  {name}")
    if names:
        raise Unfinished(why, RULE_HELP)


def plain(name):
    """Whether `name` may be printed. `--test` can name a check with a test file's text, which can hold a secret."""
    return re.fullmatch("[A-Za-z0-9._-]+", str(name))


def check_rules(semgrep, list_rules):
    """Stop unless each rule the scan will load has its own id, is not a join rule (its inner scan ignores
    `--disable-nosem` and drops errors) and has a passing test that expects a match. `--test` exits 0 for
    a rule with no test and omits an untested rule beside a tested one, so what it tested is compared with
    Semgrep's own list of rule files. Exit 1 with no failed rule is an autofix test.
    """
    rules = parsed(list_rules(), lambda found: [(file, full, name, mode) for file, full, name, mode in found])
    def label(file, full):
        return full if plain(full) else file

    refuse("not loaded", [file for file, full, _, _ in rules if full is None], "Semgrep could not load a local rule")
    joins = [label(file, full) for file, full, _, mode in rules if mode == "join"]
    refuse("join rule", joins, "join rules are not supported")
    times = collections.Counter(full for _, full, _, _ in rules)
    repeated = [label(file, full) for file, full, _, _ in rules if times[full] > 1]
    refuse("repeated id", repeated, "two local rules have the same id")
    code, raw = semgrep(["scan", "--test", "--json", "--metrics=off", "--disable-nosem", RULES],
                        "the local rule tests failed or did not run, Semgrep exit", accept=1, advice=RULE_HELP)
    checks, bare, broken = parsed(raw, lambda report: (
        [(config, rule, check["passed"], any(match["expected_lines"] for match in check["matches"].values()))
         for config, tested in report["results"].items() for rule, check in tested["checks"].items()],
        list(report["config_missing_tests"]),
        [error["filename"] for error in report["config_with_errors"]]))
    refuse("not loaded", broken, "Semgrep could not load a local rule")
    failed = [f"{config}  {rule}" if plain(rule) else config for config, rule, passed, _ in checks if passed is not True]
    refuse("test failed", failed, "a local rule test failed")
    if code:
        raise Unfinished("a local rule test failed", RULE_HELP)
    refuse("no test", bare, "a local rule has no test")
    tested = {(config, rule) for config, rule, _, expects in checks if expects}
    untested = [label(file, full) for file, full, name, _ in rules if (file, name) not in tested]
    refuse("no test", untested, "a local rule has no test")
    say(f"{len(rules)} local rule{'' if len(rules) == 1 else 's'} tested.")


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
    top = repo_top()
    local = has_local_rules(top)
    with installed(top, deadline) as (semgrep, list_rules):
        if local:
            check_rules(semgrep, list_rules)
        _, raw = semgrep(SCAN + (["--config", RULES] if local else []) + baseline)
    return report(*read_report(raw), bool(argv))


def run(argv):
    """The exit code. Any error is 2, because Python's own exit code for one would read as a finding."""
    try:
        return scan(argv)
    except BaseException as err:
        why = str(err) if isinstance(err, Unfinished) else f"unexpected error: {type(err).__name__}"
        say(f"run-semgrep: the scan did not finish ({why}). This is not a finding, and not a pass.", sys.stderr)
        say(err.advice if isinstance(err, Unfinished) else AGAIN, sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
