# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Make `capabilities/autonomous/run.sh` start `claude` and run its timeout timer through the shared process helpers in `capabilities/_lib/proc.sh`, as described under "Interfaces for this task" in the architecture, so `run.sh` holds no process-group kill code of its own. Tests in `tests/autonomous_test.sh` cover both the wiring and the refusal when the host has no `setsid`. | `capabilities/autonomous/run.sh`, `capabilities/benchmark/run-pilot.sh`, `capabilities/benchmark/README.md`, `tests/autonomous_test.sh`, `tests/autonomous_settings_test.sh`, `tests/benchmark_pilot_test.sh` | 40 | n/a: wiring change, covered by example tests |

Acceptance: `bash tests/autonomous_test.sh` passes. Existing tests stay green and are not weakened.
