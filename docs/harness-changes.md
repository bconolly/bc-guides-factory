# Harness changes

One row per rule, step, agent or test removed, changed or added under `template/.claude/`, `template/CLAUDE.md`, `capabilities/autonomous/` or the gate checks in `tests/`. `tests/harness_guard_test.sh` fails when a changed path has no row, or a gate check in `tests/fixtures/gate-tests.txt` is gone without a `removed` or `changed` row that gives a reason. The Item column names the path or the check.

Baseline: 25d90204c23a97afe9728c2975a53c1f92cd629b

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
