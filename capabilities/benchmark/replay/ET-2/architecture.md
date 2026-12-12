# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure.

## How to run it

n/a
