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


if __name__ == "__main__":
    unittest.main()
