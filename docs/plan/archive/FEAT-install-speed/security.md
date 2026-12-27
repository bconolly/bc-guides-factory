# Security plan

No new trust boundary, secret, permission or dependency. The workflow change is the number of test jobs. The risk is that a check silently stops running, so AC-1 and AC-2 each have a check for that. Both reviews run.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Test suites to the merge decision | Tampering: a part that no job runs, or a copied project that differs from a real install, lets a broken installer pass | every part runs in exactly one job, and the copy is compared with a fresh install | S54-T1 (AC-1), S54-T2 (AC-2) | mitigated: S54-T1, S54-T2 |
