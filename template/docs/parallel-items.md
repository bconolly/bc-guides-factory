# Parallel features and bugs

Several features or bugs can be planned and built at the same time, each in its own session or worktree on its own git branch. This guide is the one source for the layout, the branch rule and the gate rules.

Planned, not yet active: the plan gate does not read `docs/plan/items/` until the gate change (task P1-T2) is applied by the owner. Until then the gate works as before, with one plan and one marker.

## Layout

An item is one feature or one bug. Create its folder with its own files:

- `docs/plan/items/<id>/plan.md`: the item's plan.
- `docs/plan/items/<id>/APPROVED`: the item's marker. line 1 is the date, line 2 is the git blob hash of that `plan.md`, line 3 is the item id on its own line.
- `docs/plan/items/<id>/progress.md` and `deferred.md`: the item's own task record and findings, so two branches never edit the same row.

`<id>` must match `^[A-Za-z0-9._-]+$`, and `.` and `..` are refused. Make it unique by a prefix such as `FEAT-<slug>` or `BUG-<n>`.

Shared files stay in `docs/plan/`: `intent.md`, `architecture.md`, `security.md` and `learnings.md`. `learnings.md` is shared but is not hashed. Changing `intent.md`, `architecture.md` or `security.md` needs the separate approval that applies to every item.

## Branch rule

The gate picks the item from the git branch: `item/<id>` means `docs/plan/items/<id>/`. One item per branch or worktree. Item folders are disjoint, so two item branches merge without touching each other's plan files, and editing or un-approving one item's plan never blocks code edits on another item's branch.

## Root marker

Once `docs/plan/items/` exists, line 2 of `docs/plan/APPROVED` is the hash of the shared files: the output of `git hash-object docs/plan/intent.md docs/plan/architecture.md docs/plan/security.md`, piped through `git hash-object --stdin`. A change to a shared file therefore blocks code edits on every item until you approve again.

## What the gate allows

With a `docs/plan/items/` folder, a code edit is allowed only when all of these hold: the branch is `item/<id>` with a valid id, the item's marker carries that same id on line 3 (on its own line) and the hash of the item's `plan.md` on line 2, and the root marker matches the shared files. Anything else allows only `docs/plan/`. The gate fails closed: a detached HEAD, git missing, a worktree with no branch, another branch name or a hostile id (`..`, an extra `/`, control characters, non-ASCII) never falls back to the single-plan marker.

## No `docs/plan/items/` folder

With no `docs/plan/items/` folder a project works as before: one `docs/plan/plan.md`, one marker, no branch rule. The installer never creates the folder, because its presence switches the gate to per-item mode. Create it with the first item.
