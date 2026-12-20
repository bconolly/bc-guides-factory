# Architecture: state machines

## Parts
- `docs/machines/<name>.json`: one table per machine (states, events, guards, terminal states). The single source of truth.
- Engine: a small Python module over stdlib `sqlite3`, behind a thin `fsm.sh` wrapper so Bash hooks can call it. `transition <machine> <id> <event>` validates against the table and commits state plus a history row in one transaction.
- Export: JSONL of the history, committed. Replaying it rebuilds the database.
- Views: `progress.md` and a compact state file are generated from the store (the guard test keeps reading task rows).
- Linter: unreachable states, dead ends, non-determinism, unknown events.
- Diagrams: Mermaid generated from the tables; CI compares against the committed copy.

## Machines
- `task`: planned, building, in-review, fix, done, blocked-on-owner (after review turn 3).
- `plan-approval`: draft, approved, stale (plan.md hash changes).
- `slice`: building, judged-pass, judged-fail.
- `run` (later): resume point for unattended runs.

## Slices
- P1 Parallel items (before S1): per-item plan folders and markers under `docs/plan/items/<id>/`, gate resolves the item from branch `item/<id>`, skills use the item's paths. S1 then writes `progress.md` for the current item. Detail: `parallel-items-proposal.md`.
- S1 Task lifecycle: engine, task table, linter, property tests, progress.md view, one-off migration of existing rows.
- S2 Approval and slice machines, hooks moved onto the engine.
- S3 Diagram generation and CI drift check.
- S4 Template skill and `tdd` update.
- S5 `eval-set` re-run.

## How to run it

n/a

## Where the proof lands

The engine is a command-line library with no app, so there is no boot command and no screenshot. Proof for each task lands in the test output named in the Proof column of `docs/plan/plan.md` (mainly `bash tests/fsm_test.sh`, `bash tests/hooks_test.sh` and `bash tests/harness_guard_test.sh`), and for a slice in `bash tests/run-all.sh`. S2 tasks and reasoning: `docs/plan/plan.md` and `docs/plan/s2-draft.md`.

## Open items
- Read `progress-check.sh`, `review-check.sh` and `tests/hillclimb_state_test.sh` before fixing S1 tasks.
- Check whether `hypothesis` is acceptable for Python property tests (dependency rule). Not checked.
- Security: hooks are fail-closed; security-plan STRIDE rows still to settle (database file tampering, wrapper injection via event names, hook fails open if Python is missing).
