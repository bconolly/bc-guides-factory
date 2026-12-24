# Proposal: switch this repo to one plan per feature

Status: owner accepted D-1 to D-4 on 24/12/2026 ("Yes, happy with all four"). The build plan is not approved yet. No code until the tasks are in `plan.md` and `plan-approval` has the owner's yes.

Builds on `parallel-items-proposal.md` (P1, built) and `second-feature-proposal.md` (P2, planned). The layout, branch rule and gate rules are in `template/docs/parallel-items.md` and are not repeated here.

## Problem

P1 is built but this repo does not use it: there is no `docs/plan/items/`, so every session shares one plan, marker and progress record.

Measured 24/12/2026 with `git merge-tree`:
- The heads of #198, #199, #202 and #203, merged in pairs: all six pairs conflict on `plan.md`, `APPROVED`, `progress.md` and `docs/harness-changes.md`. Four also conflict on `deferred.md`.
- #201 and #169 already conflict with `main`.

Ids collide too. `plan.md` records that the S40 criteria were renumbered twice after merges.

## What blocks the switch

| # | Blocker | Where |
|---|---|---|
| B1 | The first-feature start refuses while any task is unfinished. P2, S17 to S20, S31, S32, S34 and S35 still have some | `template/.claude/skills/intent-interview/SKILL.md` |
| B2 | The harness guard matches commits to tasks from the root `progress.md` only. Moving that file would leave older commits with no task | `tests/harness_guard_test.sh`, `task_of` |
| B3 | `docs/harness-changes.md` is one shared table, so it would keep conflicting | `tests/harness_guard_test.sh`, `CHANGES` |
| B4 | Item plans and markers are not in the owner-review rules or the protected paths | `.github/CODEOWNERS`, `template/.github/CODEOWNERS`, `template/.github/scripts/check-patterns.sh` |
| B5 | The SRE report reads only the root `plan.md` and `progress.md` | `capabilities/sre/project/.github/sre/records.py` |
| B6 | Root `intent-interview`, `plan-approval`, `bugfix`, `security-plan` and `existing-code` are older than the template copies | `.claude/skills/` |
| B7 | Open findings in the skills and agents B6 would copy. A feature can pass security review with no `security.md` of its own (P1-T3a-code-8), and a widened bug can get a lighter review (P1-fix1-code-6). P1-T3a-code-8 and P1-T3a-sec-25 are marked to fix before P2-T4 | `docs/plan/deferred.md` |

B4 also affects installed projects that already use items.

The unattended runner is not a blocker. It refuses to start without a root `plan.md`, which is the safe result, but unattended runs will not work in this repo after the switch.

## Acceptance criteria

Numbers start after AC-174, the highest on any open branch today. Check again when these go into `plan.md`.

- AC-175: `docs/plan/items/<id>/plan.md` and `APPROVED` have the same code owner and protected-path treatment as the root pair, here and in the template.
- AC-176: The harness guard finds a commit's task in the root, item and archived progress records. Moving a record unchanged between those places never changes its answer. A task id found in two records, or a linked record, fails the guard.
- AC-177: Each item records harness changes in `docs/harness-changes/<id>.md`. The guard reads those files with the existing table. The Baseline line stays in `docs/harness-changes.md` and is still pinned.
- AC-178: The SRE report counts done rows from the root, item and archived records, and cites the file each came from.
- AC-179: In a throwaway repo, two item branches that each plan, approve, record progress and add a harness row merge in either order with no conflict, and each branch's gate still picks its own item.
- AC-180: After the switch, every task unfinished on `main` is in exactly one item plan with its criteria, no finished task is, and the old plan and progress record are in the archive unchanged.
- AC-181: `security-reviewer` stops when a feature's named `security.md` does not exist. Work added to a bug after its first review gets a full first-turn review. The item commands refuse a linked item folder or marker.

## Tasks

Slice S50 (S47 to S49 are used by #201). Each task is test first and at most 400 lines. Sizes are estimates.

| Id | Task | AC | Files | Lines | Properties |
|---|---|---|---|---|---|
| S50-T1 | Protect item plans and markers | AC-175 | both `CODEOWNERS`, `check-patterns.sh`, `tests/check_patterns_test.sh`, `tests/pr_check_test.sh`, harness row | 80 | for generated valid ids, the item pair is protected; other files in the item folder are not |
| S50-T2 | Guard reads every progress record | AC-176 | `tests/harness_guard_test.sh`, harness row | 200 | splitting one record across folders, in any order, gives the same task for every commit |
| S50-T3 | One harness-changes file per item | AC-177 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` (header note), `capabilities/benchmark/HILLCLIMB.md` | 180 | rows split across files are accepted exactly when the joined table is |
| S50-T4 | SRE report reads items | AC-178 | `records.py`, `capabilities/sre/README.md`, `tests/sre_test.sh` | 200 | totals do not depend on how rows are split across folders |
| S50-T5 | Two branches merge cleanly | AC-179 | `tests/parallel_items_test.sh`, `tests/run-all.sh`, harness row | 200 | n/a, one scripted scenario |
| S50-T6 | Close the item review and link gaps | AC-181 | `template/.claude/agents/{security-reviewer,code-reviewer}.md`, `template/.claude/skills/{bugfix,plan-approval}/SKILL.md`, `tests/template_test.sh`, harness row | 250 | n/a, prose with static checks |
| S50-T7 | Root skills match the template **[owner accepts]** | AC-179 | root `.claude/` | copy | n/a |
| S50-T8 | Make the switch **[owner approves]** | AC-180 | `docs/plan/` only | moves | n/a, one-off; checked by a throwaway script whose output goes in the PR |

Order: T1 to T7, then T8 alone. T7 brings forward the root upgrade in P2-T4; the real run in P2-T4 stays in P2.

S50-T6 closes P1-T3a-code-8, sec-24 and sec-25, and P1-fix1-code-6 to code-8, sec-4, sec-6, sec-9 and sec-13 to sec-15. It replaces the repair task planned for P2. Split it if it passes 400 lines.

## The switch (S50-T8)

1. Freeze: no other branch changes the plan until this merges.
2. Finish S50 and record it done, so the slice making the switch is not itself moved.
3. Move the root `plan.md` and `progress.md` to `docs/plan/archive/root-<yyyymmdd>/`.
4. Create the item folders. Each gets its unfinished tasks and their criteria, with ids unchanged.
5. Leave the root `deferred.md` in place. New findings go in the item's own file. Only `FEAT-deferred` edits the root one, because its tasks close those rows.
6. The owner approves the root marker for the shared files. Merge to `main`.
7. Each item is approved on its own branch when its work starts.

After this, `main` itself refuses code edits. That is how the P1 gate works: code changes only on an item's branch. Until P2's close step exists, a finished item's marker still opens code edits on its branch, so never reuse a branch name.

Suggested items:

| Item | Holds |
|---|---|
| `FEAT-close` | P2 |
| `FEAT-gateway` | S17 to S20 (each needs the one before) |
| `FEAT-installer` | S31, S32 |
| `FEAT-headers` | S34 |
| `FEAT-deferred` | S35 (S33 was finished by #199) |

New task ids start with the item id, for example `FEAT-close-T5`, so two sessions cannot pick the same one. S50-T2 and S50-T4 must show their readers accept that form.

## What still conflicts afterwards

- Two features that edit the same code or test file, including the suite list in `tests/run-all.sh`.
- `docs/evals.md` and `docs/eval-tasks.md` stay shared. Already logged as P1-T3-code-14, planned in S35-T8.
- `intent.md`, `architecture.md` and `security.md` stay shared on purpose. A change to one blocks code edits on every item until re-approval, so a feature keeps its design in its own folder until P2's close step exists.

## Risks

| Risk | Handling |
|---|---|
| The guard is weakened while it is being changed | T2 and T3 keep every existing guard check. Any changed check needs its reasoned row, as now |
| A task is lost in the switch | AC-180 compares task ids before and after. The old plan stays in the archive |
| An open branch still edits the root plan | It will conflict on merge. Merge or park it first (D-1) |
| Undo | Before any item is approved, revert the T8 merge |

Cost: not estimated. New dependencies: none.

## Owner decisions (24/12/2026)

- **D-1, open PRs.** merge #198, #202 and #203 first, one at a time (#199 merged 24/12/2026). Bring #201 in as its own item after the switch. Park #169, which is 289 commits behind and changes the same hooks and skills as P1.
- **D-2, item grouping.** the table above.
- **D-3, scope of the switch.** a one-off for this repo. The alternative is teaching `intent-interview` to split an unfinished plan for every installed project, which is a larger feature.
- **D-4, order.** S50 before P2, since P2 is then the first item built the new way.
