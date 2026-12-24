---
name: easy-install-proposal
description: Proposed slices S47 to S49, a small plugin that checks a computer and then runs the existing installer from inside Claude Code.
status: awaiting owner decision, no code until approved
date: 24/12/2026
---
# Proposal: easy install for Armature

To decide, read down to "Decisions for the owner". The rest is the evidence and the build detail.

## Intent

What I intend to do is let someone who is not very technical add Armature to a project by typing a few lines in Claude Code and answering questions in chat, with every safety feature still in place.

- Today: copy this repo beside the project, run `install.sh` in a terminal, answer prompts, and already have the tools.
- Out of scope: the optional capabilities, and any marketplace run by someone else.

## Recommendation

**Option B: a small `armature` plugin with a `setup` skill that checks the computer, then runs the existing `install.sh`.** Leave the download command (C) until buyers ask for it.

The user types this in Claude Code (the source depends on D-S49-1; [one-line install](https://code.claude.com/docs/en/plugins/install.md#add-a-marketplace-and-install-in-one-command) needs 2.1.275):

    /plugin install armature --marketplace <where Armature is published>
    /armature:setup

Then they fix anything the check reports, answer six questions, approve the install and open a new session.

**Why B.** The files still land in the project, so the gate, deny rules, sandbox and CI work as now, for teammates and cloud sessions too. There is still one installer.

**What is weak about B:**
- The hardest steps remain: a paid Claude account, and WSL2 on Windows.
- Upgrades still need one command in a terminal. The skill can only print it.
- Claude's reading of a skill can vary, so every check must live in a script.

## Options

| | A. Pure plugin | B. Setup plugin | C. One-command download | D. B and C |
|---|---|---|---|---|
| User steps | 1 line | 2 lines, 6 answers | 1 terminal command, 6 answers | Either |
| Plan gate | Yes, as a plugin hook | Yes | Yes | Yes |
| Deny rules, sandbox, CI, `CLAUDE.md` | **No** | Yes | Yes | Yes |
| Teammates and cloud | Each installs it | In the repo | In the repo | In the repo |
| Upgrades | Easiest | Update plugin, one terminal command | Run it again | Both |
| Mac, Linux, WSL2 | Yes | Yes | Yes | Yes |
| Native Windows | No sandbox | Stops, explains WSL2 | Needs S31 | As B and C |
| Effort | Large: rename and retest | About 960 lines | Unknown, needs S49-T1 too | Most |
| Main risk | Looks safe, is not | Installing inside a session | Teaches people to paste download commands | Two routes to support |

## Licence: for the owner to decide

Facts:
- This repo is public, with no forks on 24/12/2026. Past clones are unknown.
- `LICENSE` covers people who bought the template and bars them from sharing or uploading it.
- A private repo on a personal GitHub account [cannot give read-only access](https://docs.github.com/en/account-and-profile/reference/permission-levels-for-a-personal-account-repository): every buyer could change it.
- Claude Code can add a marketplace from a [local folder](https://code.claude.com/docs/en/plugins/install.md#add-a-marketplace), with no GitHub account.

| Route | For | Against |
|---|---|---|
| 1. Buyers download a zip and add the folder | Fits the licence as written. No GitHub account | Unzip step. New versions mean a new download |
| 2. Private repo in a GitHub organisation, read-only for buyers | Easy updates | Each buyer needs GitHub access and [saved git credentials](https://code.claude.com/docs/en/plugins/host-marketplace.md#grant-access-to-a-private-marketplace) |
| 3. Public marketplace and a changed licence | Fewest steps | Anyone can use it free. Hard to reverse |

This is not legal advice. Ask a lawyer before changing the licence.

## Decisions for the owner

| Id | Question | Recommended | Alternative |
|---|---|---|---|
| D-S47-1 | Which option? | B now, C only if buyers ask | D, both now |
| D-S49-1 | How do people get it? | Route 1, the zip, if Armature stays a paid product | Route 3 if you want it free, or route 2 |
| D-S49-2 | Does this repo stay public? | Make it private if you choose route 1 or 2, because the public copy undercuts both. You do this in GitHub settings | Leave it public and accept that |
| D-S47-2 | Do upgrades stay in the user's own terminal? | Yes, the skill prints the command | Allow them in Claude Code, which weakens the `.claude/` protection |
| D-S47-3 | When does it start? | After S31, S32-T1 and #169, which all change the installer | Start now and merge by hand |

## Work in progress it depends on

- **First: S31** (one installer, or every change here is written twice), **S32-T1** (its gate and `jq` warnings are reused by `doctor`) and **#169** (changes `install.sh`).
- **#197 and #200** change `README.md`, so S49-T2 follows them.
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
- **Upgrades stay outside.** The deny rules and sandbox exist to stop Claude changing `.claude/`.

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
- AC-145: In a project that already has Armature, setup changes nothing and prints the upgrade command.
- AC-146: The release zip is built from a tag, contains no links, installs with no network access, and has a published SHA-256. Building the same tag twice gives the same hash.
- AC-147: The README lists every item in the table above, and a person who has not used Armature completes the install from the README alone.

## Slices and tasks

Order: S47, S48, S49. Tests join `tests/run-all.sh`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S47-T1 | Answers file and write check | S47 Installer can be driven safely | AC-141, AC-142 | `install.sh`, `tests/install_test.sh`, `docs/installer.md` | 220 | any answer text reaches `CLAUDE.md` unchanged apart from control characters; a refused run changes no file |
| S47-T2 | Computer check | S47 Installer can be driven safely | AC-140 | `scripts/doctor.sh`, `tests/doctor_test.sh`, `tests/run-all.sh`, `install.sh` (calls it in place of its own sandbox check) | 260 | for any set of missing tools, exactly those are named |
| S48-T1 | Setup plugin | S48 Setup plugin | AC-143, AC-144, AC-145 | `.claude-plugin/marketplace.json`, `plugins/armature/` (manifest, two skills, links to the installer, template and check), `tests/setup_plugin_test.sh` | 220 | n/a: compares two installs file by file |
| S48-T2 | Real session check **[owner runs macOS and WSL2]** | S48 Setup plugin | AC-143, AC-145 | `docs/spikes/s48-setup-plugin.md`. Stop if either fails | 40 | n/a: research note |
| S49-T1 | Release zip **[owner approves the workflow and publishes]** | S49 Publish | AC-146 | `scripts/build-release.sh`, `.github/workflows/release.yml`, `tests/release_test.sh` | 160 | n/a: fixed inputs, example tests |
| S49-T2 | README and first-time user test | S49 Publish | AC-147 | `README.md`, `docs/installer.md` | 60 | n/a: documents |

The new marketplace needs its own name (`bc-guides`), because `plugins/` already holds one called `armature`. GitHub installs need the file at the repo root. Tested: adding this repo as it stands fails for that reason.

## Security rows to add

| Boundary | Threat | Mitigation | Proof |
|---|---|---|---|
| Publisher to user | Tampering: a changed download | Pinned tag, SHA-256 published somewhere other than beside the zip, [immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) if on GitHub. None protects against a stolen publisher account | S49-T1 |
| Chat answers to the shell | Tampering: an answer run as a command | Answers go in a file and are read as text | S47-T1 property test |
| Setup skill to the project | Elevation of privilege: install without consent | User-typed only, shows target and answers, never asks to turn the sandbox off | S48-T1 |
| Plugin to the computer | Elevation of privilege: code outside the sandbox | No hooks, servers or `bin/`. Updates are [off by default](https://code.claude.com/docs/en/plugins/host-marketplace.md#keep-users-up-to-date) for our marketplace | S48-T1 |

**No `curl | sh`, anywhere.** If C is built later, it downloads a pinned version, checks the hash, then runs it as a separate step.

**Outside the sandbox:** a first install runs with the user's own access, as in a terminal today. Armature's hooks also run [outside the sandbox](https://code.claude.com/docs/en/sandboxing.md) once installed.

## Cost and risk

- Money: no new service or dependency. Agent tokens: unknown.
- Main risk: real behaviour on macOS and WSL2. S48-T2 tests it before anything is published.

## Not verified

- macOS, WSL2, native Windows, the desktop app and VS Code. All tests ran on Linux.
- Installing from GitHub or from a zip. The prototype used a local folder. It copied the linked installer and template, and that copy installed 88 files, but the docs can be read as saying links are skipped for local installs. That is why the zip has none.
- Whether the shop that sells Armature can deliver a zip and update notices.
- Whether setup behaves the same in every permission mode.
- The fix commands for each system, which S47-T2 must check.

## On approval

1. Record the answers here.
2. Add the criteria, tasks and security rows to the plan files, and run `plan-approval`.
3. Run `build-slice` for S47, then S48 and S49.
