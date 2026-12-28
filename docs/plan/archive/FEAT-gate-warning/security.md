# Security plan: say when the plan gate is off (FEAT-gate-warning)

Status: approved by the owner on 27/12/2026. No sign-in, role, secret, permission, network call or dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Owner's settings to the installer | Elevation of privilege: work starts with no gate and nobody notices | A loud last warning whenever the gate is off; "not checked" when it cannot tell, never "active" | T1: AC-1, AC-3 and the property | open (planned) |
| Installer to the project's files | Tampering: the saved copy overwrites a file or follows a link | Written only when nothing has that name, through the existing write checks; the owner's settings are only read | T1: AC-2 | open (planned) |
| Project's settings to the terminal | Tampering: odd text in the settings changes what the terminal shows | Fixed wording; no text from the settings is printed | T1: AC-2 | open (planned) |

Residual: settings outside the project can still turn hooks off. The first row takes over the shared row "Owner's settings to the installer" in `docs/plan/security.md`, which is updated when this item closes.
