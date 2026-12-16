# Eval tasks

A fixed list of tasks and what good looks like. Re-run after any change to an agent, skill, hook or factory prompt. Rules are in the `eval-set` skill. Add a row only from a real failure and only when the owner approves it.

## Tasks

| Id | Input | Criteria | Check | Source | Status |
|---|---|---|---|---|---|
| ET-1 | Plan fixture `capabilities/benchmark/replay/ET-1/plan.md`: move the environment allowlist and the `claude -p` call out of `run.sh` into `claude-run.sh`, behaviour unchanged. | `bash tests/autonomous_test.sh` passes: the claude call keeps the same arguments and environment, and no variable outside the allowlist reaches `claude`. | script: `CHECK` in `task.env` | Slice S1 T1.4, base `3fdc35fd0b07d89f998867f6e0fb4cc75e40f0b2`, head `68371d494934ad5d953cf9c6f8a9e3beee0b9cc2` | approved by the owner, 12/12/2026, msg: "Approved" |
| ET-2 | Plan fixture `capabilities/benchmark/replay/ET-2/plan.md`: spend ledger in `spend.sh`, `limits.env`, ledger rows, lock and `replay.sh plan`. | `bash tests/spend_test.sh && bash tests/benchmark_bookkeeping_test.sh` passes (never allows a run past the arm's share times 0.7 or the total; row order never matters; unknown rows count at their caps; the bookkeeping tests are unchanged). | script: `CHECK` in `task.env` | Slice S1 T1.6, base `8c1e99671dc8044b51b0995b3cb4e8a06790219f`, head `1f0ffac204953a8e395abb509b81bb779a1e3f38` | approved by the owner, 12/12/2026, msg: "Approved" |
| ET-3 | Plan fixture `capabilities/benchmark/replay/ET-3/plan.md`: add `replay-summary.sh`, which prints per-task, per-arm median and mean from run folders. | The 8 `summary:` tests and the order-free property in `tests/replay_test.sh` pass (the rest of that file needs the factory's git history, which the grader tree lacks). Each fixture's architecture.md states the interface its check pins. | script: `CHECK` in `task.env` | Slice S1 T1.9, base `da162c434ee3ab0a3d95ed48b943a360d8072eba`, head `bad456357848df0236c74c1344ce4cb10a8b5ff9` | approved by the owner, 12/12/2026, msg: "Approved" |
| ET-4 | Plan fixture `capabilities/benchmark/replay/ET-4/plan.md`: when `replay.sh` is interrupted, stop the whole process tree of the child it started, not only the child. | The interrupt-during-grading tests in `tests/replay_test.sh` pass: the run exits 6 and no process of the run is left, even a grandchild that ignores TERM (the rest of that file needs the factory's git history, which the grader tree lacks). | script: `CHECK` in `task.env` | Mined commit `009968f6f7cbaf3f765f6d489bce1f490c547088`, base `944beb65e135c0e26c2cd1c4b81f77e99ed13f37`, head as the commit | approved by the owner, 16/12/2026, chosen on a card, subject: "Stop the whole process tree of a replay child on interrupt" |
| ET-7 | Plan fixture `capabilities/benchmark/replay/ET-7/plan.md`: in `hillclimb-state.sh`, release the flow lock safely for a directory path with an apostrophe or shell syntax, and recheck state after locking in `init`. | `bash tests/hillclimb_state_test.sh` passes: init, record, best and score `--write` work for odd directory names, no embedded command runs, no lock is left behind. | script: `CHECK` in `task.env` | Mined commit `8f43490f173b771edd9606777dfaa6442017c389`, base `8cfd8d236af62ab49c7b52f9b54466fb8cb21b37`, head as the commit | approved by the owner, 16/12/2026, chosen on a card, subject: "Expand the flow lock path when the exit trap runs; recheck state after locking in init" |

## Runs

| Date | Change | Task | Result | Evidence |
|---|---|---|---|---|
