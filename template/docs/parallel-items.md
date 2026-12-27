# Parallel features and bugs

Several features can be planned and built at the same time, each in its own session or worktree on its own git branch. This guide is the one source for the layout, the branch rule and the gate rules.

## Layout

An item is one feature or one bug. Its folder, `docs/plan/items/<id>/`, holds its own files:

- `plan.md`: the item's plan.
- `APPROVED`: the item's marker. line 1 is the date, line 2 is the git blob hash of that `plan.md`, line 3 is the item id, line 4 is the branch it was approved on.
- `progress.md` and `deferred.md`: the item's own task record and findings, so two branches never edit the same row. `build-slice` and `eval-set` use these.
- `intent.md`, `ux.md`, `architecture.md`, `security.md`: the item's design, describing only what it changes.
- `mockups/`, `decisions/` and, if made, `existing-code.md`.

A new feature's `plan.md` and `security.md` start as skeletons: headings and empty tables, with no old rows or ticks. The command that writes each one refuses a file that is a link, leaves a file with content alone, and stops rather than write an empty one. Like the other commands that write item files, it first runs `check-links.sh`, which also refuses a linked item folder, any linked folder above it or a link anywhere inside it.

`<id>` must match `^[A-Za-z0-9._-]+$`; a leading `-`, `.` and `..` are refused. Make it unique by a prefix such as `FEAT-<slug>` or `BUG-<n>`.

## Shared files

The files in `docs/plan/` describe the app as it is now. Planning a feature reads them and changes none of them. `intent.md`, `architecture.md` and `security.md` are shared and hashed. `ux.md` and `learnings.md` are shared but not hashed. The design tokens in `docs/plan/mockups/armature.css` are shared too.

Changing `intent.md`, `architecture.md` or `security.md` needs the separate approval that applies to every item.

## Branch rule

On a branch named `item/<id>`, the item is `docs/plan/items/<id>/`, and line 4 is not used. On any other branch, such as `claude/...`, the item is the one whose `APPROVED` names that branch on line 4. If two markers name the same branch, neither opens. A branch name with spaces, control characters, non-ASCII characters or `..` is refused.

One item per branch or worktree. Item folders are disjoint, so two item branches merge without touching each other's plan files, and editing or un-approving one item's plan never blocks code edits on another item's branch.

## Root marker

Once `docs/plan/items/` exists, line 2 of `docs/plan/APPROVED` is the hash of the shared files: the output of `git hash-object --no-filters -- docs/plan/intent.md docs/plan/architecture.md docs/plan/security.md`, piped through `git hash-object --stdin`. A change to a shared file therefore blocks code edits on every item until you approve again.

## What the gate allows

With a `docs/plan/items/` folder, a code edit is allowed only when all of these hold: the branch picks one item, that item's marker carries its id on line 3 and the hash of its `plan.md` on line 2, and the root marker matches the shared files. Anything else allows only `docs/plan/`. The gate fails closed: a detached HEAD, git missing, a branch that picks no item, a linked plan folder or a hostile id (`..`, an extra `/`, control characters, non-ASCII) never falls back to the single-plan marker.

## Before a marker names the branch

On a branch that is not `item/<id>`, until the first approval, and again after the marker is deleted to change the plan:

- `intent-interview`, `ux`, `architecture`, `security-plan`, `plan-approval` and `existing-code` use the folder you name, on your own answer in that session. So does `bugfix`, for a bug's folder.
- `build-slice` stops.

A new feature needs a named branch, and a detached HEAD stops every skill. On an `item/<x>` branch with no folder, only `intent-interview` goes on, to create `items/<x>`, except that `bugfix` starts `items/BUG-<n>` on `item/BUG-<n>`.

## Items that change the same files

| Items that change the same files | Rule |
|---|---|
| Any two agents | never on one branch |
| Two features | take turns |
| A bug fix and a feature | may run side by side, and the bug fix merges first |
| Two bug fixes | take turns, or are combined before either is built |

`plan-approval` step 4 holds the check for this and its steps. It warns and never blocks: you choose to wait or go ahead.

## Starting a new feature

Run `intent-interview`.

For the first one on a finished project, the root plan must still match its approval and have no unfinished task. After your yes, the root `plan.md` and `progress.md` move to `docs/plan/archive/root-<yyyymmdd>/`, and the root `deferred.md` stays. You then approve the root marker again, for the shared files. Code edits are refused until the new feature is approved. If the start stops half way, run `intent-interview` again and it goes on.

Two sessions that each start a first feature conflict when merged. So commit the first start (the archive move, `items/` and the root marker) and merge it before you branch for a second feature. It can be merged before that feature is approved or built; code edits are then refused on any branch that picks no approved item.

A later feature moves nothing, and other items' unfinished tasks do not block it.

## Building an item

`build-slice` reads the item's `architecture.md` and `security.md` together with the shared ones. `inquisitor` will not pass an item task unless the item's `security.md` is named to it, or when a named `security.md` is missing, other than a bug item's own.

## Fixing a bug

Run `bugfix`. Each bug is its own item `BUG-<n>`, on `item/BUG-<n>` or on another named branch that no marker names. It makes the bug's folder, refuses an id already used or a folder that is a link, and goes on with a start that stopped half way. A fix that changes behaviour is a feature instead. The `bugfix` skill holds the steps.

An id used on a branch this clone has not fetched cannot be seen, so give parallel sessions different ids.

## Switching branches

The progress check remembers what it last saw for each item in `docs/plan/.progress-seen-<id>`, whichever branch you are on. So after you switch to a branch with an older record of the same item, it can block Claude from stopping: a task was removed, its turn went down or it is no longer done. If the older record is what you expect, delete that file, or tell Claude to. Claude never deletes it without your answer. Never edit rows to get past it. The review check also blocks while the record on this branch has a task marked `built`.

## Closing an item

After its last slice and before its pull request merges, run the `close-feature` skill on the item's branch. It holds the steps. Findings it carries to the root `deferred.md` are not picked up automatically by a later item.

Closing works in a cloud session, even when `main` has moved: `close-feature` brings `main` into the branch with its own script, which needs git 2.38 or later. Taking turns makes conflicts rarer. Close in a session opened on this one repository, because in a cloud thread inside a claude.ai project the settings and plan gate do not load.

Some things still need your own terminal:

- undoing a merge after it is committed;
- an `OWNER TERMINAL` refusal from the script;
- a back-out that keeps failing, or a conflicted file whose name has unusual characters;
- a project whose main branch is not called `main`. You also change the branch name in the command you run.

Until you close it, a finished item's marker still opens code edits on the branch it names. Closed or not, do not reuse that branch name or the item id. A finished item also keeps showing in the overlap check until its close is merged; closing it ends that.

## No `docs/plan/items/` folder

With no `docs/plan/items/` folder a project works as before: one `docs/plan/plan.md`, one marker, no branch rule. The installer never creates the folder, because its presence switches the gate to per-item mode. `intent-interview` creates it with the first new feature.
