# Harness changes: FEAT-gate-warning

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 27/12 | GW1 | FEAT-gate-warning-T1 | tests/install_test.sh | changed | Adds checks and a property for the plan gate warning, the saved settings copy and `--help`. Two existing checks change because the warning now ends the output: the empty-settings re-run checks require `Done` followed by the NOT CHECKED line (it required `Done` last), and the dry-run property leaves the saved copy out of the to-add count, as it does `CLAUDE.harness.md`. No check is removed. After review: the property now expects a warning for the two command forms it had counted as active (direct with the variable quoted, and direct relative) and for the unquoted form, new to the test, runs 60 files instead of 40 with more fields and matchers, and the missing hook check expects the wording that also covers an empty file. | AC-1, AC-2, AC-3, AC-4 |
