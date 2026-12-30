# Architecture: checks that pass when they should not (FEAT-false-pass)

Status: approved by the owner on 29/12/2026. Checked against `origin/main` at `fc49a676`. Fixes stay in the files that hold each rule today.

## How to run it

n/a

## T1: follow links to protected files

- `check.sh` matches only the path of a changed file, so a file reached through a link is never compared with the protected list.
- For each link committed on the base or the head, a changed path at or below the link's target is also read as the same path below the link. If that second path is protected, the change is reported. Links to links are followed, with a limit so a loop ends.
- Adding, changing or removing a link is reported when the link's own path is protected, or a path below it would be: `.claude` itself is a link name the pattern misses, because the pattern expects `.claude/`.
- `review-scope.sh` already loads `check_protected` from `check.sh`. It uses the same rule for link names, so the rule has one copy. What it reports for links it already follows stays the same.
- Both sides are read from Git, never from the working files, in `check.sh`. Link targets are data: never run, and never followed outside the repository (`no-outside-symlinks` already refuses those in a change).

## T2: no Rust stamp without a test

`verify.sh` stamps an entry when `cargo test` exits 0, which it also does when no test matches the entry's name. Stamp only when the command exits 0 and its own summary reports at least one passed test.

## T3: the closing rule

In `close-feature` step 1, replace "ends with `CHECKS FAIL`": the last result line printed by `check.sh` must be `CHECKS FAIL`, and lines GitHub adds after it do not count. Add: when `tests-unchanged` failed for a reason not tied to a test file the owner accepted by path, stop and show that line. A reason that names no file (such as `assertions-lost`) is tied only when the diff shows that every changed line behind it is in test files the owner accepted; if one is elsewhere, or that cannot be told, stop. The owner chose this on 29/12/2026, because deleting one accepted test prints such reasons too. `FEAT-check-split` (#257) uses the same wording a second time, for its `tests-and-links` job, so T3 is built after #257 merges and corrects both places.

## T4: the review scope check in this repo

`review-scope.sh` loads the protected list and `check.sh` from `.github/scripts` when `check-patterns.sh` is there, else from `template/.github/scripts`. Since #255 this repo has that file at the root too, but its root `check.sh` only starts the template's script, so loading it ends `review-scope.sh` with exit 127 and no answer. This is safe, because anything but `slice` means a review per task, but no slice here can be reviewed once.

Use the folder whose `check.sh` the pull request check really runs. In this repo that is `template/.github/scripts`; in an installed project it is `.github/scripts`. Both files must still equal the base's, and a folder named `template` in an installed project must not be able to replace the project's own list.

## Limits

T3 is a written rule with a wording check, not a control.
