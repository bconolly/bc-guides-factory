# Hill-climb guide for the developer agent

For BC, for a later run that BC approves separately. **Do not run any of this until BC approves.** Everything below is unproven: nothing has run for real, no model has been called for it, and nothing has been spent. The method comes from the proposal in `docs/plan/hillclimb-proposal.md` (approved 16/12/2026). The aim is to try changes to `template/.claude/agents/developer.md` and `template/.claude/skills/tdd/SKILL.md` (which the developer preloads) and keep one only if the replay eval tasks show it helps beyond the noise. It is not proof of quality.

## 1. Preconditions

- Status: unproven. Treat every figure as "pilot, not proof".
- Approval: BC approves, in writing, every run that spends money, with its task and run counts. Spend caps, the ledger and the `--approved-by-owner` refusal are as in `replay/README.md` ("Run and qualify") and `replay/limits.env`; this guide changes none of them. Show the plan first with `bash capabilities/benchmark/replay.sh plan --aud-per-usd R --runs-planned N`.
- Baseline harness ref: the `Baseline:` commit in `docs/harness-changes.md`. Arm `before` accepts only that commit.
- Instrument ref: the factory's checked-out HEAD, with no uncommitted change under `capabilities/benchmark` or `capabilities/_lib` (`replay.sh` refuses otherwise).
- `setsid` is needed (util-linux; install it on macOS). Without it replay refuses before any model call.
- Machine and sandbox: the throwaway machine and sandbox prerequisites in `RUN-GUIDE.md` section 1 apply.
- Cost per run is unknown: ET-1 to ET-3 have never been replayed. Nothing here estimates it.

## 2. Make the task set

1. List candidates: `bash capabilities/benchmark/mine-tasks.sh [--repo DIR] [--max N] [REV ...]`. It prints one line per commit (base, head, changed test paths) and nothing else. It decides nothing.
2. BC approves each task with a quote of their own words. Without a quote, the commit is not a task.
3. Write the fixture as `capabilities/benchmark/replay/ET-<n>/` with the three files in `replay/README.md` (`task.env`, `plan.md`, `architecture.md`). Never put code, diffs or tests in it.
4. Run `bash capabilities/benchmark/replay.sh --qualify --task ET-<n>`. It makes no model call. It must exit 0, meaning the check fails at BASE and passes at HEAD. A task that does not qualify is dropped, not edited to fit.
5. Rules that refuse a task: a commit whose diff touches a guard path (`TASK_GUARD_PATHS` in `capabilities/_lib/git-safe.sh`) is refused. Test files (`TEST_PATH_RE`, same file) are laid back from HEAD at grading, so the check must pass on the reference tests, not on the builder's own.

## 3. Split

Run `bash capabilities/benchmark/split.sh` (or give it ids). It prints `id<TAB>set` with train, validation or test, decided by a hash of the id, so adding a task never moves another.

- Under 20 tasks it prints a NOTE to stderr: too small for a holdout (`docs/plan/eval-set-proposal.md` section 5). Say so in the report, and expect that a gain may not rise above the noise.
- The analyst (the session choosing changes) may read train-task run folders only. Validation results are scores, not reading. Test tasks are never read, and no change is written or tuned against them.

## 4. Baseline

1. BC approves the run count for this step. The proposal approves one baseline pass of the Baseline harness ref; the guide asks for 2 so there is a spread, so get that count approved before running.
2. Run every qualified task twice with `--arm before --harness-ref <Baseline commit> --instrument-ref <HEAD> --run 1` and `--run 2`, one call per run, fresh each time. The other arguments are as in `replay/README.md`.
3. Record: `bash capabilities/benchmark/hillclimb-state.sh init --dir D --train IDS --validation IDS --test IDS --goal-target pass --reps N --harness-ref <Baseline commit> --instrument-ref <HEAD>`, then one `record --dir D --round 0 --task ET-n --rep K --pass 0|1 --cost X|unknown --secs S --harness-ref <Baseline commit>` per run. Take pass, cost and seconds from the run folder (`grade.txt`, `measures.tsv`). An unknown cost stays `unknown`; the script counts it at the cap.
4. Score each pass: `hillclimb-state.sh score --dir D --round 0 --set test`. The spread is the difference between the two passes.
5. Report the cost per run and the spread. **Then STOP.** BC decides the budget for the rounds from the measured cost. Do not start round 1 without it.
6. From here on, a change counts only if it is larger than the spread between the two baseline passes. Otherwise report "no detectable change". No statistical test is defined.

## 5. The round loop

Each round, in this order:

1. Read failures from train runs only (section 3).
2. Make one change, to one or both of the two allowed files. One idea per round.
3. Commit it on a branch `hillclimb/<dd-mm-yyyy>` (for example `hillclimb/16-12-2026`) with its row in `docs/harness-changes.md`. `tests/harness_guard_test.sh` fails without the row. Run `bash tests/run-all.sh` before committing.
4. Replay at that commit: `--arm after --harness-ref <the round's commit>`, 3 runs per task, a fresh session for each, within the budget BC approved.
5. Record each run with `hillclimb-state.sh record --round N ...`, then `score --dir D --round N --set test --write`, then `best --dir D`.
6. The headline is the share of runs whose `CHECK` passes on the test tasks (`pass_rate` with `--set test`). Cost, wall time and review turns (`build_cost_usd`, `wall_secs`, `rounds` in `measures.tsv`) are guardrails: they must not get worse by more than the baseline spread.
7. Keep a round's change only if the headline rose by more than the spread and no guardrail got worse. Otherwise revert it on the branch.

Stop when any one holds: 3 rounds in a row with no change larger than the spread, a guardrail got worse, or the approved budget is spent.

## 6. What is fixed

A round must not change any of these. A round that touches one is void and its scores are discarded.

- `code-reviewer`, `security-reviewer`, `judge` and `build-slice`.
- Fixtures, `CHECK` lines and grading (`replay.sh`, `capabilities/_lib/`).
- `capabilities/benchmark/replay/limits.env`.
- Root `.claude/`.

Check before each round: `git diff --name-only <Baseline commit> HEAD` lists only the two allowed files and `docs/harness-changes.md`.

## 7. Hand-back

- Never merge. The branch stays for BC, who approves the winning variant.
- Report counts only: tasks, runs, passes and cost, with the baseline spread and the set sizes. Do not claim a gain unless it is larger than the spread.
- Limits to state: replay runs the whole autonomous loop, so the reviewers still affect the score even though their prompts are fixed. With few tasks, a gain may never rise above the spread, and the answer is then "no detectable change". Mining depends on old commits having one check that fails at base and passes at head. None of this has run.
