# UX: five workflow rules (FEAT-workflow-rules)

Status: approved by the owner on 27/12/2026. No screens. These are examples of what the owner is told; the exact words may differ.

## Closing while tests are not finished

    I can't close FEAT-x yet. On commit 1a2b3c4, "bash (2)" is still running on GitHub.
    Nothing was moved or archived.

## Closing when only the protected files check failed

    On commit 1a2b3c4 every GitHub check passed except "check", which failed only
    because this pull request changes protected files:
    .claude/skills/bugfix/SKILL.md, docs/plan/items/FEAT-x/plan.md
    That needs your review when you merge. I'll go on with closing.

## Closing in a project with no GitHub tests

    This project has no GitHub tests, so nothing on GitHub has checked this commit. I'll go on with closing.

## A bug that may already be known

    This may be known already: FEAT-tidy-T3 in docs/plan/items/FEAT-tidy/plan.md names the same file.
    Plan a new fix, or leave it to that task?

## Acceptance criteria

AC-1 to AC-6 are in `plan.md`.
