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

1. List candidates: `bash capabilities/benchmark/mine-tasks.sh [--repo DIR] [--max N] [REV ...]`. It prints one line per candidate commit (base, head, changed test paths) and nothing else. It skips merge commits, the root commit, commits that touch a guard path, and commits with no added or modified test file. It examines at most `--max` commits (default 200). It does not judge whether a commit makes a good task: that is BC's call.
2. BC approves each task with a quote of their own words. Without a quote, the commit is not a task.
3. Write the fixture as `capabilities/benchmark/replay/ET-<n>/` with the three files in `replay/README.md` (`task.env`, `plan.md`, `architecture.md`). Never put code, diffs or tests in it.
4. Run `bash capabilities/benchmark/replay.sh --qualify --task ET-<n>`. It makes no model call. It must exit 0, meaning the check fails at BASE and passes at HEAD. A task that does not qualify is dropped, not edited to fit.
5. Rules that refuse a task: a commit whose diff touches a guard path (`TASK_GUARD_PATHS` in `capabilities/_lib/git-safe.sh`) is refused. Test files (`TEST_PATH_RE`, same file) are laid back from HEAD at grading, so the check must pass on the reference tests, not on the builder's own.

## 3. Split

Run `bash capabilities/benchmark/split.sh` (or give it ids). It prints `id<TAB>set` with train, validation or test, decided by a hash of the id, so adding a task never moves another.

- Precondition: do not start the baseline until the split puts at least one task in train, one in validation and one in test. With only ET-1 to ET-3 it gives ET-1 validation, ET-2 train and ET-3 validation, so the test set is empty, `score --set test` gives 0 runs and `best` stops. If so, stop and report that the task set is too small; do not move a task by hand.
- Under 20 tasks it prints a NOTE to stderr: too small for a holdout (`docs/plan/eval-set-proposal.md` section 5). Say so in the report, and expect that a gain may not rise above the noise.
- The analyst (the session choosing changes) may read train-task run folders only. Validation results are scores, not reading. Test tasks are never read, and no change is written against them. Keep/revert in section 5 is decided on the validation score only. Test-task runs are recorded every round with `record` (they stay in `results.jsonl`), but the test score is not computed during the baseline or the rounds: it is computed once at hand-back and never decides anything, so the test set does not influence tuning (owner decision, 16/12/2026).

## 4. Baseline

1. BC approves the run count for this step. The proposal approves one baseline pass of the Baseline harness ref; the guide asks for 2 so there is a spread, so get that count approved before running. Number runs as `--run $((N*10+K))` for round N, rep K (baseline: 1 and 2; round 3: 31, 32, 33), with `--out <runs>/round-N`. `replay.sh` refuses a run number outside 1 to 999, and refuses if `$EVAL_ROOT/scratch/<task>-<arm>-<run>` or `<out>/<task>-<arm>-<run>` already exists, so a number is never reused. Scratch folders of finished runs stay on disk; leave them (the numbering avoids clashes) and delete one only if BC says so. Do not read the scratch or run folders of validation or test tasks. Replay test-task runs with stdout and stderr discarded, because `replay.sh` prints `grade pass` or `grade fail` on its last line (the cost is still written to `measures.tsv`): `bash capabilities/benchmark/replay.sh ... >/dev/null 2>&1; rc=$?`. Then check `rc` and nothing else: `rc` 0 means the run finished and 3, 4 and 5 are runner outcomes that still leave a run folder, so for any `rc` other than 0, report only the number to BC and do not look in the folder. Other numbers are refusals that spent nothing or aborted. The runner's own failure still surfaces this way, since `replay.sh` exits with the runner's exit status.
2. Run every qualified task twice with `--arm before --harness-ref <Baseline commit> --instrument-ref <HEAD> --run 1` and `--run 2`, one call per run, fresh each time, `--out <runs>/round-0`. The other arguments are as in `replay/README.md`. Test-task runs go with stdout and stderr discarded and the exit code checked (step 1).
3. Record: `bash capabilities/benchmark/hillclimb-state.sh init --dir D --train IDS --validation IDS --test IDS --goal-target pass --reps 3 --harness-ref <Baseline commit> --instrument-ref <HEAD>`, then one `record --dir D --round 0 --task ET-n --rep K --pass 0|1 --cost X|unknown --secs S --harness-ref <Baseline commit>` per run. `--reps` is fixed at init and `record` refuses a rep above it, so init with 3, the largest run count of any round; the baseline records reps 1 and 2 only. Take pass, cost and seconds from the run folder (`grade.txt`, `measures.tsv`: `build_cost_usd`, `wall_secs`). Train and validation runs are recorded the normal way (the analyst may see scores, never validation folders). Test-task runs are recorded by this loop, which prints nothing to the analyst and never opens a test run folder by hand (`grade.txt` has a line `grade: pass|fail|unknown`; `measures.tsv` has `key<TAB>value` lines): `for t in <test ids>; do for k in <reps>; do d=<runs>/round-N/$t-<arm>-$((N*10+k)); g=$(awk '$1=="grade:"{print $2}' "$d/grade.txt"); p=0; [ "$g" = pass ] && p=1; c=$(awk -F'\t' '$1=="build_cost_usd"{v=$2} END{print v}' "$d/measures.tsv"); s=$(awk -F'\t' '$1=="wall_secs"{v=$2} END{print v}' "$d/measures.tsv"); [[ $c =~ ^[0-9.]+$ ]] || c=unknown; [[ $s =~ ^[0-9.]+$ ]] || s=0; bash capabilities/benchmark/hillclimb-state.sh record --dir D --round N --task $t --rep $k --pass $p --cost $c --secs $s --harness-ref <ref> >/dev/null 2>&1 || echo "record failed: $t rep $k"; done; done`. An `unknown` or `fail` grade is recorded as pass 0, an unknown cost stays `unknown` and an unknown time is recorded as 0. Only the `record failed` lines show. An unknown cost stays `unknown`; the script counts it at the cap.
4. Score the pooled baseline with `hillclimb-state.sh score --dir D --round 0 --set validation --write` (the score that decides; `summary.json` in the round folder then holds the validation score). Do not run `score --set test` now: it would show the held-out score to the analyst. Test runs are already recorded. `score` pools every rep, so it cannot give the spread. Get each pass on the validation tasks with `jq -s --argjson ids "$(jq -c .validation_ids D/_state.json)" '[.[]|select(.prompt_id|IN($ids[]))]|group_by(.rep)|map({rep:.[0].rep,runs:length,passes:(map(.grade.pass)|add),pass_rate:((map(.grade.pass)|add)/length)})' D/baseline/results.jsonl`. The spread is the difference between the two validation `pass_rate` values. Per-run guardrails come from the same file (`cost_usd`, `latency_s` per row) and from each run folder's `measures.tsv`.
5. Report the cost per run and the spread. **Then STOP.** BC decides the budget for the rounds from the measured cost. Do not start round 1 without it.
6. From here on, a change counts only if it is larger than the spread between the two baseline passes. Otherwise report "no detectable change". No statistical test is defined.

## 5. The round loop

Each round, in this order:

1. Read failures from train runs only (section 3).
2. Make one change, to one or both of the two allowed files. One idea per round.
3. Commit it on a branch `hillclimb/<dd-mm-yyyy>` (for example `hillclimb/16-12-2026`) with its row in `docs/harness-changes.md`. `tests/harness_guard_test.sh` fails without the row. Run `bash tests/run-all.sh` before committing.
4. Replay at that commit: `--arm after --harness-ref <the round's commit>`, 3 runs per task, a fresh session for each, within the budget BC approved. Test-task replays run with stdout and stderr discarded and the exit code checked, as in section 4 step 1.
5. Record each run with `hillclimb-state.sh record --round N ...` (test-task runs with the silent loop in section 4 step 3), then `score --dir D --round N --set validation --write`. `summary.json` in each round folder holds the validation score only. Never run `score --set test` during the rounds. Keep or revert is decided on the validation score only (`pass_rate` with `--set validation`); the test score is not looked at until hand-back. Limitation: `hillclimb-state.sh best` selects the round by the highest test `pass_rate`, so do not use it to pick the best round. Pick it by validation: `for n in $(seq 0 N); do echo "round $n"; bash capabilities/benchmark/hillclimb-state.sh score --dir D --round $n --set validation; done`, take the highest validation `pass_rate`, then the lower cost per run, then the earlier round (the same tie-break `best` uses). At hand-back, compute the test score once, without `--write`, for the chosen round and the baseline only: `score --dir D --round R --set test`. Compute the test spread the same way as the validation spread in section 4, with `.test_ids` in place of `.validation_ids`, and do not claim a test gain unless it is larger than that test spread.
6. The headline, reported at hand-back, is the share of runs whose `CHECK` passes on the test tasks (`pass_rate` with `--set test`). The keep/revert decision uses the same measure on the validation tasks. Cost, wall time and review turns are guardrails: they must not get worse by more than the baseline spread. Cost and wall time are `cost_usd` and `latency_s` in `results.jsonl` (for cost, run `score --set train` and `score --set validation` only, and divide by runs; without `--set`, `score` pools passes across all sets, test included). `hillclimb-state.sh` does not record review turns: read `rounds` from each run folder's `measures.tsv` (the highest turn number in the scratch `progress.md`, or `unknown`) and take the mean per round, as `replay-summary.sh` does. Run numbers and `--out` follow section 4 (`--run $((N*10+K))`, `--out <runs>/round-N`, `record --round N --rep K`).
7. Keep a round's change only if the validation pass rate rose by more than the validation spread (section 4) and no guardrail got worse. Otherwise revert it on the branch.

Stop when any one holds: 3 rounds in a row with no change larger than the spread, a guardrail got worse, or the approved budget is spent.

## 6. What is fixed

A round must not change any of these. A round that touches one is void and its scores are discarded.

- `code-reviewer`, `security-reviewer`, `judge` and `build-slice`.
- Fixtures, `CHECK` lines and grading (`replay.sh`, `capabilities/_lib/`).
- `capabilities/benchmark/replay/limits.env`.
- Root `.claude/`.

Record `START=$(git rev-parse HEAD)` when the `hillclimb/<dd-mm-yyyy>` branch is created. Check before each round: `git diff --name-only "$START" HEAD` lists only the two allowed files and `docs/harness-changes.md`. (Do not diff against the Baseline commit: the factory has moved on since it and many paths differ.)

## 7. Hand-back

- Never merge. The branch stays for BC, who approves the winning variant.
- Report counts only: tasks, runs, passes and cost, with the baseline spread and the set sizes. Do not claim a gain unless it is larger than the spread.
- Limits to state: replay runs the whole autonomous loop, so the reviewers still affect the score even though their prompts are fixed. With few tasks, a gain may never rise above the spread, and the answer is then "no detectable change". Mining depends on old commits having one check that fails at base and passes at head. None of this has run.
