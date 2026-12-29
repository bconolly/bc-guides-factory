# Harness changes: FEAT-yagni

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | YG1 | FEAT-yagni-T1 | template/.claude/agents/magos.md | changed | Plans only what an acceptance criterion, a `CLAUDE.md` rule or a security control in the plan needs, and lists what it left out. | AC-1 |
| 29/12 | YG1 | FEAT-yagni-T1 | tests/template_test.sh | changed | Adds a wording check for the YAGNI line. No check is removed. | AC-1 |
| 29/12 | YG1 | FEAT-yagni-T2 | template/.claude/agents/magos.md | changed | Says when to use a state machine, to write its table and to name its end states, both those where the outcome is reached and the final ones where it failed or was refused. Replaces the optional lifecycle line. | AC-2 |
| 29/12 | YG1 | FEAT-yagni-T2 | template/.claude/skills/tdd/property-tests.md | changed | Says to try every state with every event. Replaces the "Only legal transitions" line. | AC-2 |
| 29/12 | YG1 | FEAT-yagni-T2 | tests/template_test.sh | changed | The two checks that pinned the old lifecycle line and "Only legal transitions" now pin the new lines in full. No check is removed. | AC-2 |
| 29/12 | YG2 | FEAT-yagni-T3 | .github/workflows/test.yml | changed | Removes the `fsm` job and `ARMATURE_SKIP_FSM` on the `suites` shards, so CI no longer runs the state machine engine. Before this merges, the owner removes `fsm`, and only `fsm`, from the required checks on `main` (Settings, Rules, Rulesets), because the job no longer reports. | AC-4 |
| 29/12 | YG2 | FEAT-yagni-T3 | tests/run-all.sh | changed | Removes the fsm suite from the list, with its weight and its `ARMATURE_SKIP_FSM` skip. The engine is no longer run. | AC-4 |
| 29/12 | YG2 | FEAT-yagni-T3 | tests/ci_test.sh | changed | The rule that a suite the shards skip runs unskippably in its own job is now shown with harness_guard in the bash job: the "fsm job:" checks become "guard job:" checks, which also take over the "bash job: refused with" repeat checks. Removed as only about the `fsm` job or its variable: the job's expected lines and their mutations and sweep, "fsm not skipped", and the fsm skip runs. Hint and ra_without checks use other jobs and suites. The skip property covers the one variable left, with the same case count. Adds a check that test.yml and run-all.sh run no engine suite. | AC-4 |
| 29/12 | YG2 | FEAT-yagni-T4 | tests/fsm_test.sh | removed | The engine's test suite goes with the engine; no job or script has run it since FEAT-yagni-T3. | AC-5 |
| 29/12 | YG2 | FEAT-yagni-T4 | docs/machines/task.json | removed | The task state machine was read only by the engine. | AC-5 |
| 29/12 | YG2 | FEAT-yagni-T4 | scripts/fsm/fsm.sh | removed | The engine's entry point; nothing calls it. | AC-5 |
| 29/12 | YG2 | FEAT-yagni-T4 | scripts/fsm/lint.py | removed | Checked only the engine's machine files. | AC-5 |
| 29/12 | YG2 | FEAT-yagni-T4 | scripts/fsm/fsm.py | removed | The state machine engine is not used. Git keeps the code if it is wanted again. | AC-5 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/replay_test.sh | changed | Takes over, before the pilot suites go, what only they checked about code that stays: each repository config key `git_config_unsafe` flags, what `resolve` and `nested` refuse, the grading check's own `HOME`, `TMPDIR` and empty `CARGO_HOME`, that offline mode allows no network, and the README text on a sandbox that will not start and on `setsid` (it moves from `RUN-GUIDE.md` to the benchmark README, which replay's refusal and `HILLCLIMB.md` now name). No check is removed. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_pilot_test.sh | removed | The pilot runner it tested goes. Its cover of kept `_lib` code is in replay_test, spend_test and autonomous_test. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_guide_test.sh | removed | The run guide goes. Its sandbox and `setsid` text checks moved to replay_test. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/replay_test.sh | changed | Removes the two checks on `run-pilot.sh`'s own `capped` helper, which goes; `proc_stop` with and without a grace period and replay's `stop_child` are still checked. The one-home check for `setsid` no longer lists the removed script, and `pilot_shape` is renamed `grade_folder_shape`. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/run-all.sh | changed | Drops the pilot and guide suites from the list and the pilot's weight. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_evals_test.sh | changed | Removes the six checks that pinned the four pilot rows and the header sentence in `docs/evals.md`; the rows stay as history. Every check of the replay fixtures stays. Adds checks that `benchmark` has no `run` command and that the READMEs name no part of the pilot and say how to call `replay.sh`. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/run-pilot.sh | removed | The pilot runner. Nothing calls it since the `run` command and its suite went. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/RUN-GUIDE.md | removed | The guide to the pilot run. Its text on a sandbox that will not start is in the benchmark README. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/architecture-template.md | removed | Read only by the pilot runner. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_bookkeeping_test.sh | removed | Tested only the pilot's bookkeeping. The `spend.sh` functions it used are tested by spend_test. ET-2 runs this suite from the task's own commits, not from the tree. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_prepare_test.sh | removed | Tested only `prepare.sh`. Its cover of `git_config_unsafe`, `resolve` and `nested` is in replay_test. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/benchmark_hidden_test.sh | removed | Tested only `check-hidden.sh`. `sha256_of`, which it used, is tested by active_security_test. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/run-all.sh | changed | Drops the bookkeeping, prepare and hidden suites from the list, and prepare's weight entry. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/bookkeeping.sh | removed | The pilot's run plan and results log. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/prepare.sh | removed | Built the pilot's builder and hidden folders. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/check-hidden.sh | removed | The pilot's leak check. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/benchmark/tasks.txt | removed | The pilot's list of exercises. | AC-6 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/_lib/sandbox.sh | changed | The refusal when `srt` is not found named `RUN-GUIDE.md`, which goes and was never in a project that `active-security` installs into. It now says what to do without naming a file. The warning not to use `none` is unchanged, and so is the sandbox logic. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T5 | capabilities/active-security/capability.json | changed | Version 0.3.1 to 0.3.2, because the installed `sandbox.sh` changed. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T5 | tests/active_security_test.sh | changed | Adds a check that every file the installed sandbox's messages name is in the installed project. No check is removed. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T6 | capabilities/benchmark/plan-template.md | changed | Cut to a title, one line and the task table header that `replay.sh` reads. The pilot text goes. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T6 | capabilities/benchmark/HILLCLIMB.md | removed | The guide to hill-climbing the techmarine, which is not used. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/replay_test.sh | changed | Removes the check that `HILLCLIMB.md` takes its sandbox prerequisites from the README, as the guide goes. Adds a check that the README says grading on a Mac is untested. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/benchmark_evals_test.sh | changed | The README check now also covers the hill-climb tools and `capability.json`. Adds a check that the plan template is only a title, one line and the header. | AC-8 |
| 29/12 | YG3 | FEAT-yagni-T6 | capabilities/benchmark/hillclimb-state.sh | removed | Kept the state of a hill-climb, which is not used. Git keeps the code. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/hillclimb_state_test.sh | removed | Tested only `hillclimb-state.sh`. The `spend.sh` lock and swap it used are tested by spend_test. ET-7 runs this suite from the task's own commits, not from the tree. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/run-all.sh | changed | Drops the hill-climb state suite from the list, with its weight. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | capabilities/benchmark/mine-tasks.sh | removed | Listed candidate tasks for the hill-climb; nothing else calls it. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | capabilities/benchmark/split.sh | removed | Split tasks into train, validation and test sets for the hill-climb. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/mine_tasks_test.sh | removed | Tested only `mine-tasks.sh`. The kept code it also reached, `touches_task_guard` and `git_config_unsafe`, is tested by replay_test. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/split_test.sh | removed | Tested only `split.sh`. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | tests/run-all.sh | changed | Drops the mine-tasks and split suites from the list, with their weights. | AC-7 |
| 29/12 | YG3 | FEAT-yagni-T6 | docs/plan/items/FEAT-deferred/{plan,architecture,ux}.md | changed | S35-T7 and AC-122 keep only their ET-8 part, and no longer close S9-T2-code-2 or S9-T3-sec-5, which are about removed scripts. S35-T8 names the benchmark README in place of the removed run guide. The item is not approved yet. | AC-7 |
