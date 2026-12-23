---
name: safeguards-proposal
description: Proposed slices S31 to S34, which close the silent safeguard gaps found in the review of 23/12/2026, simplify the Windows installer and give every file a YAML header.
---
# Proposal: safeguards that say when they are off, one installer, a header on every file

Status: the owner accepted the recommended D-1, D-2 and D-3 on 23/12/2026 (message "yes to all three, go with your recommendations"). The slices are now in `plan.md`, which is the source of truth from here and needs its own approval. No code until then.

## Intent

What I intend to do is make every safeguard either work or say plainly that it does not, keep one installer instead of two, and start every file with a short YAML header.

- Affected: anyone who installs or upgrades the harness, and anyone reading its files.
- Out of scope: the other review findings (the pilot clean-up, `scripts/fsm`, the benchmarks, prose tests, prompt length).
- Owner only, in GitHub settings: finding 1, protect `main`. The current ruleset targets no branch. Target the default branch, require a pull request and require the CI jobs.

## Decisions for the owner

| Id | Question | Recommended | Alternative |
|---|---|---|---|
| D-1 | Replace `install.ps1` with a small script that runs `install.sh` in WSL2? | Yes, and first, so S32 is built once instead of twice. The README already says Claude Code does not start in these projects on native Windows. | Keep both. Every S32 installer change is then written and tested twice. |
| D-2 | Which files that could hold a header should not? | `README.md` files, because GitHub shows the header as a table above the text, and `CLAUDE.md` files, because they are read into every session and are owner-only. | Include them. |
| D-3 | What is in the header? | `name` and `description`, the same two fields the skills use. Existing extra fields stay. | Add fields such as `used_by`. They go out of date more easily. |

## Header rule

The header is the first thing in the file, after a `#!` line if there is one. It uses the file's own comment marker: plain `---` in Markdown, `# ---` in shell, Python, PowerShell, YAML and TOML, `// ---` in Rust and TypeScript, `-- ---` in SQL.

    #!/usr/bin/env bash
    # ---
    # name: cloud-check
    # description: Stop hook. In cloud sessions, runs the base branch's copy of check.sh and asks for a fix up to three times.
    # ---

Exempt, listed in one place in the check:
- Formats with no comments: JSON, JSONL, CSV, images.
- Generated or exact-content files: lock files, hash manifests, test fixtures, `docs/plan/APPROVED`, empty placeholders.
- HTML, CSS and SVG assets, `LICENSE` and `.env` files.
- The vendored `security-audit` skill, which must not be edited here.
- The files in D-2, if accepted.

The comment ratchet stops counting a valid header of up to 6 lines. Without that change every new header fails it. The description replaces an opening comment that says the same thing. Limits and security notes stay.

## Acceptance criteria

- AC-101: `install.ps1` runs `install.sh` in WSL2 with the same target and options, passes back its exit code, and handles spaces, quotes, `$` and `;` in a path as plain text. With no usable WSL2 it changes nothing and says how to install it.
- AC-102: When the project's `.claude/settings.json` does not run `plan-gate.sh`, install and upgrade end with "PLAN GATE NOT ACTIVE", say what is missing, and save the template copy beside it. The owner's file is not changed.
- AC-103: The installer says the sandbox is on only when the project's settings turn it on. It warns when `jq` is missing. `--help` prints the usage and exits 0.
- AC-104: Every stack gets `.github/workflows/security.yml` with the hidden Unicode, gitleaks, new-dependency and Semgrep steps and the commit-size job, unchanged. `ci.yml` keeps only the Rust and web jobs. An upgrade adds the file, and says so when a kept, edited `ci.yml` still has its own copies.
- AC-105: The settings deny Claude's file tools reading the common credential locations in the home folder, such as `~/.ssh` and `~/.aws`. No existing deny is removed.
- AC-106: Upgrading `active-security` replaces a file the owner never edited and keeps one they did. If any file is kept, the new version is not recorded and `doctor` warns.
- AC-107: The fuzz run fails when `cargo fuzz list` fails.
- AC-108: The React snippet check exits non-zero when any test file fails, and auto-update then rejects the draft.
- AC-109: Every tracked file that is not exempt starts with a valid header. A CI check names each file that does not. An unreadable file or malformed header fails.
- AC-110: The comment ratchet ignores only a valid header of up to 6 lines. Any other new comment line still counts.

## Slices and tasks

Order: S31, S32, S33, S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33 and S32-T3 may be built first. S34 comes last, after #169 and #190 are merged or closed, so headers do not collide with other edits. Each task that changes a gate test adds its row to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S31-T1 | WSL2 check | S31 One installer | AC-101 | `docs/spikes/s31-wsl.md`. **[owner runs it on Windows]** Confirm path conversion, line endings, git ownership on a Windows drive and the exit code. Stop if any fails | 40 | n/a: research note |
| S31-T2 | Small Windows script | S31 One installer | AC-101 | `install.ps1`, `tests/install.tests.ps1`, `tests/install_parity_test.sh` (removed), `.gitattributes` (LF for shell files), both workflows, `tests/ci_test.sh`, `README.md`, `docs/installer.md`. Split into several commits: the removals alone pass 400 lines | 250 new, about 2,300 removed | any generated path reaches `install.sh` byte for byte |
| S32-T1 | Say when the gate is off | S32 Honest installer | AC-102, AC-103 | `install.sh`, `tests/install_test.sh`, `docs/installer.md`, `docs/plan-gate.md` | 200 | for generated settings files, the warning prints exactly when the gate hook is absent; the owner's file never changes |
| S32-T2 | Security checks for every stack **[owner approves the workflow]** | S32 Honest installer | AC-104 | `template/.github/workflows/{ci,security}.yml`, `install.sh`, `template/REVIEW.md`, `template/docs/security-checks.md`, `template/.claude/skills/existing-code/SKILL.md`, tests | 250 | n/a: moved configuration, checked line by line |
| S32-T3 | Home folder secrets | S32 Honest installer | AC-105 | `template/.claude/settings.json`, `tests/template_test.sh`, `README.md` | 60 | n/a: static list |
| S33-T1 | Upgrades that really upgrade | S33 Capabilities fail closed | AC-106 | `capabilities/active-security/install.sh`, `capabilities/cap.sh`, `tests/active_security_test.sh`, `tests/capabilities_test.sh` | 220 | for generated edits, an edited file is never replaced without `--force`, and an unedited one always is |
| S33-T2 | Fuzz and React failures count | S33 Capabilities fail closed | AC-107, AC-108 | active-security `run.sh`, `capabilities/rag/verify/react/verify.sh`, their tests | 100 | n/a: exit codes, example tests |
| S34-T1 | Header check and ratchet | S34 Header on every file | AC-109, AC-110 | `scripts/check-headers.py`, `scripts/comment-ratchet.sh`, `tests/headers_test.sh`, `tests/comment_ratchet_test.sh`, `tests/run-all.sh`. Reports only, until S34-T4 | 280 | generated headers round-trip; a comment outside a valid header is always counted |
| S34-T2 | Headers: template | S34 Header on every file | AC-109 | `template/` | 41 files | n/a: checked by S34-T1 |
| S34-T3 | Headers: capabilities, plugins, scripts, tests | S34 Header on every file | AC-109 | those folders, `assets/` and the root files | 187 files | as above |
| S34-T4 | Headers: docs, then enforce | S34 Header on every file | AC-109 | `docs/`, `patterns/`, `.github/`, and the check turned on in CI | 66 files | as above |
| S34-T5 | Upgrade this repo **[owner]** | S34 Header on every file | AC-109 | root `.claude/` through `install.sh --upgrade` | n/a | n/a |

## Security rows to add

| Boundary | Threat | Mitigation | Proof |
|---|---|---|---|
| PowerShell to WSL2 | Tampering: a path run as a command | Arguments passed as a list, never joined into a command string | S31-T2 property test |
| Owner's settings to the installer | Elevation of privilege: work starts with no gate | Loud final warning; the file is never changed silently | S32-T1 |
| Capability upgrade | Tampering: old scanner scripts recorded as new | Hash per file; no version recorded when a file is kept | S33-T1 |
| Header block | Tampering: hiding comments from the ratchet | 6-line limit and the two required fields | S34-T1 property test |

Limits: `Read` denies cover Claude's file tools and the Bash file commands it recognises, not every program. A header says what a file is for, and nothing checks that it is still true.

## Cost and risk

- Money: no new service, licence or dependency. Agent tokens: unknown.
- Main risk: S31 on a real Windows machine. It is untested, so S31-T1 comes first and stops the slice if it fails.
- S34 adds a header to 308 files (counted 23/12/2026, with D-2 accepted; 14 of them arrive through S34-T5), so it will conflict with open branches. Start it when #169 and #190 are merged or closed.
- Customers see a large first upgrade, because most template files gain a header. Files they edited are kept, as today.

## On approval

1. Record the owner's answers to D-1 to D-3 here.
2. Put the criteria, tasks and security rows in the plan files, and run `plan-approval`.
3. Run `build-slice` for S31, then S32 to S34.
