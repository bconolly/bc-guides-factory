# Deferred findings

| id | task | finding | reviewer | status |
|---|---|---|---|---|
| S54-T1-code-4 | S54-T1 | with a relative TMPDIR the loop in ordinary_target never ends, so the install tests hang; accept only a path that starts with a slash (tests/install_test.sh:33) | commissar | fixed in S54-T2 |
| S54-T2-sec-2 | S54-T2 | until the owner adds suites (6), suites (7) and suites (8) to the required checks on main, a failure in those jobs does not block a merge; do it straight after the merge (.github/workflows/test.yml:30) | inquisitor | open |
