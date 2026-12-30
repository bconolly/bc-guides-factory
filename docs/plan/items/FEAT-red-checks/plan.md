# Plan: finished pull requests stop looking broken (FEAT-red-checks)

Status: approved by the owner on 30/12/2026. AC ids are local to this item; outside its folder write `FEAT-red-checks/AC-1`.

## Intent

Make red mean broken, waiting mean the owner must read something, and green mean ready to merge. Evidence and the owner's words are in `intent.md`.

## UX and acceptance criteria

No screens. The table of results and the owner's steps are in `ux.md`.

- AC-1: `test.yml` has no `macos` job. The three unattended runner suites still run on Linux, and no test file is removed.
- AC-2: A pull request that changes no protected file gets a green `check` with no approval asked.
- AC-3: A pull request that changes a protected file waits for the owner's approval in place of failing, and `check` is green once it is given.
- AC-4: `check` is red for a weakened test, an outside link or a submodule, with or without an approval, and for a rejected approval or a cancelled run.
- AC-5: `check` is red when protected files changed and GitHub holds no approval for `protected-changes` in that run, or its answer cannot be read. While the approval is waited for, `check` itself shows as waiting, so no other green `check` stands in for it.
- AC-6: The workflow still runs only the base branch's script, holds only read permissions, and takes nothing from the pull request except its commit id. `check` keeps its name on pull requests into the default branch, and has another name on the rest, so a pass there never counts for the default branch.
- AC-7: `docs/security-checks.md` gives the setup steps for the approval, and says what happens without it. `close-feature` goes on while `check` waits for the approval or is red only for want of one, lists the protected files, and tells the owner to approve after the close commit is pushed.
- AC-8: On the first real pull request that waits, a cloud session's request to approve is refused by GitHub, and the owner's approval turns `check` green. Until both are seen, the feature is not called proven.
- AC-9: No existing check is dropped or weakened: every result that is red today for a weakened test, outside link or submodule is still red.

## Architecture

Details: `architecture.md`. One job removed from `test.yml`, and two jobs in `check.yml` in place of one job run twice.

## Security

Five STRIDE rows in `security.md`, all open. The owner accepts two by approving this plan: the approval on the owner's own computer is guarded by a rule, and nothing on GitHub catches a Mac-only fault.

## Cost

No paid service: this repository is public. One more very short Linux job for each pull request push, and no Mac job. Agent tokens: unknown.

## CI and deployment

Changes `check.yml` here and in the template, and `test.yml` here. Not deployed. The owner creates the `protected-changes` environment once, in this repository's settings. The pull request that adds this still needs the owner's bypass, because GitHub runs the old workflow from `main` until it merges. Installed projects get it with their next upgrade and stay as they are until their owner sets up the environment. In private repositories, GitHub offers required reviewers only on some paid plans.

## Slices and tasks

One slice, reviewed per task by both reviewers, because it changes CI. **[owner]** means the task changes `.github/` or `.claude/` files, so `inquisitor` holds it until the owner accepts. Build after #261 merges. Order: T1, T2, T3. T3 replaces the condition T1 added.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-red-checks-T1 | Run the Mac test after merge **[owner]** | RC1 Red means broken | AC-1 | `.github/workflows/test.yml`, `tests/ci_test.sh`, `docs/harness-changes/FEAT-red-checks.md` | 30 | none: one condition in a workflow, no logic |
| FEAT-red-checks-T2 | Wait for the owner's approval **[owner]** | RC1 Red means broken | AC-2, AC-3, AC-4, AC-5, AC-6, AC-7, AC-8, AC-9 | `template/.github/workflows/check.yml`, `.github/workflows/check.yml`, `template/docs/security-checks.md`, `template/.claude/skills/close-feature/SKILL.md`, `.claude/skills/close-feature/SKILL.md`, `tests/ci_test.sh`, `tests/template_test.sh`, `docs/harness-changes/FEAT-red-checks.md` | 350 | for generated job results and approval records, `check` passes exactly when tests passed and either nothing protected changed or an approval for `protected-changes` is recorded |
| FEAT-red-checks-T3 | Remove the Mac job **[owner]** | RC1 Red means broken | AC-1 | `.github/workflows/test.yml`, `tests/ci_test.sh`, `docs/harness-changes/FEAT-red-checks.md` | 40 | none: a job is removed, no logic |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's messages and card answer of 30/12/2026; `intent.md`
- [x] UX mocked up: a table of results and the owner's steps, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-9
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: the owner's GitHub sign-in, unchanged; `security.md`
- [x] Authorisation and roles answered: only the environment's required reviewer approves; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: five rows; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [x] Costs considered: Cost section above
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: "Approve the plan", then "Approve the changed plan" (no Mac job) and "Approve the plan with this fix" (`check` itself waits), 30/12/2026, for code edits on `claude/project-thread-5714ib`
