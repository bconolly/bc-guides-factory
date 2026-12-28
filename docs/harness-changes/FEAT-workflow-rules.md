# Harness changes: FEAT-workflow-rules

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 28/12 | WR1 | FEAT-workflow-rules-T1 | template/.claude/skills/plan-approval/SKILL.md | changed | Each review line in the architecture is copied into the plan word for word, and none is added when there is none. | AC-1 |
| 28/12 | WR1 | FEAT-workflow-rules-T1 | template/.claude/skills/build-slice/SKILL.md | changed | No push to an open pull request while a required test is failing or unfinished, or before the task's row is committed. A new fix number must be in no progress file, archives included. | AC-2, AC-4 |
| 28/12 | WR1 | FEAT-workflow-rules-T1 | template/.claude/skills/close-feature/SKILL.md | changed | Closing stops unless every GitHub check on the latest commit passed, with one exception for the protected files failure. A project with no GitHub tests is told so and goes on. | AC-3 |
| 28/12 | WR1 | FEAT-workflow-rules-T1 | template/.claude/skills/bugfix/SKILL.md | changed | Known issues are searched and shown before a fix is planned. A new fix number must be unused in every progress file, so a new bug no longer always starts at FIX-1. | AC-4 |
| 28/12 | WR1 | FEAT-workflow-rules-T1 | template/.claude/agents/magos.md | changed | Plans timeouts, retries, circuit breakers and health checks for each outbound dependency and served API. | AC-5 |
| 28/12 | WR1 | FEAT-workflow-rules-T1 | tests/template_test.sh | changed | Adds wording checks for the five rules and that the root and template copies match. No check is removed. | AC-1, AC-2, AC-3, AC-4, AC-5, AC-6 |
