"""Read a project's docs/plan/learnings.md into `learning` entries (a one-way copy).

The file is the source. This module only reads it. One line per learning:

    - L<n> (dd/mm/yyyy, scope: <narrowest scope>): <one sentence in the owner's words>

The file must be a regular file inside the project (no symlinks), at most 1 MB, with each
sentence at most 500 characters and each scope at most 80. Project names must already be lowercase slugs ("foo",
"foo-bar"), so two names cannot collapse to one id prefix. Other lines (headings, intro text) are ignored. A line that starts like a learning but does not
match is refused, so a typo is not silently dropped. The date and scope live in `deps`, which
is part of the content hash and is returned by search.
"""
from __future__ import annotations

import errno
import os
import re
import stat
from datetime import datetime
from pathlib import Path

from .library import Entry

LEARNINGS_PATH = Path("docs") / "plan" / "learnings.md"
LINE = re.compile(r"^- L(\d+) \((\d{2}/\d{2}/\d{4}), scope: ([^)]+)\): (\S.*)$")
START = re.compile(r"^- L\d+\b")


MAX_FILE_BYTES = 1024 * 1024
MAX_SENTENCE = 500
MAX_SCOPE = 80
SLUG = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")


def project_slug(name: str) -> str:
    """Refuse, rather than normalise, any name that is not already a slug: "My Project" and
    "my-project" would otherwise share ids and overwrite or prune each other."""
    if not SLUG.match(name):
        raise ValueError(f"Project name {name!r} must be lowercase letters, digits and single hyphens. "
                         "Pass --project-name.")
    return name


def id_prefix(project: str) -> str:
    # The uppercase L ends the prefix: slugs are lowercase, so "learning-foo-L" can never match
    # an id of project "foo-bar" ("learning-foo-bar-L1").
    return f"learning-{project_slug(project)}-L"


def owns(project: str, entry_id: str) -> bool:
    return entry_id.startswith(id_prefix(project))


def parse_learnings(text: str, project: str, path: Path) -> list[Entry]:
    prefix, entries, seen = id_prefix(project), [], set()
    slug = project_slug(project)
    for no, line in enumerate(text.splitlines(), 1):
        if not START.match(line):
            continue
        m = LINE.match(line.rstrip())
        if not m:
            raise ValueError(f"{path} line {no}: expected '- L<n> (dd/mm/yyyy, scope: <scope>): <sentence>'")
        n, day, scope, sentence = int(m.group(1)), m.group(2), m.group(3).strip(), m.group(4).strip()
        if len(scope) > MAX_SCOPE:
            raise ValueError(f"{path} line {no}: scope is over {MAX_SCOPE} characters")
        if len(sentence) > MAX_SENTENCE:
            raise ValueError(f"{path} line {no}: sentence is over {MAX_SENTENCE} characters")
        try:
            iso = datetime.strptime(day, "%d/%m/%Y").date().isoformat()
        except ValueError:
            raise ValueError(f"{path} line {no}: {day!r} is not a real date") from None
        if n in seen:
            raise ValueError(f"{path} line {no}: duplicate L{n}")
        seen.add(n)
        entries.append(Entry(
            id=f"{prefix}{n}", kind="learning", lang="text", title=f"Learning L{n}: {scope}",
            when_to_use=sentence, code=sentence + "\n", path=path,
            deps={"date": iso, "scope": scope, "project": slug},
        ))
    return entries


def project_name(project_dir: Path, project: str | None) -> str:
    """The one place the project name is decided: used for ids, the prune prefix and the filter."""
    return project_slug(project or project_dir.resolve().name)


def _read_capped(path: Path) -> str:
    """Open without following a symlink, check the descriptor, and read at most the cap from
    that same descriptor, so the check and the read cannot see different files."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        raise ValueError(f"{path} not found. Nothing was copied or pruned.") from None
    except OSError as e:
        if e.errno == errno.ELOOP:
            raise ValueError(f"{path} is a symlink; refusing to read it.") from None
        raise ValueError(f"{path} cannot be read ({e.strerror}). Nothing was copied or pruned.") from None
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValueError(f"{path} is not a regular file; refusing to read it.")
        if st.st_size > MAX_FILE_BYTES:
            raise ValueError(f"{path} is over 1 MB; refusing to read it.")
        data = b""
        while len(data) <= MAX_FILE_BYTES:
            chunk = os.read(fd, MAX_FILE_BYTES + 1 - len(data))
            if not chunk:
                break
            data += chunk
        if len(data) > MAX_FILE_BYTES:
            raise ValueError(f"{path} is over 1 MB; refusing to read it.")
    finally:
        os.close(fd)
    return data.decode("utf-8")


def load_learnings(project_dir: Path, project: str | None = None) -> list[Entry]:
    """Entries for <project_dir>/docs/plan/learnings.md. A missing or unsafe file is an error, so
    a wrong path can never look like success or lead to a prune."""
    name = project_name(project_dir, project)
    path = project_dir / LEARNINGS_PATH
    if path.is_symlink():
        raise ValueError(f"{path} is a symlink; refusing to read it.")
    if not path.resolve().is_relative_to(project_dir.resolve()):
        raise ValueError(f"{path} resolves outside the project folder; refusing to read it.")
    return parse_learnings(_read_capped(path), name, path)
