# Bash sandbox

`.claude/settings.json` turns on Claude Code's own sandbox for the Bash tool. It defends against a prompt-injected agent writing outside the project or sending data to an unknown host. The design is in the factory's `docs/active-security-design.md` (layer L0).

| Setting | Value | Effect |
|---|---|---|
| `sandbox.enabled` | `true` | Bash commands run in an OS sandbox: Seatbelt on macOS, bubblewrap on Linux and WSL2. They can write only to the project folder and a temp folder, and reach the network only through Claude Code's proxy |
| `sandbox.failIfUnavailable` | `true` | Claude Code refuses to start where the sandbox cannot run, instead of quietly running Bash without it |
| `sandbox.network.allowedDomains` | crates.io, `index.crates.io`, `static.crates.io`, `static.rust-lang.org`, `registry.npmjs.org`, `github.com`, `codeload.github.com`, `release-assets.githubusercontent.com` | Rust toolchains and crates, npm packages, git over HTTPS and GitHub release downloads. Any other host asks you first (or is refused in `dontAsk` mode) |
| `permissions.ask`: `Bash(dangerouslyDisableSandbox:true)` | | When a command fails in the sandbox, Claude may retry it outside. That retry always asks you, in every permission mode |

## Before you start

- **macOS:** nothing to install.
- **Linux and WSL2:** install bubblewrap and socat: `sudo apt-get install bubblewrap socat` (or `dnf`). The installer warns if they are missing.
- **Windows:** run Claude Code inside a WSL2 distribution. On native Windows and WSL1 there is no sandbox, so Claude Code refuses to start in this project.
- **Unattended runs** (the factory's `autonomous` capability): the runner denies every domain, which overrides this allowlist, so those runs stay offline.
- **Claude Code on the web:** cloud sessions start anyway, because the container itself is the isolation. The network rules above are not enforced there; the environment's own network settings apply.

## Check it works

Ask Claude to run `bash .github/scripts/check-sandbox.sh`. It checks that writes outside the project are blocked, that the allowed hosts work, and that example.com is blocked. Decline if Claude Code asks to allow example.com.

## Known limits

- Hooks, MCP servers, the status line and other processes Claude Code starts itself run outside the sandbox, with your full access. So do the built-in file and web tools; permission rules govern those.
- Commands that do not work in the sandbox: `docker`, `watchman` (use `jest --no-watchman`), git or other tools over SSH, and CLIs that read logins from folders the sandbox hides (aws, gcloud, az). Each one prompts for an unsandboxed retry. If you run one often, add it to `sandbox.excludedCommands` in your own `.claude/settings.local.json`, knowing it then runs with full access.
- Tools that ignore the proxy variables cannot reach the network from the sandbox, and only TCP leaves it.
- Add hosts your project needs (for example `api.cloudflare.com` for wrangler) to `sandbox.network.allowedDomains`. The agent cannot edit `.claude/settings.json`; you do.
- Tested on Linux with sandbox-runtime, the engine Claude Code's sandbox is built on: cargo fetch, npm install, the Rust dist server, a GitHub release download and a GitHub clone all work through the allowlist, and an unlisted host is refused. Not yet tested on macOS or WSL2.

## Irreversible-command denies

`permissions.deny` holds `Bash(...)` rules for commands that cannot be taken back:

- discarding work: `git reset --hard`, `git restore`, `git stash drop` and `clear`, `git checkout` with `--`, `-f`, `--force` or `.`, `git switch` with `-f`, `--force` or `--discard-changes`, and `git clean` with `--force` or any short-flag group holding `f` (`-f`, `-dxf`, `-d -f`)
- deleting or moving branches by force: `git branch` with `-D`, `-df`, `-fd`, `-d -f` or `--force`
- merging: `git merge`, `gh pr merge`
- rewriting history or removing remote refs: `git push` with `--force`, `-f`, `-uf`, `-fu`, `--force-with-lease`, `--mirror`, `--delete`, `-d`, `--prune` or a `+` refspec
- publishing and deploying: `npm publish`, `cargo publish`, `gh release create`, `wrangler deploy` and `publish`
- deleting data: `wrangler d1 delete`, `wrangler kv namespace delete`, `wrangler r2 bucket delete`, `gh repo delete`

`git pull` can merge and no rule stops it. It is left open on purpose, because a deny would also block `git pull --ff-only`.

A plain `git push` stays allowed. The `git clean` rule matches an `f` anywhere after the first dash, not only in a flag, so it also blocks dry runs such as `git clean -n -f` or `git clean -n src/foo`.

These rules are text patterns on the command, where `*` stands for any text: some are plain prefix matches, others look for a flag later in the line. So they can be dodged. These spellings still get through:

- other short-flag groups: `git push -vf`, `git checkout -qf`
- something else before the flag or path: `git reset -q --hard`, `git clean src -f`, `git branch x -d -f`, `git checkout main -f`, `git checkout HEAD .`, `git switch main -f`
- other ways to discard or move: `git checkout <file>` and `git checkout ./` (both discard uncommitted work and match no deny), `git checkout <ref> -- <file>`, `git checkout -B`, `git switch -C`, `git branch -f`, `git branch -M`
- a shortened long option that git still accepts, such as `git push --forc`
- a colon refspec that deletes a branch: `git push origin :main`
- merging or deleting through `gh api`
- another way to call the program: a full path such as `/bin/rm`, `bash -c '...'`, `git -C . push`, `git -c key=value push`, or a runner such as `npx`
- any tool or command not listed above

The list is not complete: there is no end to the ways a command can be spelled. The rules stop the usual spelling, not a determined or injected agent. The sandbox above is the real fence: it limits where a command can write and which hosts it can reach, whatever the command is called. Keep your credentials for publishing and deploying out of the sandbox.
