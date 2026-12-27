# Architecture

Item `FEAT-easy-install`. Read with `docs/plan/architecture.md`.

- **One installer.** The plugin runs `install.sh` and only delivers it.
- **Checks live in scripts.** `scripts/doctor.sh` holds the only list of what a computer needs, and `install.sh` calls it. The skills hold no rules of their own.
- **Answers are data.** They reach `install.sh` through a file read as plain text, never as part of a command.
- **Check, then write.** The installer finds out whether it can write to every path before it writes to any.
- **Plugin.** `.claude-plugin/marketplace.json` at the repo root lists a plugin named `armature` in a marketplace named `bc-guides`. The plugin links to the installer, template and check, so git holds one copy. It adds no hooks, agents, servers or `bin/`.
- **Upgrades run in a terminal.** In a project that has Armature, setup shows the dry run and prints the terminal command. It never runs the upgrade.
- **Merging publishes.** This repo is public, so the plugin can be installed as soon as its marketplace file is on `main`. S48-T1 therefore merges only together with S49-T4, the new licence.
