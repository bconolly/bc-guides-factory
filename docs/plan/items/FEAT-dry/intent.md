# Intent: one copy of each check (FEAT-dry)

Status: the owner approved `plan.md` on 26/12/2026.

What the owner intends: remove the older duplicated checks and rules found while building S50-T6, so each security check has one implementation. Source: `docs/plan/deferred.md`, rows S50-T6-fix1-code-6, S50-T6-fix1-code-7 and S50-T7-sec-16 (no test compares most Markdown copies in root `.claude/`). Added since: FEAT-overlap.FEAT-overlap-T1-sec-5 (the task id rule), P1-T6-sec-8 (the Stop hook fallback), and FEAT-overlap-T2-sec-6, the third copy of the item marker check, which the owner accepted only until this item merges the three (`docs/plan/archive/FEAT-overlap/progress.md`). The rule: `template/.claude/agents/commissar.md:15` and `inquisitor.md:23` (4a).

## Users and who is affected
- The owner, who accepts every `.claude/` change.
- Projects that install or upgrade Armature, because hooks and skills ship to them.

## Problem
- The 12 duplicates are older than the rule. A task that touches one copy now gets a blocking review finding.
- One has already drifted. The approval command hashes `plan.md` with Git's line-ending filters and the gate hashes it without. Tried on 25/12/2026 in a throwaway repo: a plan with Windows line endings under `* text=auto` was approved with the documented hash, and the gate refused code edits. It fails closed, so it blocks work but opens nothing.
- Newer work added copies: the item marker check is now in three scripts, and the shared-files hash in two.
- One protected-file list is short: `bugfix` steps 5 and 9 leave out `CLAUDE.local.md`. The gate still refuses the edit, only later.

## Must-haves
- One implementation of each check that can sensibly be shared.
- The gate, the close check and the overlap check use one item marker check.
- No plan gate decision changes.
- Each copy that stays has a written reason, and a test where drift would matter.

## Out of scope
- New checks other than the drift check (AC-12), new features, and rewording rules that already match.
- Copies the rows above do not name, except where the same fix covers them. The `--slice` id check in `capabilities/autonomous/{run,check}.sh` and the link tests in `install.sh` and the capabilities stay as they are.
- The other open rows, such as S50-T6-fix1-sec-8.

## Platform
Bash, awk, jq and Markdown in this repo. No screens, no new dependency.

## Success measures
- All five deferred rows can be closed as `fixed in <task id>`, and the acceptance of FEAT-overlap-T2-sec-6 is no longer needed.
- Every existing plan gate check passes with its assertion unchanged.
- Fewer copies: the table in `architecture.md` gives before and after for each.

## Owner's answers (26/12/2026)

Given in the owner's coordinating session as "yes to all", and checked in its transcript. Answers 1 to 4. Answer 5 and the approval of the plan came by card in the planning session.

1. The plan gate file may change, so the shared-files hash is in one place (T2). Every existing test must still pass.
2. If `item-load.sh` is missing or broken, both Stop hooks block and say so in every project (T4).
3. Changed hooks and skills may be copied into root `.claude/` for T2 to T5, in principle. The owner still accepts each task's files after both reviews.
4. The rules agents read stay as separate copies, with a test that pins the wording.
5. The plan gate file may also change in T7, and the changed files of T7 and T8 may be copied into root `.claude/`, on the same terms: "Yes, same terms (Recommended)" (card, 26/12/2026).

## Before a task starts

The plan was checked against main at `30331a5b` on 26/12/2026. If main has moved, check the files the task names again.
