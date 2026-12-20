# Intent: trustworthy long-running unattended runs

Confirmed by the owner on 20/12/2026. The previous intent (unhobbling the harness) is in `docs/plan/archive/intent-unhobbling.md`.

What I intend to do is make long unattended Armature runs trustworthy, as a thin layer on top of Claude Code's own best practices, so Armature is as useful and autonomous as possible while staying safe.

## User and who else is affected

The owner is the only user, owner and reviewer. Affected are projects that install Armature (including on `install.sh --upgrade` and `install.ps1 -Upgrade`) and this repo itself.

## Problem

Armature's enforcement lives in hooks and deny rules that do not load in every session type. Its end-of-run checks run only in the local `autonomous` runner, so a pull request from any other route gets no equivalent check. The template has no `CODEOWNERS`, no `REVIEW.md` and no deny rules for commands that cannot be undone. This is not a reaction to one failed run. The guiding rule is the thinnest possible layer: use what Claude Code does natively and do not rebuild it in Armature.

## Must-haves

1. `.github/scripts/check.sh` (location chosen by the owner, 20/12/2026) runs in CI on every pull request, with a `CODEOWNERS` file for the files that decide what passes.
2. Deny rules in the template for commands that cannot be undone.
3. A short `REVIEW.md`.
4. A cloud-only Stop hook that calls the same check.
5. A slimmed `CLAUDE.md`: keep what Claude cannot see from the code, and move every rule that can be enforced into a deny rule, a hook or a CI check.

## Out of scope

- Claude Ship and Approvals.
- Deploy-key environments.
- The owner's personal auto mode and sandbox settings.
- Redesigning the local `autonomous` runner.
- The parked S8.1 and S8.2 tasks from the previous plan.
- Relayed owner answers through a Projects coordinator. This stays an open question and is not built in this plan.

## Platform

The factory repo and the template that installs into projects. Bash, Python and jq. The cloud route targets Ubuntu sessions.

## Success measures

1. A pull request that weakens a test or touches a protected file fails CI.
2. The Stop hook exits 0 on a clean clone and 2 with a broken test, shown in a fresh clone.
3. The slimmed `CLAUDE.md` loses no rule that a deny rule, hook or CI check does not already enforce, and the installer tests still pass.
4. `bash tests/run-all.sh` passes.
