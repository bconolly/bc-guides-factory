# Security plan: one copy of each check (FEAT-dry)

Status: approved with `plan.md`, 26/12/2026; rows of the tasks dropped on 27/12/2026 are marked. No sign-in, role, secret, permission, network call or dependency is added. Authentication, authorisation and roles are unchanged from the shared `security.md`.

The main rule: no plan gate decision may change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Edit request to the plan gate | Elevation of privilege: moving the shared-files hash or the marker check lets an unapproved edit through | The gate still refuses links, missing files and an empty hash. It clears the new function names before it loads `item-dir.sh`, and refuses if one is missing | T2: old against new gate, below; existing gate checks unchanged (AC-5) | mitigated in T2, 27/12/2026 |
| Item marker to the gate, the close check and the overlap check | Spoofing: one looser reading makes all three accept a wrong marker | The gate's reading, moved as it is. The close check keeps its refusal of odd bytes, and each caller its link test | T7: generated markers through all three (AC-13) | dropped with its task, 27/12/2026: the copies stay as they are |
| Another branch's files to the overlap label | Spoofing: an item whose `plan.md` is a link is shown as approved | Only a regular file's hash is compared. The label never opens the gate | T7: a linked plan with a matching marker (AC-13) | dropped with its task, 27/12/2026: the copies stay as they are |
| Findings record to the findings check | Tampering: with the shared id rule missing, a bad row passes | The check clears an inherited rule, loads the file, and exits 2 if it cannot | T8: missing, empty, broken and inherited rule (AC-14) | dropped with its task, 27/12/2026: the copies stay as they are |
| Skill to the approval answer | Spoofing: an empty or broken gate is read as "approved" | The command must first see the gate refuse a protected file, and needs exit code 0 and no output for a yes | T3: missing, empty, broken and always-allow gates, and no `jq` (AC-2) | mitigated in T3 and T3-fix1, 27/12/2026 |
| Approval command to the marker | Tampering: the marker holds a hash the gate reads differently, or an empty one | One hash form; the hash is taken before the write, so a failure writes nothing | T2, T3: the documented commands are run, then the gate is asked (AC-3, AC-4) | mitigated in T2 and T3, 27/12/2026 |
| Progress record to the Stop hooks | Repudiation: work stops unreviewed because the loader is missing | Both hooks block and name the file | T4: missing, empty and broken loader, both hooks (AC-6) | dropped with its task, 27/12/2026: the copies stay as they are |
| Branch name to a skill command | Tampering: a hostile branch name reaches a command | `check-links.sh --branch` refuses it; skills never type it | T5: existing hostile-name checks, run against the new wording (AC-7) | dropped with its task, 27/12/2026: the copies stay as they are |
| Bug plan to protected files | Elevation of privilege: a bug fix plans a change to `CLAUDE.local.md` | `bugfix` stops for it; the gate already refuses the edit | T5: names compared across the gate, `bugfix` and `inquisitor` (AC-8) | dropped with its task, 27/12/2026: the copies stay as they are |
| Commit id to a benchmark Git command | Tampering: a value that is not a commit id reaches Git | One function, the same pattern | T6: property (AC-9) | dropped with its task, 27/12/2026: the copies stay as they are |
| Root `.claude/` copies | Tampering: the installed copy differs from the reviewed one | Byte comparison in tests, now for Markdown as well as scripts; owner acceptance per task | T1 (AC-12), T2 and T3 (AC-11) | mitigated in T1, T2 and T3, 27/12/2026 |

## How "no gate decision changes" is proved

1. Existing gate checks in `tests/hooks_test.sh` pass, with no assertion edited, removed or skipped. The reviewers check the diff for this.
2. For T2, a throwaway script runs the gate from the task's base commit and the new gate side by side on generated projects. Each varies: `items/` (none, folder, file, link, broken link), branch, both markers (right, stale, missing, linked, copied from another item, and with carriage returns, blanks, NUL bytes or missing lines), each shared file (right, changed, missing, linked), and the edited path (code, `docs/plan/`, protected). One difference fails the task. Its output goes in the pull request.
3. The same comparison with `item-dir.sh` missing and empty. A single-plan project must still work without it.
4. A lasting property in `tests/hooks_test.sh` compares the gate with the test's own recipe.

Only T2 touches `plan-gate.sh`.

## Limits

- Approval is still a prose rule, and a Bash command can write a marker, as today.
- An agent can ignore a skill. A pinned sentence proves the words are there, not that they are followed.
- `plan-gate.sh` and the item helper must be upgraded together. A mix refuses edits in item mode; it does not allow them.
- A helper changed to run `exit 0` while it loads ends the hook with no refusal (read, not run). This is so today for `item-dir.sh`, and will be for `item-load.sh`. The gate refuses edits to both, but a Bash command can still make them.
- One copy of the marker line reader stays in the gate, for single-plan projects. The close check and the overlap check keep their own readers too.
