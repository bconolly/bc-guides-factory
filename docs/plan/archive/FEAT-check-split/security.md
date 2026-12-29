# Security plan: show weakened tests apart from protected files (FEAT-check-split)

Status: approved by the owner on 29/12/2026. No sign-in, role, secret, permission, network call or dependency is added. The workflow keeps its read-only token.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Pull request to `check.sh` | Elevation of privilege: a pull request turns the protected file check off for itself | The base branch's workflow and script run, and the option is fixed text in the workflow, never taken from the pull request | T1: AC-3, AC-5 | open (planned) |
| `check` to the branch rule | Tampering: the required check gets weaker, here or in a project that upgrades | `check` runs without the option and keeps all three checks | T1: AC-1, AC-5 | open (planned) |
| `tests-and-links` to the owner | Spoofing: green is read as "nothing to review" | `docs/security-checks.md` says that green there means only that tests and links are fine, and that protected files still need reading | T1: AC-6 | open (planned) |
| GitHub results to the close | Elevation of privilege: a close goes on over a red `tests-and-links` that hides a real problem. Changes the shared row "Workflow rules: GitHub results to the close", whose exception covers only `check` | The exception covers that one job of `PR check`, with a complete log, for `tests-unchanged` only and test files the owner accepted by path; an outside link, a submodule or any other failure still stops. A written rule, not a control | T1: AC-7, `tests/template_test.sh` ("close-feature lets tests-and-links fail at close only on tests-unchanged") | open (planned) |
