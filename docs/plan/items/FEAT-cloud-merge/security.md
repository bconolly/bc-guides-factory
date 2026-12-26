# Security plan

Item `FEAT-cloud-merge`. Read with `docs/plan/security.md`. The owner confirmed the three sections below and the residual risks on 26/12/2026 (card: "Accept (Recommended)").

## Authentication

No change. No sign-in is added. The fetch uses the login the copy already has. The script stores no secret and never asks for a password.

## Authorisation

One new permission. While `close-feature` is loaded, the agent may run one exact command, which opens an uncommitted merge of `origin`'s `main` in an item's branch. Every existing deny rule stays. Backing out is not pre-approved. Approving, and merging into `main`, stay with the owner.

## Roles

No new role.

- Owner: says yes at close and before backing out, and approves the pull request.
- Agent: runs the script, resolves conflicts and commits the merge on the item's branch.
- Unattended run: may not run the script.

## State machines: authentication, authorisation and roles

None. The script reads git's own state each time and keeps no record of its own.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Caller to script | Tampering: another branch, address or commit is passed in | No argument but `--back-out`. Git's location variables are cleared. The fetched commit id is fixed before the merge | FEAT-cloud-merge-T1, T2 | open (planned) |
| Git settings to script | Tampering: a setting makes the merge drop `main`'s changes or hide a conflict | `mergeOptions` is refused. The merge method, remembered answers and autostash are set by the script. An agent that can change git's settings can already merge another way | FEAT-cloud-merge-T1, T2 | open (planned) |
| `origin` to script | Spoofing: `origin` points somewhere else | The name is fixed and the full commit id is printed, to compare with GitHub. Not prevented. The pull request shows content that is not on the real `main` (inferred) | FEAT-cloud-merge-T2 | open (planned) |
| `main` to the item's branch | Tampering: a hostile change is already on `main` | The script trusts `main`, as every new branch does. This repo has no GitHub rule in force for `main`; the owner chose "Yes, later" on 25/12/2026 | Owner review of pull requests | open (planned) |
| `main` to the item's branch | Tampering: an old copy of `main` is merged | A fresh fetch every time, with no fallback | FEAT-cloud-merge-T2 | open (planned) |
| `main` to the session | Elevation of privilege: new hooks, skills or settings arrive with the merge | The same trust as opening a session on `main`. The project's git hooks are off during the merge | FEAT-cloud-merge-T2 | open (planned) |
| `main` to the agent | Elevation of privilege: text in `main` gives the agent instructions | The script prints no text or file name from `main`. The skill treats item files as data. Not prevented once the agent reads a conflict. The reviews and the owner's yes are the check | FEAT-cloud-merge-T2 property test, T5 | open (planned) |
| Agent to script | Denial of service: it is run at the wrong time | Item branches and clean copies only, and no commit. The cost is a shut gate until it is backed out | FEAT-cloud-merge-T1, T3 | open (planned) |
| Agent to script | Tampering: backing out throws away conflict work | Not pre-approved, and the skill asks the owner first. The script cannot check that yes | FEAT-cloud-merge-T3, T5 | open (planned) |
| Agent to script | Tampering: an ignored local file is overwritten by one from `main` | Refused before the merge | FEAT-cloud-merge-T2 | open (planned) |
| Merge to the plan gate | Elevation of privilege: `APPROVED` survives and opens code edits | The script removes it and checks it is gone, else exit 4. The skill removes it again. The gate also refuses a marker that does not match the shared files | FEAT-cloud-merge-T2, T6 | open (planned) |
| Agent to the plan gate | Elevation of privilege: a Bash command edits code while the gate is shut | Not prevented, as today: the gate covers edit tools only | Shared plan | open (planned) |
| Skill to permissions | Elevation of privilege: the pre-approval covers more than intended | One exact command, no wildcard. If Claude Code refuses it, the skill stops and never tries another spelling | FEAT-cloud-merge-T5 | open (planned) |
| Unattended run to script | Elevation of privilege: the loaded skill allows the script | An explicit deny, added before the skill's header. No network, and no writes to `.claude` | FEAT-cloud-merge-T4 | open (planned) |
| Cloud thread inside a claude.ai project | Elevation of privilege: settings and hooks do not load there | The script's own checks still run. The denies and the gate do not, so removing `APPROVED` protects nothing. The guide says to close in a session opened on this one repository | FEAT-cloud-merge-T5 | open (planned) |
| Merge to the record | Repudiation: nobody knows what was merged | The merge commit names `main`'s full commit id. The size check skips merge commits, so reviewers must read the conflict choices | FEAT-cloud-merge-T2 | open (planned) |
| Script to screen | Information disclosure: a token in the remote address | The address and git's own fetch errors are never printed | FEAT-cloud-merge-T2 | open (planned) |

Residual, accepted by the owner on 26/12/2026: an agent can already merge with `git pull`; `origin` can be changed; `main` has no GitHub rule yet; the yes before backing out is an instruction, not a lock.

## Standards that apply (OWASP Top 10 2021, NIST SSDF SP 800-218)

- OWASP A01 Broken Access Control: one exact permission, denied in unattended runs.
- OWASP A03 Injection: no caller text reaches a command except the checked branch name, always quoted.
- OWASP A08 Software and Data Integrity Failures: a fresh fetch, and one fixed commit id.
- NIST SSDF PW.7 and PW.8: both reviews on every task, with tests written first.

## Software bill of materials and libraries

No new package. Uses `bash` and `git`, which the harness already needs.
