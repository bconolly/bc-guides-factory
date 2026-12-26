# Plan

## Intent

Item `FEAT-easy-install`.

Let someone who is not very technical add Armature to a project, through a setup plugin in Claude Code or one verified download command, with every safety feature still in place (S47 to S49). The owner chose on 24/12/2026: both routes, free on a public marketplace, a free-to-use licence with no resale, and upgrades allowed inside Claude Code behind its approval prompt. Details: `docs/plan/easy-install-proposal.md`.

## UX and acceptance criteria

- AC-158: `LICENSE`, the README and the plugin manifest state the licence chosen in D-S49-3, and the `security-audit` skill keeps its MIT licence.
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

## Architecture

S47 to S49: `architecture.md` in this folder. A setup plugin and a release zip both deliver the one `install.sh`. One script checks the computer.

## Security

S47 to S49: five rows in `security.md` in this folder, all open (planned). No new secret or dependency.

## Cost

- S47 to S49: no new paid service. A lawyer's check of the licence: unknown. Agent tokens: unknown.

## CI and deployment

S47 to S49: the new tests join `tests/run-all.sh`. S49-T1 adds a release workflow, which needs the owner's approval. The owner publishes each release.

## Slices and tasks

S47 can start now. S48 and S49 start after S31 and S32-T1. Order: S47, S48, S49. S49-T4 lands before anything is published. Tests join `tests/run-all.sh`.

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
- [x] Authorisation and roles answered: `security.md`: the owner publishes, the person installing approves each install and upgrade
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: `security.md`: five rows, all open (planned)
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by card "Approve on those terms (Recommended)", 25/12/2026 (the plan as its own item: AC-139 renumbered to AC-158, the wait on #169 dropped, S47 can start before S31 and S32-T1). Earlier: by card "Approve the plan (Recommended)", 24/12/2026 (S47 to S49)
