# Security plan: checks that pass when they should not (FEAT-false-pass)

Status: approved by the owner on 29/12/2026. No sign-in, role, secret, permission, network service or dependency is added. T1 and T2 make existing checks stricter.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Pull request to the merge decision | Tampering: a protected file is changed through a link without the owner's approval | Links on both sides of the change are followed, and a change to such a link is reported | T1: AC-1 | open (planned) |

Residual: someone who can write inside `.git` can still mislead `review-scope.sh` (`FEAT-review-once-T2-sec-8`). The pull request check does not depend on it.
