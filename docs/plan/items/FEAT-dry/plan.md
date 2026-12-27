# Plan: one copy of each check (FEAT-dry)

Status: approved by the owner on 26/12/2026. AC ids are local to this item; outside its folder write `FEAT-dry/AC-1`.

## Intent

Give each security check one implementation, and pin the copies that must stay. Covers the 12 duplicates in `docs/plan/deferred.md` rows S50-T6-fix1-code-6 and S50-T6-fix1-code-7, the copies added since, and the missing drift check in row S50-T7-sec-16. It also merges the three item marker checks, which the owner accepted only until this item (FEAT-overlap-T2-sec-6). No plan gate decision changes. Checked against main at `30331a5b`. The owner's answers of 26/12/2026 are in `intent.md`.

## UX and acceptance criteria

No screens. From `ux.md`.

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

## Architecture

Details and every file and line: `architecture.md`.

- Fix: the plan hash and item marker check (1), the shared-files hash (2), the Stop hook fallback (4), the named branch check (8).
- Fix in part: the id rule in `check-deferred.sh` (3), the commit id check in the benchmark scripts (5), `items/` exists (6, four copies to three), the missing name in the protected list (10).
- Leave and pin with a new check: the other id patterns (3), the data rule (11), and the gate's own marker line reader for single-plan projects (1).
- Leave: regular file and not a link (7); the owner's-words rule (9) and the widened-work rule (12), both already pinned.

New shipped files: `check-approved.sh` and `item-load.sh`. The checks that can be shared live in `item-dir.sh`, `check-links.sh` and these two.

## Security

Eleven STRIDE rows in `security.md`, all open (planned). The old and new gates are run side by side on generated projects, and existing gate checks stay as they are.

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

No workflow file or suite list changes; new checks go in existing test files. Not deployed. Installed projects get the change with their next upgrade.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: S50-T7-sec-16 (T1), P1-T6-sec-8 (T4), S50-T6-fix1-code-6 and FEAT-overlap.FEAT-overlap-T1-sec-5 (T8), and S50-T6-fix1-code-7 (T6). If the order changes, each closes with its last task. Before each task, also check that file's `open` rows that name one of the task's files.

One slice, `FEAT-dry One copy of each check`. Order: T1, T2, T7, T3, T5, T4, T8, T6. T4, T6 and T8 can go at any time after T1. Other items that change the same files, and the order, are in `architecture.md`. A task that passes 400 lines splits and keeps its id with a letter.

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-dry.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-dry-T1 | Pin the copies that stay | FEAT-dry One copy of each check | AC-10, AC-12 | `tests/{hooks,template}_test.sh` | 160 | for generated strings, every id validator and table reader agrees with `item_id_valid`, except on `.`, `..` and ids that start with `-` |
| FEAT-dry-T2 | One shared-files hash **[owner]** | FEAT-dry One copy of each check | AC-4, AC-5, AC-11 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, `template/.claude/skills/close-feature/close-check.sh`, + root, `docs/installer.md`, `tests/{hooks,template,close_feature}_test.sh`, `tests/_lib.sh` | 230 | for generated project states, the gate allows exactly when an independent recipe in the test says the markers match |
| FEAT-dry-T3 | Ask the gate if the plan is approved **[owner]** | FEAT-dry One copy of each check | AC-1, AC-2, AC-3, AC-11 | `template/.claude/skills/plan-approval/{check-approved.sh,SKILL.md}`, `template/.claude/skills/{build-slice,bugfix,intent-interview}/SKILL.md`, + root, `tests/template_test.sh` | 250 | for generated project states, the command says yes exactly when the gate allows a code edit |
| FEAT-dry-T4 | One loader for the Stop hooks **[owner]** | FEAT-dry One copy of each check | AC-6, AC-11 | `template/.claude/hooks/{item-load,progress-check,review-check}.sh`, + root, `tests/hooks_test.sh` | 160 | n/a: a fixed list of missing and broken files, both hooks each time |
| FEAT-dry-T5 | One branch check, and the missing protected name **[owner]** | FEAT-dry One copy of each check | AC-7, AC-8, AC-11 | `template/.claude/skills/{plan-approval,intent-interview,bugfix,existing-code}/SKILL.md`, + root, `tests/template_test.sh` | 130 | n/a: prose with static checks |
| FEAT-dry-T6 | One commit id check in the benchmark | FEAT-dry One copy of each check | AC-9 | `capabilities/_lib/git-safe.sh`, `capabilities/benchmark/{audit,prepare,replay}.sh`, `tests/replay_test.sh` | 70 | for generated strings, the function accepts exactly 40 lower-case hex characters |
| FEAT-dry-T7 | One item marker check **[owner]** | FEAT-dry One copy of each check | AC-5, AC-7, AC-11, AC-13 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/close-feature/close-check.sh`, `template/.claude/skills/plan-approval/check-overlap.sh`, + root, `docs/installer.md`, `tests/{hooks,template,close_feature,overlap}_test.sh` | 260 | for generated markers, the gate, the close check and the overlap label agree, except in the cases `architecture.md` lists; the gate's two line readers agree |
| FEAT-dry-T8 | One task id rule in the findings check **[owner]** | FEAT-dry One copy of each check | AC-11, AC-14 | `template/.claude/skills/build-slice/check-deferred.sh`, + root, `tests/hooks_test.sh` | 80 | for generated finding rows, the check gives the answer an independent rule in the test gives |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner answered the open questions, 26/12/2026; `intent.md`
- [x] UX mocked up: terminal output, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-14; `ux.md`
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, scripts and text files with no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves plans and protected files; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: eleven rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [x] CI security checks in place before PR acceptance: existing CI stays; no workflow changes
- [ ] Costs considered
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: by card "Yes, approve it (Recommended)", 26/12/2026, for code edits on `item/FEAT-dry`
