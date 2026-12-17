# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use fakes; none calls a real model or spends money.

## Interfaces for this task

`capabilities/benchmark/replay.sh` runs three kinds of child process from the shell, one at a time: the sandboxed grading check, the harness runner and the audit. Each is started in the background and waited for, and the script keeps the child's process id while it runs.

| Item | Contract |
|---|---|
| Start | Every child is started through one shared function, so the three call sites do not repeat the start-and-wait steps. Where `setsid` exists the child leads its own process group; where it does not, the child is started as before. The function returns the child's exit status and clears the recorded child id. |
| Stop | When the script exits (including on INT, TERM or HUP, which still exit 6) while a child is recorded, it stops the child's whole tree: TERM to the child's process group (or to the child alone when there is no group), a wait, then KILL to the group and to every descendant of the child found before the TERM. A descendant that ignores TERM does not survive. |
| Unchanged | The exit codes (0, 3, 4, 5, 6), the grade result, the ledger rows and the files written are the same as before. A run that was not interrupted behaves as before. |

The reference check is `tests/replay_test.sh`. It already holds the earlier interrupt tests; it adds one that starts a run whose grading check leaves two sleeping grandchildren, one of which ignores TERM, sends TERM to the run, and asserts that the run exits 6 and that no process of the run is left. The check here reads only the interrupt-during-grading results of that file: the rest of the file needs the factory's git history, which the grading tree lacks.

## How to run it

n/a
