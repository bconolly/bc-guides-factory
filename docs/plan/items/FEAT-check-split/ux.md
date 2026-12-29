# UX: show weakened tests apart from protected files (FEAT-check-split)

Status: approved by the owner on 29/12/2026. No screens.

## In the list of checks on a pull request

| What the pull request does | `check` | `tests-and-links` |
|---|---|---|
| Ordinary change | green | green |
| Changes a protected file only | red | green |
| Deletes, shortens or skips a test | red | red |
| Adds a link outside the repository, or a submodule | red | red |

So red then green means: read the protected files, then bypass. Red and red means: look at the tests or the link first.

## In the log of `tests-and-links`

    PASS tests-unchanged
    PASS no-outside-symlinks
    CHECKS PASS

## Acceptance criteria

AC-1 to AC-7 are in `plan.md`.
