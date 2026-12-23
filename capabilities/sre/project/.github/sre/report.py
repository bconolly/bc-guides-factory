"""The one home for the finding shape and id, the report schema, the comparison and the text report."""
import hashlib
import json
import re
from datetime import datetime

SCHEMA = 1
SEVERITIES = ("high", "medium", "low")
RUN_FORMAT = "%Y%m%dT%H%M%S%fZ"
RUN_PATTERN = re.compile(r"\d{8}T\d{12}Z")
_DECIDE = "Add an eval task or record a decision"
RULES = {
    "miss-without-eval": ("reviewer misses", _DECIDE, "A reviewer miss has no eval task or recorded decision"),
    "repeated-miss": ("reviewer misses", _DECIDE, "A reviewer miss has happened more than once"),
    "evals-not-run": ("evals", "Run eval-set", "Eval tasks are due to run"),
    "review-outcomes": ("review outcomes", "Read the rows if a count is a surprise", "Review outcomes of a slice"),
    "verdict-missing": ("change verdicts", "Record the verdicts in docs/evals.md", "A change has no recorded verdict"),
}
MEASURES = (("Monitoring coverage", ("monitoring coverage",)),
            ("Harness", ("evals", "reviewer misses", "review outcomes", "rag")),
            ("Change verdicts", ("change verdicts",)))
SOURCE_NAMES = tuple(source for _, sources in MEASURES for source in sources)
_HIDDEN = re.compile("[\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u3164\ufe00-\ufe0f\uffa0\U000e0100-\U000e01ef]")


def finding_id(rule, subject):
    return "SRE-%s-%s" % (rule, hashlib.sha256(("%s\0%s" % (rule, subject)).encode()).hexdigest()[:8])


def finding(rule, subject, severity, evidence, detail):
    """`detail` is the rule's fixed sentence with ids and numbers filled in, never text copied from a record."""
    return {"id": finding_id(rule, subject), "rule": rule, "subject": subject, "severity": severity,
            "evidence": evidence, "detail": detail, "status": None}


def _carried(f):
    """A finding whose source was not read. It holds closed values only, as an earlier report may have been altered."""
    return {"id": f["id"], "rule": f["rule"], "subject": "", "severity": f["severity"], "evidence": [],
            "detail": RULES[f["rule"]][2], "status": "not checked"}


def _require(ok):
    if not ok:
        raise ValueError("not an SRE report")


def _text(value):
    _require(isinstance(value, str) and value.isprintable() and len(value) <= 500 and not _HIDDEN.search(value))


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


def _list_of(check):
    def checks(value):
        _require(isinstance(value, list))
        for item in value:
            check(item)
    return checks


def _record(**fields):
    def check(value):
        _require(isinstance(value, dict) and value.keys() == fields.keys())
        for name, field in fields.items():
            field(value[name])
    return check


_EVIDENCE = _record(path=_text, line=lambda v: _require(type(v) is int and v >= 1))
_ID = _matches(r"SRE-(?:%s)-[0-9a-f]{8}" % "|".join(RULES))
_FINDING = _record(id=_ID, rule=_one_of(*RULES), subject=_text, severity=_one_of(*SEVERITIES),
                   evidence=_list_of(_EVIDENCE), detail=_text, status=_one_of(None, "new", "still open", "not checked"))
_REPORT = _record(
    schema=_one_of(SCHEMA), run=_run_id, head=_matches(r"unknown|[0-9a-f]{40}|[0-9a-f]{64}"),
    compared_with=_optional(_run_id), findings=_list_of(_FINDING), gone=_list_of(_record(id=_ID, severity=_one_of(*SEVERITIES))),
    unread=_list_of(_record(source=_text, why=_text)), not_measured=_list_of(_record(source=_text, why=_text, how=_text)))


def load_report(text):
    """Returns the report held in `text`, or raises ValueError. The input is never trusted."""
    try:
        report = json.loads(text)
    except RecursionError:
        raise ValueError("not an SRE report") from None
    _REPORT(report)
    ids = [f["id"] for f in report["findings"]]
    _require(len(ids) == len(set(ids)))
    for f in report["findings"]:
        if f["status"] == "not checked":
            _require(f == _carried(f) and f["id"].rpartition("-")[0] == "SRE-" + f["rule"])
        else:
            _require(f["id"] == finding_id(f["rule"], f["subject"]))
    return report


def _order(entry):
    return SEVERITIES.index(entry["severity"]), entry["id"]


def _state(report, source):
    if source not in SOURCE_NAMES:
        raise ValueError("unknown source")
    if any(u["source"] == source for u in report["unread"]):
        return "could not be read"
    return "not measured" if any(n["source"] == source for n in report["not_measured"]) else "read"


def compare(old, new):
    """Returns `new` with each finding marked against `old`, which may be None.

    A finding whose source this run did not read is kept without its evidence, as those lines may have moved,
    and without the earlier report's text.
    """
    before = {f["id"]: f for f in old["findings"]} if old else {}
    now = {f["id"]: f for f in new["findings"]}
    findings, gone = [], []
    for i, f in {**before, **now}.items():
        if _state(new, RULES[f["rule"]][0]) != "read":
            findings.append(_carried(f))
        elif i in now:
            findings.append(dict(f, status="still open" if i in before else "new"))
        else:
            gone.append({"id": i, "severity": f["severity"]})
    return dict(new, compared_with=old["run"] if old else None,
                findings=sorted(findings, key=_order), gone=sorted(gone, key=_order))


def _row(*cells):
    return "| %s |" % " | ".join(str(c).replace("\\", "\\\\").replace("|", "\\|") for c in cells)


def _summary(report):
    found = report["findings"]
    counts = ["%d %s" % (n, s) for s in SEVERITIES if (n := sum(f["severity"] == s for f in found))]
    marks = tuple(sum(f["status"] == s for f in found) for s in ("new", "still open", "not checked"))
    return ["%d findings%s. New %d, still open %d, not checked %d, gone %d."
            % (len(found), ": " + ", ".join(counts) if counts else "", *marks, len(report["gone"]))]


def _findings(report):
    if not report["findings"] and not report["gone"]:
        return ["No findings."]
    rows = [_row("Id", "Severity", "Status", "What", "Evidence", "Next step"), "|---|---|---|---|---|---|"]
    for f in report["findings"]:
        where = ", ".join("%s:%d" % (e["path"], e["line"]) for e in f["evidence"])
        if f["status"] == "not checked":
            where = "not read in this run"
        rows.append(_row(f["id"], f["severity"], f["status"], f["detail"], where, RULES[f["rule"]][1]))
    rows += [_row(g["id"], g["severity"], "gone", "No longer found", "", "") for g in report["gone"]]
    return rows


def _not_measured(report):
    rows = [_row("Source", "Why", "How to turn it on"), "|---|---|---|"]
    rows += [_row(n["source"], n["why"], n["how"]) for n in report["not_measured"]]
    return rows + ["Could not be read: %s, %s." % (u["source"], u["why"]) for u in report["unread"]]


def render(report):
    when = datetime.strptime(report["run"], RUN_FORMAT).strftime("%d/%m/%Y %H:%M UTC")
    lines = ["# SRE report %s, %s" % (when, "INCOMPLETE" if report["unread"] else "COMPLETE"),
             "Project head %s. Compared with: %s." % (report["head"][:7], report["compared_with"] or "no earlier run"),
             "", "## Summary", *_summary(report), "", "## Findings", *_findings(report)]
    for title, sources in MEASURES:
        lines += ["", "## " + title, *("- %s: %s" % (s, _state(report, s)) for s in sources)]
    lines += ["", "## Not measured", *_not_measured(report)]
    return "\n".join(lines) + "\n"
