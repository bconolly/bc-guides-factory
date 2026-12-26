# Plan

## Intent

Item `FEAT-ci-guards`, slice S52. It covers the 21 open review notes on the CI and guard tests: 16 to fix in four tasks, and 5 closed without a fix. A fifth task, added on 26/12/2026, shares the tests more evenly between the CI jobs. The draft was approved by the owner on 25/12/2026; apart from the wording of S52-T4 and the new S52-T5, its tasks and limits are unchanged here.

## UX and acceptance criteria

No screen changes.

- AC-196: Each fault named in the notes of tasks 1 to 3 makes at least one check fail, shown first against the old code.
- AC-197: The guard names the same task as before for every commit on main, and its generated merge test passes for 20 different starting numbers.
- AC-198: A comment with "uses" only inside a longer word is accepted. Every unpinned or disguised `uses:` line refused today is still refused.
- AC-199: No check is removed or weakened, and the slowest CI test job stays under 480 seconds.

## Architecture

No change to the design. Decisions are in `architecture.md` beside this file.

## Security

No new trust boundary, workflow change or dependency. These tests guard the workflows and the review record, so a wrong fix could let something through. Every task gets both reviews, and the tests for today's refusals stay.

- **Shared files:** S35-T5 and S35-T6 change some of the same test files, and S50 changes the guard. This starts after S50, and takes turns with S35.
- **Not included:** no workflow file changes, no new dependency, nothing deployed.

## Cost

None.

## CI and deployment

No workflow changes. Nothing is deployed.

## Slices and tasks

The notes are in the root `docs/plan/deferred.md` and are closed there. Each changed gate test gets its reasoned row in `docs/harness-changes/FEAT-ci-guards.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S52-T1 | Harness guard | S52 Gaps in the CI and guard tests | AC-196, AC-197, AC-199 | `tests/harness_guard_test.sh`, `docs/harness-changes/FEAT-ci-guards.md`. A tab in a task id can't shift the fields. A merge or an old-dated commit can't hide the first version of a check. One merge rule replaces two. The merge test works with any starting number. Closes S51-T3-sec-2, S22-T2-sec-2, S22-T1-code-3, S51-T3-code-6 | 150 | for generated histories and merges, the same task and verdict as the old rules, except for the faults named |
| S52-T2 | Workflow checks | S52 Gaps in the CI and guard tests | AC-196, AC-198, AC-199 | `tests/_lib.sh`, `tests/ci_test.sh`. "uses" is matched as a whole word, so `# reuses the "cargo" cache` and `# pauses at night` pass. A quoted bracket can't hide an alias. A `.gitattributes` file can't make the tests read a workflow differently from GitHub. One copy of the "why was this refused" check. Closes S23-fix2-code-8, S23-T4-sec-7, S23-fix1-sec-2, S22-T5-code-4 | 140 | for generated comments and `uses:` lines, refused exactly when the line is not a plain pinned one or a comment names `uses` as a word |
| S52-T3 | Tests that can miss a fault | S52 Gaps in the CI and guard tests | AC-196, AC-199 | `tests/{_lib,ci_test,install_test,root_upgrade_test,ask_test}.sh`. The check on the two-part suites catches the missed ways to define a function or switch off a part. `absent` refuses to run without a file or text. The comment table has a fixed expected size. The part check has one copy. A caller's own Ctrl+C handler is tested. Closes S22-T3-code-2, S22-T3-sec-2, S51-T1-sec-3, S51-T2-code-2, S51-T2-sec-3, P1-T7-flaky-1-sec-1 | 170 | n/a: checks on the tests themselves; each named fault is seeded |
| S52-T4 | Wording | S52 Gaps in the CI and guard tests | n/a: wording | `docs/plan/security.md` and the criteria text. Four sentences say exactly what the code does: which CUTOFF values are counted, how a merge at or before the cutoff is judged, what a check first added in two forms needs, and which comments AC-157 refuses. Closes S22-T2-code-4, S23-fix2-code-5 | 10 | n/a: wording |
| S52-T5 | Even test jobs | S52 Gaps in the CI and guard tests | AC-199 | `tests/run-all.sh`, `docs/harness-changes/FEAT-ci-guards.md`. The numbers in `weight()` are set to the average seconds measured in CI, so the five test jobs take about the same time. No test is added, removed or changed | 10 | n/a: numbers only; every suite still runs in exactly one job, checked by the existing tests |

### Closed without a fix

| Note | Why |
|---|---|
| S22-T1-sec-6 | The merge rule can report a harmless merge by mistake. It never lets one through, and copying all of git's merge settings adds more risk than it removes |
| S22-T5-sec-3 | The token tests already cover the output and the clone's git config. The job hands the token to one command with `git -c`, which saves nothing |
| S23-T4-sec-8 | The odd key it accepts can never become an image, container or service |
| S23-fix2-sec-2 | Asks only for a comment. The one caller is in the right order |
| S23-fix2-sec-3 | Asks only for a comment. The option is used in one place |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by card "Approve, and drop the five (Recommended)" for the draft and "Yes, on those terms (Recommended)" for adding it here after the switch, 25/12/2026; S52-T5 and the wording of S52-T4 by card "Yes, update the plan (Recommended)", 26/12/2026
