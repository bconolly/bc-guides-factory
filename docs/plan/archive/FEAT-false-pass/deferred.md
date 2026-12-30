# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-false-pass-T1-code-9 | FEAT-false-pass-T1 | same as sec-7 (template/.github/scripts/check.sh:102) | commissar | dropped by owner, msg: "Move 20, drop those 2 repeats (Recommended)" |
| FEAT-false-pass-T4-sec-6 | FEAT-false-pass-T4 | same as code-1: require the wrapper line to be the last line (template/.claude/skills/build-slice/review-scope.sh:111) | inquisitor | dropped by owner, msg: "Move 20, drop those 2 repeats (Recommended)" |
