import unittest

from rag.sent import SentTracker


class Sent(unittest.TestCase):
    def test_nothing_sent_means_everything_is_new(self):
        self.assertEqual(SentTracker().unsent("a", ["x", "y"]), ["x", "y"])

    def test_chunks_shown_by_search_are_skipped(self):
        t = SentTracker()
        t.record("a", "x")
        self.assertEqual(t.unsent("a", ["x", "y"]), ["y"])
        self.assertEqual(t.unsent("b", ["x"]), ["x"])  # per entry

    def test_whole_single_chunk_entry_is_fully_skipped(self):
        t = SentTracker()
        t.record("a", "only")
        self.assertEqual(t.unsent("a", ["only"]), [])

    def test_mark_all_then_nothing_left(self):
        t = SentTracker()
        t.mark_all("a", ["x", "y"])
        self.assertEqual(t.unsent("a", ["x", "y"]), [])


if __name__ == "__main__":
    unittest.main()
