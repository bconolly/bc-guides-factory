# active-security capability

Opt-in active security testing for a project: cargo-fuzz, Schemathesis, Nuclei, the ZAP baseline and, on demand, a promptfoo LLM red team and a gated AI pentest agent (Strix in a throwaway VM). Every scan runs inside a sandbox or VM, limited to targets the owner approved in `docs/plan/scope.toml`. Slices 3, 4 and 5 of `docs/active-security-design.md`.

```bash
capabilities/cap.sh install active-security --project ../app
capabilities/cap.sh status active-security --project ../app
capabilities/cap.sh uninstall active-security --project ../app
```

`install` copies the files under `project/` and `seed/` into the project:

| File | What it does |
|---|---|
| `.github/active-security/scope.py` | Checks `docs/plan/scope.toml` and prints it as JSON |
| `.github/active-security/sandbox.sh` | Runs a command in sandbox-runtime (`srt`), allowed only the scope's hosts (`net`) or nothing (`offline`) |
| `.github/active-security/run.sh` | Runs the tools and collects their results |
| `.github/active-security/setup-ci.sh` | Installs the sandbox and tools on Ubuntu CI. It holds every pinned version. The factory's own e2e job uses it too |
| `.github/active-security/findings.py` | Writes `active-findings.json` and `summary.md`, and decides what blocks |
| `.github/workflows/security-active.yml` | Fuzz smoke run, and DAST against a local build when the scope has `[ci]` |
| `.github/active-security/pentest/` | The pentest agent: `pentest.sh` (approval and run), `lima.sh` (VM driver), `guest/` (the network lockdown and allowlist proxy inside the VM) and `backends/strix/` (the Strix adapter). A backend is one folder: `adapter.env` (its report file), `install.sh` (run as root in the VM) and `run.sh` (reads `/opt/armature/config.json` and the key on standard input; the proxy, work folder and time limit are set for it) |
| `docs/plan/scope.toml` (from `seed/`) | An expired placeholder scope. Nothing runs until the owner fills it in |
| `docs/active-security.md` | How to use it |

`install` records a sha256 of each file it writes in `.armature/active-security.sha256`; commit that file. Run `install` again to upgrade: a file that still matches its recorded hash is replaced. For a path the record has no line for, a hash that `released.sha256` lists for that path counts instead. A record that cannot be used (empty, not a plain file of sha256 lines, not ending in a newline, or behind a link) keeps every differing file, and `uninstall` without `--force` then removes none. Installing over such a record marks as yours every file already there that this factory version ships, whether or not it matches the factory's, until `--force`. CRLF line endings are accepted. A file you have changed is kept (unless you pass `-- --force`), the exit is 1, `cap.sh` does not record the new version and `cap.sh doctor` warns until an install completes. `install` refuses, before writing anything, when something that is not a regular file is in the place of one of its files. An install that stops part way records the files it reached, so running it again upgrades the rest. A project installed at 0.1.0 or 0.2.0 has no hash record, so only `released.sha256` speaks for it: a file whose content is listed there is replaced and any other differing file is kept. A `seed/` file such as `docs/plan/scope.toml` is never replaced. `uninstall` removes only the files that are unchanged, and a `seed/` file only when it is still the placeholder and the record can be used. Each other file it keeps gets a line of zeros in the record, so no later install or uninstall replaces or removes it without `--force`, even one from a factory version that no longer ships that file. A kept `seed/` file is never replaced, and when it is all that was kept the record is removed. If a file must be kept and the record or `.armature` is not a plain file or folder, `uninstall` refuses and removes nothing.

That protection lasts only while `.armature/active-security.sha256` is there, so commit it. If it is lost, the marks of kept files are lost with it: a later run treats a file that matches the factory's file, or a hash `released.sha256` lists for that path, as an unedited one, so `install` can replace it and `uninstall` can remove it. A `seed/` file is still never replaced or removed. The other side of that: a `seed/` file that is already there when `install` finds no usable record is marked as yours, even when it is the untouched placeholder, so `uninstall` keeps it and `--force` does not release it. Delete it yourself if you do not want it. A kept file's protection ends if an install or uninstall runs while the file is gone.

Without `--force`, `install` and `uninstall` stop before changing anything, and name the permission to give, when `.armature` cannot be opened (read, write and search) or the record cannot be read. Before `.armature` exists, the project folder must be writable. `--force` does not need to read either one, and it replaces a record it cannot read, so every mark in that record is lost. It still stops before changing anything when it could not write the record. `cap.sh` needs `.armature` open in all three ways, with or without `--force`.

Damage that leaves every remaining line looking valid cannot be detected, for example a record cut off at a line end or a mistyped path: the marks it held are lost in the same way. When the record is damaged, the mark of a kept file that this factory version does not ship can also be lost, without any message naming the file. Check such files yourself before you install a factory version that ships them again.

`released.sha256` holds every content that each installed file (never a `seed/` file) had in any commit before 0.3.0, including development commits later merged, under the path it is installed to. It is frozen: from 0.3.0 `install` writes the project's own record, so later releases add nothing to it. The one exception is a change to these files made at a version before 0.3.0 and merged later: add its hash. `tests/active_security_test.sh` rebuilds the list from git history and compares, so it needs a full clone.

The Claude Code skills that drive it are a plugin in `plugins/armature-active-security/`. Install it with:

```bash
claude plugin marketplace add /path/to/bc-guides-factory/plugins
claude plugin install armature-active-security@armature
```

## Differences from the design doc

- The scope file is TOML (`scope.toml`), not YAML, because Python reads TOML with its standard library (`tomllib`).
- Scanner output goes into `active-findings.json` as candidates, not straight into `findings.json`. The security-audit schema requires a source trace and evidence with file and line, which black-box scanners do not produce. The triage skill adds them.
- The sandbox wrapper is installed into the project (`.github/active-security/sandbox.sh`), because CI runs it there. Its only source is the factory's `capabilities/_lib/sandbox.sh`, which `benchmark` also uses.
- bolero needs nothing from this capability: its tests run under `cargo test` in the existing CI. The `add-fuzz-target` skill covers both bolero and cargo-fuzz.

## Tested, and not tested

Tested on Linux in this repo's development container: the sandbox's network and file limits, Schemathesis and Nuclei through it against a local app, a cargo-fuzz crash in an offline sandbox, and `--ci` starting and stopping the app.

Slice 4: promptfoo 0.127.0 ran `redteam eval` inside the sandbox against the fixture app's chat endpoint, and its real results file is the parser's test fixture. `run.sh --tools promptfoo` was tested with a stub promptfoo, which checked the generated config, the limits and the environment flags.

Not tested: promptfoo's attack generation and grading against the Anthropic API (no Claude API key in the development container), the ZAP Docker run (no Docker daemon was available), the full Nuclei template set (only a custom template; the template download comes from GitHub), macOS, and WSL. The factory's own CI runs the end-to-end test on GitHub's Ubuntu runners.

Slice 5: tested with a fake VM driver (approval, key on standard input, lockdown before the agent, VM deleted on every exit) and, as root in network namespaces, the real nftables rules with the proxy (direct traffic dropped, unlisted hosts refused, private addresses rejected even when listed). Not tested: Lima, Strix, Docker in the VM and the Anthropic API, because none are available in the development container. Strix's flags, output files and exit codes come from reading its 1.8.0 source, not from a run.

Seen in testing: when a response had two `Server` headers, the sandbox proxy passed on only the first.
