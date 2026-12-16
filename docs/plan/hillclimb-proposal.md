# Proposed developer hill-climb (draft, 16/12/2026)

Status: proposal only. No code is written until BC approves it.

Source for the method: the `hillclimb` guide in the claude-api skill (`shared/evals/eval-hillclimb.md`). The guide assumes a Messages API app with its own runner. Our agents run inside Claude Code, so only the method carries over (baseline, train and test sets, one change per round, saved state, stop at a plateau). The runner is our own `capabilities/benchmark/replay.sh`. Scoring and run counts reuse `docs/plan/eval-set-proposal.md` sections 3 to 5 and are not repeated here. Anything marked **Decision** is mine.

## BC's answers (16/12/2026)

1. Developer first. `code-reviewer` waits for real Reviewer misses rows, because the eval-set decision of 15/12/2026 allows no seeded defects.
2. Claude commits each variant on a branch, and BC approves the winner before it merges. This relaxes the `eval-set` rule that the owner edits agents by hand, for `template/.claude/agents/developer.md` only.
3. More tasks are mined from the factory's git history. BC approves each row.
4. Budget: approve one baseline pass only. The budget for the rounds is decided from the baseline's measured cost.

## What is tuned and what is fixed

| Will change | Will not touch |
|---|---|
| `template/.claude/agents/developer.md` | `CHECK` lines, fixtures, grading in `replay.sh`, `capabilities/_lib/` |
| `template/.claude/skills/tdd/SKILL.md` (preloaded into the developer) | `code-reviewer`, `security-reviewer`, `judge`, `build-slice` (they run in every replay, so changing them would confound the result) |
| One `docs/harness-changes.md` row per variant (required by `tests/harness_guard_test.sh`) | Root `.claude/` (protected by the plan gate), `limits.env` |

The plan gate does not cover `template/.claude/`, so variant commits are allowed.

## Goal and guardrails

- Headline: the share of runs whose `CHECK` passes, on the test tasks.
- Guardrails (must not get worse beyond the baseline spread): `build_cost_usd`, `wall_secs`, `rounds` (review turns), from `measures.tsv`.
- Stop when any of these holds: three rounds in a row with no change larger than the baseline spread, a guardrail gets worse, or the approved budget is spent. **Decision:** three rounds, as the guide recommends.

## Tasks (each under 400 lines, test first)

| Id | Task | Properties |
|---|---|---|
| H1 | `mine-tasks.sh`: list candidate commits whose diff adds or changes tests, touches no `TASK_GUARD_PATHS`, and has a one-line check. Prints candidates only. BC approves each, then the fixture is written and `replay.sh --qualify` must pass (no model call) | Candidate filter: never returns a commit that touches a guard path; output order does not change the set |
| H2 | `split.sh`: a fixed train, validation and test split, decided by a hash of the task id. Below 20 tasks there is no holdout, and the report says the set is too small (eval-set-proposal section 5) | Sets are disjoint and cover every task; adding a task never moves an existing one |
| H3 | `hillclimb-state.sh`: writes `_state.json` and `vN/` (change, ref, per-run rows) in the layout `build-report-lite.mjs` reads. The headline is recomputed from the per-run rows, never taken from a summary field | Recomputing gives the same result whatever the row order; a missing cost counts at the cap (as in `replay.sh`) |
| H4 | `HILLCLIMB.md` guide: the round loop. Read failures from train runs only, make one change per round, commit it on `hillclimb/<date>` with its harness-changes row, replay at that ref, record it, and never merge. The test score is the headline | n/a: prose |
| H5 | Baseline (spends money, needs BC's go-ahead on the run count): the Baseline harness ref, every qualified task, 2 passes. Report the cost per run and the spread, then stop for BC's budget decision | n/a: a run, not code |

## Limits

- None of this has run. ET-1 to ET-3 have never been replayed, so their cost per run is unknown.
- Mining depends on old factory commits having a single check that fails at base and passes at head. How many qualify is unknown until H1 runs.
- With few tasks, a gain may never rise above the spread. If so, the report says "no detectable change" and does not report a gain.
- Replay runs the whole autonomous loop, so the reviewers' behaviour still affects the developer's score even though their prompts stay fixed.
