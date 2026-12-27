# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-deslop-T1-sec-2 | FEAT-deslop-T1 | the three STRIDE rows still say open (planned); update them with their evidence (docs/plan/items/FEAT-deslop/security.md:9) | inquisitor | dropped by owner, msg: "Skip the justicar, drop FEAT-deslop-T1-sec-2 and FEAT-deslop-T1-sec-3" |
| FEAT-deslop-T1-sec-3 | FEAT-deslop-T1 | recheck that both artificer.md copies match after main is merged in (tests/template_test.sh:759) | inquisitor | dropped by owner, msg: "Skip the justicar, drop FEAT-deslop-T1-sec-2 and FEAT-deslop-T1-sec-3" |
