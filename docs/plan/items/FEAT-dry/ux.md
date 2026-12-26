# UX: one copy of each check (FEAT-dry)

Status: approved with `plan.md`, 26/12/2026.

No screens. The users are the owner and agents in the owner's session.

## Mockups

Proposed terminal output, not built. The plan is approved and unchanged:

    $ bash .claude/skills/plan-approval/check-approved.sh
    approved

It is not. The reason is the gate's own, and the exit code is 1:

    $ bash .claude/skills/plan-approval/check-approved.sh
    check-approved: Plan changed since approval (or the marker has no hash). ...

The gate cannot be trusted to answer:

    $ bash .claude/skills/plan-approval/check-approved.sh
    check-approved: the plan gate did not refuse a protected file

## Acceptance criteria

- AC-1: One command says whether the plan is approved and unchanged. It says yes exactly when the plan gate would allow a code edit. `build-slice`, `bugfix` and `intent-interview` use it and compare no plan hash themselves.
- AC-2: That command says no when the gate is missing, empty, broken or fails to refuse a protected file, and when `jq` is missing.
- AC-3: A plan with Windows line endings, approved with the documented commands, opens the gate with and without a Git `text` attribute.
- AC-4: The shared-files hash recipe is in one shipped script. The gate, the close check and the approval command all use it.
- AC-5: No plan gate decision changes. The old and new gates give the same answer for generated projects, and every existing gate check passes with its assertion unchanged.
- AC-6: Both Stop hooks find the progress record through one loader. With `item-dir.sh` missing they behave as today. With the loader missing or broken, both block and name it.
- AC-7: Skills that need a named branch run `check-links.sh --branch`. No skill, and not the overlap check, holds a raw `git symbolic-ref` command.
- AC-8: `bugfix` names `CLAUDE.local.md` as a protected file. A test fails if a root file the gate protects by name is missing from the `bugfix` or `inquisitor` list.
- AC-9: The benchmark scripts check a full commit id through one function and accept and refuse the same values as before.
- AC-10: Copies that stay are pinned: the id patterns agree with each other, and the data rule is present in every file that has it today.
- AC-11: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and a harness row.
- AC-12: Every file the template ships under `.claude/agents` and `.claude/skills` is byte-identical at the root. The test fails when one drifts, and when it finds no files to compare.
- AC-13: One function says whether an item marker matches: line 2 is the plan hash and line 3 is the item id. The gate, the close check and the overlap check all use it. The gate and the close check answer as before. The overlap check answers as before, except that it never shows an item as approved when its `plan.md` is a link.
- AC-14: `check-deferred.sh` takes the task id rule from `plan-slices.sh`. It gives the same answers as before, and exits 2 when that file is missing or broken.
