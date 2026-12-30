# UX: work table and task-by-task turns (FEAT-work-table)

Status: approved by the owner, 30/12/2026. Text only, no screens.

## The work table

Asked for in words ("show the work table") or with `bash .claude/skills/plan-approval/check-overlap.sh --table`. The layout below uses the real records of 30/12/2026, shortened. `FEAT-red-checks` shows how a task wait would look; its real answer was `go ahead`.

    OPEN
    Item                  Approved  Done  Next                      Waits for          Last commit
    FEAT-close            yes       5/5   close it                  -                  30/12/2026
    FEAT-easy-install     yes       3/7   S48-T1                    -                  27/12/2026
    FEAT-one-approval     yes       0/3   FEAT-one-approval-T1      -                  30/12/2026
    FEAT-red-checks       yes       0/2   FEAT-red-checks-T1        FEAT-tidy (T2)     30/12/2026
    NOT STARTED: FEAT-deferred, FEAT-gateway, FEAT-headers, FEAT-installer, FEAT-rag
    LANDED: 21 items on main
    NOT SEEN: uncommitted or unpushed work, forks, branches no marker names

How it covers the five tables in the post: assign is Item, subtasks is Done and Next, notes is Waits for, landed is the last line. Announce is left out: orders come from the owner in each session.

## One card for all overlaps

| Today | After |
|---|---|
| One card for each overlapping item | One card for all of them |
| `wait` stops the whole feature | `wait for tasks` stops only the tasks that share files, and those after them |

    FEAT-red-checks shares files with 2 open items
    FEAT-tidy: T2 (tests/template_test.sh)
    FEAT-close: T2 (close-feature/SKILL.md, tests/template_test.sh)
    Free to build now: T1
    Answer: build T1 now, T2 waits (recommended) / go ahead with all / wait with all

The owner can answer differently for one item in words. If no task is free, the first choice is left out.

## The record

One line for each item in `progress.md`, as today, with one new form:

    overlap FEAT-tidy wait for FEAT-red-checks-T2, 30/12/2026: "Build T1 now"

## When a waiting task comes up

    WAITS: FEAT-red-checks-T2 for FEAT-tidy, which is not in this branch yet

The build stops there, keeps the approval, and tells the owner what it waits for.

## Acceptance criteria

AC-1 to AC-10 are in `plan.md`.
