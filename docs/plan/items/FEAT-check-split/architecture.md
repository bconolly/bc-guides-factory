# Architecture: show weakened tests apart from protected files (FEAT-check-split)

Status: approved by the owner on 29/12/2026. Checked against main at `86ebb05`.

## How to run it

n/a

## Design

- `check` keeps its name and everything it checks. It stays the one required check.
- `check.yml` runs its one job twice with a matrix: `check` with every check, and `tests-and-links` without the protected file check. The job id stays `check`, each run takes its name from the matrix, and `fail-fast` is off so that one red run does not cancel the other.
- `check.sh` gets one new option, `--skip protected-untouched`. Any other value is a usage error (exit 2). Without it, the script behaves as today.
- The workflow still runs the base branch's copy of the script, so a pull request cannot switch a check off for itself.
- The unattended runner's `check.sh` does not accept the option.
- `close-feature` lets `check` be red when the owner accepted each weakened test by path. The same exception now covers `tests-and-links`, for `tests-unchanged` only.

## Why `check` is not cut down

The first idea was to move the test check out of `check`. Projects that already use Armature require only `check`, so after their next upgrade a deleted test would no longer block a merge until someone also required the new check. Adding a second result gives the same signal with no such gap and no settings to change. The cost is that a deleted test shows as two red results, not one.

## Why a matrix and not a second job

A second job would copy the steps that check out the base and fetch the pull request with a token. The matrix keeps one copy.

## Limits

- The new result shows only on pull requests opened or pushed to after this merges, because GitHub runs the base branch's workflow. The pull request that adds it does not show it.
- Whether GitHub shows the two names as planned can only be confirmed on the first pull request after the merge. If `check` went missing there, that pull request would wait on a required check, and the owner's bypass still works.

## Other work on the same files

#251 (`FEAT-yagni`) also changes `tests/ci_test.sh`, in other parts of the file. `FEAT-false-pass` (planned, not started) changes `check.sh` and `tests/pr_check_test.sh` to follow links to protected files; it changes how that check decides, and this only adds a way to leave it out. It also rewrites the same `close-feature` paragraph (its T3), so the second to merge joins the two wordings. `FEAT-tidy` names the same files, but its tasks on them are done. Whichever merges second takes in the other's changes.
