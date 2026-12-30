# Security plan: finished pull requests stop looking broken (FEAT-red-checks)

Status: approved by the owner on 30/12/2026. No secret or dependency is added. One read permission is added: `check` may read this repository's Actions runs.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Claude to the approval | Spoofing: Claude approves protected changes as the owner | GitHub refused a cloud session's request to the approval address. No label, comment or file counts as a yes. On the owner's own computer it is a written rule, not a control, as the bypass is today | T2: AC-8 | open: the owner accepts the last part by approving this plan |
| Project settings to `check` | Elevation of privilege: the environment is missing or has no reviewer, so the job goes straight through | `check` needs GitHub's record of an approval in this run, and fails without one | T2: AC-5 | open (planned) |
| `check` to the branch rule | Elevation of privilege: a cancelled or failed run leaves `check` skipped, which GitHub counts as passed | `check` always runs and fails unless every condition holds | T2: AC-4, AC-5 | open (planned) |
| Pull request to `check.yml` | Tampering: a pull request changes the check that judges it, pushes more after the approval, or gets a green `check` from another workflow or another base branch | The base branch's workflow and script run. The approval belongs to one run on one commit, and a new push starts a new run. `check` itself waits, and has another name off the default branch | T2: AC-6 | open (planned) |
| No Mac job on GitHub | Denial of service: a Mac-only fault in the unattended runner reaches `main` unseen | The suites still run on Linux, and can be run on the owner's Mac when needed. Nothing enforces that | T3: AC-1 | open: the owner accepts by approving this plan |
