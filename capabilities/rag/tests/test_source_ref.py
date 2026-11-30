"""Optional `source` / `source_quote` header fields, and the read-only stale check.
No database or Ollama needed. The stale tests build a throwaway git repo.
"""
import contextlib
import io
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from rag import stale
from rag.library import MAX_QUOTE, load_library, parse_entry
from rag.stale import check_entries, find_stale

SHA = "a" * 40


def entry_file(extra: str = "", name: str = "x.rs", ident: str = "x") -> Path:
    d = Path(tempfile.mkdtemp())
    p = d / name
    p.write_text(
        f"// ---\n// id: {ident}\n// kind: snippet\n// framework: [std]\n"
        f"// title: T\n// when_to_use: W\n// deps: {{}}\n{extra}// ---\nfn main() {{}}\n"
    )
    return p


def parse(extra: str):
    return parse_entry(entry_file(extra))


class HeaderFields(unittest.TestCase):
    def test_fields_are_optional(self):
        e = parse("")
        self.assertIsNone(e.source_ref)
        self.assertIsNone(e.source_quote)

    def test_source_and_quote_parse(self):
        e = parse(f"// source: src/handlers/jobs.rs@{SHA}\n// source_quote: fn claim_job(id: JobId) -> Result<Job>\n")
        self.assertEqual(e.source_ref, f"src/handlers/jobs.rs@{SHA}")
        self.assertEqual(e.source_path, "src/handlers/jobs.rs")
        self.assertEqual(e.source_sha, SHA)
        self.assertEqual(e.source_quote, "fn claim_job(id: JobId) -> Result<Job>")

    def test_source_without_quote_is_fine(self):
        self.assertEqual(parse("// source: a/b.rs@abcdef1\n").source_sha, "abcdef1")

    def test_head_is_accepted(self):
        self.assertEqual(parse("// source: a/b.rs@HEAD\n").source_sha, "HEAD")

    def test_quote_with_colon_and_hash_is_kept(self):
        e = parse("// source: a.rs@HEAD\n// source_quote: let x: u8 = 1; // note #1\n")
        self.assertEqual(e.source_quote, "let x: u8 = 1; // note #1")

    def test_quote_without_source_is_rejected(self):
        with self.assertRaises(ValueError):
            parse("// source_quote: fn a()\n")

    def test_malformed_sources_are_rejected(self):
        bad = [
            "/etc/passwd@abcdef1",         # leading slash
            "../x.rs@abcdef1",             # parent traversal
            "a/../x.rs@abcdef1",
            "a b.rs@abcdef1",              # space
            "a;rm.rs@abcdef1",             # shell char
            "a$(x).rs@abcdef1",
            "a.rs@abcdef",                 # 6 hex, too short
            "a.rs@" + "a" * 41,            # too long
            "a.rs@ghijklm",                # not hex
            "a.rs@head",                   # HEAD is case sensitive
            "a.rs",                        # no sha
            "a.rs@abcdef1@abcdef1",
            "a.rs@",
            "@abcdef1",
        ]
        for value in bad:
            with self.subTest(value=value), self.assertRaises(ValueError):
                parse(f"// source: {value}\n")

    def test_malformed_quotes_are_rejected(self):
        with self.assertRaises(ValueError):
            parse('// source: a.rs@HEAD\n// source_quote: "line one\\nline two"\n')
        with self.assertRaises(ValueError):
            parse('// source: a.rs@HEAD\n// source_quote: "bell\\u0007"\n')
        with self.assertRaises(ValueError):
            parse('// source: a.rs@HEAD\n// source_quote: "tab\\there"\n')
        with self.assertRaises(ValueError):
            parse('// source: a.rs@HEAD\n// source_quote: ""\n')
        with self.assertRaises(ValueError):
            parse("// source: a.rs@HEAD\n// source_quote: " + "x" * 501 + "\n")

    def test_quote_limit_is_200_and_matches_the_auto_update_prompt(self):
        parse("// source: a.rs@HEAD\n// source_quote: " + "x" * 200 + "\n")
        with self.assertRaises(ValueError):
            parse("// source: a.rs@HEAD\n// source_quote: " + "x" * 201 + "\n")
        script = (Path(__file__).resolve().parent.parent / "scripts" / "auto-update.sh").read_text()
        self.assertEqual(MAX_QUOTE, 200)
        self.assertIn(f"at most {MAX_QUOTE} characters", script)
        self.assertEqual(re.findall(r"at most (\d+) characters", script), [str(MAX_QUOTE)])

    def test_fields_change_the_content_hash_only_when_present(self):
        plain = parse("").content_hash
        self.assertEqual(plain, parse("").content_hash)
        self.assertNotEqual(plain, parse("// source: a.rs@HEAD\n").content_hash)


def git(repo: Path, *args: str) -> str:
    return subprocess.run(
        ["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
        check=True, capture_output=True, text=True,
    ).stdout.strip()


class StaleCheck(unittest.TestCase):
    def setUp(self):
        self.repo = Path(tempfile.mkdtemp())
        git(self.repo, "init", "-q")
        (self.repo / "src").mkdir()
        (self.repo / "src" / "a.rs").write_text("fn keep() {}\nfn old_name(x: u8) {}\n")
        git(self.repo, "add", ".")
        git(self.repo, "commit", "-qm", "one")
        self.old = git(self.repo, "rev-parse", "HEAD")
        (self.repo / "src" / "a.rs").write_text("fn keep() {}\nfn new_name(x: u8) {}\n")
        git(self.repo, "commit", "-qam", "two")

    def entry(self, ident: str, sha: str, quote: str | None):
        extra = f"// source: src/a.rs@{sha}\n"
        if quote is not None:
            extra += f"// source_quote: {quote}\n"
        return parse_entry(entry_file(extra, ident=ident))

    def test_quote_found_at_old_sha_is_fresh_even_if_head_moved_on(self):
        self.assertEqual(find_stale([self.entry("e", self.old, "fn old_name(x: u8)")], self.repo), [])

    def test_quote_missing_at_head_is_flagged(self):
        stale = find_stale([self.entry("e", "HEAD", "fn old_name(x: u8)")], self.repo)
        self.assertEqual([s.entry_id for s in stale], ["e"])

    def test_quote_present_at_head_is_fresh(self):
        self.assertEqual(find_stale([self.entry("e", "HEAD", "fn new_name(x: u8)")], self.repo), [])

    def test_match_is_a_fixed_string_not_a_regex(self):
        # As a regex "fn .*_name" would match; as a fixed string it must not.
        stale = find_stale([self.entry("e", "HEAD", "fn .*_name")], self.repo)
        self.assertEqual(len(stale), 1)

    def test_shell_metacharacters_in_the_quote_are_inert(self):
        marker = self.repo / "pwned"
        quote = f"$(touch {marker}); `touch {marker}`"
        find_stale([self.entry("e", "HEAD", quote)], self.repo)
        self.assertFalse(marker.exists())

    def test_entries_without_a_quote_are_skipped(self):
        self.assertEqual(find_stale([self.entry("e", self.old, None)], self.repo), [])
        self.assertEqual(find_stale([parse_entry(entry_file())], self.repo), [])

    def test_unknown_sha_or_missing_file_is_flagged_not_crashed(self):
        stale = find_stale([self.entry("e", "b" * 40, "fn keep()")], self.repo)
        self.assertEqual(len(stale), 1)

    def test_check_never_edits_the_entry_or_the_repo(self):
        e = self.entry("e", "HEAD", "gone")
        before = (e.path.read_text(), git(self.repo, "status", "--porcelain"))
        find_stale([e], self.repo)
        self.assertEqual(before, (e.path.read_text(), git(self.repo, "status", "--porcelain")))

    def test_report_prints_stale_lines_and_a_count(self):
        entries = [self.entry("fresh", "HEAD", "fn new_name"), self.entry("gone", "HEAD", "fn old_name")]
        lines = check_entries(entries, self.repo)
        self.assertEqual(lines, ["STALE: gone", "1 stale of 2 checked"])

    def test_report_with_nothing_to_check(self):
        self.assertEqual(check_entries([parse_entry(entry_file())], self.repo), ["0 stale of 0 checked"])


class StaleMain(unittest.TestCase):
    """`main` with patched argv and environment: exit codes and output."""

    def setUp(self):
        self.repo = Path(tempfile.mkdtemp())
        git(self.repo, "init", "-q")
        (self.repo / "a.rs").write_text("fn here() {}\n")
        git(self.repo, "add", ".")
        git(self.repo, "commit", "-qm", "one")
        self.lib = Path(tempfile.mkdtemp())

    def put(self, name: str, quote: str) -> Path:
        p = self.lib / name
        p.write_text(
            f"// ---\n// id: {p.stem}\n// kind: snippet\n// framework: [std]\n// title: T\n"
            f"// when_to_use: W\n// deps: {{}}\n// source: a.rs@HEAD\n// source_quote: {quote}\n// ---\nfn main() {{}}\n"
        )
        return p

    def run_main(self, *argv, env=None):
        out, err = io.StringIO(), io.StringIO()
        base = {k: v for k, v in os.environ.items() if k != "RAG_SOURCE_REPO"}
        base.update(env or {})
        with mock.patch("sys.argv", ["rag.stale", *argv]), mock.patch.dict(os.environ, base, clear=True), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = stale.main()
        return rc, out.getvalue(), err.getvalue()

    def test_stale_only_flags_and_exits_0(self):
        self.put("s.rs", "fn gone() {}")
        rc, out, _ = self.run_main("--path", str(self.lib), "--repo", str(self.repo))
        self.assertEqual((rc, out), (0, "STALE: s\n1 stale of 1 checked\n"))

    def test_strict_exits_1_when_stale(self):
        self.put("s.rs", "fn gone() {}")
        rc, out, _ = self.run_main("--path", str(self.lib), "--repo", str(self.repo), "--strict")
        self.assertEqual((rc, out), (1, "STALE: s\n1 stale of 1 checked\n"))

    def test_strict_exits_0_when_fresh(self):
        self.put("f.rs", "fn here() {}")
        rc, out, _ = self.run_main("--path", str(self.lib), "--repo", str(self.repo), "--strict")
        self.assertEqual((rc, out), (0, "0 stale of 1 checked\n"))

    def test_malformed_header_exits_2(self):
        (self.lib / "bad.rs").write_text("fn main() {}\n")
        rc, out, err = self.run_main("--path", str(self.lib), "--repo", str(self.repo))
        self.assertEqual((rc, out), (2, ""))
        self.assertIn("bad.rs", err)

    def test_no_source_repo_skips_with_exit_0(self):
        self.put("s.rs", "fn gone() {}")
        rc, out, err = self.run_main("--path", str(self.lib), "--strict")
        self.assertEqual((rc, out), (0, ""))
        self.assertIn("skipped", err)

    def test_repo_comes_from_the_environment(self):
        self.put("s.rs", "fn gone() {}")
        rc, out, _ = self.run_main("--path", str(self.lib), env={"RAG_SOURCE_REPO": str(self.repo)})
        self.assertEqual((rc, out), (0, "STALE: s\n1 stale of 1 checked\n"))

    def test_files_mode_checks_only_the_named_files(self):
        stale_file = self.put("s.rs", "fn gone() {}")
        fresh_file = self.put("f.rs", "fn here() {}")
        rc, out, _ = self.run_main("--files", str(fresh_file), "--repo", str(self.repo), "--strict")
        self.assertEqual((rc, out), (0, "0 stale of 1 checked\n"))
        rc, out, _ = self.run_main("--files", str(stale_file), str(fresh_file), "--repo", str(self.repo), "--strict")
        self.assertEqual((rc, out), (1, "STALE: s\n1 stale of 2 checked\n"))

    def test_files_mode_with_a_malformed_file_exits_2(self):
        bad = self.lib / "bad.rs"
        bad.write_text("nope\n")
        rc, _, _ = self.run_main("--files", str(bad), "--repo", str(self.repo))
        self.assertEqual(rc, 2)


class LibrarySkipsUnderscoreFolders(unittest.TestCase):
    """library/_drafts and library/_rejected hold unverified or failed files: never loaded."""

    def make(self):
        root = Path(tempfile.mkdtemp())
        (root / "rust").mkdir()
        (root / "rust" / "ok.rs").write_text(entry_file(ident="ok").read_text())
        return root

    def test_malformed_files_in_rejected_and_drafts_are_ignored(self):
        root = self.make()
        for d in ("_rejected", "_drafts/rust", "rust/_scratch"):
            (root / d).mkdir(parents=True)
            (root / d / "bad.rs").write_text("not a header\n")
        self.assertEqual([e.id for e in load_library(root)], ["ok"])

    def test_a_valid_but_rejected_entry_is_not_loaded(self):
        root = self.make()
        (root / "_rejected").mkdir()
        (root / "_rejected" / "dup.rs").write_text(entry_file(ident="ok").read_text())  # would be a duplicate id
        self.assertEqual([e.id for e in load_library(root)], ["ok"])

    def test_a_root_whose_own_name_starts_with_underscore_still_loads(self):
        base = Path(tempfile.mkdtemp()) / "_lib"
        (base / "rust").mkdir(parents=True)
        (base / "rust" / "ok.rs").write_text(entry_file(ident="ok").read_text())
        self.assertEqual([e.id for e in load_library(base)], ["ok"])


class IngestWiring(unittest.TestCase):
    def test_ingest_writes_the_fields_and_applies_the_idempotent_migration(self):
        from unittest import mock

        from rag import ingest as ingest_mod
        from test_learnings import FakeConn

        p = entry_file("// source: a.rs@HEAD\n// source_quote: fn q()\n")
        conn = FakeConn()
        with mock.patch.object(ingest_mod, "connect", return_value=conn), \
             mock.patch.object(ingest_mod, "embed_documents", side_effect=lambda t: [[0.0] * 3 for _ in t]):
            ingest_mod._sync([parse_entry(p)], False, None)
        self.assertIn("source_ref", conn.calls[0][0])  # migration runs before anything else
        insert = next(c for c in conn.calls if "INSERT INTO entries" in c[0])
        self.assertIn("a.rs@HEAD", insert[1])
        self.assertIn("fn q()", insert[1])


if __name__ == "__main__":
    unittest.main()
