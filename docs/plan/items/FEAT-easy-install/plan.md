# Plan

## Intent

Item `FEAT-easy-install`.

Let someone who is not very technical add Armature to a project, through a setup plugin in Claude Code, with every safety feature still in place (S47 to S49). The owner chose on 24/12/2026: free on a public marketplace, and a free-to-use licence with no resale. On 27/12/2026 the owner cut the one-command download and upgrading inside Claude Code. Details: `docs/plan/easy-install-proposal.md`.

## UX and acceptance criteria

- AC-158: `LICENSE`, the README and the plugin manifest state the licence chosen in D-S49-3, and the `security-audit` skill keeps its MIT licence.
- AC-140: `doctor.sh` changes nothing, names each missing item with a reason and a fix command for macOS, Debian or Ubuntu, Fedora or WSL2, and exits 1 if a required item is missing. On an unknown system it says so and does not guess a command.
- AC-141: `install.sh --answers <file>` reads the six answers as plain text, never runs them, and asks nothing. A missing, repeated or unknown answer stops it before any file is written.
- AC-142: When the installer cannot write to a path it needs, such as inside a sandbox, it stops before writing anything and prints the command to run in a terminal.
- AC-143: `/armature:setup` starts only when the user types it. It runs `doctor` first and stops on a missing item, shows the answers and target folder, and installs only after a yes. On native Windows it changes nothing and explains WSL2.
- AC-144: The plugin adds no hooks, agents, MCP servers or `bin/` folder, and holds no second copy of the installer or template in git. An install through it gives the same files as `install.sh`.
- AC-145: In a project that already has Armature, setup shows the upgrade's dry run, changes nothing and prints the command to run in a terminal. No deny, ask or sandbox rule is loosened.
- AC-147: The README lists every item in the computer check table of `docs/plan/easy-install-proposal.md`, and a person who has not used Armature completes the install from the README alone.
- AC-148: `install.sh --upgrade --dry-run` lists what would be replaced, added, kept and removed, and changes no file. `--upgrade` inside Claude Code still refuses without `--approved-in-chat`.

## Architecture

S47 to S49: `architecture.md` in this folder. A setup plugin delivers the one `install.sh`. One script checks the computer.

## Security

S47 to S49: six rows in `security.md` in this folder, two mitigated by S47 and four open (planned). No new secret or dependency.

## Cost

- S47 to S49: no new paid service. A lawyer's check of the licence: unknown. Agent tokens: unknown.

## CI and deployment

S47 to S49: the new tests join `tests/run-all.sh`. No new workflow. Merging the plugin's marketplace file to `main` publishes it, so that merge needs the owner's yes.

## Slices and tasks

S47 is done. S48 and S49 start after S31 and S32-T1. Order: S48-T1, S48-T2, S49-T4, S49-T2. S48-T1 merges to `main` only together with S49-T4, because the repo is public and that merge publishes the plugin. Tests join `tests/run-all.sh`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S47-T1 | Answers file and write check | S47 Installer can be driven safely | AC-141, AC-142 | `install.sh`, `tests/install_test.sh`, `docs/installer.md` | 220 | any answer text reaches `CLAUDE.md` unchanged apart from control characters; a refused run changes no file |
| S47-T3 | Upgrade dry run and chat approval | S47 Installer can be driven safely | AC-148 | `install.sh`, `tests/install_test.sh`, `docs/installer.md` | 140 | for generated projects, a dry run changes no file and lists exactly what the upgrade then does |
| S47-T2 | Computer check | S47 Installer can be driven safely | AC-140 | `scripts/doctor.sh`, `tests/doctor_test.sh`, `tests/run-all.sh`, `install.sh` (calls it in place of its own sandbox check) | 260 | for any set of missing tools, exactly those are named |
| S48-T1 | Setup plugin | S48 Setup plugin | AC-143, AC-144, AC-145 | `.claude-plugin/marketplace.json`, `plugins/armature/`, `tests/setup_plugin_test.sh`, `tests/run-all.sh` | 220 | n/a: compares two installs file by file |
| S48-T2 | Real session check **[owner runs macOS and WSL2]** | S48 Setup plugin | AC-143, AC-145 | `docs/spikes/s48-setup-plugin.md` | 60 | n/a: research note |
| S49-T4 | New licence **[owner supplies the text]** | S49 Publish | AC-158 | `LICENSE`, `README.md`, `plugins/armature/.claude-plugin/plugin.json`, `tests/setup_plugin_test.sh` | 60 | n/a: documents |
| S49-T2 | README and first-time user test | S49 Publish | AC-147 | `README.md`, `docs/installer.md` | 60 | n/a: documents |

S48-T1's plugin folder holds the manifest, two skills, and links to the installer, the project files it copies and the computer check. S48-T2 installs in each permission mode, and checks that setup on a project with Armature changes nothing. It stops if any fails.

The new marketplace needs its own name (`bc-guides`), because `plugins/` already holds one called `armature`. GitHub installs need the file at the repo root. Tested: adding this repo as it stands fails for that reason.

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: owner answered the option, distribution, upgrade, start and licence questions on 24/12/2026; `intent.md`
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: `security.md`: none
- [x] Authorisation and roles answered: `security.md`: the owner publishes, the person installing approves each install and runs any upgrade in their own terminal
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: `security.md`: six rows, two mitigated and four open (planned)
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by message "Yes", 27/12/2026 (S48 and S49 without the one-command download and without upgrading inside Claude Code). Earlier: by card "Approve on those terms (Recommended)", 25/12/2026 (the plan as its own item: AC-139 renumbered to AC-158, the wait on #169 dropped, S47 can start before S31 and S32-T1). Earlier: by card "Approve the plan (Recommended)", 24/12/2026 (S47 to S49)
