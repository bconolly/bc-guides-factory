# Security plan

No new trust boundary, workflow change or dependency. These tests guard the workflows and the review record, so a wrong fix could let something through. Every task gets both reviews, and the tests for today's refusals stay.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| A fix to the guard or workflow checks | Tampering: a loosened rule lets a change or an unpinned action through | the old and new rules are compared on real and generated cases, and today's refusals stay | AC-197, AC-198 | mitigated: S52-T1, S52-T2 |
