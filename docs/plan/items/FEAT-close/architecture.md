# Architecture

Shared source: `docs/plan/architecture.md`, section "Second feature (P1 rest and P2) architecture".

## Architecture

P1 (rest) and P2: section "Second feature (P1 rest and P2) architecture" of `docs/plan/architecture.md`. One resolver, `item-dir.sh`, finds the plan folder for the gate, hooks and skills. A feature's design stays in its own folder until `close-feature` folds it into the shared files.

## Security

P1 (rest) and P2: four rows in section "Second feature (P1 rest and P2) security" of `docs/plan/security.md`, one mitigated and three open (planned).

## Cost

- P1 (rest) and P2: unknown. About A$3.19 a task in one test project slice (`docs/evals.md`) would put eight agent-built tasks near A$26, as a rough guide only. No services or licences.

## CI and deployment

P1 (rest) and P2: the new tests join `tests/run-all.sh`. No `.github/` change. Not deployed.

## Slices and tasks

Built after P1 and before S17.

All other root copies arrive in P2-T4.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P2-T1 | Close check | P2 Close a feature | AC-55 | `template/.claude/skills/close-feature/close-check.sh`, `tests/close_feature_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 280 | for generated row states, exit 0 only when all conditions hold; row order never matters; running it changes no file |
| P2-T2 | Close skill | P2 Close a feature | AC-56 | `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md` (points to it after the last slice), `tests/template_test.sh`, `docs/harness-changes.md`, `README.md` | 180 | n/a, prose with static checks |
| P2-T3 | Two features, start to finish | P2 Close a feature | AC-57 | `tests/two_features_test.sh`, `tests/run-all.sh` | 250 | n/a, one scripted scenario |
| P2-T4 | Upgrade this repo and do a real run **[owner]** | P2 Close a feature | AC-58 | root `.claude/` through `install.sh --upgrade`, `docs/evals.md` | 40 | n/a |

## How to run it

n/a
