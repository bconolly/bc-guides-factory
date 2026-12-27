# Plan: one copy of each check (FEAT-dry)

Status: approved by the owner on 26/12/2026. Cut to T1, T2 and T3 on 27/12/2026, after the owner's audit. AC ids are local to this item; outside its folder write `FEAT-dry/AC-1`.

## Intent

Give each security check one implementation, and pin the copies that must stay. Covers the 12 duplicates in `docs/plan/deferred.md` rows S50-T6-fix1-code-6 and S50-T6-fix1-code-7, the copies added since, and the missing drift check in row S50-T7-sec-16. After the cut, the copies that T4 to T8 would have merged stay, the three item marker checks (FEAT-overlap-T2-sec-6) included. No plan gate decision changes. Checked against main at `30331a5b`. The owner's answers of 26/12/2026 are in `intent.md`.

## UX and acceptance criteria

No screens. From `ux.md`.

- AC-1: One command says whether the plan is approved and unchanged. It says yes exactly when the plan gate would allow a code edit. `build-slice`, `bugfix` and `intent-interview` use it and compare no plan hash themselves.
- AC-2: That command says no when the gate is missing, empty, broken or fails to refuse a protected file, and when `jq` is missing.
- AC-3: A plan with Windows line endings, approved with the documented commands, opens the gate with and without a Git `text` attribute.
- AC-4: The shared-files hash recipe is in one shipped script. The gate, the close check and the approval command all use it.
- AC-5: No plan gate decision changes. The old and new gates give the same answer for generated projects, and every existing gate check passes with its assertion unchanged.
- AC-10: Copies that stay are pinned: the id patterns agree with each other, and the data rule is present in every file that has it today.
- AC-11: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and a harness row.
- AC-12: Every file the template ships under `.claude/agents` and `.claude/skills` is byte-identical at the root. The test fails when one drifts, and when it finds no files to compare.

## Architecture

Details and every file and line: `architecture.md`.

- Fix: the plan hash check in the skills (1), the shared-files hash (2).
- Dropped on 27/12/2026: the item marker check in the scripts (1), the id rule in `check-deferred.sh` (3), the Stop hook fallback (4), the commit id check in the benchmark scripts (5), `items/` exists (6), the named branch check (8), the missing name in the protected list (10).
- Leave and pin with a new check: the other id patterns (3), the data rule (11), and the gate's own marker line reader for single-plan projects (1).
- Leave: regular file and not a link (7); the owner's-words rule (9) and the widened-work rule (12), both already pinned.

New shipped file: `check-approved.sh`. The shared checks live there, in `item-dir.sh` and in `check-links.sh`.

## Security

The STRIDE rows are in `security.md`. Those for T4 to T8 are marked as dropped. The old and new gates are run side by side on generated projects, and existing gate checks stay as they are.

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

No workflow file or suite list changes; new checks go in existing test files. Not deployed. Installed projects get the change with their next upgrade.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: S50-T7-sec-16 (T1). P1-T6-sec-8, S50-T6-fix1-code-6, S50-T6-fix1-code-7 and FEAT-overlap.FEAT-overlap-T1-sec-5 belonged to dropped tasks and are not closed by this item. Before each task, also check that file's `open` rows that name one of the task's files.

One slice, `FEAT-dry One copy of each check`. Order: T1, T2, T3. T4 to T8 are dropped. Other items that change the same files, and the order, are in `architecture.md`. A task that passes 400 lines splits and keeps its id with a letter.

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-dry.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-dry-T1 | Pin the copies that stay | FEAT-dry One copy of each check | AC-10, AC-12 | `tests/{hooks,template}_test.sh` | 160 | for generated strings, every id validator and table reader agrees with `item_id_valid`, except on `.`, `..` and ids that start with `-` |
| FEAT-dry-T2 | One shared-files hash **[owner]** | FEAT-dry One copy of each check | AC-4, AC-5, AC-11 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, `template/.claude/skills/close-feature/close-check.sh`, + root, `docs/installer.md`, `tests/{hooks,template,close_feature}_test.sh`, `tests/_lib.sh` | 230 | for generated project states, the gate allows exactly when an independent recipe in the test says the markers match |
| FEAT-dry-T3 | Ask the gate if the plan is approved **[owner]** | FEAT-dry One copy of each check | AC-1, AC-2, AC-3, AC-11 | `template/.claude/skills/plan-approval/{check-approved.sh,SKILL.md}`, `template/.claude/skills/{build-slice,bugfix,intent-interview}/SKILL.md`, + root, `tests/template_test.sh` | 250 | for generated project states, the command says yes exactly when the gate allows a code edit |

## Deferred acceptance criteria

- AC-6: dropped by the owner on 27/12/2026: mostly tidying, no fault today. The two Stop hooks keep their own fallback.
- AC-7: dropped by the owner on 27/12/2026: mostly tidying, no fault today. The skills and the overlap check keep their own branch command.
- AC-8: dropped by the owner on 27/12/2026: mostly tidying, no fault today. The gate already refuses edits to `CLAUDE.local.md`; only the wording in `bugfix` misses it.
- AC-9: dropped by the owner on 27/12/2026: mostly tidying, no fault today. The benchmark scripts keep their own commit id checks.
- AC-13: dropped by the owner on 27/12/2026: mostly tidying, no fault today. The gate, the close check and the overlap check keep three separate marker checks. The overlap label can still show an item as approved when its `plan.md` is a link; the gate refuses it.
- AC-14: dropped by the owner on 27/12/2026: mostly tidying, no fault today. `check-deferred.sh` keeps its own task id rule.

## Planning gate checklist

- [x] Intent framed through the interview: the owner answered the open questions, 26/12/2026; `intent.md`
- [x] UX mocked up: terminal output, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-14, six of them deferred; `ux.md`
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, scripts and text files with no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves plans and protected files; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: eleven rows, those of dropped tasks marked; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [x] CI security checks in place before PR acceptance: existing CI stays; no workflow changes
- [ ] Costs considered
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: by card "Yes, approve it (Recommended)", 26/12/2026, for code edits on `item/FEAT-dry`; again by card "Yes, approve it (Recommended)", 27/12/2026, for the cut to T1, T2 and T3
