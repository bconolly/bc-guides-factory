"""Read a project's docs/plan/learnings.md into `learning` entries (a one-way copy).

The file is the source. This module only reads it. One line per learning:

    - L<n> (dd/mm/yyyy, scope: <narrowest scope>): <one sentence in the owner's words>

Other lines (headings, intro text) are ignored. A line that starts like a learning but does not
match is refused, so a typo is not silently dropped. The date and scope live in `deps`, which
is part of the content hash and is returned by search.
"""
from __future__ import annotations

import re
from datetime import datetime
from pathlib import Path

from .library import Entry

LEARNINGS_PATH = Path("docs") / "plan" / "learnings.md"
LINE = re.compile(r"^- L(\d+) \((\d{2}/\d{2}/\d{4}), scope: ([^)]+)\): (\S.*)$")
START = re.compile(r"^- L\d+\b")


def project_slug(name: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    if not slug:
        raise ValueError(f"Cannot make a project id from {name!r}.")
    return slug


def id_prefix(project: str) -> str:
    return f"learning-{project_slug(project)}-"


def parse_learnings(text: str, project: str, path: Path) -> list[Entry]:
    prefix, entries, seen = id_prefix(project), [], set()
    for no, line in enumerate(text.splitlines(), 1):
        if not START.match(line):
            continue
        m = LINE.match(line.rstrip())
        if not m:
            raise ValueError(f"{path} line {no}: expected '- L<n> (dd/mm/yyyy, scope: <scope>): <sentence>'")
        n, day, scope, sentence = m.group(1), m.group(2), m.group(3).strip(), m.group(4).strip()
        try:
            iso = datetime.strptime(day, "%d/%m/%Y").date().isoformat()
        except ValueError:
            raise ValueError(f"{path} line {no}: {day!r} is not a real date") from None
        if n in seen:
            raise ValueError(f"{path} line {no}: duplicate L{n}")
        seen.add(n)
        entries.append(Entry(
            id=f"{prefix}L{n}", kind="learning", lang="text", title=f"Learning L{n}: {scope}",
            when_to_use=sentence, code=sentence + "\n", path=path,
            deps={"date": iso, "scope": scope, "project": prefix.removeprefix("learning-").rstrip("-")},
        ))
    return entries


def load_learnings(project_dir: Path, project: str | None = None) -> list[Entry]:
    """Entries for <project_dir>/docs/plan/learnings.md; none if the file does not exist."""
    path = project_dir / LEARNINGS_PATH
    if not path.is_file():
        return []
    return parse_learnings(path.read_text(), project or project_dir.resolve().name, path)
