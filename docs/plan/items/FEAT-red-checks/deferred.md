# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-red-checks-T1-sec-2 | FEAT-red-checks-T1 | no pull request now runs the unattended runner tests under the bash and tools macOS ships; start the workflow by hand on the branch before merging a change to that runner, which nothing enforces (.github/workflows/test.yml:74) | inquisitor | open |
| FEAT-red-checks-T2-code-5 | FEAT-red-checks-T2 | after a title or description edit two waiting runs can share the newest commit; say which to approve, and that rejecting one on the same commit may leave the merge blocked (template/docs/security-checks.md:126) | commissar | open |
| FEAT-red-checks-T2-sec-6 | FEAT-red-checks-T2 | check.sh runs twice inside the 10 minute limit of tests-and-links; too slow fails safe (.github/workflows/check.yml:13) | inquisitor | open |
| FEAT-red-checks-T2-sec-7 | FEAT-red-checks-T2 | the approval record check does not look at who approved; the environment setting decides that (.github/workflows/check.yml:81) | inquisitor | open |
| FEAT-red-checks-T2-sec-8 | FEAT-red-checks-T2 | the sentence that a rule on another branch must not require check follows the one about branch names differing only in case, where check does arrive and fails; move it up (template/docs/security-checks.md:84) | inquisitor | open |
| FEAT-red-checks-T2-sec-9 | FEAT-red-checks-T2 | needs a real run, cannot be proven from source: ordinary pull request with an empty environment name, rejection ends as failure not skipped, push and title edit while a run waits, cancel during the tests, retarget, two pull requests on one commit, a look-alike green check while the real one waits (AC-8) | inquisitor | open |
