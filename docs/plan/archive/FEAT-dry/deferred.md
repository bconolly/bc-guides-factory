# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-dry-T1-sec-7 | FEAT-dry-T1 | the root-only check covers agents and skills but not hooks, so a script that exists only in root .claude/hooks is not reported; it does nothing unless something calls it, such as settings.json (tests/template_test.sh:770) | inquisitor | fixed in FEAT-dry-T2 |
| FEAT-dry-T1-sec-8 | FEAT-dry-T1 | the id property tries the characters ' : + @ and = only through its random strings, and no control character but tab; add them to the fixed list so their coverage does not depend on the seed (tests/hooks_test.sh:716) | inquisitor | fixed in FEAT-dry-T2 |
| FEAT-dry-T2-code-6 | FEAT-dry-T2 | the text check for braced arrays misses a hash sign before the array, a quote before the braces and an array opened on one line, and trips on good code such as two statements on one line; use the wider pattern from the review, add those forms to its self-test and scan post-merge (tests/template_test.sh:1520) | commissar | dropped by owner, msg: "Yes please" |
| FEAT-dry-T2-sec-16 | FEAT-dry-T2 | the same check reads one line at a time and skips a line with a semicolon or hash sign before the array; fix with code-6 (tests/template_test.sh:1520) | inquisitor | dropped by owner, msg: "Yes please" |
| FEAT-dry-T2-sec-17 | FEAT-dry-T2 | the guide still spells out the hash recipe in words; it could name check-links.sh --shared-hash (template/docs/parallel-items.md:33) | inquisitor | dropped by owner, msg: "Yes please" |
| FEAT-dry-T3-code-1 | FEAT-dry-T3 | the 80 project states property asks the gate in template/, not the one in the generated project, so it passes only with its fixed seed; ask the project gate and add a fixed case of an approved item without item-dir.sh (tests/template_test.sh:1791) | commissar | fixed in FEAT-dry-T3-fix1 |
