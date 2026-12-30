# Harness changes: FEAT-red-checks

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 30/12 | RC1 | FEAT-red-checks-T1 | .github/workflows/test.yml | changed | The `macos` job no longer runs on pull requests. It still runs after merge to main or by hand, with the same steps, so a Mac-only fault shows only after the merge. The Windows job's comment is shortened to one line. | AC-1 |
| 30/12 | RC1 | FEAT-red-checks-T1 | tests/ci_test.sh | changed | Pins the new condition, shared with the Windows job, and adds two checks that refuse it removed or changed. No check is removed. | AC-1 |
