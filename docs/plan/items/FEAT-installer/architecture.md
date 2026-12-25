# Architecture

Shared source: `docs/plan/architecture.md`, section "Honest safeguards and headers (S31 to S34) architecture".

## Architecture

S31 to S34: section "Honest safeguards and headers (S31 to S34) architecture" of `docs/plan/architecture.md`. `install.ps1` only starts `install.sh` in WSL2. The general security checks move to their own workflow. Capability upgrades compare file hashes. One script checks headers.

## Security

S31 to S34: four rows in section "Honest safeguards and headers (S31 to S34)" of `docs/plan/security.md`, one mitigated and three open (planned). No new secret, permission or dependency.

## Cost

- S31 to S34: no new service or licence. Agent tokens: unknown.

## CI and deployment

S31 to S34: S31-T2 edits both installer workflows, S32-T2 adds `security.yml` to the template, and S34-T4 adds the header check to CI. Not deployed.

## Slices and tasks

Order: S33 first, then S31, S32, S35 and S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33, S32-T3 and S35 may be built before them. S34 comes last, so headers do not collide with other edits. It does not wait for #169, which is parked (owner, 24/12/2026). Each task that changes a gate test adds its row to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S31-T1 | WSL2 check | S31 One installer | AC-101 | `docs/spikes/s31-wsl.md`. **[owner runs it on Windows]** Confirm path conversion, line endings, git ownership on a Windows drive and the exit code. Stop if any fails | 40 | n/a: research note |
| S31-T2 | Small Windows script | S31 One installer | AC-101 | `install.ps1`, `tests/install.tests.ps1`, `tests/install_parity_test.sh` (removed), `.gitattributes` (LF for shell files), both workflows, `tests/ci_test.sh`, `README.md`, `docs/installer.md`. Split into several commits: the removals alone pass 400 lines | 250 new, about 2,300 removed | any generated path reaches `install.sh` byte for byte |
| S32-T1 | Say when the gate is off | S32 Honest installer | AC-102, AC-103 | `install.sh`, `tests/install_test.sh`, `docs/installer.md`, `docs/plan-gate.md` | 200 | for generated settings files, the warning prints exactly when the gate hook is absent; the owner's file never changes |
| S32-T2 | Security checks for every stack **[owner approves the workflow]** | S32 Honest installer | AC-104 | `template/.github/workflows/{ci,security}.yml`, `install.sh`, `template/REVIEW.md`, `template/docs/security-checks.md`, `template/.claude/skills/existing-code/SKILL.md`, tests | 250 | n/a: moved configuration, checked line by line |
| S32-T3 | Home folder secrets | S32 Honest installer | AC-105 | `template/.claude/settings.json`, `tests/template_test.sh`, `README.md` | 60 | n/a: static list |

## How to run it

n/a
