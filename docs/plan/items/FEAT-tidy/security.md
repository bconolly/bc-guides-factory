# Security plan: clear the S50 list (FEAT-tidy)

Draft, 25/12/2026. No sign-in, role, secret or dependency is added. T1 adds one workflow with a read-only token and no secrets. Authentication, authorisation and roles are unchanged from the shared `security.md`.

The main rule: no check gets weaker, and what a check skips today it reports.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Pull request to main | Elevation of privilege: a changed plan or marker is merged without the owner | The job `check` fails it. The owner makes the job required, and only an admin can bypass | T1: example pull requests that change each file (AC-1); the owner's setting is checked by hand | open (planned) |
| Pull request to the check itself | Tampering: a pull request changes the check that judges it | `pull_request_target` runs the base branch's copy and only reads the head as git objects. `.github/` and `template/.github/` changes are reviewed by the owner | T1: `check.yml` is compared byte for byte with the template (AC-1) | mitigated |
| Tracked file to a reader | Tampering: hidden characters hide text from a reviewer | CI runs the template's script over the repo | T1: a planted character fails the step's command (AC-2) | mitigated |
| Unattended run to item markers | Elevation of privilege: a run approves its own plan | Start refused when `items` exists; edit denies; the gate and `autonomous/check.sh` as today | T2: each state of `items` (AC-3) | mitigated |
| Records to the harness guard | Repudiation: a mistyped base, a repeated id or a hidden row moves or hides a change | Each is reported with file and line | T3: one planted fault each, and the property (AC-4, AC-5, AC-6) | open (planned) |
| Records to the SRE report | Repudiation: a record is skipped, or too many make the report unreadable | Odd letter case is a fault; higher limit, still with the 60 second limit | T4 (AC-7) | open (planned) |
| Records to the deferred check | Repudiation: a skipped record hides an unfinished task | Exit 2 and the path | T5: deep and unreadable folders (AC-8) | open (planned) |
| Linked root files to a skill command | Tampering, Information disclosure: a link is read or deleted through | Link check first, in the same command | T5: the documented commands are run against links (AC-9) | open (planned) |
| Owner's environment to grading | Information disclosure: a reserved or proxy value reaches the builder's code | The name is left out; only the name is printed | T7: property, and a value marker that must not appear in the output (AC-11) | open (planned) |

## Limits

- A required check does not stop an admin. An agent that holds the owner's token could bypass it; agent sessions are only denied the merge commands.
- `check` protects `plan.md` and `APPROVED`. It passes a change to an item's `intent.md` (ran). The plan gate notices a changed shared file, not a changed item `intent.md`.
- Until the owner allows `pull_request_target` for `check.yml`, `check` does not start here, so it protects nothing. If the job is required while it is blocked, it never reports and pull requests wait for the owner's bypass (expected, not tried).
- Whether GitHub enforces the rule was not tested. That needs the owner's setting.
- The edit denies cover Claude's edit tools, not a shell command in the sandbox. For that, the run relies on the gate and on `autonomous/check.sh`.
- A reviewer can ignore a rule. A pinned sentence proves only that the words are there.
- Left as they are, as the owner agreed on 26/12/2026 (`intent.md`, answer 3): the race in `records.py`, which needs another process writing to the project, and the unlimited /tmp while grading.
