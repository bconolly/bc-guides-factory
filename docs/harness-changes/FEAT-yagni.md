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
