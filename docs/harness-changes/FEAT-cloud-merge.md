# Harness changes: FEAT-cloud-merge

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | S1 | FEAT-cloud-merge-T1 | template/.claude/skills/close-feature/merge-main.sh | added | The checks that run before `main` is brought into an item's branch: its arguments, the project root, the branch, links in the plan folders, the branch's item (live or archived, through item-dir.sh), an open git operation, uncommitted files and the branch's mergeOptions. Each refusal gives one reason and changes nothing. Fetching, merging and backing out are not built, so a run that passes reports failure. | AC-2, AC-4 |
| 26/12 | S1 | FEAT-cloud-merge-T1 | template/.claude/hooks/item-dir.sh | changed | Also reports how many live markers named the branch, reset on every call, so the merge script can refuse two. The merge script refuses a copy that does not report it. What it answers to the gate and the Stop hooks is unchanged. | AC-4 |
| 26/12 | S1 | FEAT-cloud-merge-T1 | tests/run-all.sh | changed | Registers the merge script suite. No suite removed. | AC-2, AC-4 |
