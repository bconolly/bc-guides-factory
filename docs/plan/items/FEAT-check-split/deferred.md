# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-check-split-T1-code-3 | FEAT-check-split-T1 | plan.md says three STRIDE rows but security.md has four; correct it the next time the plan is edited (docs/plan/items/FEAT-check-split/plan.md:27) | commissar | dropped by owner, msg: "Drop code-3, sec-7, sec-8 and sec-9" |
| FEAT-check-split-T1-sec-7 | FEAT-check-split-T1 | the commit id format check for HEAD_SHA appears in two steps of the workflow; it was there before this task (template/.github/workflows/check.yml:33) | inquisitor | dropped by owner, msg: "Drop code-3, sec-7, sec-8 and sec-9" |
| FEAT-check-split-T1-sec-8 | FEAT-check-split-T1 | a pull request could add its own workflow with a green job also named tests-and-links; the real one still shows and check is red, so keep it out of the required checks (template/docs/security-checks.md:79) | inquisitor | dropped by owner, msg: "Drop code-3, sec-7, sec-8 and sec-9" |
| FEAT-check-split-T1-sec-9 | FEAT-check-split-T1 | the tests-and-links exception relies on the sentence before it for acceptance in this session; adding "as above" would make that plain (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | dropped by owner, msg: "Drop code-3, sec-7, sec-8 and sec-9" |
