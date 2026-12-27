---
name: easy-install-proposal
description: Proposed slices S47 to S49, a setup plugin and a verified one-command download that both run the existing installer.
status: approved by the owner 24/12/2026 and moved to docs/plan/items/FEAT-easy-install/, which is the source of truth from here
date: 24/12/2026
---
# Proposal: easy install for Armature

The owner answered every question and approved this proposal on 24/12/2026. The slices are now in `docs/plan/items/FEAT-easy-install/`, which is the source of truth from here. The rest is the evidence and the build detail.

On 27/12/2026 the owner cut the one-command download (S49-T1, S49-T3, AC-146, AC-149) and upgrading inside Claude Code (part of AC-145). Text below about either is history.

## Intent

What I intend to do is let someone who is not very technical add Armature to a project by typing a few lines in Claude Code and answering questions in chat, with every safety feature still in place.

- Today: copy this repo beside the project, run `install.sh` in a terminal, answer prompts, and already have the tools.
- Out of scope: the optional capabilities, and any marketplace run by someone else.

## What will be built

**Option D: a setup plugin and a one-command download, both free and public.** I had recommended the plugin alone. The owner chose both.

Route 1, in Claude Code ([one-line install](https://code.claude.com/docs/en/plugins/install.md#add-a-marketplace-and-install-in-one-command) needs 2.1.275, and git):

    /plugin install armature --marketplace https://github.com/bconolly/bc-guides-factory.git
    /armature:setup

Route 2, one line copied from the README into a terminal. It downloads a pinned version, checks its SHA-256 against the value in that line, and runs `install.sh` only if they match.

Both check the computer, ask the same six questions and run the same `install.sh`. The files land in the project, so the gate, deny rules, sandbox and CI work as now.

**What is weak about this:**
- The hardest steps remain: a paid Claude account, and WSL2 on Windows.
- Two routes to test and support.
- Upgrading inside Claude Code means letting a command change `.claude/`, which the sandbox and deny rules normally stop. See "Upgrading inside Claude Code".
- Claude's reading of a skill can vary, so every check must live in a script.

## Options

| | A. Pure plugin | B. Setup plugin | C. One-command download | D. B and C |
|---|---|---|---|---|
| User steps | 1 line | 2 lines, 6 answers | 1 terminal command, 6 answers | Either |
| Plan gate | Yes, as a plugin hook | Yes | Yes | Yes |
| Deny rules, sandbox, CI, `CLAUDE.md` | **No** | Yes | Yes | Yes |
| Teammates and cloud | Each installs it | In the repo | In the repo | In the repo |
| Upgrades | Easiest | Update plugin, run setup again | Run the new line | Both |
| Mac, Linux, WSL2 | Yes | Yes | Yes | Yes |
| Native Windows | No sandbox | Stops, explains WSL2 | Needs S31 | As B and C |
| Effort | Large: rename and retest | About 1,180 lines | Unknown | About 1,280 lines |
| Main risk | Looks safe, is not | Installing inside a session | Teaches people to paste download commands | Two routes to support |

## Licence: free to use, no resale

The owner chose a free, public marketplace, and a licence that is free to use with no resale. Today's licence does not allow that, so it needs new wording.

- `LICENSE` grants use only to people who bought the template and bars sharing it. The README says the same.
- The bundled `security-audit` skill has its own MIT licence and must keep it.
- The BC Guides name and logo are reserved now, and can stay reserved under a new licence.
- Copies released under a free licence generally cannot be taken back, so this must be settled before S49 publishes.
- What past buyers were promised is unknown.

| Choice | Lets people | Stops |
|---|---|---|
| Open source, such as MIT or Apache-2.0 | Use, change, share and sell it | Very little |
| Free to use, no resale | Use and change it in their own and clients' projects | Reselling or republishing it as a template |

This is not legal advice. Ask a lawyer to check the wording.

## Decisions

| Id | Question | Answer |
|---|---|---|
| D-S47-1 | Which option? | D, plugin and download command (recommended: B) |
| D-S49-1 | How do people get it? | Free, public marketplace (recommended: zip for buyers) |
| D-S49-2 | Does this repo stay public? | Yes, it follows from D-S49-1 |
| D-S47-2 | Where do upgrades run? | Allowed in Claude Code (recommended: own terminal) |
| D-S47-3 | When does it start? | S47 now; S48 and S49 after S31 and S32-T1 (owner, 25/12/2026). Was: after S31, S32-T1 and #169 |
| D-S49-3 | Which licence? | Free to use, no resale (as recommended). The owner supplies the wording, checked by a lawyer |

## Work in progress it depends on

- **Before S48 and S49: S31** (one installer, or every change here is written twice) and **S32-T1** (its gate and `jq` warnings are reused by `doctor`). S47 no longer waits for them, and nothing waits for #169 (owner, 25/12/2026).
- **#197 and #200** changed `README.md` and are now closed, so S49-T2 starts from the current `main`.
- **S34** adds headers to every file. Whichever lands second adds the new ones.
- **#195, #198, #199 and S32-T2:** not blockers.

## What the docs say

Read on 24/12/2026. "Tested" means also run with Claude Code 2.1.357 on Linux.

| Claim | Result |
|---|---|
| A plugin cannot change the project at install | **Partly true.** There is no general install step ([layout](https://code.claude.com/docs/en/plugins/manifest-reference.md#standard-layout)), but a [`command` source](https://code.claude.com/docs/en/plugins/marketplace-reference.md#command-plugin-source) runs a command, and hooks run [with your full access](https://code.claude.com/docs/en/plugins/security.md). Tested: a plugin's start hook wrote into the project. We should not install that way, because the user has not agreed to it. |
| A plugin's `CLAUDE.md` is not loaded | **True** ([docs](https://code.claude.com/docs/en/plugins/components.md#skills)). Tested. |
| A plugin can supply deny rules, sandbox settings or CI | **No.** None is a [plugin component](https://code.claude.com/docs/en/plugins/manifest-reference.md#standard-layout). Tested: a deny rule and sandbox block in a plugin's `settings.json` did nothing. |
| Plugin agents ignore some fields | **True:** `permissionMode`, `hooks`, `mcpServers`, `initialPrompt` ([docs](https://code.claude.com/docs/en/plugins/components.md#agents)). Armature's agents use none today. |
| Skills and agents are renamed | **True:** `/armature:tdd`, `armature:developer` ([skills](https://code.claude.com/docs/en/skills.md), [agents](https://code.claude.com/docs/en/sub-agents.md)). Under A, 14 skills, 8 agents and the hooks' `.claude/` paths need changing or retesting. B avoids this. |

## Running the installer inside Claude Code

- **A first install already runs there** and takes answers from standard input (tested). Only `--upgrade` refuses. The plan gate is not in the way, because it is not installed yet.
- **Missing answers are silent.** Tested: with no input, an empty folder is recorded as a Rust project.
- **An active sandbox breaks it.** Tested: the install stopped part way, with `CLAUDE.md` written and `.claude/` empty, and the next run treated that `CLAUDE.md` as the owner's own. Sandboxed writes to [some `.claude` files can fail](https://code.claude.com/docs/en/sandbox-reference.md#configuration-files-that-sandboxed-writes-can-fail-on), so the installer must check first.

## Upgrading inside Claude Code

The aim is to allow it without loosening any rule in the project.

- `/armature:setup` in a project that has Armature offers the upgrade. Only the user can start it.
- It first shows what would change (`--dry-run`), then asks.
- The sandbox blocks writes to `.claude/`, so the upgrade must run outside it. The project already has an `ask` rule for every such command, so Claude Code should show the exact command and the user approves it. No standing permission is added.
- `install.sh` keeps refusing `--upgrade` inside Claude Code unless the new `--approved-in-chat` flag is passed. The flag prevents accidents. It is not a security control, because Claude could type it. The approval prompt is the control.
- If the prompt is refused or does not appear, the skill prints the terminal command instead.
- What is lost: a user who approves without reading can let a bad command change the safety rules. Backups in `.harness-backup/` and the git commit make an upgrade visible and reversible.

Not tested yet. S48-T2 must show the prompt in each permission mode, including `bypassPermissions`. If any mode skips it, that mode gets the terminal command only.

## The computer check (`/armature:doctor`)

A read-only script. For each item it prints OK or MISSING, why it matters, and the exact command for this computer. It installs nothing. It runs **before** the install, because Claude Code will not start in the project afterwards if the sandbox tools are missing.

| Needs | Who | Evidence |
|---|---|---|
| Claude Code on a paid plan, Console account or supported cloud provider | Everyone | The free plan [does not include it](https://code.claude.com/docs/en/setup.md) |
| Claude Code 2.1.295 or later | Everyone | Older versions ignore the gate's [`onFailure`](https://code.claude.com/docs/en/hooks.md#block-the-action-when-a-hook-fails) setting |
| `jq` | Everyone | `plan-gate.sh` denies every edit without it |
| git | Everyone | Commits, upgrades and review need it. Claude Code itself does not |
| bubblewrap and socat, and that bubblewrap starts | Linux, WSL2 | [Sandbox setup](https://code.claude.com/docs/en/sandbox-setup.md). Ubuntu can block it even when installed |
| WSL2 | Windows | No sandbox on [native Windows](https://code.claude.com/docs/en/sandboxing.md) |
| Rust, clippy, rustfmt, cargo-nextest | Rust projects | `rust-toolchain.toml` and the default test command. Other stacks: the tools in their own commands |

The README's "You need" line omits the paid account, the version, git and the build tools. S49-T2 fixes it.

## Acceptance criteria

- AC-140: `doctor.sh` changes nothing, names each missing item with a reason and a fix command for macOS, Debian or Ubuntu, Fedora or WSL2, and exits 1 if a required item is missing. On an unknown system it says so and does not guess a command.
- AC-141: `install.sh --answers <file>` reads the six answers as plain text, never runs them, and asks nothing. A missing, repeated or unknown answer stops it before any file is written.
- AC-142: When the installer cannot write to a path it needs, such as inside a sandbox, it stops before writing anything and prints the command to run in a terminal.
- AC-143: `/armature:setup` starts only when the user types it. It runs `doctor` first and stops on a missing item, shows the answers and target folder, and installs only after a yes. On native Windows it changes nothing and explains WSL2.
- AC-144: The plugin adds no hooks, agents, MCP servers or `bin/` folder, and holds no second copy of the installer or template in git. An install through it gives the same files as `install.sh`.
- AC-145: In a project that already has Armature, setup shows a dry run, then upgrades only after a yes and Claude Code's own approval prompt. Without both, it changes nothing and prints the terminal command. No deny, ask or sandbox rule is loosened.
- AC-146: The release zip is built from a tag, contains no links, installs with no network access, and has a published SHA-256. Building the same tag twice gives the same hash.
- AC-147: The README lists every item in the table above, and a person who has not used Armature completes each route from the README alone.
- AC-148: `install.sh --upgrade --dry-run` lists what would be replaced, added, kept and removed, and changes no file. `--upgrade` inside Claude Code still refuses without `--approved-in-chat`.
- AC-149: The README's download line names one version and its SHA-256. A changed, cut-off or missing download runs nothing and leaves the project unchanged. It works with the tools that come with macOS, Ubuntu and WSL2, or says what is missing.
- AC-158: `LICENSE`, the README and the plugin manifest state the licence chosen in D-S49-3, and the `security-audit` skill keeps its MIT licence.

## Slices and tasks

Order: S47, S48, S49. S49-T4 lands before anything is published. Tests join `tests/run-all.sh`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S47-T1 | Answers file and write check | S47 Installer can be driven safely | AC-141, AC-142 | `install.sh`, `tests/install_test.sh`, `docs/installer.md` | 220 | any answer text reaches `CLAUDE.md` unchanged apart from control characters; a refused run changes no file |
| S47-T3 | Upgrade dry run and chat approval | S47 Installer can be driven safely | AC-148 | `install.sh`, `tests/install_test.sh`, `docs/installer.md` | 140 | for generated projects, a dry run changes no file and lists exactly what the upgrade then does |
| S47-T2 | Computer check | S47 Installer can be driven safely | AC-140 | `scripts/doctor.sh`, `tests/doctor_test.sh`, `tests/run-all.sh`, `install.sh` (calls it in place of its own sandbox check) | 260 | for any set of missing tools, exactly those are named |
| S48-T1 | Setup plugin | S48 Setup plugin | AC-143, AC-144, AC-145 | `.claude-plugin/marketplace.json`, `plugins/armature/` (manifest, two skills, links to the installer, template and check), `tests/setup_plugin_test.sh` | 220 | n/a: compares two installs file by file |
| S48-T2 | Real session check **[owner runs macOS and WSL2]** | S48 Setup plugin | AC-143, AC-145 | `docs/spikes/s48-setup-plugin.md`. Install and upgrade in each permission mode. Stop if any fails | 60 | n/a: research note |
| S49-T1 | Release zip **[owner approves the workflow and publishes]** | S49 Publish | AC-146 | `scripts/build-release.sh`, `.github/workflows/release.yml`, `tests/release_test.sh` | 160 | n/a: fixed inputs, example tests |
| S49-T3 | Download line | S49 Publish | AC-149 | `README.md`, `scripts/build-release.sh` (prints the line), `tests/release_test.sh` | 100 | any changed byte in the zip stops the install |
| S49-T4 | New licence **[owner supplies the text]** | S49 Publish | AC-158 | `LICENSE`, `README.md`, plugin manifest, `tests/setup_plugin_test.sh` | 60 | n/a: documents |
| S49-T2 | README and first-time user test | S49 Publish | AC-147 | `README.md`, `docs/installer.md` | 60 | n/a: documents |

The new marketplace needs its own name (`bc-guides`), because `plugins/` already holds one called `armature`. GitHub installs need the file at the repo root. Tested: adding this repo as it stands fails for that reason.

## Security rows to add

| Boundary | Threat | Mitigation | Proof |
|---|---|---|---|
| Publisher to user | Tampering: a changed download | Pinned tag, SHA-256, [immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases), which the owner turns on in GitHub settings. None protects against a stolen publisher account | S49-T1 |
| Chat answers to the shell | Tampering: an answer run as a command | Answers go in a file and are read as text | S47-T1 property test |
| Setup skill to the project | Elevation of privilege: install without consent | User-typed only, shows target and answers | S48-T1 |
| Claude to `.claude/` during an upgrade | Elevation of privilege: safety rules changed without the user knowing | Dry run, a yes, and an approval prompt for that one command. No standing permission. Backup and commit. Residual risk: approving without reading | S47-T3, S48-T2 |
| Plugin to the computer | Elevation of privilege: code outside the sandbox | No hooks, servers or `bin/`. Updates are [off by default](https://code.claude.com/docs/en/plugins/host-marketplace.md#keep-users-up-to-date) for our marketplace | S48-T1 |

**No `curl | sh`, anywhere.** The download line saves the file, checks the hash and only then runs it. The hash sits in the README on the same GitHub account as the zip, so it catches a damaged or swapped file, not a stolen account.

**Outside the sandbox:** installs and upgrades run with the user's own access, as in a terminal today. Armature's hooks also run [outside the sandbox](https://code.claude.com/docs/en/sandboxing.md) once installed.

## Cost and risk

- Money: no new service or dependency. Agent tokens: unknown.
- Main risk: real behaviour on macOS and WSL2. S48-T2 tests it before anything is published.

## Not verified

- macOS, WSL2, native Windows, the desktop app and VS Code. All tests ran on Linux.
- The approval prompt for an upgrade inside Claude Code.
- Installing from GitHub or from a zip. The prototype used a local folder. It copied the linked installer and template, and that copy installed 88 files, but the docs can be read as saying links are skipped for local installs. That is why the zip has none.
- Whether setup behaves the same in every permission mode.
- The fix commands for each system, which S47-T2 must check.

## On approval

1. Add the criteria, tasks and security rows to the plan files, and run `plan-approval`.
2. Run `build-slice` for S47, then S48 and S49.
