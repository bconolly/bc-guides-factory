# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Spend ledger. Move the spend arithmetic and `SPEND_TARGET_FRACTION` out of `capabilities/benchmark/bookkeeping.sh` into a new `capabilities/_lib/spend.sh`; `bookkeeping.sh check-budget` calls it and `tests/benchmark_bookkeeping_test.sh` passes unchanged. Add `capabilities/benchmark/replay/limits.env` (total limit and arm count), a ledger reader, `started` and `recorded` rows, a lock, and `replay.sh plan` (prints the arm share, target and allowance). | `capabilities/_lib/spend.sh`, `capabilities/benchmark/bookkeeping.sh`, `capabilities/benchmark/replay/limits.env`, `capabilities/benchmark/replay.sh`, `tests/spend_test.sh`, `tests/run-all.sh` | 280 | A run is never allowed when spent plus reserve passes the arm's share times 0.7; adding a row never raises the room left; an unknown or `started` row never counts below its caps; row order never changes the result; no run once the total is reached |

Acceptance: `bash tests/spend_test.sh` passes and `bash tests/benchmark_bookkeeping_test.sh` still passes.
