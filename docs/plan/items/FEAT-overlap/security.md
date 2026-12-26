# Security plan: overlap warning

Item: `FEAT-overlap`. Text on another branch is untrusted, even in the owner's own repo.

## Authentication

No sign-in. `git fetch` uses the login the clone already has. The item adds no secret.

## Authorisation

The check gives no permission. Only the owner's own message or card click in the session answers the overlap card or the approval question. They are two separate questions.

## Roles

- Owner: chooses wait or go ahead, approves, pushes, and runs any `git merge`.
- Agent: fetches, runs the script, asks, and records the answer.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Other branch to script | Spoofing: a branch claims another item's id, or a marker names the wrong branch | The existing branch rule and id pattern apply. The result is only a wrong warning, because the gate never reads it | T2: shared branch and marker cases | open |
| Other branch to script | Tampering: plan text or a file name is run as a command | Text is only compared. No `eval` and no glob expansion. Branches are read by commit hash, paths are quoted, links are not followed | T2: hostile names and linked plans | open |
| Script to agent | Tampering: plan text gives the agent instructions | Prose is never printed. Only ids, dates, fixed text and plain ASCII paths up to 200 characters are. A path can still spell words, so the skill says the output is data | T2: property test on the output. T3: static check | open |
| Marker text to temporary folder | Tampering: a marker or id writes outside the folder | Only ordinary files, only ids that match the id rule, in a fresh `mktemp -d` folder that is removed on exit | T2: hostile ids | open |
| Owner to record | Repudiation: nobody knows why two items went ahead | A dated line with the owner's words. A Bash command could still forge it, as with other records | T3: record test | open |
| Other branch to screen | Information disclosure | Only file names are shown, from branches this clone can already read. File contents are never printed | T2: output test | open |
| Other branch to script | Denial of service: a huge plan or thousands of branches | A plan over 1 MB and a cell of over 200 files are unreadable. No limit on branches: the time is measured | T2: limits, and the recorded time | open |
| Script to gate | Elevation of privilege: a "none found" result is taken as approval | The script writes no marker, no hook reads it, and approval still needs its own yes | T3: static check. The gate and settings are not in the diff | open |

Status is one of: mitigated, accepted by you, or open. All are open until their task is done.
