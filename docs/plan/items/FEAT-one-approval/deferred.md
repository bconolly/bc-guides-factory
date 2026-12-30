# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-one-approval-T1-sec-2 | FEAT-one-approval-T1 | docs/plan/security.md rows "Parallel items: shared plan files to every item", "Feature design to the shared files" and "Cloud merge: Merge to the plan gate" no longer hold; update them at close | inquisitor | open |
| FEAT-one-approval-T1-sec-3 | FEAT-one-approval-T1 | docs/parallel-items.md:37 and template/docs/parallel-items.md still say the root marker must match before code opens; correct them in the same release | inquisitor | open |
| FEAT-one-approval-T1-sec-4 | FEAT-one-approval-T1 | .claude/hooks/item-dir.sh item_shared_hash is still used by close-check.sh and check-links.sh; remove it and every user together | inquisitor | open |
