# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Fix two defects in `capabilities/benchmark/hillclimb-state.sh`, as described under "Interfaces for this task" in the architecture: the flow lock's release trap must work for a flow directory whose path holds an apostrophe or shell syntax, and `init` must check again, once it holds the lock, that the directory holds no flow yet. Tests in `tests/hillclimb_state_test.sh` cover both, with directory names that hold an apostrophe and a command substitution. | `capabilities/benchmark/hillclimb-state.sh`, `tests/hillclimb_state_test.sh` | 30 | n/a: small guard fixes, covered by example tests |

Acceptance: `bash tests/hillclimb_state_test.sh` passes. Existing tests stay green and are not weakened.
