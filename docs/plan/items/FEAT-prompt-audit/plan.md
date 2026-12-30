# Plan: fix the prompt audit findings (FEAT-prompt-audit)

Status: approved by the owner on 30/12/2026. AC ids are local to this item; outside its folder write `FEAT-prompt-audit/AC-1`. The base is `f66de524`.

## Intent

Fix the findings of the prompt audit of 30/12/2026: instructions that do not fit this project, contradict each other, start more agents than needed, or bury the normal path. Finding 4, three agents for each change, stays as it is. Details are in `intent.md`.

## UX and acceptance criteria

No screens. What the owner sees is in `ux.md`.

- AC-1: The root `CLAUDE.md` holds no Rust command, domain crate, or ports and adapters rule, and still names the test and lint commands under Project. `template/CLAUDE.md` is unchanged.
- AC-2: `simplify` checks all four angles directly, and uses read-only subagents only when a large diff spans unrelated modules. The four angle names, the hand-off to the `techmarine` and the Unproven line stay.
- AC-3: The `commissar` and `inquisitor` descriptions say they run after every techmarine task, or once at the end of a slice the approved plan marks for one review. A test fails without that wording.
- AC-4: `bugfix` and `intent-interview` each have one companion file. Every line moved is word for word the same, and no line of the old skill is missing from the pair, except where a pointer replaces a heading or a step reference.
- AC-5: Both of those `SKILL.md` files say when their companion must be read, before the step that needs it.
- AC-6: No approval, owner's-words, turn cap or stop rule is removed or reworded. No test is removed or weakened: a check on moved text looks for the same text in the companion file.
- AC-7: A fresh install and an upgrade both deliver the companion files, and the root and template copies of every changed skill and agent are byte-identical once the owner has applied the root patches.
- AC-8: The full tests and lint do no worse than the baseline taken on `f66de524`.
- AC-9: The owner has written steps to disable `pr-review-toolkit`, `feature-dev` and the `code-review` plugin for this project, and a corrected line 48 for `office-hours`. No plugin file is changed by this item.
- AC-10: `/simplify` is run on one small and one large diff, and the `docs/eval-tasks.md` list is run after the wording slice and after the split. Results, or the reason a run was not made, are recorded.

## Architecture

Details: `architecture.md`. Wording changes and two word-for-word moves into companion files. No hook, script or installer change. The template changes first, test first; the owner then applies the root `CLAUDE.md` patch and the root `.claude/` copies by hand. Splitting `build-slice` was dropped by the owner on 30/12/2026.

Tests run only in a throwaway clone. On this Mac some checks fail before any change, so a commit is green here when its failing set equals the baseline's, and the full pass is the Linux CI on the pull request.

## Security

Six STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. Agent tokens and CI minutes: unknown. The eval list (T4 and T8) starts paid `claude` sessions: cost unknown, so each run needs the owner's yes first, or the reason for not running is recorded.

## CI and deployment

No workflow or suite list changes. Not deployed. Installed projects get the change with their next upgrade.

## Slices and tasks

Three slices, all reviewed per task. PA3 can be dropped, whole or by task, without touching PA1 and PA2. Sizes are estimates and count both commits. **[owner]** means the owner applies the root copy or patch. "+ root" means the same files under root `.claude/`, byte for byte. Each task that changes `template/` or `tests/` also adds rows to `docs/harness-changes/FEAT-prompt-audit.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-prompt-audit-T1 | Rust rules out of the root CLAUDE.md **[owner]** | PA1 Wording | AC-1, AC-8 | `CLAUDE.md` | 10 | n/a: prose, checked by one command |
| FEAT-prompt-audit-T2 | Simplify without extra agents **[owner]** | PA1 Wording | AC-2, AC-7, AC-8 | `template/.claude/skills/simplify/SKILL.md`, + root, `README.md`, `tests/template_test.sh` | 30 | n/a: prose with static checks |
| FEAT-prompt-audit-T3 | Reviewer descriptions **[owner]** | PA1 Wording | AC-3, AC-6, AC-7, AC-8 | `template/.claude/agents/{commissar,inquisitor}.md`, + root, `tests/template_test.sh` | 25 | n/a: prose with static checks |
| FEAT-prompt-audit-T4 | Try simplify and re-run the eval list | PA1 Wording | AC-2, AC-8, AC-10 | `docs/evals.md`, `docs/eval-tasks.md` | 15 | n/a: record of runs |
| FEAT-prompt-audit-T5 | Plugin steps for the owner | PA2 Plugins | AC-9 | `docs/plan/items/FEAT-prompt-audit/owner-steps.md` | 40 | n/a: steps for the owner |
| FEAT-prompt-audit-T6 | Split bugfix item mode **[owner]** | PA3 Split the long skills | AC-4, AC-5, AC-6, AC-7, AC-8 | `template/.claude/skills/bugfix/{SKILL,item-mode}.md`, + root, `tests/template_test.sh` | 180 | every non-empty line of the old skill is in the pair as often as before, and the moved block is the same bytes in the same order; run once against the base |
| FEAT-prompt-audit-T7 | Split intent-interview new feature **[owner]** | PA3 Split the long skills | AC-4, AC-5, AC-6, AC-7, AC-8 | `template/.claude/skills/intent-interview/{SKILL,new-feature}.md`, + root, `tests/{template,two_features}_test.sh` | 190 | as T6 |
| FEAT-prompt-audit-T8 | Install, upgrade and eval check | PA3 Split the long skills | AC-7, AC-8, AC-10 | `docs/evals.md`, `docs/eval-tasks.md` | 15 | n/a: record of runs |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: confirmed by the owner, "yes please", 30/12/2026; `intent.md`
- [x] UX mocked up: no screens; what the owner sees is in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-10
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: six rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [ ] Costs considered
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: "Yes", 30/12/2026, for code edits on `item/FEAT-prompt-audit`
