# Architecture: clear the S50 list (FEAT-tidy)

Checked on 25/12/2026 at commit `d78cd408`. Line numbers are for that commit. "Ran" means tried in a scratch folder; everything else was read. Nothing was run in a real sandbox, on a Mac or in PowerShell.

## The 33 rows

None of the 25 S50 rows is already fixed.

| Row | What the code does today | Decision |
|---|---|---|
| S50-T1-sec-3 | Root `.github/` has no `check.yml` or `check.sh`. The repo's one ruleset has only the deletion and force-push rules, its branch list is empty, and it requires no check. Classic branch protection could not be read (403) | Add both, T1 |
| S50-T7-sec-19 | Root `check-hidden-unicode.sh` is older than the template's, and no workflow here runs either. Both pass on this repo now (ran) | Wrapper and a CI step, T1 |
| S50-T1-sec-2 | `settings.unattended.json:22` and `:71` name only the root marker. Three things already limit the harm, below | Refuse item projects, add edit denies, T2 |
| S50-T2-sec-4 | `progress_bases` (`tests/harness_guard_test.sh:132`) takes 40 hex only, and `resolve_bases` (`:236`) skips a missing commit without a word. No such row here today | Report both, T3 |
| S50-T2-sec-5 | `gate-tests.txt` does not list the three record checks. S35-T5 names the file but does not close this row | Add three lines, T3 |
| S50-T2-sec-6 | `doubled_ids` (`:197`) looks across records only, and the check at `:1013` accepts a repeat inside one. Only `slice` rows repeat here | Refuse a repeated task id, change that check, T3 |
| S50-T3-code-1 | The four checks after `:1223` use `test -z`, so a failure prints only the name. The header lacks both notes | Print the fault, add the notes, T3 |
| S50-T3-sec-1 | Nothing compares a row's task with the file it is in | Look the task up in `docs/plan/items/<id>/plan.md`, T3. An id prefix will not do: FEAT-deferred holds S35 tasks |
| S50-T3-sec-2 | `baseline_of` (`:18`) takes the first Baseline line | Require exactly one, T3 |
| S50-T3-sec-3 | Rows in a comment or code fence count | Refuse comments and fences in these files, T3 |
| S50-T3-sec-4 | `BASE_AT` (`:130`) has no left boundary. Ran: `rebase: <hash>` is read as a base | Boundary in the shared pattern, T3 |
| S50-T6-fix1-code-5 | `prop_lookup` (`:1277`) never compares parsed bases with generated ones | Compare them, T3 |
| S50-T4-code-5 | `records.py:29` stops at 1000 entries and `:427` says folders | 20000, renamed, "files and folders", T4 |
| S50-T4-sec-2 | `records.py:136-151` checks for links, then opens by path | Leave with a reason in the README, T4 (question 3) |
| S50-T4-sec-3 | `records.py:432` matches `progress.md` exactly | Treat another letter case as a fault, T4 |
| S50-T4-sec-4 | `docs/plan/security.md:294` is the general row | Add one row, T4 |
| S50-T4-sec-5 | A row in two records counts twice. `capabilities/sre/README.md` already says so | Leave with a reason, T4 (question 3) |
| S50-T4-fix1-code-4 | `report.py:30` takes no letter, `-flaky-<n>` or `-merge<n>` (ran) | Extend the pattern, T4 |
| S50-T5-fix1-sec-5 | `check-deferred.sh:11` looks one folder down. Ran: a deeper record is skipped | Exit 2, T5 |
| S50-T5-fix1-sec-6 | Same line: `nullglob` makes an unreadable folder look empty (read, not run) | Exit 2, T5 |
| S50-T5-fix1-sec-7 | Ran: an archived unfinished row beats a later `done` row. The first-feature switch already refuses unfinished tasks, except ones the owner removed | Leave with a reason in the skill, T5 (question 3) |
| S50-T6-fix1-sec-8 | `plan-approval/SKILL.md:16` runs `check-links.sh <id>`, which does not look at the root `plan.md` or `security.md`. The root marker delete (`bugfix/SKILL.md:13`, `plan-approval/SKILL.md:27`) has no check. FEAT-dry leaves this row out by name | Check the root files as well, T5 |
| S50-T7-sec-17 | `inquisitor.md:23` starts "Turn 1:" and `commissar.md:15` "Turn 1 also" | Apply to the fix diff on turns 2 to 4, T6 |
| S50-T7-sec-18 | Only `inquisitor.md:23` defines "security check" | Same words in both, pinned equal, T6 |
| S50-T1-code-2 | `tests/_seed.sh:1` uses a fixed default and `test.yml` sets no seed. The guard has its own `GUARD_SEED` (`:815`) | Seed from the run number, T8 |
| T1.10-sec-3 | `grade-env.sh:4` hides /tmp. On a Mac that blocks it instead of giving a private one | State it in the guide, T7 (question 3) |
| T1.10-sec-4 | The private /tmp has no size limit. srt 0.0.83 and 0.0.84 have no option for it | State it in the guide, T7 (question 3) |
| S1-fix1-sec-3 | `setup-ci.sh:15-17` changes a kernel setting for the whole runner. No guide says so | Warn in the active-security README, T7 |
| S1-fix2-sec-2 | The cause is documented. srt is pinned at 0.0.83, with no 26.04 run | Add how to recheck, no canary, T7 (question 4) |
| S1-fix4-code-2 | `replay.sh:222` stops the whole replay for a reserved name; `run-pilot.sh:85` stops early | Leave the name out of grading and say so, T7 |
| S1-fix7-code-5 | Nothing at `replay.sh:343` or in the guide | One sentence in the guide, T7 |
| P2-T3-fix1-code-2, P2-T3-fix1-code-3 | Added on 26/12/2026, after P2 merged. `plan-approval/SKILL.md` and `bugfix/SKILL.md` still give the id without `--item`, so a folder named `--root` would skip the item checks. One half of a test cannot fail | Use `--item`, drop the bare form, fix the test, T5 |

### Where the rows are wrong or out of date
- S50-T1-sec-2 asks for globs in `denyWrite`. srt 0.0.83 skips patterns there on Linux (its README, lines 562 and 585), so they would protect nothing on Linux.
- S50-T1-sec-2 reads as if a run could open the gate for itself. In a project with one plan it cannot. Ran: after a forged item folder and marker, the plan gate refused the code edit it had allowed before.
- S50-T4-sec-5 and S50-T4-sec-4 are already covered in part, by the README and the general row.
- S1-fix4-code-2 is half done: the early refusal in `run-pilot.sh` exists.

## Approach

- **Merge gate (T1).** `check.yml` is a byte copy of the template's, the only form `tests/ci_test.sh` allows. Root `check.sh` is a wrapper that runs the template's script, as `check-commit-size.sh` already does. Ran in a clone: with the wrapper, a changed item `plan.md` failed and a changed `README.md` passed; with plain copies, a change to the root or an item `plan.md` or `APPROVED` failed.
- **It takes the owner to switch it on.** After the merge the owner makes `check` a required job (steps in `docs/security-checks.md`, Merge gate). The pull request that adds `check.yml` does not run it.
- **What it costs in practice.** I ran the template's check on the last 20 merged pull requests: 17 would have failed and needed the owner's bypass, because they change tests, `.claude/`, `.github/`, a plan or a marker.
- **GitHub blocks the trigger (T9).** Since 02/12/2026 GitHub blocks `pull_request_target` in public repositories unless an Actions event policy allows it ([changelog](https://blog.github.com/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/)). Seen here on 26/12/2026: every "PR check" run ended in `startup_failure` with no job. The owner chose to allow it in the settings, for `check.yml` only, over `pull_request`, which runs the workflow file from the pull request, so a pull request could change its own check. T9 writes the steps into the Merge gate section of `template/docs/security-checks.md`, with the labels seen when the owner added the policy here, because GitHub's docs do not give them all. An upgrade adds a guide only where it is missing, so projects that already have this file do not get the new text. The root `docs/security-checks.md` has no Merge gate section and stays as it is.
- **Hidden characters (T1).** A step in the `bash` job runs the template's script over this repo.
- **Unattended runs (T2).** What limits the harm today: `run.sh:131-134` needs an approved root `plan.md`; the gate refuses edits once an item folder appears; `autonomous/check.sh` fails a changed item `plan.md` or `APPROVED` (README line 80). T2 adds a clear refusal at the start and `Edit` denies for item files. It does not deny the folder `docs/plan/items` in the sandbox: srt covers a missing path with an empty folder, which might itself switch the gate to item mode (reasoned from its README, not run).
- **Guard (T3).** New faults print file and line. Archived records stay unedited. If one fails a new rule, the rule names it as a known exception with a reason.
- **Reserved names (T7).** One list stays in `pass-env.sh`. Its `refuse` mode becomes a mode that leaves the name out and prints it. A reserved name still never reaches grading.
- **A seed that already fails (T8).** `tests/active_security_test.sh` draws a new seed on each run. With `PROP_SEED=26965` its property on kept files fails for an ordinary user. The record is damaged, and the running version does not ship the file, so its mark is lost and a later uninstall removes it. AC-112 and `capabilities/active-security/README.md` allow that. T8 stops the test counting such files and changes no installer code. It must be run as an ordinary user, because running as root can hide it.
- **Seeds (T8).** `github.run_number`, not `run_id`, which is too large for the PowerShell seed. Some checks also need a minimum number of cases: by calculation two in `install_test.sh` would fail for about 2.2% and 0.6% of seeds. Those minimums change in the same task, in both twins, or CI becomes unreliable.

### Behaviour that does change
- A pull request here that touches a protected file cannot merge without the owner's bypass, once the owner requires the job.
- `check-deferred.sh` exits 2 in a project with records nested deeper than one folder. It skipped them before. The harness row must say so.
- Replay no longer stops on a reserved name.

## How to run it

n/a

## Order

T1, then T2: they matter most and wait for nothing except the shared files named below. T9 comes next, once the owner has added the policy. Then T3, T4, T5, T6, T7, T8. T4 is independent. T4 adds one row to the shared `docs/plan/security.md`. That makes the root marker stale and blocks code edits for every item until the owner approves the shared files again, so add the row with the next approved change to those files, not on its own.

| Files | Also changed by | Order |
|---|---|---|
| `.github/workflows/test.yml`, `tests/ci_test.sh` (T1, T8) | S35-T5; FEAT-headers S34-T4 and S34-T5 | T1 first, S35-T5 rebases on it, T8 after S35-T5 |
| `tests/ci_test.sh` (T9) | S52 (pull request #211), S35-T5 | Any order, the later one rebases |
| `check.yml`, `check.sh`, `check-patterns.sh` at the root (T1) | An upgrade of this repo adds them: FEAT-headers S34-T5. FEAT-close P2-T4 also upgrades it | Either order. If an upgrade lands first, T1 only swaps `check.sh` for the wrapper |
| `template/.github/scripts/check.sh` (run, not changed, by T1) | S35-T2 | Any order: the wrapper always runs the template's script |
| `capabilities/autonomous/` (T2) | S35-T2 | T2 first |
| `tests/harness_guard_test.sh`, `gate-tests.txt`, `docs/harness-changes.md` (T3) | S35-T5, S35-T8 | T3 after S35-T5, before S35-T8 |
| `docs/plan/security.md` (T4) | S35-T4, S35-T8 | Any order, one new row each, with an approved change to the shared files |
| `plan-approval`, `bugfix`, `check-links.sh`, `tests/{hooks,template}_test.sh` (T5) | FEAT-overlap; FEAT-dry T1, T2, T3, T5 | T5 after all of them |
| `commissar.md`, `inquisitor.md` (T6) | S35-T2, S35-T8 (and FEAT-overlap changes `template_test.sh`) | T6 after all three |
| `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` (T7) | FEAT-dry T3 and T6; S35-T6 (the test) | T7 after all three |
| `RUN-GUIDE.md` (T7) | S35-T8 | T7 after S35-T8 |
| Test suites with minimum counts (T8) | S35-T6 | T8 last |

`setup-ci.sh` belongs to S35-T4 (the srt lock file) and is not changed here.

## Tasks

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

Each row closes with one task:

- T1: S50-T1-sec-3, S50-T7-sec-19.
- T2: S50-T1-sec-2.
- T3: S50-T2-sec-4, S50-T2-sec-5, S50-T2-sec-6, S50-T3-code-1, S50-T3-sec-1, S50-T3-sec-2, S50-T3-sec-3, S50-T3-sec-4, S50-T6-fix1-code-5.
- T4: S50-T4-code-5, S50-T4-sec-2, S50-T4-sec-3, S50-T4-sec-4, S50-T4-sec-5, S50-T4-fix1-code-4.
- T5: S50-T5-fix1-sec-5, S50-T5-fix1-sec-6, S50-T5-fix1-sec-7, S50-T6-fix1-sec-8. Also P2-T3-fix1-code-2 and P2-T3-fix1-code-3, which are closed in `docs/plan/items/FEAT-close/deferred.md`.
- T6: S50-T7-sec-17, S50-T7-sec-18.
- T7: T1.10-sec-3, T1.10-sec-4, S1-fix1-sec-3, S1-fix2-sec-2, S1-fix4-code-2, S1-fix7-code-5.
- T8: S50-T1-code-2. Also makes the test in S33-T3-flaky-1 pass for any seed; only the owner closes that row.
- T9: none.
