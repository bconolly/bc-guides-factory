# Intent: warn when two open items change the same code

Item: `FEAT-overlap`. Source: `docs/plan/overlap-proposal.md`, written 25/12/2026.

## The user and who else is affected

The owner, and any installed project that uses `docs/plan/items/`.

## The problem

Nothing compares one item's files with another's. The owner finds out at the close, after the code is written, when the two branches conflict.

## Must-haves

Before code is written, tell the owner that an item will change files another open item also changes. The owner then waits or goes ahead. It is a warning: it never blocks an edit or a merge.

The rule the owner agreed on 25/12/2026:

| Items that change the same files | Rule |
|---|---|
| Any two agents | never on one branch |
| Two features | take turns |
| A bug fix and a feature | may run side by side, and the bug fix merges first |
| Two bug fixes | take turns, or are combined |

## Out of scope

- Blocking an edit or a merge, any change to the gate, a CI check, and locking files.
- Finding clashes in meaning, where two items break each other through different files.
- Resolving conflicts.
- Projects with a single plan.

## The platform

Bash, awk and git, in the installed template. Skills run the check. No hook does.

## How success is measured

One real run with two overlapping items, recorded in `docs/evals.md` with how many warnings were useful (AC-11).

## Decisions

The main session reports the owner's approval on 25/12/2026, `msg: "Yes, plan, build and merge (Recommended)"`, for all seven recommendations and for building T1 to T3. T4, the real run, waits for the owner. Two changes to the draft also wait for the owner's yes: see "Differs from the draft" in `plan.md`.

- D-1: check at approval, before each slice and at the close.
- D-2: any item a branch picks counts, approved or not, until it is on `main`.
- D-3: after approval, offer to commit the item's folder and remind the owner to push.
- D-4: show files that nearly every item changes. No ignore list until T4 gives numbers.
- D-5: "wait" leaves the plan unapproved, so the gate stays shut.
- D-6: two bug fixes take turns for now. Combine only before either is built, by dropping one item and widening the other's single row on a new approval.
- D-7: build straight after P2 and before `FEAT-proof`.
