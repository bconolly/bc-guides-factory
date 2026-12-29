# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-false-pass-T1-code-6 | FEAT-false-pass-T1 | with 300 protected links and 3000 changed files the check takes 24 s; skip head pairs that equal a base pair (template/.github/scripts/check.sh:148) | commissar | open |
| FEAT-false-pass-T1-code-8 | FEAT-false-pass-T1 | the message links-not-followed is explained nowhere, and template/docs/security-checks.md:77 does not say links are followed or that over 500 protected links always fail (template/.github/scripts/check.sh:171) | commissar | open |
| FEAT-false-pass-T1-code-9 | FEAT-false-pass-T1 | same as sec-7 (template/.github/scripts/check.sh:102) | commissar | open |
| FEAT-false-pass-T1-sec-6 | FEAT-false-pass-T1 | the first name that matches ignoring case is followed, so a look-alike link already on the base can hide a change (template/.github/scripts/check.sh:83) | inquisitor | open |
| FEAT-false-pass-T1-sec-7 | FEAT-false-pass-T1 | when a protected link steps back out of a folder, adding or removing that folder is not reported (template/.github/scripts/check.sh:102) | inquisitor | open |
| FEAT-false-pass-T1-sec-8 | FEAT-false-pass-T1 | a full-path or outside link on the base that leads back into the project is not followed by the pull request check; name it in the item security.md at close (template/.github/scripts/check.sh:114) | inquisitor | open |
| FEAT-false-pass-T1-sec-10 | FEAT-false-pass-T1 | no test reaches the 500 limit through many separate links (tests/pr_check_test.sh) | inquisitor | open |
| FEAT-false-pass-T1-sec-12 | FEAT-false-pass-T1 | an item folder link named CLAUDE.md or REVIEW.md loses cover for the plan.md and APPROVED behind it (template/.github/scripts/check.sh:90) | inquisitor | open |
| FEAT-false-pass-T1-sec-13 | FEAT-false-pass-T1 | a NUL byte in a link target may be read differently by Bash and the system; not tested (template/.github/scripts/check.sh:112) | inquisitor | open |
| FEAT-false-pass-T2-code-3 | FEAT-false-pass-T2 | the README says only a React draft needs its own test; a Rust entry now needs one too (capabilities/rag/README.md:130) | commissar | open |
| FEAT-false-pass-T2-sec-2 | FEAT-false-pass-T2 | an entry that later fails or loses its tests keeps its older stamp (capabilities/rag/verify/rust/verify.sh:27) | inquisitor | open |
| FEAT-false-pass-T2-sec-3 | FEAT-false-pass-T2 | a failed write by record.py is not noticed, so the run can still end in passed (capabilities/rag/verify/rust/verify.sh:27) | inquisitor | open |
| FEAT-false-pass-T2-sec-4 | FEAT-false-pass-T2 | the tests use a fake cargo; the reviewer confirmed the output with real cargo on a scratch crate, not on the library (tests/rag_install_test.sh) | inquisitor | open |
| FEAT-false-pass-T4-code-1 | FEAT-false-pass-T4 | the template folder is used when the wrapper line appears anywhere in check.sh, also where it never runs; compare the whole body (template/.claude/skills/build-slice/review-scope.sh:111) | commissar | open |
| FEAT-false-pass-T4-code-2 | FEAT-false-pass-T4 | no test covers that the template pair must equal the base in the wrapper layout (tests/hooks_test.sh:1664) | commissar | open |
| FEAT-false-pass-T4-code-3 | FEAT-false-pass-T4 | older than this task: rs_git_fails calls rs_ignoring before it is defined, so the check that a Git failure is never slice proves nothing for six of its cases (tests/hooks_test.sh:1583) | commissar | open |
| FEAT-false-pass-T4-sec-3 | FEAT-false-pass-T4 | deleting the project own check-patterns.sh makes the script use a template pair if the base holds one, even a weaker one (template/.claude/skills/build-slice/review-scope.sh:109) | inquisitor | open |
| FEAT-false-pass-T4-sec-4 | FEAT-false-pass-T4 | since #255 the protected list has two copies and no test keeps them equal (.github/scripts/check-patterns.sh) | inquisitor | open |
| FEAT-false-pass-T4-sec-5 | FEAT-false-pass-T4 | the comment in the root check.sh says the list is only in the template, which is no longer true (.github/scripts/check.sh:2) | inquisitor | open |
| FEAT-false-pass-T4-sec-6 | FEAT-false-pass-T4 | same as code-1: require the wrapper line to be the last line (template/.claude/skills/build-slice/review-scope.sh:111) | inquisitor | open |
| FEAT-false-pass-merge1-sec-6 | FEAT-false-pass-merge1 | no test combines --skip protected-untouched with a change behind a protected link; both reviewers noted it and one tried it by hand (tests/pr_check_test.sh) | inquisitor | open |
| FEAT-false-pass-T3-sec-3 | FEAT-false-pass-T3 | check.sh cuts a FAIL line at 200 characters and drops unusual characters from paths, so a tests-unchanged reason can be missing from the log or a path can look like an accepted one; tell close-feature to compare with the git diff (template/.claude/skills/close-feature/SKILL.md:18) | inquisitor | open |
