"""The one command: reads a project's records and writes a report outside the project.

Exit 0 means written, 1 written but a present source could not be read, 2 refused with nothing written.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

import baseline
import decisions
import rag_use
import records
import report
from records import MAX_BYTES, Refused, read_capped


READERS = {**records.READERS, report.COVERAGE: (
    *records.missing(baseline.CONFIG, "list the app's user flows there; see the sre README"), baseline.read),
    report.LOGGING: (*records.missing(
        baseline.CONFIG, "list each Worker's Wrangler file as a [[worker]] entry; see the sre README"), baseline.workers)}
SOURCES = tuple((name, *READERS[name]) for name in report.SOURCE_NAMES if name != report.RAG)


def distinct(found):
    """One finding per id. An id stands for one subject, so two subjects under it are not merged."""
    by_id = {}
    for one in found:
        if by_id.setdefault(one["id"], one)["subject"] != one["subject"]:
            raise records.Unreadable("two different findings share one id")
    return list(by_id.values())


def collect(project, today=None, figures=None):
    """A source's reader returns None when the source is absent, else its findings or outcomes. The readers of
    sre.toml also return the report's figures, which are put in `figures` under their source.
    """
    findings, outcomes, unread, not_measured = [], [], [], []
    for name, why, how, read in SOURCES:
        counted = None
        try:
            if read in (baseline.read, baseline.workers):
                found, counted = read(project, today) or (None, None)
            else:
                found = read(project)
            if found is not None and name != report.OUTCOMES:
                found = distinct(found)
        except (OSError, ValueError) as error:
            why = str(error) if isinstance(error, records.Unreadable) else type(error).__name__
            unread.append({"source": name, "why": why})
            continue
        if figures is not None and counted is not None:
            figures[name] = counted
        if found is None:
            not_measured.append({"source": name, "why": why, "how": how})
        (outcomes if name == report.OUTCOMES else findings).extend(found or ())
    return findings, outcomes, unread, not_measured


def decided(project, today):
    """(latest decisions, None), or (None, why) when the file is present and cannot be read."""
    try:
        return decisions.latest(project, today), None
    except records.Unreadable as error:
        return None, str(error)


def head_of(project):
    try:
        out = records.git_output(project, "rev-parse", "--verify", "-q", "HEAD")
    except (OSError, subprocess.SubprocessError):
        return "unknown"
    return out if re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", out) else "unknown"


def load_file(path):
    return report.load_report(read_capped(path).decode("utf-8"))


def runs_folder(project):
    folder = Path.home()
    name = re.sub(r"[^A-Za-z0-9._-]", "-", project.name)
    for part in (".armature-sre", "runs", "%s-%s" % (name, hashlib.sha256(os.fsencode(project)).hexdigest()[:8])):
        folder = folder / part
        if folder.is_symlink():
            raise Refused("%s is a symbolic link" % folder)
    return folder


def newest_earlier(folder, run):
    """(the newest loadable earlier report or None, whether one was found and every one was refused)."""
    refused = False
    names = sorted(os.listdir(folder), reverse=True) if folder.is_dir() else []
    for name in names:
        if report.RUN_PATTERN.fullmatch(name) and name < run and not (folder / name).is_symlink():
            try:
                return load_file(folder / name / "report.json"), False
            except FileNotFoundError:
                continue
            except (Refused, OSError, ValueError):
                refused = True
    return None, refused


def checked_out(path, project):
    if path.is_symlink():
        raise Refused("%s is a symbolic link" % path)
    path = path.resolve()
    if path == project or project in path.parents:
        raise Refused("the report folder %s is inside the project" % path)
    if path.exists() and (not path.is_dir() or any(path.iterdir())):
        raise Refused("%s is not an empty folder" % path)
    return path


def write(out, result):
    """Renamed into place at the end, so a stopped run leaves nothing a later run would read.

    A report the next run could not load is refused, or its findings would silently be forgotten.
    """
    text = json.dumps(result, indent=2, sort_keys=True) + "\n"
    report.load_report(text)
    if len(text) > MAX_BYTES:
        raise Refused("the report is too large to be read back")
    out.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".tmp-", dir=out.parent))
    try:
        (temporary / "report.json").write_text(text, encoding="utf-8")
        (temporary / "report.md").write_text(report.render(result), encoding="utf-8")
        os.rename(temporary, out)
    except BaseException:
        shutil.rmtree(temporary, ignore_errors=True)
        raise


def run_report(args, now):
    project = Path(args.project).resolve(strict=True)
    if not project.is_dir():
        raise Refused("%s is not a folder" % project)
    run = now.strftime(report.RUN_FORMAT)
    runs = runs_folder(project)
    out = checked_out(Path(args.out) if args.out is not None else runs / run, project)
    previous, refused = (load_file(args.previous), False) if args.previous is not None else newest_earlier(runs, run)
    figures = {}
    findings, outcomes, unread, not_measured = collect(project, now.date(), figures)
    rag = rag_use.read(args.rag_log, args.rag_eval, now)
    findings += rag["findings"]
    unread += rag["unread"]
    not_measured += rag["not_measured"]
    latest, why = decided(project, now.date())
    closed = 0
    if why:
        unread.append({"source": report.DECISIONS, "why": why})
    else:
        standing = [f for f in findings if not report.closes(latest, f)]
        closed, findings = len(findings) - len(standing), standing
    result = report.tally(report.compare(previous, {
        "schema": report.SCHEMA, "run": run, "head": head_of(project), "compared_with": None,
        "findings": findings, "gone": [], "outcomes": outcomes, "unread": unread, "not_measured": not_measured,
        "decisions": None, "refused_earlier": refused, "coverage": figures.get(report.COVERAGE),
        "logging": figures.get(report.LOGGING), "rag_calls": rag["rag_calls"],
        "rag_quality": rag["rag_quality"]}), latest, closed)
    write(out, result)
    return out / "report.md", 1 if unread else 0


def announce(written):
    """The report is already written, so a failing output must not change the exit code."""
    if sys.stdout is None:
        return
    encoding = sys.stdout.encoding or "utf-8"
    line = "report written to %s" % written
    try:
        print(line.encode(encoding, "backslashreplace").decode(encoding), flush=True)
    except OSError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())


def parse(argv):
    parser = argparse.ArgumentParser(prog="sre", allow_abbrev=False)
    command = parser.add_subparsers(dest="command", required=True).add_parser("report", allow_abbrev=False)
    command.add_argument("--project", default=".")
    command.add_argument("--out")
    command.add_argument("--previous")
    command.add_argument("--rag-log")
    command.add_argument("--rag-eval")
    return parser.parse_args(argv)


def main(argv, now=None):
    args = parse(argv)
    try:
        written, code = run_report(args, now or datetime.now(timezone.utc))
    except (Refused, OSError, ValueError, RuntimeError) as error:
        print("sre: refused: %s" % error, file=sys.stderr)
        return 2
    announce(written)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
