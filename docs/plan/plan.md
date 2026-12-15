# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved. Slice 8's plan is in `docs/plan/archive/plan-slice-8.md`; slice 8 is parked (Q7) and is re-approved when the owner returns to it.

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
- [x] Plan approved. Evidence: the owner's "Approved" in chat on 11/12/2026, and again on 15/12/2026 for FIX-1 and FIX-2
