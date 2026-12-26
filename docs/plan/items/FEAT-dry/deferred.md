# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-dry-T1-sec-7 | FEAT-dry-T1 | the root-only check covers agents and skills but not hooks, so a script that exists only in root .claude/hooks is not reported; it does nothing unless something calls it, such as settings.json (tests/template_test.sh:770) | inquisitor | open |
| FEAT-dry-T1-sec-8 | FEAT-dry-T1 | the id property tries the characters ' : + @ and = only through its random strings, and no control character but tab; add them to the fixed list so their coverage does not depend on the seed (tests/hooks_test.sh:716) | inquisitor | open |
