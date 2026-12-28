# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-gate-warning-T1-sec-9 | FEAT-gate-warning-T1 | sh counts as an active command form although the hook is a bash script, and whether the hook works under another sh is not shown (install.sh:957) | inquisitor | open |
| FEAT-gate-warning-T1-sec-11 | FEAT-gate-warning-T1 | matcher names with spaces around them count as active, checked against the installer only and not against how Claude Code matches them (docs/installer.md:23) | inquisitor | open |
| FEAT-gate-warning-T1-sec-12 | FEAT-gate-warning-T1 | a write that fails partway can leave a partial .claude/settings.harness.json, which the next run reports as already there (install.sh, save_new) | inquisitor | open |
| FEAT-gate-warning-T1-sec-13 | FEAT-gate-warning-T1 | older create-only-if-absent writes in up_exclude and put_file sit beside the shared helper save_new (install.sh:765) | inquisitor | open |
