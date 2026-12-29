# Plan: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026, and again the same day with T5 added. AC ids are local to this item; outside its folder write `FEAT-review-once/AC-1`.

## Intent

Review most slices once, with both reviewers, and start another round only for something serious. Sensitive work keeps its per-task review. Evidence and the owner's words are in `intent.md`.

## UX and acceptance criteria

No screens. The plan line and messages are in `ux.md`.

- AC-1: A confirmed security finding of low severity does not make the verdict CHANGES by itself. A second copy of a security check, a change that needs the owner's acceptance and an open STRIDE row the diff touches still do.
- AC-2: After a PASS, small findings are recorded in `deferred.md` as `open` and never start a round. Medium or higher security findings, blockers and majors are still fixed and reviewed again, or accepted by the owner.
- AC-3: A slice with the plan line `Review: <slice id> once per slice, <reason>` is reviewed once by both reviewers, over everything the slice changed, after its last task and the full tests.
- AC-4: Without that exact line, in an unattended run and in `bugfix`, review stays per task. `magos` writes the line only for a slice with no sensitive area, and the owner sees it before approving.
- AC-5: `review-scope.sh` prints `slice` only when no changed, uncommitted or untracked path is protected. A protected path, a missing pattern file, a bad base or a Git failure never prints `slice`.
- AC-6: If a slice marked for one review touches a sensitive area, both reviewers check everything built so far at once and the rest goes per task. No task is `done` without both verdicts.
- AC-7: No hook changes. The turn caps, the owner-only decisions and the coverage check stay, and no test is removed or weakened.
- AC-8: One real slice is built this way. Its rounds, reviewer time, size and later-found faults are in `docs/evals.md`, and the owner has seen them.
- AC-9: After the owner's yes on AC-8, `magos` proposes one review for every slice with no sensitive area, and the README says so.
- AC-10: When a slice marked for one review resumes after an interrupted fix round, both reviewers check everything the slice changed, as on turn 1, at the next turn number, and the count of reviewed files is checked. The turn caps do not change.

## Architecture

Details: `architecture.md`. Two wording changes, one small script, and no hook change. The sensitive areas are security checks, sign-in, roles, secrets and permissions; approvals; CI; anything that deletes or overwrites a person's data or files, installers included; real external accounts and payments.

## Security

Five STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. Agent tokens and CI minutes: unknown. The trial measures the reviewers' share.

## CI and deployment

No workflow or suite list changes; new checks go in existing test files. Not deployed. Installed projects get the change with their next upgrade.

## Slices and tasks

Two slices. This item changes the review rules, so its own tasks are reviewed per task under today's rules. T1 starts after FEAT-dry (#235) merges. T5 comes before T3 and is reviewed per task. T4 starts only on the owner's yes after T3.

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-review-once.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-review-once-T1 | Small findings do not start a round **[owner]** | RO1 Fewer rounds and one review | AC-1, AC-2, AC-7 | `template/.claude/agents/inquisitor.md`, `template/.claude/skills/build-slice/{SKILL,review-checks}.md`, + root, `tests/template_test.sh` | 90 | n/a: prose with static checks |
| FEAT-review-once-T2 | One review for a marked slice **[owner]** | RO1 Fewer rounds and one review | AC-3, AC-4, AC-5, AC-6, AC-7 | `template/.claude/skills/build-slice/{review-scope.sh,SKILL.md,review-checks.md}`, `template/.claude/agents/magos.md`, + root, `capabilities/autonomous/unattended.md`, `tests/{hooks,template,autonomous}_test.sh` | 300 | for generated change lists, it prints `slice` exactly when an independent rule in the test finds no protected path |
| FEAT-review-once-T5 | Full review when a slice resumes **[owner]** | RO2 Trial and default | AC-7, AC-10 | `template/.claude/agents/{commissar,inquisitor}.md`, `template/.claude/skills/build-slice/review-checks.md`, + root, `tests/template_test.sh` | 50 | n/a: prose with static checks |
| FEAT-review-once-T3 | Trial on one real slice | RO2 Trial and default | AC-8 | `docs/evals.md` | 30 | n/a: research note |
| FEAT-review-once-T4 | Make one review the normal choice **[owner]** | RO2 Trial and default | AC-9 | `template/.claude/agents/magos.md`, + root, `README.md`, `tests/template_test.sh` | 60 | n/a: prose with static checks |

The trial slice is not chosen yet. It needs at least two code tasks and no sensitive area, and its plan line needs the owner's approval in that item.

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's messages of 27/12/2026; `intent.md`
- [x] UX mocked up: a plan line and terminal output, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-10
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: five rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [ ] Costs considered
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: "Yes, approve it on the new branch", 27/12/2026, for code edits on `item/FEAT-review-once`; T5 and AC-10 added: "Yes, add and build it (Recommended)", 27/12/2026
