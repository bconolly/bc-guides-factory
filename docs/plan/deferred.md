# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the judge runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| T1-sec-2 | T1 | `runs-on: windows-latest` is a moving image label; pinning e.g. `windows-2022` would make runs reproducible (.github/workflows/installer-windows-pr.yml) | security-reviewer | open |
| T1-sec-3 | T1 | The `paths` filter means edits to the workflow file itself do not trigger the job; noted as fine for security (.github/workflows/installer-windows-pr.yml) | security-reviewer | open |
| T1-sec-5 | T1 | STRIDE row "Windows PR CI" in docs/plan/security.md still says "open (planned)"; mitigations and tests are in place | security-reviewer | open |
