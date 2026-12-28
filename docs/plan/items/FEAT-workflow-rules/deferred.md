# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-workflow-rules-T1-code-3 | FEAT-workflow-rules-T1 | the closing rule says the check log ends with CHECKS FAIL, but GitHub adds lines after it, so a literal reading stops every close; say its last check.sh line (template/.claude/skills/close-feature/SKILL.md:18) | commissar | open |
| FEAT-workflow-rules-T1-code-4 | FEAT-workflow-rules-T1 | tests-unchanged can fail for a file that is not a test file, and the owner may then be shown no file; show the FAIL line and stop on a reason not tied to an accepted file (template/.claude/skills/close-feature/SKILL.md:18) | commissar | open |
| FEAT-workflow-rules-T1-sec-13 | FEAT-workflow-rules-T1 | the known issue search does not say to use a fixed string or the search tool for text from pasted logs (template/.claude/skills/bugfix/SKILL.md:11) | inquisitor | open |
| FEAT-workflow-rules-T1-sec-15 | FEAT-workflow-rules-T1 | same as code-4 (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | open |
| FEAT-workflow-rules-T1-sec-16 | FEAT-workflow-rules-T1 | the closing rule does not say where to record the owner's yes for each test file, and step 5 does not reconfirm it (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | open |
| FEAT-workflow-rules-T1-sec-17 | FEAT-workflow-rules-T1 | same as code-3 (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | open |
