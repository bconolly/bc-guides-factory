# Security plan: one approval per feature (FEAT-one-approval)

Status: approved by the owner on 30/12/2026. No sign-in, role, secret, network call or dependency is added. This removes a control the owner chose on 20/12/2026, so the first row needs the owner's acceptance.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Shared design files to every item | Tampering: an agent changes the shared intent, architecture or security file part way through a feature, and code goes on being built. Replaces the shared row "Parallel items: shared plan files to every item" | The close shows the owner the whole diff of those files against `main` and needs a yes. The pull request shows it too. Nothing stops code before the close | T2: AC-3, AC-4 | accepted by the owner, 30/12/2026: "Approve the plan" |
| Edit request to the plan gate | Elevation of privilege: dropping the second marker opens code with no approved plan | The item's marker is still checked for branch, id and plan hash. Links, a detached HEAD, a bad id and a missing helper are still refused. A root marker alone opens nothing | T1: AC-1, AC-2 | open (planned) |
| Agent to the close record | Spoofing, Repudiation: the agent writes the `design accepted` line without a yes | The skill takes only the owner's own message or card click and quotes it. The line is in the pull request the owner merges. A written rule, not a control, as the marker write is today | T2: AC-3, AC-4 | open (planned) |
| `main` to an open feature | Tampering: a merge joins two approved designs into text nobody approved. Changes the shared row "Cloud merge: Merge to the plan gate" | A conflict in a design file removes the line, so the close check fails until a new yes. A merge with no conflict is not asked about, and shows in the pull request | T2: AC-5 | open (planned) |
