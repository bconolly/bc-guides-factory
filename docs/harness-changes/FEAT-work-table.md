# Harness changes: FEAT-work-table

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 30/12 | WT1 | FEAT-work-table-T1 | template/.claude/skills/plan-approval/check-overlap.sh | changed | Each shared file names the tasks on both sides, and two summary lines list the tasks here that share files and those that are free: before the first sharing task, with a readable Files cell. A file this branch has changed holds no task back, and an incomplete comparison frees none. The items, files and exit codes found do not change. | AC-1, AC-2, AC-10 |
| 30/12 | WT1 | FEAT-work-table-T1 | tests/overlap_test.sh | changed | Example, limit and property tests for the task names and the free list, and a comparison with the script as it was before. Expected lines now carry the task names. The row order test lists this item's files in the same order for the full match, and compares swapped rows without the task ids. No check removed. | AC-1, AC-2, AC-10 |
| 30/12 | WT1 | FEAT-work-table-T1 | .claude/skills/plan-approval/check-overlap.sh | changed | Byte for byte copy of the template file: the overlap check names the tasks. Owner approved with the plan, 30/12/2026. | AC-1, AC-2, AC-10 |
