# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-prompt-audit-T1-sec-2 | FEAT-prompt-audit-T1 | the kept installer line still names default Rust commands in "Always", which the root file no longer has; only its start must stay (CLAUDE.md:40) | inquisitor | open |
| FEAT-prompt-audit-T2-sec-2 | FEAT-prompt-audit-T2 | read-only for the simplify subagents is an instruction, not an enforced tool limit, as before (template/.claude/skills/simplify/SKILL.md:12) | inquisitor | open |
| FEAT-prompt-audit-T2-sec-3 | FEAT-prompt-audit-T2 | the root copy row says no test catches later drift in the Markdown copies, but shipped_match now compares them (docs/plan/security.md:48) | inquisitor | open |
| FEAT-prompt-audit-T3-sec-2 | FEAT-prompt-audit-T3 | the new check pins only the "Run after" sentence, so the first sentence of each reviewer description could change unseen (tests/template_test.sh:431) | inquisitor | open |
| FEAT-prompt-audit-T4-code-4 | FEAT-prompt-audit-T4 | the trial table says each rag scenario copies the full library, but it is copied once and shared, and the "six more places" count for the stopped helper is low (docs/evals.md:297) | commissar | open |
| FEAT-prompt-audit-T4-code-5 | FEAT-prompt-audit-T4 | simplify still says Unproven and not yet run with this file, which is out of date after the trial (template/.claude/skills/simplify/SKILL.md:3 and :8, README.md:108) | main session, as the plan asks | open |
| FEAT-prompt-audit-T4-sec-4 | FEAT-prompt-audit-T4 | the trial table must say that enter_project lacks the link refusal, which has to stay (capabilities/active-security/install.sh:33) | inquisitor | open |
| FEAT-prompt-audit-T4-sec-5 | FEAT-prompt-audit-T4 | the trial table must say that the second claim.py call is the only one that drops a stamp for a draft refused early, so it has to stay (capabilities/rag/scripts/auto-update.sh:116) | inquisitor | open |
| FEAT-prompt-audit-T4-sec-6 | FEAT-prompt-audit-T4 | if the ids are read in one go, read them before any test runs, because a test could change a header (capabilities/rag/verify/react/verify.sh:33) | inquisitor | open |
| FEAT-prompt-audit-T5-sec-4 | FEAT-prompt-audit-T5 | the undo makes a second temporary copy of the settings, and the delete command removes only the latest one (docs/plan/items/FEAT-prompt-audit/owner-steps.md:25) | inquisitor | open |
| FEAT-prompt-audit-T5-sec-5 | FEAT-prompt-audit-T5 | with broken JSON the last message asks about the folder, though the jq error above it gives the real cause (docs/plan/items/FEAT-prompt-audit/owner-steps.md:16) | inquisitor | open |
| FEAT-prompt-audit-T6-sec-3 | FEAT-prompt-audit-T6 | step 10 does not say what to do when `docs/plan/items/` exists but `item-mode.md` is missing (template/.claude/skills/bugfix/SKILL.md:24) | inquisitor | open |
