# Security plan

Item `FEAT-records`. Shared source: `docs/plan/security.md`. No sign-in, roles, secrets, permissions or dependencies are added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Records: agent to the reviewed range | Tampering: an agent commits a false approval row, or deletes a finding | The commissar's blocker is unchanged. The step takes the rows out of the range but leaves them on disk, where the main session reads them as it does today. Residual: a row an agent wrote would no longer be blocked at review, because the step removes it first. So the main session shows the removed difference, and any row or quote added, changed or removed by anyone else stops the task | FEAT-records-T1 (AC-2, AC-4) | mitigated |
| Records: working tree to the record commit | Repudiation: rows are lost while uncommitted | The step changes only the index. The rows are committed at `done`, or by the stop hook if the session stops. Residual: a cloud machine lost in the middle of a review loses the rows not yet committed | FEAT-records-T1 (AC-3) | mitigated |

## Standards that apply (OWASP Top 10 2021, NIST SSDF SP 800-218)

A08 software and data integrity: the record of who approved what.

## Software bill of materials and libraries

No change.
