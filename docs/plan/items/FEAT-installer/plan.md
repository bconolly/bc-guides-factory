# Plan

## Intent

Item `FEAT-installer`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

Sixth intent: make every safeguard work or say plainly that it does not, keep one installer instead of two, and start every file with a short YAML header (S31 to S34). From the review of 23/12/2026; the owner accepted D-1 to D-3 the same day. Details: `docs/plan/safeguards-proposal.md`.

## UX and acceptance criteria

S31 replaces the PowerShell installer behind AC-30 and AC-85. Both still hold for the small script that takes its place.

- AC-101: `install.ps1` runs `install.sh` in WSL2 with the same target and options, passes back its exit code, and handles spaces, quotes, `$` and `;` in a path as plain text. With no usable WSL2 it changes nothing and says how to install it.
- AC-102: When the project's `.claude/settings.json` does not run `plan-gate.sh`, install and upgrade end with "PLAN GATE NOT ACTIVE", say what is missing, and save the template copy beside it. The owner's file is not changed.
- AC-103: The installer says the sandbox is on only when the project's settings turn it on. It warns when `jq` is missing. `--help` prints the usage and exits 0.
- AC-104: Every stack gets `.github/workflows/security.yml` with the hidden Unicode, gitleaks, new-dependency and Semgrep steps and the commit-size job, unchanged. `ci.yml` keeps only the Rust and web jobs. An upgrade adds the file, and says so when a kept, edited `ci.yml` still has its own copies.
- AC-105: The settings deny Claude's file tools reading the common credential locations in the home folder, such as `~/.ssh` and `~/.aws`. No existing deny is removed.

## Architecture

S31 to S34: section "Honest safeguards and headers (S31 to S34) architecture" of `docs/plan/architecture.md`. `install.ps1` only starts `install.sh` in WSL2. The general security checks move to their own workflow. Capability upgrades compare file hashes. One script checks headers.

## Security

S31 to S34: four rows in section "Honest safeguards and headers (S31 to S34)" of `docs/plan/security.md`, one mitigated and three open (planned). No new secret, permission or dependency.

## Cost

- S31 to S34: no new service or licence. Agent tokens: unknown.

## CI and deployment

S31 to S34: S31-T2 edits both installer workflows, S32-T2 adds `security.yml` to the template, and S34-T4 adds the header check to CI. Not deployed.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: S8.3-T2-code-1, S8.3-T2-code-2, S8.3-T2-sec-1 and S8.3-T2-sec-2 (S31-T2). Before each task, also check that file's `open` rows that name one of the task's files.

Order: S33 first, then S31, S32, S35 and S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33, S32-T3 and S35 may be built before them. S34 comes last, so headers do not collide with other edits. It does not wait for #169, which is parked (owner, 24/12/2026). Each task that changes a gate test adds its row to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S31-T1 | WSL2 check | S31 One installer | AC-101 | `docs/spikes/s31-wsl.md`. **[owner runs it on Windows]** Confirm path conversion, line endings, git ownership on a Windows drive and the exit code. Stop if any fails | 40 | n/a: research note |
| S31-T2 | Small Windows script | S31 One installer | AC-101 | `install.ps1`, `tests/install.tests.ps1`, `tests/install_parity_test.sh` (removed), `.gitattributes` (LF for shell files), both workflows, `tests/ci_test.sh`, `README.md`, `docs/installer.md`. Split into several commits: the removals alone pass 400 lines | 250 new, about 2,300 removed | any generated path reaches `install.sh` byte for byte |
| S32-T1 | Say when the gate is off | S32 Honest installer | AC-102, AC-103 | `install.sh`, `tests/install_test.sh`, `docs/installer.md`, `docs/plan-gate.md` | 200 | for generated settings files, the warning prints exactly when the gate hook is absent; the owner's file never changes |
| S32-T2 | Security checks for every stack **[owner approves the workflow]** | S32 Honest installer | AC-104 | `template/.github/workflows/{ci,security}.yml`, `install.sh`, `template/REVIEW.md`, `template/docs/security-checks.md`, `template/.claude/skills/existing-code/SKILL.md`, tests | 250 | n/a: moved configuration, checked line by line |
| S32-T3 | Home folder secrets | S32 Honest installer | AC-105 | `template/.claude/settings.json`, `tests/template_test.sh`, `README.md` | 60 | n/a: static list |

## Deferred acceptance criteria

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
