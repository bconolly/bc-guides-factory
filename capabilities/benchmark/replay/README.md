# Replay fixtures

One folder per eval task, `capabilities/benchmark/replay/ET-<n>/`, holding exactly three files. Never code, diffs or tests: the reference tests stay in this repository's history and are used only for grading.

| File | Holds |
|---|---|
| `task.env` | `BASE=<40 hex>`, `HEAD=<40 hex>` (commits of this repository: the state before the task and the finished task) and `CHECK=<one line>` (the command that fails at BASE and passes at HEAD). Blank lines and `#` lines are allowed. Read as data, never sourced. Each key once. |
| `plan.md` | A one-task plan, written into the scratch project as `docs/plan/plan.md`. |
| `architecture.md` | Written as `docs/plan/architecture.md`. Its "How to run it" is `n/a`. |

The prepare half of `replay.sh` is an internal function (`replay_prepare --task ET-1 --arm before|after --run N --harness-ref <sha>`), not a subcommand: the run and qualify modes of a later task call it, and tests source the script to drive it. It builds the scratch project at `$ARMATURE_EVAL_ROOT/scratch/ET-1-<arm>-<n>` (default `~/.armature-eval`). It is a fresh repository made from `git archive BASE`, so no later commit exists in it. The factory's own harness files are removed, `template/` is installed from the harness ref, the fixture plan and a matching `docs/plan/APPROVED` are written into the scratch project (replay adds the AC-1 criterion, the task rows and a ticked `Plan approved` line to the plan), and one commit is made on branch `replay/ET-1-<arm>-<n>`.

## Why it is built this way

- `task.env` is parsed by pattern, never sourced, so fixture text cannot run code. `CHECK` is only stored for the grading half.
- A fixture may hold only the three files above: nothing that could carry the solution or the reference tests.
- The eval root must sit outside every repository, so a run cannot reach the factory history through a parent folder.
- Arm `before` accepts only the `Baseline:` commit from `docs/harness-changes.md`, so both arms start from a pinned harness.
- The harness ref's `template/` and `install.sh` come from `git archive`, not from the working tree, so the installed files are byte-equal to that commit's.
- The `docs/plan/APPROVED` marker is the plan's blob hash on line 2, taken without filters, as the runner takes it. The task table header is the one in `capabilities/benchmark/plan-template.md`, without its Name column, because the runner's `check.sh` takes the slice from the second column. The gate is pre-satisfied on purpose and the run folder (a later task) says so.
- A task is refused when `git diff --name-only BASE HEAD -- template install.sh .github .claude .mcp.json CLAUDE.md CLAUDE.local.md` is not empty (`TASK_GUARD_PATHS` in `capabilities/_lib/git-safe.sh`). The harness ref is later than every eval task, so its `template/` and `install.sh` hold any change a task made there, and the root harness paths are mirrored into `template/`, and installing them into scratch would hand the task its own solution.
- Hooks, fsmonitor and the global attributes file are off for every git call (`gitx` in `capabilities/_lib/git-safe.sh`, shared with `prepare.sh`). That guard also refuses a factory whose local config has a filter, include, `core.hooksPath`, `core.sshCommand`, partial-clone or promisor entry, before any `git archive`. The factory's `.gitattributes` is still read by `git archive`, so it is the owner's repository to trust.
- The eval root and its `scratch` folder are resolved and checked against the factory and any git repository before anything is created, then `scratch` is checked again after it is made, so a root or a `scratch` link that points into the factory leaves nothing behind.
- A task base in which `.claude`, `.github`, `docs` or `docs/plan` (or a parent of anything the replay removes or writes) is a symbolic link is refused. A failing `git archive` or install is refused, with the end of the install output shown.

## Run and qualify

`replay.sh --approved-by-owner --task ET-1 --arm before|after --harness-ref <sha> --instrument-ref <sha> --run N --max-budget-usd N --audit-budget-usd N --aud-per-usd R --runs-planned N [--max-turns N] [--timeout-secs N] --out <dir>` is one ledger unit. It refuses without `--approved-by-owner`, prints `total_aud` and the arm share, then takes the ledger lock and runs `spend_gate`. If that passes it writes the `started` row, runs the harness ref's `run.sh` (from `git archive`), grades, runs `audit.sh`, writes the run folder through a temp folder, replaces the row with the `recorded` one and moves the folder into place. The ledger is `$HOME/.armature-eval/spend.tsv`; nothing redirects it.

- Grade: the result tree is copied outside the scratch tree (without `.git`, symbolic links removed). Every test-path file (`TEST_PATH_RE`), every build or test-runner manifest (`GRADE_MANIFEST_RE`) and every file `CHECK` names directly is removed from the copy and laid over it from HEAD. Both patterns, and the words of `CHECK` that count as file names, are defined in `capabilities/_lib/git-safe.sh` and `capabilities/benchmark/replay.sh` (`check_named_files`), and nowhere else. `CHECK` then runs through `capabilities/_lib/sandbox.sh offline`, with the factory checkout (and, for a linked worktree, the repository that holds its objects), the eval root, the `--out` folder and the ledger folder hidden from it whole (`--hide`). The grading copy is made in a `.armature-grade` folder beside the eval root, so a folder a concurrent replay creates later under those roots is hidden too; only this run's own copy is allowed back, so every other grading copy in `.armature-grade`, old or created later, is hidden. `grade.txt` holds the check's exit status and pass or fail, never its output.
- What grading does not stop: overlaying removes a builder's edits to the files it knows about, not every route to a pass. Library code that calls `exit(0)` still passes, and so can any other file the builder changes that the check reads but neither pattern lists (docs/plan/security.md, the builder code to grading row).
- Environment for grading: `PATH`, a private `HOME`, `CARGO_HOME` and `TMPDIR`, and `RUSTUP_HOME` if it exists. The exported variables named in `ARMATURE_PASS_ENV` reach the grading check too (an unexported shell variable is not passed). A name that `pass_env_reserved` in `capabilities/_lib/pass-env.sh` matches is refused at the start of a run, because grading sets some itself and the rest can change what the check runs or carry a credential. Builder code can read every value you pass.
- Cost: read from `report.md` (`Estimated cost US$`), never from the claude JSON. A missing or unreadable cost is `unknown` and counts at the caps.
- Exit: the runner's code (0, 3, 4, 5). Exit 6 (interrupted, or the runner interrupted) and 2 from the runner leave no run folder and the `started` row, which keeps counting at its caps.
- `measures.tsv` gets `build_cost_usd`, `wall_secs`, `rounds`, `inharness_findings`, `checks_passed` and `checks_run` from replay, and the auditor keys from `audit.sh`. `checks_run` is 1: the reference check.

`replay.sh --qualify --task ET-1` builds the scratch project at BASE with the Baseline harness and grades it, and the head tree, with the same grading. It qualifies (exit 0) only if the check fails at base and passes at head. It makes no model call and writes no ledger row or run folder.
