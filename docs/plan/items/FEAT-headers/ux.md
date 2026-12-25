# UX and acceptance criteria

Item `FEAT-headers`. Criteria copied word for word from `docs/plan/archive/root-20261225/plan.md`.

- AC-109: Every tracked file that is not exempt starts with a valid header. A CI check names each file that does not. An unreadable file or malformed header fails.
- AC-110: The comment ratchet ignores only a valid header of up to 6 lines. Any other new comment line still counts.
