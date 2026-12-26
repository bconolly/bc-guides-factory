# Intent: one copy of each check (FEAT-dry)

Status: draft, 25/12/2026. Not approved. No code until the owner approves `plan.md`.

What the owner intends: remove the older duplicated checks and rules found while building S50-T6, so each security check has one implementation. Source: `docs/plan/deferred.md`, rows S50-T6-fix1-code-6, S50-T6-fix1-code-7 and S50-T7-sec-16 (no test compares most Markdown copies in root `.claude/`). The rule: `template/.claude/agents/commissar.md:15` and `inquisitor.md:23` (4a).

## Users and who is affected
- The owner, who accepts every `.claude/` change.
- Projects that install or upgrade Armature, because hooks and skills ship to them.

## Problem
- The 12 duplicates are older than the rule. A task that touches one copy now gets a blocking review finding.
- One has already drifted. The approval command hashes `plan.md` with Git's line-ending filters and the gate hashes it without. Tried on 25/12/2026 in a throwaway repo: a plan with Windows line endings under `* text=auto` was approved with the documented hash, and the gate refused code edits. It fails closed, so it blocks work but opens nothing.
- One protected-file list is short: `bugfix` steps 5 and 9 leave out `CLAUDE.local.md`. The gate still refuses the edit, only later.

## Must-haves
- One implementation of each check that can sensibly be shared.
- No plan gate decision changes.
- Each copy that stays has a written reason, and a test where drift would matter.

## Out of scope
- New checks other than the drift check (AC-12), new features, and rewording rules that already match.
- Copies the two rows do not name, except where the same fix covers them. The `--slice` id check in `capabilities/autonomous/{run,check}.sh` and the link tests in `install.sh` and the capabilities stay as they are.
- The other open rows, such as S50-T6-fix1-sec-8.

## Platform
Bash, awk, jq and Markdown in this repo. No screens, no new dependency.

## Success measures
- All three deferred rows can be closed as `fixed in <task id>`.
- Every existing plan gate check passes with its assertion unchanged.
- Fewer copies: the table in `architecture.md` gives before and after for each.

## Owner's answers (26/12/2026)

Given in the owner's coordinating session as "yes to all", and checked in its transcript. They settle these choices only: the plan is not approved.

1. The plan gate file may change, so the shared-files hash is in one place (T2). Every existing test must still pass.
2. If `item-load.sh` is missing or broken, both Stop hooks block and say so in every project (T4).
3. Changed hooks and skills may be copied into root `.claude/` for T2 to T5, in principle. The owner still accepts each task's files after both reviews.
4. The rules agents read stay as separate copies, with a test that pins the wording.

## Before approval

FEAT-close and FEAT-tidy-T2 have changed some of these files since 25/12/2026, and FEAT-overlap will change more. Once FEAT-overlap is merged, check `architecture.md` against main, then ask the owner. Known so far: `item_id_valid` now also refuses an id that starts with `-`, so the property of T1 needs that exception too.
