"""The readers for the harness records and the rules over them.

A record is untrusted. Only ids, dates, line numbers and counts leave this module, inside fixed sentences.
A reader returns None when its records are absent, raises Unreadable when they are present and cannot be
read, and otherwise returns its findings.
"""
import contextlib
import errno
import functools
import hashlib
import itertools
import os
import re
import signal
import stat
import subprocess
import tempfile
import time
from collections import Counter
from datetime import datetime, timedelta
from pathlib import Path

import report

MAX_BYTES = 5 * 1024 * 1024
MAX_KEY_DOTS = 16
MAX_ROWS = 2000
MAX_IDS = 20
MAX_SUBJECT = 200
MAX_ENTRIES = 20000
MAX_CONFIG = 256 * 1024
TIMEOUT = 60
GIT_TIMEOUT = 30
OBSERVATIONS = Path(__file__).resolve().parents[5] / "template/.claude/skills/build-slice/observations.sh"
EVALS, TASKS = "docs/evals.md", "docs/eval-tasks.md"
PROGRESS, PLAN = "docs/plan/progress.md", "docs/plan/plan.md"
RECORD_PARENTS = ("docs/plan/items", "docs/plan/archive")
_ITEM = re.compile(r"[A-Za-z0-9._-]{1,64}")
_TOKEN = re.compile(r"(?:%s(?=FIX-[0-9]))?[A-Za-z0-9]+(?:[._-][A-Za-z0-9]+)*" % report.BUG_ITEM)
DATE = re.compile(report.DAY_PATTERN)
_CELL = re.compile(r":?-{3,}:?")
_NAMED = re.compile(r"[ \t]*(%s)[ \t][^\n]*" % report.SLICE_WORD)
_BLANKS = re.compile(r"[ \t]{2,}")
_VERDICT = re.compile(r"[*_` ]*(helped|hurt|no observed effect|confounded)\b", re.IGNORECASE)
_TOML_QUOTED = "|".join((r"""\"{3}(?:\\.|[^\\"]++|"(?!""))*+(?:"{3,5}|\\?\Z)""", r"""'{3}(?:[^']++|'(?!''))*+(?:'{3,5}|\Z)""",
                         r"""\"(?:\\.|[^"\\\n]++)*+"?""", r"""'[^'\n]*+'?""", r"#[^\n]*+"))
_KEY_END = re.compile(r"[\[\]{}=,\n]")
_MISSES = ["date", "task", "what slipped", "caught by", "gate that should have caught it", "times seen"]
_TASKS = ["id", "input", "criteria", "check", "source", "status"]
_RUNS = ["date", "change", "task", "result", "evidence"]


class Refused(Exception):
    def __init__(self, message, why="refused"):
        super().__init__(message)
        self.why = why


class Bad(ValueError):
    """A record that does not have the expected shape, told in fixed words."""


class Unreadable(ValueError):
    """Carries the reason in fixed words, never text from a record."""


def read_capped(path):
    """A link is not followed, and a pipe or device cannot make the run wait."""
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise Refused("%s is not a regular file" % path, "not a regular file")
        data = stream.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise Refused("%s is too large" % path, "too large")
    return data


def toml_tokens(text):
    """Each string and comment of a TOML text. Possessive, so that no state is kept for each character; that
    needs Python 3.11, so it is compiled on use and not on import.
    """
    return re.compile(_TOML_QUOTED, re.S).finditer(text)


def require(ok, rule):
    if not ok:
        raise Bad(rule)


@contextlib.contextmanager
def parsing(text, most, form):
    """Refuses a `text` of more than `most` bytes, and tells a parser's failure in fixed words. Its own message
    can quote the file, so it is never passed on.
    """
    require(len(text.encode()) <= most, "too large")
    try:
        yield
    except RecursionError:
        raise Bad("nested too deeply") from None
    except MemoryError:
        raise Bad("too large for the memory available") from None
    except Bad:
        raise
    except ValueError:
        raise Bad("not valid %s" % form) from None


def toml_of(text, most):
    """The tables of a TOML file of at most `most` bytes; every failure is told in fixed words.

    The parser's time and memory grow with the parts of a key times the keys below it, so a key of more than
    MAX_KEY_DOTS dots is refused before it sees the text. A key lies on one line, between brackets, braces,
    commas and `=`, once every string and comment is out. A string left open takes the rest of the text, which
    is safe as the parser stops there too.
    """
    with parsing(text, most, "TOML"):
        try:
            import tomllib
        except ImportError:
            raise Bad("this Python cannot read TOML, it needs 3.11 or newer") from None
        bare = re.sub(_TOML_QUOTED, "q", text.replace("\r\n", "\n"), flags=re.S)
        if any(part.count(".") > MAX_KEY_DOTS for part in _KEY_END.split(bare)):
            raise Bad("a key has too many dotted parts")
        return tomllib.loads(text)


def _child_env(path):
    """A child gets no token or setting from the caller's environment."""
    return {"PATH": path, "LC_ALL": "C"}


def _run(argv, timeout, **options):
    """Runs argv in its own process group, so that a stop also reaches what it started."""
    with subprocess.Popen(argv, stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                          start_new_session=True, **options) as child:
        try:
            out = child.communicate(timeout=timeout)[0]
        except BaseException:
            with contextlib.suppress(ProcessLookupError):
                os.killpg(child.pid, signal.SIGKILL)
            raise
    if child.returncode:
        raise subprocess.CalledProcessError(child.returncode, argv)
    return out


def git_output(project, *args):
    """The project is untrusted: its config must not make git run a program, fetch or open a bare lookalike."""
    env = dict(_child_env(os.environ.get("PATH", os.defpath)), GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
               GIT_TERMINAL_PROMPT="0", GIT_LITERAL_PATHSPECS="1", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    settings = ("safe.bareRepository=explicit", "core.fsmonitor=false", "core.hooksPath=" + os.devnull,
                "core.attributesFile=" + os.devnull, "log.showSignature=false")
    argv = ["git", "-C", str(project), *(part for setting in settings for part in ("-c", setting)), *args]
    return _run(argv, GIT_TIMEOUT, stdout=subprocess.PIPE, text=True, env=env).strip()


def _reason(error):
    if isinstance(error, Bad):
        return str(error)
    if isinstance(error, Refused):
        return error.why
    if isinstance(error, UnicodeError):
        return "not UTF-8 text"
    if isinstance(error, subprocess.TimeoutExpired):
        return "timed out"
    if isinstance(error, subprocess.CalledProcessError):
        return "%s failed" % ("git" if error.cmd[0] == "git" else "observations.sh")
    if isinstance(error, OSError):
        return "a symbolic link" if error.errno == errno.ELOOP else "could not be opened"
    return "a value in it could not be read"


@contextlib.contextmanager
def fixed_reasons():
    """Any failure to read leaves as Unreadable, so a message never holds a path or text from a record."""
    try:
        yield
    except Unreadable:
        raise
    except (OSError, ValueError, RuntimeError, Refused, subprocess.SubprocessError) as error:
        raise Unreadable(_reason(error)) from None


def reader(read):
    @functools.wraps(read)
    def guarded(project, *args):
        with fixed_reasons():
            return read(Path(project).resolve(), *args)
    return guarded


def _unlinked(project, name):
    """The path, unless a link anywhere on the way could lead outside the project or leave something out."""
    path = project / name
    if path.resolve() != path:
        raise Refused("%s is reached through a symbolic link" % name, "a symbolic link")
    return path


def _refuse_other_case(path, name):
    """A case-sensitive disk reads such a name as absent, so the record would be left out without a word."""
    try:
        found = os.listdir(path.parent)
    except (FileNotFoundError, NotADirectoryError):
        return
    if any(other != path.name and other.casefold() == path.name.casefold() for other in found):
        raise Refused("%s is named in another letter case" % name, "a record is named in another letter case")


def text_of(project, name):
    """None when absent. A link anywhere on the way is refused, so nothing outside the project is read."""
    path = project / name
    _refuse_other_case(path, name)
    try:
        path.lstat()
    except FileNotFoundError:
        _unlinked(project, name)
        return None
    return read_capped(_unlinked(project, name)).decode("utf-8")


def _is_separator(line):
    """Read cell by cell: one pattern over the whole line can take exponential time."""
    return line.startswith("|") and all(_CELL.fullmatch(c.strip()) for c in line[1:].removesuffix("|").split("|"))


def _tables(text):
    """Returns (heading, header, rows) for each table. A blank line does not end one."""
    lines = text.split("\n")
    heading, tables, rows = "", [], None
    for n, line in enumerate(lines, 1):
        line = line.strip()
        if line.startswith("## "):
            heading, rows = line[3:].strip().casefold(), None
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.removeprefix("|").removesuffix("|"))]
        if n < len(lines) and _is_separator(lines[n].strip()):
            rows = []
            tables.append((heading, [c.casefold() for c in cells], rows))
        elif rows is not None and not _is_separator(line):
            rows.append((n, cells))
    return tables


def _rows(rows, header):
    if len(rows) > MAX_ROWS or any(len(cells) < len(header) for _, cells in rows):
        raise Bad("too many rows or a short row")
    return rows


def _section(text, heading, header):
    """The rows under `## heading`, or None without that heading."""
    if not any(line.strip().casefold() == "## " + heading for line in text.split("\n")):
        return None
    found = [rows for name, top, rows in _tables(text) if name == heading and top == header]
    if not found:
        raise Bad("no %s table" % heading)
    return _rows([row for rows in found for row in rows], header)


def _cite(path, lines):
    return [{"path": path, "line": n} for n in lines]


def _finding(rule, subject, severity, path, lines, detail=None):
    return report.finding(rule, subject, severity, _cite(path, lines), detail or report.RULES[rule][2])


def _digest(text):
    return hashlib.sha256(text.encode()).hexdigest()[:16]


def _bounded(key):
    """Short enough for a report to hold, and still different for different rows."""
    return key if len(key) <= MAX_SUBJECT else "%s %s" % (key[:MAX_SUBJECT], _digest(key))


def _miss_ids(cell):
    """A qualified word that is no id, such as BUG-7/FIX-1a, still names its bug."""
    words = (t if report.is_id(t) else t.partition("/")[0] for t in _TOKEN.findall(cell))
    return [w for w in words if report.is_id(w)][:MAX_IDS]


def _miss_keys(rows):
    """Yields (line, key, ids, cells). A decision names the key, so it is bound to what the row says slipped,
    and survives a moved row. Identical rows also say how many they are, so a decision on one never passes to
    another when a copy is added or removed.
    """
    keyed = []
    for n, cells in rows:
        ids = _miss_ids(cells[1])
        date = cells[0] if DATE.fullmatch(cells[0]) else "no date"
        key = _bounded("%s %s" % (date, " ".join(ids) or "no task id"))
        keyed.append((n, "%s #%s" % (key, _digest(cells[2])), ids, cells))
    copies, seen = Counter(key for _, key, _, _ in keyed), Counter()
    for n, key, ids, cells in keyed:
        seen[key] += 1
        yield n, key if copies[key] == 1 else "%s (%d of %d)" % (key, seen[key], copies[key]), ids, cells


def _repeated(misses):
    gates, found = {}, []
    for n, key, _, cells in misses:
        if not re.fullmatch(r"[0-9]{1,4}", cells[-1]):
            raise Bad("times seen is not a number")
        times = int(cells[-1])
        if times >= 2:
            found.append(_finding("repeated-miss", "%s seen %d" % (key, times), "medium", EVALS, [n], report.SEEN % times))
        gate = " ".join(cells[-2].casefold().split())
        if gate:
            gates.setdefault(gate, []).append((n, key))
    for gate, group in gates.items():
        if len(group) > 1:
            shared = _digest("\n".join([gate, *sorted(key for _, key in group)]))
            found.append(_finding("repeated-miss", "gate of %d rows #%s" % (len(group), shared), "medium", EVALS,
                                  [n for n, _ in group], report.SHARED_GATE % len(group)))
    return found


def _bugs(ids):
    """The items that qualified ids belong to. A bug item has one task, so its own id stands for that task."""
    return {i.partition("/")[0] for i in ids if "/" in i}


@reader
def reviewer_misses(project):
    evals = text_of(project, EVALS)
    rows = None if evals is None else _section(evals, "reviewer misses", _MISSES)
    if rows is None:
        return None
    tasks = text_of(project, TASKS)
    approved = (None if tasks is None else _section(tasks, "tasks", _TASKS)) or []
    named = {t for _, cells in approved for t in _TOKEN.findall(cells[-2])}
    misses, bugs_named = list(_miss_keys(rows)), _bugs(named)
    open_misses = [_finding("miss-without-eval", key, "medium", EVALS, [n]) for n, key, ids, _ in misses
                   if not (named & {*ids, *_bugs(ids), report.finding_id("miss-without-eval", key)}
                           or bugs_named.intersection(ids))]
    return open_misses + _repeated(misses)


@reader
def change_verdicts(project):
    text = text_of(project, EVALS)
    tables = [(top, rows) for _, top, rows in _tables(text or "") if top[-1] == "verdict"]
    if not tables:
        return None
    if sum(len(rows) for _, rows in tables) > MAX_ROWS:
        raise Bad("too many rows or a short row")
    missing = [n for top, rows in tables for n, cells in _rows(rows, top) if not _VERDICT.match(cells[-1])]
    if not missing:
        return []
    return [_finding("verdict-missing", EVALS, "low", EVALS, missing,
                     "%d changes have no recorded verdict" % len(missing))]


def day_of(text):
    return datetime.strptime(text, report.DAY_FORMAT).date()


def real_day(text):
    """The date in a dd/mm/yyyy string, or None."""
    try:
        return day_of(text) if isinstance(text, str) and DATE.fullmatch(text) else None
    except ValueError:
        return None


def ahead(day, today):
    """An owner ahead of UTC writes tomorrow's date, so only a later one is in the future."""
    return day - today > timedelta(days=1)


def _changed_since(project, runs):
    """The line of the last run, when the harness has a commit dated after it."""
    if not runs:
        return None
    last, line = max((day_of(cells[0]).isoformat(), n) for n, cells in runs)
    changed = git_output(project, "log", "-1", "--format=%cs", "--ignore-missing", "HEAD", "--", ".claude", "template/.claude")
    return line if changed > last else None


@reader
def evals(project):
    text = text_of(project, TASKS)
    if text is None:
        return None
    tasks, runs = _section(text, "tasks", _TASKS), _section(text, "runs", _RUNS)
    if tasks is None or runs is None:
        return None
    ran = [(n, cells) for n, cells in runs if cells[3].casefold().startswith(("pass", "fail"))]
    done = {cells[2] for _, cells in ran}
    never = [n for n, cells in tasks
             if report.is_id(cells[0]) and cells[0] not in done and "retired:" not in cells[-1].casefold()]
    found = []
    if never:
        found.append(_finding("evals-not-run", "never run", "medium", TASKS, never,
                              "%d approved eval tasks have never been run" % len(never)))
    line = _changed_since(project, ran)
    if line:
        found.append(_finding("evals-not-run", "changed after the last run", "medium", TASKS, [line],
                              "The harness changed after the last eval run"))
    return found


_ROUTED = re.compile(
    r"OBSERVATION ([A-Za-z0-9._-]+) \| Findings are routed by severity \| sent back and fixed \(f\) ([0-9]{1,6}), "
    r"deferred \(d\) ([0-9]{1,6}), owner-accepted \(a\) ([0-9]{1,6}), withdrawn \(w\) ([0-9]{1,6}); "
    r"done tasks that closed at review turn 3 or 4: ([0-9]{1,6}) of [0-9]{1,6}\. Severity is not in the record, "
    r"so deferred high-severity findings are not checked here")
_UNCLOSED = re.compile(r"OBSERVATION [A-Za-z0-9._-]+ \| Closing turn is recorded \| ([0-9]{1,6}) done task.*")
_OTHER = re.compile(r"OBSERVATION [A-Za-z0-9._-]+ \| (False alarm rate is known|Closing turn field is checked) \| .*")


def _slice_column(cells):
    """Where plan-slices.sh reads the slice under this header, or 0 when the header names no Slice column."""
    named = [i for i in range(2, len(cells) - 1) if re.sub(r"[ \t`*]", "", cells[i].lower()) == "slice"]
    return named[-1] if named else 0


def _cut(line, column):
    """The line with its slice cell cut to the id, when the cell goes on to name the slice. plan-slices.sh splits
    on every pipe, so after an escaped one the cell at this place is not the slice cell.
    """
    cells = line.split("|", column + 1)
    if column < len(cells) and not any(cell.endswith("\\") for cell in cells[1:column]):
        if match := _NAMED.fullmatch(cells[column]):
            cells[column] = " %s " % match[1]
    return "|".join(cells)


def _scratch_plan(plan):
    """plan.md as observations.sh is to read it. A table headed by a task id is read by its Slice column: its
    cells are cut to the id, and without that column its rows are left out, or the second cell would be taken
    for the slice. Any other table is passed on. As in plan-slices.sh, a heading ends a table's header. A run of
    blanks in a row is made one, as the script takes quadratic time to strip a long one.
    """
    lines, kept, column = plan.split("\n"), [], None
    for n, line in enumerate(lines, 1):
        if line.startswith("## "):
            column = None
        elif line.lstrip(" \t").startswith("|"):
            line = _BLANKS.sub(" ", line)
            if re.search("task[ ]*id", line.split("|", 2)[1].lower()):
                column = _slice_column(line.split("|"))
            elif n < len(lines) and _is_separator(lines[n].strip()):
                column = None
            elif column == 0:
                continue
            elif column:
                line = _cut(line, column)
        kept.append(line)
    return "\n".join(kept)


def _parsed(output, task):
    """(slice, counts) of a one-row run, or None for a row that is not a done task. An id of letters alone
    could be any capital word, so it counts only when the task is named after it.
    """
    lines = output.split("\n")
    if output == "NO DONE ROWS TO OBSERVE\n":
        return None
    if len(lines) < 3 or lines[-1] or not lines[-2].startswith("CANDIDATES ONLY:"):
        raise Bad("unexpected output from observations.sh")
    routed, unclosed = None, 0
    for line in lines[:-2]:
        if match := _ROUTED.fullmatch(line):
            routed = match
        elif match := _UNCLOSED.fullmatch(line):
            unclosed = int(match[1])
        elif not _OTHER.fullmatch(line):
            raise Bad("unexpected output from observations.sh")
    if not routed:
        raise Bad("unexpected output from observations.sh")
    name = routed[1]
    if not (report.is_id(name) or report.is_slice(name) and task.startswith(name + "-")):
        name = "unknown"
    return name, [1, *(int(routed[i]) for i in range(2, 7)), unclosed]


def _observe(folder, line, deadline):
    """Runs Armature's own copy of the script, never the project's, on one row. It alone parses the row."""
    (folder / "progress.md").write_text(line + "\n", encoding="utf-8")
    with open(folder / "out", "wb") as out:
        _run(["bash", str(OBSERVATIONS), str(folder / "progress.md")], deadline - time.monotonic(),
             stdout=out, cwd=folder, env=_child_env(os.defpath))
    task = re.sub(r"[^A-Za-z0-9._-]", "", line.split("|")[1])
    return _parsed(read_capped(folder / "out").decode("utf-8"), task)


def _folders(project):
    """Each folder directly in RECORD_PARENTS, in name order whatever order the disk lists them. All that lies
    below is listed too, within the same limit: a link is refused, and so is a progress.md anywhere else, which
    would be left out of the counts.
    """
    left = MAX_ENTRIES
    for parent in RECORD_PARENTS:
        _refuse_other_case(_unlinked(project, parent), parent)
        pending = [(parent, 0)]
        while pending:
            folder, depth = pending.pop()
            try:
                with os.scandir(project / folder) as entries:
                    found = list(itertools.islice(entries, left + 1))
            except FileNotFoundError:
                continue
            if len(found) > left:
                raise Bad("too many record files and folders")
            left -= len(found)
            for entry in sorted(found, key=lambda e: e.name):
                if entry.is_symlink():
                    raise Refused("%s holds a symbolic link" % parent, "a symbolic link")
                if entry.name.casefold() == "progress.md" and depth != 1:
                    raise Bad("a progress.md is not directly inside a record folder")
                if entry.is_dir(follow_symlinks=False):
                    child = "%s/%s" % (folder, entry.name)
                    pending.append((child, depth + 1))
                    if not depth:
                        yield child


def _records(project):
    """(progress.md path, its text, the plan beside it) for docs/plan and each folder that holds a progress.md.
    One at a time, so that many large records are never held together. A folder's name goes into the report as
    part of the path, so it must be an item id.
    """
    for folder in itertools.chain([PROGRESS.rpartition("/")[0]], _folders(project)):
        path = folder + "/progress.md"
        text = text_of(project, path)
        if text is None:
            continue
        if not _ITEM.fullmatch(folder.rpartition("/")[2]):
            raise Bad("a record folder is not named by an item id")
        yield path, text, text_of(project, folder + "/plan.md") or ""


def _in_time(deadline):
    if time.monotonic() >= deadline:
        raise subprocess.TimeoutExpired("observations.sh", TIMEOUT)


def _outcomes(records):
    """{slice: ([tasks, f, d, a, w, late, unclosed], evidence)}, one script run per row to learn its line.
    MAX_ROWS and TIMEOUT hold over all records together.
    """
    slices, total, deadline = {}, 0, time.monotonic() + TIMEOUT
    with tempfile.TemporaryDirectory() as made:
        folder = Path(made)
        for path, text, plan in records:
            _in_time(deadline)
            rows = [(n, line) for n, line in enumerate(text.split("\n"), 1)
                    if line.lstrip().startswith("|") and "done" in re.sub(r"[`*_ \t\r]", "", line).lower()]
            total += len(rows)
            if total > MAX_ROWS:
                raise Bad("too many rows or a short row")
            (folder / "plan.md").write_text(_scratch_plan(plan), encoding="utf-8")
            for n, line in rows:
                _in_time(deadline)
                if seen := _observe(folder, line, deadline):
                    counts, cited = slices.setdefault(seen[0], ([0] * 7, []))
                    counts[:] = [a + b for a, b in zip(counts, seen[1])]
                    cited += _cite(path, [n])
    return slices


@reader
def review_outcomes(project):
    """Counts per slice rather than findings, over the root, item and archived records. Without a plan beside
    it, only a fix task names its slice.
    """
    records = _records(project)
    first = next(records, None)
    if first is None:
        return None
    return [dict(zip(report.COUNTS, counts), slice=name, evidence=cited)
            for name, (counts, cited) in _outcomes(itertools.chain([first], records)).items()]


def missing(name, how="add the table the harness keeps there"):
    """(why, how to turn it on) for a source whose record is absent."""
    return "no record in " + name, how


READERS = {
    "evals": (*missing(TASKS), evals),
    "reviewer misses": (*missing(EVALS), reviewer_misses),
    report.OUTCOMES: (*missing(PROGRESS), review_outcomes),
    "change verdicts": (*missing(EVALS), change_verdicts),
}
