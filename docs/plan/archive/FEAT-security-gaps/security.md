# Security plan: close three security gaps (FEAT-security-gaps)

Status: approved by the owner on 29/12/2026, without SG3. No sign-in, role or secret is added.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Commits to this public repo | Information disclosure: a real secret is pushed and nobody notices | gitleaks scans the full history on every pull request and on `main`, with values hidden in the log. It finds a secret after the push, so a hit still means rotating it | T1: AC-1, AC-2 | open (planned) |
| Ignore list to the scan | Tampering: an entry hides a real secret | Entries are single fingerprints, never a path or a rule; a test refuses any other form; the reviewers read each one | T1, T3: AC-2, AC-6 | open (planned) |
| Agent in `armature-monitor` to the computer and the internet | Information disclosure, elevation of privilege: an agent misled by text it reads writes outside the project or sends data out | The template's Bash sandbox, host list and deny rules. MCP servers and hooks still run outside the sandbox | T2, T4: AC-4, AC-7 | open (planned) |
| Upgrade to `armature-monitor`'s files | Tampering: the owner's own edits are lost | Dry run first, a backup of each replaced file, `ci.yml` kept, and a pull request the owner reads | T2: AC-4, AC-5 | open (planned) |
| Agent tool config to a session | Elevation of privilege: a changed or unpinned MCP server or plugin runs with the owner's access | Allowlist with a hash of each entry, and exact versions | parked with SG3 | parked by the owner, 29/12/2026: changes to these files still need the owner's review |
