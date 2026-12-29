# Harness changes: FEAT-false-pass

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | FP1 | FEAT-false-pass-T1 | template/.github/scripts/check.sh | changed | A change behind a link that stands in for a protected file or folder now fails protected-untouched, and so does adding, changing or removing such a link. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | template/.claude/skills/build-slice/review-scope.sh | changed | Follows links with the same walk and rule as check.sh, so a change behind a protected link asks for a per-task review, and only for what check.sh reports. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | tests/pr_check_test.sh | changed | Adds cases and a property test for changes behind links. No check is removed. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | tests/hooks_test.sh | changed | Adds review-scope cases for links. No check is removed. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T4 | template/.claude/skills/build-slice/review-scope.sh | changed | Loads the template's files when the project's check.sh, equal to the base's, only starts them, as the pull request check does. A check.sh that execs or exits would end the script with its own exit code, so it is tried in a subshell first and answers task. | AC-4 |
| 29/12 | FP1 | FEAT-false-pass-T4 | tests/hooks_test.sh | changed | Adds cases for this repository's layout, an installed layout with a template folder, and an unloadable check.sh. No check is removed. | AC-4 |
| 29/12 | FP1 | FEAT-false-pass-merge1 | tests/pr_check_test.sh | changed | Merge of main (#257) into this branch: both sides of the one conflict are kept, main's `--skip` checks first, then the checks for links; nothing is removed or weakened. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T3 | template/.claude/skills/close-feature/SKILL.md | changed | The closing rule reads the last result line check.sh printed, not the end of the GitHub log, and closing stops, in either job, on a tests-unchanged reason not tied to a test file the owner accepted by path; a reason naming no file is tied only when every changed line behind it is in accepted test files. | AC-3 |
| 29/12 | FP1 | FEAT-false-pass-T3 | tests/template_test.sh | changed | Updates the pinned wording of the closing rule and adds two checks for it. No check is removed. | AC-3 |
