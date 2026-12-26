# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-ci-gates-T1-sec-6 | FEAT-ci-gates-T1 | template/.github/scripts/check-new-deps.py:118 a Cargo.lock inside a submodule, or one the project does not commit, is not checked; say so in the guide's limits | inquisitor | open |
| FEAT-ci-gates-T1-sec-7 | FEAT-ci-gates-T1 | template/docs/security-checks.md does not describe the 7-day rule yet and still leaves transitive packages to the audit tools; T3 owns the file | inquisitor | open |
| FEAT-ci-gates-T1-sec-8 | FEAT-ci-gates-T1 | template/.github/scripts/check-new-deps.py when one lookup fails, young versions and direct names already found in the same pass are not printed; it still exits 2 | inquisitor | fixed in FEAT-ci-gates-T2 |
| FEAT-ci-gates-T2-code-9 | FEAT-ci-gates-T2 | template/.github/scripts/dependency_files.py:19 the npm range pattern can take exponential time on a crafted spec with many double spaces; the job times out and goes red | commissar | planned in FEAT-ci-gates-T2b |
| FEAT-ci-gates-T2-sec-17 | FEAT-ci-gates-T2 | template/.github/scripts/dependency_files.py:157 a lock entry whose link value is truthy but not true is read as a normal package, while npm treats it as a link; owner accepted for T2, to be fixed in T2b | inquisitor | planned in FEAT-ci-gates-T2b |
| FEAT-ci-gates-T2-sec-18 | FEAT-ci-gates-T2 | template/.github/scripts/dependency_files.py:154 a tag spec in a package.json, overrides included, is not compared with link or unresolved lock entries of that name; owner accepted for T2, to be fixed in T2b | inquisitor | planned in FEAT-ci-gates-T2b |
| FEAT-ci-gates-T2-sec-19 | FEAT-ci-gates-T2 | template/.github/scripts/dependency_files.py:18 a version text over 256 characters is a range to the check and a tag to npm; missing fact: whether the registry accepts a tag name that long | inquisitor | planned in FEAT-ci-gates-T2b |
