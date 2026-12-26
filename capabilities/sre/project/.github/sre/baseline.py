"""Reads docs/sre/sre.toml, the user flows and Workers the owner declares, and checks them, docs/plan/ux.md
and the listed Wrangler files for gaps.

All are untrusted. Only flow ids, dates, line numbers, counts, settings, fixed words and the listed paths and
environment names leave this module, so that no other text written in them reaches a report, an error or the
terminal.
"""
import contextlib
import re
import subprocess
from datetime import datetime, timezone

import records
import report
import wrangler

CONFIG = "docs/sre/sre.toml"
UX = "docs/plan/ux.md"
MAX_TEXT = 500
MAX_WINDOW_DAYS = 90
MAX_LATENCY_MS = 600000
MAX_CRITERION = 100
_require = records.require
_CRITERION = r"(?:(?!AC-[0-9])%s/)?AC-[0-9]+" % records._ITEM.pattern
_DEFINED = re.compile(r"[ \t]*(?:(?:[-*+]|[0-9]+[.)]|###)[ \t]+|\|[ \t]*)?(?:\*\*)?(%s)" % _CRITERION)
_NAMED = re.compile(r"(?<![A-Za-z0-9])AC-[0-9]+")
_PREFIX = re.compile(r"[A-Za-z0-9._-]+/\Z")
_ID_KEY = re.compile(r"""(?<![A-Za-z0-9_.-])(?:id|"id"|'id')[ \t]*=[ \t]*\Z""")
_FENCE = re.compile(r"[ \t]*(?:```|~~~)")


@contextlib.contextmanager
def _named(where):
    """A failure keeps its fixed reason and says which file or entry it is about."""
    try:
        with records.fixed_reasons():
            yield
    except records.Unreadable as error:
        raise records.Unreadable("%s: %s" % (where, error)) from None


def _table(value, needed, optional=()):
    return isinstance(value, dict) and set(needed) <= value.keys() <= {*needed, *optional}


def _matches(pattern, value):
    return isinstance(value, str) and pattern.fullmatch(value) is not None


def _text(value):
    return isinstance(value, str) and len(value) <= MAX_TEXT and value.isprintable() and report.visible(value)


def _criteria(value):
    return isinstance(value, list) and all(
        isinstance(i, str) and len(i) <= MAX_CRITERION and re.fullmatch(_CRITERION, i) for i in value)


def _whole(value, most):
    return type(value) is int and 0 < value <= most


def _signal(value, _today):
    shaped = _table(value, ("service", "method", "route")) or _table(value, ("service", "job"))
    return shaped and all(map(_text, value.values()))


def _slo(value, _today):
    return (_table(value, ("target", "window_days"), ("max_ms",))
            and type(value["target"]) in (int, float) and 0 < value["target"] < 100
            and _whole(value["window_days"], MAX_WINDOW_DAYS)
            and ("max_ms" not in value or _whole(value["max_ms"], MAX_LATENCY_MS)))


def _alert(value, today):
    if not _table(value, ("kind", "confirmed")) or value["kind"] != "platform":
        return False
    day = records.real_day(value["confirmed"])
    return day is not None and not records.ahead(day, today)


_PARTS = (("signal", _signal, "signal is not a service with either a method and a route, or a job"),
          ("slo", _slo, "slo is not a target above 0 and below 100 over window_days of 1 to %d, with an optional max_ms of 1 to %d"
           % (MAX_WINDOW_DAYS, MAX_LATENCY_MS)),
          ("alert", _alert, "alert is not of kind platform with the date it was confirmed, not after tomorrow (UTC)"))


def _known(entry, *names):
    _require(entry.keys() <= set(names), "an unknown key")


def _flow(entry, seen, today):
    _known(entry, "id", "criteria", *(name for name, _, _ in _PARTS))
    _require(_matches(report.FLOW_ID, entry.get("id")), "the id is not a lowercase id of up to 40 characters")
    _require(entry["id"] not in seen["ids"], "the id is used twice")
    seen["ids"].add(entry["id"])
    _require(_criteria(entry.get("criteria", [])), "criteria is not a list of criterion ids")
    seen["criteria"].update(entry.get("criteria", []))
    for name, ok, rule in _PARTS:
        _require(name not in entry or ok(entry[name], today), rule)


def _not_a_flow(entry, seen, _today):
    _known(entry, "criteria", "reason")
    listed = entry.get("criteria")
    _require(_criteria(listed) and listed, "criteria is not a list of one or more criterion ids")
    _require(_text(entry.get("reason")), "reason is missing, empty or too long")
    _require(seen["criteria"].isdisjoint(listed), "a criterion is also in a flow")


def _worker(entry, seen, _today):
    _known(entry, "config", "env")
    config = entry.get("config")
    _require(isinstance(config, str) and report.is_config(config),
             "config is not a path inside the project to wrangler.toml, wrangler.json or wrangler.jsonc")
    _require("env" not in entry or _matches(report.ENV, entry["env"]), "env is not an environment name")
    _require((config, entry.get("env")) not in seen["workers"], "the config and env are listed twice")
    seen["workers"].add((config, entry.get("env")))


_TABLES = (("flow", _flow, report.MAX_FLOWS), ("not_a_flow", _not_a_flow, records.MAX_ROWS), ("worker", _worker, report.MAX_WORKERS))


def _checked(data, today):
    _known(data, "schema", *(name for name, _, _ in _TABLES))
    _require(type(data.get("schema")) is int and data["schema"] == 1, "schema is not 1")
    config, seen, listed = {}, {"ids": set(), "criteria": set(), "workers": set()}, 0
    for name, check, most in _TABLES:
        entries = config[name] = data.get(name, [])
        _require(isinstance(entries, list) and all(isinstance(e, dict) for e in entries),
                 "%s is not a list of tables" % name)
        _require(len(entries) <= most, "too many %s entries" % name)
        for position, entry in enumerate(entries, 1):
            with _named("%s %d" % (name, position)):
                check(entry, seen, today)
            listed += len(entry.get("criteria", []))
    _require(listed <= records.MAX_ROWS, "too many criteria")
    return config


def _loaded(project, today):
    """(the checked tables, the file's text), or None without the file."""
    with _named(CONFIG):
        text = records.text_of(project, CONFIG)
        if text is None:
            return None
        return _checked(records.toml_of(text, records.MAX_CONFIG), today or datetime.now(timezone.utc).date()), text


@records.reader
def load(project, today=None):
    """The checked tables of sre.toml, or None without the file."""
    loaded = _loaded(project, today)
    return loaded and loaded[0]


def criteria(text):
    """{id: the lines that define it}. On lines without a prefix this is the rule of check-owners.sh, but a code
    block left open is refused, as it would hide every criterion below it.
    """
    found, fenced, count = {}, False, 0
    for n, line in enumerate(text.split("\n"), 1):
        if _FENCE.match(line):
            fenced = not fenced
        elif not fenced and (match := _DEFINED.match(line)):
            found.setdefault(match[1], []).append(n)
            count += 1
            _require(count <= records.MAX_ROWS, "too many criteria")
    _require(not fenced, "a code block is not closed")
    return found


def classify(config, ids):
    """(in a flow, marked not a flow, in neither, listed in sre.toml but not among `ids`)."""
    known = set(ids)
    flows = {i for entry in config["flow"] for i in entry.get("criteria", [])}
    skipped = {i for entry in config["not_a_flow"] for i in entry["criteria"]}
    return flows & known, skipped & known, known - flows - skipped, (flows | skipped) - known


def _names_undefined(line, defined):
    """Whether `line` names an id that no line defines. Underscores, dots and hyphens around an id are passed over.
    The look back for a prefix is bounded, to keep a long line linear: one too long to be an id is cut and so
    still reads as undefined.
    """
    for match in _NAMED.finditer(line):
        name, start = match[0], match.start()
        prefix = line.endswith("/", 0, start) and _PREFIX.search(line, max(0, start - 66), start)
        if prefix and not _NAMED.fullmatch(prefix[0][:-1].lstrip("_.-")):
            name = prefix[0] + name
        if name not in defined and name.lstrip("_.-") not in defined:
            return True
    return False


def not_defined(text, defined):
    """The lines of ux.md naming an id that no line defines, such as a criterion in another form or one hidden by
    a code fence.
    """
    lines = [n for n, line in enumerate(text.split("\n"), 1) if _names_undefined(line, defined)]
    return lines[:report.MAX_LISTED]


def _defined(project):
    """(criteria(ux.md), the lines of it that name an id it does not define)."""
    with _named(UX):
        text = records.text_of(project, UX)
        _require(text is not None, "missing")
        found = criteria(text)
        _require(found, "no acceptance criteria")
    return found, not_defined(text, found)


def _lines_naming(text, criteria, flows):
    """{id: the lines of sre.toml that name it}, read in one pass. A criterion is any whole string, so a reason that
    is nothing except such an id is cited too; a flow is the value of an `id` key only. A comment is passed over.
    Each string is read as the parser reads it, and cited at the line where its content starts.
    """
    import tomllib
    lines, line, at = {i: set() for i in (*criteria, *flows)}, 1, 0
    for token in records.toml_tokens(text):
        line, at = line + text.count("\n", at, token.start()), token.start()
        written = token[0]
        if written[0] == "#":
            continue
        name = tomllib.loads("v = " + written)["v"]
        if name in lines and (name in criteria or _ID_KEY.search(text, max(0, at - 100), at)):
            blank = len(written) - len(written.lstrip("\"' \t\r\n\\"))
            lines[name].add(line + written.count("\n", 0, blank))
    return lines


def _cited(lines):
    """Line 1 when the id was not seen."""
    return sorted(lines)[:records.MAX_ROWS] or [1]


def coverage(config, text, defined, unread):
    """(the figures of the report, the findings). `text` is sre.toml and `defined` is criteria(ux.md). A flow is
    covered with a signal, a target and an alert, all as declared.
    """
    in_flow, not_flow, neither, gone = classify(config, defined)
    rows = [{"id": f["id"], "signal": "signal" in f, "slo": "slo" in f,
             "alert": f["alert"]["confirmed"] if "alert" in f else None} for f in config["flow"]]
    short = {row["id"]: missing for row in rows if (missing := report.gaps(row))}
    named, found = _lines_naming(text, gone, short), []
    if neither:
        found.append(records._finding("unclassified-criterion", UX, "medium", UX,
                                      sorted(n for i in neither for n in defined[i]), report.UNCLASSIFIED % len(neither)))
    if gone:
        found.append(records._finding("criterion-not-found", CONFIG, "medium", CONFIG,
                                      _cited(set().union(*(named[i] for i in gone))), report.NOT_FOUND % len(gone)))
    for flow, missing in short.items():
        words = ", ".join(word for key, word in report.FLOW_PARTS if key in missing)
        found.append(records._finding("coverage-gap", flow, "medium", CONFIG, _cited(named[flow]),
                                      report.GAP % (flow, words)))
    figures = {"flows": len(rows), "covered": len(rows) - len(short), "rows": rows,
               "in_flow": len(in_flow), "not_flow": len(not_flow), "neither": len(neither),
               "unread_lines": records._cite(UX, unread)}
    return figures, found


@records.reader
def read(project, today=None):
    """None without sre.toml, else (the findings, the figures of the report)."""
    loaded = _loaded(project, today)
    if loaded is None:
        return None
    config, text = loaded
    figures, found = coverage(config, text, *_defined(project))
    return found, figures


def _instead(project, config):
    """The file Wrangler would read in place of this one, in fixed words, or None. It looks for each name in turn
    from the Worker's folder upwards. Nothing above the project is looked at.
    """
    path = project / config
    folders = path.parents[:len(path.relative_to(project).parts)]
    for name in report.WRANGLER_NAMES:
        for folder in folders:
            if folder / name == path:
                return None
            if (folder / name).is_file():
                return "%s in %s" % (name, "this folder" if folder == path.parent else "a parent folder")


def _worker_row(project, worker):
    config, env = worker["config"], worker.get("env")
    text = records.text_of(project, config)
    _require(text is not None, "the Wrangler file is missing")
    settings = wrangler.logging(text, config.rpartition(".")[2], env)
    return dict(settings, config=config, env=env, instead=_instead(project, config))


def _unlisted(project, listed):
    """How many tracked Wrangler files are not listed, or None when git cannot say."""
    try:
        tracked = records.git_output(project, "ls-files", "-z").split("\0")
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    return sum(path.rpartition("/")[2] in report.WRANGLER_NAMES for path in set(tracked) - listed)


@records.reader
def workers(project, today=None):
    """None without a listed Worker, else (the findings, the figures of the report)."""
    loaded = _loaded(project, today)
    if loaded is None or not loaded[0]["worker"]:
        return None
    rows = []
    for position, worker in enumerate(loaded[0]["worker"], 1):
        with _named("%s: worker %d" % (CONFIG, position)):
            rows.append(_worker_row(project, worker))
    found = [records._finding("worker-logs", report.worker_name(row), "medium", row["config"], [1],
                              report.WORKER_GAP % (report.worker_name(row), ", ".join(gaps)))
             for row in rows if (gaps := report.worker_gaps(row))]
    return found, {"rows": rows, "unlisted": _unlisted(project, {row["config"] for row in rows})}
