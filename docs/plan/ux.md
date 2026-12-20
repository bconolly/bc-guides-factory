# UX: trustworthy long-running unattended runs

No screens. The owner chose on 20/12/2026 to skip the mockups, so the acceptance criteria come from the must-haves and success measures in `docs/plan/intent.md`. They state outcomes only. How each is met is for the architecture. The previous plan's UX is in `docs/plan/archive/ux-unhobbling.md`.

## Acceptance criteria

- AC-1: One check script, `.github/scripts/check.sh` (location chosen by the owner, D-1, 20/12/2026), runs in CI on every pull request. A pull request that deletes, shortens or skips a test, or changes a protected file, fails it. A pull request that changes only unprotected docs passes. The docs name the one CI job the owner requires in the branch rules.
- AC-2: A `CODEOWNERS` file lists every file that decides what passes (hooks, settings, agents, skills, workflows, the check script, the approval marker and the tests). Because the owner works alone, no review is required by it. The steps for the branch rules the owner sets in GitHub are written down.
- AC-3: The template's settings hold deny rules for commands that cannot be undone: throwing away uncommitted work, merging, publishing, deploying and deleting data. The unattended settings and the template settings draw on one list, and a test fails if the two drift apart.
- AC-4: A short `REVIEW.md` is installed. It says what failure means here, asks for a file and line as evidence, skips what CI already checks, and caps nits at five. It is listed in `CODEOWNERS`.
- AC-5: A Stop hook runs only in a cloud session and calls the same check script as CI. In a fresh clone it exits 0 when the checks pass and 2 with a test broken on purpose, and the output is shown. After repeated failures it stops sending Claude back and says the check is still failing; it never reports success. The two existing Stop hooks keep working.
- AC-6: `CLAUDE.md` is slimmed. It keeps what Claude cannot see from the code, and each kept rule says why. No rule is lost unless a deny rule, a hook or a CI check already enforces it. The slice record lists each rule that was removed or moved and where it is now enforced.
- AC-7: Armature stays a thin layer. Each addition names the Claude Code feature it uses and none rebuilds a native feature. Any exception is recorded with its reason.
- AC-8: Approvals and security still hold. Code cannot be written before the owner approves the plan, and only the owner's own message or card click accepts a finding, a drop or a slice. The existing gate tests pass, no test is deleted, skipped or weakened, and the deny rules and the sandbox are unchanged or stricter.
- AC-9: The changes reach installers on `install.sh --upgrade` and `install.ps1 -Upgrade`, this repo runs the same harness after its own upgrade, and `bash tests/run-all.sh` passes.
- AC-10: Relayed owner answers through a Projects coordinator are not built. The open question is recorded in `docs/plan/deferred.md`, and the rule that only the owner's own message in the session counts stays unchanged.
