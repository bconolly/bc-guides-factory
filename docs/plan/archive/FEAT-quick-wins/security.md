# Security plan: four quick wins (FEAT-quick-wins)

Status: draft, waiting for the owner's approval. No sign-in, role, secret, permission, network call or dependency is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Files, paths and answers to the terminal and `CLAUDE.md` | Tampering: hidden characters change what the terminal or file shows | One helper removes C1 controls and bidi overrides until none is left, in both filters | T1: AC-1, AC-2 and the property | open (planned) |
| Caps to the unattended prompt | Tampering: odd text in a cap becomes an instruction | Only values already checked as numbers are used; anything else is refused before the prompt is built | T2: AC-3, AC-4 | open (planned) |
| Agent to the approval marker | Elevation of privilege: a session approves its own plan | A rule in `CLAUDE.md`. Guidance only: the prompt on the marker command and the plan gate stay as they are | T3: AC-5 | open (planned) |
| Tests to outside services | Information disclosure: the first failing test calls the real address | The fakes rule names the first failing run. Guidance only | T3: AC-6 | open (planned) |

Residual: in auto mode Claude Code can still write the marker with no prompt. The rule makes that less likely and does not block it. The first row takes over the bash part of the shared row "Slice 8: installer output to terminal", updated when this item closes.
