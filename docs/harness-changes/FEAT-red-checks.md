# Harness changes: FEAT-red-checks

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 30/12 | RC1 | FEAT-red-checks-T1 | .github/workflows/test.yml | changed | The `macos` job no longer runs on pull requests. It still runs after merge to main or by hand, with the same steps, so a Mac-only fault shows only after the merge. The Windows job's comment is shortened to one line. | AC-1 |
| 30/12 | RC1 | FEAT-red-checks-T1 | tests/ci_test.sh | changed | Pins the new condition, shared with the Windows job, and adds two checks that refuse it removed or changed. No check is removed. | AC-1 |
| 30/12 | RC1 | FEAT-red-checks-T2 | template/.github/workflows/check.yml | changed | Three jobs replace the two-run matrix. `tests-and-links` runs the check and says whether protected files alone fail it, `approval` waits in the `protected-changes` environment, and `check` passes only with passing tests and, for protected files, GitHub's record of the approval. `check` also reads this repository's Actions runs. | AC-2 to AC-6, AC-9 |
| 30/12 | RC1 | FEAT-red-checks-T2 | .github/workflows/check.yml | changed | The same file as the template's, byte for byte. | AC-2 to AC-6, AC-9 |
| 30/12 | RC1 | FEAT-red-checks-T2 | template/docs/security-checks.md | changed | The Merge gate section gives the three results, the one-time setup, how to approve and what happens without it. | AC-7 |
| 30/12 | RC1 | FEAT-red-checks-T2 | template/.claude/skills/close-feature/SKILL.md | changed | Close goes on while the approval is waiting or is all that is missing, on the old workflow too, and has the owner approve after the close commit is pushed. | AC-7 |
| 30/12 | RC1 | FEAT-red-checks-T2 | .claude/skills/close-feature/SKILL.md | changed | The same file as the template's. | AC-7 |
| 30/12 | RC1 | FEAT-red-checks-T2 | tests/ci_test.sh | changed | Pins the three jobs and runs their scripts with a fake `gh` and `check.sh`. The matrix checks give way to checks on needs, `always()`, the environment, grants, the skip and the approval record; a protected change in this repository now hands on `protected: true` and fails `check` without an approval. For the shipped `check.yml` alone, the read-only sweep takes an exact list of grants. | AC-2 to AC-6, AC-9 |
| 30/12 | RC1 | FEAT-red-checks-T2 | tests/template_test.sh | changed | Adds checks for the close wording on waiting and approving. No check is removed. | AC-7 |
