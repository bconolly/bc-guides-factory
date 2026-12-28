# Security plan: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026. No sign-in, role, secret, permission, network call or dependency is added. Who may approve does not change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Plan to reviewers | Elevation of privilege: a sensitive slice is marked for one review and gets less checking | The owner approves the line; no line means per task; `review-scope.sh` sends protected paths back to per task; both reviewers still see every change | T2: AC-4, AC-5 | open (planned) |
| Changed files to `review-scope.sh` | Tampering: a missing pattern file, bad base, odd file name or untracked file hides a sensitive path | Anything but a clean answer means per task | T2: AC-5 and its property | open (planned) |
| Build record to the owner | Repudiation: a built but unreviewed task looks finished, because the Stop hook ignores `building` | The cell says `waits for slice review`; step 4 refuses to finish a slice with a `building` row; `done` still needs both verdicts | T2: AC-6 | open (planned) |
| Reviewer verdict to `done` | Tampering: a real problem is rated low to avoid a round | Every low finding gets a recorded row the owner sees before the slice closes; second copies of security checks and owner-only files still block | T1: AC-1, AC-2 | open (planned) |
| Resumed slice to reviewers | Repudiation: a partial check after a lost fix round is recorded as a full review | The caller says `full review`; both reviewers work as on turn 1; the count of files is checked | T5: AC-10 | open (planned) |
