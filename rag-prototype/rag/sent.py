"""Remember which chunk text has already been returned to the agent in this server process.

search_snippets returns the best chunk of each entry, which for most entries is the whole
entry. Agents then often call get_snippet for the same entry, paying for it twice. The
tracker lets get_snippet return only chunks the agent has not seen yet.
"""
from __future__ import annotations


class SentTracker:
    def __init__(self) -> None:
        self._sent: dict[str, set[str]] = {}

    def record(self, entry_id: str, code: str) -> None:
        self._sent.setdefault(entry_id, set()).add(code)

    def unsent(self, entry_id: str, chunks: list[str]) -> list[str]:
        seen = self._sent.get(entry_id, set())
        return [c for c in chunks if c not in seen]

    def mark_all(self, entry_id: str, chunks: list[str]) -> None:
        for c in chunks:
            self.record(entry_id, c)
