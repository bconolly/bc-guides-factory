# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-review-once-T1-code-4 | FEAT-review-once-T1 | when the owner says no to an owner-only change, the wording sends it to the techmarine even at turn 3 and records small findings before the answer, which can leave duplicate rows (template/.claude/skills/build-slice/SKILL.md:42) | commissar | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-3 | FEAT-review-once-T1 | a deferred row does not say how serious the finding is, so a confirmed low finding looks like a hardening note (template/.claude/skills/build-slice/SKILL.md:41) | inquisitor | open |
| FEAT-review-once-T1-sec-4 | FEAT-review-once-T1 | a second copy of a security check reported without its label could be treated as small; the verdict still says CHANGES (template/.claude/skills/build-slice/SKILL.md:40) | inquisitor | open |
| FEAT-review-once-T1-sec-5 | FEAT-review-once-T1 | nothing asks for a reason when a finding is rated lower on a later turn (template/.claude/agents/inquisitor.md:39) | inquisitor | open |
| FEAT-review-once-T1-sec-6 | FEAT-review-once-T1 | the proposed trial still says low security findings stay open until the owner accepts them by id (docs/evals.md:50) | inquisitor | planned in FEAT-review-once-T3 |
| FEAT-review-once-T1-sec-7 | FEAT-review-once-T1 | the question asking the owner to accept does not have to list open STRIDE rows the change touches (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T1-sec-8 | FEAT-review-once-T1 | small findings are recorded before the owner answers, so a row can stay open after its fix in the same task (template/.claude/skills/build-slice/SKILL.md:42) | inquisitor | fixed in FEAT-review-once-T2 |
| FEAT-review-once-T2-code-6 | FEAT-review-once-T2 | after an interrupted fix round both reviewers must do a full review, but their own files tell turns 2 to 4 to check only earlier findings; say it in the call or in both agent files, before the trial (template/.claude/skills/build-slice/review-checks.md:13) | commissar | open |
| FEAT-review-once-T2-code-7 | FEAT-review-once-T2 | a link already in the base and itself named like a protected folder is not followed, so a change to its target can still say slice (template/.claude/skills/build-slice/review-scope.sh:39) | commissar | open |
| FEAT-review-once-T2-sec-7 | FEAT-review-once-T2 | same as code-7, also for a link that is an item folder; also test the path with a name after it, and add a test for a base link named .claude (template/.claude/skills/build-slice/review-scope.sh:39) | inquisitor | open |
| FEAT-review-once-T2-sec-8 | FEAT-review-once-T2 | someone who can write in .git can still hide a protected change with a filter, a user ignore file or assume-unchanged behind a protected link (template/.claude/skills/build-slice/review-scope.sh:59) | inquisitor | open |
| FEAT-review-once-T2-sec-12 | FEAT-review-once-T2 | the pull request check has the same gap: a committed inside link named like a protected folder passes (template/.github/scripts/check.sh:72) | inquisitor | open |
| FEAT-review-once-T2-sec-13 | FEAT-review-once-T2 | same as code-6, and the coverage check is headed turn 1 only (template/.claude/skills/build-slice/review-checks.md:13) | inquisitor | open |
