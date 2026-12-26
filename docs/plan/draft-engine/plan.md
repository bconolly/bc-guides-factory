# Plan: one checked record per feature (FEAT-engine)

## Summary for the owner

- **What you get:** a small program that keeps each feature's record. Steps cannot be skipped or done out of order, review rounds are counted, and your approvals are kept in your own words.
- **What it does not do:** it catches mistakes, but cannot stop an agent that lies about a review.
- **What it costs:** 17 tasks, about 4,300 new lines (an estimate), and no paid service. The cost in agent use is not known until the trial. No past problem here would have been stopped by it.
- **D-1, use it for every new feature?** Recommended: yes, after one real trial and your yes to its results.
- **D-4, keep the history in a file only, without the database you chose on 20/12/2026?** Recommended: yes. The database would need rebuilding on every new computer.
- **D-6, give it to other projects that install Armature?** Recommended: yes, for those with a folder per feature. They will need Python 3.

Draft for the owner, 25/12/2026. Not approved, and nothing is built from it. It becomes `docs/plan/items/FEAT-engine/plan.md` after the switch to feature folders, and is approved there on its own branch.

## Intent

A small program keeps each feature's task record. Steps happen only in the allowed order, review rounds are counted, and each step keeps who, when and the evidence. The hooks and skills rely on it, and it becomes the normal way to build. The owner chose "Keep the full engine" on 25/12/2026. Full text: `intent.md`.

## UX and acceptance criteria

The owner sees the same `progress.md`. A refused step or a failed check prints one plain line that says what to do.

- AC-1: A step that is not allowed from the current state, or by the wrong role, is refused with a reason, and no file changes.
- AC-2: Review rounds and fix rounds are counted from the history. A fourth round of either needs the owner's words, and a fifth is always refused.
- AC-3: Each item has its own history. Two item branches that both record steps merge in either order with no conflict, and both histories still pass.
- AC-4: A history that was edited, shortened, reordered, joined or copied from another item fails the check.
- AC-5: Every line of `progress.md` that is not one of the engine's rows stays exactly as it was after any step, including owner notes, reproduction lines and overlap choices.
- AC-6: A review counts only for the current commit. A task cannot be `done` if anything but the item's own record changed after its review.
- AC-7: A slice's results, skips and acceptances are recorded as steps, in every form used today. A failed judgement and its fix task are written together.
- AC-8: Each plan approval and withdrawal is recorded with the owner's words and the plan's hash. The check fails when the approval marker and the history disagree.
- AC-9: For an item with a history, Claude cannot stop while the record and history disagree, or while the engine or Python is missing, broken or slower than 20 seconds. Without a history, every existing hook check gives the same answer as before.
- AC-10: The build, approval, bug and close skills use the engine for an item with a history. The close check fails if its archived history is not sound.
- AC-11: CI fails when a committed history is rewritten, shortened or deleted. Moving it to or from the archive passes.
- AC-12: One real feature goes from start to close with the engine. Its calls, blocks, refused quotes and cost are recorded and shown to the owner.
- AC-13: After the switch to default, a new item starts with a history. An item with task rows and neither a history nor the owner's recorded words for turning it off is blocked, with the fix in the message.
- AC-14: Installing and upgrading bring the engine. A project with one plan sees no change. Where Python 3 is missing, the engine refuses to start and says why.
- AC-15: The old engine, its tables, its tests and its CI job are gone, and every check that covered a kept behaviour has a new home.
- AC-16: (optional) A check names every commit on an item's branch that is outside all reviewed ranges and touches more than plan files.
- AC-17: (optional) That check runs before a slice ends and before a close, and a failure stops both.

## Architecture

Summary of `architecture.md`. The engine lives in `template/.claude/engine/`, where the gate, the code owner rule and the installer already cover it. One history file per item is the only store, with no database. The first hash holds the item id. The engine changes its own rows in `progress.md` in place. One Stop hook checks that the two agree. It is on for an item when the history file is there.

## Security

Summary of `security.md`: 17 rows, one already accepted by the owner and 16 open until their tests pass. The main limit: an agent states its own role, so the engine catches mistakes and leaves a trail, but does not stop a session that lies.

## Cost

No paid service and no new package. About 4,300 lines of new code, tests and instructions without T17 to T19 (my estimate, UNVERIFIED), against 3,225 added lines in #169. Agent tokens and CI time: unknown until the trial.

## CI and deployment

New suites run in the existing CI shards. T17 removes the old `fsm` job, a workflow edit the owner approves. Not deployed. Other projects get the engine through install and upgrade.

## Slices and tasks

- `S1 Engine works alone`: new files only, and nothing uses them. No app, so there is no walking skeleton.
- `S2 Hooks and skills rely on it`: ends with one real feature.
- `S3 The default`: every new item uses it, here and in installed projects.
- `S4 Reviewed commits` (optional).

Ids are `FEAT-engine-T1` and so on; the table and text use the short form. Paths with no root are under `template/.claude/`. Lines are estimates, each 400 or fewer. A task that passes 400 is split and keeps its id with a letter. Each task that changes the harness adds its row to the item's harness-changes file (S50-T3).

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T1 | Tables and their checker | S1 | AC-1 | `engine/lint.py`, `engine/machines/task.json`, new `tests/engine_test.sh`, `tests/run-all.sh` | 370 | any single damage to a table is reported. The checker never crashes on any JSON. The list of owner-only moves equals the pinned list |
| T2 | History file | S1 | AC-3, AC-4 | `engine/history.py`, `tests/engine_test.sh` | 340 | any single edit, removal, swap, join or change of id fails. An interrupted write leaves the old file whole. Two writers at once lose no line |
| T3 | Move rules | S1 | AC-1, AC-2 | `engine/moves.py`, `tests/engine_test.sh` | 390 | random walks never leave the table. Counted rounds equal the reviews in the history. Hostile or token-shaped text is always refused and never printed |
| T4 | Commands | S1 | AC-1, AC-3 | `engine/fsm.sh`, `engine/fsm.py`, `tests/engine_test.sh` | 300 | a refused call changes no byte. Off an item's branch, every command but `verify` refuses |
| T5 | Current commit checks | S1 | AC-6 | `engine/repo.py`, `tests/engine_test.sh` | 220 | a commit that is not the current one is always refused. Any git failure refuses |
| T6 | Rows changed in place | S1 | AC-5, AC-9 | `engine/rows.py`, `tests/engine_test.sh` | 380 | for generated records, only the moved row differs. `progress-check.sh` accepts every result. `repair` twice gives the same bytes |
| T7 | Slice steps | S1 | AC-2, AC-7 | `engine/machines/slice.json`, `engine/moves.py`, `engine/rows.py`, `tests/engine_test.sh` | 330 | a fifth round is never reachable. Every accepted form reads back the same |
| T8 | Approval record | S1 | AC-8 | `engine/machines/plan-approval.json`, `engine/moves.py`, `engine/fsm.py`, `tests/engine_test.sh` | 240 | `check` passes exactly when the marker matches the last recorded approval, or neither exists |
| T9 | Stop hook | S2 | AC-9 | `hooks/progress-check.sh`, new `hooks/fsm-mode.sh`, `tests/hooks_test.sh` | 250 | with no history, the hook's output is the same as before for generated records. Every engine failure blocks |
| T10 | Build with the engine | S2 | AC-10 | `skills/build-slice/SKILL.md` (one pointer), new `skills/build-slice/engine-mode.md`, `tests/template_test.sh` | 220 | n/a: instructions. A test runs every command in `engine-mode.md` as written |
| T11 | Start, approve, fix and close with the engine | S2 | AC-8, AC-10 | `skills/{intent-interview,plan-approval,bugfix,close-feature}/SKILL.md`, `template/docs/parallel-items.md`, `tests/template_test.sh` | 250 | n/a: instructions with static checks. `start` runs only when the owner asks for the engine |
| T12 | Close check and growing histories | S2 | AC-4, AC-10, AC-11 | `skills/close-feature/close-check.sh`, `template/.github/scripts/check.sh`, `tests/close_feature_test.sh`, `tests/pr_check_test.sh` | 300 | for generated commit series, it passes exactly when each version begins with the one before |
| T13 | Two features, start to finish | S2 | AC-3, AC-5, AC-9, AC-10 | new `tests/engine_flow_test.sh`, `tests/run-all.sh` | 280 | n/a: one scripted scenario with two branches, a fix round, a removed task and a close |
| T14 | Trial on a real feature **[owner]** | S2 | AC-12 | `docs/evals.md`, this repo's `.claude/` copies (owner's upgrade) | 40 | n/a: one recorded run against the pass list in `architecture.md` |
| T15 | Ready for other projects | S3 | AC-14 | `install.sh`, `tests/install_test.sh`, `tests/root_upgrade_test.sh`, `docs/installer.md`, `README.md` | 180 | for generated old projects, an upgrade changes no record and no edited file |
| T16 | On for every new item **[owner's yes after the trial]** | S3 | AC-13 | `hooks/progress-check.sh`, `skills/{intent-interview,bugfix}/SKILL.md`, `template/docs/parallel-items.md`, `docs/plan-gate.md`, `tests/{hooks,template}_test.sh` | 200 | an item is blocked exactly when it has task rows, no history and no recorded owner words |
| T17 | Remove the old engine **[owner approves the workflow edit]** | S3 | AC-15 | `scripts/fsm/`, `docs/machines/`, `tests/fsm_test.sh`, `tests/run-all.sh`, `.github/workflows/test.yml`, `tests/ci_test.sh` | mostly removals, in several commits | n/a: removal. A list matches each old check to its new one or to a reason |
| T18 | Reviewed commits check (optional) | S4 | AC-16 | new `skills/build-slice/check-reviewed.sh`, `capabilities/autonomous/check.sh`, new `tests/reviewed_test.sh`, `tests/run-all.sh` | 320 | for generated histories, the commits named are exactly those outside every reviewed range that touch code. The unattended check gives the same answers as before |
| T19 | Use it at slice end and close (optional) | S4 | AC-17 | `skills/build-slice/SKILL.md`, `skills/close-feature/close-check.sh`, `tests/close_feature_test.sh` | 120 | n/a: two calls, covered by examples |

T14 needs D-8 answered. T18 must first confirm that `capabilities/autonomous` may call a script under `template/.claude/`: UNVERIFIED.

### Order, and what can run at the same time

1. Before anything: P2 and the switch to feature folders (S50) merge.
2. S1, T1 to T8 in order.
3. FEAT-overlap merges. Then S2, T9 to T14.
4. The owner reads the trial. Then S3, T15 to T17.
5. S4, if chosen, can start any time after P2, S50 and FEAT-overlap. As its own item it can run beside S1.

Tasks in this item run one after another. The rule the owner agreed on 25/12/2026 is that two agents never work on one branch (`docs/plan/overlap-proposal.md`). Time is saved by running other items beside it, and S1 is made for that: it adds new files and shares one line of `tests/run-all.sh`.

### Shared files with other planned work

| Other work | Files both change | Order |
|---|---|---|
| FEAT-overlap | `plan-approval`, `build-slice` and `close-feature` skills, `parallel-items.md`, `README.md`, `tests/template_test.sh`, `tests/run-all.sh` | beside S1. It merges before S2 |
| FEAT-ci-gates | `README.md`, `tests/template_test.sh` | beside S1. Take turns with S2 and S3 |
| FEAT-loop-stop | none found | any order |
| FEAT-proof | `bugfix` and `build-slice` skills, `parallel-items.md`, `tests/template_test.sh`, install tests | take turns with S2 and S3 |
| S35-T8 | template skills and `parallel-items.md` | take turns with S2 |
| S31, S32 | `install.sh` and its tests | before T15, or T15 updates to match |
| S50-T2, S50-T3 | none in this plan. The guard already watches `template/.claude` | first, as above |

## Deferred acceptance criteria

None. If D-2, D-3 or D-7 is answered no, AC-7, AC-8, or AC-16 and AC-17 move here with that reason, and their tasks go.

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [ ] Plan approved

Sample messages, and the ways out when the engine is stuck, are in `ux.md`.

## Decisions for the owner

- **D-1, making it the default.** After one real feature has used the engine, should every new feature use it? Recommended: yes, once you have seen the trial numbers and said yes. If the trial goes badly, the faults are fixed and you are asked again. The other way is to choose for each feature, which is how it could fade.
- **D-2, slice results.** Should the engine also track the result of each slice: passed, failed, accepted or skipped? Recommended: yes. It enforces the limit on fix rounds, which is only an instruction today. Cost: one task, about 330 lines, and one to three commands per slice.
- **D-3, plan approvals.** Three choices. (a) Record each approval with your words, and check that it matches the approval file: one task, about 240 lines. (b) Also have the edit gate ask the engine before every edit: about 250 more lines, a delay on every edit, and a fault in the engine would stop all code edits. (c) Leave approvals out. Recommended: (a). The gate already blocks edits when the plan has changed since you approved it.
- **D-4, how the history is kept.** On 20/12/2026 you chose a small database plus a file. Should we keep only the file? Recommended: yes. The database exists on one computer only, so it would need rebuilding after every fresh copy and after switching between features.
- **D-5, who can change the rules.** The list of allowed steps now sits where agents may edit it once a plan is approved. Should it move to the protected folder with the hooks? Recommended: yes. Agents could then change it only through a reviewed change to Armature.
- **D-6, other projects.** Should projects that install Armature get the engine too? Recommended: yes, for those that use a folder per feature. They will need Python 3. Projects with one plan see no change. If no, the engine stays in this repo only, and T15 is replaced by a task that keeps it out of the installer.
- **D-7, checking that all code was reviewed.** Should this plan also include the check that every code change on a branch had a review? Recommended: yes, as its own small item beside S1, because it helps with or without the engine. Cost: two tasks, about 440 lines.
- **D-8, the trial feature.** Which feature goes first? Recommended: FEAT-loop-stop, if it is not already built. It is one task and touches none of the engine's files, but it has only one slice. If you want a tougher trial, choose FEAT-ci-gates.
- **D-9, old pull request #169.** It stays parked and open for now, as you said. Should it be closed, unmerged, once the old engine is removed (T17)? Recommended: yes, and keep its branch to read.
