"""The one home for the finding shape and id, the report schema, the comparison and the text report."""
import hashlib
import itertools
import json
import re
from datetime import datetime
from fractions import Fraction

SCHEMA = 4
SEVERITIES = ("high", "medium", "low")
RUN_FORMAT = "%Y%m%dT%H%M%S%fZ"
DAY_FORMAT = "%d/%m/%Y"
DAY_PATTERN = r"[0-9]{2}/[0-9]{2}/[0-9]{4}"
RAG = "rag"
RECENT_DAYS = 30
RUN_PATTERN = re.compile(r"[0-9]{8}T[0-9]{12}Z")
MAX_CITED = 500
MAX_FINDINGS = 10000
MAX_ID = 40
ID_HEX = 16
_HASH = "[0-9a-f]{%d}" % ID_HEX
ANY_ID = re.compile(r"SRE-[a-z]{1,20}(?:-[a-z]{1,20}){0,5}-" + _HASH)
CLOSABLE = ("miss-without-eval", "repeated-miss")
DECISIONS = "decisions"
COVERAGE = "monitoring coverage"
LOGGING = "worker logging"
UNCLASSIFIED = "Criteria in no flow and not marked not a flow: %d"
NOT_FOUND = "Criterion ids in docs/sre/sre.toml that docs/plan/ux.md does not have: %d"
GAP = "Flow %s is missing: %s"
FLOW_ID = re.compile(r"[a-z][a-z0-9-]{0,39}")
MAX_FLOWS = 200
MAX_LISTED = 2000
FLOW_PARTS = (("signal", "signal"), ("slo", "target"), ("alert", "alert"))
MAX_WORKERS = 50
MAX_PATH = 200
ENV = re.compile(r"[A-Za-z0-9_-]{1,64}")
WRANGLER_NAMES = ("wrangler.json", "wrangler.jsonc", "wrangler.toml")
_WRANGLER = re.compile(r"(?:[A-Za-z0-9._-]{1,64}/)*(?:%s)" % "|".join(map(re.escape, WRANGLER_NAMES)))
OTHER_FILES = tuple("%s in %s" % (name, where) for name in WRANGLER_NAMES for where in ("this folder", "a parent folder"))
_OTHER_FILE = "Wrangler uses %s"
_AS_WRITTEN = ("  As the Wrangler files say. Not checked against what is deployed; "
               "dashboard settings can differ.")
WORKER_GAP = "Worker %s: %s"
_DECLARED = "  As declared in docs/sre/sre.toml. Not checked against live data."
_SIGNAL_FORMS = ('signal = { service = "", method = "", route = "" }', 'signal = { service = "", job = "" }')
_BLANK = {"slo": "slo = { target = , window_days = 7 }", "alert": 'alert = { kind = "platform", confirmed = "" }'}
_REFUSED_EARLIER = " (one was found but refused: another report version, damaged or altered)"
_STEM = r"[A-Z]{1,6}-?[0-9]{1,4}"
_LETTERS = "[A-Z]{2,6}"
_FEATURE = "FEAT(?:-[a-z0-9]{1,12}){1,4}"
_TASK = "T[0-9]{1,4}[a-z]?"
BUG_ITEM = "BUG-[0-9]{1,4}/"
SLICE_WORD = "%s|%s|%s" % (_STEM, _FEATURE, _LETTERS)
_SHORT_ID = re.compile(r"(?:%s|%s|%s|%sFIX-[0-9]{1,4})(?:[.-](?:%s|(?:fix|merge|sec-|code-|flaky-)?[0-9]{1,4}))*"
                       % (_TASK, _STEM, _FEATURE, BUG_ITEM, _TASK))
OUTCOMES = "review outcomes"
COUNTS = ("tasks", "fixed", "deferred", "accepted", "withdrawn", "late", "unclosed")
_OUTCOME_LINE = ("  - Slice %(slice)s: fixed %(fixed)d, deferred %(deferred)d, accepted %(accepted)d, withdrawn "
                 "%(withdrawn)d; done tasks at review turn 3 or 4: %(late)d of %(tasks)d; without a closed cell: "
                 "%(unclosed)d (%(where)s)")
SEEN = "A reviewer miss was seen %d times"
SHARED_GATE = "%d reviewer misses name the same gate"
MOSTLY_EMPTY = "%%d of %%d searches in the last %d days returned nothing" % RECENT_DAYS
_DECIDE = "Add an eval task or record a decision"
RULES = {
    "miss-without-eval": ("reviewer misses", _DECIDE, "A reviewer miss has no eval task or recorded decision"),
    "repeated-miss": ("reviewer misses", "Add an eval task, then record a decision",
                      "A reviewer miss has happened more than once"),
    "evals-not-run": ("evals", "Run eval-set", "Eval tasks are due to run"),
    "verdict-missing": ("change verdicts", "Record the verdicts in docs/evals.md", "A change has no recorded verdict"),
    "rag-unused": (RAG, "Use the snippet library, or turn rag off",
                   "The newest timed rag call is more than %d days old" % RECENT_DAYS),
    "rag-empty": (RAG, "Add entries for what is searched, or retune the search",
                  "At least half of recent searches returned nothing"),
    "unclassified-criterion": (COVERAGE, "Add each to a flow in docs/sre/sre.toml, or mark it not a flow",
                               "A criterion is in no flow and not marked not a flow"),
    "criterion-not-found": (COVERAGE, "Correct or remove the id in docs/sre/sre.toml",
                            "A criterion in docs/sre/sre.toml is not in docs/plan/ux.md"),
    "coverage-gap": (COVERAGE, "Add what is missing to the flow; see Entries to add",
                     "A flow has no signal, target or confirmed alert"),
    "worker-logs": (LOGGING, "Change the Wrangler file; see Entries to add", "A Worker's logs may not be kept"),
}
MEASURES = (("Monitoring coverage", (COVERAGE, LOGGING)),
            ("Harness", ("evals", "reviewer misses", OUTCOMES, RAG)),
            ("Change verdicts", ("change verdicts",)))
SOURCE_NAMES = tuple(source for _, sources in MEASURES for source in sources)
_SENTENCES = {rule: tuple(re.escape(text).replace("%d", "[0-9]+") for text in texts) for rule, texts in
              {"miss-without-eval": (RULES["miss-without-eval"][2],), "repeated-miss": (SEEN, SHARED_GATE)}.items()}
_HIDDEN = re.compile("[\u034f\u2800\u115f\u1160\u17b4\u17b5\u180b-\u180f\u3164\ufe00-\ufe0f\uffa0\U000e0100-\U000e01ef]")


def is_id(word):
    """A report copies ids and no free text, so an item's slug is a few short lowercase words, narrower than the
    id rule in item-dir.sh. A bug item's own ids repeat from bug to bug, so they are qualified by the item's.
    """
    return len(word) <= MAX_ID and _SHORT_ID.fullmatch(word) is not None


def is_slice(word):
    """A slice may also be named in capitals alone, too short to carry any text."""
    return is_id(word) or re.fullmatch(_LETTERS, word) is not None


def is_config(value):
    """Whether `value` is the path of a Wrangler file inside a project, safe to show in a report."""
    return (len(value) <= MAX_PATH and _WRANGLER.fullmatch(value) is not None
            and not {".", ".."} & set(value.split("/")) and not value.lower().startswith("www."))


def finding_id(rule, subject):
    return "SRE-%s-%s" % (rule, hashlib.sha256(("%s\0%s" % (rule, subject)).encode()).hexdigest()[:ID_HEX])


def finding(rule, subject, severity, evidence, detail):
    """`detail` is the rule's fixed sentence with ids and numbers filled in, never text copied from a record."""
    return {"id": finding_id(rule, subject), "rule": rule, "subject": subject, "severity": severity,
            "evidence": evidence, "detail": detail, "status": None, "unreported": False}


def _carried(f):
    """A finding whose source was not read. It holds closed values only, as an earlier report may have been altered."""
    return {"id": f["id"], "rule": f["rule"], "subject": "", "severity": f["severity"], "evidence": [],
            "detail": RULES[f["rule"]][2], "status": "not checked", "unreported": f["unreported"]}


def _kept_in_full(f):
    """A finding this run read but could not judge: it cites its lines and says only this version's own sentences."""
    return bool(f["evidence"]) and any(re.fullmatch(s, f["detail"]) for s in _SENTENCES.get(f["rule"], ()))


def _shown(char):
    return char.isprintable() and not _HIDDEN.match(char)


def visible(text):
    """Whether anything in `text` can be seen."""
    return any(_shown(c) and not c.isspace() for c in text)


def _require(ok):
    if not ok:
        raise ValueError("not an SRE report")


def _text(value):
    _require(isinstance(value, str) and len(value) <= 500 and all(map(_shown, value)))


def _matches(pattern):
    def check(value):
        _text(value)
        _require(re.fullmatch(pattern, value) is not None)
    return check


def _one_of(*allowed):
    return lambda value: _require(any(type(value) is type(a) and value == a for a in allowed))


def _run_id(value):
    _matches(RUN_PATTERN)(value)
    datetime.strptime(value, RUN_FORMAT)


def _optional(check):
    return lambda value: value is None or check(value)


def _list_of(check, most=None):
    def checks(value):
        _require(isinstance(value, list) and (most is None or len(value) <= most))
        for item in value:
            check(item)
    return checks


def _slice(value):
    _text(value)
    _require(value == "unknown" or is_slice(value))


def _count(value):
    _require(type(value) is int and value >= 0)


def _flag(value):
    _require(type(value) is bool)


def _day(value):
    _matches(DAY_PATTERN)(value)
    datetime.strptime(value, DAY_FORMAT)


def _score(value):
    _require(type(value) is float and 0 <= value <= 1)


def _record(**fields):
    def check(value):
        _require(isinstance(value, dict) and value.keys() == fields.keys())
        for name, field in fields.items():
            field(value[name])
    return check


def _counts(value):
    _record(merged=_count, reported=_count, unraised=_count, closed=_count)(value)
    _require(all(value[name] <= value["reported"] for name in ("merged", "unraised", "closed")))


_TALLY = _record(searches=_count, empty=_count, refused=_count, fetches=_count)


def _calls(value):
    _record(total=_TALLY, recent=_TALLY, first=_optional(_day), last=_optional(_day), untimed=_count,
            unreadable=_count)(value)
    total, recent = value["total"], value["recent"]
    _require((value["first"] is None) == (value["last"] is None) and all(recent[k] <= total[k] for k in total))
    _require(all(t["empty"] + t["refused"] <= t["searches"] for t in (total, recent)))


_QUALITY = _record(queries=_count, hit1=_score, hit3=_score, mrr=_score, smoke=_flag)
_EVIDENCE = _record(path=_text, line=lambda v: _require(type(v) is int and v >= 1))


def gaps(row):
    """The parts a flow's row lacks, as keys of sre.toml."""
    return [key for key, _ in FLOW_PARTS if not row[key]]


_ROWS = _list_of(_record(id=_matches(FLOW_ID.pattern), signal=_flag, slo=_flag, alert=_optional(_day)), MAX_FLOWS)


def _config(value):
    _text(value)
    _require(is_config(value))


_WORKER_ROW = _record(config=_config, env=_optional(_matches(ENV.pattern)), logs=_one_of(True, False, None),
                      kept=_flag, rate=_score, traces=_flag, persist=_flag, own=_flag,
                      instead=_one_of(None, *OTHER_FILES))


def _worker(row):
    _WORKER_ROW(row)
    _require(row["kept"] == (row["logs"] is True and row["persist"] and row["rate"] > 0))
    _require(row["env"] is not None or not row["own"])


_LOGGING = _record(rows=_list_of(_worker, MAX_WORKERS), unlisted=_optional(_count))


def _figures(value):
    _record(flows=_count, covered=_count, rows=_ROWS, in_flow=_count, not_flow=_count, neither=_count,
            unread_lines=_list_of(_EVIDENCE, MAX_LISTED))(value)
    rows = value["rows"]
    _require(value["flows"] == len(rows) == len({row["id"] for row in rows}))
    _require(value["covered"] == sum(not gaps(row) for row in rows))
_ID = _matches(r"SRE-(?:%s)-%s" % ("|".join(RULES), _HASH))
_FINDING = _record(id=_ID, rule=_one_of(*RULES), subject=_text, severity=_one_of(*SEVERITIES),
                   evidence=_list_of(_EVIDENCE), detail=_text, status=_one_of(None, "new", "still open", "not checked"),
                   unreported=_flag)
_OUTCOME = _record(slice=_slice, evidence=_list_of(_EVIDENCE), **{name: _count for name in COUNTS})
_REPORT = _record(
    schema=_one_of(SCHEMA), run=_run_id, head=_matches(r"unknown|[0-9a-f]{40}|[0-9a-f]{64}"),
    compared_with=_optional(_run_id), findings=_list_of(_FINDING, MAX_FINDINGS),
    gone=_list_of(_record(id=_ID, severity=_one_of(*SEVERITIES)), MAX_FINDINGS),
    outcomes=_list_of(_OUTCOME), decisions=_optional(_counts), refused_earlier=_flag,
    rag_calls=_optional(_calls), rag_quality=_optional(_QUALITY), coverage=_optional(_figures), logging=_optional(_LOGGING),
    unread=_list_of(_record(source=_text, why=_text)), not_measured=_list_of(_record(source=_text, why=_text, how=_text)))


def load_report(text):
    """Returns the report held in `text`, or raises ValueError. The input is never trusted."""
    try:
        report = json.loads(text)
    except RecursionError:
        raise ValueError("not an SRE report") from None
    _REPORT(report)
    for names in ([f["id"] for f in report["findings"]], [o["slice"] for o in report["outcomes"]]):
        _require(len(names) == len(set(names)))
    for figures, source in (("coverage", COVERAGE), ("logging", LOGGING)):
        _require(report[figures] is None or _state(report, source) == "read")
    for f in report["findings"]:
        unchecked = f["status"] == "not checked"
        _require(unchecked or not f["unreported"])
        if unchecked and f == _carried(f):
            _require(f["id"].rpartition("-")[0] == "SRE-" + f["rule"])
        else:
            _require(f["id"] == finding_id(f["rule"], f["subject"]) and (not unchecked or _kept_in_full(f)))
    return report


def _order(entry):
    return SEVERITIES.index(entry["severity"]), entry["id"]


def _state(report, source):
    if source not in SOURCE_NAMES:
        raise ValueError("unknown source")
    if _unread(report, source):
        return "could not be read"
    return "not measured" if any(n["source"] == source for n in report["not_measured"]) else "read"


def _unread(report, source):
    return any(u["source"] == source for u in report["unread"])


def closes(latest, f):
    return f["rule"] in CLOSABLE and latest.get(f["id"]) == "no-eval"


def tally(report, latest, closed=0):
    """`closed` findings were left out of the report by a decision.

    Merged is counted over some of the ids that reported counts, so it cannot be the larger."""
    if latest is None:
        return dict(report, decisions=None)
    reported = {f["id"] for f in report["findings"]} | latest.keys()
    return dict(report, decisions={
        "merged": sum(word == "merged" for word in latest.values()), "reported": len(reported), "closed": closed,
        "unraised": sum(i[len("SRE-"):].rpartition("-")[0] not in RULES for i in latest)})


def compare(old, new):
    """Returns `new` with each finding marked against `old`, which may be None.

    A finding whose source this run did not read is kept without its evidence, as those lines may have moved,
    and without the earlier report's text. A finding the decisions file may have closed is not judged while that
    file cannot be read. No more is taken from the earlier report than a report can hold.
    """
    now = {f["id"]: f for f in new["findings"]}
    before = {f["id"]: f for f in old["findings"]} if old else {}
    for i in [i for i in before if i not in now][max(MAX_FINDINGS - len(now), 0):]:
        del before[i]
    findings, gone = [], []
    for i, f in {**before, **now}.items():
        read = _state(new, RULES[f["rule"]][0]) == "read"
        unreported = before[i]["unreported"] if i in before else read
        if not read or f["rule"] in CLOSABLE and _unread(new, DECISIONS):
            kept = dict(f, status="not checked") if read and i in now and _kept_in_full(f) else _carried(f)
            findings.append(dict(kept, unreported=unreported))
        elif i in now:
            findings.append(dict(f, status="new" if unreported else "still open"))
        elif not unreported:
            gone.append({"id": i, "severity": f["severity"]})
    return dict(new, compared_with=old["run"] if old else None,
                findings=sorted(findings, key=_order), gone=sorted(gone, key=_order))


def _row(*cells):
    return "| %s |" % " | ".join(str(c).replace("\\", "\\\\").replace("|", "\\|") for c in cells)


def _ranges(numbers):
    for _, run in itertools.groupby(enumerate(numbers), lambda pair: pair[1] - pair[0]):
        lines = [line for _, line in run]
        yield str(lines[0]) if len(lines) == 1 else "%d-%d" % (lines[0], lines[-1])


def _where(evidence):
    """For the text report only: the JSON keeps every line."""
    paths = {}
    for e in evidence[:MAX_CITED]:
        paths.setdefault(e["path"], set()).add(e["line"])
    text = "; ".join("%s:%s" % (path, ", ".join(_ranges(sorted(lines)))) for path, lines in paths.items())
    more = len(evidence) - MAX_CITED
    return text + " and %d more" % more if more > 0 else text


def _summary(report):
    found = report["findings"]
    counts = ["%d %s" % (n, s) for s in SEVERITIES if (n := sum(f["severity"] == s for f in found))]
    marks = tuple(sum(f["status"] == s for f in found) for s in ("new", "still open", "not checked"))
    decided = report["decisions"]
    merged = ("Merged %(merged)d of %(reported)d reported." % decided if decided
              else "Merged not counted: the decisions file could not be read.")
    lines = ["%d findings%s. New %d, still open %d, not checked %d, gone %d. %s"
             % (len(found), ": " + ", ".join(counts) if counts else "", *marks, len(report["gone"]), merged)]
    if decided:
        lines.append("Closed by decision: %d." % decided["closed"])
    if decided and decided["unraised"]:
        lines.append("Decisions for a rule this version does not raise: %d." % decided["unraised"])
    return lines


def _findings(report):
    if not report["findings"] and not report["gone"]:
        return ["No findings."]
    rows = [_row("Id", "Severity", "Status", "What", "Evidence", "Next step"), "|---|---|---|---|---|---|"]
    for f in report["findings"]:
        where = "not read in this run" if f["status"] == "not checked" and not f["evidence"] else _where(f["evidence"])
        rows.append(_row(f["id"], f["severity"], f["status"], f["detail"], where, RULES[f["rule"]][1]))
    rows += [_row(g["id"], g["severity"], "gone", "No longer reported: fixed, closed or its record changed", "", "") for g in report["gone"]]
    return rows


def _not_measured(report):
    rows = [_row("Source", "Why", "How to turn it on"), "|---|---|---|"]
    rows += [_row(n["source"], n["why"], n["how"]) for n in report["not_measured"]]
    return rows + ["Could not be read: %s, %s." % (u["source"], u["why"]) for u in report["unread"]]


def _used(tally):
    return "%(searches)d searches (%(empty)d returned nothing, %(refused)d refused), %(fetches)d entry fetches" % tally


def _rag(report):
    calls, quality = report["rag_calls"], report["rag_quality"]
    if calls:
        days = "%s to %s" % (calls["first"], calls["last"]) if calls["first"] else "no day known"
        yield "  - Calls from every project using this rag install, %s: %s" % (days, _used(calls["total"]))
        yield ("  - Last %d days: %s. Calls with no time: %d. Lines that could not be read: %d"
               % (RECENT_DAYS, _used(calls["recent"]), calls["untimed"], calls["unreadable"]))
    if quality:
        smoke = ". The hash embedder is a smoke test, not a measure of quality" if quality["smoke"] else ""
        yield ("  - Retrieval quality: hit@1 %.3f, hit@3 %.3f, MRR@10 %.3f over %d queries%s"
               % (quality["hit1"], quality["hit3"], quality["mrr"], quality["queries"], smoke))


def share(covered, flows):
    """Rounded down, so that 100% and 0% are only ever exact."""
    if not flows:
        return "n/a"
    return "below 1%" if 0 < covered * 100 < flows else "%d%%" % (covered * 100 // flows)


def _flow_row(row):
    signal, slo = ("yes" if row[key] else "MISSING" for key in ("signal", "slo"))
    alert = "confirmed " + row["alert"] if row["alert"] else "MISSING"
    return "  - %s: signal %s, target %s, alert %s" % (row["id"], signal, slo, alert)


def _entries(rows):
    """What to add to sre.toml. The values only the owner knows are left blank, so the file is refused until then."""
    for row in rows:
        missing = gaps(row)
        if not missing:
            continue
        start = 'In the [[flow]] with id "%s", straight under its id line' % row["id"]
        if "signal" in missing:
            web, job = _SIGNAL_FORMS
            yield from ("", start + ", one signal, for a web request:", "", "    " + web)
            yield from ("", "or for a job:", "", "    " + job)
            start = "and there too"
        rest = ["    " + _BLANK[key] for key in missing if key in _BLANK]
        if rest:
            yield from ("", start + ":", "", *rest)


def _coverage(figures):
    yield ("- %s: %d of %d flows have a signal, a target and an alert (%s)"
           % (COVERAGE, figures["covered"], figures["flows"], share(figures["covered"], figures["flows"])))
    yield _DECLARED
    yield from map(_flow_row, figures["rows"])
    found = sum(figures[key] for key in ("in_flow", "not_flow", "neither"))
    yield ("  - Criteria: %d found in docs/plan/ux.md: %d in a flow, %d not a flow, %d in neither"
           % (found, figures["in_flow"], figures["not_flow"], figures["neither"]))
    unread = figures["unread_lines"]
    if unread:
        stopped = " (the list stops at %d lines, so there may be more)" % MAX_LISTED if len(unread) >= MAX_LISTED else ""
        yield "  - Lines naming an id that no line defines as a criterion: " + _where(unread) + stopped


def worker_name(row):
    return row["config"] + (", env " + row["env"] if row["env"] else "")


def _logs(row):
    if row["logs"]:
        return "logs kept" if row["kept"] else "logs not kept"
    return "logs off" if row["logs"] is False else "logs not stated in the file"


def worker_gaps(row):
    logs = _logs(row)
    other = [_OTHER_FILE % row["instead"]] if row["instead"] else []
    return ([] if logs == "logs kept" else [logs]) + other


def _worker_line(row):
    sampled = ", sampling " + share(*Fraction(repr(row["rate"])).as_integer_ratio()) if row["logs"] else ""
    other = "; " + _OTHER_FILE % row["instead"] if row["instead"] else ""
    return "  - %s: %s%s, traces %s%s" % (worker_name(row), _logs(row), sampled, "on" if row["traces"] else "off", other)


def _workers(figures):
    rows, unlisted = figures["rows"], figures["unlisted"]
    yield "- %s: %d %s listed" % (LOGGING, len(rows), "Worker" if len(rows) == 1 else "Workers")
    yield _AS_WRITTEN
    yield from map(_worker_line, rows)
    if unlisted is None:
        yield "  - Wrangler files not listed: unknown, git could not list the files"
    else:
        yield "  - %d tracked Wrangler %s not listed" % (unlisted, "file is" if unlisted == 1 else "files are")


def _settings(row):
    """What turns this Worker's logs on and keeps them, each setting by its full name. A file's own tables and
    order are not known, so nothing here is a block to paste.
    """
    prefix = "env.%s." % row["env"] if row["own"] else ""
    values = [("enabled", "true")]
    if not row["persist"]:
        values.append(("persist", "true"))
    if not row["rate"]:
        values.append(("head_sampling_rate", "1"))
    return ["%sobservability.logs.%s = %s" % (prefix, *pair) for pair in values]


def _worker_entry(row):
    if row["instead"]:
        return ("For %s, Wrangler uses %s. List that file in its [[worker]] entry instead."
                % (row["config"], row["instead"]),)
    return ("In %s, change or add these settings:" % row["config"], "", *("    " + line for line in _settings(row)))


def _worker_entries(rows):
    """Workers that share a file can need the same entry, which is given once."""
    for entry in dict.fromkeys(map(_worker_entry, filter(worker_gaps, rows))):
        yield from ("", *entry)


def _to_add(report):
    flows, workers = report["coverage"], report["logging"]
    entries = [*_entries(flows["rows"] if flows else []), *_worker_entries(workers["rows"] if workers else [])]
    if entries:
        yield from ("", "### Entries to add", *entries)


def _measure(report, sources):
    for source in sources:
        if source == COVERAGE and report["coverage"]:
            yield from _coverage(report["coverage"])
            continue
        if source == LOGGING and report["logging"]:
            yield from _workers(report["logging"])
            continue
        yield "- %s: %s" % (source, _state(report, source))
        if source == OUTCOMES:
            yield from (_OUTCOME_LINE % dict(o, where=_where(o["evidence"])) for o in report["outcomes"])
        if source == RAG:
            yield from _rag(report)
    if COVERAGE in sources:
        yield from _to_add(report)


def render(report):
    when = datetime.strptime(report["run"], RUN_FORMAT).strftime("%d/%m/%Y %H:%M UTC")
    compared = report["compared_with"] or "no earlier run" + (_REFUSED_EARLIER if report["refused_earlier"] else "")
    lines = ["# SRE report %s, %s" % (when, "INCOMPLETE" if report["unread"] else "COMPLETE"),
             "Project head %s. Compared with: %s." % (report["head"][:7], compared),
             "", "## Summary", *_summary(report), "", "## Findings", *_findings(report)]
    for title, sources in MEASURES:
        lines += ["", "## " + title, *_measure(report, sources)]
    lines += ["", "## Not measured", *_not_measured(report)]
    return "\n".join(lines) + "\n"
