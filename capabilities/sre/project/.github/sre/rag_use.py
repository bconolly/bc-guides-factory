"""The reader for the rag call log and a hit_rate.py results file.

Both hold query text. Only counts, days, scores, line numbers and fixed words leave this module.
"""
import json
import re
from collections import Counter
from datetime import datetime, timedelta, timezone

import records
import report

EVAL_SOURCE = "rag eval"
LOG_NAME = "rag call log"
RECENT = timedelta(days=report.RECENT_DAYS)
CLOCK_SKEW = timedelta(days=1)
MIN_SEARCHES = 10
MAX_QUERIES = 1000000
TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"
_TIME = re.compile(r"[1-9][0-9]{3}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
_SCORES = {"hit1": "hit@1", "hit3": "hit@3", "mrr": "mrr@10"}


def _kind(entry):
    if isinstance(entry, dict):
        if entry.get("tool") == "get_snippet" and isinstance(entry.get("id"), str):
            return "fetch"
        if entry.get("tool") == "search_snippets":
            if "error" in entry:
                return "refused"
            if isinstance(entry.get("ids"), list):
                return "found" if entry["ids"] else "empty"
    raise ValueError("not a call")


def _time(entry, now):
    """None for a line with no time. A time well ahead of `now` is no time either, or it would hide disuse."""
    if "ts" not in entry:
        return None
    text = entry["ts"]
    if not (isinstance(text, str) and _TIME.fullmatch(text)):
        raise ValueError("not a time")
    when = datetime.strptime(text, TIME_FORMAT).replace(tzinfo=timezone.utc)
    return when if when - now <= CLOCK_SKEW else None


def _lines(data, now):
    """([(line, time or None, kind)], the number of lines that could not be read)."""
    calls, unreadable = [], 0
    for n, raw in enumerate(data.split(b"\n"), 1):
        if not raw.strip():
            continue
        try:
            entry = json.loads(raw.decode("utf-8"))
            kind = _kind(entry)
            calls.append((n, _time(entry, now), kind))
        except (ValueError, RecursionError):
            unreadable += 1
    return calls, unreadable


def _tally(calls):
    count = Counter(kind for _, _, kind in calls)
    return {"searches": count["found"] + count["empty"] + count["refused"], "empty": count["empty"],
            "refused": count["refused"], "fetches": count["fetch"]}


def _finding(rule, subject, lines, detail=None):
    return records._finding(rule, subject, "low", LOG_NAME, lines, detail)


def _findings(timed, recent, total, now):
    """The subjects are fixed, so a finding keeps its id from one run to the next."""
    found = []
    if timed:
        line, newest, _ = max(timed, key=lambda call: call[1])
        if now - newest > RECENT:
            found.append(_finding("rag-unused", "no recent call", [line]))
    searches, empty = total["searches"], total["empty"]
    if searches >= MIN_SEARCHES and empty * 2 >= searches:
        lines = [n for n, _, kind in recent if kind == "empty"][-report.MAX_CITED:]
        found.append(_finding("rag-empty", "mostly empty", lines,
                              report.MOSTLY_EMPTY % (empty, searches)))
    return found


def usage(data, now):
    """(the counts, the findings) from a call log, or None when it holds no line."""
    calls, unreadable = _lines(data, now)
    if not calls:
        if unreadable:
            raise records.Bad("no line could be read")
        return None
    timed = [call for call in calls if call[1]]
    recent = [call for call in timed if now - call[1] <= RECENT]
    times = [when for _, when, _ in timed]
    first, last = (pick(times).strftime(report.DAY_FORMAT) if times else None for pick in (min, max))
    counts = {"total": _tally(calls), "recent": _tally(recent), "first": first, "last": last,
              "untimed": len(calls) - len(timed), "unreadable": unreadable}
    return counts, _findings(timed, recent, counts["recent"], now)


def quality(data):
    """The scores from a `hit_rate.py --out` file. The embedder's name is free text, so only `hash` is told."""
    broken = records.Bad("not a hit_rate.py results file")
    try:
        results = json.loads(data.decode("utf-8"))
        queries, embedder = results["all"]["n"], results["embedder"]
        scores = {name: results["all"][key] for name, key in _SCORES.items()}
    except (ValueError, KeyError, TypeError, RecursionError):
        raise broken from None
    if not (type(queries) is int and 1 <= queries <= MAX_QUERIES and isinstance(embedder, str)
            and all(type(score) in (int, float) and 0 <= score <= 1 for score in scores.values())):
        raise broken
    return dict({name: float(score) for name, score in scores.items()}, queries=queries, smoke=embedder == "hash")


def _parsed(path, parse):
    """(True, what `parse` makes of the file), or (False, None) when there is no such file."""
    with records.fixed_reasons():
        try:
            data = records.read_capped(path)
        except FileNotFoundError:
            return False, None
        return True, parse(data)


def _source(found, source, name, how, path, parse):
    """What `parse` makes of the file at `path`, or None with the reason noted in `found`."""
    why = "no %s given" % name
    if path is not None:
        try:
            there, result = _parsed(path, parse)
        except records.Unreadable as error:
            found["unread"].append({"source": source, "why": str(error)})
            return None
        if result:
            return result
        why = "the %s %s" % (name, "is empty" if there else "does not exist")
    found["not_measured"].append({"source": source, "why": why, "how": how})
    return None


def read(log, results, now):
    """The rag part of a report, from the two files the owner may name."""
    found = {"findings": [], "rag_calls": None, "rag_quality": None, "unread": [], "not_measured": []}
    if used := _source(found, report.RAG, "call log", "give --rag-log FILE", log, lambda data: usage(data, now)):
        found["rag_calls"], found["findings"] = used
    found["rag_quality"] = _source(found, EVAL_SOURCE, "eval file",
                                   "give --rag-eval FILE, a hit_rate.py --out file", results, quality)
    return found
