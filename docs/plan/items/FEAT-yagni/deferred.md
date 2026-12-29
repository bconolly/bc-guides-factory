# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-yagni-T1-sec-2 | FEAT-yagni-T1 | the YAGNI line names a criterion or a CLAUDE.md rule as reasons to keep a part, not a STRIDE mitigation, so a control needed only by security.md could be listed as left out (.claude/agents/magos.md:19) | inquisitor | fixed in FEAT-yagni-T2 |
| FEAT-yagni-T2-sec-4 | FEAT-yagni-T2 | the status cell of the "Magos to the plan" row still says open (planned) and is to be set to mitigated when the item closes (docs/plan/items/FEAT-yagni/security.md) | inquisitor | open |
| FEAT-yagni-T3-sec-3 | FEAT-yagni-T3 | rows 57 to 61 of the shared security plan describe the removed engine and cite tests/fsm_test.sh, so they are to be updated when the item closes (docs/plan/security.md:57) | inquisitor | open |
| FEAT-yagni-T4-sec-1 | FEAT-yagni-T4 | besides rows 57 to 61, the shared security plan also describes the removed engine at lines 15 to 21, 62, 79 and 83; update them at the same close (docs/plan/security.md:62) | inquisitor | open |
