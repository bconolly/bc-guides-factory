# Security plan

No new trust boundary, workflow change or dependency. Replay runs builder code only in the sandbox and spends money only after the owner approves a run; neither changes. Both reviews run.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Replay to the run record | Repudiation: the record leaves out a gate that replay filled in, so a result looks more independent than it was | the record names everything replay staged | S53-T1 (AC-1) | mitigated: S53-T1 |
