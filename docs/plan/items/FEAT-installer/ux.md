# UX and acceptance criteria

Item `FEAT-installer`. Criteria copied word for word from `docs/plan/archive/root-20261225/plan.md`.

S31 replaces the PowerShell installer behind AC-30 and AC-85. Both still hold for the small script that takes its place.

- AC-101: `install.ps1` runs `install.sh` in WSL2 with the same target and options, passes back its exit code, and handles spaces, quotes, `$` and `;` in a path as plain text. With no usable WSL2 it changes nothing and says how to install it.
- AC-102: When the project's `.claude/settings.json` does not run `plan-gate.sh`, install and upgrade end with "PLAN GATE NOT ACTIVE", say what is missing, and save the template copy beside it. The owner's file is not changed.
- AC-103: The installer says the sandbox is on only when the project's settings turn it on. It warns when `jq` is missing. `--help` prints the usage and exits 0.
- AC-104: Every stack gets `.github/workflows/security.yml` with the hidden Unicode, gitleaks, new-dependency and Semgrep steps and the commit-size job, unchanged. `ci.yml` keeps only the Rust and web jobs. An upgrade adds the file, and says so when a kept, edited `ci.yml` still has its own copies.
- AC-105: The settings deny Claude's file tools reading the common credential locations in the home folder, such as `~/.ssh` and `~/.aws`. No existing deny is removed.
