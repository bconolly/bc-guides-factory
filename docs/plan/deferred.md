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
| T3-code-2 | T3 | install.sh still scans for the first `## Project` section outside fences twice (the set-up check and `recorded_stack`, install.sh:56 and :88); install.ps1 now shares one `Get-ProjectSection` helper, so bash should get the same under the DRY rule | orchestrator | open |
| T3-sec-1 | T3 | `Ask` strips only `[\x00-\x1f\x7f]` instead of calling `StripCtl`, so C1 controls and bidi overrides survive in answers; owner-supplied, pre-existing (install.ps1 Ask) | security-reviewer | open |
| T3-sec-3 | T3 | A recorded `- Stack:` line made only of control characters becomes an empty stack, so the Rust-only files are skipped; affects only the owner's own project (install.ps1 Resolve-Stack) | security-reviewer | open |
| T3-sec-4 | T3 | STRIDE row 36 in docs/plan/security.md cites its test as `tests/install_test.sh:816`; cite the test by name, as line numbers move | security-reviewer | open |
| T4-code-2 | T4 | The name extraction stops at the first `'` or `"`, so two names that differ only after an apostrophe compare equal; no current name has one (tests/install_parity_test.sh:10) | code-reviewer | open |
| T5-sec-2 | T5 | An untracked Rust-only file whose hash equals the base goes into `rm_offer`, and its content is in neither git nor the current template; T7 must back it up before removal like any other candidate (install.sh up_rust_only) | security-reviewer | open |
| T5-sec-3 | T5 | The re-check just before removal in T7 should call `rust_only_class` again, not a copy, so there is one link and hash check (install.sh rust_only_class) | security-reviewer | open |
| T5-sec-6 | T5 | `in_work_tree` cannot tell "not a repo" from "git refused" (e.g. safe.directory); for a target that is a subfolder of a refused repo the up_dirty `.git` guard does not apply. Nil impact: an offered file equals the template or base and needs a typed yes (install.sh:112) | security-reviewer | open |
