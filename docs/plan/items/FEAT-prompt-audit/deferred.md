# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-prompt-audit-T1-sec-2 | FEAT-prompt-audit-T1 | the kept installer line still names default Rust commands in "Always", which the root file no longer has; only its start must stay (CLAUDE.md:40) | inquisitor | open |
| FEAT-prompt-audit-T2-sec-2 | FEAT-prompt-audit-T2 | read-only for the simplify subagents is an instruction, not an enforced tool limit, as before (template/.claude/skills/simplify/SKILL.md:12) | inquisitor | open |
| FEAT-prompt-audit-T2-sec-3 | FEAT-prompt-audit-T2 | the root copy row says no test catches later drift in the Markdown copies, but shipped_match now compares them (docs/plan/security.md:48) | inquisitor | open |
| FEAT-prompt-audit-T3-sec-2 | FEAT-prompt-audit-T3 | the new check pins only the "Run after" sentence, so the first sentence of each reviewer description could change unseen (tests/template_test.sh:431) | inquisitor | open |
