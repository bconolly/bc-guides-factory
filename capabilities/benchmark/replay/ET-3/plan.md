# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Add `capabilities/benchmark/replay-summary.sh`: read replay run folders and print a summary table of the per-arm measures (median and mean per task and arm). Tests go in `tests/replay_test.sh`. | `capabilities/benchmark/replay-summary.sh`, `tests/replay_test.sh`, `tests/run-all.sh` | 150 | Output is independent of folder order; median and mean are correct on generated inputs; `unknown` never becomes a number; output holds no character outside ET ids, arm names, digits, `.`, `\|` and spaces |

Acceptance: `bash tests/replay_test.sh` passes.
