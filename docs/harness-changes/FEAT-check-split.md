# Harness changes: FEAT-check-split

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | CS1 | FEAT-check-split-T1 | template/.github/scripts/check.sh | changed | Adds `--skip protected-untouched`, the only value accepted. Without it all three checks run as before, and the check to leave out is passed as an argument, so no environment variable can leave one out. | AC-1, AC-3, AC-4 |
| 29/12 | CS1 | FEAT-check-split-T1 | template/.github/workflows/check.yml | changed | Runs the job twice with a matrix and `fail-fast` off: `check` with every check, and `tests-and-links` with the option as fixed text. The base branch's script still runs with a read-only token. | AC-1, AC-2, AC-5 |
| 29/12 | CS1 | FEAT-check-split-T1 | .github/workflows/check.yml | changed | Stays byte for byte the template's. | AC-2, AC-5 |
| 29/12 | CS1 | FEAT-check-split-T1 | template/docs/security-checks.md | changed | Explains the two results, that `check` is still the only one of them to require, and that protected files still need reading. | AC-6 |
| 29/12 | CS1 | FEAT-check-split-T1 | tests/pr_check_test.sh | changed | Adds checks for the option and a property that the result with it is the full result without the protected file line. The argument property also generates the option. No check is removed. | AC-2, AC-3 |
| 29/12 | CS1 | FEAT-check-split-T1 | tests/ci_test.sh | changed | The pinned workflow text and the run line rule take the matrix and the option, with new refusals and a run of the `tests-and-links` entry. The workflow run lines are run with the matrix entry's own value. No check is removed. | AC-1, AC-2, AC-5, AC-6 |
| 29/12 | CS1 | FEAT-check-split-T1 | tests/autonomous_check_test.sh | changed | Adds checks that the unattended checker refuses `--skip` and that no environment variable leaves a check out. | AC-4 |
