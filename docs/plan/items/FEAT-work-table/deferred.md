# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-work-table-T1-sec-2 | FEAT-work-table-T1 | the free list is not cut when another item's plan or Files cell is unreadable; the owner's card must show the UNREADABLE lines beside the free tasks (template/.claude/skills/plan-approval/SKILL.md) | inquisitor | open |
| FEAT-work-table-T5-code-1 | FEAT-work-table-T5 | with POSIXLY_CORRECT set, a missing part ends the script with exit 1 and no message, not exit 2 as AC-11 says; set +o posix before the loads, with a test (template/.claude/skills/plan-approval/check-overlap.sh:2) | commissar | open |
| FEAT-work-table-T5-sec-3 | FEAT-work-table-T5 | same as FEAT-work-table-T5-code-1, for all three loads (template/.claude/skills/plan-approval/check-overlap.sh:7) | inquisitor | open |
| FEAT-work-table-T5-sec-4 | FEAT-work-table-T5 | a sourced part that runs exit 0 while it loads ends the check with exit 0 and no output, the same known limit as FEAT-dry-T2-sec-12 (template/.claude/skills/plan-approval/overlap-compare.sh) | inquisitor | open |
| FEAT-work-table-T5-sec-5 | FEAT-work-table-T5 | a sourced part that is a link is followed at run time; the repo tests refuse links (template/.claude/skills/plan-approval/overlap-compare.sh) | inquisitor | open |
| FEAT-work-table-T5-sec-6 | FEAT-work-table-T5 | one FEAT-work-table-T5 row names two root files in one cell and says changed for a new file; use two rows (docs/harness-changes/FEAT-work-table.md) | inquisitor | open |
