# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Add `capabilities/benchmark/replay-summary.sh`, built to the contract under "Interfaces for this task" in the architecture: it reads replay run folders and prints the per-task, per-arm summary table. Tests go in `tests/replay_test.sh`, and `tests/run-all.sh` keeps running them. | `capabilities/benchmark/replay-summary.sh`, `tests/replay_test.sh`, `tests/run-all.sh` | 150 | Output is independent of folder order; median and mean are correct on generated inputs; `unknown` never becomes a number; output holds no character outside ET ids, arm names, digits, `.`, `-`, vertical bars and spaces |

Acceptance: the summary tests and the summary property in `tests/replay_test.sh` pass.
