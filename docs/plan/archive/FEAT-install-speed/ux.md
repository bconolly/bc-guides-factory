# UX and acceptance criteria

No screen changes.

- AC-1: The install tests run the same checks as before. A project that a test only needs as a starting point is a copy of one real install, and a check proves that the copy equals a fresh install, file by file, with modes and links.
- AC-2: Every check runs in exactly one CI test job, whether the install suite runs whole or in three parts.
- AC-3: Every shared CI test job of the final pull request run finishes in under 480 seconds.
- AC-4: When a suite fails, `tests/run-all.sh` prints each of its `FAIL` lines, as well as its last 20 lines.
