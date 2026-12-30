# UX: one approval per feature (FEAT-one-approval)

Status: approved by the owner on 30/12/2026. No screens.

## What the owner is asked

| Moment | Today | After |
|---|---|---|
| Start of the first feature | Approve the root marker | Nothing extra. The old marker is deleted with the move the owner already agrees to |
| Start of a feature | Approve the plan, and the shared files if they are stale | Approve the plan |
| `main` brought in, no conflict in the design files | Approve the shared files again | Nothing |
| `main` brought in, a design file conflicts | Approve the shared files again | Say yes to the joined design files, once |
| Close | Say yes to the shared design changes | The same |

## The record of the yes

One line below the table in the feature's `progress.md`:

    design accepted, 30/12/2026: "Yes, close it"

If it is missing, the close check says:

    CLOSE: docs/plan/archive/<id>/progress.md has no design accepted line: ask the owner about the shared design changes

## Acceptance criteria

AC-1 to AC-9 are in `plan.md`.
