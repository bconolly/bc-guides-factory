"""The call log: each line carries the UTC time it was written. No database needed."""
import json
import re
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

from rag import mcp_server


class CallLog(unittest.TestCase):
    def logged(self, call):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "calls.jsonl"
            with mock.patch.object(mcp_server, "LOG", str(log)):
                call()
            return [json.loads(line) for line in log.read_text().splitlines()]

    def test_a_line_adds_only_its_utc_time(self):
        record = {"tool": "get_snippet", "id": "a", "token_est": 0}
        before = datetime.now(timezone.utc).replace(microsecond=0)
        [line] = self.logged(lambda: mcp_server._log(record))
        self.assertEqual(set(line), {*record, "ts"})
        self.assertEqual({k: line[k] for k in record}, record)
        self.assertRegex(line["ts"], re.compile(r"\A[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z\Z"))
        written = datetime.strptime(line["ts"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
        self.assertLess(written - before, timedelta(minutes=1))
        self.assertGreaterEqual(written, before)

    def test_a_refused_search_is_timed_too(self):
        with mock.patch.object(mcp_server, "search", side_effect=ValueError("bad lang")):
            [line] = self.logged(lambda: mcp_server.search_snippets("q", lang="x"))
        self.assertEqual((line["tool"], line["error"]), ("search_snippets", "bad lang"))
        self.assertIn("ts", line)


if __name__ == "__main__":
    unittest.main()
