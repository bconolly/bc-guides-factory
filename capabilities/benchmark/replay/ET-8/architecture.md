# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use fakes; none calls a real model or spends money.

## Interfaces for this task

`capabilities/autonomous/run.sh` runs one `claude` call for a slice and stops it when the timeout passes or the runner is interrupted. `capabilities/_lib/proc.sh` already holds the shared process helpers (`proc_ok`, `proc_spawn`, `proc_stop`, `proc_signal`), and `capabilities/_lib/claude-run.sh` builds the `claude` command line without starting it.

| Item | Contract |
|---|---|
| Start and stop | `run.sh` sources `proc.sh`, starts `claude` with `proc_spawn` from the project folder, runs its timeout timer as a second `proc_spawn` process that touches the timeout marker and then `proc_stop`s `claude`, and stops the timer, the interrupted `claude` and any leftovers with `proc_stop` and `proc_signal`. `run.sh` holds no `kill -TERM` or `kill -KILL` of its own. |
| No `setsid` | When `proc_ok` fails (the host has no `setsid`), `run.sh` refuses with exit 2 before `claude` starts, and the report names `setsid`. |
| Command line | `run.sh` gets the `claude` command from `claude_argv` (same arguments and environment as before), not from `claude_invoke`. |
| Benchmark copy | `run-pilot.sh` copies `proc.sh` with the other `_lib` files `run.sh` sources, and the benchmark README names it in the arm B copy list. |
| Unchanged | Exit codes, the report, the budget and turn flags and the sandbox settings are as before. |

The reference check is `tests/autonomous_test.sh`: the whole file runs here. It adds a check that `run.sh` sources `proc.sh`, uses `proc_spawn` and `proc_stop` and holds no `kill -TERM` or `kill -KILL`, and a check that a run on a host without `setsid` exits 2 before `claude` starts with `setsid` in the report.

## How to run it

n/a
