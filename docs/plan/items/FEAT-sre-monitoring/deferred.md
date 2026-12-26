# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| S42-T1-code-1 | S42-T1 | a criterion written in another form, such as a checkbox or a heading, is dropped silently; show the count found and the lines that name an id but were not read (capabilities/sre/project/.github/sre/baseline.py:167) | commissar | fixed in S42-T2 |
| S42-T1-code-7 | S42-T1 | the 16-dot limit is tested from above only; let the ordinary TOML property use keys of up to 16 dots (tests/sre_test.sh:2358) | commissar | fixed in S42-T2 |
| S42-T1-sec-2 | S42-T1 | mismatched code fences, or an item prefix over 64 characters, can hide a criterion silently (capabilities/sre/project/.github/sre/baseline.py) | inquisitor | fixed in S42-T2 |
| S42-T1-sec-3 | S42-T1 | when docs/sre is a link to a missing folder the report reads not measured, not a symbolic link; nothing outside is read (capabilities/sre/project/.github/sre/records.py) | inquisitor | fixed in S42-fix1 |
| S42-T1-sec-5 | S42-T1 | an unknown criterion written as a multi-line string is cited at line 1 if it is the only one (capabilities/sre/project/.github/sre/baseline.py) | inquisitor | fixed in S42-fix1 |
| S42-T2-code-1 | S42-T2 | an item id in bold, brackets or backticks before the slash is read as the plain criterion id; name that form in the guide (capabilities/sre/README.md:92) | commissar | fixed in S42-T3 |
| S42-T2-code-6 | S42-T2 | the check for a marked id that is defined elsewhere can be removed with every test passing; start the test line with a word (tests/sre_test.sh:2620) | commissar | fixed in S42-T3 |
| S42-T2-sec-4 | S42-T2 | loading a report does not check that coverage-gap findings match the coverage rows, or that an alert date is not in the future; settle before S44 reads figures from a stored report (capabilities/sre/project/.github/sre/report.py) | inquisitor | open |
| S42-T2-sec-5 | S42-T2 | up to 200 flow ids of 40 characters can spell short phrases in a report; widens S40-T2-sec-5, settle before S44 (capabilities/sre/project/.github/sre/report.py) | inquisitor | open |
| S42-T3-code-6 | S42-T3 | the same settings entry is printed twice when a file's top level and an environment that inherits it are both listed; print each entry once (capabilities/sre/project/.github/sre/report.py:518) | commissar | fixed in S42-fix1 |
| S42-T3-code-7 | S42-T3 | the guide's byte order mark sentence reads as if sre.toml may have one; move it to Worker logging and name the Wrangler file (capabilities/sre/README.md:70) | commissar | fixed in S42-fix1 |
| S42-T3-sec-3 | S42-T3 | listed paths and environment names can spell phrases in a report; widens S40-T2-sec-5 and S42-T2-sec-5, settle before S44 (capabilities/sre/project/.github/sre/report.py) | inquisitor | open |
| S42-fix1-sec-1 | S42-fix1 | no test pins the cost of parsing each string of sre.toml again (0.32 s at worst, measured at 256 KB); a timed test would guard it if unchecked text ever reached it (capabilities/sre/project/.github/sre/baseline.py) | inquisitor | open |
