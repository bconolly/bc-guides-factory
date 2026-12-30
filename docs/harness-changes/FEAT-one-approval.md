# Harness changes: FEAT-one-approval

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 30/12 | OA1 | FEAT-one-approval-T1 | template/.claude/hooks/plan-gate.sh | changed | The owner approved that in item mode the gate checks only the item's marker: the root marker and shared files are no longer read, so one item's close does not shut the others. Protected paths, link and ASCII checks and legacy mode are unchanged. An inherited item_resolve is now unset, as item_shared_hash was. | AC-1 |
| 30/12 | OA1 | FEAT-one-approval-T1 | .claude/hooks/plan-gate.sh | changed | Byte for byte copy of the template gate. | AC-1 |
| 30/12 | OA1 | FEAT-one-approval-T1 | tests/hooks_test.sh | changed | The owner approved that in item mode the gate checks only the item's marker. Checks that wanted code refused for a changed, missing or linked shared file, a missing or wrong root marker, a failing git hash of the shared files, or a helper with no item_shared_hash now want it allowed. The inherited item_shared_hash check is now an inherited item_resolve check. Both gate properties change the root marker and shared files at random and want no effect, with the same case counts and seeds. Adds: a root marker alone opens nothing. | AC-1 |
| 30/12 | OA1 | FEAT-one-approval-T1 | tests/two_features_test.sh | changed | Folding the shared files, and a missing root marker, now leave an approved item's code open. | AC-1 |
| 30/12 | OA1 | FEAT-one-approval-T1 | tests/merge_main_test.sh | changed | Bringing main in now leaves a live item's code edit allowed. Adds: a closed feature's branch still refuses code after it. | AC-6 |
| 30/12 | OA1 | FEAT-one-approval-T1 | tests/close_feature_test.sh | changed | The gate no longer reads the root marker, so the ten root marker cases now want the gate open and the close check giving the same answer as before. No case is removed. | AC-1 |
