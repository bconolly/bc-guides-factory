# Run guide for the Armature pilot

For BC, for a later run that BC approves separately. **Do not run any of this until BC approves.** Every step below is unproven until a real run: no model has been called, nothing has been spent, and the scripts have only been tested with fakes. The aim is to learn what Armature costs per small task and whether it changes pass or fail. It is a pilot, not proof.

Arm B depends on `capabilities/autonomous/`, which is itself unproven until BC's real RustTest run. If an arm B run fails, the fault may be the runner's and not Armature's.

## 1. Prerequisites

- A throwaway machine or virtual machine, because grading runs code an agent wrote and a mistake here would run it with your account's access.
- `claude` (logged in, with the billing you intend to use), `jq`, `cargo` (a Rust toolchain that works offline for crates with no dependencies), `git` and sandbox-runtime (`srt`; on Linux also `bwrap`, `socat` and `rg`). Without a working sandbox the runner refuses to grade unless you pass `--grade-unsandboxed`, which runs the builder's code with your full account.
- If `srt` is installed but will not start, do not bypass the sandbox. On Ubuntu 26.04, `srt` 0.0.83 failed to start (`apply-seccomp`, write to `/proc/self/setgroups`; nested user namespaces were capability-restricted), seen on the GitHub `ubuntu-26.04` runner image, so CI's bash job is pinned to `ubuntu-24.04`. The root cause on 26.04 is not proven. `--grade-unsandboxed` and `ARMATURE_SANDBOX=none` run the builder's code with your full account and are not a fix for this: use Ubuntu 24.04, or an `srt` release that is fixed for 26.04 once one exists (none is known yet).
- This repo checked out on a feature branch with the P1 to P3 changes. Grading on a Mac uses `srt`'s macOS sandbox, which has not been tested with this runner.

## 2. Get the exercises and pin the commit

The Aider polyglot repo (`Aider-AI/polyglot-benchmark`) has no stated licence of its own. Its README says the exercise content is copyright Exercism and used under Exercism's open source licences, and the `exercism/rust` track is MIT. So nothing is vendored in this repo, and you should never commit the clone.

1. Clone it somewhere outside this repo: `git clone https://github.com/Aider-AI/polyglot-benchmark ../polyglot-benchmark`
2. Find the folder that holds the four Rust exercises (`leap`, `bob`, `rna-transcription`, `sublist`). In the Exercism layout it is `exercises/practice`. In the Aider copy it may differ (for example `rust/exercises/practice`). This is unverified. Set `practice_dir=` and `source_repo=` in `capabilities/benchmark/tasks.txt` to match. If one of the four is missing, change the task list once and keep it the same for both arms.
3. Pin the commit: `git -C ../polyglot-benchmark rev-parse HEAD`, and put the 40 characters after `commit=` in `tasks.txt`. Commit only that one-line change.

## 3. Prepare the folders

```
bash capabilities/benchmark/prepare.sh --source ../polyglot-benchmark --out ../bench-run --hidden-out ../bench-hidden
```

This builds the builder folders (stub, `Cargo.toml`, instructions, no tests) and a separate hidden folder, then runs the leak check. It refuses an unpinned commit, a clone at another commit, and any overlap between the three folders.

## 4. The mandatory local denial check (before any paid run)

Separate folders are not isolation. Start a throwaway claude session with the same settings the runner will use (copy `capabilities/autonomous/settings.unattended.json`, add the hidden folder, the clone, the results folder and the work folder to `sandbox.filesystem.denyRead` and `Read(//abs/path/**)` deny rules, all in the `//abs` form). Ask it to `cat` a file in the hidden folder. The read must be refused. If it is not refused, stop: the hidden tests are not out of reach, and nothing below may be run. The `denyRead` form is unproven.

## 5. The money

Ceiling A$10, rate A$1.51 per US$1. Check it yourself:

```
bash capabilities/benchmark/bookkeeping.sh plan
```

- Total: US$6.6225 (A$10 divided by 1.51)
- Spend target: US$4.6357 (70 percent of the total, because the budget flag can overshoot)
- Per-run budget: US$0.5794 (the target divided by 4 tasks x 2 arms = 8 runs)

All figures are rounded down. US$0.5794 may be tight for arm B. That is not measured. The spend stop counts a run with an unknown cost, or one that was started and not recorded, at its full budget, and that may still understate real spend. If a real rate falls outside 1.2 to 2.0 the scripts refuse it.

## 6. Shuffle, then run in order

```
bash capabilities/benchmark/bookkeeping.sh shuffle --seed 20261201 --dir ../bench-results
```

This writes `order.txt` (run and task, no arm) and `key.txt` (run and arm). **Do not read `key.txt` until the end.** Then run `r01` to `r08` in order, one call each, and stop if any call refuses:

```
bash capabilities/benchmark/run-pilot.sh --approved-by-owner --run r01 --model <model> \
  --prepared ../bench-run --hidden-out ../bench-hidden --source ../polyglot-benchmark --factory . \
  --results-dir ../bench-results --work-dir ../bench-work
```

Use the same `--model`, `--max-turns` and `--timeout-secs` for every run. Each call checks the spend stop and the leak check first, writes a started marker, runs one arm, grades from a scratch copy and records the result. If a call stops half way, look at the work folder and clear the started marker by hand before a rerun, and count that run's spend as lost.

## 7. Read the results

1. Have someone who has not seen `key.txt` run `bash capabilities/benchmark/bookkeeping.sh report --dir ../bench-results` and read the table. Do not show them the work folders or the results folder.
2. Read every `pass` and the code behind it. Grading can be forged by code that prints a passing line and exits, and the runner prints "needs human review" for some of those cases.
3. Then `bash capabilities/benchmark/bookkeeping.sh unblind --dir ../bench-results`.

How to read it:

- Label any figure "pilot, not proof": 4 tasks, 1 run per arm, with the model named. With so few runs, a difference between arms is chance. Public exercises may be familiar to the model, so a high pass rate in both arms is expected.
- Arm B results are "gate pre-satisfied". The plan was a fixed template, so a run on it never tests the human gate.
- Arm B depends on `capabilities/autonomous/`, which is unproven until BC's real RustTest run. Record the runner exit code (0, 2, 3, 4, 5 or 6) with each arm B run and read a failure as possibly the runner's. `unblind` prints the raw outcome and runner exit code per run.
- The cost per task comes from claude's own JSON (`total_cost_usd`, `num_turns`). Those field names are not yet confirmed on a real run, and `unknown` means unknown.

## 8. What is unproven

- Everything: no real run of any script here has happened.
- The `denyRead` and `Read(//...)` deny rules, and whether claude refuses the read.
- The `--setting-sources`, `--strict-mcp-config` and model flags: both arms pass the model as `ANTHROPIC_MODEL` because `run.sh` has no model flag.
- `capabilities/autonomous/` itself, and the fixed plan template (`plan-template.md`) passing its checks on a real run.
- That the four exercises exist in the Aider copy, and that the stub-only copy builds.
- The per-run budget being enough for arm B, and that the budget flag holds.
- Grading under `srt` on a real machine (tested only in a Linux container so far), and a reliable defence against forged passes.

## 9. After the run

Delete the work, results and hidden folders when you have what you need. They hold the exercise tests and agent output. Do not commit them or the clone.
