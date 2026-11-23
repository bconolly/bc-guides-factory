---
name: plan-approval
description: Assemble the plan, check the planning gate, ask the owner to approve, and write the approval marker that unlocks code edits.
---
# Plan approval

## Purpose
No code is written until the owner approves the plan. The marker file `docs/plan/APPROVED` is what the plan gate hook checks.

## Steps
1. Read `docs/plan/intent.md`, `ux.md`, `architecture.md` and `security.md`. Stop and say so if any is missing.
2. Assemble `docs/plan/plan.md` from them: intent, UX and acceptance criteria, architecture, security, cost, CI and deployment, and slices and tasks.
3. Go through the planning gate checklist in `plan.md`. Tick an item only with evidence, and write the evidence beside it. Leave an item unticked if there is none.
4. Show the owner every unticked item, every open STRIDE row, and every cost marked "unknown".
5. Ask the owner for a yes to approve the plan. Wait for the answer.
6. On a yes in the conversation, write `docs/plan/APPROVED` containing two lines: today's date as dd/mm/yyyy, and the output of `git hash-object docs/plan/plan.md`. Then tick "Plan approved" in `plan.md`.
7. Never write the marker without the owner's yes in the conversation. Never write it to get past the gate.
8. If the owner changes the plan after approval, delete the marker and run this skill again.

## Output file
`docs/plan/plan.md` and, only after a yes, `docs/plan/APPROVED`.

## Done when
The owner has said yes in the conversation and the marker is written, or the owner has said no and the open items are listed.
