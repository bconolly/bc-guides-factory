---
name: build-slice
description: Build one slice of the approved plan task by task. Runs the developer, then both reviewers, owns the three-turn cap, and records progress.
---
# Build a slice

## Purpose
This skill runs the build loop and owns the review turn count, because a subagent call starts fresh and cannot count turns. Run it in the main session.

## Steps
1. Check that `docs/plan/APPROVED` exists. Stop and say so if it does not.
2. For each task of the slice in `docs/plan/plan.md`, in order:
   - Record the base ref (`git rev-parse HEAD`). Call `developer` with the task id.
   - Add the row `| task | built | 0 | |` to `docs/plan/progress.md`.
   - Call `code-reviewer` and `security-reviewer` in the same message with the task id, the base ref and turn 1.
   - If both end with `VERDICT: PASS`, set the row to `reviewed`, then `done`.
   - If either ends with `VERDICT: CHANGES`, call `developer` with the findings. Then call the reviewers again with the next turn number and the earlier findings.
   - Update the row after every step: `task | status (built, reviewed, done) | turn | verdicts`.
3. After turn 3 with a `VERDICT: CHANGES`, stop. Tell the owner what is still open and what will be tightened, and wait. Never start a turn 4 without an owner message.
4. When every task is done, call `developer` to run all tests.
5. Call `judge` with the slice id if the owner wants it. Append its `EVALS ROW` line to `docs/evals.md`.

## Output file
`docs/plan/progress.md`, and a row in `docs/evals.md` when the judge runs.

## Done when
Every task row is `done`, all tests pass, and the owner has the judge's score or has said to skip it.
