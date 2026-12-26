# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| S42-T1-code-1 | S42-T1 | a criterion written in another form, such as a checkbox or a heading, is dropped silently; show the count found and the lines that name an id but were not read (capabilities/sre/project/.github/sre/baseline.py:167) | commissar | planned in S42-T2 |
| S42-T1-code-7 | S42-T1 | the 16-dot limit is tested from above only; let the ordinary TOML property use keys of up to 16 dots (tests/sre_test.sh:2358) | commissar | planned in S42-T2 |
| S42-T1-sec-2 | S42-T1 | mismatched code fences, or an item prefix over 64 characters, can hide a criterion silently (capabilities/sre/project/.github/sre/baseline.py) | inquisitor | planned in S42-T2 |
| S42-T1-sec-3 | S42-T1 | when docs/sre is a link to a missing folder the report reads not measured, not a symbolic link; nothing outside is read (capabilities/sre/project/.github/sre/records.py) | inquisitor | open |
| S42-T1-sec-5 | S42-T1 | an unknown criterion written as a multi-line string is cited at line 1 if it is the only one (capabilities/sre/project/.github/sre/baseline.py) | inquisitor | open |
