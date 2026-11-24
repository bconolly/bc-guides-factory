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
   - Record the base ref (`git rev-parse HEAD`) and keep it for every turn of this task. Add the row `| <task id> | building | 0 | |` to `docs/plan/progress.md`, then call `developer` with the task id.
   - Wait for the developer's report. A call that runs in the background is still running: do not move on, and do not mark the row `built` before the developer has finished. Then set the row to `built`.
   - Call `code-reviewer` and `security-reviewer` in the same message with the task id, the base ref and turn 1.
   - Set the row to `reviewed`, with the turn and both verdicts: `| <task id> | reviewed | 1 | code: CHANGES, sec: PASS |`.
   - If both ended with `VERDICT: PASS`, set the row to `done`.
   - If either ended with `VERDICT: CHANGES` and the turn is below 3, call `developer` with the findings and set the row back to `built`. Then call the reviewers again with the next turn number and the earlier findings, and set the row to `reviewed` again.
   - The Stop hook blocks while any row is `built`, so a row is `built` only after a developer call has returned and before its review. While the developer is still running the row is `building`, which the hook ignores.
3. After turn 3 with a `VERDICT: CHANGES`, leave the row `reviewed` and stop. Tell the owner what is still open and what will be tightened, and wait. Never start a turn 4 without an owner message.
4. When every task is done, call `developer` to run all tests.
5. Call `judge` with the slice id if the owner wants it. Append its `EVALS ROW` line to `docs/evals.md`.

## Output file
`docs/plan/progress.md`, and a row in `docs/evals.md` when the judge runs.

## Done when
Every task row is `done`, all tests pass, and the owner has the judge's score or has said to skip it.
