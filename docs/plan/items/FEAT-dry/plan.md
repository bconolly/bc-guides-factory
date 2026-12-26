# Plan: one copy of each check (FEAT-dry)

Status: draft, 25/12/2026. Not approved. No code until the owner approves this plan. AC ids are local to this item; outside its folder write `FEAT-dry/AC-1`.

## Intent

Give each security check one implementation, and pin the copies that must stay. Covers the 12 duplicates in `docs/plan/deferred.md` rows S50-T6-fix1-code-6 and S50-T6-fix1-code-7, and the missing drift check in row S50-T7-sec-16. No plan gate decision changes. The owner's four answers of 26/12/2026 are in `intent.md`, with what to check before approval.

## UX and acceptance criteria

No screens. From `ux.md`.

- AC-1: One command says whether the plan is approved and unchanged. It says yes exactly when the plan gate would allow a code edit. `build-slice`, `bugfix` and `intent-interview` use it and compare no plan hash themselves.
- AC-2: That command says no when the gate is missing, empty, broken or fails to refuse a protected file, and when `jq` is missing.
- AC-3: A plan with Windows line endings, approved with the documented commands, opens the gate with and without a Git `text` attribute.
- AC-4: The shared-files hash recipe is in one shipped script. The gate and the approval command both use it.
- AC-5: No plan gate decision changes. The old and new gates give the same answer for generated projects, and every existing gate check passes with its assertion unchanged.
- AC-6: Both Stop hooks find the progress record through one loader. With `item-dir.sh` missing they behave as today. With the loader missing or broken, both block and name it.
- AC-7: Skills that need a named branch run `check-links.sh --branch`. None gives a raw `git symbolic-ref` command.
- AC-8: `bugfix` names `CLAUDE.local.md` as a protected file. A test fails if a root file the gate protects by name is missing from the `bugfix` or `inquisitor` list.
- AC-9: The benchmark scripts check a full commit id through one function and accept and refuse the same values as before.
- AC-10: Copies that stay are pinned: the id patterns agree with each other, and the data rule is present in every file that has it today.
- AC-11: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and a harness row.
- AC-12: Every file the template ships under `.claude/agents` and `.claude/skills` is byte-identical at the root. The test fails when one drifts, and when it finds no files to compare.

## Architecture

Details and every file and line: `architecture.md`.

- Fix: the plan hash check (1), the shared-files hash (2), the Stop hook fallback (4), the detached HEAD wording (8).
- Fix in part: the commit id check in the benchmark scripts (5), `items/` exists (6, four copies to three), the missing name in the protected list (10).
- Leave and pin with a new check: the id characters (3), the data rule (11).
- Leave: regular file and not a link (7); the owner's-words rule (9) and the widened-work rule (12), both already pinned.

New shipped files: `check-approved.sh` and `item-load.sh`. The checks that can be shared live in `item-dir.sh`, `check-links.sh` and these two.

## Security

Eight STRIDE rows in `security.md`, all open (planned). The old and new gates are run side by side on generated projects, and existing gate checks stay as they are.

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

No workflow file or suite list changes; new checks go in existing test files. Not deployed. Installed projects get the change with their next upgrade.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: S50-T7-sec-16 (T1), S50-T6-fix1-code-6 (T4) and S50-T6-fix1-code-7 (T6). Before each task, also check that file's `open` rows that name one of the task's files.

One slice, `FEAT-dry One copy of each check`. S50-T7 and S50-T8 are done. Starts after `FEAT-overlap`, which changes `build-slice`, `plan-approval` and `tests/template_test.sh` too. Order: T1, T2, T3, T5, with T4 and T6 at any time after T1. A task that passes 400 lines splits and keeps its id with a letter.

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-dry.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-dry-T1 | Pin the copies that stay | FEAT-dry One copy of each check | AC-10, AC-12 | `tests/{hooks,template}_test.sh` | 150 | for generated strings, every id validator and table reader agrees with `item_id_valid`, except on `.` and `..` |
| FEAT-dry-T2 | One shared-files hash **[owner]** | FEAT-dry One copy of each check | AC-4, AC-5, AC-11 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, + root, `tests/{hooks,template}_test.sh` | 180 | for generated project states, the gate allows exactly when an independent recipe in the test says the markers match |
| FEAT-dry-T3 | Ask the gate if the plan is approved **[owner]** | FEAT-dry One copy of each check | AC-1, AC-2, AC-3, AC-11 | `template/.claude/skills/plan-approval/{check-approved.sh,SKILL.md}`, `template/.claude/skills/{build-slice,bugfix,intent-interview}/SKILL.md`, + root, `capabilities/benchmark/replay.sh`, `tests/{template,replay}_test.sh` | 260 | for generated project states, the command says yes exactly when the gate allows a code edit |
| FEAT-dry-T4 | One loader for the Stop hooks **[owner]** | FEAT-dry One copy of each check | AC-6, AC-11 | `template/.claude/hooks/{item-load,progress-check,review-check}.sh`, + root, `tests/hooks_test.sh` | 160 | n/a: a fixed list of missing and broken files, both hooks each time |
| FEAT-dry-T5 | One branch check, and the missing protected name **[owner]** | FEAT-dry One copy of each check | AC-7, AC-8, AC-11 | `template/.claude/skills/{plan-approval,intent-interview,bugfix,existing-code}/SKILL.md`, + root, `tests/template_test.sh` | 120 | n/a: prose with static checks |
| FEAT-dry-T6 | One commit id check in the benchmark | FEAT-dry One copy of each check | AC-9 | `capabilities/_lib/git-safe.sh`, `capabilities/benchmark/{audit,prepare,replay}.sh`, `tests/replay_test.sh` | 70 | for generated strings, the function accepts exactly 40 lower-case hex characters |

Row S50-T7-sec-16 closes with T1. Row S50-T6-fix1-code-6 closes with T4, the last task it needs. Row S50-T6-fix1-code-7 closes with T6. If the order changes, each closes with its last task.

## Deferred acceptance criteria

None.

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
