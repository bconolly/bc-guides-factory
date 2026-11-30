# Installer details

Moved from the README. See the README for the short version.

The installer looks at the folder (stack, git, CI, `web/`, `wrangler.toml`), copies `template/` in without overwriting anything, and asks for the project name, purpose, stack, test and lint commands and deploy target. It records the answers in a `## Project` section of `CLAUDE.md`. If `CLAUDE.md` already exists it is kept, the template is saved as `CLAUDE.harness.md`, and the answers are printed for you to add by hand. If `CLAUDE.md` already has the installer's `## Project` section (the heading and its "The commands above override" line, outside code fences), the project counts as set up: the installer only copies missing files and does not ask again. To answer the questions again, run it with `--reconfigure` (`-Reconfigure` on Windows), which replaces only the lines the installer wrote there and keeps yours. A folder name that starts with `-` needs `--` before it in the bash installer.

For a non-Rust stack it skips `rust-toolchain.toml` and `ci.yml`. The "domain crate" rule in `CLAUDE.md` is written for the default Rust stack, so edit it if needed. Edit `ci.yml` too (remove the `web` job if there is no front end).

In a git repo the installer then asks "Commit these N new files now?" (Enter means yes). On yes it commits only the new files it wrote, in as many commits as it takes to fit the 400 line limit of the CI check (grouped as agents and `.github`, skills in two halves (folders starting with a to p, then the other skills), hooks and settings, then the rest, each split further by line count if it would go over; the count can grow as the template grows, and the last commit says "part N of N"), and never touches your other changes. It skips the commit if you have staged changes, if a file looks like it holds a secret, or if your `.gitignore` ignores a file (that file is left out). `--commit` (`-Commit` on Windows) skips the question and `--no-commit` (`-NoCommit`) skips the step. It never uses `--no-verify`, and git hooks run as normal. If a git hook or another tool refuses the commit, adds other files to it, or undoes it, the installer says so plainly (with git's reason), leaves the files in the folder and does not stage them. A hook that undoes the commit after the installer has finished cannot be detected. If you have `GIT_LITERAL_PATHSPECS` set in your own environment the commit step fails safely (the installer reports it could not commit). A path that git already tracks is left out of the commit, and the installer skips any template file whose parent folder is a symbolic link. Environments with their own commit governance, such as a hook that requires a recorded review for some paths, may undo the installer's commit. In that case follow that process for those paths, for example a reviewed pull request.

To do it by hand instead, copy the contents of `template/` into the project root, keeping the dotfolders. On macOS, Linux or WSL: `cp -R path/to/bc-guides-factory/template/. .`. On Windows: `Copy-Item -Recurse -Force path\to\bc-guides-factory\template\* .` in PowerShell (the `-Force` also copies the dotfiles, but it overwrites existing files, so use it on a fresh project).

## Upgrading (`--upgrade`, `-Upgrade` on Windows)

Run it in your own terminal, not inside Claude Code, with your changes committed or stashed. Open a new Claude Code session afterwards.

What it replaces: `.claude/`, `.github/scripts/` and `.github/workflows/ci.yml` (ci.yml only for a Rust project). Files new to the template are added. It never touches `docs/plan`, `docs/evals.md`, `deferred.md`, your `.gitignore` or any file of your own.

Backups: before it replaces a file it copies yours to `.harness-backup/<timestamp>/`. A file you edited (it differs from the recorded base) and that the template has since changed is kept, and the new version is saved in `.harness-backup/<timestamp>/incoming/`. The backup folder is ignored through `.git/info/exclude`, not committed, and is yours to delete.

The base: `.claude/harness-base/` holds a copy of the template `CLAUDE.md` and a manifest of file hashes, as of the last install or upgrade. `CLAUDE.md` is merged line by line against it. Template lines you reworded or deleted stay as you have them, and none of your lines is removed. In a git repo the base must match the last commit, or be ignored by git. Otherwise the upgrade refuses, because a base nobody reviewed could have been planted.

No base (a project installed before upgrades existed): the first upgrade replaces files that differ from the new template, after backing them up, leaves `CLAUDE.md` alone and writes the new template as `CLAUDE.harness.md` (not committed) to compare by hand. It then records the base from the new template, so template lines you do not merge by hand will count as removed by you on the next upgrade.

In a git repo it refuses if a file it would change has uncommitted edits or you have staged changes, and it commits what it changed unless you pass `--no-commit` (`-NoCommit`). It also warns when your `.claude/settings.json` has deny rules the new template lacks, since a replaced file loses them.

The tests run in GitHub Actions on Ubuntu (bash) and Windows (PowerShell 7 and Windows PowerShell 5.1). Locally: `bash tests/install_test.sh` or `pwsh -File tests/install.tests.ps1`.
