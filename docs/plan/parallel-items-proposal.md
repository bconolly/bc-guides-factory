# Proposal: parallel features and bugs

Status: draft for owner approval. No code until approved.

## Owner decisions (20/12/2026)
- Parallel means separate sessions or worktrees, each on its own git branch.
- Approval is per item: one plan file and one marker per feature or bug.

## What serialises work today (read from the repo)
1. One `docs/plan/plan.md` and one `docs/plan/APPROVED` marker (line 2 = blob hash of the plan). Any edit to `plan.md` makes `plan-gate.sh` allow only `docs/plan/` until re-approval.
2. `bugfix` step 3 deletes the marker, so a bug freezes every other item.
3. `docs/plan/progress.md` and `deferred.md` are single shared files, so two branches would conflict on every task row.
4. `build-slice` assumes one slice at a time (walking skeleton check, "next `FIX-<n>`" numbering across the one plan).

## Proposed shape
- Items live in `docs/plan/items/<item-id>/` with their own `plan.md`, `APPROVED`, `progress.md` and `deferred.md`. `<item-id>` matches `^[A-Za-z0-9._-]+$`.
- Shared files stay in `docs/plan/`: intent, architecture, security, learnings. Changing them is a separate approval that applies to all items.
- The plan gate resolves the item from the current git branch (one item per branch or worktree) and checks only that item's marker. An edit to item A's plan never blocks item B.
- `bugfix` deletes and rewrites only its own item's marker.
- Item ids come from a per-item prefix (for example `FEAT-<slug>`, `BUG-<n>`) so branches do not collide on numbering. Task ids are scoped by item.
- Merge: item folders are disjoint, so branches merge without touching each other's plan files.

## Open questions
- How is the item chosen: branch name convention (`item/<id>`), or an explicit file in the worktree? Recommend branch name.
- Do existing single-plan projects migrate to `items/legacy/`, or keep working unchanged? Recommend keep working unchanged when no `items/` folder exists.

## Constraint
The gate refuses edits to `.claude/` (hooks, skills, agents, settings), and `template/.claude/` mirrors it. Those changes must be made by you by hand, or listed so you can apply them. Everything else (tests, `docs/`, `template/docs/`, installer) can go through the developer.

## Tasks (outline, sizes to be set after approval)
1. Tests first in `tests/hooks_test.sh`: gate allows/denies by item marker; one item's edit does not affect another.
2. Gate script change (`.claude/hooks/plan-gate.sh` and the template copy), applied by you.
3. Skill changes: `plan-approval`, `bugfix`, `build-slice`, `eval-set` paths, applied by you.
4. Docs: `docs/plan-gate.md`, README, template docs.
5. Installer and `tests/template_test.sh` updates for the new layout.
