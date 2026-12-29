# Architecture: build only what is needed now (FEAT-yagni)

No new component, dependency or data store. Read at `main` 2c62cc7 on 29/12/2026, before #234 merged. Nothing was run.

- **Guidance.** Three lines of wording, in `ux.md`. `tests/template_test.sh` pins the old lifecycle line and "Only legal transitions", so those two checks change with it. `property-tests.md` stays under its 50 line limit.
- **Engine.** `scripts/fsm/`, `docs/machines/` and `tests/fsm_test.sh` go. The CI job `fsm`, `ARMATURE_SKIP_FSM` in `tests/run-all.sh` and their checks in `tests/ci_test.sh` go first, so every commit after that is green. `ci_test.sh` also uses `fsm` as its example of a suite the shards skip; `harness_guard`, which stays skipped, takes that part, so the skip rule is still tested.
- **Commit size.** Deleted lines count towards the 400 line limit. `fsm.py` has 944 lines and `fsm_test.sh` has 716, so each is cut over several commits, after nothing runs them.
- **Benchmark, removed.** Pilot: `run-pilot.sh`, `bookkeeping.sh`, `prepare.sh`, `check-hidden.sh`, `RUN-GUIDE.md`, `architecture-template.md`, `tasks.txt`. Hill-climb: `hillclimb-state.sh`, `mine-tasks.sh`, `split.sh`, `HILLCLIMB.md`. Their test suites go with them.
- **Benchmark, kept.** `replay.sh`, `replay-summary.sh`, `audit.sh`, `replay/`, and `plan-template.md`, which replay reads for its task table.
- **ET-2 and ET-7** test code that is removed here. Replay takes both the code and the tests from the commits named in each `task.env`, so by reading they still work. T5 and T6 check this with `replay.sh --qualify`, which calls no model.
- **Shared helpers.** Anything in `capabilities/_lib/` that only the removed scripts used is removed too. `cap.sh` keeps `benchmark` in its list, with no `run` command, and its README says how to call `replay.sh`.
- **History stays.** Rows in `docs/evals.md`, `docs/harness-changes.md` and the archive are not rewritten. `tests/benchmark_evals_test.sh` stops pinning the four pilot rows and keeps its checks of the replay fixtures.
- **Shared plan files.** `docs/plan/{intent,architecture,security,ux}.md` still describe the engine and the pilot. They change when the item closes, under their own approval.

Order: YG1, YG2, YG3. YG1 comes first so the idea is in place before the engine goes.

Left out, not needed yet: a `state-machines` skill (backlog S4), diagrams drawn from the tables (S3), and a plugin for the engine. Git keeps the code if one is wanted.

## How to run it

n/a

Confirmed by the owner, 29/12/2026: "No app, add "How to run it: n/a""
