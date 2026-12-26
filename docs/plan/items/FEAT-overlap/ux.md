# UX: overlap warning

Item: `FEAT-overlap`. Text in the session only. No screen, so no mockup. The acceptance criteria are in `plan.md`.

## The result

Shown before the approval question, before each slice and at the close:

```
OVERLAP: FEAT-b (approved, last commit 24/12/2026)
  same file: src/pay.rs (planned here, changed there)
  possible: src/ui/ (planned here), src/ui/menu.rs (planned there)
UNREADABLE: FEAT-c T3 (Files)
NOTE: new or shortened name: SKILL.md (FEAT-c T4)
NOT SEEN: uncommitted or unpushed work, forks, branches no marker names, new top-level names without an extension
OVERLAP CHECK: 1 item overlaps, 1 cell unreadable
```

With nothing to show, only the `NOT SEEN` line and `OVERLAP CHECK: none found` appear, and there is no card.

An unreadable cell alone gets no card. The agent names it and says the check may have missed something.

## The card

One for each overlapping item, always apart from the approval question:

```
FEAT-overlap and FEAT-b change the same files
Files:    src/pay.rs (same file), src/ui/ (possible)
Rule:     two features take turns
Wait:     <what waiting does at this point>
Go ahead: both change these files, and the later one to merge may have conflicts to fix
Answer:   wait / go ahead
```

The rule line is one of:
- two features take turns
- a bug fix may run beside a feature, and the bug fix merges first
- two bug fixes take turns, or are combined before either is built

The agent takes an id starting `BUG-` as a bug fix. If that is wrong, the owner says so and the rule line changes.

## Wait and go ahead

| When | Wait | Go ahead |
|---|---|---|
| Before approval | the plan stays unapproved, so code edits stay refused | the approval question follows |
| Before a slice | the approval marker is deleted, so code edits are refused. The owner approves again when the wait ends | the slice starts |
| At the close | the close stops. The approval stays | the close goes on |

Waiting before a slice depends on the owner's yes to point 2 under "Differs from the draft" in `plan.md`.

Each answer is recorded with the owner's words. Building does not ask again about an item with a `go ahead`. The close shows every overlap again.

When a wait ends, the agent asks the owner to run `git merge --no-edit refs/remotes/origin/main` in their own terminal in this folder, because the agent may not merge.

## When something fails

- Fetch failed: "Other branches may be out of date." The check goes on with what this clone has.
- Could not run: `OVERLAP CHECK: could not run: <reason>`. The agent says overlaps were not checked, never that there are none, and asks "Go ahead without the check, or stop?"

## After approval

The agent offers to commit the item's plan folder, then says: "Push this branch so other sessions can see the plan."
