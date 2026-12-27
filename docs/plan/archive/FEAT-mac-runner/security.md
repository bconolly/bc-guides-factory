# Security plan: unattended runs on a stock Mac (FEAT-mac-runner)

No sign-in, role, secret or new dependency is added. `perl` is already on the host. Authentication, authorisation and roles are unchanged from the shared `security.md`.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Runner to the claude process tree | Elevation of privilege: a process outlives the time cap or an interrupt | Same process group stop, started through `setsid` or `perl`; refuse when neither | AC-1, AC-2 | open (planned) |
| Runner arguments to `perl` | Tampering: an argument or environment variable is read as code | The perl program is a fixed string; the command is passed as arguments to list-form `exec`, with no shell. `PERL5OPT` and `PERL5LIB` are cleared for the helper | AC-1: arguments with shell characters arrive unchanged | open (planned) |
| macOS CI job to the repo | Information disclosure: the job reads a token | Read-only token, no secrets, checkout pinned with credentials not kept | AC-5, `tests/ci_test.sh` | open (planned) |
