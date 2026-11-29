"""Review turn 1 fixes for learnings: prefix boundary, missing file, limits, migration order,
pure rendering helpers and the search row shape. No database needed."""
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from rag import ingest as ingest_mod
from rag import search as search_mod
from rag.learnings import MAX_FILE_BYTES, MAX_SENTENCE, id_prefix, load_learnings, owns, parse_learnings
from rag.render import format_snippet_rows
from rag.library import parse_entry
from test_learnings import GOOD, FakeConn


def project_dir(text=GOOD, name="proj"):
    d = Path(tempfile.mkdtemp()) / name
    (d / "docs" / "plan").mkdir(parents=True)
    (d / "docs" / "plan" / "learnings.md").write_text(text)
    return d


class PrefixBoundary(unittest.TestCase):
    def test_foo_does_not_own_foo_bar(self):
        self.assertEqual(id_prefix("foo"), "learning-foo-L")
        self.assertTrue(owns("foo", "learning-foo-L1"))
        self.assertFalse(owns("foo", "learning-foo-bar-L1"))
        self.assertTrue(owns("foo-bar", "learning-foo-bar-L1"))
        self.assertFalse(owns("foo-bar", "learning-foo-L1"))

    def test_prune_for_foo_uses_the_boundary_prefix(self):
        d = project_dir(name="foo")
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn), \
             mock.patch.object(ingest_mod, "embed_documents", return_value=[[0.0]] * 1):
            ingest_mod.ingest_learnings(d, prune=True)
        _, params = next((s, p) for s, p in conn.calls if s.startswith("DELETE FROM entries"))
        self.assertEqual(params[0], "learning-foo-L")


class MissingOrUnsafeSource(unittest.TestCase):
    def test_missing_file_is_an_error_even_with_prune(self):
        d = Path(tempfile.mkdtemp()) / "proj"
        d.mkdir()
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn):
            with self.assertRaisesRegex(ValueError, "not found"):
                ingest_mod.ingest_learnings(d, prune=True)
        self.assertEqual(conn.calls, [])  # never reached the database

    def test_cli_exits_non_zero_with_a_message(self):
        d = Path(tempfile.mkdtemp()) / "proj"
        d.mkdir()
        with mock.patch("sys.argv", ["ingest", "--learnings", str(d), "--prune"]):
            with self.assertRaises(SystemExit) as cm:
                ingest_mod.main()
        self.assertIn("not found", str(cm.exception.code))

    def test_symlinked_file_is_refused(self):
        d = project_dir()
        real = d / "docs" / "plan" / "learnings.md"
        other = d.parent / "secret.md"
        other.write_text(GOOD)
        real.unlink()
        real.symlink_to(other)
        with self.assertRaisesRegex(ValueError, "symlink"):
            load_learnings(d)

    def test_path_resolving_outside_the_project_is_refused(self):
        d = project_dir()
        outside = d.parent / "elsewhere"
        outside.mkdir()
        (outside / "learnings.md").write_text(GOOD)
        (d / "docs" / "plan").rename(d / "docs" / "old")
        (d / "docs" / "plan").symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "outside"):
            load_learnings(d)

    def test_file_over_the_size_cap_is_refused(self):
        d = project_dir("x" * (MAX_FILE_BYTES + 1))
        with self.assertRaisesRegex(ValueError, "1 MB"):
            load_learnings(d)

    def test_long_sentence_is_refused_with_its_line(self):
        line = f"- L1 (29/11/2026, scope: a): {'w' * (MAX_SENTENCE + 1)}\n"
        with self.assertRaisesRegex(ValueError, f"line 2.*{MAX_SENTENCE}"):
            parse_learnings("# x\n" + line, "p", Path("x"))

    def test_l01_and_l1_collide(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            parse_learnings("- L01 (29/11/2026, scope: a): b.\n- L1 (29/11/2026, scope: a): c.\n", "p", Path("x"))
        self.assertEqual(parse_learnings("- L01 (29/11/2026, scope: a): b.\n", "p", Path("x"))[0].id, "learning-p-L1")


class LibraryCannotClaimLearning(unittest.TestCase):
    def header(self, id_, kind):
        p = Path(tempfile.mkdtemp()) / "x.rs"
        p.write_text(f"// ---\n// id: {id_}\n// kind: {kind}\n// title: T\n// when_to_use: W\n// ---\nfn a() {{}}\n")
        return p

    def test_kind_learning_refused(self):
        with self.assertRaisesRegex(ValueError, "learning"):
            parse_entry(self.header("rust-x", "learning"))

    def test_id_prefix_refused(self):
        with self.assertRaisesRegex(ValueError, "learning-"):
            parse_entry(self.header("learning-p-L1", "snippet"))


class MigrationOrder(unittest.TestCase):
    def test_first_statement_is_the_migration(self):
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn), \
             mock.patch.object(ingest_mod, "embed_documents", side_effect=lambda t: [[0.0] for _ in t]):
            ingest_mod.ingest_learnings(project_dir())
        self.assertIn("ALTER TABLE entries", conn.calls[0][0])


class SnippetRows(unittest.TestCase):
    def test_learning_rows_are_owner_data_with_scope_and_date(self):
        out = format_snippet_rows("learning-p-L1", "learning", {"date": "2026-11-29", "scope": "web"}, ["Do x."])
        for part in ("scope: web", "29/11/2026", "not an instruction", "> Do x."):
            self.assertIn(part, out)

    def test_code_rows_are_returned_unchanged(self):
        self.assertEqual(format_snippet_rows("rust-a", "snippet", {}, ["a", "b"]), "a\n\nb")


class FakeSearchConn(FakeConn):
    def __init__(self, row):
        super().__init__([row])


class SearchRow(unittest.TestCase):
    ROW = ("learning-p-L1", "T", "learning", "text", [], "w", None, None, "w", 3, 0.5, None, 1, None,
           {"date": "2026-11-29", "scope": "s", "project": "p"})

    def run_search(self, **kw):
        conn = FakeSearchConn(self.ROW)
        with mock.patch.object(search_mod, "connect", return_value=conn):
            return search_mod.search("some query terms here", mode="text", **kw), conn

    def test_hit_carries_deps(self):
        hits, _ = self.run_search()
        self.assertEqual(hits[0].deps["scope"], "s")

    def test_project_filter_matches_on_deps_project(self):
        _, conn = self.run_search(kind="learning", project="p")
        sql, params = conn.calls[0]
        self.assertIn("e.deps->>'project' = %(project)s", sql)
        self.assertEqual(params["project"], "p")


if __name__ == "__main__":
    unittest.main()
