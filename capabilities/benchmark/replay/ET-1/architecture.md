# Architecture

Bash and Python scripts under `capabilities/`, tests under `tests/`, no services, no database. Each script does one job; shared helpers live in `capabilities/_lib/`. Tests are plain bash files that print `ok` or `FAIL` per check and exit non-zero on any failure. Tests use a fake `claude`; none calls a real model.

## Interfaces for this task

| Item | Contract |
|---|---|
| `capabilities/_lib/claude-run.sh` | Sourced, never run. Plain function definitions written as `claude_env() {` and `claude_invoke() {`. Passes `bash -n`. |
| `claude_env <project dir>` | Fills the array `CLAUDE_ENV` with the `NAME=value` entries `claude` may see: the two `GIT_CONFIG_*` pairs that switch `gc.auto` and `maintenance.auto` off, the allowlisted names (`PATH HOME USER LOGNAME SHELL LANG TERM TMPDIR CARGO_HOME RUSTUP_HOME XDG_CONFIG_HOME XDG_DATA_HOME` when set), every exported `ANTHROPIC_*`, `CLAUDE_CODE_*` and `LC_*`, each name in `ARMATURE_PASS_ENV` that is a valid variable name and set, and `RUSTUP_TOOLCHAIN` when `rustup` is on `PATH`. Exits non-zero when `rustup` is installed but reports no active toolchain for the project, so the caller can refuse. |
| `claude_invoke <dir> <prompt> <settings> [claude args...]` | Runs `claude -p <prompt> --permission-mode dontAsk --settings <settings> --setting-sources project --strict-mcp-config --mcp-config '{"mcpServers":{}}'` followed by the extra arguments, from inside `<dir>`, through `env -i "${CLAUDE_ENV[@]}"`. |
| `capabilities/autonomous/run.sh` | Sources `capabilities/_lib/claude-run.sh` (found from its own folder), calls `claude_env` and `claude_invoke`, and holds no `env -i` and no copy of the allowlist. The prompt, every argument in its order and every environment entry `claude` receives are byte-equal to what the script passed before the move. |
| `capabilities/benchmark/run-pilot.sh` | Its copy of the runner also gets `claude-run.sh`, because the copied `run.sh` now sources it. |

The reference check is `tests/autonomous_test.sh`, which already holds the old behaviour's tests. It adds: a golden capture of the arguments and environment the fake `claude` receives, a seeded loop over generated variable names (none outside the allowlist reaches `claude`), and structural checks on `claude-run.sh` and `run.sh` as described above.

## How to run it

n/a
