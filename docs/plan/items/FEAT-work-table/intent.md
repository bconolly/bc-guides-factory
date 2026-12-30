# Intent: work table and task-by-task turns (FEAT-work-table)

Status: approved by the owner, 30/12/2026. Direction chosen by the owner on 30/12/2026.

## Problem

Several features run at once, each on its own branch.

- Nothing shows them together. Who is building what, what is next and who waits for whom sits in `plan.md`, `progress.md` and `APPROVED` files on separate branches.
- The unit of waiting is the whole feature. If one task shares a file with another feature, every task waits.
- The owner gets one question for each overlapping feature, again at each slice and at close.

Seen on 30/12/2026:

- `FEAT-red-checks-T1` planned no file that #261 changed, but the notes said to build the feature after #261. Only T2 shared files.
- The records of the open features on `main`, #247, #264, #265 and #266 hold 32 overlap answers: 27 `go ahead` and 5 `wait`. Three of the 5 later became `go ahead`.

## What the owner asked for

- 30/12/2026: "The table setup appeals in terms of managing parallel work (no necessary to use Postgres)", about a run where 1,000 agents shared five database tables.
- 30/12/2026, by card, "Plan a shared work table and task-by-task turns for Armature?": "Plan both".

## Goal

One command shows all open work. A feature waits only for the tasks that share files, and the owner answers once for all overlaps.

## Not in this feature

- A database, a server or a file that sessions write to together. The branches already hold the facts, and cloud sessions do not share a disk.
- Agents claiming tasks from a queue. Each feature has one branch and one session, so nobody competes for a task.
- Merging a feature one task at a time. Work still reaches `main` when the whole feature merges.
- The roadmap board, and any hook, gate or settings change.
- Reordering tasks automatically. The plan's order stands.
