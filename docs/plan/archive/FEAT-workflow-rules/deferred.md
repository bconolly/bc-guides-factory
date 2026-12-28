# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-workflow-rules-T1-sec-15 | FEAT-workflow-rules-T1 | same as code-4 (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | dropped by owner, msg: "Keep 4, drop sec-15 and sec-17 (Recommended)" |
| FEAT-workflow-rules-T1-sec-17 | FEAT-workflow-rules-T1 | same as code-3 (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | dropped by owner, msg: "Keep 4, drop sec-15 and sec-17 (Recommended)" |
