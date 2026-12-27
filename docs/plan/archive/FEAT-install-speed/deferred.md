# Deferred findings

| id | task | finding | reviewer | status |
|---|---|---|---|---|
| S54-T1-code-4 | S54-T1 | with a relative TMPDIR the loop in ordinary_target never ends, so the install tests hang; accept only a path that starts with a slash (tests/install_test.sh:33) | commissar | fixed in S54-T2 |
