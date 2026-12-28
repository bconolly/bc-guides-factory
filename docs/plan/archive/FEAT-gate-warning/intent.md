# Intent: say when the plan gate is off (FEAT-gate-warning)

Status: approved by the owner on 27/12/2026.

The installer keeps a project's own `.claude/settings.json`. If that file does not start the plan gate, nothing stops code edits before a plan is approved, and the installer says only "Done". Tried on `main` at bdd8e24c on 27/12/2026: a project whose settings held an empty deny list got no warning and no copy of the template's settings.

This is task S32-T1 from `FEAT-installer` (AC-102 and AC-103), moved to its own item. The owner accepted the idea on 23/12/2026 (`docs/plan/safeguards-proposal.md`) and put easy install first on 27/12/2026. Easy install (S48) waits for this task and for S31.

It used to wait for S31 so the change was not written twice, once in `install.sh` and once in `install.ps1`. Here it is written once, in `install.sh`. S31 then replaces `install.ps1` with a small script that runs `install.sh`.

- Affected: anyone who installs or upgrades the harness in a project that already has Claude Code settings.
