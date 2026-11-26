"""Header parsing tests. Plain unittest, no database or Ollama needed.

    uv run python -m unittest discover -s tests
"""
import tempfile
import unittest
from pathlib import Path

from rag.library import load_library, parse_entry

LIBRARY = Path(__file__).resolve().parent.parent / "library"


def entry_file(title: str, when: str) -> Path:
    d = Path(tempfile.mkdtemp())
    p = d / "x.rs"
    p.write_text(
        f"// ---\n// id: x\n// kind: snippet\n// framework: [std]\n"
        f"// title: {title}\n// when_to_use: {when}\n// deps: {{}}\n// ---\nfn main() {{}}\n"
    )
    return p


class HeaderParsing(unittest.TestCase):
    def test_hash_in_unquoted_value_is_kept(self):
        e = parse_entry(entry_file("Tests in a #[cfg(test)] module", "Use #[sqlx::test] for db tests."))
        self.assertEqual(e.title, "Tests in a #[cfg(test)] module")
        self.assertEqual(e.when_to_use, "Use #[sqlx::test] for db tests.")

    def test_quoted_values_still_work(self):
        e = parse_entry(entry_file('"Quoted: title"', "'single # quoted'"))
        self.assertEqual(e.title, "Quoted: title")
        self.assertEqual(e.when_to_use, "single # quoted")

    def test_colon_in_unquoted_value_is_kept(self):
        e = parse_entry(entry_file("Rust: a note", "When: always"))
        self.assertEqual(e.title, "Rust: a note")
        self.assertEqual(e.when_to_use, "When: always")

    def test_library_titles_match_the_source_text(self):
        for e in load_library(LIBRARY):
            raw = e.path.read_text()
            for key, value in (("title", e.title), ("when_to_use", e.when_to_use)):
                line = next(l for l in raw.splitlines() if l.startswith(f"// {key}:"))
                self.assertEqual(" ".join(line.split(":", 1)[1].split()), value, f"{e.id} {key} was cut short")


if __name__ == "__main__":
    unittest.main()


class ContentHash(unittest.TestCase):
    def test_verified_date_does_not_change_the_hash(self):
        p = entry_file("T", "W")
        a = parse_entry(p, {"x": "2026-11-22"})
        b = parse_entry(p, {"x": "2026-11-26"})
        self.assertNotEqual(a.verified_at, b.verified_at)
        self.assertEqual(a.content_hash, b.content_hash)

    def test_content_change_changes_the_hash(self):
        self.assertNotEqual(
            parse_entry(entry_file("T", "W")).content_hash,
            parse_entry(entry_file("T", "W2")).content_hash,
        )
