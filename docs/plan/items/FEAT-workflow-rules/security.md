# Security plan: five workflow rules (FEAT-workflow-rules)

Status: approved by the owner on 27/12/2026. No sign-in, role, secret, permission, network service or dependency is added. Who may approve, accept or merge does not change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Architecture file to the approved plan | Elevation of privilege: a changed or invented review line gives a sensitive slice less checking | Copied word for word, nothing added when there is none; the owner sees it before approving; `review-scope.sh` still sends protected paths back to per task | T1: AC-1 | open (planned) |
| GitHub results to the close | Tampering: a failed, missing or old result is taken as a pass, or the protected files exception hides another failure | Only the latest commit counts; anything unread stops the close; the exception covers only the `check` job of `PR check` with a complete log; the owner is shown the protected paths, and must accept each deleted, shortened or weakened test file by path | T1: AC-3 | open (planned) |
| Build record to the pull request | Repudiation: code is pushed for merging with no record of its reviews | No push to an open pull request before the row is committed | T1: AC-2 | open (planned) |
| Findings, plans and check logs to the agent | Tampering: text in them is followed as an instruction or taken as approval | Both new rules call it data; the owner's own answer is still needed | T1: AC-3, AC-4 | open (planned) |

Residual: these are instructions, not controls. The plan gate, the pull request checks and the owner's merge stay as the controls.
