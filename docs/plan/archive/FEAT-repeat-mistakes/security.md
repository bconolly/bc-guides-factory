# Security plan: stop the mistakes that keep repeating (FEAT-repeat-mistakes)

No sign-in, role, secret, permission, network call or dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Notes to the agent that writes code | Tampering: a wrong example spreads a weakness to every project | Each example is compiled and shown to work, and both reviewers check it | T1: AC-5 | open (planned) |
| Private projects to this public repo | Information disclosure: a note carries code or names from a private project | The notes are written fresh and hold no project's name or code | T1: AC-3 | open (planned) |
| Plan to the reviewers | Repudiation: a row without a test name hides a missing test | The row still names its task and AC, and the `inquisitor` still confirms that the test exists before the row is met | T1: AC-1 | open (planned) |
