# Harness changes: FEAT-tidy

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/workflows/check.yml | added | An exact copy of the template's pull request check, so a pull request that changes a plan, an approval marker, another protected file, or weakens a test fails the job `check`. It blocks a merge only once the owner makes that job required. | AC-1 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/scripts/check.sh | added | Runs the template's check.sh, so there is one protected list. | AC-1 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/scripts/check-hidden-unicode.sh | changed | The older copy is replaced by a call to the template's script; no character class is dropped. | AC-2 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | .github/workflows/test.yml | changed | The bash job also runs the hidden character check over this repo. No step removed. | AC-2 |
| 26/12 | FEAT-tidy | FEAT-tidy-T1 | tests/ci_test.sh | changed | Adds the new step to the pinned bash job and checks for the merge gate (example pull requests), both root wrappers and the hidden character step. No check removed or weakened. | AC-13 |
| 26/12 | FEAT-tidy | FEAT-tidy-T2 | capabilities/autonomous/run.sh | changed | Refuses (exit 2), before claude starts or anything is created in the project, when `docs/plan/items` exists in any form, because unattended runs know only the single plan. It asks the template's item-dir.sh and also refuses when that gives no clear answer. Every earlier refusal stays. | AC-3 |
| 26/12 | FEAT-tidy | FEAT-tidy-T2 | capabilities/autonomous/settings.unattended.json | changed | Adds Edit denies for every item's `plan.md` and `APPROVED`. No rule removed; the sandbox lists are unchanged. | AC-3 |
| 26/12 | FEAT-tidy | FEAT-tidy-T2 | capabilities/autonomous/README.md | changed | States that unattended runs work only with a single plan, and that the item denies cover Claude's edit tools, not a shell command in the sandbox. | AC-3 |
| 26/12 | FEAT-tidy | FEAT-tidy-T2 | tests/autonomous_settings_test.sh | changed | Adds checks for the item denies, for no item path in denyWrite and for the README wording. No check removed or weakened. | AC-13 |
| 27/12 | FEAT-tidy | FEAT-tidy-T9 | tests/ci_test.sh | changed | Adds checks that the workflow file and event in the guide's policy steps match check.yml, and fail when either changes. The trigger check moves its event reading into `on_events`, shared with them; it still needs `pull_request_target` alone. No check removed or weakened. | AC-15 |
