# active-security capability

Opt-in active security testing for a project: cargo-fuzz, Schemathesis, Nuclei, the ZAP baseline and, on demand, a promptfoo LLM red team. Every scan runs inside a sandbox, limited to targets the owner approved in `docs/plan/scope.toml`. Slices 3 and 4 of `docs/active-security-design.md`.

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
| `docs/plan/scope.toml` (from `seed/`) | An expired placeholder scope. Nothing runs until the owner fills it in |
| `docs/active-security.md` | How to use it |

It never replaces a file you have changed (unless you pass `-- --force`), and never replaces a `seed/` file such as `docs/plan/scope.toml`. `uninstall` removes only the files that are unchanged.

The Claude Code skills that drive it are a plugin in `plugins/armature-active-security/`. Install it with:

```bash
claude plugin marketplace add /path/to/bc-guides-factory/plugins
claude plugin install armature-active-security@armature
```

## Differences from the design doc

- The scope file is TOML (`scope.toml`), not YAML, because Python reads TOML with its standard library (`tomllib`).
- Scanner output goes into `active-findings.json` as candidates, not straight into `findings.json`. The security-audit schema requires a source trace and evidence with file and line, which black-box scanners do not produce. The triage skill adds them.
- The sandbox wrapper lives in the project (`.github/active-security/sandbox.sh`), because CI runs it there. It is not yet shared with `autonomous` and `benchmark`.
- bolero needs nothing from this capability: its tests run under `cargo test` in the existing CI. The `add-fuzz-target` skill covers both bolero and cargo-fuzz.

## Tested, and not tested

Tested on Linux in this repo's development container: the sandbox's network and file limits, Schemathesis and Nuclei through it against a local app, a cargo-fuzz crash in an offline sandbox, and `--ci` starting and stopping the app.

Slice 4: promptfoo 0.127.0 ran `redteam eval` inside the sandbox against the fixture app's chat endpoint, and its real results file is the parser's test fixture. `run.sh --tools promptfoo` was tested with a stub promptfoo, which checked the generated config, the limits and the environment flags.

Not tested: promptfoo's attack generation and grading against the Anthropic API (no Claude API key in the development container), the ZAP Docker run (no Docker daemon was available), the full Nuclei template set (only a custom template; the template download comes from GitHub), macOS, and WSL. The factory's own CI runs the end-to-end test on GitHub's Ubuntu runners.

Seen in testing: when a response had two `Server` headers, the sandbox proxy passed on only the first.
