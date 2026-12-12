# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Move the environment allowlist and the `claude -p` call out of `capabilities/autonomous/run.sh` into a new `capabilities/_lib/claude-run.sh` that `run.sh` and `capabilities/benchmark/run-pilot.sh` both call. Behaviour must not change: a test captures the prompt, arguments and environment the fake `claude` receives and asserts they are byte-equal to what the old code passed. | `capabilities/_lib/claude-run.sh`, `capabilities/autonomous/run.sh`, `capabilities/benchmark/run-pilot.sh`, `tests/autonomous_test.sh` | 150 | No variable outside the allowlist reaches `claude`, for generated environment names |

Acceptance: `bash tests/autonomous_test.sh` passes. Existing tests stay green and are not weakened.
