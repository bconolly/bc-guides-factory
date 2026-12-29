# Harness changes: FEAT-false-pass

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | FP1 | FEAT-false-pass-T1 | template/.github/scripts/check.sh | changed | A change behind a link that stands in for a protected file or folder now fails protected-untouched, and so does adding, changing or removing such a link. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | template/.claude/skills/build-slice/review-scope.sh | changed | Follows links with the same walk and rule as check.sh, so a change behind a protected link asks for a per-task review, and only for what check.sh reports. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | tests/pr_check_test.sh | changed | Adds cases and a property test for changes behind links. No check is removed. | AC-1 |
| 29/12 | FP1 | FEAT-false-pass-T1 | tests/hooks_test.sh | changed | Adds review-scope cases for links. No check is removed. | AC-1 |
