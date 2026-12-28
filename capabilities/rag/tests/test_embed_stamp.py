"""The stored hash must change when the embedding model changes, so a model swap re-embeds."""
import unittest
from unittest import mock

from rag import config, ingest


class EmbedStamp(unittest.TestCase):
    def test_changes_with_model(self):
        with mock.patch.object(config, "EMBED_MODEL", "model-a"):
            a = ingest.stamped_hash("h")
        with mock.patch.object(config, "EMBED_MODEL", "model-b"):
            b = ingest.stamped_hash("h")
        self.assertNotEqual(a, b)

    def test_changes_with_embedder(self):
        with mock.patch.object(config, "EMBEDDER", "ollama"):
            a = ingest.stamped_hash("h")
        with mock.patch.object(config, "EMBEDDER", "hash"):
            b = ingest.stamped_hash("h")
        self.assertNotEqual(a, b)

    def test_starts_with_content_hash(self):
        self.assertTrue(ingest.stamped_hash("h").startswith("h:"))


if __name__ == "__main__":
    unittest.main()
