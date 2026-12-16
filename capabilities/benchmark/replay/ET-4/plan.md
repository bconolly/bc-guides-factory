# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | When `capabilities/benchmark/replay.sh` is interrupted or terminated while a child it started is running (the grading check, the runner or the audit), stop that child's whole process tree, not only the child itself, as described under "Interfaces for this task" in the architecture. A test interrupts a run during grading with a check that leaves a grandchild which ignores TERM, and asserts that no process of the run is left. | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 40 | n/a: process handling, covered by example tests |

Acceptance: the interrupt-during-grading tests in `tests/replay_test.sh` pass. Existing tests stay green and are not weakened.
