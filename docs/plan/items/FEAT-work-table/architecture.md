# Architecture: work table and task-by-task turns (FEAT-work-table)

Status: approved by the owner, 30/12/2026. Checked against main at `c2b5ee77`.

## How to run it

n/a

## Design

The one command stays `plan-approval/check-overlap.sh`, because it already reads every branch, picks the item, checks the marker and refuses links and odd names. It stays read-only and offline: the skills run `git fetch` first, as today.

No shipped file may be over 400 lines, or an install or upgrade makes a commit over the size limit. So the script loads two parts from its own folder, as it already loads `item-dir.sh` and `plan-slices.sh`: `overlap-compare.sh` (comparing and showing the result, moved unchanged) and `overlap-table.sh` (`--table` and `--ready`). Neither runs anything by itself, and a missing or broken part ends the check with exit 2.

- **`check-overlap.sh <id>`** (as today) also names tasks. Each entry already carries its task id inside the script; the result now prints it: `same file: <path> (planned here by T2, planned there by T1)`. Two summary lines follow: the tasks here that share files, and the tasks that are free.
- **`check-overlap.sh --table`** lists the open items. It runs from any branch, `main` included, and needs no item. Task ids come from `plan_files`, done states from the task rows of `progress.md`. The newest branch tip wins when an item is on several. An item closed on its branch but not yet on `main` shows `merge it`. An item on `main` with a `progress.md` and no marker is open, with Approved `no`. `LANDED` counts the archive folders on `main`, without `root-*`. A wait that has ended is not shown.
- **`check-overlap.sh --ready <id> <task>`** reads the item's own `plan.md` and `progress.md` on disk. The latest `overlap` line for each other item counts. It prints `READY`, or `WAITS` with the reason, and exits 0, 1, or 2 when it cannot tell. The build stops on 1 and 2.

## Rules

- A free task shares no file with the other item and comes before the first waiting task in the plan's order. Later tasks may build on earlier ones, so they wait too.
- A `possible` match (a folder) counts as sharing.
- A task with an unreadable Files cell is never free.
- A file this branch has already changed belongs to no waiting task. It is shown, and the choice for it is `go ahead` or `wait with all`, as today.
- A wait ends when `docs/plan/archive/<other id>/` is in this branch's `HEAD`: the other item is closed, merged and brought in with `merge-main.sh`. An abandoned item never lands, so the owner answers `go ahead`.
- `wait` for the whole item still deletes the marker. `wait for` keeps it, because the free tasks need the gate open.

## Skills

- `plan-approval` step 4: one card, the new record form. Step 2: the `magos` puts tasks that share files with another open item last where the design allows.
- `build-slice` step 1: ask again only when an item or a task has no answer yet. Step 2: run `--ready` before each task.
- `close-feature` step 1: one card, as in step 4. Its two choices stay.
- `docs/parallel-items.md`: "take turns" becomes "take turns, task by task", and one short section on the table.

## What is given up

- The plan gate does not know about a task wait. A whole wait shuts the gate; a task wait is held by `build-slice` and `--ready`. An agent that skips the skill could edit a waiting file.
- Two features can now be half built side by side more often. The second to merge still brings `main` in and fixes conflicts as today.

## Other work on the same files

- `check-overlap.sh` and `tests/overlap_test.sh`: see the overlap answers in `progress.md`.
- #264 (`FEAT-one-approval`) rewrites parts of the same three places: `plan-approval`, `build-slice` and `docs/parallel-items.md`. So T4, the only task that touches them, is last and waits for it.

## Changes to the shared files at close

`ux.md`: the overlap question. `architecture.md`: the overlap check. `security.md`: the rows in `security.md` here.
