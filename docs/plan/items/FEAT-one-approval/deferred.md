# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-one-approval-T1-sec-2 | FEAT-one-approval-T1 | docs/plan/security.md rows "Parallel items: shared plan files to every item", "Feature design to the shared files" and "Cloud merge: Merge to the plan gate" no longer hold; update them at close | inquisitor | open |
| FEAT-one-approval-T1-sec-3 | FEAT-one-approval-T1 | docs/parallel-items.md:37 and template/docs/parallel-items.md still say the root marker must match before code opens; correct them in the same release | inquisitor | open |
| FEAT-one-approval-T1-sec-4 | FEAT-one-approval-T1 | .claude/hooks/item-dir.sh item_shared_hash is still used by close-check.sh and check-links.sh; remove it and every user together | inquisitor | open |
| FEAT-one-approval-T2-code-3 | FEAT-one-approval-T2 | .claude/skills/close-feature/SKILL.md:43 "goes on as in Resuming" pulls against "fold again what the merge lost" and repeats step 1; say which parts of Resuming apply | commissar | open |
| FEAT-one-approval-T2-sec-4 | FEAT-one-approval-T2 | .claude/skills/close-feature/SKILL.md:42 removing the design line after a conflict is an agent step, not automatic; say "by rule" in the security row | inquisitor | open |
| FEAT-one-approval-T2-sec-5 | FEAT-one-approval-T2 | .claude/skills/close-feature/close-check.sh:146 checks only the shape of the date, so 99/99/9999 passes | inquisitor | open |
| FEAT-one-approval-T2-sec-6 | FEAT-one-approval-T2 | .claude/skills/plan-approval/SKILL.md step 9 and docs/parallel-items.md still describe the root marker at close; ship with T2 | inquisitor | open |
| FEAT-one-approval-T2-sec-7 | FEAT-one-approval-T2 | .claude/skills/close-feature/SKILL.md Resuming: a design line already there counts unless the owner rejects it, and with nothing to reconfirm they may see it without being asked | inquisitor | open |
