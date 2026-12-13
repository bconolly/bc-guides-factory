# Harness changes

One row per rule, step, agent or test removed, changed or added under `template/.claude/`, `template/CLAUDE.md`, `capabilities/autonomous/` `tests/run-all.sh` or the gate checks in `tests/`. `tests/harness_guard_test.sh` fails when a changed path has no row, when a gate check in `tests/fixtures/gate-tests.txt` is gone without a `removed` or `changed` row that gives a reason, or when a gate-check line has changed since the Baseline without one. The Item column names the path or the check.

Baseline: 25d90204c23a97afe9728c2975a53c1f92cd629b

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 12/11 | S1 | T1.2 | tests/harness_guard_test.sh | added | The guard that enforces this record; it is itself a harness path, so changing it needs a row. | AC-3 |
| 12/11 | S1 | T1.2 | tests/fixtures/gate-tests.txt | added | The list of gate checks the guard protects; a change to it must be visible here. | AC-3 |
| 12/11 | S1 | T1.4 | capabilities/autonomous/run.sh | changed | The claude call and environment allowlist moved into capabilities/_lib/claude-run.sh so replay can share them; argv and environment are byte-equal (tests/autonomous_test.sh). | AC-1 |
| 12/12 | S1 | T1.7 | capabilities/autonomous/check.sh | changed | The test-path pattern moved to `TEST_PATH_RE` in capabilities/_lib/git-safe.sh so replay grading shares it; logic unchanged (tests/autonomous_check_test.sh). | AC-1 |
| 12/12 | S1 | S1-fix1 | .github/workflows/test.yml | changed | The bash job installs bubblewrap, socat, ripgrep and the pinned srt through setup-ci.sh, and turns off the apparmor unprivileged-userns restriction there when the kernel has it, because tests/replay_test.sh grades with the real srt. | AC-1 |
| 12/12 | S1 | S1-fix2 | .github/workflows/test.yml | changed | ubuntu-latest became Ubuntu 26.04, where srt 0.0.83 fails to start (apply-seccomp setgroups, nested userns capability-restricted); pinned to 24.04 like active-security-e2e, which runs real srt. | AC-1 |
| 12/12 | S1 | S1-fix4 | capabilities/autonomous/README.md | changed | States that ARMATURE_PASS_ENV passes only exported variables; the check moved into capabilities/_lib/pass-env.sh, shared with grading (tests/replay_test.sh "pass env:"). | AC-1 |
| 13/12 | S1 | S1-fix6 | tests/run-all.sh | changed | Now a harness path, because its suite list is what runs the guard; the guard also checks that the list still names harness_guard (tests/harness_guard_test.sh "run-all.sh runs the guard"). | AC-3 |
| 13/12 | S1 | S1-fix6 | tests/harness_guard_test.sh | changed | Compares more settings lists, matches rows exactly, compares each gate-check line with the Baseline, fails when no commit added a path, and treats tests/run-all.sh as a harness path. | AC-3 |
| 13/12 | S1 | S1-fix6 | .github/workflows/test.yml | changed | The bash job runs tests/harness_guard_test.sh as its own step, so dropping harness_guard from the run-all.sh list cannot disable the guard with CI green (tests/ci_test.sh "test.yml runs the harness guard directly"). | AC-3 |
