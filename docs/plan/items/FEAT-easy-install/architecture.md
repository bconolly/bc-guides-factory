# Architecture

Item `FEAT-easy-install`. Read with `docs/plan/architecture.md`.

- **One installer.** Both routes run `install.sh`. The plugin and the zip only deliver it.
- **Checks live in scripts.** `scripts/doctor.sh` holds the only list of what a computer needs, and `install.sh` calls it. The skills hold no rules of their own.
- **Answers are data.** They reach `install.sh` through a file read as plain text, never as part of a command.
- **Check, then write.** The installer finds out whether it can write to every path before it writes to any.
- **Plugin.** `.claude-plugin/marketplace.json` at the repo root lists a plugin named `armature` in a marketplace named `bc-guides`. The plugin links to the installer, template and check, so git holds one copy. It adds no hooks, agents, servers or `bin/`.
- **Upgrades in Claude Code.** A dry run, a yes, then Claude Code's prompt for one command outside the sandbox. With no prompt, the user gets the terminal command.
- **Release zip.** Built from a tag, with no links. The README's download line carries the version and its SHA-256.
