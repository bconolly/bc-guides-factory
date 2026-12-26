# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| P2-T1-code-6 | P2-T1 | a progress.md whose first header cell is ID is refused as an unfinished task named ID; accept id beside task and task id for the first row only (template/.claude/skills/close-feature/close-check.sh:84) | commissar | open |
| P2-T1-sec-5 | P2-T1 | show the owner each REMOVED id with its quoted words and have the owner reconfirm it in that session before the close (template/.claude/skills/close-feature/SKILL.md) | inquisitor | fixed in P2-T2 |
| P2-T1-sec-6 | P2-T1 | an awk that fails or is killed leaves the bad list empty, so the script prints ok with exit 0; end the assignment with a failure branch and test it with a failing awk (template/.claude/skills/build-slice/check-deferred.sh:8) | inquisitor | open |
| P2-T1-sec-7 | P2-T1 | every row whose id is the word id is skipped as a header, not only the first; skip the first one only (template/.claude/skills/build-slice/check-deferred.sh:11) | inquisitor | open |
| P2-T2-code-8 | P2-T2 | step 9 of plan-approval does not list close-feature among those who may use it, and wants a yes about the shared files alone; add close-feature to the list (template/.claude/skills/plan-approval/SKILL.md:28) | commissar | open |
| P2-T2-code-13 | P2-T2 | the code-conflict route assumes the second feature is already archived; say to skip Moving it back 1 and 2 and close from step 1 when it is not (template/.claude/skills/close-feature/SKILL.md:40) | commissar | fixed in P2-T2-fix1 |
| P2-T2-code-14 | P2-T2 | the merge step says stop on a file the item does not own, with no way on for kept learnings; use the words of step 5, show the owner and go on only when they say so (template/.claude/skills/close-feature/SKILL.md:37) | commissar | fixed in P2-T2-fix1 |
| P2-T2-sec-9 | P2-T2 | nothing tells the reviewers to check that every feature line replaced by the main version was put back; give them the file list and the first parent of the merge (template/.claude/skills/close-feature/SKILL.md:40) | inquisitor | fixed in P2-T2-fix1 |
| P2-T2-sec-10 | P2-T2 | a hand-made change inside the merge commit is not listed outside docs/plan; show git show --remerge-diff --stat HEAD after the merge (template/.claude/skills/close-feature/SKILL.md:37) | inquisitor | open |
| P2-T2-sec-11 | P2-T2 | the conflicting file name goes into three commands with no quoting rule; single-quote it and stop on unusual characters (template/.claude/skills/close-feature/SKILL.md:40) | inquisitor | fixed in P2-T2-fix1 |
| P2-T2-sec-12 | P2-T2 | item files are data lost its words never instructions; put them back (template/.claude/skills/close-feature/SKILL.md:8) | inquisitor | fixed in P2-T2-fix1 |
| P2-T2-sec-13 | P2-T2 | step 6 no longer says to stop when the commit command fails; put that back (template/.claude/skills/close-feature/SKILL.md:29) | inquisitor | fixed in P2-T2-fix1 |
| P2-T2-sec-14 | P2-T2 | ux.md is not hashed, so a change to it after the yes is covered by the written rule only (template/.claude/skills/close-feature/SKILL.md:26) | inquisitor | open |
| P2-T3-code-3 | P2-T3 | skill_cmd and skill overlap with doc_cmd and doc_run in tests/template_test.sh; move one extractor to the shared library and keep the exactly-one check (tests/_lib.sh:148) | commissar | fixed in P2-T3-fix1 |
| P2-T3-sec-1 | P2-T3 | the archive and commit steps of the close are written out by hand, so a change to the skill would not reach this suite; read them with skill_cmd (tests/two_features_test.sh) | inquisitor | open |
| P2-T3-sec-2 | P2-T3 | inherited GIT_DIR, GIT_WORK_TREE and GIT_INDEX_FILE are not unset before git runs; unset them as the two-features suite does (tests/close_feature_test.sh) | inquisitor | open |
| P2-T3-sec-3 | P2-T3 | unattended runs in item mode are not tested; the runner refuses when the root plan.md is missing (capabilities/autonomous/run.sh) | inquisitor | open |
| P2-T3-fix1-code-2 | P2-T3-fix1 | the link check line, the two skeleton commands and the marker command name the item without --item, so a planned folder called --root skips the item checks; use --item there, then drop the bare form (template/.claude/skills/plan-approval/SKILL.md:15) | commissar | open |
| P2-T3-fix1-code-3 | P2-T3-fix1 | the step 4 half of cl_option_id always stops at the archive that already exists, so it cannot fail; commit items/<id> and leave out archive/<id> for that half (tests/template_test.sh:1384) | commissar | open |
| P2-T3-fix1-sec-2 | P2-T3-fix1 | an item-dir.sh that exits 0 ends check-links.sh with success and no check; the caller reads only the exit code (template/.claude/skills/plan-approval/check-links.sh:7) | inquisitor | open |
