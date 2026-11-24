---
name: build-slice
description: Build one slice of the approved plan task by task. Runs the developer, then both reviewers, owns the three-turn cap, and records progress.
---
# Build a slice

## Purpose
This skill runs the build loop and owns the review turn count, because a subagent call starts fresh and cannot count turns. Run it in the main session.

## Steps
1. Check that `docs/plan/APPROVED` exists. Stop and say so if it does not. If a row is left `building` and the developer's report for it is not in this session, call `developer` again with the task id and the same base ref, wait for its report, then set the row to `built`.
2. For each task of the slice in `docs/plan/plan.md`, in order:
   - Record the base ref (`git rev-parse HEAD`) and keep it for every turn of this task. Add the row `| <task id> | building | 0 | |` to `docs/plan/progress.md`, then call `developer` with the task id.
   - Wait for the developer's report. If the call runs in the background, end your turn and carry on when its result arrives. Do not call the reviewers and do not mark the row `built` before the developer has finished. Then set the row to `built`.
   - Call `code-reviewer` and `security-reviewer` in the same message with the task id, the base ref and turn 1.
   - Set the row to `reviewed`, with the turn and both verdicts: `| <task id> | reviewed | 1 | code: CHANGES, sec: PASS |`.
   - Minor findings that are not fixed go in `docs/plan/deferred.md`, one row each. The `progress.md` cell holds only the verdicts and the count deferred.
   - If both ended with `VERDICT: PASS`, set the row to `done`.
   - If either ended with `VERDICT: CHANGES` and the turn is below 3, set the row to `building`, call `developer` with the findings, and wait for its report as above, then set the row to `built`. The `building` row keeps the turn number of the review it follows. Then call the reviewers again with the next turn number and the earlier findings, and set the row to `reviewed` again.
   - A task with `VERDICT: CHANGES` becomes `done` only when the verdict turns to `PASS`, or when the owner says in the conversation which finding ids they accept. Record it as `owner accepted <ids>, <dd/mm/yyyy>`. The main session never accepts on the owner's behalf.
   - When a task reaches `done`, commit `docs/plan/progress.md` and `docs/plan/deferred.md` with the message `docs: progress <task id>`.
   - The Stop hook blocks while any row is `built`, so a row is `built` only after a developer call has returned and before its review. While the developer is still running the row is `building`, which the hook ignores.
3. After turn 3 with a `VERDICT: CHANGES`, leave the row `reviewed` and stop. Tell the owner what is still open and what will be tightened, and wait. Never start a turn 4 without an owner message.
4. When every task is done, check that no row is `building` or `built` (if one is, finish its loop first), then call `developer` to run all tests.
5. Show the owner the open rows of `docs/plan/deferred.md` before the judge runs. Call `judge` with the slice id if the owner wants it. Append its `EVALS ROW` line to `docs/evals.md`.
6. If the judge ends with `VERDICT: FAIL`, list each criterion that is not met and ask the owner to choose fix now or accept. Fix now: the developer gets each criterion as a finding and the fix goes through the review loop above. Accept: record `slice <id> | accepted with open criteria: <AC ids> | <dd/mm/yyyy>` in `docs/plan/progress.md`, never accept without an owner message.

## Output file
`docs/plan/progress.md`, and a row in `docs/evals.md` when the judge runs.

## Done when
Every task row is `done`, all tests pass, and the judge ended with `VERDICT: PASS`, or the owner has recorded an acceptance, or has said to skip the judge.
