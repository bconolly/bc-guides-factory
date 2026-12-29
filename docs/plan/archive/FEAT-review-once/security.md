# Security plan: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026. No sign-in, role, secret, permission, network call or dependency is added. Who may approve does not change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Plan to reviewers | Elevation of privilege: a sensitive slice is marked for one review and gets less checking | The owner approves the line; no line means per task; `review-scope.sh` sends protected paths back to per task; both reviewers still see every change | T2: AC-4, AC-5 | mitigated: FEAT-review-once-T2, T4: `tests/hooks_test.sh` (review-scope checks), `tests/template_test.sh` |
| Changed files to `review-scope.sh` | Tampering: a missing pattern file, bad base, odd file name or untracked file hides a sensitive path | Anything but a clean answer means per task | T2: AC-5 and its property | mitigated: FEAT-review-once-T2: `tests/hooks_test.sh` (review-scope checks and property); gaps left open: T2-code-7, T2-sec-7, T2-sec-8 |
| Build record to the owner | Repudiation: a built but unreviewed task looks finished, because the Stop hook ignores `building` | The cell says `waits for slice review`; step 4 refuses to finish a slice with a `building` row; `done` still needs both verdicts | T2: AC-6 | mitigated: FEAT-review-once-T2: `tests/template_test.sh` |
| Reviewer verdict to `done` | Tampering: a real problem is rated low to avoid a round | Every low finding gets a recorded row the owner sees before the slice closes; second copies of security checks and owner-only files still block | T1: AC-1, AC-2 | mitigated: FEAT-review-once-T1: `tests/template_test.sh` |
| Resumed slice to reviewers | Repudiation: a partial check after a lost fix round is recorded as a full review | The caller says `full review`; both reviewers work as on turn 1; the count of files is checked | T5: AC-10 | mitigated: FEAT-review-once-T5: `tests/template_test.sh`, wording only; never tried in a real run (T5-sec-9) |
