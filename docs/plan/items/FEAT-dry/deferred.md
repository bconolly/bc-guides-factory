# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-dry-T1-sec-7 | FEAT-dry-T1 | the root-only check covers agents and skills but not hooks, so a script that exists only in root .claude/hooks is not reported; it does nothing unless something calls it, such as settings.json (tests/template_test.sh:770) | inquisitor | fixed in FEAT-dry-T2 |
| FEAT-dry-T1-sec-8 | FEAT-dry-T1 | the id property tries the characters ' : + @ and = only through its random strings, and no control character but tab; add them to the fixed list so their coverage does not depend on the seed (tests/hooks_test.sh:716) | inquisitor | fixed in FEAT-dry-T2 |
| FEAT-dry-T2-code-6 | FEAT-dry-T2 | the text check for braced arrays misses a hash sign before the array, a quote before the braces and an array opened on one line, and trips on good code such as two statements on one line; use the wider pattern from the review, add those forms to its self-test and scan post-merge (tests/template_test.sh:1520) | commissar | dropped by owner, msg: "Yes please" |
| FEAT-dry-T2-sec-12 | FEAT-dry-T2 | older than this task: a helper that runs exit 0 while it loads ends plan-gate.sh with no output, which allows the edit; close-check.sh and check-overlap.sh end the same way but their callers wait for text; fits FEAT-dry-T7, where the gate needs the owner's yes because an answer changes (template/.claude/hooks/plan-gate.sh:119) | inquisitor | open |
| FEAT-dry-T2-sec-13 | FEAT-dry-T2 | the same exit 0 gap when check-deferred.sh loads its helper; fits FEAT-dry-T8 (template/.claude/skills/build-slice/check-deferred.sh:9) | inquisitor | open |
| FEAT-dry-T2-sec-16 | FEAT-dry-T2 | the same check reads one line at a time and skips a line with a semicolon or hash sign before the array; fix with code-6 (tests/template_test.sh:1520) | inquisitor | dropped by owner, msg: "Yes please" |
| FEAT-dry-T2-sec-17 | FEAT-dry-T2 | the guide still spells out the hash recipe in words; it could name check-links.sh --shared-hash (template/docs/parallel-items.md:33) | inquisitor | dropped by owner, msg: "Yes please" |
