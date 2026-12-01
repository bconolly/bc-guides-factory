"""Flag library entries whose `source_quote` is no longer in the source file.

Read only and offline: it runs `git show <sha>:<path>` in RAG_SOURCE_REPO and looks for the
quote as a fixed string. It never edits or deletes an entry, and never uses a shell or a regex.

    python -m rag.stale                      # whole library, repo from RAG_SOURCE_REPO
    python -m rag.stale --repo ~/src/app
    python -m rag.stale --files a.rs b.tsx --strict   # drafts: exit 1 if any is stale
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

from .library import Entry, load_library, parse_entry


@dataclass
class Stale:
    entry_id: str
    reason: str


def _read_at(repo: Path, sha: str, path: str) -> str | None:
    # Argument list, no shell. The sha is hex or HEAD and the path has only safe characters
    # (both validated when the entry is parsed), so neither can be read as an option.
    try:
        out = subprocess.run(
            ["git", "-C", str(repo), "show", f"{sha}:{path}"],
            capture_output=True, check=True, timeout=30,
        ).stdout
    except (subprocess.SubprocessError, OSError):
        return None
    return out.decode("utf-8", errors="replace")


def find_stale(entries: list[Entry], repo: Path) -> list[Stale]:
    stale = []
    for e in entries:
        if not e.source_quote:
            continue
        text = _read_at(repo, e.source_sha, e.source_path)
        if text is None:
            stale.append(Stale(e.id, f"cannot read {e.source_ref} in {repo}"))
        elif e.source_quote not in text:  # fixed-string match
            stale.append(Stale(e.id, f"quote not found in {e.source_ref}"))
    return stale


def check_entries(entries: list[Entry], repo: Path) -> list[str]:
    """The report lines for stdout. The reason for each stale entry goes to stderr."""
    checked = sum(1 for e in entries if e.source_quote)
    stale = find_stale(entries, repo)
    for s in stale:
        print(f"  {s.entry_id}: {s.reason}", file=sys.stderr)
    return [f"STALE: {s.entry_id}" for s in stale] + [f"{len(stale)} stale of {checked} checked"]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--path", default="library")
    ap.add_argument("--repo", default=os.environ.get("RAG_SOURCE_REPO", ""))
    ap.add_argument("--files", nargs="+", help="check only these entry files (parsed strictly)")
    ap.add_argument("--strict", action="store_true", help="exit 1 when any entry is stale")
    a = ap.parse_args()
    try:
        entries = [parse_entry(Path(f)) for f in a.files] if a.files else load_library(Path(a.path))
    except ValueError as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    if not any(e.source_quote for e in entries):
        print("0 stale of 0 checked")
        return 0
    repo = Path(a.repo) if a.repo else None
    if repo is None or not (repo / ".git").exists():
        print("skipped: set RAG_SOURCE_REPO to the source repo to check source quotes", file=sys.stderr)
        return 0
    lines = check_entries(entries, repo)
    print("\n".join(lines))
    return 1 if len(lines) > 1 and a.strict else 0


if __name__ == "__main__":
    sys.exit(main())
