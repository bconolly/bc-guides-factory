# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the judge runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| T1-sec-2 | T1 | `runs-on: windows-latest` is a moving image label; pinning e.g. `windows-2022` would make runs reproducible (.github/workflows/installer-windows-pr.yml) | security-reviewer | open |
| T1-sec-3 | T1 | The `paths` filter means edits to the workflow file itself do not trigger the job; noted as fine for security (.github/workflows/installer-windows-pr.yml) | security-reviewer | open |
| T1-sec-5 | T1 | STRIDE row "Windows PR CI" in docs/plan/security.md still says "open (planned)"; mitigations and tests are in place | security-reviewer | open |
| T2-code-1 | T2 | The property loops use a fixed seed (`RANDOM=20260101`), so CI never explores new cases; could take `PROP_SEED` and print the seed (tests/install_test.sh:859) | code-reviewer | open |
| T2-sec-2 | T2 | `is_rust_stack` treats a hyphen as a word break, so "not-rust" counts as Rust; intended and matched by the oracle (install.sh:91) | security-reviewer | open |
| T2-sec-3 | T2 | The bash-4-expansion check interpolates `$ROOT` unquoted in the check string, so it breaks on a checkout path with spaces (tests/install_test.sh:887) | security-reviewer | open |
| T1.2-sec-4 | T1.2 | settings_ok does not compare sandbox deniedDomains, filesystem allowWrite or excludedCommands with the Baseline (tests/harness_guard_test.sh) | security-reviewer | open |
| T1.2-sec-5 | T1.2 | gates_unmet matches gate checks by name only, so a kept name with a weakened body passes (tests/harness_guard_test.sh) | security-reviewer | open |
| T1.2-sec-6 | T1.2 | row_has matches the Item cell by substring, so a longer path can count as a row for a shorter one (tests/harness_guard_test.sh) | security-reviewer | open |
| T1.2-sec-7 | T1.2 | tests/run-all.sh is not in HARNESS_PATHS, so removing harness_guard from the suite list needs no change-record row (tests/harness_guard_test.sh) | security-reviewer | open |
| T1.2-code-4 | T1.2 | The first-committed gate list falls back to the staged copy when no adding commit is found, instead of failing (tests/harness_guard_test.sh:86) | code-reviewer | open |
| T1.3-sec-3 | T1.3 | check-commit-size.sh and install.sh keep inline lock-file lists that can drift from template/.github/scripts/lock-files.txt; move both onto it | security-reviewer | open |
| T1.3-sec-4 | T1.3 | check-duplicates.py load_lock_names exits 1 with a traceback when lock-files.txt is missing, not the documented exit 2 | security-reviewer | open |
| T1.3-sec-5 | T1.3 | lock-files.txt is a skip list for the duplicate counter; cover it with the duplicate-allowlist boundary when T2.2/T2.4 make the check blocking | security-reviewer | open |
| T1.4-code-1 | T1.4 | seeded env property only generates PZ<digit>_ names, so a broken prefix anchor in claude_env (X_LC_Y, ANTHROPICX, CLAUDE_CODEX) would pass; add near-miss prefixes (tests/autonomous_test.sh) | code-reviewer | open |
| T1.4-code-2 | T1.4 | capabilities/benchmark/README.md arm B copy list omits capabilities/_lib/claude-run.sh | code-reviewer | open |
| T1.4-sec-1 | T1.4 | run-pilot.sh arm A keeps its own claude_env allowlist (no RUSTUP_TOOLCHAIN pin, same function name); move it onto capabilities/_lib/claude-run.sh | security-reviewer | open |
| T1.4-sec-2 | T1.4 | claude_invoke does not check claude_env ran first; refuse when CLAUDE_ENV is unset (capabilities/_lib/claude-run.sh) | security-reviewer | open |
| T1.4-sec-3 | T1.4 | ARMATURE_PASS_ENV names resolve unexported shell variables via ${!v-}; restrict to exported names when replay reuses the lib | security-reviewer | open |
| T1.5-sec-2 | T1.5 | ROOT_HARNESS (replay.sh:103) repeats the root entries of TASK_GUARD_PATHS (capabilities/_lib/git-safe.sh); define the root mirror list once and build both from it | security-reviewer | fixed in T1.7 |
| T1.5-sec-3 | T1.5 | gitx does not clear GIT_COMMON_DIR, GIT_CONFIG_COUNT/KEY_n/PARAMETERS or GIT_CEILING_DIRECTORIES (capabilities/_lib/git-safe.sh); owner-set only | security-reviewer | open |
| T1.6-sec-1 | T1.6 | carried to T1.7: --approved-by-owner refusal, gate/start/record under spend_lock, ledger path outside every repository and not redirectable, spend_init before the first run, test "refusal leaves no folder and no row" | security-reviewer | fixed in T1.7 |
| T1.6-sec-2 | T1.6 | spend_start checks the rate with spend_positive, not spend_rate_ok; use spend_rate_ok when T1.7 wires the ledger (capabilities/_lib/spend.sh) | security-reviewer | fixed in T1.7 |
| T1.6-sec-3 | T1.6 | if capabilities/_lib/spend.sh is missing, run.sh exits 1 via set -u before refuse and the report trap; check SPEND_RUN_CAP_USD after sourcing and exit 2 (capabilities/autonomous/run.sh) | security-reviewer | open |
| T1.6-sec-4 | T1.6 | capabilities/benchmark/replay/limits.env has no upper bound and is not a protected path; add it to the T2.2 boundary list or show total_aud in the T1.7 owner approval | security-reviewer | fixed in T1.7 |
| T1.8-sec-5 | T1.8 | export_head leaves its temp index and path-list files in $tmp when the find delete step fails (capabilities/benchmark/audit.sh); no secrets | security-reviewer | open |
| T1.9-sec-1 | T1.9 | move the regular-file and non-symlink check into measures_last so replay_audit_cost gets it too (capabilities/_lib/measures.sh) | security-reviewer | open |
| T1.9-code-4 | T1.9 | carried to T1.7: write build_cost_usd, wall_secs, rounds, inharness_findings, checks_passed, checks_run to measures.tsv (names replay-summary.sh reads) and record them in the T1.9 contract row | code-reviewer | fixed in T1.7 |
| T1.7-sec-9 | T1.7 | grade is the exit status of a check that runs builder code in the builder tree, so library exit(0) or edited non-test files (Cargo.toml, build.rs, conftest.py, package.json) can still pass; record as residual on security.md row 39 and mark that row mitigated; optionally overlay build manifests from HEAD (capabilities/benchmark/replay.sh grade_exit) | security-reviewer | open |
| T1.7-sec-10 | T1.7 | ARMATURE_PASS_ENV reaches grading with no denylist (can override PATH, HOME, TMPDIR, carry a proxy credential) and resolves unexported shell variables; separate grading list or refuse those names, export-only names, note in replay README (capabilities/_lib/grade-env.sh) | security-reviewer | open |
| T1.7-sec-11 | T1.7 | grade_exit passes no --hide, so builder code at grading time can read the factory checkout (reference solution), out, the ledger folder and scratch; pass --hide as run-pilot.sh does (capabilities/benchmark/replay.sh) | security-reviewer | open |
| T1.7-sec-12 | T1.7 | replay README Grade bullet still says only tests added or changed between BASE and HEAD are copied; code now replaces every test-path file (capabilities/benchmark/replay/README.md) | security-reviewer | open |
| T1.7-sec-13 | T1.7 | check_instrument does not cover template/.claude/skills/build-slice/finding-stats.sh run from the working tree, and nothing ties the script's own folder to the factory found from the current directory (capabilities/benchmark/replay.sh check_instrument) | security-reviewer | open |
| T1.7-sec-14 | T1.7 | on_exit kills only the direct child; grandchildren rely on srt or timeout passing the signal; consider a process-group kill and a no-leftover-process test (capabilities/benchmark/replay.sh on_exit) | security-reviewer | open |
| T1.10-code-5 | T1.10 | ET-3 fixture names SPEND_AWK_SHOW as already present, but it does not exist at the task base (added by the solution); say the bash show function in spend.sh instead, then re-qualify and re-ask the owner before T1.11 (capabilities/benchmark/replay/ET-3/architecture.md:7) | code-reviewer | open |
| T1.10-sec-3 | T1.10 | on macOS srt denyRead blocks /tmp instead of giving a private writable /tmp, so a check needing /tmp may fail to grade there (capabilities/_lib/grade-env.sh GRADE_SANDBOX_ARGS) | security-reviewer | open |
| T1.10-sec-4 | T1.10 | the private /tmp tmpfs has no size cap, so a check can use host memory until the grading timeout; needs srt support (capabilities/_lib/grade-env.sh) | security-reviewer | open |
