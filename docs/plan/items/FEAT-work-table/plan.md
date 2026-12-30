# Plan: work table and task-by-task turns (FEAT-work-table)

Status: approved by the owner, 30/12/2026. AC ids are local to this item; outside its folder write `FEAT-work-table/AC-1`.

## Intent

Show all open work in one place, and make a feature wait only for the tasks that share files. Evidence and the owner's words are in `intent.md`.

## UX and acceptance criteria

Text only. The table, the card and the record are in `ux.md`.

- AC-1: The overlap check names the tasks on both sides of each shared file, then lists the tasks here that share files and the tasks that are free. An unreadable Files cell never makes a task free.
- AC-2: What the overlap check finds does not change: same items, same files, same exit codes.
- AC-3: `--table` lists every open item once with approved or not, tasks done and total, next task, what it waits for and last commit date, then items not started and the number landed. It names what it cannot read or see.
- AC-4: `--table` runs from any branch with no item, changes no file or ref, uses no network, and prints no text from a plan or record except ids.
- AC-5: `wait for` lines and the older `wait` and `go ahead` lines are read the same way everywhere. The latest line for an item counts.
- AC-6: `--ready` says `WAITS` for a named task and every task after it, until the other item's archive folder is in this branch. Otherwise it says `READY`. When it cannot tell, it exits 2.
- AC-7: `build-slice` runs `--ready` before each task and stops on `WAITS` or exit 2, keeping the approval.
- AC-8: The owner gets one card for all overlaps, with the free tasks named. Each item's answer is recorded with the owner's words. With no free task, the choices are `go ahead` and `wait`, as today.
- AC-9: The rule for two features reads "take turns, task by task" in one place, and the guide says how to show the table.
- AC-10: With no `docs/plan/items/` folder, behaviour is as today. No hook, gate or settings file changes.
- AC-11: No file this feature ships is over 400 lines, so an install or upgrade still commits it within the size limit. A missing or broken part stops the check with exit 2, never with `none found`.

## Architecture

Three additions to one existing read-only script, which is split in three files because of the 400 line limit, then the wording in three skills and the guide. Details: `architecture.md`.

## Security

Four STRIDE rows in `security.md`. The third gives up some of the gate's cover during a task wait.

## Cost

No paid service and no new CI job. The overlap tests take longer: unknown. Agent tokens: unknown.

## CI and deployment

No workflow changes. Not deployed. Installed projects get it with their next upgrade.

## Slices and tasks

One slice, reviewed per task by both reviewers, because it changes `.claude/`. **[owner]** means `inquisitor` holds the task until the owner accepts. Order: T1, T5, T2, T3, T4. T4 waits for `FEAT-one-approval` (#264).

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-work-table-T1 | Overlap check names the tasks **[owner]** | WT1 Work table | AC-1, AC-2, AC-10 | `template/.claude/skills/plan-approval/check-overlap.sh`, `.claude/skills/plan-approval/check-overlap.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-work-table.md` | 220 | for generated plans, a task is free exactly when no file of it or of an earlier task is shared; the items and files found equal those of the version before |
| FEAT-work-table-T5 | Split the overlap script **[owner]** | WT1 Work table | AC-2, AC-10, AC-11 | `template/.claude/skills/plan-approval/check-overlap.sh`, `.claude/skills/plan-approval/check-overlap.sh`, `template/.claude/skills/plan-approval/overlap-compare.sh`, `.claude/skills/plan-approval/overlap-compare.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-work-table.md` | about 900 counting both copies, nearly all moved lines, in commits of 400 or fewer | none new: a pure move, held by the existing comparison with the version before |
| FEAT-work-table-T2 | The work table **[owner]** | WT1 Work table | AC-3, AC-4, AC-10 | `template/.claude/skills/plan-approval/check-overlap.sh`, `.claude/skills/plan-approval/check-overlap.sh`, `template/.claude/skills/plan-approval/overlap-table.sh`, `.claude/skills/plan-approval/overlap-table.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-work-table.md` | 350 | for generated branches, every open item appears once, done is never above total, and branch order never changes the output; hostile names never reach it |
| FEAT-work-table-T3 | Is this task ready **[owner]** | WT1 Work table | AC-5, AC-6 | `template/.claude/skills/plan-approval/check-overlap.sh`, `.claude/skills/plan-approval/check-overlap.sh`, `template/.claude/skills/plan-approval/overlap-table.sh`, `.claude/skills/plan-approval/overlap-table.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-work-table.md` | 250 | for generated records, adding a later `go ahead` always ends that item's wait, and a task after a waiting one is never ready |
| FEAT-work-table-T4 | One card, and turns by task **[owner]** | WT1 Work table | AC-7, AC-8, AC-9, AC-10 | `template/.claude/skills/plan-approval/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/close-feature/SKILL.md`, `template/docs/parallel-items.md`, `.claude/skills/plan-approval/SKILL.md`, `.claude/skills/build-slice/SKILL.md`, `.claude/skills/close-feature/SKILL.md`, `docs/parallel-items.md`, `tests/template_test.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-work-table.md` | 200 | none: wording with static checks |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's message and card answer of 30/12/2026; `intent.md`
- [x] UX mocked up: the table, the card and the record as text; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-11
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: only the owner approves a plan and answers an overlap; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: four rows; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [x] Costs considered: Cost section above
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [ ] Plan approved
