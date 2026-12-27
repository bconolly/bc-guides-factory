# UX: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026. No screens.

## In the plan the owner approves

One line under `## Slices and tasks` for each slice reviewed once. A slice with no line is reviewed per task.

    Review: S60 once per slice, no task touches a sensitive area

## In the terminal

    $ bash .claude/skills/build-slice/review-scope.sh <base>
    slice

    $ bash .claude/skills/build-slice/review-scope.sh <base>
    task: .github/workflows/test.yml

## What the owner is told

When a slice marked for one review turns out to touch a sensitive area:

    S60 was planned for one review, but T2 changed .github/workflows/test.yml.
    Both reviewers are checking everything built so far, and the rest of the slice is reviewed per task.

## Acceptance criteria

AC-1 to AC-9 are in `plan.md`.
