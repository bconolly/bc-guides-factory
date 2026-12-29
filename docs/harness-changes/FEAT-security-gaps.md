# Harness changes: FEAT-security-gaps

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 29/12 | SG1 | FEAT-security-gaps-T1 | .github/workflows/secrets.yml | added | Runs the template's gitleaks step over the full history on every pull request and push to `main`, read-only and with no stored credentials. | AC-1 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | .gitleaksignore | added | Ignores 3 made-up test strings by fingerprint only, so a new secret in the same file is still caught. | AC-2 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | tests/security_checks_test.sh | changed | Checks the whole shape of the new workflow, that its gitleaks step is the template's, that every ignore entry is a whole fingerprint and that there is no gitleaks config file. No check is removed. | AC-1, AC-2, AC-3 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | tests/ci_test.sh | changed | `secrets.yml` joins the listed workflows of this repository and must be present. The edit helpers move to `_lib.sh` so both suites use them. No check is removed. | AC-1 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | tests/_lib.sh | changed | Holds the edit helpers moved from `ci_test.sh`, unchanged. | AC-1, AC-2 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | template/.github/scripts/run-gitleaks.sh | added | The one place for the gitleaks install and scan lines, with v8.30.1 pinned. The scan now ignores `gitleaks:allow` comments, so a comment cannot silence a real secret. | AC-1, AC-3 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | template/.github/workflows/ci.yml | changed | The gitleaks step calls `run-gitleaks.sh` in place of its own copy of the lines. | AC-3 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | .github/workflows/secrets.yml | changed | Calls the template's `run-gitleaks.sh`, so there is no second copy. | AC-1, AC-3 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | template/docs/security-checks.md | changed | The gitleaks row says allow comments are ignored and what to do instead. | AC-1 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | .gitleaksignore | changed | The comment says why the entries are there. | AC-2 |
| 29/12 | SG1 | FEAT-security-gaps-T1 | tests/security_checks_test.sh | changed | Runs `run-gitleaks.sh` with stand-ins for Go and gitleaks, and refuses edited copies of it. The `ci.yml` check and the comparison now pin the call to the script; the version and scan line they pinned are checked in the script. | AC-1, AC-3 |
| 29/12 | SG1 | FEAT-security-gaps-SG1-fix1 | tests/ci_test.sh | changed | Puts back T1's lines after bringing in main, whose version was taken whole in the merge: `secrets.yml` in the listed workflows, and the edit helpers only in `_lib.sh`. No check is removed. | AC-1 |
| 29/12 | SG2 | FEAT-security-gaps-T4 | armature-monitor: .claude/settings.json (sandbox) | tested | On the owner's Mac (macOS 27.2.1, Claude Code 2.1.358, commit 22f5c8b8) Claude Code starts and `check-sandbox.sh` passes 7 of 7. The test suite passes 1,357 of 1,357 outside the sandbox and 1,109 inside it. The other 248 fail only inside it. The errors read, a sample from every group, come from opening local ports, writing to `/tmp` and starting Chrome. The owner chose to make them pass inside the sandbox as separate work. | AC-7 |
