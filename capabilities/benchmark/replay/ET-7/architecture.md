# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use fakes; none calls a real model or spends money.

## Interfaces for this task

`capabilities/benchmark/hillclimb-state.sh` keeps a hill-climb flow in a directory the owner names with `--dir`. Every command that writes takes a lock on `<dir>/_state.json` (through `spend_lock` and `spend_unlock` in `capabilities/_lib/spend.sh`) and releases it when the script exits.

| Item | Contract |
|---|---|
| Lock release | The release at exit must not put the directory path into code that the shell parses again. A `--dir` such as `John's runs` or one that holds `$(...)` must init, record, score `--write` and best without a shell error, must not run any command named in the path, and must leave no lock file behind. |
| `init` | After it takes the lock it checks again whether `<dir>/_state.json` exists, and refuses (exit 2, a message that the directory already holds a flow) when it does, so two `init` calls racing on one directory cannot both write. |
| Unchanged | Usage text, exit codes, the files written and their contents are as before for a plain path. |

The reference check is `tests/hillclimb_state_test.sh`: the whole file runs here, and it adds, for two odd directory names, checks that init exits 0 with no shell error, that record, best and score `--write` work, that the embedded command did not run, and that no lock is left behind.

## How to run it

n/a
