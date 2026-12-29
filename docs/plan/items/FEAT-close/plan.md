# Plan

## Intent

Item `FEAT-close`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

Fourth intent, approved by the owner on 22/12/2026: let an installed project plan, build and close one feature after another, so its plan files always describe the app as it is now (the rest of P1, then P2). Owner decisions: the item's marker also names its branch, so `claude/...` branches work; a feature closes before merge, in the same pull request; built before S17.

## UX and acceptance criteria

From `docs/plan/second-feature-proposal.md`. AC-14's last sentence also changed, to allow a branch named in a marker.

- AC-55: `close-check.sh <id>` exits 0 only when every task row is `done` or removed in the owner's own quoted words, no deferred row is `open` or `planned`, the item folder is archived whole, no live folder remains and the root marker matches the shared files. Otherwise it exits 1 and names each reason.
- AC-56: `close-feature` writes the root marker only after the owner's own yes to the shared-file diff.
- AC-57: A scripted test takes a throwaway project through feature one, close, feature two and close. The gate and hooks give the expected answer at each step, and feature two starts from the updated shared files.
- AC-58 (after the merge): One real run of a second feature in a test project is recorded in `docs/evals.md`, with its cost.
- AC-59: This repo's `.claude/settings.json` has every deny rule of `template/.claude/settings.json` except the five `Edit(/.claude/...)` rules the owner removed on 22/12/2026 (hooks, agents, skills, `settings.json`, `settings.local.json`), and runs `cloud-check.sh` as its third Stop hook. No other setting changes. A test fails when a deny rule is missing for any other reason, when one of the five is back, or when the hook is not wired.
- AC-60: In a repo whose `.github/scripts/check.sh` only runs `template/.github/scripts/check.sh`, as this one does, `cloud-check.sh` runs the template's scripts from the same base commit, never a path outside its temporary folder and never the working copy. A test with this repo's real wrapper and a weakened test gets exit 2, and one with a script planted beside the temporary folder shows it is not run. In a repo with the full `check.sh` nothing changes.

## Architecture

P1 (rest) and P2: section "Second feature (P1 rest and P2) architecture" of `docs/plan/architecture.md`. One resolver, `item-dir.sh`, finds the plan folder for the gate, hooks and skills. A feature's design stays in its own folder until `close-feature` folds it into the shared files.

## Security

P1 (rest) and P2: four rows in section "Second feature (P1 rest and P2) security" of `docs/plan/security.md`, one mitigated and three open (planned).

## Cost

- P1 (rest) and P2: unknown. About A$3.19 a task in one test project slice (`docs/evals.md`) would put eight agent-built tasks near A$26, as a rough guide only. No services or licences.

## CI and deployment

P1 (rest) and P2: the new tests join `tests/run-all.sh`. No `.github/` change. Not deployed.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: P1-T3-code-11 (P2-T4). Before each task, also check that file's `open` rows that name one of the task's files.

Built after P1 and before S17.

All other root copies arrive in P2-T4.

Changed on the owner's card of 25/12/2026 ("Yes, finish and merge (Recommended)"): a removed task counts as finished (AC-55), the real run in P2-T4 comes after the merge, and P2-T3 also changes `tests/_lib.sh` and `tests/close_feature_test.sh`. So the item stays open, and its folder live, until P2-T4 is done. The proof rows in `docs/plan/security.md` are updated when the item closes.

P2-T5 was added on the owner's cards of 29/12/2026 ("Add them, keep your changes", then "Approve the plan") and widened on "Fix it now", after both reviews found the hook could not run here (FEAT-tidy-T1-code-2 and FEAT-tidy-T1-sec-8). The upgrade half of P2-T4 merged in PR 255; `settings.json` differs from the template on purpose, so the upgrade kept it. The rules deny `git merge` to Claude in this repo; `merge-main.sh` still brings `main` in.

P2-T3-fix1 joins this work to the one-plan-per-feature change: the close step uses the shared `check-links.sh`, and the tests read the commands as they now stand.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P2-T1 | Close check | P2 Close a feature | AC-55 | `template/.claude/skills/close-feature/close-check.sh`, `tests/close_feature_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 280 | for generated row states, exit 0 only when all conditions hold; row order never matters; running it changes no file |
| P2-T2 | Close skill | P2 Close a feature | AC-56 | `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md` (points to it after the last slice), `tests/template_test.sh`, `docs/harness-changes.md`, `README.md` | 180 | n/a, prose with static checks |
| P2-T3 | Two features, start to finish | P2 Close a feature | AC-57 | `tests/two_features_test.sh`, `tests/run-all.sh`, `tests/_lib.sh`, `tests/close_feature_test.sh` | 250 | n/a, one scripted scenario |
| P2-T4 | Upgrade this repo and do a real run **[owner]** | P2 Close a feature | AC-58 | root `.claude/` through `install.sh --upgrade`, `docs/evals.md` | 40 | n/a |
| P2-T5 | Git safety rules and cloud check for this repo **[owner]** | P2 Close a feature | AC-59, AC-60 | `.claude/settings.json`, `template/.claude/hooks/cloud-check.sh`, `.claude/hooks/cloud-check.sh`, `tests/{template,cloud_check}_test.sh`, `docs/harness-changes/FEAT-close.md` | 160 | n/a: a static file compared with the template |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: fourth intent, approved by the owner on 22/12/2026 (`intent.md`)
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: no sign-in added (`docs/plan/security.md`, "Second feature (P1 rest and P2) security")
- [x] Authorisation and roles answered: no roles added (same section)
- [x] NIST and OWASP guidance applied: A01 and A03 (same section)
- [x] STRIDE table filled in for each trust boundary: four rows in the same section, one mitigated and three open (planned) with a P2 task as proof; "Unhobbling: root copy update" stays open until P2-T4
- [x] SBOM kept, and trusted libraries only: no dependency added (same section)
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by the owner on a card, "Yes, approve it (Recommended)", 25/12/2026, for code edits on `claude/serene-edison-junucz`; P2-T5 added on the owner's card "Approve the plan", 29/12/2026, for code edits on `claude/project-thread-mhhy69`
