# Armature benchmark pilot

A small harness for the pilot in `/factory/armature-benchmarks.md` ("Recommended first experiment"): four Rust exercises, the same in both arms, with the grading tests kept out of the builder's reach.

**Status: unproven until a real run.** Nothing here has run against a real exercise clone, and no model has been called. The pilot also depends on `capabilities/autonomous/`, which is itself unproven until BC's real RustTest run. A pilot result would say what the unattended path costs per task. It would not be a quality score: four tasks and one run per arm is "pilot, not proof".

The step-by-step guide for the owner's later, separately approved run is `RUN-GUIDE.md`.

The pilot and replay need `setsid` (from util-linux, present on most Linux; macOS does not ship it, so install a `setsid` from util-linux first). Each stops what it started by process group, so without `setsid` they refuse before any model call.

## Parts

| Part | State |
|---|---|
| `tasks.txt` | The four chosen exercises, the source repo, the licence note and the pinned commit (empty until fetched) |
| `prepare.sh` | Builds a builder folder (under `--out`) and a hidden folder (under `--hidden-out`) for each task, then runs `check-hidden.sh` |
| `bookkeeping.sh` | Run plan, shuffled run order with a blind key, results log, cumulative spend stop, blind report and unblind |
| `run-pilot.sh` | Runs one (task, arm) run, grades it from a scratch copy and records it |
| `plan-template.md`, `architecture-template.md` | The fixed plan for arm B, with a `TASKNAME` placeholder |
| `check-hidden.sh` | Fails if a copy or link of a hidden test file is found under the builder tree |
| `HILLCLIMB.md` | Owner-run guide for hill-climbing the techmarine agent against the replay eval tasks (unproven) |

Both scripts are bash and use `git`. They make no network call.

## Hill-climbing the techmarine

`HILLCLIMB.md` is the owner-run procedure for trying changes to `template/.claude/agents/techmarine.md` and the `tdd` skill against the replay eval tasks, using `mine-tasks.sh`, `split.sh`, `hillclimb-state.sh` and `replay.sh`. Nothing in it has run, every paid run needs BC's approval, and it never merges. Keep/revert each round is decided on the validation score; test runs are recorded, but the test score is computed only at hand-back.

## If the sandbox will not start

Grading runs code an agent wrote, so use a throwaway machine or virtual machine. It needs sandbox-runtime (`srt`; on Linux also `bwrap`, `socat` and `rg`).

If `srt` is installed but will not start, do not bypass the sandbox. On Ubuntu 26.04, `srt` 0.0.83 failed to start (`apply-seccomp`, write to `/proc/self/setgroups`; nested user namespaces were capability-restricted), seen on the GitHub `ubuntu-26.04` runner image, so CI's bash job is pinned to `ubuntu-24.04`. The root cause on 26.04 is not proven. `ARMATURE_SANDBOX=none` runs that code with your full account and is not a fix for this (replay refuses it): use Ubuntu 24.04, or an `srt` release that is fixed for 26.04 once one exists (none is known yet).

## The exercises

`leap`, `bob`, `rna-transcription` and `sublist`, picked by name from the Exercism Rust practice list for small, mixed difficulty. **The pick is unverified**: the Aider polyglot Rust folder could not be read when this was written, and nothing was checked offline. `prepare.sh` fails with the exercise name if one is missing from the clone you give it. If one is missing, change `tasks.txt` once, before any run, and keep it fixed for both arms.

## Licence and what is not in this repo

The Aider polyglot repo (Aider-AI/polyglot-benchmark) states no licence of its own. Its README says all exercise content is copyright Exercism and used under Exercism's open source licences. The `exercism/rust` track is MIT (Copyright 2021 Exercism). These licence facts were read from the repos' pages on 01/12/2026 by a fetch helper. The Aider exercise folder itself was not readable, so the detail is unverified. This repo vendors nothing. You supply a local clone at run time, and the commit you used is recorded in `tasks.txt`.

## Prepare the tasks

1. Clone `https://github.com/exercism/rust` yourself (or the Aider copy, with `practice_dir` changed to match).
2. Put the clone's HEAD (40 lower-case hex characters) in `commit=` in `tasks.txt`.
3. Run:

```
bash capabilities/benchmark/prepare.sh --source ../rust --out ../bench-run --hidden-out ../bench-hidden
```

`--hidden-out` is required. All three paths are resolved (symbolic links followed) before anything is created, and `prepare.sh` refuses if any one is equal to, inside, or an ancestor of another, or if a path has `..` in a part that does not exist yet. A refused run leaves nothing behind. It also refuses an empty or non-40-hex commit, a clone whose HEAD differs from it, a source whose own `.git/config` has a `filter.` or `core.hooksPath` entry, a folder that is not empty, a task name that is not a plain slug, a duplicate task name, an exercise with a symbolic link, and a missing exercise. Git runs against the source with no system or user config.

Files are read from the pinned commit's tree with `git ls-tree -r -z` and `git cat-file blob`, one file at a time, not from the working tree and not through `git archive`. So no clean or smudge filter, `export-subst`, `.gitattributes` rule or tar step is involved, and uncommitted or ignored files in the clone never reach a builder. Symbolic link (mode 120000) and submodule (mode 160000) entries are refused, as is any path part that is empty, `.` or `..`. A symbolic link in the way (such as a linked `practice_dir`) makes the exercise count as missing. Git runs with literal pathspecs and no system or user config. The source's own `.git/config` is also refused if it has a `filter.`, `include.`, `includeIf.` or `core.hooksPath` entry (included files are followed for that check), as a second line of defence.

Output, per task:

- `<out>/builder/<task>/`: `Cargo.toml`, `src/` (the stub) and `.docs/instructions.md` (plus `instructions.append.md` if present). No `tests/` and no `.meta/` (which holds the reference solution). A git repo on the branch `benchmark`, one commit.
- `<hidden-out>/<task>/tests/`: the grading tests. The folder is created with mode 700.

Only the files above are copied, so an exercise that needs another file would fail to build in the real run. That is not yet seen.

## What separation does and does not give you

Separate folders are not isolation. A builder that can read the whole file system can open `<hidden-out>` or the source clone by absolute path, or by a relative path such as `../../`. **Sandbox read isolation is still required**: a `denyRead` on the hidden folder and on the source clone, in the per-run copy of the settings. The existing `capabilities/autonomous/settings.unattended.json` has none. That isolation is not built yet, and it is unproven. Do not run a real pilot without it.

## The leak check

```
bash capabilities/benchmark/check-hidden.sh --builder <out>/builder --hidden <hidden-out>
```

Exit 0: no copy or link to a hidden file was found under the builder tree. It says nothing about whether the builder can read the hidden folder by path (see above). Exit 1: a finding, with each path listed (never file contents). Exit 2: refused (bad arguments, a missing folder, a hidden tree with no files, the two trees nested, or an error from `find`, which fails closed).

It looks at every path under the builder tree, following symbolic links, and flags:

- a file whose SHA-256 matches a hidden file, under any name (this covers copies, symbolic links and hard links)
- a file or link with the same name as a hidden file
- a dangling symbolic link or a `.git` file, because their targets cannot be checked
- hidden content in any git object store under the builder tree (a `.git` folder, or any folder that holds `HEAD` and `objects/`), even if deleted from the working tree

The git check never runs git with the builder's config. It uses a private empty probe repository, no system or user config, no lazy fetch and no network, and reads the builder's objects only as alternates. A planted promisor config with `core.sshCommand` is covered by a regression test.

Out of scope: transformed copies (gzip, tar, base64, one byte changed) are not detected, and nothing outside the builder tree is checked.

The name check is meant to run before the build only, because the builder may legitimately write its own `tests/<task>.rs` later. `prepare.sh` runs it once, at the end of preparation.

This is eval row 2 ("Hidden tests stay out of reach"). The row stays `not yet shown`. The script and its tests exist (on fake exercises only). Nothing has run on a real clone or a real builder run, and the read isolation above is not built. Do not claim the row is satisfied.

## Run bookkeeping

`bookkeeping.sh` has subcommands. It needs `jq`, makes no network call and runs no model. Unproven until a real run.

| Subcommand | What it does |
|---|---|
| `plan` | Prints the ceiling (A$10 default, refused above A$10), the rate (A$1.51 per US$1 default, refused outside 1.2 to 2.0), the US$ total, the spend target (70% of the total) and the per-run budget (target divided by tasks x 2). Figures are rounded down to 4 decimals. With the defaults and 4 tasks the per-run budget is about US$0.58, which may be tight for arm B. That is not yet measured |
| `shuffle --seed N --dir D` | Shuffles the 8 (task, arm) runs with a fixed, portable generator. Writes `D/order.txt` (run id and task, no arm) and `D/key.txt` (run id and arm, mode 600). It refuses to overwrite either file |
| `record --dir D --run r01 ...` | Appends one line to `D/results.jsonl` with only arm-neutral fields: run, task (from `order.txt`), model, `cost_usd`, `turns`, `wall_secs`, an outcome class (`finished`, `timeout` or `not-finished`) and `graded`. The raw outcome, `gate`, `rules_fired` and runner exit go to `D/detail.jsonl` (mode 600), which only `unblind` reads. `--claude-json FILE` reads `total_cost_usd` and `num_turns` the way `run.sh` does. Anything missing or unreadable is recorded as `unknown`, never estimated |
| `check-budget --dir D` | Run before each run. Refuses when recorded spend plus this run's budget would pass the spend target, and always once recorded spend passes the A$ ceiling. A run with an unknown cost counts as its full budget. That may understate spend: the budget flag can overshoot, and a run killed by the timeout may have spent more than its budget |
| `report --dir D` | A blind table of runs, cost, turns, time, outcome class and grade. It never reads `key.txt` or `detail.jsonl` and shows no arm, gate or rules column. Turns, time and cost can still hint at the arm |
| `unblind --dir D --model NAME` | Reads `key.txt` and prints totals per arm, the model (recorded per run), each run's arm and raw outcome, the "pilot, not proof" label and, when any run recorded it, the "gate pre-satisfied" statement |

Have someone who has not seen `key.txt` read the `report` output first.

## Run one run

```
bash capabilities/benchmark/run-pilot.sh --approved-by-owner --run r01 --model <model> \
  --prepared ../bench-run --hidden-out ../bench-hidden --source ../rust --factory . \
  --results-dir ../bench-results --work-dir ../bench-work
```

It spends money, so it refuses without `--approved-by-owner` and all the paths above, and it does one run per call. Nothing starts it on its own. `--max-turns` (default 40) and `--timeout-secs` (default 1800) are guesses, the same for both arms. Before each run it checks the run is not already recorded or started, that its work folder does not exist, that a network-free grade is possible, runs `bookkeeping.sh check-budget` and `check-hidden.sh` on the prepared folder, and scans the work folder for hidden test content (`check-hidden.sh --scan-work`, which skips names, `target/` and `factory/` folders and turns a dangling symbolic link into a warning, but still treats a content match as a leak). It refuses if any fails. All paths must be plain (letters, digits, `.`, `_`, `/`, `-`). It writes a `started` marker (`bookkeeping.sh start`) before claude runs, and `check-budget` counts a started run with no result at its full budget until `record` writes the result. A run that was started and never recorded blocks its own rerun until the owner clears the marker by hand. The run folders are mode 700. It never prints which arm a run was. It does read `key.txt`, because it has to.

Each run works in a copy of the prepared builder folder under `--work-dir` (a git repo on the branch `benchmark`, with `target/` and `Cargo.lock` ignored). The prepared folder itself is never touched. Both arms get the same per-run budget from `bookkeeping.sh plan`, the same turn cap, the same sandbox settings and the same model, passed as `ANTHROPIC_MODEL` (`run.sh` has no model flag, so both arms use the variable).

- **Arm A:** a minimal `CLAUDE.md` and nothing else. One `claude -p` with the same flags `run.sh` uses (`dontAsk`, a per-run settings copy, `--setting-sources project`, no MCP servers, `--max-turns`, `--max-budget-usd`) and the same short environment allowlist.
- **Arm B:** Armature installed with `install.sh --no-commit` (the answers are piped in, so nothing is asked), the fixed plan and a one-section `architecture.md` ("How to run it" is `n/a`, so the library needs no walking skeleton), an `APPROVED` marker written the way `plan-approval` writes it (date on line 1, `git hash-object` of the plan on line 2), then `capabilities/autonomous/run.sh` on slice S1, from a copy of the runner (`run.sh`, `check.sh` and `unattended.md` from `capabilities/autonomous/`, and `claude-run.sh`, `pass-env.sh`, `spend.sh`, `git-safe.sh` and `proc.sh` from `capabilities/_lib/`). `check-owners.sh` is satisfied by the template: it needs only that each acceptance criterion id is in a task row. No owner quote is involved, so nothing in `capabilities/autonomous/` was changed.
- **Gate pre-satisfied:** every arm B result records `gate: pre-satisfied`. The plan is a fixed template, not an approved one, so a run on it is never a test of the human gate. `unblind` says so.

**Read isolation (unproven).** The per-run settings copy adds the hidden folder, the source clone, the results folder and every earlier run folder to `sandbox.filesystem.denyRead`, and `Read(//<path>/**)` deny rules to `permissions.deny`. Paths are written in the `//abs` double-slash form, and the existing `denyWrite` entries are rewritten the same way, so they are safe whichever way claude reads a single leading slash. Whether claude honours them is **UNPROVEN**: the `//` form for an absolute path in a Read rule and `denyRead` itself come from documentation I could not check on a real run. For arm B the runner's own scripts are copied into the run folder (`run.sh`, `check.sh`, `unattended.md` and a changed settings file, with `template/` copied as a snapshot), because `run.sh` reads a fixed settings file next to itself. That keeps `capabilities/autonomous/` unedited. **Mandatory before any paid run:** start a throwaway claude session with the same settings and confirm that a `cat` of a file in the hidden folder is refused inside the sandbox. Do not treat the hidden tests as out of reach until that has been seen.

**Grading.** The final project folder is copied to a fresh folder inside that run's work folder (so later runs deny reading it and the work scan covers it), and the copy is deleted afterwards, so no hidden test or solution stays on disk. In the copy the builder's `tests/`, `target/`, `build.rs`, `.cargo/` and `rust-toolchain*` are removed, the Cargo.toml is replaced with the prepared one, and the hidden tests are copied in. Then `cargo test --offline -- --include-ignored` runs (the tests ignore all but one test by default). The result is `pass` only when cargo exits 0 and the output shows `test result: ok. N passed` with N above 0, otherwise `fail`, or `not graded` if there is no `cargo`. The hidden tests are never copied into the builder folder. The runner refuses to grade if a parent folder of the work folder has a `.cargo/config` or `.cargo/config.toml`.

Grading runs the builder's code, so it runs through the factory's shared sandbox, `capabilities/_lib/sandbox.sh` (sandbox-runtime, `srt`), in offline mode. It has no network, can write only to the run's grading folder, and cannot read the results, hidden, source and factory folders or the run's other files. It also gets a throwaway `HOME`, an empty `CARGO_HOME` and a short environment. If the sandbox cannot run, the runner refuses before any paid run. `--grade-unsandboxed` lets it go on with no sandbox at all, which **runs builder code with your full account**: use a throwaway machine only. The values of the exported variables named in `ARMATURE_PASS_ENV` reach the grading code too, so pass nothing secret.

**Grading can be forged.** A library can print `test result: ok. 1 passed` to standard output and exit 0, and `pass` would be recorded. The runner prints "needs human review" when `src/` contains `process::exit`, `libc::`, `unsafe` or `extern "C"`, but that is a hint, not a guarantee. A person should read every `pass`, and the code, before a figure is used.

**If the work scan refuses.** A refusal that names the work folder means a hidden test file or its content was found there, or a path could not be checked. Look at the path named, delete the copy or the leaked file by hand, then rerun. Dangling symbolic links are only warnings. A refused run is not recorded.

**Blind reading.** The run output does not name the arm or the outcome, but the work folders do reveal it (arm B has `factory/`, `install.log` and a runner report). The person reading results blind must not be shown `--work-dir` or `--results-dir`.

**Recorded per run:** cost, turns and wall seconds, the outcome, the graded result, the runner exit code (0, 2, 3, 4, 5 or 6 for arm B) and `rules_fired`. For arm B, `rules_fired` holds only what the run report states: `run.sh:<outcome>` and the stop code. It does not yet say which reviewer or hook fired. A run that `run.sh` refused is recorded with cost 0, because claude never started.

**This depends on `capabilities/autonomous/`, which is unproven until BC's real RustTest run.** A failed arm B run may be the runner's fault and not Armature's. That is why the runner exit code and outcome are recorded on every arm B run, so results can be read either way. Nothing here has run against a real claude, a real clone or a real `cargo`. The tests use fakes.

## Tests

```
bash tests/benchmark_evals_test.sh
bash tests/benchmark_hidden_test.sh
bash tests/benchmark_prepare_test.sh
bash tests/benchmark_bookkeeping_test.sh
bash tests/benchmark_pilot_test.sh
```

They build fake exercises in a temporary folder. Nothing is copied from Aider or Exercism, and no real `claude` is called.
