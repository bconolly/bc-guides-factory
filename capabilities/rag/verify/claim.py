"""Drop any stamp left under a draft's ids, and refuse an id the draft may not use."""
import re
import sys
from pathlib import Path

from header_id import header_id
from record import LIBRARY, load, save


def place(path: Path) -> Path:
    return path.parent.resolve() / path.name


drafts = [Path(p) for p in sys.argv[1:]]
ids = {header_id(p) for p in drafts}
entries = [p for lang in ("rust", "react") for p in (LIBRARY / lang).glob("*") if p.is_file()]
taken = {header_id(p) for p in entries if place(p) not in {place(d) for d in drafts}}
stale = (ids | {p.stem for p in drafts if p.suffix == ".rs"}) - taken
save({k: v for k, v in load().items() if k not in stale})
if not all(re.fullmatch(r"[A-Za-z0-9_.-]+", i) for i in ids):
    sys.exit("no plain id in its header")
if any(p.suffix == ".rs" and header_id(p) != p.stem for p in drafts):
    sys.exit("its header id differs from its file name")
if ids & taken:
    sys.exit("its id is already in the library")
