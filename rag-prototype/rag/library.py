"""Read library entries: a code file whose first lines are a YAML header in // comments.

    // ---
    // id: rust-axum-handler-apperror
    // kind: template            # template | snippet | test_pattern | convention
    // framework: [axum, tokio]
    // title: axum JSON handler with AppError
    // when_to_use: One or two sentences, written for retrieval.
    // deps: {axum: "0.8", tokio: "1"}
    // ---
"""
from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass, field
from pathlib import Path

import yaml

LANG_BY_SUFFIX = {".rs": "rust", ".ts": "ts", ".tsx": "ts"}
REQUIRED = ("id", "kind", "title", "when_to_use")


@dataclass
class Entry:
    id: str
    kind: str
    lang: str
    title: str
    when_to_use: str
    code: str
    path: Path
    framework: list[str] = field(default_factory=list)
    deps: dict = field(default_factory=dict)
    verified_at: str | None = None

    @property
    def content_hash(self) -> str:
        meta = json.dumps([self.title, self.when_to_use, self.framework, self.deps, self.verified_at])
        return hashlib.sha256((meta + self.code).encode()).hexdigest()


def _reject_unquoted_hash(path: Path, header_lines: list[str]) -> None:
    """YAML treats ' #' in an unquoted value as the start of a comment, so
    `title: Tests in a #[cfg(test)] module` silently loads as `Tests in a`.
    Fail loudly for the free-text fields instead of ingesting a truncated one."""
    for raw in header_lines:
        line = raw.removeprefix("//").removeprefix(" ")
        m = re.match(r"(title|when_to_use):\s*(\S.*)$", line)
        if m and m.group(2)[0] not in "\"'|>" and " #" in m.group(2):
            raise ValueError(f"{path}: {m.group(1)} contains ' #' but is not quoted, so YAML would cut it "
                             f"off at the '#'. Wrap the value in double quotes.")


def parse_entry(path: Path, verified: dict[str, str] | None = None) -> Entry:
    lines = path.read_text().splitlines()
    if not lines or lines[0].strip() != "// ---":
        raise ValueError(f"{path}: missing '// ---' metadata header")
    end = next(i for i in range(1, len(lines)) if lines[i].strip() == "// ---")
    header = "\n".join(l.removeprefix("//").removeprefix(" ") for l in lines[1:end])
    _reject_unquoted_hash(path, lines[1:end])
    meta = yaml.safe_load(header) or {}
    missing = [k for k in REQUIRED if k not in meta]
    if missing:
        raise ValueError(f"{path}: header missing {missing}")
    return Entry(
        id=meta["id"],
        kind=meta["kind"],
        lang=LANG_BY_SUFFIX[path.suffix],
        title=meta["title"],
        when_to_use=" ".join(str(meta["when_to_use"]).split()),
        framework=list(meta.get("framework") or []),
        deps=dict(meta.get("deps") or {}),
        code="\n".join(lines[end + 1 :]).strip("\n") + "\n",
        path=path,
        verified_at=(verified or {}).get(meta["id"]),
    )


def load_library(root: Path) -> list[Entry]:
    vfile = root / "verified.json"  # written only by verify/ scripts after tests pass
    verified = json.loads(vfile.read_text()) if vfile.exists() else {}
    entries = [
        parse_entry(p, verified)
        for p in sorted(root.rglob("*"))
        if p.suffix in LANG_BY_SUFFIX and p.is_file()
    ]
    ids = [e.id for e in entries]
    dupes = {i for i in ids if ids.count(i) > 1}
    if dupes:
        raise ValueError(f"duplicate entry ids: {sorted(dupes)}")
    return entries
