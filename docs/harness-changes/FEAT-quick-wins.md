# Harness changes: FEAT-quick-wins

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | QW1 | FEAT-quick-wins-T1 | install.sh | changed | Both text filters also remove C1 controls and bidi overrides, until none is left. The missing-folder message, the command to run again and the project name offered at the prompt no longer print them. | AC-1, AC-2 |
| 29/12 | QW1 | FEAT-quick-wins-T1 | tests/install_test.sh | changed | Adds tests and a property for the two filters and the paths through the installer. Two existing checks now expect these characters to be removed too. No check is removed. | AC-1, AC-2 |
| 29/12 | QW1 | FEAT-quick-wins-T2 | capabilities/autonomous/run.sh | changed | The unattended prompt states the budget, turn and time caps of the run. Enforcement is unchanged. | AC-3, AC-4 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | template/CLAUDE.md | changed | Adds the approval marker rule and says the fakes rule covers the first failing run. Guidance only. | AC-5, AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | CLAUDE.md | changed | The same two sentences as the template. | AC-5, AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | docs/evals.md | changed | Adds the eval for fakes on the first failing run, not yet shown. | AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | tests/template_test.sh | changed | Adds static checks for both rules and the eval row, and raises the template CLAUDE.md limit from 2150 to 2400 as the plan approved. A section helper now serves the new checks and an existing one. No check is removed. | AC-5, AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | tests/install_test.sh | changed | The old base upgrade check expects the owner's unedited fakes line to take the template's current wording, read from the template, and fails if either line is not found. All other owner lines must still be kept. No check is removed. | AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T3 | tests/install.tests.ps1 | changed | The old base upgrade check expects the owner's unedited fakes line to take the template's current wording, read from the template, and fails if either line is not found. All other owner lines must still be kept. No check is removed. | AC-6 |
| 29/12 | QW1 | FEAT-quick-wins-T4 | template/.claude/skills/intent-interview/SKILL.md | changed | Questions that would change the design most come first, each with a marked best guess. Asking stops when the rest would not change the design, and areas not asked about are written as assumptions to correct. Step 4 no longer allows any order. Guidance only. | AC-7, AC-8 |
| 29/12 | QW1 | FEAT-quick-wins-T4 | .claude/skills/intent-interview/SKILL.md | changed | The same wording as the template. | AC-7, AC-8 |
| 29/12 | QW1 | FEAT-quick-wins-T4 | tests/template_test.sh | changed | Adds static checks for the new question order and stop rule in both copies. No check is removed. | AC-7, AC-8 |
