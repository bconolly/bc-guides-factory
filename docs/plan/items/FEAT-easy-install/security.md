# Security plan

Item `FEAT-easy-install`. Read with `docs/plan/security.md`.

Authentication: none. Authorisation: as for the installers above. Roles: the owner publishes; the person installing approves each install, and runs any upgrade in their own terminal.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Publisher to user | Tampering: a changed plugin | The plugin comes from this repo's `main`, which takes changes only through a pull request with passing tests. Nothing here protects against a stolen publisher account | S48-T1 | open (planned) |
| Chat answers to the shell | Tampering: an answer run as a command | Answers go in a file and are read as text | S47-T1 property test | mitigated (S47-T1) |
| Setup skill to the project | Elevation of privilege: install without consent | User-typed only, shows target and answers | S48-T1 | open (planned) |
| Claude to `.claude/` during an upgrade: installer part | Elevation of privilege: safety rules changed without the user knowing | Dry run. Backup and commit | S47-T3 | mitigated (S47-T3) |
| Claude to `.claude/` during an upgrade: setup skill part | Elevation of privilege: safety rules changed without the user knowing | Setup never runs the upgrade. It shows the dry run and prints the terminal command | S48-T1, S48-T2 | open (planned) |
| Plugin to the computer | Elevation of privilege: code outside the sandbox | No hooks, servers or `bin/`. Updates are [off by default](https://code.claude.com/docs/en/plugins/host-marketplace.md#keep-users-up-to-date) for our marketplace | S48-T1 | open (planned) |


Residual: a stolen publisher account, and a person who runs an upgrade without reading the dry run. No new secret, dependency or workflow.
