# Harness changes: FEAT-mac-runner

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 27/12 | FEAT-mac-runner | FEAT-mac-runner-T1 | capabilities/autonomous/run.sh | changed | Starts claude through `setsid` or `perl`, and refuses (exit 2) only when both are missing, so a stock Mac can run it (tests/autonomous_test.sh "without setsid"). | AC-1 |
| 27/12 | FEAT-mac-runner | FEAT-mac-runner-T1 | capabilities/autonomous/README.md | changed | Says the runner needs `setsid` or `perl`, in place of telling Mac users to install `setsid` (tests/benchmark_guide_test.sh "setsid or perl"). | AC-1 |
| 27/12 | FEAT-mac-runner | FEAT-mac-runner-T1 | tests/autonomous_check_test.sh | changed | Edits test projects with a portable helper in place of `sed -i`, which the sed on macOS rejects in that form. No check removed. | AC-5 |
| 27/12 | FEAT-mac-runner | FEAT-mac-runner-T1 | tests/ci_test.sh | changed | Adds the macOS job to the expected lines of test.yml and checks that edits to it are refused. No check removed. | AC-5 |
| 27/12 | FEAT-mac-runner | FEAT-mac-runner-T1 | .github/workflows/test.yml | changed | Adds a macOS job that runs the three autonomous suites under /bin/bash with a read-only token and no secrets. | AC-5 |
