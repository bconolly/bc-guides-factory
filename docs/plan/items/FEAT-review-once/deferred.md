# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-review-once-T1-code-4 | FEAT-review-once-T1 | when the owner says no to an owner-only change, the wording sends it to the techmarine even at turn 3 and records small findings before the answer, which can leave duplicate rows (template/.claude/skills/build-slice/SKILL.md:42) | commissar | planned in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-3 | FEAT-review-once-T1 | a deferred row does not say how serious the finding is, so a confirmed low finding looks like a hardening note (template/.claude/skills/build-slice/SKILL.md:41) | inquisitor | open |
| FEAT-review-once-T1-sec-4 | FEAT-review-once-T1 | a second copy of a security check reported without its label could be treated as small; the verdict still says CHANGES (template/.claude/skills/build-slice/SKILL.md:40) | inquisitor | open |
| FEAT-review-once-T1-sec-5 | FEAT-review-once-T1 | nothing asks for a reason when a finding is rated lower on a later turn (template/.claude/agents/inquisitor.md:39) | inquisitor | open |
| FEAT-review-once-T1-sec-6 | FEAT-review-once-T1 | the proposed trial still says low security findings stay open until the owner accepts them by id (docs/evals.md:50) | inquisitor | planned in FEAT-review-once-T3 |
| FEAT-review-once-T1-sec-7 | FEAT-review-once-T1 | the question asking the owner to accept does not have to list open STRIDE rows the change touches (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | planned in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-8 | FEAT-review-once-T1 | small findings are recorded before the owner answers, so a row can stay open after its fix in the same task (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | planned in FEAT-review-once-T2 |
