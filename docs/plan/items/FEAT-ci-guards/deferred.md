# Deferred findings

| id | task | finding | reviewer | status |
|---|---|---|---|---|
| S52-T1-code-7 | S52-T1 | a merge that was never made can still pass: neither the "merge adds it" fixture nor two_adds checks that its commit has two parents (tests/harness_guard_test.sh:1015 and :1005) | commissar | open |
| S52-T1-code-8 | S52-T1 | dropping --topo-order, or following only the first parent, passes at the default seed; add a child dated before its parent, and a merge whose second parent already had the check (tests/harness_guard_test.sh:78) | commissar | open |
| S52-T1-sec-3 | S52-T1 | cat-file --batch-check says missing both for an absent path and for a lost object, so a damaged or filtered clone reads as no such check; CI uses a full clone, and the old code had the same limit (tests/harness_guard_test.sh:77) | inquisitor | open |
| S52-T2-sec-3 | S52-T2 | with filter=lfs on a workflow and git-lfs set up, cat-file --filters may start a download that the checkout skips; set GIT_LFS_SKIP_SMUDGE=1 on that call (tests/_lib.sh, unconverted) | inquisitor | open |
| S52-T3-sec-3 | S52-T3 | parts_shape still accepts a constant test such as [ 1 = 2 ], and checks inside a function that is never called or a heredoc (tests/ci_test.sh, parts_shape) | inquisitor | open |
| S52-T3-sec-5 | S52-T3 | lacks is a plain ! grep, so an output file that cannot be read counts as secret not printed; the checks beside it lower the effect (tests/ask_test.sh:19) | inquisitor | open |
| S52-T3-sec-6 | S52-T3 | when the machine has no processes or file descriptors left, the process substitution in absent can fail and read as absent; pipe the text and require both statuses (tests/_lib.sh:17) | inquisitor | open |
| S52-T4-code-2 | S52-T4 | a cutoff with the same value spelled another way, such as in quotes, passes, so the sentence should say a different value; harmless, and a new yes on the shared file is needed to change it (docs/plan/security.md:54) | commissar | open |
| S52-T4-code-3 | S52-T4 | security-active.yml is checked without allowing a comment, so there a comment after a pinned uses: line is refused, which AC-157 does not say (docs/plan/ux.md:210, tests/active_security_test.sh:283) | commissar | open |
