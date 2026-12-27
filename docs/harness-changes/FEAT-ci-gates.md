# Harness changes: FEAT-ci-gates

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 27/12 | S-gates | FEAT-ci-gates-T6 | template/.github/scripts/check-patterns.sh | changed | PROTECTED also matches `.semgrepignore` at any depth, because that file can take paths out of the Semgrep scan; stricter, nothing removed (tests/check_patterns_test.sh). | AC-7, AC-10 |
