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
# Free-text fields. YAML would read an unquoted " #" as a comment (cutting "#[cfg(test)]"
# off a title) and a ": " as a new key, so these are read as written unless quoted.
TEXT_KEYS = ("title", "when_to_use")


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
        # verified_at is left out on purpose: re-running the tests changes the date but not the
        # content, and a changed hash would re-embed the entry for nothing. Ingest updates the
        # date on its own (see rag/ingest.py).
        meta = json.dumps([self.title, self.when_to_use, self.framework, self.deps])
        return hashlib.sha256((meta + self.code).encode()).hexdigest()


def _quote_text_fields(header: str) -> str:
    def fix(m: re.Match) -> str:
        value = m.group(2).strip()
        if not value or value[0] in "\"'|>":
            return m.group(0)  # already quoted, or a block scalar: leave it to YAML
        return f"{m.group(1)}: {json.dumps(value)}"

    return re.sub(rf"^({'|'.join(TEXT_KEYS)}):[ \t]*(.*)$", fix, header, flags=re.MULTILINE)


def parse_entry(path: Path, verified: dict[str, str] | None = None) -> Entry:
    lines = path.read_text().splitlines()
    if not lines or lines[0].strip() != "// ---":
        raise ValueError(f"{path}: missing '// ---' metadata header")
    end = next(i for i in range(1, len(lines)) if lines[i].strip() == "// ---")
    header = "\n".join(l.removeprefix("//").removeprefix(" ") for l in lines[1:end])
    meta = yaml.safe_load(_quote_text_fields(header)) or {}
    missing = [k for k in REQUIRED if k not in meta]
    if missing:
        raise ValueError(f"{path}: header missing {missing}")
    if meta["kind"] == "learning" or str(meta["id"]).startswith("learning-"):
        # Only rag.learnings may create these, from a project's learnings.md.
        raise ValueError(f"{path}: kind 'learning' and ids starting 'learning-' are reserved")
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
