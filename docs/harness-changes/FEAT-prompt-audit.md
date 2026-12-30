# Harness changes: FEAT-prompt-audit

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 30/12 | PA1 | FEAT-prompt-audit-T2 | template/.claude/skills/simplify/SKILL.md | changed | The session checks the four angles itself and starts read-only subagents only when a large diff spans unrelated modules, one for each independent part with all four angles, then looks for repeats across the parts. The angles and the hand-off to the techmarine do not change. | AC-2 |
| 30/12 | PA1 | FEAT-prompt-audit-T2 | tests/template_test.sh | changed | Adds checks for the new simplify wording, for no fixed launch of four subagents and for the README line. No check removed or weakened. | AC-2, AC-8 |
| 30/12 | PA1 | FEAT-prompt-audit-T3 | template/.claude/agents/commissar.md | changed | The description says the review covers one task or a slice marked for one review, and runs after every techmarine task or once at the end of a slice the approved plan marks. The body does not change. | AC-3, AC-6 |
| 30/12 | PA1 | FEAT-prompt-audit-T3 | template/.claude/agents/inquisitor.md | changed | The description says the review covers one task or a slice marked for one review, and runs after every techmarine task or once at the end of a slice the approved plan marks. The body does not change. | AC-3, AC-6 |
| 30/12 | PA1 | FEAT-prompt-audit-T3 | tests/template_test.sh | changed | Adds one check that both reviewer descriptions say when they run, naming the approved plan's mark. No check removed or weakened. | AC-3, AC-6, AC-8 |
