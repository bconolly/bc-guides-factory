# Intent: show weakened tests apart from protected files (FEAT-check-split)

Status: approved by the owner on 29/12/2026.

## Problem

The `check` job goes red for three different reasons: a protected file changed, a test was deleted, shortened or skipped, or a link points outside the repository. The first is normal in this repo. On 29/12/2026 `check` was red on all six open pull requests (#247 and #251 to #255). On four of them only protected files were the cause. On #251 and #252 a test was also deleted or shortened. All six looked the same on GitHub, so the owner has to open the log to tell them apart.

## What the owner asked for

- 29/12/2026: "Yes please", to the offer to plan a split of `check` into one check for protected files and one for weakened tests, so that the second is red only when tests need a look.

## Goal

The owner can tell from the list of checks, without opening a log, whether `check` is red only because protected files changed.

## Not in this feature

- Changing what counts as a protected file or a weakened test.
- Changing the branch rules, or who can bypass them.
- The unattended runner's own checks.
