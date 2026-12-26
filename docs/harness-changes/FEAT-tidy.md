# Harness changes: FEAT-tidy

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/workflows/check.yml | added | An exact copy of the template's pull request check, so a pull request that changes a plan, an approval marker, another protected file, or weakens a test fails the job `check`. It blocks a merge only once the owner makes that job required. | AC-1 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/scripts/check.sh | added | Runs the template's check.sh, so there is one protected list. | AC-1 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/scripts/check-hidden-unicode.sh | changed | The older copy is replaced by a call to the template's script; no character class is dropped. | AC-2 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/workflows/test.yml | changed | The bash job also runs the hidden character check over this repo. No step removed. | AC-2 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | tests/ci_test.sh | changed | Adds the new step to the pinned bash job and checks for the merge gate (example pull requests), both root wrappers and the hidden character step. No check removed or weakened. | AC-13 |
