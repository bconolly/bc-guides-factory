# Plan

## Intent

Item `FEAT-cloud-merge`. Let the owner finish closing a feature from a cloud session when another feature has reached `main` first. Today `close-feature` stops there, because the agent is denied `git merge` and the owner has no terminal. Details: `intent.md` and `docs/plan/cloud-merge-proposal.md`.

## UX and acceptance criteria

No screens. Sample output is in `ux.md`.

- AC-1: On an item branch with a clean copy, the script fetches `main` and leaves an uncommitted merge of exactly that commit. It makes no commit and no push.
- AC-2: Each refusal in `architecture.md` exits 2, gives one reason and leaves the branch, index and working files as they were.
- AC-3: No argument, git location variable, git setting named in `architecture.md` or old local copy of `main` changes which commit is merged or how. A failed fetch never falls back.
- AC-4: The branch is matched only through `item-dir.sh`, for a live item and for an archived one. No match, two matches or a linked folder is refused.
- AC-5: After exit 0 or 1, `docs/plan/APPROVED` is in neither the working copy nor the index, and the plan gate refuses a code edit.
- AC-6: Exit codes are as in `architecture.md`. A git failure is never reported as 0, 1 or 3.
- AC-7: No git hook of the project runs. The output holds no remote address, file name or text taken from `main`.
- AC-8: `--back-out` restores the branch, index, working files and `docs/plan/APPROVED` as they were before the merge. It refuses any open merge that is not of `origin`'s `main`.
- AC-9: `close-feature` pre-approves only the exact merge command, handles every exit code, and stops if Claude Code refuses the command. It asks the owner before backing out. The local terminal route is used only when the script prints `OWNER TERMINAL`.
- AC-10: The guides say how to close in a cloud session, name the `git pull` gap, and say what still needs the owner's terminal.
- AC-11: An unattended run cannot run the script, even while the skill is loaded. No deny rule is removed or narrowed.
- AC-12: In the scripted test, two features close together through the script, after one back out, and the gate and close check answer as expected at each step.
- AC-13: One real close in a cloud session, with `main` moved, is recorded in `docs/evals.md`. Follow-up after merge.

## Architecture

`architecture.md` in this folder. One script, `merge-main.sh`, checks, fetches `main`, opens an uncommitted merge and removes the root `APPROVED`. `close-feature` runs it and handles each result. No deny rule in the template changes. It is a guard rail, not a fence.

## Security

`security.md` in this folder: 17 rows, all open (planned) until their tasks pass. The owner accepted the residual risks on 26/12/2026. No new secret or dependency.

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

`tests/merge_main_test.sh` joins `tests/run-all.sh`. No workflow change. Not deployed: installed projects get it when they upgrade.

## Slices and tasks

**No task starts until `FEAT-overlap` has merged.** Its T3 changes the same skill, guide and test file. Then re-read those files. If the design no longer fits, this plan changes and needs a new approval.

No app, so the walking skeleton is exempt. S1 The script (T1 to T4), then S2 The skill uses it (T5, T6). T4 lands before T5. Line counts are estimates.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-cloud-merge-T1 | Checks before anything changes | S1 | AC-2, AC-4 | `template/.claude/skills/close-feature/merge-main.sh` (new), `.claude/skills/close-feature/merge-main.sh` (new, exact copy), `template/.claude/hooks/item-dir.sh` (reports how many live items matched), `.claude/hooks/item-dir.sh` (exact copy), `tests/merge_main_test.sh` (new), `tests/run-all.sh`, `docs/harness-changes/FEAT-cloud-merge.md` (new) | 340 | for generated branches and markers, an item is found exactly when `item-dir.sh` finds one live or archived; every refusal leaves the branch, index and files the same |
| FEAT-cloud-merge-T2 | Fetch and merge | S1 | AC-1, AC-2, AC-3, AC-5, AC-6, AC-7 | the same script, copy and test, `tests/run-all.sh` (measured weight), `docs/harness-changes/FEAT-cloud-merge.md` | 380 | for generated histories, exit 0 or 1 means that exact commit is open with no `APPROVED`, exit 2 or 3 changes no file, and hostile names never reach the output |
| FEAT-cloud-merge-T3 | Back out | S1 | AC-6, AC-8 | the same script, copy and test, `docs/harness-changes/FEAT-cloud-merge.md` | 170 | for generated conflicts, merge then back out gives the starting state |
| FEAT-cloud-merge-T4 | Unattended stays shut | S1 | AC-11 | `capabilities/autonomous/settings.unattended.json`, `capabilities/autonomous/README.md`, `tests/autonomous_settings_test.sh`, `tests/fixtures/gate-tests.txt` (pins the new check), `docs/harness-changes/FEAT-cloud-merge.md` | 40 | n/a: static list |
| FEAT-cloud-merge-T5 | Skill and guides | S2 | AC-9, AC-10 | `template/.claude/skills/close-feature/SKILL.md`, `template/docs/parallel-items.md`, `docs/parallel-items.md` (exact copy), `template/docs/bash-sandbox.md`, `README.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-cloud-merge.md` | 170 | n/a: instructions with static checks |
| FEAT-cloud-merge-T6 | Two features through the script | S2 | AC-5, AC-8, AC-12 | `tests/two_features_test.sh`, `docs/harness-changes/FEAT-cloud-merge.md` | 90 | n/a: one scripted scenario |

## Deferred acceptance criteria

- AC-13: needs the merged script. After this item merges, the owner upgrades the root copy and one real cloud close is recorded in `docs/evals.md` (owner, 26/12/2026: "Follow-up after merge").

## Planning gate checklist

- [x] Intent framed through the interview: owner answered D-1 to D-5 on 25/12/2026 and four more cards on 26/12/2026; `intent.md`
- [ ] UX mocked up: n/a, no screens
- [x] Goals and acceptance criteria written from the mockups: no screens; criteria written from the sample output in `ux.md`
- [ ] Architecture uses DDD and vertical slices: n/a, one shell script
- [ ] SOLID principles applied: n/a, one shell script
- [ ] ACID transactions wherever there is a data store: n/a, no data store
- [ ] APIs separate the tiers, with logic in the right tier: n/a, no tiers
- [ ] Event driven where more than one domain is involved: n/a, one domain
- [x] Authentication answered, including social logins and MFA: `security.md`: no change, confirmed by the owner 26/12/2026
- [x] Authorisation and roles answered: `security.md`: one new exact permission, no new role, confirmed by the owner 26/12/2026
- [x] NIST and OWASP guidance applied: `security.md`, Standards that apply
- [x] STRIDE table filled in for each trust boundary: `security.md`: 17 rows, all open (planned)
- [x] SBOM kept, and trusted libraries only: no new package; `security.md`
- [x] CI security checks in place before PR acceptance: existing `.github/workflows/test.yml` runs on every pull request; main does not require it until the owner turns on the GitHub rule
- [x] Costs considered: no paid service; tokens and CI minutes unknown
- [x] CI planned and deployment assessed: section above
- [x] Plan approved: by card "Approve this change (Recommended)", 26/12/2026 (T1 also changes `item-dir.sh`). Earlier: by card "Approve the plan (Recommended)", 26/12/2026
