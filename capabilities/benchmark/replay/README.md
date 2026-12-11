# Replay fixtures

One folder per eval task, `capabilities/benchmark/replay/ET-<n>/`, holding exactly three files. Never code, diffs or tests: the reference tests stay in this repository's history and are used only for grading.

| File | Holds |
|---|---|
| `task.env` | `BASE=<40 hex>`, `HEAD=<40 hex>` (commits of this repository: the state before the task and the finished task) and `CHECK=<one line>` (the command that fails at BASE and passes at HEAD). Blank lines and `#` lines are allowed. Read as data, never sourced. Each key once. |
| `plan.md` | A one-task plan, written into the scratch project as `docs/plan/plan.md`. |
| `architecture.md` | Written as `docs/plan/architecture.md`. Its "How to run it" is `n/a`. |

`replay.sh prepare --task ET-1 --arm before|after --run N --harness-ref <sha>` builds the scratch project at `$ARMATURE_EVAL_ROOT/scratch/ET-1-<arm>-<n>` (default `~/.armature-eval`). It is a fresh repository made from `git archive BASE`, so no later commit exists in it. The factory's own harness files are removed, `template/` is installed from the harness ref, the fixture plan and a matching `docs/plan/APPROVED` are written, and one commit is made on branch `replay/ET-1-<arm>-<n>`.

## Why it is built this way

- `task.env` is parsed by pattern, never sourced, so fixture text cannot run code. `CHECK` is only stored for the grading half.
- A fixture may hold only the three files above: nothing that could carry the solution or the reference tests.
- The eval root must sit outside every repository, so a run cannot reach the factory history through a parent folder.
- Arm `before` accepts only the `Baseline:` commit from `docs/harness-changes.md`, so both arms start from a pinned harness.
- The harness ref's `template/` and `install.sh` come from `git archive`, not from the working tree, so the installed files are byte-equal to that commit's.
- The `docs/plan/APPROVED` marker is the plan's blob hash on line 2, as the plan-approval skill writes it. The gate is pre-satisfied on purpose and the run folder (a later task) says so.
- Hooks, filters and fsmonitor are off for every git call.
