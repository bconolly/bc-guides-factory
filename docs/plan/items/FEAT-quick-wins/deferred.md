# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-quick-wins-T1-code-3 | FEAT-quick-wins-T1 | errors printed by mkdir, cp and bash redirects when a write fails part way can still show the raw path (install.sh:298, 305, 311, 713, 735, 744, 745, 808, 1125) | commissar | open |
| FEAT-quick-wins-T1-sec-3 | FEAT-quick-wins-T1 | the PowerShell commit question also prints the raw repo path (install.ps1:1050) | inquisitor | open |
| FEAT-quick-wins-T1-sec-4 | FEAT-quick-wins-T1 | the hidden character filter removes one nesting level per pass, so a very long crafted line could make the installer slow (install.sh:34) | inquisitor | open |
| FEAT-quick-wins-T1-sec-5 | FEAT-quick-wins-T1 | lone 8-bit C1 bytes, U+200E, U+200F, U+061C, U+2028 and U+2029 are outside the agreed set and are kept (install.sh:34) | inquisitor | open |
| FEAT-quick-wins-T1-sec-6 | FEAT-quick-wins-T1 | the filter and the LC_ALL=C printf %q line are not proven on bash 3.2 or BSD sed (install.sh:34, 212) | inquisitor | open |
| FEAT-quick-wins-T1-sec-7 | FEAT-quick-wins-T1 | needs validation: whether awk prints the raw path when CLAUDE.md cannot be read; missing fact: the error bytes of the installed awk as a non-root user (install.sh:87) | inquisitor | open |
| FEAT-quick-wins-T2-sec-1 | FEAT-quick-wins-T2 | the prompt says the runner ends the run when a cap is reached, but the budget can overshoot; the wording is as approved in ux.md (capabilities/autonomous/run.sh:197) | inquisitor | open |
| FEAT-quick-wins-T4-code-1 | FEAT-quick-wins-T4 | the "in any order" check re-implements the `absent` helper of tests/_lib.sh (tests/template_test.sh:536) | commissar | open |
| FEAT-quick-wins-T4-sec-3 | FEAT-quick-wins-T4 | the output file section does not say an assumption keeps its mark in intent.md (.claude/skills/intent-interview/SKILL.md) | inquisitor | open |
| FEAT-quick-wins-T4-sec-4 | FEAT-quick-wins-T4 | the "in any order" check would pass if a file were missing; the two checks above it fail in that case (tests/template_test.sh:536) | inquisitor | open |
