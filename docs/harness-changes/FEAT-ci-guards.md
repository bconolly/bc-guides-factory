# Harness changes: FEAT-ci-guards

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 25/12 | S52 | S52-T1 | tests/harness_guard_test.sh | changed | A check's first version is found by ancestry over full history, so a merge or an old date can't hide it. It is reported when unrelated first versions differ (unless a row) or git fails. One merge rule, clean_merge, replaces two and never takes HEAD. Before the cutoff it now accepts a merge with several bases that is clean against each. The merge properties build cases of a kind that is short, a property checks first versions over generated histories, a tab inside a task id is checked, and an error from git or the shell, or a missing fixture commit, fails the suite. | AC-196 |
