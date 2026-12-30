# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-review-once-T1-code-4 | FEAT-review-once-T1 | when the owner says no to an owner-only change, the wording sends it to the techmarine even at turn 3 and records small findings before the answer, which can leave duplicate rows (template/.claude/skills/build-slice/SKILL.md:42) | commissar | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-6 | FEAT-review-once-T1 | the proposed trial still says low security findings stay open until the owner accepts them by id (docs/evals.md:50) | inquisitor | fixed in FEAT-review-once-T3 |
| FEAT-review-once-T1-sec-7 | FEAT-review-once-T1 | the question asking the owner to accept does not have to list open STRIDE rows the change touches (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-8 | FEAT-review-once-T1 | small findings are recorded before the owner answers, so a row can stay open after its fix in the same task (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T2-code-6 | FEAT-review-once-T2 | after an interrupted fix round both reviewers must do a full review, but their own files tell turns 2 to 4 to check only earlier findings; say it in the call or in both agent files, before the trial (template/.claude/skills/build-slice/review-checks.md:13) | commissar | fixed in FEAT-review-once-T5 |
| FEAT-review-once-T2-sec-13 | FEAT-review-once-T2 | same as code-6, and the coverage check is headed turn 1 only (template/.claude/skills/build-slice/review-checks.md:13) | inquisitor | fixed in FEAT-review-once-T5 |
| FEAT-review-once-T3-sec-3 | FEAT-review-once-T3 | the five status cells in the item's security.md still say open (planned) although the mitigations are built; update them before the item closes (docs/plan/items/FEAT-review-once/security.md) | inquisitor | dropped by owner, msg: "yes, close it and merge #253 once tests pass" |
| FEAT-review-once-T4-code-2 | FEAT-review-once-T4 | the backlog entry still says the owner has to decide T4; update it when the item closes (docs/plan/backlog.md:24) | commissar | dropped by owner, msg: "yes, close it and merge #253 once tests pass" |
