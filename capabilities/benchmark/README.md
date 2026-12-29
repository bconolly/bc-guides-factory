# Armature benchmark: replay

Replays the factory's own eval tasks against a chosen harness commit, grades the result with the tests from the task's finished commit, and audits it. It needs `capabilities/autonomous/`, `jq` and `git`.

Replay needs `setsid` (from util-linux, present on most Linux; macOS does not ship it, so install a `setsid` from util-linux first). It stops what it started by process group, so without `setsid` it refuses before any model call.

## How to call replay.sh

Run it from the factory repository. It has no `cap.sh run` command.

```
bash capabilities/benchmark/replay.sh --qualify --task ET-2
bash capabilities/benchmark/replay.sh plan --aud-per-usd R --runs-planned N
```

`--qualify` checks that a task fails at its base and passes at its head. It calls no model. `plan` prints the spend limits and the allowance per run. A real run spends money, so it needs `--approved-by-owner` and the owner's approval each time. Its arguments and what it records are in `replay/README.md`.

## Parts

| Part | What it does |
|---|---|
| `replay.sh` | Plans, qualifies and runs one eval task |
| `replay/` | One folder per eval task, and the spend limits (`replay/README.md`) |
| `replay-summary.sh` | `bash capabilities/benchmark/replay-summary.sh <runs root> [--task ET-n]` prints one table row per task and arm |
| `audit.sh` | The fixed auditor that `replay.sh` runs on each result |
| `plan-template.md` | Holds the task table that replay writes into the scratch project's plan |

## If the sandbox will not start

Grading runs code an agent wrote, so use a throwaway machine or virtual machine. It needs sandbox-runtime (`srt`; on Linux also `bwrap`, `socat` and `rg`). Grading on a Mac uses `srt`'s macOS sandbox, which has not been tested with replay.

If `srt` is installed but will not start, do not bypass the sandbox. On Ubuntu 26.04, `srt` 0.0.83 failed to start (`apply-seccomp`, write to `/proc/self/setgroups`; nested user namespaces were capability-restricted), seen on the GitHub `ubuntu-26.04` runner image, so CI's bash job is pinned to `ubuntu-24.04`. The root cause on 26.04 is not proven. `ARMATURE_SANDBOX=none` runs that code with your full account and is not a fix for this (replay refuses it): use Ubuntu 24.04, or an `srt` release that is fixed for 26.04 once one exists (none is known yet).

## Tests

```
bash tests/replay_test.sh
bash tests/spend_test.sh
bash tests/benchmark_evals_test.sh
```

No test calls a real `claude`.
