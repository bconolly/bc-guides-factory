# Plan

## Tasks

| Task | What | Files | Est. lines | Properties |
|---|---|---|---|---|
| T1 | Spend ledger, built to the concepts and interfaces in the architecture. Move the spend arithmetic and `SPEND_TARGET_FRACTION` out of `capabilities/benchmark/bookkeeping.sh` into a new `capabilities/_lib/spend.sh`; `bookkeeping.sh check-budget` calls it and `tests/benchmark_bookkeeping_test.sh` passes unchanged. Add `capabilities/benchmark/replay/limits.env`, the ledger reader and summary, the gate, `started` and `recorded` rows, the lock, and `replay.sh plan`. | `capabilities/_lib/spend.sh`, `capabilities/benchmark/bookkeeping.sh`, `capabilities/benchmark/replay/limits.env`, `capabilities/benchmark/replay.sh`, `tests/spend_test.sh`, `tests/run-all.sh` | 280 | For generated ledgers (seeded): a run is never allowed when spent plus reserve x rate passes the arm's share x 0.7; adding any row never raises the room left; an unknown or `started` row never counts below its caps; ledger row order never changes the result; never allows a run once the total reaches `TOTAL_AUD` |

Acceptance: `bash tests/spend_test.sh` and `bash tests/benchmark_bookkeeping_test.sh` both pass.
