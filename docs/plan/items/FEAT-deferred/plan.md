# Plan

Status: S35-T2 to S35-T10 were dropped by the owner on 29/12/2026 ("Drop all 119 and S35 (Recommended)"). None was started, and nothing in this plan is to be built. An item that waits for one of these tasks, such as `FEAT-tidy`, need not wait. The notes they carried are settled in `docs/plan/deferred.md`: 75 dropped, 6 open and 1 planned in `FEAT-false-pass`.

## Intent

Item `FEAT-deferred`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

Seventh intent: clear the deferred list. The owner chose on 23/12/2026 to plan all small findings from S33 (S33-T3 and S33-T4) and to sort the older open ones into ten groups: new work goes in S35, five rows join S31-T2 and S34-T5, GitHub settings are the owner's, and the rest stay open.

## UX and acceptance criteria

- AC-117: Each rule that two shipped checks share has one copy, or a test fails when the copies differ.
- AC-118: Setup stops before reading a secret when it cannot hide typing. A failed or interrupted read never reuses an earlier answer, and the secret is not passed on to other programs.
- AC-119: A new rag install gets a random database password and pinned images, and its ports are reachable from the same computer only. A failed read never replaces an existing `.env`. CI installs `srt` from a lock file with hashes.
- AC-120: Each gap listed for S35-T5 has a case that fails when the gap is put back.
- AC-121: The tests listed for S35-T6 try new generated cases on each run and print the seed, and each fails on the break named in its row.
- AC-122: An ET-8 run that aborts never counts as a pass. `split.sh` works without `sha256sum` or stops with a clear message. A failed state write stops `hillclimb-state.sh`.
- AC-123: Each record or guide named for S35-T8 matches the code and the owner's decisions. The reviewers' instructions say that a finding closed only by documentation is not fixed while it still breaks a criterion as worded.
- AC-138: Auto-update rejects a Rust draft that has no test of its own. The React check stamps an entry only when a passing test really imports it, not when the import is only in a comment or a string.
- AC-139: Each gap listed for S35-T10 has a test that fails when the gap is put back.

## Architecture

S33-T3, S33-T4 and S35: no new part. Fixes stay in the files that hold the rule today (section "Deferred list (S33 follow-up and S35) architecture" of `docs/plan/architecture.md`).

## Security

S33-T3, S33-T4 and S35: four rows in section "Deferred list (S33 follow-up and S35)" of `docs/plan/security.md`, three open (planned) and one accepted. One lock file for `srt`, no new package.

## Cost

- S33-T3, S33-T4 and S35: no paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

S35: S35-T5 pins the `uv` version in `test.yml`, with the matching change in `tests/ci_test.sh`. S35-T2 changes scripts installed into other projects. Not deployed.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: every row `planned in` an S35 task. Before each task, also check that file's `open` rows that name one of the task's files.

Order: S33 first, then S31, S32, S35 and S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33, S32-T3 and S35 may be built before them. S34 comes last, so headers do not collide with other edits. It does not wait for #169, which is parked (owner, 24/12/2026). Each task that changes a gate test adds its row to `docs/harness-changes.md`.

Order T2 to T10. S35-T1 and AC-116 are not used: the owner moved those rows, and two from S35-T5, to S23. Changes to agents and skills go in `template/`, and reach this repo through S34-T5. A task that changes a gate test file adds its reasoned rows to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S35-T2 | One copy of each check rule **[owner]** | S35 Clear the deferred list | AC-117 | `template/.github/scripts/{check.sh,check-commit-size.sh}`, `.github/scripts/check-commit-size.sh`, `capabilities/_lib/git-safe.sh`, `capabilities/autonomous/`, `template/.claude/{agents/code-reviewer.md,hooks/cloud-check.sh}`, `install.sh`, their tests. Closes S10-T3-sec-3, S10-T3-sec-4, S10-T3-sec-5, S10-T3-sec-7, S8.3-T3-code-2, S8.3-T3-sec-4, S8.1-T5-sec-2, S12-T1-sec-4, S15-T7-sec-6, S15-T3-sec-5 | 250 | for generated file names, both readers of the plain-name rule agree |
| S35-T3 | Secrets and answers in setup | S35 Clear the deferred list | AC-118 | `capabilities/_lib/{ask,setup}.sh`, `capabilities/README.md`, `tests/ask_test.sh`, `tests/cap_setup_test.sh`. Closes S16-T2-sec-2, S16-T2-sec-3, S16-T2-sec-4, S16-T2-sec-5, S16-T2-sec-6, S16-T2-sec-8, S16-T3-sec-1, S16-T3-sec-2, S16-T3-sec-3, S16-T4-sec-1, S16-T4-sec-2 | 200 | for generated read failures, the answer is empty and never an earlier one |
| S35-T4 | Safer rag install and locked srt **[owner approves the lock file]** | S35 Clear the deferred list | AC-119 | `capabilities/rag/{install.sh,docker-compose.yml,README.md}`, active-security `setup-ci.sh` and a lock file, `docs/plan/{security,dependencies}.md`, `tests/rag_install_test.sh`. Closes S16-T5-sec-4, S16-T5-sec-5, S16-T5-sec-6, FIX-8-sec-1, FIX-8-sec-2, FIX-8-sec-3, FIX-8-sec-4, FIX-8-sec-5, S1-fix8-sec-1 | 250 | for generated `.env` text, a rewrite keeps every other line |
| S35-T5 | Gaps in the CI guards | S35 Clear the deferred list | AC-120 | `tests/{ci,check_patterns,harness_guard}_test.sh`, `tests/fixtures/gate-tests.txt`, `.github/workflows/test.yml` (uv version), `docs/harness-changes.md`. Closes S22-T1-sec-5, S22-T3-sec-1, S22-T3-sec-3, S22-T4-sec-6, S22-T5-code-1, S22-T5-code-2, S22-T5-code-3, S22-T5-sec-1, S22-T5-sec-2, S22-T6-sec-2, S22-T6-sec-4 | 250 | the existing decoy sweeps, with NUL and token cases added |
| S35-T6 | Tests that can miss a break | S35 Clear the deferred list | AC-121 | `tests/{capabilities,ask,cap_setup,cloud_check,root_upgrade,pr_check,replay}_test.sh`. Closes S16-T1-code-1, S16-T2-code-3, S16-T3-code-2, S16-T4-code-3, S13-T3-code-1, S13-T3-sec-1, S13-T3-sec-2, S13-T3-sec-3, S14-T5-sec-5, S14-T5-sec-7, S14-T5-sec-8, S14-T5-sec-9, S15-T5-sec-2, S15-T7-sec-4, S10-fix2-code-1 | 250 | the generated cases themselves |
| S35-T7 | Benchmark results you can trust | S35 Clear the deferred list | AC-122 | `capabilities/benchmark/{split.sh,hillclimb-state.sh,replay/ET-8/task.env}`, their tests. ET-8 needs a new qualifying run on a machine with `srt`. Closes S9-T2-code-2, S9-T3-sec-5, S9-T7-code-1 | 80 | n/a: exit codes, example tests |
| S35-T8 | Records and guides | S35 Clear the deferred list | AC-123 | `capabilities/benchmark/RUN-GUIDE.md`, `docs/harness-changes.md`, `docs/plan/security.md`, `template/docs/parallel-items.md`, `docs/spikes/s30-shared-brain.md`, `patterns/shared-brain/README.md`, `template/.claude/` skills and agents (with the rule on findings closed by documentation), `install.sh`. Closes S21-T2-code-4, S21-merge1-code-2, S21-merge1-sec-3, S15-fix1-code-4, NM-1-sec-9, S16-T2-code-2, P1-T3-code-13, P1-T3-code-14, S15-T4-sec-1, S30-T4-sec-2, S30-T4-sec-3, S30-fix1-code-5, S30-fix1-sec-3 | 150 | n/a: documents, no logic |
| S35-T9 | Drafts and stamps need a real test | S35 Clear the deferred list | AC-138 | `capabilities/rag/scripts/auto-update.sh`, `capabilities/rag/verify/{react/verify.sh,rust/verify.sh}`, `capabilities/rag/README.md`, `tests/rag_install_test.sh`. Closes S33-T4-sec-4, S33-T4-sec-9, S33-T4-sec-13 | 100 | n/a: exit codes, example tests |
| S35-T10 | Small installer gaps | S35 Clear the deferred list | AC-139 | `capabilities/cap.sh`, active-security `install.sh` and `capability.json`, `capabilities/_lib/plain.sh`, `capabilities/README.md`, their tests. Closes S33-fix2-code-4, S33-fix2-sec-4, S33-fix2-sec-5, S33-fix2-sec-6, S33-fix3-code-6, S33-fix3-sec-5, S33-fix3-sec-6 | 60 | the kept-files property also draws joined lines |

## Deferred acceptance criteria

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
- [ ] Plan approved
