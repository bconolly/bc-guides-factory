import unittest

from rag import config


class ClampK(unittest.TestCase):
    def test_default_is_two(self):
        self.assertEqual(config.MCP_DEFAULT_K, 2)

    def test_requests_above_the_cap_are_cut(self):
        self.assertEqual(config.clamp_k(5), config.MCP_MAX_K)
        self.assertLessEqual(config.MCP_MAX_K, 3)

    def test_small_and_invalid_values(self):
        self.assertEqual(config.clamp_k(1), 1)
        self.assertEqual(config.clamp_k(0), 1)
        self.assertEqual(config.clamp_k(-4), 1)


class DbPort(unittest.TestCase):
    def reload(self, **env):
        import importlib, os
        old = {k: os.environ.get(k) for k in ("RAG_DB_PORT", "RAG_DATABASE_URL")}
        try:
            for k in old:
                os.environ.pop(k, None)
            os.environ.update(env)
            return importlib.reload(config).DATABASE_URL
        finally:
            for k, v in old.items():
                os.environ.pop(k, None)
                if v is not None:
                    os.environ[k] = v
            importlib.reload(config)

    def test_default_port(self):
        self.assertTrue(self.reload().endswith("localhost:5433/rag"))

    def test_port_override(self):
        self.assertTrue(self.reload(RAG_DB_PORT="5434").endswith("localhost:5434/rag"))

    def test_explicit_url_wins(self):
        self.assertEqual(self.reload(RAG_DB_PORT="5434", RAG_DATABASE_URL="postgresql://x"), "postgresql://x")


if __name__ == "__main__":
    unittest.main()
