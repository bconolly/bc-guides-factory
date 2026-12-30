# Security plan: work table and task-by-task turns (FEAT-work-table)

Status: approved by the owner, 30/12/2026. No sign-in, role, secret, network call or dependency is added. The third row weakens a control, so it needs the owner's acceptance.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Other branches to the work table | Tampering, Spoofing: a plan, record or branch name holds control characters, commands or text that reads as an instruction | Only ids, counts, dates and fixed words are printed. The existing id rule, link checks and name limits apply. Branch content is never run | T2: AC-3, AC-4 | open (planned) |
| Other branches to the work table | Denial of service: a huge or broken record hides an item or hangs the command | The existing size limits cover `progress.md` too. An unreadable item is named, never left out | T2: AC-3, AC-4 | open (planned) |
| A waiting task to the plan gate | Elevation of privilege: the marker stays in place during a task wait, so the gate would allow edits for a waiting task | `--ready` runs before each task and the build stops on `WAITS` or when it cannot tell. The gate itself does not check it | T3: AC-6, AC-7 | open: the owner accepts by approving this plan |
| Agent to the overlap record | Spoofing, Repudiation: the agent writes a `go ahead` or `wait for` line the owner did not give | The skill takes only the owner's own message or card click and quotes it. The line is in the pull request the owner merges. A written rule, as today | T4: AC-8 | open (planned) |
