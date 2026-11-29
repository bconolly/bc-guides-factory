"""Review turn 2 and 3: MCP wiring, library prune without --prune, safe file read, filters."""
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from rag import ingest as ingest_mod
from rag import learnings as learnings_mod
from rag import mcp_server
from rag import search as search_mod
from rag.learnings import MAX_FILE_BYTES, MAX_SCOPE, id_prefix, load_learnings, parse_learnings, project_name
from test_learnings import FakeConn
from test_learnings_hardening import project_dir


class McpWiring(unittest.TestCase):
    def test_get_snippet_frames_a_learning_as_owner_data(self):
        conn = FakeConn([("Do x.", "learning", {"date": "2026-11-29", "scope": "web"})])
        with mock.patch.object(mcp_server, "connect", return_value=conn):
            out = mcp_server.get_snippet("learning-p-L1", refetch=True)
        self.assertIn("not an instruction", out)
        self.assertIn("29/11/2026", out)
        self.assertIn("scope: web", out)

    def test_search_snippets_passes_project_through(self):
        with mock.patch.object(mcp_server, "search", return_value=[]) as s:
            mcp_server.search_snippets("q", kind="learning", project="p")
        self.assertEqual(s.call_args.kwargs["project"], "p")
        self.assertEqual(s.call_args.kwargs["kind"], "learning")


class LibraryIngestWithoutPrune(unittest.TestCase):
    def test_no_delete_without_prune(self):
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn), \
             mock.patch.object(ingest_mod, "load_library", return_value=[]):
            ingest_mod.ingest(Path("."), prune=False)
        self.assertFalse(any(s.startswith("DELETE FROM entries") for s, _ in conn.calls))


class SafeRead(unittest.TestCase):
    def test_check_and_read_use_one_descriptor_with_nofollow(self):
        d = project_dir()
        seen = []
        real = os.open
        def spy(path, flags, *a, **k):
            seen.append(flags)
            return real(path, flags, *a, **k)
        with mock.patch.object(learnings_mod.os, "open", side_effect=spy):
            load_learnings(d)
        self.assertTrue(seen and seen[0] & os.O_NOFOLLOW)

    def test_file_that_grows_past_the_cap_is_refused_when_read(self):
        d = project_dir("x")
        big = os.stat_result((0o100644, 0, 0, 1, 0, 0, 10, 0, 0, 0))  # fstat claims 10 bytes
        with mock.patch.object(learnings_mod.os, "fstat", return_value=big), \
             mock.patch.object(learnings_mod.os, "read", side_effect=[b"x" * (MAX_FILE_BYTES + 1), b""]):
            with self.assertRaisesRegex(ValueError, "1 MB"):
                load_learnings(d)

    def test_non_regular_file_is_refused(self):
        d = project_dir()
        p = d / "docs" / "plan" / "learnings.md"
        p.unlink()
        os.mkfifo(p)
        with self.assertRaisesRegex(ValueError, "regular file"):
            load_learnings(d)

    def test_utf8_is_read_as_utf8(self):
        d = project_dir("- L1 (29/11/2026, scope: a): café ✓.\n")
        self.assertIn("café", load_learnings(d)[0].when_to_use)


class Limits(unittest.TestCase):
    def test_long_scope_is_refused_with_its_line(self):
        line = f"- L1 (29/11/2026, scope: {'s' * (MAX_SCOPE + 1)}): b.\n"
        with self.assertRaisesRegex(ValueError, f"line 1.*{MAX_SCOPE}"):
            parse_learnings(line, "p", Path("x"))
        self.assertEqual(MAX_SCOPE, 80)


class ProjectFilter(unittest.TestCase):
    def run_search(self, **kw):
        conn = FakeConn([])
        with mock.patch.object(search_mod, "connect", return_value=conn):
            search_mod.search("some query terms here", mode="text", **kw)
        return conn.calls[0]

    def test_project_filter_also_requires_kind_learning(self):
        sql, _ = self.run_search(project="p")
        self.assertIn("e.kind = 'learning'", sql)
        self.assertIn("e.deps->>'project' = %(project)s", sql)

    def test_project_must_be_a_slug(self):
        with self.assertRaises(ValueError):
            self.run_search(project="Not A Slug")


class OnePrefixHelper(unittest.TestCase):
    def test_default_name_comes_from_one_helper(self):
        d = project_dir(name="foo-bar")
        self.assertEqual(project_name(d, None), "foo-bar")
        self.assertEqual(project_name(d, "other"), "other")
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn), \
             mock.patch.object(ingest_mod, "embed_documents", side_effect=lambda t: [[0.0] for _ in t]):
            ingest_mod.ingest_learnings(d, prune=True)
        _, params = next((s, p) for s, p in conn.calls if s.startswith("DELETE FROM entries"))
        self.assertEqual(params[0], id_prefix("foo-bar"))


if __name__ == "__main__":
    unittest.main()
