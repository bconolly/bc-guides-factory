# Security plan: one checked record per feature (FEAT-engine)

Draft for the owner, 25/12/2026. Not approved. It covers only what this feature changes. The shared rows are in `docs/plan/security.md`.

## Authentication

None, as confirmed on 20/12/2026. The engine is a local command with no accounts and no network calls.

## Authorisation

- An agent may start a history, add a task and make the ordinary moves.
- Only the owner's words allow these: accepting findings, a fourth review round, a fourth fix round, accepting or skipping a slice, approving or withdrawing a plan, removing a task, and switching the engine off.
- `done` needs both reviewers to pass the same, current commit, or the owner's acceptance.

## Roles

Owner, developer, code reviewer, security reviewer and judge, with the names in `docs/machines/task.json`. The caller states its role and the engine cannot prove it. The owner accepted this on 20/12/2026. So the engine catches mistakes and leaves a trail. It does not stop a session that lies.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Agent to the engine commands | Tampering: hostile ids, events or text | Strict patterns matched in full, and no shell or evaluation. Owner words come on standard input. A refused call changes no byte | T3, T4: generated hostile input for every argument | open (planned) |
| Agent to the engine commands | Spoofing: a false role | Roles are limited by the table, and owner moves need quoted words. The caller can still lie | T3: every role is refused another role's move | accepted by you (20/12/2026) |
| Engine to the history file | Tampering: a line is edited, removed, reordered or joined | Hash chain, checked in full before each write and by `check` | T2: any single change fails | open (planned) |
| Engine to the history file | Tampering: the whole chain is rewritten with new hashes | CI requires each committed version to begin with the one before. A rewrite before the first commit, or a force push, is not caught | T12: rewritten, shortened and deleted histories fail | open (planned) |
| One item's history to another item | Spoofing: a history copied between folders | The first hash includes the item id | T2 | open (planned) |
| Item folder to the engine | Tampering: a link sends a write elsewhere | Links are refused for the folder and both files. The new copy is made in the same folder and renamed | T2, T6: a link at each place is refused | open (planned) |
| Hand edits to the record | Tampering, Repudiation | `check` at each Stop compares the engine's rows with the history. A Bash edit is caught at the next Stop, not as it happens | T6, T9 | open (planned) |
| Stop hook to the engine | Elevation: a missing, broken or hanging engine lets work pass | The hook blocks, with a 20 second limit that stops the whole process group | T9: each failure blocks | open (planned) |
| Stop hook to the engine | Elevation: deleting the history turns the check off | CI fails on a deleted history. After S3 the hook also blocks an item with rows and no history | T12, T16 | open (planned) |
| Agent to the engine's own files | Elevation: the engine or a table is weakened | They sit in `.claude/`, which the gate refuses to edit and `CODEOWNERS` covers. A test holds the list of owner-only moves. A Bash command can still write there, as for every hook today | T1, and the existing gate tests | open (planned) |
| Engine to git | Tampering: repository settings run a program or change what git shows | Argument lists only. External diff, fsmonitor and replace refs are off, and `GIT_*` variables are cleared. A git failure refuses the move | T5 | open (planned) |
| Approval marker to the history | Repudiation: a marker written without a recorded yes | `check` fails when the marker and the last recorded approval differ | T8 | open (planned; depends on D-3) |
| Notes and quotes to git | Information disclosure: a secret in a committed file | Token-shaped text, keys and signed links are refused on write and when checked. Refusals never print the text | T3 | open (planned) |
| Notes and quotes to an agent that reads the record | Tampering: hidden text gives instructions | Hidden and text-direction characters are refused. Table characters are escaped. The skills treat the record as data | T3, T6 | open (planned) |
| Engine availability | Denial of service: a stuck lock or a very large history | The system drops the lock when the process ends. File size is capped. `repair` and `switched_off` are the ways out | T2, T4 | open (planned) |
| Upgrade to an installed project | Denial of service: work stops on an item already under way | One clear block with its fix. No change for a project with one plan | T15, T16 | open (planned) |
| Reviewed commits check (optional) | Tampering: code added after its review | Every commit must sit inside a reviewed range or touch only the plan. A typed range can still be wrong, and shows in the pull request | T18, T19 | open (planned; depends on D-7) |

Status is one of: mitigated, accepted by you, or open. Rows marked open (planned) become mitigated only when the named test passes.

## Existing rows this would change

In `docs/plan/security.md`, the "State machines" rows describe a database, tables in `docs/machines/` and a rebuild command. The item's close updates them, with the owner's yes to the shared files. Planning changes nothing there.

## Standards

OWASP Top 10 2021: A01 (role for each move), A03 (strict input, no shell), A08 (hash chain, history that only grows), A09 (every move recorded, no secrets). NIST SSDF PS.3 (a committed record of what changed).

## Libraries

Python's standard library, Bash and git. No new package.
