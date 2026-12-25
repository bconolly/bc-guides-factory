# Security plan: one copy of each check (FEAT-dry)

Draft, 25/12/2026. No sign-in, role, secret, permission, network call or dependency is added. Authentication, authorisation and roles are unchanged from the shared `security.md`.

The main rule: no plan gate decision may change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Edit request to the plan gate | Elevation of privilege: moving the shared-files hash lets an unapproved edit through | The gate still refuses links, missing files and an empty hash, and refuses if either function in `item-dir.sh` is missing | T2: old against new gate, below; existing gate checks unchanged (AC-5) | open (planned) |
| Skill to the approval answer | Spoofing: an empty or broken gate is read as "approved" | The command must first see the gate refuse a protected file, and needs exit code 0 and no output for a yes | T3: missing, empty, broken and always-allow gates, and no `jq` (AC-2) | open (planned) |
| Approval command to the marker | Tampering: the marker holds a hash the gate reads differently, or an empty one | One hash form; the hash is taken before the write, so a failure writes nothing | T2, T3: the documented commands are run, then the gate is asked (AC-3, AC-4) | open (planned) |
| Progress record to the Stop hooks | Repudiation: work stops unreviewed because the loader is missing | Both hooks block and name the file | T4: missing, empty and broken loader, both hooks (AC-6) | open (planned) |
| Branch name to a skill command | Tampering: a hostile branch name reaches a command | `check-links.sh --branch` refuses it; skills never type it | T5: existing hostile-name checks, run against the new wording (AC-7) | open (planned) |
| Bug plan to protected files | Elevation of privilege: a bug fix plans a change to `CLAUDE.local.md` | `bugfix` stops for it; the gate already refuses the edit | T5: names compared across the gate, `bugfix` and `inquisitor` (AC-8) | open (planned) |
| Commit id to a benchmark Git command | Tampering: a value that is not a commit id reaches Git | One function, the same pattern | T6: property (AC-9) | open (planned) |
| Root `.claude/` copies | Tampering: the installed copy differs from the reviewed one | Byte comparison in tests, now for Markdown as well as scripts; owner acceptance per task | T1 (AC-12), T2 to T5 (AC-11) | open (planned) |

## How "no gate decision changes" is proved

1. Existing gate checks in `tests/hooks_test.sh` pass, with no assertion edited, removed or skipped. The reviewers check the diff for this.
2. For T2, a throwaway script runs the gate from the task's base commit and the new gate side by side on generated projects. Each varies: `items/` (none, folder, file, link, broken link), branch, both markers (right, stale, missing, linked, copied from another item), each shared file (right, changed, missing, linked), and the edited path (code, `docs/plan/`, protected). One difference fails the task. Its output goes in the pull request.
3. The same comparison with `item-dir.sh` missing and empty. A single-plan project must still work without it.
4. A lasting property in `tests/hooks_test.sh` compares the gate with the test's own recipe.

T3 to T6 do not touch `plan-gate.sh`.

## Limits

- Approval is still a prose rule, and a Bash command can write a marker, as today.
- An agent can ignore a skill. A pinned sentence proves the words are there, not that they are followed.
- `plan-gate.sh` and the item helper must be upgraded together. A mix refuses edits in item mode; it does not allow them.
