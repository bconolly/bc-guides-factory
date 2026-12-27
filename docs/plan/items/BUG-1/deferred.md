# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FIX-9-sec-3 | FIX-9 | rec_usable in the test repeats record_usable from install.sh, so the two must be kept in step; they agree today (tests/active_security_test.sh) | inquisitor | dropped by owner, msg: "Drop 2, keep 3 (Recommended)" |
| FIX-9-sec-4 | FIX-9 | the README says installing over an unusable record marks files as yours, which includes a record behind a link, where no mark is stored; files are still kept while the link stays (capabilities/active-security/README.md) | inquisitor | dropped by owner, msg: "Drop 2, keep 3 (Recommended)" |
