"""The one command: reads a project's records and writes a report outside the project.

Exit 0 means written, 1 written but a present source could not be read, 2 refused with nothing written.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

import report

MAX_REPORT_BYTES = 5 * 1024 * 1024


def _absent(_project):
    return None


SOURCES = tuple((name, "its records are not read in this version", "arrives in a later version", _absent)
                for name in report.SOURCE_NAMES)


class Refused(Exception):
    pass


def collect(project):
    """A source's reader returns None when the source is absent, else its findings."""
    findings, unread, not_measured = {}, [], []
    for name, why, how, read in SOURCES:
        try:
            found = read(project)
        except (OSError, ValueError) as error:
            unread.append({"source": name, "why": type(error).__name__})
            continue
        if found is None:
            not_measured.append({"source": name, "why": why, "how": how})
        for one in found or ():
            findings.setdefault(one["id"], one)
    return list(findings.values()), unread, not_measured


def head_of(project):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    try:
        out = subprocess.run(["git", "-C", str(project), "rev-parse", "--verify", "-q", "HEAD"],
                             capture_output=True, text=True, env=env, timeout=30).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return "unknown"
    return out if re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", out) else "unknown"


def read_capped(path):
    """A link is not followed, and a pipe or device cannot make the run wait."""
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise Refused("%s is not a regular file" % path)
        data = stream.read(MAX_REPORT_BYTES + 1)
    if len(data) > MAX_REPORT_BYTES:
        raise Refused("%s is too large" % path)
    return data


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
    names = sorted(os.listdir(folder), reverse=True) if folder.is_dir() else []
    for name in names:
        if report.RUN_PATTERN.fullmatch(name) and name < run and not (folder / name).is_symlink():
            try:
                return load_file(folder / name / "report.json")
            except (Refused, OSError, ValueError):
                continue
    return None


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
    """Renamed into place at the end, so a stopped run leaves nothing a later run would read."""
    text = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if len(text) > MAX_REPORT_BYTES:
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
    previous = load_file(args.previous) if args.previous is not None else newest_earlier(runs, run)
    findings, unread, not_measured = collect(project)
    result = report.compare(previous, {
        "schema": report.SCHEMA, "run": run, "head": head_of(project), "compared_with": None,
        "findings": findings, "gone": [], "unread": unread, "not_measured": not_measured})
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
