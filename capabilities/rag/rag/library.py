"""Read library entries: a code file whose first lines are a YAML header in // comments.

    // ---
    // id: rust-axum-handler-apperror
    // kind: template            # template | snippet | test_pattern | convention
    // framework: [axum, tokio]
    // title: axum JSON handler with AppError
    // when_to_use: One or two sentences, written for retrieval.
    // deps: {axum: "0.8", tokio: "1"}
    // source: src/handlers/jobs.rs@<7-40 hex sha, or HEAD>   # optional
    // source_quote: fn claim_job(id: JobId)                   # optional, one line, needs source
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
TEXT_KEYS = ("title", "when_to_use", "source", "source_quote")

# Optional provenance: `source: <path>@<sha>` and `source_quote: <one line>`. The quote must still
# appear in that file at that sha (checked by rag/stale.py, which only flags and never edits).
SOURCE_PATH_RE = re.compile(r"[A-Za-z0-9_./-]+")
SOURCE_SHA_RE = re.compile(r"[0-9a-fA-F]{7,40}")
MAX_QUOTE = 200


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
    source_ref: str | None = None  # "<path>@<sha>", sha may be the literal HEAD
    source_quote: str | None = None

    @property
    def source_path(self) -> str | None:
        return self.source_ref.rsplit("@", 1)[0] if self.source_ref else None

    @property
    def source_sha(self) -> str | None:
        return self.source_ref.rsplit("@", 1)[1] if self.source_ref else None

    @property
    def content_hash(self) -> str:
        # verified_at is left out on purpose: re-running the tests changes the date but not the
        # content, and a changed hash would re-embed the entry for nothing. Ingest updates the
        # date on its own (see rag/ingest.py).
        parts = [self.title, self.when_to_use, self.framework, self.deps]
        if self.source_ref:  # appended only when present, so existing entries keep their hash
            parts += [self.source_ref, self.source_quote]
        meta = json.dumps(parts)
        return hashlib.sha256((meta + self.code).encode()).hexdigest()


def _quote_text_fields(header: str) -> str:
    def fix(m: re.Match) -> str:
        value = m.group(2).strip()
        if not value or value[0] in "\"'|>":
            return m.group(0)  # already quoted, or a block scalar: leave it to YAML
        return f"{m.group(1)}: {json.dumps(value)}"

    return re.sub(rf"^({'|'.join(TEXT_KEYS)}):[ \t]*(.*)$", fix, header, flags=re.MULTILINE)


def validate_source(path: Path, ref: object, quote: object) -> tuple[str | None, str | None]:
    """Check the optional source fields. Raises ValueError naming the file on anything malformed."""
    if ref is None and quote is None:
        return None, None
    if ref is None:
        raise ValueError(f"{path}: source_quote needs a source")
    if not isinstance(ref, str) or ref.count("@") != 1:
        raise ValueError(f"{path}: source must look like <path>@<sha>")
    src, sha = ref.split("@")
    if not SOURCE_PATH_RE.fullmatch(src) or src.startswith("/") or ".." in src:
        raise ValueError(f"{path}: source path must be relative, use only A-Za-z0-9_./- and contain no '..'")
    if sha != "HEAD" and not SOURCE_SHA_RE.fullmatch(sha):
        raise ValueError(f"{path}: source sha must be 7 to 40 hex characters or HEAD")
    if quote is None:
        return ref, None
    if not isinstance(quote, str) or not quote or len(quote) > MAX_QUOTE:
        raise ValueError(f"{path}: source_quote must be one non-empty line of at most {MAX_QUOTE} characters")
    if any(ord(c) < 32 or ord(c) == 127 or c in "\u0085\u2028\u2029" for c in quote):
        raise ValueError(f"{path}: source_quote must be one line with no control characters")
    return ref, quote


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
    source_ref, source_quote = validate_source(path, meta.get("source"), meta.get("source_quote"))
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
        source_ref=source_ref,
        source_quote=source_quote,
    )


def _is_held_back(path: Path, root: Path) -> bool:
    # `_drafts` and `_rejected` (and any other `_` folder) hold unverified or failed files.
    return any(part.startswith("_") for part in path.relative_to(root).parts)


def load_library(root: Path) -> list[Entry]:
    vfile = root / "verified.json"  # written only by verify/ scripts after tests pass
    verified = json.loads(vfile.read_text()) if vfile.exists() else {}
    entries = [
        parse_entry(p, verified)
        for p in sorted(root.rglob("*"))
        if p.suffix in LANG_BY_SUFFIX and p.is_file() and not _is_held_back(p, root)
    ]
    ids = [e.id for e in entries]
    dupes = {i for i in ids if ids.count(i) > 1}
    if dupes:
        raise ValueError(f"duplicate entry ids: {sorted(dupes)}")
    return entries
