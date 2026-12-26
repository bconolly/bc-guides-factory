# UX: clear the S50 list (FEAT-tidy)

No screens. The users are the owner and agents in the owner's session.

## Mockups

Proposed terminal output, not built, except the first.

A pull request that changes an item's plan. This is what the template's `check.sh` prints today, tried in a clone:

    PASS tests-unchanged
    FAIL protected-untouched: changed: docs/plan/items/FEAT-dry/plan.md
    PASS no-outside-symlinks
    CHECKS FAIL

An unattended run in a project with one plan per feature. The exit code is 2, as for every refusal:

    this project has docs/plan/items; unattended runs work only with a single docs/plan/plan.md

A record the deferred check would now skip. The exit code is 2:

    Record too deep to read: docs/plan/archive/old/FEAT-a/progress.md

A proxy variable named for a replay. The run goes on:

    ARMATURE_PASS_ENV: HTTPS_PROXY is reserved, so grading does not get it

A generated test in CI:

    property seed: 1482 (PROP_SEED=<n> replays it)

## Acceptance criteria

- AC-1: Every pull request to this repo runs the job `check`. It fails a pull request that changes a root or item `plan.md` or `APPROVED`, or another protected file, and passes one that changes none and weakens no test.
- AC-2: CI here fails when a tracked file holds a hidden character, using the template's script. The root copy of that script runs the template's.
- AC-3: The unattended runner refuses to start, and says why, when `docs/plan/items` exists or is a link. Its settings also refuse Claude's edits to any item's `plan.md` and `APPROVED`.
- AC-4: The harness guard names each base in a progress row that is not 40 hex characters or is not in the clone, and each task id that one record holds twice. It reads a base only after a whole `base:` label.
- AC-5: The guard fails, naming file and line, when a harness-changes file has more or fewer than one Baseline line in the main file, a comment or code fence, or an item row whose task is not in that item's plan. The header of `docs/harness-changes.md` states the rules for rows and the folder.
- AC-6: The three checks on this repo's own records are in `tests/fixtures/gate-tests.txt`. The lookup property compares the parsed bases with the generated ones.
- AC-7: The SRE report reads 40 finished features with mockups, says "files and folders" at its limit, and is INCOMPLETE when a record is named in another letter case. It takes ids such as P1-T3a, S9-T1-flaky-1 and S21-merge1. `docs/plan/security.md` has a row for item and archived records.
- AC-8: `check-deferred.sh` exits 2 and names the path when a record lies deeper than one folder, or when `items/` or `archive/` cannot be listed.
- AC-9: The skeleton commands stop on a linked root `plan.md` or `security.md`. Every delete of the root marker starts with the link check.
- AC-10: Both reviewers check copies of a security check on every turn, and both files define "security check" in the same words.
- AC-11: Replay runs when `ARMATURE_PASS_ENV` names a reserved variable: grading leaves it out and says so by name, never by value. The guides state the limits of the sandbox on a Mac, on self-hosted runners and on Ubuntu 26.04, the missing size limit, and the process group.
- AC-12: Each CI run tries new generated cases, prints its seed, and passes for any seed unless there is a defect.
- AC-13: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and each changed harness path has a row.
- AC-14: Every skill command that checks an item uses `check-links.sh --item <id>`, and the script refuses an id given without it. The two halves of the test on option-like ids can each fail.
- AC-15: The Merge gate guide says that GitHub blocks `pull_request_target` by default in public repositories since 02/12/2026, what that looks like on a pull request, and the steps for a policy that allows it for `check.yml` only. A test ties the workflow file and event in those steps to `check.yml`.
