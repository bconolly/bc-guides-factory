# Capabilities

Optional add-ons to the factory. The factory's own `install.sh` never installs, mentions or upgrades them. A project uses one only if the owner chooses to.

| Capability | Scope | What it is |
|---|---|---|
| `rag` | local | Snippet library and the `snippets` MCP server (`rag/README.md`) |
| `autonomous` | none (run per use) | Runner for one unattended build-slice run (`autonomous/README.md`) |
| `benchmark` | none (run per use) | Replay of the factory's eval tasks, with no `run` command: call `replay.sh`. Needs `autonomous` (`benchmark/README.md`) |
| `active-security` | project | Sandboxed fuzzing, Schemathesis, Nuclei and ZAP baseline within an owner-approved scope (`active-security/README.md`) |
| `sre` | none (run per use) | Report on a project's harness records (`sre/README.md`) |

## The shared command

```bash
capabilities/cap.sh setup     [--project DIR]               # guided setup: pick from a numbered menu
capabilities/cap.sh list      [--project DIR]               # what exists, and what the project has recorded
capabilities/cap.sh install   NAME [--project DIR] [-- ARGS] # runs the capability's own installer, then records it
capabilities/cap.sh status    NAME [--project DIR]
capabilities/cap.sh uninstall NAME [--project DIR] [-- ARGS]
capabilities/cap.sh run       NAME [--project DIR] [-- ARGS] # runs the capability's run command, for example autonomous
capabilities/cap.sh doctor    [--project DIR]                # checks every recorded capability, e.g. after an upgrade
capabilities/cap.sh validate                                 # checks every manifest (run by the factory's tests)
```

`--project` defaults to the current folder. Arguments after `--` go to the capability's own installer, uninstaller or run command unchanged, for example `cap.sh install rag --project ../app -- --no-start` or `cap.sh run autonomous -- --project ../app --slice S1 --max-budget-usd 2`. Each capability's own scripts still work directly, so `cap.sh` is a wrapper, not a replacement. Needs `bash` and `jq`.

Exit codes: 0 ok, 1 a check or the capability's command failed, 2 refused (bad arguments, unknown capability, missing requirement, symbolic link or malformed record). So `install` exits 1 for any non-zero exit of the capability's installer, 2 included. `run` is the exception once it starts the run command: it exits with that command's own code, so read the capability's README for what each code means.

`run` works for any capability whose manifest has a `run` command, whatever its scope. Before it starts, it checks the capability's `requires`, and the `requires` of every capability named in `depends`, and refuses (exit 2) if a command is missing.

## Guided setup

`cap.sh setup --project ../app` lists each capability that can be installed, numbered, with whether the project already has it. Type one or more numbers (for example `1 2`), or `q` to quit. For your picks it then:

1. Checks what each one needs, names anything missing and offers to continue with the rest.
2. Asks that capability's own questions. Press Enter to take the default shown in brackets, or to skip a question marked `Enter to skip`.
3. Shows a summary. Nothing is installed until you answer `y`.

`rag` asks for the git repo its daily auto-update reads (optional) and whether to start the database and ingest now. `active-security` asks nothing: you fill in `docs/plan/scope.toml` yourself, because that file is your authorisation to scan.

One capability failing does not stop the others. The exit code is 1 when anything you picked was not installed.

## What a project records

- `.armature/capabilities.json`: capabilities with `project` scope, the ones that put files into the repo, such as a CI workflow. Commit it, so collaborators and `doctor` know the project relies on them.
- `.armature/capabilities.local.json`: capabilities with `local` scope, set up per machine (for example `rag`, which registers its MCP server in Claude Code's local scope). `cap.sh` adds it to `.git/info/exclude` if git does not already ignore it.

Each record holds the capability's name, version and install date. `install` writes the record only after the capability's own installer succeeds, and `uninstall` removes the entry only after its uninstaller succeeds. An installer that keeps a file the owner changed exits 1, so the record is left as it was.

While an install runs, `cap.sh` leaves an empty `.armature/<name>.incomplete`. A completed install removes it, and so does `uninstall`. It stays when the installer fails, refuses or is stopped, or when the record cannot be written, whatever version is recorded and even with no record, and `doctor` warns about it. A `local` capability's marker is kept out of git like its record. Only `cap.sh install` leaves the marker: a capability's own script run directly is not tracked by `doctor`.

`cap.sh install`, `uninstall` and `setup` stop before anything runs, and name the permission to give, when `.armature` cannot be opened (read, write and search), or when it does not exist and the project folder cannot be written. An unreadable record of that capability's scope is also a reason to stop, and `setup` needs both records readable. `doctor` warns that an unfinished install cannot be ruled out when it cannot read or search `.armature`.

`active-security` also writes `.armature/active-security.sha256`, the hashes that tell an edited file from an old one.

## After a factory upgrade

`install.sh --upgrade` stays capability-free. Upgrades replace only `.claude/`, `.github/scripts/` and `.github/workflows/ci.yml`, and a capability never writes into those, so an upgrade cannot break one. Run `cap.sh doctor` afterwards. It fails if something is wrong, and only warns if a version is out of date:

- **Fails** when a recorded capability no longer exists in this factory, its manifest is invalid, a required command is missing, a file it should have written is gone, or its status command fails.
- **Warns** when the factory has a newer version than the one recorded. To update, run `cap.sh install NAME` again.
- **Warns** when the last install of a capability did not complete, for example because it kept a file you changed.
- **Warns** when a project agent lists an `mcp__` tool that no capability manifest declares.

## The manifest: `capabilities/<name>/capability.json`

`capabilities/rag/capability.json` is a complete example. The fields:

- `schema` is `1`. `description` is one line. `docs` names the capability's README.
- `name` equals the folder name: lower case letters, digits and hyphens. `version` is `MAJOR.MINOR.PATCH`.
- `scope`:
  - `project`: writes files into the repo, recorded in the committed file.
  - `local`: per-machine set-up, recorded in the local file.
  - `none`: run per use, nothing installed or recorded.
  - `project` and `local` must have `install` and `uninstall` commands; `none` must not.
- `commands` are argument lists, never shell strings. The keys `cap.sh` runs are `install`, `uninstall`, `status` and `run`. Two more are optional, for guided setup: `check` prints one `missing: ...` line per problem a `PATH` lookup cannot find and exits 1, and `current` prints a JSON object of the current answers, used as defaults, with `true` in place of a secret. It must exit 0 and print exactly one object (`{}` when there is nothing yet), or setup stops with nothing installed. The first entry is a script inside the capability folder, run with `bash`. A whole argument `{project}` becomes the project's absolute path. Nothing is passed through `eval` or a shell.
- `requires` is a list of command names that must be on `PATH`. `depends` names other capabilities, and `run` refuses when one of them is missing a required command.
- `provides.reviewer_tools` lists the exact, **read-only** MCP tool names a read-only agent (`commissar`, `inquisitor`) may list in `tools:`. They must have the form `mcp__<server>__<tool>`, on a server in `mcp_servers`. A server from a Claude Code plugin is named as its tools show it: `plugin_<plugin>_<server>`, so `rag` declares `plugin_armature-rag_snippets`. Wildcards are refused, so a write tool added to the server later never reaches a reviewer silently. The factory's tests allow a reviewer only the base four tools plus the tools that some manifest declares.
- A `status` command exits 0 when the capability is healthy and non-zero when it is not. `doctor` reports a non-zero exit as a failure.
- `provides.project_files` lists paths, relative to the project, that the installer writes. `doctor` checks that they exist.
- `setup` is optional and holds what guided setup shows: `notes`, a list of lines, and `questions`, a list. Both are optional. `validate` rejects any other field. Each question has:
  - `id`: lower case letters, digits and `_`, starting with a letter. Ids differ.
  - `type`: `usd`, `dir`, `yesno` or `secret`. At most one question is a `secret`.
  - `ask`: the prompt, one line.
  - `flag`: the installer argument the answer becomes, in `--name` form. Flags differ, and `--project`, `--add`, `--set`, `--secret-stdin`, `--yes` and `--wipe` are reserved. Required, except on a `secret`, which has none because it goes to the installer on standard input.
  - `default`: optional text that suits the type (an amount such as `12.50`, `yes` or `no`, or a folder). A `secret` has none.
  - `when`: `yes` or `no`, required on `yesno` and not allowed elsewhere. The flag is passed when the answer equals it.
  - `optional`: `true` or `false`, only on `dir`. An optional question with no default is skipped by an empty line, and needs no flag without a terminal. A skipped question passes no flag.

`cap.sh setup` can also be answered by flags: `--add NAME` (repeatable) picks a capability, `--set NAME.ID=VALUE` (repeatable) answers a question, `--secret-stdin NAME.ID` reads the secret as one line from standard input, and `--yes` skips the confirmations. A secret is never a flag value. A value by flag passes the same check as a typed one. Without a terminal nothing is asked: a question with no flag takes its default, a secret already set is kept, and setup is refused, naming the flag, when anything else is missing.

A new capability needs a folder, a manifest, tests in `tests/`, a line in `.github/workflows/test.yml` and a README. `cap.sh validate` must pass.

## Plugins

`plugins/` is a Claude Code plugin marketplace named `armature`. A plugin holds the agent-facing parts of a capability (skills), and the capability holds what goes into the project and CI. The first is `armature-active-security`. Add the marketplace with `claude plugin marketplace add /path/to/bc-guides-factory/plugins`.

## Shared sandbox

`_lib/sandbox.sh` is the factory's one sandbox wrapper, on sandbox-runtime (`srt`). `net` mode allows only a scope's hosts, `offline` mode allows none; `--write`, `--protect` and `--hide` add writable, write-protected and unreadable paths. There is only one copy in the factory: `active-security`'s installer copies it into the project, because CI runs it there, and a test fails if the two differ. `benchmark` grades through it in offline mode. `autonomous` uses Claude Code's own sandbox settings (`settings.unattended.json`) instead, because the sandbox has to cover Claude Code's Bash tool, not one command.
