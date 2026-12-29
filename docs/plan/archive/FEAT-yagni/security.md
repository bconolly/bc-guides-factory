# Security plan: build only what is needed now (FEAT-yagni)

Status: draft, waiting for the owner's approval. No sign-in, role, secret, permission, network call or dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Pull request to CI | Tampering: taking out the `fsm` job also weakens the rule that a skipped suite must run elsewhere | The same rule stays tested with `harness_guard`. The owner reviews the `test.yml` change | T3: AC-4 | open (planned) |
| Removed helper to kept scripts | Tampering: a safety check that `replay.sh` or `run.sh` relies on goes with the pilot | Only code with no remaining caller is removed; the replay, spend and autonomous suites pass unchanged except where they name a removed file | T5, T6: AC-6, AC-7 | open (planned) |
| Magos to the plan | Elevation of privilege: YAGNI is used to leave out a security control | The line keeps every rule in `CLAUDE.md`, and the STRIDE table and `inquisitor` do not change | T1: AC-1 | open (planned) |
