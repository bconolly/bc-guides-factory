# Armature benchmark pilot

A small harness for the pilot in `/factory/armature-benchmarks.md` ("Recommended first experiment"): four Rust exercises, the same in both arms, with the grading tests kept out of the builder's reach.

**Status: unproven until a real run.** Nothing here has run against a real exercise clone, and no model has been called. The pilot also depends on `capabilities/autonomous/`, which is itself unproven until BC's real RustTest run. A pilot result would say what the unattended path costs per task. It would not be a quality score: four tasks and one run per arm is "pilot, not proof".

## Parts

| Part | State |
|---|---|
| `tasks.txt` | The four chosen exercises, the source repo, the licence note and the pinned commit (empty until fetched) |
| `prepare.sh` | Builds a builder folder (under `--out`) and a hidden folder (under `--hidden-out`) for each task, then runs `check-hidden.sh` |
| `bookkeeping.sh` | Run plan, shuffled run order with a blind key, results log, cumulative spend stop, blind report and unblind |
| `check-hidden.sh` | Fails if a copy or link of a hidden test file is found under the builder tree |

Both scripts are bash and use `git`. They make no network call.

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

## Tests

```
bash tests/benchmark_evals_test.sh
bash tests/benchmark_hidden_test.sh
bash tests/benchmark_prepare_test.sh
bash tests/benchmark_bookkeeping_test.sh
```

They build fake exercises in a temporary folder. Nothing is copied from Aider or Exercism, and no real `claude` is called.
