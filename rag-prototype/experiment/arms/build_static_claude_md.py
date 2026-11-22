"""Arm C: write the N most-needed library entries as a static block for CLAUDE.md.

    python experiment/arms/build_static_claude_md.py --ids-file experiment/arms/static_ids.txt

Choose the ids BEFORE seeing arm B results (e.g. the entries you expect the task set to
need most), and keep the same file for every arm C run.
"""
import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from rag.library import load_library  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--ids-file", default=str(ROOT / "experiment/arms/static_ids.txt"))
ap.add_argument("--out", default=str(ROOT / "experiment/arms/static_snippets.md"))
a = ap.parse_args()

wanted = [l.strip() for l in Path(a.ids_file).read_text().splitlines() if l.strip() and not l.startswith("#")]
by_id = {e.id: e for e in load_library(ROOT / "library")}
parts = ["\n\n## Vetted snippets (house patterns - prefer these)\n"]
for i in wanted:
    e = by_id[i]
    fence = "rust" if e.lang == "rust" else "tsx"
    parts.append(f"### {e.title}\nWhen to use: {e.when_to_use}\n```{fence}\n{e.code}```\n")
Path(a.out).write_text("\n".join(parts))
print(f"wrote {len(wanted)} entries to {a.out}")
