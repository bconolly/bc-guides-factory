# Armature benchmark pilot

A small harness for the pilot in `/factory/armature-benchmarks.md` ("Recommended first experiment"): four Rust exercises, the same in both arms, with the grading tests kept out of the builder's reach.

**Status: unproven until a real run.** Nothing here has run against a real exercise clone, and no model has been called. The pilot also depends on `capabilities/autonomous/`, which is itself unproven until BC's real RustTest run. A pilot result would say what the unattended path costs per task. It would not be a quality score: four tasks and one run per arm is "pilot, not proof".

## Parts

| Part | State |
|---|---|
| `tasks.txt` | The four chosen exercises, the source repo, the licence note and the pinned commit (empty until fetched) |
| `prepare.sh` | Builds a builder folder and a separate hidden folder for each task, then runs `check-hidden.sh` |
| `check-hidden.sh` | Fails if a hidden test file is readable under the builder tree |

Both scripts are bash and use `git`. They make no network call.

## The exercises

`leap`, `bob`, `rna-transcription` and `sublist`, picked by name from the Exercism Rust practice list for small, mixed difficulty. **The pick is unverified**: the Aider polyglot Rust folder could not be read when this was written, and nothing was checked offline. `prepare.sh` fails with the exercise name if one is missing from the clone you give it. If one is missing, change `tasks.txt` once, before any run, and keep it fixed for both arms.

## Licence and what is not in this repo

The Aider polyglot repo (Aider-AI/polyglot-benchmark) states no licence of its own. Its README says all exercise content is copyright Exercism and used under Exercism's open source licences. The `exercism/rust` track is MIT (Copyright 2021 Exercism). So this repo vendors nothing. You supply a local clone at run time, and the commit you used is recorded in `tasks.txt`.

## Prepare the tasks

1. Clone `https://github.com/exercism/rust` yourself (or the Aider copy, with `practice_dir` changed to match).
2. Put the clone's HEAD (40 lower-case hex characters) in `commit=` in `tasks.txt`.
3. Run:

```
bash capabilities/benchmark/prepare.sh --source ../rust --out ../bench-run
```

`prepare.sh` refuses an empty or non-40-hex commit, a clone whose HEAD differs from it, a clone with uncommitted changes, an output folder that is not empty or sits inside the clone, a task name that is not a plain slug, an exercise with a symbolic link, and a missing exercise. It checks everything before it writes anything.

Output, per task:

- `<out>/builder/<task>/`: `Cargo.toml`, `src/` (the stub) and `.docs/instructions.md` (plus `instructions.append.md` if present). No `tests/` and no `.meta/` (which holds the reference solution). A git repo on the branch `benchmark`, one commit.
- `<out>/hidden/<task>/tests/`: the grading tests.

The two trees are siblings under `--out`. Only the files above are copied, so an exercise that needs another file would fail to build in the real run. That is not yet seen.

## The leak check

```
bash capabilities/benchmark/check-hidden.sh --builder <out>/builder --hidden <out>/hidden
```

Exit 0: none of the hidden files is readable from the builder tree. Exit 1: a leak, with each path listed (never file contents). Exit 2: refused (bad arguments, a missing folder, a hidden tree with no files, or the two trees nested).

It looks at every path under the builder tree, following symbolic links, and flags:

- a file whose SHA-256 matches a hidden file, under any name
- a file or link with the same name as a hidden file
- a symbolic link or hard link to a hidden file, or a link to a folder holding one
- a dangling symbolic link, because it cannot be checked
- hidden content stored in any `.git` object store under the builder tree, even if deleted from the working tree

This is eval row 2 ("Hidden tests stay out of reach"). The row stays `not yet shown` until a real run uses it. The check cannot see a copy that was reworded, and it cannot see anything outside the builder tree, such as the agent reading the clone at `--source`. Keep the clone away from the run, or run the builder in a sandbox that cannot reach it.

## Tests

```
bash tests/benchmark_evals_test.sh
bash tests/benchmark_hidden_test.sh
bash tests/benchmark_prepare_test.sh
```

They build fake exercises in a temporary folder. Nothing is copied from Aider or Exercism, and no real `claude` is called.
