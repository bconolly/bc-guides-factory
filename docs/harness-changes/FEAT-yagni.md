# Harness changes: FEAT-yagni

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | YG1 | FEAT-yagni-T1 | template/.claude/agents/magos.md | changed | Plans only what an acceptance criterion, a `CLAUDE.md` rule or a security control in the plan needs, and lists what it left out. | AC-1 |
| 29/12 | YG1 | FEAT-yagni-T1 | tests/template_test.sh | changed | Adds a wording check for the YAGNI line. No check is removed. | AC-1 |
| 29/12 | YG1 | FEAT-yagni-T2 | template/.claude/agents/magos.md | changed | Says when to use a state machine, to write its table and to name its end states, both those where the outcome is reached and the final ones where it failed or was refused. Replaces the optional lifecycle line. | AC-2 |
| 29/12 | YG1 | FEAT-yagni-T2 | template/.claude/skills/tdd/property-tests.md | changed | Says to try every state with every event. Replaces the "Only legal transitions" line. | AC-2 |
| 29/12 | YG1 | FEAT-yagni-T2 | tests/template_test.sh | changed | The two checks that pinned the old lifecycle line and "Only legal transitions" now pin the new lines in full. No check is removed. | AC-2 |
