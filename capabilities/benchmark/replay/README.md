# Replay fixtures

One folder per eval task, `capabilities/benchmark/replay/ET-<n>/`, holding exactly three files. Never code, diffs or tests: the reference tests stay in this repository's history and are used only for grading.

| File | Holds |
|---|---|
| `task.env` | `BASE=<40 hex>`, `HEAD=<40 hex>` (commits of this repository: the state before the task and the finished task) and `CHECK=<one line>` (the command that fails at BASE and passes at HEAD). Blank lines and `#` lines are allowed. Read as data, never sourced. Each key once. |
| `plan.md` | A one-task plan, written into the scratch project as `docs/plan/plan.md`. |
| `architecture.md` | Written as `docs/plan/architecture.md`. Its "How to run it" is `n/a`. |

The prepare half of `replay.sh` is an internal function (`replay_prepare --task ET-1 --arm before|after --run N --harness-ref <sha>`), not a subcommand: the run and qualify modes of a later task call it, and tests source the script to drive it. It builds the scratch project at `$ARMATURE_EVAL_ROOT/scratch/ET-1-<arm>-<n>` (default `~/.armature-eval`). It is a fresh repository made from `git archive BASE`, so no later commit exists in it. The factory's own harness files are removed, `template/` is installed from the harness ref, the fixture plan and a matching `docs/plan/APPROVED` are written, and one commit is made on branch `replay/ET-1-<arm>-<n>`.

## Why it is built this way

- `task.env` is parsed by pattern, never sourced, so fixture text cannot run code. `CHECK` is only stored for the grading half.
- A fixture may hold only the three files above: nothing that could carry the solution or the reference tests.
- The eval root must sit outside every repository, so a run cannot reach the factory history through a parent folder.
- Arm `before` accepts only the `Baseline:` commit from `docs/harness-changes.md`, so both arms start from a pinned harness.
- The harness ref's `template/` and `install.sh` come from `git archive`, not from the working tree, so the installed files are byte-equal to that commit's.
- The `docs/plan/APPROVED` marker is the plan's blob hash on line 2, as the plan-approval skill writes it. The gate is pre-satisfied on purpose and the run folder (a later task) says so.
- A task is refused when `git diff --name-only BASE HEAD -- template install.sh .claude .github .mcp.json CLAUDE.md CLAUDE.local.md` is not empty (`TASK_GUARD_PATHS` in `capabilities/_lib/git-safe.sh`). The harness ref is later than every eval task, so its `template/` and `install.sh` hold any change a task made there, and the root harness paths are mirrored into `template/`, and installing them into scratch would hand the task its own solution.
- Hooks, fsmonitor and the global attributes file are off for every git call (`gitx` in `capabilities/_lib/git-safe.sh`, shared with `prepare.sh`). That guard also refuses a factory whose local config has a filter, include, `core.hooksPath`, `core.sshCommand`, partial-clone or promisor entry, before any `git archive`. The factory's `.gitattributes` is still read by `git archive`, so it is the owner's repository to trust.
- The eval root and its `scratch` folder are resolved and checked against the factory and any git repository before anything is created, then `scratch` is checked again after it is made, so a root or a `scratch` link that points into the factory leaves nothing behind.
- A task base in which `.claude`, `.github`, `docs` or `docs/plan` (or a parent of anything the replay removes or writes) is a symbolic link is refused. A failing `git archive` or install is refused, with the end of the install output shown.
