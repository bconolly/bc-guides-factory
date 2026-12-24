"""Reads the owner's decisions from docs/sre/decisions.tsv. The file is never written.

Only finding ids and decision words leave this module, never the reference or the owner's words.
"""
from datetime import timedelta

import records
import report

NAME = "docs/sre/decisions.tsv"
WORDS = ("accepted", "declined", "no-eval", "merged")


def _day(text):
    try:
        if records.DATE.fullmatch(text):
            return records.day_of(text)
    except ValueError:
        pass
    raise records.Bad("a date is not a real dd/mm/yyyy date")


def _row(line):
    cells = line.removesuffix("\r").split("\t")
    if len(cells) != 5:
        raise records.Bad("a row does not have five tab-separated columns")
    finding, date, word, _, owner_words = cells
    if not report.ANY_ID.fullmatch(finding):
        raise records.Bad("a finding id is not in the expected form")
    if word not in WORDS:
        raise records.Bad("an unknown decision word")
    if not report.visible(owner_words):
        raise records.Bad("a row without the owner's words")
    return finding, _day(date), word


@records.reader
def latest(project, today):
    """{finding id: word of its latest day}. None when that day holds different words, so row order cannot decide.

    A day past tomorrow would beat every later decision. Tomorrow is allowed, as an owner ahead of UTC writes it.
    """
    lines = [line for line in (records.text_of(project, NAME) or "").split("\n") if line.strip()]
    if len(lines) > records.MAX_ROWS:
        raise records.Bad("too many rows")
    found = {}
    for finding, day, word in map(_row, lines):
        if day - today > timedelta(days=1):
            raise records.Bad("a decision is dated after tomorrow")
        newest, words = found.get(finding, (day, set()))
        if day >= newest:
            found[finding] = day, words | {word} if day == newest else {word}
    return {finding: min(words) if len(words) == 1 else None for finding, (_, words) in found.items()}
