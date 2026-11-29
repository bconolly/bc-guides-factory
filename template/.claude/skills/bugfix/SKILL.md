---
name: bugfix
description: Fix a defect in an already built project with a failing regression test first and a one-row plan the owner approves. Both reviewers still run.
---
# Bugfix

## Purpose
This is the one path for fixing a defect in an already built project. It is not a lighter path. The plan gate, the owner's approval, the developer, both reviewers and the three-turn cap all still apply. Use it only when `docs/plan/` already holds an approved plan. For new features, start with `intent-interview`.

## Steps
1. Ask the owner to describe the bug and how to reproduce it. Ask what they expected to happen and what happened instead. Do not guess. If the steps are unclear, ask again.
2. Call `developer` to write the failing regression test first, before any fix, following `tdd`. The test must fail for the right reason, which is the bug the owner described and not a typo, a missing import or a setup error. Show the owner the failing output. If it fails for another reason, go back to the developer.
3. Write a one-row plan for the fix. Add a single task row to `docs/plan/plan.md` with an id such as `FIX-1`, its slice, the files and a size estimate. Its AC says the regression test passes and nothing else breaks, meaning the whole suite still passes.
4. With a Bash command, delete `docs/plan/APPROVED`, because the row changes the plan and the old hash no longer matches. Then ask the owner to approve the row through `plan-approval`. The new `APPROVED` marker and its plan hash are written only after the owner says yes in the conversation. Do not write the marker yourself and do not skip this step.
5. Fix the bug through `build-slice`, for the `FIX-1` row only. The `developer` makes the failing test pass, then `code-reviewer` and `security-reviewer` both review the change. Neither is optional for a small fix. The three-turn cap and every state guard in `build-slice` apply unchanged.
6. When the row is `done`, run the regression test and the full suite. Confirm the regression test is passing after the fix and that nothing else broke.
7. Record the proof: the failing output from step 2 (failing before) and the passing output from step 6 (passing after). Put both in the body of the fix commit and show them to the owner.
8. If the fix needs more than one task row, or changes behaviour the plan does not cover, stop and tell the owner. That is a change to the plan, so use `plan-approval` again and do not stretch this path.

## Output file
A regression test, the fix, one approved row in `docs/plan/plan.md`, and the proof in the fix commit.

## Done when
The owner approved the row, the regression test failed before the change and passes after it, the full suite passes, and both reviewers ended with `VERDICT: PASS` or the owner accepted the open findings in their own message.
