# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved. Slice 8's plan is in `docs/plan/archive/plan-slice-8.md`; slice 8 is parked (Q7) and is re-approved when the owner returns to it. Slice S8.1 is added (15/12/2026): a short follow-up that fixes slice 8's deferred review findings marked "planned in S8.1" in `docs/plan/deferred.md`, before slice 9 (versioning). It adds AC-11 to AC-18 and the `S8.1-T*` rows below; its details are in `docs/plan/architecture.md`, "S8.1". The owner approves S8.1 together with FIX-1 and FIX-2.

## Intent

From `docs/plan/intent.md`, confirmed by the owner on 11/12/2026. Make the harness get out of Claude's way without losing the boundaries. First-pass code quality, security included, is lower than the owner wants, and the rework costs time and money (for example, `/simplify` regularly finds duplicate code). Keep the outcomes (owner approvals, evals and improvement, security, traceability); how they are achieved is open. Affects the owner, installers on upgrade, and this repo. Claude Code only. Nothing is out of scope unless it fundamentally changes what the factory does.

## UX and acceptance criteria

No screens. The owner skipped the UX step on 11/12/2026, and the criteria come from the must-haves and success measures (`docs/plan/ux.md`).

- AC-1: Before any harness change, a baseline for the four success measures is recorded in `docs/evals.md`: findings per task from the reviewers and `/simplify` (duplicate code counted on its own), review turns per task, cost and time per slice, and scores on the tasks in `docs/eval-tasks.md`. The owner approves the eval tasks.
- AC-2: After the change, the same four measures are re-run on the same tasks and recorded beside the baseline. Each is better than the baseline, or the owner accepts the gap in their own words.
- AC-3: Approvals still hold. Code cannot be written before the owner approves the plan, and only the owner's own message or card click accepts a finding, a drop or a slice. The existing tests for these gates pass, and a test that is removed or changed is named, with the reason, in the slice record.
- AC-4: Security still holds. Every change is security-reviewed before it is merged. The deny rules and the sandbox are unchanged or stricter.
- AC-5: Traceability still holds. For every task, the record shows what changed (commits), who approved what, and the review verdicts.
- AC-6: Evals and improvement still hold. Reviewer misses still lead to the eval set. When the model changes, there is also a step that reviews the harness rules for removal and re-runs the eval set.
- AC-7: Every rule, step or agent that is removed or changed is listed in the slice record with its reason.
- AC-8: The changes reach installers on `install.sh --upgrade` and `install.ps1 -Upgrade`, this repo runs the same harness after its own upgrade, and `bash tests/run-all.sh` passes.
- AC-9: Change route, no behaviour change, no test deleted, skipped or weakened, full suite passes, msg: "Yes go ahead". The 25 byte-identical `check()` copies in `tests/*.sh` are replaced by one sourced `tests/_lib.sh`; the `ok`/`FAIL` lines of `bash tests/run-all.sh` are the same before and after. The one differing copy stays as it is.
- AC-10: Change route, no behaviour change, no test deleted, skipped or weakened, full suite passes, msg: "Yes go ahead". `capabilities/_lib/spend.sh` gains a header, its generic helpers `num`, `int` and `show` are renamed with a `spend_` prefix in every caller, and one-line `&&`/`||` chains are split. Covered by `tests/spend_test.sh`, `tests/replay_test.sh` and `tests/autonomous_test.sh`.

S8.1 criteria. Each holds with no check deleted, skipped or weakened, every existing check name kept, every `rust-only:` check present in both `tests/install_test.sh` and `tests/install.tests.ps1` (so `tests/install_parity_test.sh` passes), no new comment line (`scripts/comment-ratchet.sh`), and `bash tests/run-all.sh` passing at the end of the slice.

- AC-11: The installer test suites fail safe and replay. When `mktemp` fails inside `new()` in `tests/install_test.sh`, the whole run stops with a non-zero exit before any later command runs with an empty path (a check with a failing `mktemp` on `PATH` proves it). Every seeded loop in `tests/install.tests.ps1` takes its seed from `PROP_SEED` when set and prints the seed it used, as bash `seed_rng` does; no `System.Random` with a literal seed remains. `tests/install_parity_test.sh` reads each `rust-only:` name up to its own closing quote, so two names that differ only after an apostrophe or a double quote compare unequal.
- AC-12: `install.sh` finds the first `## Project` section outside code fences through one helper, used by both the set-up check and `recorded_stack`, as `install.ps1` does with `Get-ProjectSection`. Existing set-up and stack checks pass unchanged.
- AC-13: Both installers tell "not a git repository" from "git refused". A target whose own folder or any parent folder holds a `.git` that git cannot use is refused by the upgrade's git-status check ("Could not read the git status of this project ...", nothing changed), and a Rust-only file there counts as uncommitted and is kept. The same `rust-only:` and `git:` check names exist in both suites.
- AC-14: `install.ps1` answers (`Ask`) hold no C0 control (newline included), DEL, C1 control or bidi override, removed with the character class of `StripCtl` and no second class. In both installers a recorded `- Stack:` line that is empty after cleaning counts as no Stack line: no offer, and the Rust-only files are skipped as with no Stack line.
- AC-15: A non-interactive PowerShell host (`pwsh -NonInteractive`, no `-RemoveAnswer`) keeps every Rust-only file and removes nothing. A check in `tests/install.tests.ps1` covers it, so STRIDE row 31's claim has a test.
- AC-16: `README.md` and `docs/installer.md` say that the removal answer ignores case and surrounding spaces, that the Windows `kept ... (Rust only, not removed on Windows)` line is printed for each unchanged Rust-only file when a Stack line is recorded, and that "edit `ci.yml`" applies to a Rust stack only. The README check matches the whole skip phrase, so dropping `ci.yml` from the skip list fails it. `docs/plan/security.md` row 36 cites its tests by name, not line number.
- AC-17: Needs the owner's approval of the `.github/workflows` change. `.github/workflows/test.yml` gains a job that runs `pwsh -File tests/install.tests.ps1` on the pinned Ubuntu runner for every pull request, so the PowerShell removal and commit checks (skipped on Windows) run in CI. Both Windows jobs (`test.yml` and `installer-windows-pr.yml`) use one pinned Windows image label, not `windows-latest`. `tests/ci_test.sh` checks the new job (trigger, pinned checkout, dropped credentials, read-only) and that both Windows jobs share one pinned label. STRIDE rows 31, 33 and 34 say where their PowerShell checks run.
- AC-18: A change to `template/.github/scripts/lock-files.txt` (the duplicate counter's and commit-size check's skip list) needs a row in `docs/harness-changes.md` the first time it is reported: it is a harness path in `tests/harness_guard_test.sh`, and its past changes since the Baseline have rows. Any one row naming the path covers later edits and review is the backstop. T2.2's boundary test names it.
- AC-19: Change route, no behaviour change, no test deleted, skipped or weakened, full suite passes (the 10 replay sandbox failures of this container are the known gap), msg: "Approve, change route for FIX-3". `num` and `int` in `capabilities/_lib/spend.sh` are renamed `spend_num` and `spend_int` in every caller, including `capabilities/autonomous/run.sh`; the awk function inside `SPEND_AWK_SHOW` keeps its name. Covered by `tests/spend_test.sh`, `tests/replay_test.sh` and `tests/autonomous_test.sh`. The header comment waits for the owner's comment baseline update and is not in this row.
- AC-20: Finding FIX-1-code-2 is closed: `lib_check_ok` in `tests/harness_guard_test.sh` fails a helper that only runs `exit 0` (a marker is printed after the checks and a fixture covers it), the new fixture fails before the fix, and the full suite passes with the same ok/FAIL lines apart from the added checks.
- AC-21: `docs/plan/security.md` STRIDE row 46 states the residual that the guard's own `check()` is inline, the shared helper is verified by a subshell probe, and a helper that passes the probe but misbehaves on other input is not detected. Text only; `bash tests/run-all.sh` still passes.
- AC-22: Change route, no behaviour change, no test deleted, skipped or weakened, full suite passes (the 10 replay sandbox failures and the 6 rag_install failures of this container are the known gap), msg: "Approve FIX-6, FIX-7 and drop FIX-4-sec-2". `capabilities/benchmark/run-pilot.sh` uses `spend_num "$c" || c=unknown` in place of its inline copy of the `SPEND_NUM_RE` pattern, so the number rule has one definition. Covered by `tests/benchmark_pilot_test.sh` and `tests/spend_test.sh`. Closes deferred FIX-3-sec-1.
- AC-23: `docs/plan/security.md` STRIDE row 46 residual also says that a helper can forge the probe's marker and exit 0 (a combined trap, a saved-fd write, a redefined `[` or `declare`), matching the FIX-4 row in `docs/harness-changes.md`. Text only; `bash tests/run-all.sh` still passes. Closes deferred FIX-4-sec-3.
- AC-24: `capabilities/benchmark/mine-tasks.sh` lists candidate factory commits for new developer eval tasks: each adds or changes a test, touches no `TASK_GUARD_PATHS`, and is printed with its base, head and changed test paths. It writes nothing and makes no model call. Each candidate becomes an ET fixture only after the owner approves it with a quote and `replay.sh --qualify` passes (`docs/plan/hillclimb-proposal.md`, approved by the owner with "Yes" on 16/12/2026).
- AC-25: `capabilities/benchmark/split.sh` assigns each task id to train, validation or test by a hash of the id. The sets are disjoint and cover every task, and adding a task never moves an existing one. Below 20 tasks it prints that the set is too small for a holdout.
- AC-26: `capabilities/benchmark/hillclimb-state.sh` records each round as `vN/` (change, harness ref, per-run rows) with `_state.json`, in the layout the claude-api `build-report-lite.mjs` reads. The headline (share of runs whose `CHECK` passes on test tasks) is recomputed from per-run rows, and a missing cost counts at the cap.
- AC-27: `capabilities/benchmark/HILLCLIMB.md` describes the round loop: failures read from train runs only, one change per round to `template/.claude/agents/developer.md` or `template/.claude/skills/tdd/SKILL.md`, committed on a `hillclimb/<date>` branch with its `docs/harness-changes.md` row, never merged without the owner. Reviewers, judge, `build-slice`, fixtures and grading stay fixed.
- AC-28: A baseline is run only after the owner approves the run count: the Baseline harness ref, every qualified task, 2 passes, with cost per run and spread recorded, then the loop stops for the owner's budget decision.
- AC-29: The ci_test checks for the `pwsh` job refuse a `paths:`, `branches:` or `paths-ignore:` filter that follows a blank or comment line under `pull_request:`, and a job-level `needs:`; the allowlist and strict-mode refusals each have a failing fixture. `no_literal_seed` also catches `[Random]::new(5)` and `New-Object Random 5`. `tests/_seed.sh` is a harness path if a gate suite sources it. The fake-`mktemp` folder in the `new()` check is removed. No check deleted, skipped or weakened.
- AC-30: `git_refused` and `Test-GitRefused` refuse a dangling `.git` symlink and a parent folder whose name ends in a newline, and PowerShell walks the same physical parent chain as bash. The refusal message names the `.git` path found, cleaned. Each case has a check in both suites with the same name.
- AC-31: The `-NonInteractive` check reaches the `Read-Host` throw or states which branch it reaches; the PowerShell suite fails when not on Windows and a removal or commit check prints a skip line; the ESC part of the path-cleaning check is named in STRIDE row 36 as off-Windows only; the root `.github/scripts/check-commit-size.sh` reads `template/.github/scripts/lock-files.txt` instead of its own list; `paths_unrecorded` asks for a reasoned row per task for `lock-files.txt`, or the owner accepts the current rule.
- AC-32: The `pwsh` job timeout is cut to fit its measured run (2m21s on the first run) and the Windows job timeout to fit its measured run (about 17 minutes against 30); `tests/ci_test.sh` checks the new limits. The owner makes `pwsh` a required status check in GitHub branch protection (not in the repository); the task states this and records the owner's answer.
- AC-33: Two mined commits (`009968f6`, `8f43490f`) become eval tasks ET-4 and ET-7: each has a `docs/eval-tasks.md` row (input, criteria, check, source, status) and a fixture `capabilities/benchmark/replay/ET-n/` (`task.env`, `plan.md`, `architecture.md`) whose check fails at BASE and passes at HEAD, and each is approved by the owner with a quote of its commit subject. The other two chosen commits (`1c2e154b`, `267d977d`) are dropped: they fix a helper inside `tests/harness_guard_test.sh`, so the grader's HEAD test overlay already passes at BASE. After the rows land, `split.sh` puts at least one task in each of train, validation and test. Owner chose two tasks on 16/12/2026 (card answer "Accept two, review (Recommended)").
- AC-34: ET-4 is removed (its check gives the same result at BASE and HEAD inside the real `srt` grading sandbox, so `replay.sh --qualify` refuses it), and the commit `8caad25b` becomes eval task ET-8, the test task (the id `ET-8` hashes into the test set in `split.sh`): a `docs/eval-tasks.md` row and a fixture `capabilities/benchmark/replay/ET-8/` whose check fails at BASE and passes at HEAD, shown by `replay.sh --qualify --task ET-8` in the real sandbox. ET-8 is dropped if it does not qualify. Owner choices on 17/12/2026 (card answers "Drop ET-4, mine a test task (Recommended)" and "8caad25b (13/12/2026)").
- AC-35: The scratch project that `replay.sh` builds carries a ticked `Plan approved` line in `docs/plan/plan.md` (written by `replay.sh` after the fixture is copied and before the `docs/plan/APPROVED` hash is taken; the fixture files stay free of it), so the Baseline harness `run.sh` check `plan.md does not tick Plan approved` passes. A test shows the staged plan holds the line, the marker hash matches the staged file, and the fixture folder still holds only its three files. Found on 17/12/2026 when the first real ET-1 replay was refused by that check before any model call. Owner choice: card answer "Fix it, then retry (Recommended)".
- AC-36: The scratch project that `replay.sh` builds passes every gate of the Baseline harness `capabilities/autonomous/run.sh` up to the first model call. A dry run with a fake `claude` and no `--approved-by-owner` shows no `refused:` line before that call. The first such refusal found after AC-35 is `check-owners.sh` ("a criterion has no owner", because the fixture plans carry no AC ids); `replay.sh` stages the AC ids and owner rows it needs in the scratch plan (generated, not in the fixture files, which stay three plain files), before the `docs/plan/APPROVED` hash is taken. Any further gate the dry run finds is fixed the same way in this task. A test shows the dry run reaches the fake `claude` call. Found on 17/12/2026; owner choice: card answer "Replay stages AC ids (Recommended)".
- AC-37: A real replay is not stopped as `GIT-TAMPERED` by entries the sandboxed `claude` itself adds under the scratch project's `.git` (first real run, 17/12/2026: `NOTES_MERGE_WORKTREE`, `config.worktree`, `glab-cli`, `lfs`, `remotes`, `worktrees`, all created the second `claude` started). `replay.sh` changes only how it builds the scratch project, never the Baseline harness `run.sh` or its tamper check. The fix is checked against a fake `claude` that creates those entries, and a real run is the only proof, so the owner approves one real run after the task.

## Architecture

From `docs/plan/architecture.md`, with the owner's decisions Q1 to Q8 (11/12/2026). Full contracts, domains and properties are there.

- Measure first, change, measure again on the same tasks. Eval tasks are replays of finished factory tasks, run unattended in a scratch project outside every repository, audited by a fixed auditor (reviewer and `/simplify` texts at the Baseline commit) and a deterministic duplicate-block counter.
- Q1: scripted task checks on every task (tests, lint, duplicates, tests kept, commit size), specific failures sent back with the existing round cap. Both reviewers per task only when `boundary.sh` reports a protected path; both reviewers once per slice (`<slice id>-review`) before the judge.
- Q2: all agents stay; the developer agent is offered, not mandatory. Q3: the owner upgrades this repo's root copy after each harness slice. Q5: a new duplicate block fails the task, with reasoned exceptions in a boundary-path allowlist. Q6: a plain task's record plus the slice review's verdicts counts for AC-5. Q7: slice 8 parked. Q4 and Q8: 3 factory tasks; A$50 limit for S1 and S4 measuring runs, half per arm, enforced by a spend ledger; S1 measures 3 runs first, then the owner chooses the run count.
- One home per rule: `boundary.sh` (protected paths), `progress-rules.awk` (task states), `spend.sh` and `limits.env` (spend), `check-duplicates.py` (`MIN_LINES`), `claude-run.sh` (Claude environment), `docs/harness-changes.md` (change record), `docs/evals.md` (measures M1 to M4).
- Tiers: owner entry points, runners, pure checks, records. Seams for tests: a fake `claude`, git wrappers, the sandbox, `ARMATURE_EVAL_DIR`. No database; run folders and the ledger are written through temp files and `mv`.

## Security

From `docs/plan/security.md`. No sign-in, one owner role. Eleven unhobbling STRIDE rows, all open (planned) and not yet reviewed by the owner:

- Factory history to replay scratch project, builder code to grading, run diff to fixed auditor, environment to `claude`: T1.4, T1.5, T1.7, T1.8.
- Owner to paid runs (spend): T1.6, T1.7.
- Unreviewed non-boundary code until slice review, progress record, duplicate allowlist: T2.2 to T2.4 (owner's choices Q1, Q5, Q6).
- Deny rules and sandbox unchanged or stricter: T1.2.
- Unattended problem-report stop lines: T3.5.
- Root copy update: T2.7, T3.6, T4.4.

No new dependency. Covers OWASP A01, A03, A05 and A08 and NIST SSDF PW.7, PW.8 and PS.3 as in `security.md`.

## Cost

| Item | Estimate | Source |
|---|---|---|
| Owner's limit for measuring runs, S1 and S4 | A$50, A$25 per arm | Owner, Q4, 11/12/2026 |
| Cap per unattended run | US$5, can overshoot | `capabilities/autonomous/run.sh:14,22` |
| Observed slice cost, for scale | A$9.58 for three tasks (about A$3.19 a task) | `docs/evals.md:93` |
| One replay run, one auditor pass, overshoot size | unknown | Not measured; T1.11 measures the first two |
| T1.1 toy run | at most the owner's cap, outside the A$50 | Owner sets it |
| GitHub Actions minutes | unknown | Not checked |
| Tokens to build S1 to S4 | unknown | Not measured, not part of the A$50 |

## CI and deployment

`.github/workflows/test.yml` keeps running `bash tests/run-all.sh` on every pull request; the new suites (`harness_guard`, `dup_blocks`, `replay`, `spend`, `root_copy`) join it. No CI job calls a real model. The Windows jobs pick up T4.2 through the existing triggers. Nothing is deployed: changes reach projects through `install.sh --upgrade` and `install.ps1 -Upgrade`, and this repo through the owner's own upgrade runs.

## Slices and tasks

The judge scores only the AC ids listed against a task of the slice. There is no app, so the walking skeleton is not needed. Each task is test first; the full description of each is in `docs/plan/architecture.md`, "Slices in build order". Every task that removes or changes a rule, step, agent or test adds its rows to `docs/harness-changes.md` in the same commit.

Dependencies: T1.1 before T1.7. T1.6 before T1.7 and T1.8. T1.10 needs T1.5 to T1.9. T1.11 needs T1.10 and the owner. T1.12 needs the owner's run count (Q8). S2 needs the owner's approval of the baseline. T2.3 needs T2.2. T2.4 needs T2.1 to T2.3. T2.5 and T3.4 need T1.1's answers. T2.7, T3.6 and T4.4 follow their slice's merge. T4.5 needs S3 merged and the instrument ref unchanged.

S8.1 dependencies: S8.1 starts after FIX-1 and FIX-2 are merged, because FIX-1 rewrites the `check()` lines of the same test files. S8.1-T1 (spike) comes first. S8.1-T3 (bash) is directly followed by its PowerShell twin S8.1-T4. S8.1-T6 needs S8.1-T1's answers and the owner's approval of the `.github/workflows` change; if the owner declines, S8.1-T6 shrinks to the STRIDE row wording and `T12-sec-1` and `T1-sec-2` go back to the owner. Slice 9 starts after S8.1 is judged.

| Task id | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|
| T1.1 | S1 | AC-1, AC-6 | `docs/spikes/unhobbling-s1.md` (owner-run spike: audit commands, agent `effort`, `claude -p` cost and model id, one real `run.sh` toy run) | 40 | n/a: findings only |
| T1.2 | S1 | AC-3, AC-4, AC-7 | `docs/harness-changes.md`, `tests/fixtures/gate-tests.txt`, `tests/harness_guard_test.sh`, `tests/run-all.sh`, `docs/evals.md` | 260 | Settings superset check on about 200 seeded generated settings |
| T1.3 | S1 | AC-1 | `template/.github/scripts/check-duplicates.py`, `tests/dup_blocks_test.sh`, `tests/run-all.sh` | 300 | No added lines gives 0; a verbatim copy gives at least 1; white space never changes the count; never raises on binary input |
| T1.4 | S1 | AC-1, AC-4 | `capabilities/_lib/claude-run.sh`, `capabilities/autonomous/run.sh`, `tests/autonomous_test.sh` | 150 | No variable outside the allowlist reaches `claude` (seeded loop) |
| T1.5 | S1 | AC-1 | `capabilities/benchmark/replay.sh`, `capabilities/benchmark/replay/README.md`, `tests/replay_test.sh` | 300 | Scratch object store holds nothing reachable only from commits after the base |
| T1.6 | S1 | AC-1 | `capabilities/_lib/spend.sh`, `capabilities/benchmark/bookkeeping.sh`, `capabilities/benchmark/replay/limits.env`, `capabilities/benchmark/replay.sh`, `tests/spend_test.sh`, `tests/run-all.sh` | 280 | Never allows a run past the arm's share × 0.7 or once the total is reached; row order never matters; unknown rows count at their caps |
| T1.7 | S1 | AC-1 | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 350 | Run folder complete or absent after any exit; an interrupted run's row stays and counts |
| T1.8 | S1 | AC-1 | `capabilities/benchmark/audit.sh`, `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 250 | Counts equal prefixed lines; `measures.tsv` holds only plain characters |
| T1.9 | S1 | AC-1 | `capabilities/benchmark/replay-summary.sh`, `tests/replay_test.sh`, `tests/run-all.sh` | 150 | Independent of folder order; `unknown` never becomes a number |
| T1.10 | S1 | AC-1 | `docs/eval-tasks.md`, `capabilities/benchmark/replay/ET-*/` (3 factory eval tasks, each qualified, approved by the owner with a quote) | 200 | n/a: fixtures and rows |
| T1.11 | S1 | AC-1 | `docs/eval-tasks.md` (owner-run first baseline pass, 3 runs; stop for the run count) | 40 | n/a: records |
| T1.12 | S1 | AC-1 | `docs/evals.md`, `docs/eval-tasks.md` (rest of baseline, `MIN_LINES` choice, owner approves the baseline) | 80 | n/a: records |
| T2.1 | S2 | AC-4 | `template/.github/scripts/check-tests-kept.sh`, `capabilities/autonomous/check.sh`, `tests/autonomous_check_test.sh` | 150 | Same pass or fail as before the move (seeded) |
| T2.2 | S2 | AC-4 | `template/.claude/hooks/boundary.sh`, `template/.claude/agents/security-reviewer.md`, `template/docs/plan/plan.md`, `tests/hooks_test.sh`, `tests/template_test.sh` | 220 | Every listed path reported for add, modify, delete and type change; no other path ever |
| T2.3 | S2 | AC-3, AC-5 | `template/.claude/hooks/progress-rules.awk`, `template/.claude/hooks/progress-check.sh`, `template/.claude/hooks/review-check.sh`, `capabilities/autonomous/check.sh`, `tests/hooks_test.sh` | 350 | `next_ok` on all 25 state pairs; done stays done; round never drops; `checks: pass` refused on a boundary diff |
| T2.4 | S2 | AC-3, AC-4, AC-5, AC-7 | `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/build-slice/task-checks.sh`, `template/.claude/skills/build-slice/review-checks.md`, `template/.github/scripts/check-duplicates.py`, `tests/template_test.sh` | 360 | `task-checks.sh` exits 0 exactly when every check passes |
| T2.5 | S2 | AC-4, AC-5 | `template/.claude/agents/code-reviewer.md`, `template/.claude/agents/security-reviewer.md`, `tests/template_test.sh` | 150 | n/a: prompt text, checked by `template_test.sh` |
| T2.6 | S2 | AC-3, AC-5 | `template/.claude/skills/bugfix/SKILL.md`, `capabilities/autonomous/unattended.md`, `template/.claude/skills/build-slice/finding-stats.sh`, `template/.claude/skills/build-slice/observations.sh`, `tests/hooks_test.sh`, `tests/template_test.sh` | 300 | Finding counts unchanged for an old-format `progress.md` |
| T2.7 | S2 | AC-8 | `scripts/check-root-copy.sh`, `tests/root_copy_test.sh`, `tests/run-all.sh`; then the owner's upgrade | 140 | `same` exactly when every listed file matches |
| T3.1 | S3 | AC-3, AC-7 | `template/CLAUDE.md`, `tests/template_test.sh` | 120 | n/a: text |
| T3.2 | S3 | AC-3, AC-7 | `template/.claude/agents/developer.md`, `template/.claude/skills/tdd/SKILL.md`, `tests/template_test.sh` | 200 | n/a: text |
| T3.3 | S3 | AC-3, AC-7 | `template/.claude/skills/*`, `tests/template_test.sh` | 300 | n/a: text |
| T3.4 | S3 | AC-6, AC-7 | `template/.claude/skills/eval-set/SKILL.md`, `template/docs/eval-tasks.md`, `template/.claude/agents/code-reviewer.md`, `tests/template_test.sh` | 180 | n/a: text |
| T3.5 | S3 | AC-4, AC-7 | `capabilities/autonomous/run.sh`, `capabilities/autonomous/unattended.md`, `tests/autonomous_test.sh`, `tests/template_test.sh` | 150 | Caps in the prompt equal the caps passed to `claude` |
| T3.6 | S3 | AC-8 | none (owner upgrade, records in `docs/plan/progress.md`) | 5 | n/a: owner step |
| T4.1 | S4 | AC-8 | `tests/install_test.sh` | 120 | n/a: end-to-end check |
| T4.2 | S4 | AC-8 | `tests/install.tests.ps1` | 120 | n/a |
| T4.3 | S4 | AC-7 | `README.md`, `docs/installer.md`, `tests/template_test.sh` | 100 | n/a |
| T4.4 | S4 | AC-8 | none (owner upgrade, `ROOT-COPY: same`) | 5 | n/a: owner step |
| T4.5 | S4 | AC-2, AC-3, AC-4 | `docs/evals.md`, `docs/eval-tasks.md` (after-measures beside the baseline) | 80 | n/a: records |
| FIX-1 | BUG-1 | AC-9 | `tests/_lib.sh`, the 25 `tests/*_test.sh` scripts with an identical `check()` | 150 | n/a: change route, same `ok`/`FAIL` lines before and after |
| FIX-2 | BUG-2 | AC-10 | `capabilities/_lib/spend.sh`, callers `capabilities/benchmark/audit.sh`, `bookkeeping.sh`, `replay.sh`, `run-pilot.sh`, `tests/spend_test.sh` | 200 | n/a: change route, `tests/spend_test.sh` unchanged in assertions |
| S8.1-T1 | S8.1 | AC-15, AC-17 | `docs/spikes/s8.1-runners.md` (spike: is `pwsh` on the pinned Ubuntu runner image and here; does `pwsh -File tests/install.tests.ps1` pass on Linux today, with its output; which pinned Windows image labels GitHub offers; each answer with its source) | 30 | n/a: findings only |
| S8.1-T2 | S8.1 | AC-11 | `tests/install_test.sh` (`new()`), `tests/install.tests.ps1` (one seed helper for the four seeded loops), `tests/install_parity_test.sh` (name extraction). Findings T11-sec-1, T8-code-1, T4-code-2 | 90 | Parity names: for seeded name sets holding `'` and `"`, the names read from a bash-quoted suite equal those read from a PowerShell-quoted one (`''` unescaped), and one extra or changed character after a quote never compares equal. Same seed gives the same sequence in the PowerShell helper |
| S8.1-T3 | S8.1 | AC-12, AC-13, AC-14 | `install.sh` (`project_section` helper, git refusal helper), `tests/install_test.sh`. Findings T3-code-2, T5-sec-6 (bash), and the bash twin check of T3-sec-3 | 130 | Seeded CLAUDE.md files (fences, CRLF, repeated `## Project`, missing marker): set-up result and recorded stack equal the old inline awk's output. Seeded folder depths 0 to 4 with an unusable `.git` at a random level or none: refused exactly when a `.git` sits at or above the target and git cannot use it; never "not a repo" when one does |
| S8.1-T4 | S8.1 | AC-13, AC-14, AC-15 | `install.ps1` (`Test-InWorkTree` refusal twin, `Ask`, `Resolve-Stack`), `tests/install.tests.ps1`. Findings T5-sec-6 (PowerShell), T3-sec-1, T3-sec-3, T12-sec-2 | 140 | Seeded strings from a pool of C0, DEL, C1, bidi and printable characters: `Ask` output holds none of the removed class and keeps every other character in order. A Stack value made only of removed characters never sets a recorded stack. The git refusal property of S8.1-T3, same name |
| S8.1-T5 | S8.1 | AC-16, AC-18 | `README.md`, `docs/installer.md`, `tests/install_test.sh` (README and installer.md checks), `docs/plan/security.md` (row 36 citation), `tests/harness_guard_test.sh` (`HARNESS_PATHS`), `docs/harness-changes.md`. Findings T12-code-1, T12-code-2, T12-code-3, T3-sec-4, T1.3-sec-5 | 80 | n/a: documentation and a path list; the README check is shown to fail on a copy of the README with `ci.yml` dropped from the skip phrase |
| S8.1-T6 | S8.1 | AC-17 | `.github/workflows/test.yml`, `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh`, `docs/plan/security.md` (rows 31, 33, 34), `docs/harness-changes.md`, `README.md` (Tests line). Findings T12-sec-1, T1-sec-2. Needs the owner's approval of the `.github/workflows` change before it starts | 60 | n/a: CI configuration. `tests/ci_test.sh` asserts the pwsh job's trigger, runner, pinned checkout, dropped credentials and read-only token, and that both Windows jobs share one label other than `windows-latest` |
| S8.2-T1 | S8.2 | AC-29 | `tests/ci_test.sh`, `tests/install_parity_test.sh`, `tests/harness_guard_test.sh`, `tests/install_test.sh`, `docs/harness-changes.md`. Findings S8.1-T6-code-3, S8.1-T6-sec-2, S8.1-T6-sec-3, S8.1-T2-code-4, S8.1-T2-sec-1, S8.1-T2-sec-2 | 150 | n/a: test guards, each shown to fail on a broken copy first |
| S8.2-T2 | S8.2 | AC-30 | `install.sh`, `install.ps1`, `tests/install_test.sh`, `tests/install.tests.ps1`. Findings S8.1-T3-code-2, S8.1-T3-sec-1, S8.1-T3-sec-2, S8.1-T4-sec-3 | 200 | Seeded folder depths 0 to 4 with a dangling `.git` symlink or a newline-ending parent name at a random level: refused exactly when a `.git` or a dangling link sits at or above the target and git cannot use it, in both installers |
| S8.2-T3 | S8.2 | AC-31 | `tests/install.tests.ps1`, `docs/plan/security.md` (row 36), `.github/scripts/check-commit-size.sh`, `tests/harness_guard_test.sh`, `docs/harness-changes.md`. Findings S8.1-T4-code-6, S8.1-T4-sec-4, S8.1-T6-sec-4, S8.1-T5-sec-1, S8.1-T5-sec-2 | 120 | n/a: test accuracy; the skip guard is shown to fail on a run where git is hidden |
| S8.2-T4 | S8.2 | AC-32 | `.github/workflows/test.yml`, `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh`. Findings S8.1-T6-sec-5, S8.1-T6-sec-6. Needs the owner's approval of the `.github/workflows` change, and the owner's branch-protection step | 40 | n/a: CI configuration |
| FIX-3 | BUG-3 | AC-19 | `capabilities/_lib/spend.sh`, `capabilities/autonomous/run.sh`, `capabilities/benchmark/audit.sh`, `bookkeeping.sh`, `replay.sh`, `run-pilot.sh`, `tests/spend_test.sh` | 150 | n/a: change route, same ok/FAIL lines before and after |
| FIX-4 | BUG-4 | AC-20 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` | 60 | A helper made only of `exit 0`, an empty one and an always-pass one each fail the probe |
| FIX-5 | BUG-5 | AC-21 | `docs/plan/security.md` | 10 | n/a: text |
| FIX-6 | BUG-6 | AC-22 | `capabilities/benchmark/run-pilot.sh` | 5 | n/a: change route, same ok/FAIL lines before and after |
| FIX-7 | BUG-7 | AC-23 | `docs/plan/security.md` | 5 | n/a: text |
| S9-T1 | S9 | AC-24 | `capabilities/benchmark/mine-tasks.sh`, `tests/mine_tasks_test.sh`, `tests/run-all.sh` | 250 | Never returns a commit that touches a guard path; output set independent of input order |
| S9-T2 | S9 | AC-25 | `capabilities/benchmark/split.sh`, `tests/split_test.sh`, `tests/run-all.sh` | 150 | Sets disjoint and covering; adding a task never moves an existing one |
| S9-T3 | S9 | AC-26 | `capabilities/benchmark/hillclimb-state.sh`, `tests/hillclimb_state_test.sh`, `tests/run-all.sh` | 300 | Headline independent of row order; missing cost counts at the cap |
| S9-T4 | S9 | AC-27 | `capabilities/benchmark/HILLCLIMB.md`, `capabilities/benchmark/README.md` | 120 | n/a: prose |
| S9-T6 | S9 | AC-33 | `docs/eval-tasks.md`, `capabilities/benchmark/replay/ET-4/`, `ET-7/` | 100 | n/a: fixtures and rows |
| S9-T7 | S9 | AC-34 | `docs/eval-tasks.md`, `capabilities/benchmark/replay/ET-4/` (removed), `capabilities/benchmark/replay/ET-8/` | 100 | n/a: fixtures and rows |
| S9-T8 | S9 | AC-35 | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh`, `docs/harness-changes.md` (if the guard asks) | 60 | The staged plan always ticks Plan approved and the marker hash matches it |
| S9-T9 | S9 | AC-36 | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh`, `docs/harness-changes.md` (if the guard asks) | 150 | Every fixture's staged plan passes the run.sh gates up to the model call |
| S9-T10 | S9 | AC-37 | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh`, `docs/harness-changes.md` (if the guard asks) | 150 | A fake claude that adds the sandbox's `.git` entries does not make the Baseline run end GIT-TAMPERED |
| S9-T5 | S9 | AC-28 | `docs/eval-tasks.md` (owner-approved baseline run records) | 40 | n/a: a run, not code |

## Deferred acceptance criteria

An acceptance criterion with no task goes here with a written reason, as `- AC-9: reason`. An id with no reason counts as unowned. Review findings go in deferred.md instead.

None.

## Planning gate checklist

- [x] Intent framed through the interview. Evidence: `docs/plan/intent.md`, confirmed by the owner on 11/12/2026
- [ ] UX mocked up. Not done: there are no screens, and the owner chose to skip UX (`docs/plan/ux.md`)
- [ ] Goals and acceptance criteria written from the mockups. Not from mockups: AC-1 to AC-8 come from the must-haves and success measures (`docs/plan/ux.md`), confirmed by the owner on 11/12/2026
- [x] Architecture uses DDD and vertical slices. Evidence: `docs/plan/architecture.md` "Domains and their language" and "Slices in build order"
- [x] SOLID principles applied. Evidence: `architecture.md` "Design notes" (single responsibility per script) and "DRY: one home for each rule"
- [x] ACID transactions wherever there is a data store. Evidence: no database; file-store boundaries in `architecture.md`, "Data stores and transaction boundaries"
- [x] APIs separate the tiers, with logic in the right tier. Evidence: `architecture.md`, "Tiers and the APIs between them" and its Contracts table
- [x] Event driven where more than one domain is involved. Evidence: `architecture.md`, "Events" (five file-record events)
- [ ] Authentication answered, including social logins and MFA. Not for this work: `docs/plan/security.md` answers for slice 8's installers only (10/12/2026). The new replay runner is also local and owner-run, but the owner has not confirmed that
- [ ] Authorisation and roles answered. Not for this work: same as above
- [x] NIST and OWASP guidance applied. Evidence: `security.md`, "Standards that apply"
- [ ] STRIDE table filled in for each trust boundary. Rows exist: eleven unhobbling rows, each with a mitigation, test and status, in `security.md`. Not yet reviewed by the owner
- [x] SBOM kept, and trusted libraries only. Evidence: `security.md`, "Software bill of materials and libraries"; no new dependency in this plan
- [ ] CI security checks in place before PR acceptance. No evidence: `.github/workflows/test.yml` runs the tests and the comment ratchet, but not the hidden-Unicode scan, gitleaks or Semgrep
- [x] Costs considered. Evidence: the Cost table above, each figure sourced or "unknown" with a reason
- [x] CI planned and deployment assessed. Evidence: "CI and deployment" above
- [x] Plan approved. Evidence: S9 (developer hill-climb, `docs/plan/hillclimb-proposal.md`) approved with "Yes" on 16/12/2026; the owner's "Approved" in chat on 11/12/2026; S8.1, FIX-1 and FIX-2 approved with "Yes, approve" on 15/12/2026; FIX-3, FIX-4 and FIX-5 approved with "Approve, change route for FIX-3" on 15/12/2026; FIX-6 and FIX-7 approved with "Approve FIX-6, FIX-7 and drop FIX-4-sec-2" on 15/12/2026; S8.2 (AC-29 to AC-32, S8.2-T1 to T4, including the S8.2-T4 `.github/workflows` timeout change) approved with "Approve (Recommended)" on 16/12/2026
