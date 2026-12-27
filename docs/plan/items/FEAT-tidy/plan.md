# Plan: clear the S50 list (FEAT-tidy)

Status: approved by the owner on 26/12/2026. T9 and AC-15 were added the same day and approved in a second card. AC ids are local to this item; outside its folder write `FEAT-tidy/AC-1`.

## Intent

Close the 25 open rows left by slice S50, 6 older rows that are still true, and 2 left by P2. First: a change to a plan or an approval marker does not block a merge in this repo, and the unattended settings do not name item markers. The owner's answers of 26/12/2026 are at the end of `intent.md`.

## UX and acceptance criteria

No screens. From `ux.md`.

- AC-1: Every pull request to this repo runs the job `check`. It fails a pull request that changes a root or item `plan.md` or `APPROVED`, or another protected file, and passes one that changes none and weakens no test.
- AC-2: CI here fails when a tracked file holds a hidden character, using the template's script. The root copy of that script runs the template's.
- AC-3: The unattended runner refuses to start, and says why, when `docs/plan/items` exists or is a link. Its settings also refuse Claude's edits to any item's `plan.md` and `APPROVED`.
- AC-4: The harness guard names each base in a progress row that is not 40 hex characters or is not in the clone, and each task id that one record holds twice. It reads a base only after a whole `base:` label.
- AC-5: The guard fails, naming file and line, when a harness-changes file has more or fewer than one Baseline line in the main file, a comment or code fence, or an item row whose task is not in that item's plan. The header of `docs/harness-changes.md` states the rules for rows and the folder.
- AC-6: The three checks on this repo's own records are in `tests/fixtures/gate-tests.txt`. The lookup property compares the parsed bases with the generated ones.
- AC-7: The SRE report reads 40 finished features with mockups, says "files and folders" at its limit, and is INCOMPLETE when a record is named in another letter case. It takes ids such as P1-T3a, S9-T1-flaky-1 and S21-merge1. `docs/plan/security.md` has a row for item and archived records.
- AC-8: `check-deferred.sh` exits 2 and names the path when a record lies deeper than one folder, or when `items/` or `archive/` cannot be listed.
- AC-9: The skeleton commands stop on a linked root `plan.md` or `security.md`. Every delete of the root marker starts with the link check.
- AC-10: Both reviewers check copies of a security check on every turn, and both files define "security check" in the same words.
- AC-11: Replay runs when `ARMATURE_PASS_ENV` names a reserved variable: grading leaves it out and says so by name, never by value. The guides state the limits of the sandbox on a Mac, on self-hosted runners and on Ubuntu 26.04, the missing size limit, and the process group.
- AC-12: Each CI run tries new generated cases, prints its seed, and passes for any seed unless there is a defect.
- AC-13: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and each changed harness path has a row.
- AC-14: Every skill command that checks an item uses `check-links.sh --item <id>`, and the script refuses an id given without it. The two halves of the test on option-like ids can each fail.
- AC-15: The Merge gate guide says that GitHub blocks `pull_request_target` by default in public repositories since 02/12/2026, what that looks like on a pull request, and the steps for a policy that allows it for `check.yml` only. A test ties the workflow file and event in those steps to `check.yml`.

## Architecture

Details, evidence and the order of work: `architecture.md`.

- Merge gate: this repo gets the template's `check.yml` and a wrapper for `check.sh`. The owner makes the job required on GitHub.
- Unattended runs stay single-plan only and say so.
- The guard, the SRE report and the deferred check report what they now skip.
- Wording and guides for the rest. No new dependency.
- GitHub blocks the trigger of `check.yml` by default in public repositories, so T1's check does not start until the owner allows it. The guide that ships with the template gets the same steps (T9).

## Security

Nine STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. Agent tokens and CI minutes: unknown. T1 adds one short job to each pull request.

## CI and deployment

T1 adds the workflow `check.yml` and one step to `test.yml`. T8 sets a seed in `test.yml`. `tests/ci_test.sh` compares `test.yml` with expected text, so both tasks change it too. Not deployed. T5 and T6 reach installed projects with their next upgrade; T2, T4 and T7 change capabilities.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder. Each row closes with one task:

- T1: S50-T1-sec-3, S50-T7-sec-19.
- T2: S50-T1-sec-2.
- T3: S50-T2-sec-4, S50-T2-sec-5, S50-T2-sec-6, S50-T3-code-1, S50-T3-sec-1, S50-T3-sec-2, S50-T3-sec-3, S50-T3-sec-4, S50-T6-fix1-code-5.
- T4: S50-T4-code-5, S50-T4-sec-2, S50-T4-sec-3, S50-T4-sec-4, S50-T4-sec-5, S50-T4-fix1-code-4.
- T5: S50-T5-fix1-sec-5, S50-T5-fix1-sec-6, S50-T5-fix1-sec-7, S50-T6-fix1-sec-8. Also P2-T3-fix1-code-2 and P2-T3-fix1-code-3, which are closed in `docs/plan/items/FEAT-close/deferred.md`.
- T6: S50-T7-sec-17, S50-T7-sec-18.
- T7: T1.10-sec-3, T1.10-sec-4, S1-fix1-sec-3, S1-fix2-sec-2, S1-fix4-code-2, S1-fix7-code-5.
- T8: S50-T1-code-2.
- T9: none. It came from the first pull requests after T1 merged.

Before each task, also check that file's `open` rows that name one of the task's files.

One slice, `FEAT-tidy Clear the S50 list`. Order: T1, T2, T9, T3, T5, T6, T7, T8, with T4 at any time. T9 starts once the owner has added the policy here, so the steps are ones that worked. T3 and T5 to T8 wait for tasks in FEAT-dry and FEAT-deferred (S35): see "Order" in `architecture.md`. T4 adds one row to the shared `docs/plan/security.md`. That makes the root marker stale and blocks code edits for every item until the owner approves the shared files again, so add the row with the next approved change to those files, not on its own. A task that passes 400 lines splits and keeps its id with a letter.

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/`, `.github/`, CODEOWNERS or a shared plan file, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task that changes a harness path also adds rows to `docs/harness-changes/FEAT-tidy.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-tidy-T1 | Block merges that change a plan or marker **[owner]** | FEAT-tidy Clear the S50 list | AC-1, AC-2, AC-13 | `.github/workflows/{check,test}.yml`, `.github/scripts/{check,check-hidden-unicode}.sh`, `.github/CODEOWNERS`, `tests/ci_test.sh` | 150 | n/a: a workflow and two wrappers; example pull requests in a scratch repo |
| FEAT-tidy-T2 | Unattended runs and item plans | FEAT-tidy Clear the S50 list | AC-3, AC-13 | `capabilities/autonomous/{run.sh,settings.unattended.json,README.md}`, `tests/{autonomous,autonomous_settings}_test.sh` | 80 | n/a: a fixed list of `items` states (none, folder, file, link, broken link) |
| FEAT-tidy-T3 | Harness guard reports what it skips | FEAT-tidy Clear the S50 list | AC-4, AC-5, AC-6, AC-13 | `tests/harness_guard_test.sh`, `tests/fixtures/gate-tests.txt`, `docs/harness-changes.md` | 320 | for generated records, the parsed ids and bases are the generated ones, and one injected fault is named by file and line |
| FEAT-tidy-T4 | SRE report reads every record **[owner]** | FEAT-tidy Clear the S50 list | AC-7 | `capabilities/sre/project/.github/sre/{records,report}.py`, `capabilities/sre/README.md`, `docs/plan/security.md`, `tests/sre_test.sh` | 160 | for generated task ids with and without a suffix, the report takes the whole id; for generated trees under the limit, every record is read |
| FEAT-tidy-T5 | Deferred check and link checks **[owner]** | FEAT-tidy Clear the S50 list | AC-8, AC-9, AC-13, AC-14 | `template/.claude/skills/build-slice/check-deferred.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, `template/.claude/skills/bugfix/SKILL.md`, + root, `tests/{hooks,template}_test.sh` | 220 | for generated record trees, the check reads every record or exits 2 |
| FEAT-tidy-T6 | Reviewer wording on copied checks **[owner]** | FEAT-tidy Clear the S50 list | AC-10, AC-13 | `template/.claude/agents/{commissar,inquisitor}.md`, + root, `tests/template_test.sh` | 60 | n/a: prose with static checks |
| FEAT-tidy-T7 | Grading: proxy names and sandbox limits | FEAT-tidy Clear the S50 list | AC-11 | `capabilities/_lib/{pass-env,grade-env}.sh`, `capabilities/benchmark/{replay.sh,run-pilot.sh,RUN-GUIDE.md}`, `capabilities/active-security/README.md`, `tests/{replay,benchmark_pilot}_test.sh` | 140 | for generated lists of names, grading gets exactly the exported names that are not reserved |
| FEAT-tidy-T8 | New generated cases on each CI run **[owner]** | FEAT-tidy Clear the S50 list | AC-12, AC-13 | `.github/workflows/test.yml`, `tests/{ci,harness_guard,install,active_security}_test.sh`, `tests/install.tests.ps1`, other suites whose minimum counts fail for some seeds | 120 | the existing properties, run with at least 50 different seeds before merge |
| FEAT-tidy-T9 | The guide covers GitHub's block on the PR check | FEAT-tidy Clear the S50 list | AC-15, AC-13 | `template/docs/security-checks.md`, `tests/ci_test.sh` | 50 | n/a: prose with static checks |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner answered the open questions on cards, 26/12/2026; `intent.md`
- [x] UX mocked up: proposed terminal output, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-15; `ux.md`
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, scripts and text files with no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves and merges protected files; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: nine rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [x] CI security checks in place before PR acceptance: existing CI stays, and T1 adds the `check` job and the hidden-character check; `architecture.md`
- [ ] Costs considered
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: by card "Yes, approve it (Recommended)", 26/12/2026, for code edits on `claude/clever-gauss-yw063s`; the card named T9 as the only new work
