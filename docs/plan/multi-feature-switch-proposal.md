# Proposal: switch this repo to one plan per feature

Status: the owner accepted D-1 to D-4 on 24/12/2026 ("Yes, happy with all four"). The tasks are in `plan.md`. No code until the owner approves that plan.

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

## Acceptance criteria and tasks

AC-175 to AC-181 and S50-T1 to S50-T8 are in `docs/plan/plan.md`, the one place they are kept.

## The switch (S50-T8)

1. Freeze: no other branch changes the plan until this merges.
2. S50-T1 to T7 are done. S50-T8 closes its own row in the archived record after review; that row is the only change to it.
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

Later on 24/12/2026:
- S50 does not wait for #202, which can also come in after the switch as its own item. #198 and #203 are merged.
- Easy install (#201) and S34 no longer wait for #169 ("Yes"). Their written reasons were edits to the same files, not anything #169 builds.

On 25/12/2026:
- RAG-1 and RAG-2, which came with #202, go in their own item, `FEAT-rag` ("Yes").
- `docs/plan/backlog.md` keeps AC-11 and AC-12 in view after the switch, because they have no tasks to move.
