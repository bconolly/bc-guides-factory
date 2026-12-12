# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Move the environment allowlist and the `claude -p` call out of `capabilities/autonomous/run.sh` into a new `capabilities/_lib/claude-run.sh` that `run.sh` sources, as described under "Interfaces for this task" in the architecture. Behaviour must not change: a test captures the prompt, arguments and environment the fake `claude` receives and asserts they are byte-equal to what the old code passed. `run-pilot.sh` copies `claude-run.sh` into its runner copy. | `capabilities/_lib/claude-run.sh`, `capabilities/autonomous/run.sh`, `capabilities/benchmark/run-pilot.sh`, `tests/autonomous_test.sh` | 150 | No variable outside the allowlist reaches `claude`, for generated environment names (seeded loop) |

Acceptance: `bash tests/autonomous_test.sh` passes. Existing tests stay green and are not weakened.
