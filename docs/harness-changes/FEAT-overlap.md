# Harness changes: FEAT-overlap

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | S1 | FEAT-overlap-T1 | template/.claude/skills/build-slice/plan-slices.sh | changed | Adds `plan_files`, which reads a plan on stdin and lists each task's Files entries, or BAD for what it cannot read. The header lookup is one `column` function, used by it and `read_slices`, whose answers do not change. The task id rule is its own awk text, `IS_ID_AWK`, which the close check also uses. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | tests/overlap_test.sh | added | Example, property and time tests for the Files reader, and a check that `read_slices` still answers as before. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | tests/run-all.sh | changed | Registers the overlap suite. No suite removed. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | template/.claude/skills/close-feature/close-check.sh | changed | Takes the task id rule from `IS_ID_AWK` in `plan-slices.sh` in place of its own copy, and refuses to run when that file cannot be loaded. The rule itself is unchanged. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | tests/close_feature_test.sh | changed | Adds a check that the close check refuses a missing, broken or empty `plan-slices.sh`, and an inherited `IS_ID_AWK`. No check removed or weakened. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | .claude/skills/build-slice/plan-slices.sh | changed | Byte for byte copy of the template file: `plan_files` and `IS_ID_AWK`. Owner approved, 25/12/2026. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | .claude/skills/close-feature/close-check.sh | changed | Byte for byte copy of the template file: takes the task id rule from `IS_ID_AWK`. Owner approved, 25/12/2026. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T2 | template/.claude/skills/plan-approval/check-overlap.sh | added | A read-only script that lists the other open items planning or changing the same files as one item. It reads branches by commit hash, fetches and writes nothing, and names what it cannot read instead of reporting no overlap. | AC-1, AC-2, AC-3, AC-4, AC-8, AC-9 |
| 26/12 | S1 | FEAT-overlap-T2 | tests/overlap_test.sh | changed | Adds example, property, refusal and time tests for the overlap check, and one list of branch and marker cases that it shares with `item_resolve`. No check removed or weakened. | AC-1, AC-2, AC-3, AC-4, AC-8, AC-9 |
| 26/12 | S1 | FEAT-overlap-T2 | .claude/skills/plan-approval/check-overlap.sh | added | Byte for byte copy of the template file: the overlap check. Owner approved, 25/12/2026. | AC-1, AC-2, AC-3, AC-4, AC-8, AC-9 |
