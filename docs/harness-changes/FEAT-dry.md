# Harness changes: FEAT-dry

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 26/12 | FEAT-dry | FEAT-dry-T1 | tests/hooks_test.sh | changed | Adds a property that the shipped id validators, table readers and id cleaners (both Stop hooks and cloud-check.sh) agree with `item_id_valid`, except on `.`, `..` and a leading `-`, and sources tests/_seed.sh for its generator. No check removed or weakened. | AC-10 |
| 26/12 | FEAT-dry | FEAT-dry-T1 | tests/template_test.sh | changed | Pins the id rule where only prose holds it and the data rule in every file that has it. Widens the root copy comparison from scripts to every file under `.claude/agents` and `.claude/skills`, failing when there is nothing to compare, when either side holds a link under agents, skills or hooks, and when the root has an agent or skill file the template lacks. No check removed or weakened. | AC-10, AC-12 |
