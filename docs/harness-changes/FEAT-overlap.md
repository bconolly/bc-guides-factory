# Harness changes: FEAT-overlap

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | S1 | FEAT-overlap-T1 | template/.claude/skills/build-slice/plan-slices.sh | changed | Adds `plan_files`, which reads a plan on stdin and lists each task's Files entries, or BAD for what it cannot read. The header lookup is one `column` function, used by it and `read_slices`, whose answers do not change. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | tests/overlap_test.sh | added | Example, property and time tests for the Files reader, and a check that `read_slices` still answers as before. | AC-3 |
| 26/12 | S1 | FEAT-overlap-T1 | tests/run-all.sh | changed | Registers the overlap suite. No suite removed. | AC-3 |
