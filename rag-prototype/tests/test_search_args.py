"""Argument normalisation for search. Plain unittest, no database needed.

    uv run python -m unittest discover -s tests
"""
import unittest

from rag.search import normalise_kind, normalise_lang


class Lang(unittest.TestCase):
    def test_react_and_tsx_mean_ts(self):
        for v in ("react", "tsx", "TSX", " typescript ", "ts", "js"):
            self.assertEqual(normalise_lang(v), "ts", v)

    def test_rust_aliases(self):
        self.assertEqual(normalise_lang("Rust"), "rust")
        self.assertEqual(normalise_lang("rs"), "rust")

    def test_empty_means_no_filter(self):
        self.assertIsNone(normalise_lang(None))
        self.assertIsNone(normalise_lang(""))

    def test_unknown_is_refused(self):
        with self.assertRaises(ValueError):
            normalise_lang("go")


class Kind(unittest.TestCase):
    def test_known_and_unknown(self):
        self.assertEqual(normalise_kind("snippet"), "snippet")
        self.assertIsNone(normalise_kind(None))
        with self.assertRaises(ValueError):
            normalise_kind("pattern")


if __name__ == "__main__":
    unittest.main()
