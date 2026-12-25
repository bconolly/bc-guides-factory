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

## Open questions (owner only)

1. **May the plan gate file change?** T2 moves the shared-files hash out of `plan-gate.sh` into `item-dir.sh`, which the gate already loads in item mode.
   - Recommendation: yes, with the proof in `security.md`. If no, drop that part of T2; the recipe then stays in two places that an existing test runs end to end.
2. **If the new loader file is missing, should the two Stop hooks block in every project?** Today, with `item-dir.sh` missing, a project with no `items/` folder carries on. T4 keeps that. The new outcome is only for a missing or broken `item-load.sh`.
   - Recommendation: yes, block and say so. If no, leave both copies and pin them as equal; any later edit to them would still be a blocking finding.
3. **Do you accept byte copies into root `.claude/` for T2 to T5?** `security.md` allows such copies only for the tasks you named, and tests fail if a root script differs from the template.
   - Recommendation: yes, one acceptance per task, after both reviews.
4. **Is it right to leave the rules agents read as copies?** Agents and skills cannot include each other. A test that pins the wording is the best available for the owner's-words rule, the widened-work rule, the 40 hex wording and the data rule.
   - Recommendation: yes.
