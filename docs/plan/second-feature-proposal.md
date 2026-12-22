# Proposal: build a second feature, then close it

Status: owner approved adding this to the plan with the recommended D-1 to D-3, 22/12/2026. The plan itself still needs `plan-approval`. No code until then. `plan.md` is the source of truth from here.

## Intent
What I intend to do is let an installed project plan, build and close one feature after another, so its plan files always describe the app as it is now.

- Affected: anyone adding a feature to a project that already has an approved plan.
- Out of scope: A2A, per-slice review, erosion checks, the `sre` capability, and running `capabilities/autonomous` on an item.

## Problem (read from the repo)
1. `bugfix` sends new features to `intent-interview`, whose step 1 stops when `docs/plan/APPROVED` exists. No skill says what to do next.
2. The template gate supports `docs/plan/items/<id>/` (P1-T2, done). The skills, agents and Stop hooks do not (P1-T3 and P1-T5, approved but not built).
3. P1-T3 misses files that also use root plan paths: the `ux`, `architecture` and `security-plan` skills, and the `architect`, `designer` and `security-reviewer` agents (P1-T5 covers only the last).
4. The gate accepts only branch `item/<id>`. Claude Code cloud sessions work on `claude/...` branches. Checked on 22/12/2026 in a throwaway repo with valid markers: a code edit was allowed on `item/FEAT-x` and refused on `claude/serene-abc`.
5. A new feature has to change `intent.md`, `architecture.md` or `security.md`. AC-20 makes any such change block every item, so two features could not be planned side by side.
6. No skill archives a finished plan or updates the architecture. It has been done by hand here.

## Design
- **One resolver.** `.claude/hooks/item-dir.sh` prints the plan folder for the current branch: `docs/plan` with no `items/` folder, else `docs/plan/items/<id>`. The gate, both Stop hooks and every skill call it. Nothing else parses a branch name.
- **A feature's design stays in its folder.** `items/<id>/` holds the feature's own `intent.md`, `ux.md`, `architecture.md`, `security.md` and `plan.md`, each describing only what changes. The shared files change only at close, so planning one feature never blocks another. This solves problem 5 without weakening AC-20.
- **Closing a feature.** A new `close-feature` skill runs on the feature's branch after its last slice, before the pull request merges:
  1. Check that every task is `done` and every slice has a judge pass, an owner acceptance or an owner skip.
  2. Ask the owner to drop each open deferred finding or carry it to the root `deferred.md`.
  3. Fold the feature's changes into the shared `intent.md`, `ux.md`, `architecture.md` and `security.md`, written as the app is now, not as history. Prefix folded criteria with the item id.
  4. Move the folder to `docs/plan/archive/<id>/`.
  5. Show the owner the shared-file diff and ask for a yes. Only then write the root marker.
  6. Run `close-check.sh`.
- **First feature on an existing project.** `intent-interview` offers "new feature" when a plan is approved. If the root plan has unfinished tasks it stops and lists them. Otherwise it archives the root plan, creates the first item and asks for the root marker to be approved in its new form.
- **Two features closing together.** The second one merges main, folds its changes in again and asks for the root approval again. It never picks one side of a marker conflict.

## Decisions for the owner
| Id | Question | Recommended | Alternative |
|---|---|---|---|
| D-1 | How does the gate find the item on a `claude/...` branch? | Line 4 of the item's marker holds the branch name, written when the owner approves. Exactly one item must match, else the gate refuses. `item/<id>` still works. | Keep `item/<id>` only. Cloud sessions then cannot build items unless told to use that branch. |
| D-2 | When does a feature close? | Before merge, in the same pull request, so main always matches the code. | After merge, in its own pull request. Main is out of date in between. |
| D-3 | When is this built? | Next, before S17. It does not touch the gateway files. | After S20. |

This repo cannot switch itself to items until S17 to S20 are finished or moved, because its root plan has unfinished tasks. Shipping the change does not switch any project over.

## Acceptance criteria (new)
AC-16 to AC-21 stay. If D-1 is accepted, AC-14's last sentence becomes: "On a branch that is neither `item/<id>` nor named on line 4 of exactly one item's marker, only `docs/plan/` may be edited."

- AC-52: With an approved plan and no unfinished tasks, `intent-interview` offers a new feature, creates `docs/plan/items/<id>/` and archives the root plan. With unfinished tasks it lists them and changes nothing.
- AC-53: `ux`, `architecture`, `security-plan` and `plan-approval`, and the agents they call, read and write the item's own files when an item is active. Planning a feature changes no shared file.
- AC-54: (D-1) A code edit is allowed on a branch named on line 4 of exactly one approved item's marker. No match, two matches, a hostile name or a copied marker is refused.
- AC-55: `close-check.sh <id>` exits 0 only when every task row is `done`, no deferred row is `open` or `planned`, the item folder is archived whole, no live folder remains and the root marker matches the shared files. Otherwise it exits 1 and names each reason.
- AC-56: `close-feature` writes the root marker only after the owner's own yes to the shared-file diff.
- AC-57: A scripted test takes a throwaway project through feature one, close, feature two and close. The gate and hooks give the expected answer at each step, and feature two starts from the updated shared files.
- AC-58: One real run of a second feature in a test project is recorded in `docs/evals.md`, with its cost.

## Tasks
Template files first. The developer can edit `template/.claude/`. The root `.claude/` copies then arrive when the owner runs `install.sh --upgrade`, so nothing is copied by hand. This replaces "owner edits by hand" in P1-T3 and P1-T5.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P1-T5 | Shared resolver, hooks and settings | P1 | AC-18, AC-19, AC-21 | `template/.claude/hooks/{item-dir,plan-gate,progress-check,review-check}.sh`, `template/.claude/settings.json`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 350 | gate and hooks resolve the same folder for any generated branch and id; no `items/` folder gives today's answers |
| P1-T6 | Branch named in the marker (D-1) | P1 | AC-14, AC-54 | `template/.claude/hooks/item-dir.sh`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 180 | for generated branch names and marker sets, allowed only when exactly one marker matches |
| P1-T3a | Planning skills and agents use the item folder | P1 | AC-16, AC-52, AC-53 | `template/.claude/skills/{intent-interview,ux,architecture,security-plan,plan-approval,existing-code}/SKILL.md`, `template/.claude/agents/{architect,designer}.md`, `tests/template_test.sh`, `docs/harness-changes.md` | 300 | n/a, prose with static checks |
| P1-T3b | Build skills and agents use the item folder | P1 | AC-16, AC-17 | `template/.claude/skills/{bugfix,eval-set}/SKILL.md`, `template/.claude/skills/build-slice/{SKILL,decision-cards,review-checks}.md`, `template/.claude/agents/{developer,judge,code-reviewer,security-reviewer}.md`, `tests/template_test.sh`, `docs/harness-changes.md` | 300 | n/a, prose with static checks |
| P1-T7 | Guide is live | P1 | AC-17, AC-18 | `template/docs/parallel-items.md` (removes "not yet active"; closes P1-T4-code-3, sec-2, sec-3), `docs/plan-gate.md`, `README.md` | 120 | n/a, docs |
| P2-T1 | Close check | P2 Close a feature | AC-55 | `template/.claude/skills/close-feature/close-check.sh`, `tests/close_feature_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 280 | for generated row states, exit 0 only when all conditions hold; row order never matters; running it changes no file |
| P2-T2 | Close skill | P2 Close a feature | AC-56 | `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md` (points to it after the last slice), `tests/template_test.sh`, `docs/harness-changes.md`, `README.md` | 180 | n/a, prose with static checks |
| P2-T3 | Two features, start to finish | P2 Close a feature | AC-57 | `tests/two_features_test.sh`, `tests/run-all.sh` | 250 | n/a, one scripted scenario |
| P2-T4 | Upgrade this repo and do a real run **[owner]** | P2 Close a feature | AC-58 | root `.claude/` through `install.sh --upgrade`, `docs/evals.md` | 40 | n/a |

P1-T3a and P1-T3b replace P1-T3. Order: P1-T5, P1-T6, P1-T3a, P1-T3b, P1-T7, then P2. If D-1 is declined, drop P1-T6 and AC-54.

## Security rows to add
| Boundary | Threat | Mitigation | Proof |
|---|---|---|---|
| Branch name on marker line 4, to the gate | Spoofing | Exact string match, never evaluated. The marker must also pass the id and plan-hash checks. Exactly one match | P1-T6 property test |
| Merged branch name used again | Elevation of privilege | Closing moves the marker to `archive/`, which the gate never reads | P2-T3 |
| Feature design to the shared files | Tampering | The owner approves the shared-file diff, and the root marker holds its hash | P2-T1, P2-T2 |
| Open findings at close | Repudiation | `close-check.sh` fails while any row is `open` or `planned` | P2-T1 |

Limits: approval is still a prose rule. A Bash command can write a marker, as today.

## Cost and risk
- Cost: unknown. The one comparable figure is about A$3.19 a task (test project, S4, `docs/evals.md`), which would put eight agent-built tasks near A$26. These tasks change more prose and tests, so treat that as a rough guide.
- Main risk: skill text is checked statically, so only the real run (P2-T4) shows that Claude follows it.
- No new dependencies and no `.github/` changes.
- `capabilities/autonomous` reads only the root plan. With `items/` present its hash check should refuse to start, which is the safe result. P2-T3 confirms it.

## On approval
1. Put the rows and criteria above in `plan.md`, `ux.md`, `architecture.md` and `security.md`.
2. Run `plan-approval` again and write the new marker after the owner's yes.
3. Run `build-slice` for P1, then P2.
