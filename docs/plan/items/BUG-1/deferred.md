# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FIX-1-code-4 | FIX-1 | the README says marks lost from a cut record are lost "in the same way", but an uninstall can then remove a seed file that is still the placeholder; add one sentence (capabilities/active-security/README.md:31) | commissar | open |
| FIX-1-sec-3 | FIX-1 | rec_usable in the test repeats record_usable from install.sh, so the two must be kept in step; they agree today (tests/active_security_test.sh) | inquisitor | open |
| FIX-1-sec-4 | FIX-1 | the README says installing over an unusable record marks files as yours, which includes a record behind a link, where no mark is stored; files are still kept while the link stays (capabilities/active-security/README.md) | inquisitor | open |
| FIX-1-sec-5 | FIX-1 | no fixed check catches an installer whose install replaces an edited file when a usable record has no line for it; the random test caught it in 1 of 5 seeds; add an install variant beside the lost_then_dropped check (tests/active_security_test.sh) | inquisitor | open |
| FIX-1-sec-6 | FIX-1 | no check fails if a newly shipped file has no line in released.sha256 and the installer reads no known hash as unedited; cannot happen with the current list (tests/active_security_test.sh) | inquisitor | open |
