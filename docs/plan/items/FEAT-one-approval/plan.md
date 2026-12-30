# Plan: one approval per feature (FEAT-one-approval)

Status: approved by the owner on 30/12/2026. AC ids are local to this item; outside its folder write `FEAT-one-approval/AC-1`.

## Intent

Stop one feature's close from making the owner approve again on every other branch. Evidence and the owner's words are in `intent.md`.

## UX and acceptance criteria

No screens. What the owner is asked, before and after, is in `ux.md`.

- AC-1: With `docs/plan/items/`, a code edit is allowed exactly when the branch picks one item and that item's marker matches its id and `plan.md`. A changed, missing or stale root marker or shared file makes no difference.
- AC-2: A root marker alone opens no code in item mode. Without `docs/plan/items/` the gate behaves as today.
- AC-3: `close-feature` shows the owner the diff of the shared design files, and only after the owner's own yes records `design accepted, <dd/mm/yyyy>: "<words>"` in the item's `progress.md`. An unattended run stops before it.
- AC-4: `close-check.sh` fails, naming the reason, when that line is missing or has no words. It no longer reads the root marker. Its other checks stay.
- AC-5: After `main` is brought in, the owner is asked about the design again only if `intent.md`, `ux.md`, `architecture.md` or `security.md` conflicted.
- AC-6: A feature still being built can edit code after `main` is brought in with no new approval. A closed feature's branch still refuses code.
- AC-7: Starting the first feature asks for no root approval and deletes the old root marker. A root marker left in a project that already uses items is deleted at the next `intent-interview`.
- AC-8: No shipped script, skill or guide asks for approval of the shared files or computes their hash. `docs/parallel-items.md` describes the new rules.
- AC-9: The scripted two-feature test passes from first start to second close with no root marker.

## Architecture

Details: `architecture.md`. The gate drops one check, the close records the yes in the item's own file, and the shared-files hash is removed.

## Security

Four STRIDE rows in `security.md`. The first one gives up a control the owner chose on 20/12/2026.

## Cost

No paid service and no new CI job. Agent tokens: unknown.

## CI and deployment

No workflow changes. Not deployed. Installed projects get it with their next upgrade.

## Slices and tasks

One slice, reviewed per task by both reviewers, because it changes the plan gate. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. Order: T1, T2, T3.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-one-approval-T1 | Gate checks only the item's marker **[owner]** | OA1 One approval | AC-1, AC-2, AC-6 | `template/.claude/hooks/plan-gate.sh`, `.claude/hooks/plan-gate.sh`, `tests/hooks_test.sh`, `tests/two_features_test.sh`, `tests/merge_main_test.sh`, `tests/template_test.sh`, `tests/parallel_items_test.sh`, `docs/harness-changes/FEAT-one-approval.md` | 200 | the existing gate property, with the shared files and root marker changed at random and making no difference |
| FEAT-one-approval-T2 | Record the yes at close **[owner]** | OA1 One approval | AC-3, AC-4, AC-5 | `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/close-feature/close-check.sh`, `template/.claude/skills/close-feature/merge-main.sh`, `.claude/skills/close-feature/SKILL.md`, `.claude/skills/close-feature/close-check.sh`, `.claude/skills/close-feature/merge-main.sh`, `tests/close_feature_test.sh`, `tests/two_features_test.sh`, `tests/merge_main_test.sh`, `tests/template_test.sh`, `docs/harness-changes/FEAT-one-approval.md` | 300 | for generated `progress.md` lines, the close check passes exactly when one well-formed line with words is there |
| FEAT-one-approval-T3 | Remove the shared approval and its hash **[owner]** | OA1 One approval | AC-7, AC-8, AC-9 | `template/.claude/skills/plan-approval/SKILL.md`, `template/.claude/skills/plan-approval/check-links.sh`, `template/.claude/skills/intent-interview/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/bugfix/SKILL.md`, `template/.claude/hooks/item-dir.sh`, `template/docs/parallel-items.md`, `.claude/skills/plan-approval/SKILL.md`, `.claude/skills/plan-approval/check-links.sh`, `.claude/skills/intent-interview/SKILL.md`, `.claude/skills/build-slice/SKILL.md`, `.claude/skills/bugfix/SKILL.md`, `.claude/hooks/item-dir.sh`, `docs/parallel-items.md`, `docs/plan/APPROVED`, `tests/template_test.sh`, `tests/two_features_test.sh`, `tests/hooks_test.sh`, `tests/close_feature_test.sh`, `tests/parallel_items_test.sh`, `docs/harness-changes/FEAT-one-approval.md` | 350 | none: this removes code and changes wording, with no new logic |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's message and card answer of 30/12/2026; `intent.md`
- [x] UX mocked up: a table of what the owner is asked, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-9
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: only the owner approves a plan and a close; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: four rows; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [x] Costs considered: Cost section above
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: 30/12/2026, card "Approve the plan"
