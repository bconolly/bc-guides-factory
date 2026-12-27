# Autonomous add-on

An optional add-on for one run shape: the owner approves the plan (gate 1), the factory builds, reviews and fixes with hard stops, and the owner reads the result and merges (gate 2). Nothing between the gates asks the owner for a decision. If it needs one, it stops and says so. It is not hands-off: both gates stay.

**One plan only.** Unattended runs work only with a single `docs/plan/plan.md`. A project with one plan per feature has `docs/plan/items`, and the runner refuses it.

**Status: unproven.** No real unattended run has happened yet. The first one is on a throwaway project, with the owner reading the whole diff. Mac and Linux only (WSL2 on Windows). Bash only. The runner needs `setsid` or `perl`. It stops the claude it started by process group, and it starts that group with `setsid` where the host has it (most Linux) and otherwise with `perl`, which macOS ships. With neither it refuses to start (exit 2) and calls no model.

## Parts

| Part | State |
|---|---|
| `unattended.md` | Rules for an unattended run (U0b, PR 71). The runner sends them in the prompt, so nothing is installed into a project and `install.sh --upgrade` never touches them. The only change under `template/` is a one-line pointer in `build-slice` |
| `run.sh` | Runner: refuses to start unless the plan is approved and unchanged, sets the three caps, writes a report on every exit (U1) |
| `settings.unattended.json` | Sandbox settings and the `dontAsk` Bash allowlist, passed to claude with `--settings` (U2). The runner refuses unless the sandbox is fail-closed |
| `check.sh` | End-of-run checker (U3). The runner calls it after an `UNATTENDED DONE`; it reads git and `progress.md` itself and never trusts the agent's report |

## Run it

```
bash capabilities/autonomous/run.sh --project ../my-project --slice S1 --max-budget-usd 3
```

Defaults: 60 turns, 3600 seconds. These are guesses, not measurements, so change them after the first runs. The budget has no default and must be given.

The runner refuses (exit 2) when: `claude` or `jq` is missing, a cap is invalid, `docs/plan/items` exists in any form (a folder, even an empty one, a file, or a link, even a broken one), the project is dirty or on `main`/`master`, this factory checkout is missing `check-owners.sh`, `unattended.md` or a working `item-dir.sh` (the template hook that says whether a project has item plans), there is no `docs/plan/APPROVED`, `plan.md` differs from the hash on its line 2, "Plan approved" is not ticked, or a criterion has no owner.

| Exit | Meaning |
|---|---|
| 0 | The agent ended with `UNATTENDED DONE`. Gate 2 is next |
| 2 | Refused, nothing ran |
| 3 | The agent stopped with an `UNATTENDED STOP: <CODE>` line (see `unattended.md`) |
| 4 | Time cap hit, claude was killed |
| 5 | claude failed, hit its own turn or budget cap, or ended with no DONE or STOP line. Never counted as done |
| 6 | The runner was interrupted (Ctrl-C, closed terminal). The claude process group is killed |

## Caps

- **Budget:** `--max-budget-usd`, at most US$5 (the runner's ceiling). The first-run limit is A$10, and US$5 sits under that whenever one A$ buys more than US$0.50. **The budget flag can overshoot**, and subagent spend counts toward it, so treat it as a brake and not a guarantee.
- **Turns:** `--max-turns`, 1 to 200.
- **Time:** `--timeout-secs`, 1 to 14400. Claude Code has no time cap, so the runner owns it.

## Run report

`report.md` is written under `~/.armature-autonomous/runs/<project>-<time>-<pid>/` (override with `--report-dir`), outside the project so the agent cannot edit it. It holds the outcome, caps, estimated cost and turns, the claude exit status, the agent's last line (reduced to plain characters), and the base and head commits. Cost and turn figures come from the `total_cost_usd` and `num_turns` fields of the JSON output. Those field names are not yet confirmed on a real run, and the report says `unknown` when they are missing.

## Sandbox and allowlist (`settings.unattended.json`)

The runner starts `claude -p --permission-mode dontAsk` with a per-run copy of this file in the report folder, outside the project. In `dontAsk` mode anything not allowed is denied, so the allowlist is the fence.

- **Sandbox:** on, `failIfUnavailable: true` (claude exits at startup if the sandbox cannot start, instead of running unsandboxed), `allowUnsandboxedCommands: false`, an empty network allowlist, and every domain denied (`deniedDomains: ["*"]`). The deny list wins over any allowlist, including the one in the template's `.claude/settings.json`, so unattended runs have no network and the runner refuses settings that change this. A first `cargo build` or `npm install` that needs crates.io or the npm registry will therefore fail: fetch dependencies before the run.
- **Where the sandbox may not write:** `.git/config`, `.git/commondir`, `.git/config.worktree`, `.git/objects/info`, `.git/hooks`, `.git/info`, `.git/modules`, `.gitattributes`, `.claude`, `CLAUDE.md`, `.mcp.json`, `docs/plan/APPROVED`, `rust-toolchain.toml` and `rust-toolchain`. The runner writes these as absolute paths under your project in the per-run copy, because how relative paths resolve for a settings file in another folder is not documented. `.git` as a whole is not denied, because `git add` and `git commit` have to write the index and objects.
- **File tools and hooks run outside the sandbox.** `Edit` deny rules cover the same paths (`Edit(./**)` is allowed, Write follows the Edit rules). `Edit` is also denied for every item's `docs/plan/items/<id>/plan.md` and `APPROVED`, in case a run makes that folder after the start check. These item rules cover Claude's edit tools, not a shell command in the sandbox: `denyWrite` does not list `docs/plan/items`, and `check.sh` fails a run that changed those files, but it runs only after `UNATTENDED DONE`. The project's `format.sh` hook also runs outside the sandbox after each Rust edit, so the runner refuses a root `rust-toolchain` file with a `path`, write-protects the root toolchain files, and pins `RUSTUP_TOOLCHAIN` from `rustup show active-toolchain` for the run (refusing to start if rustup is installed but reports none) (the variable beats a toolchain file in any folder, so a file written into a subfolder cannot make rustup run a planted binary).
- **Bash allowlist:** git read commands, `git add` and `git commit`, and the test and lint commands `cargo test`, `nextest`, `fmt`, `clippy`, `check`, `build` and `npm test`, `npm run test`, `lint`, `build`. **These are defaults. Put your project's own test and lint commands in the project's `.claude/settings.json` allow list**, because lists from several settings files combine. Every command you add runs code from your project.
- **Denied on top:** `git push`, `merge`, `rebase`, `config`, `-c`, `--git-dir`, `--work-tree`, forced adds, `--no-verify` commits, `gh`, `claude`, `setsid`, `nohup`, `disown`, `curl`, `wget`, `ssh`, `sudo`, and the WebFetch, WebSearch and MCP tools, which run outside the sandbox. Deny rules win over allow rules. The list repeats every `Bash(...)` deny of the template, even where `Bash(gh:*)` or `Bash(git push:*)` already covers it, so a test can compare the two files as text. A compound command must match the allowlist for every part.
- **The merge script is denied:** `bash .claude/skills/close-feature/merge-main.sh`, with any arguments, so a skill that pre-approves it cannot open it to an unattended run. Other spellings are not on the allow list.
- **Settings sources and MCP:** claude is started with `--setting-sources project --strict-mcp-config --mcp-config '{"mcpServers":{}}'`, so your user and local settings (and any broad allow rules in them) and your MCP servers do not apply. **These two flags come from a doc summary I could not verify.** If a claude version rejects them, claude exits with an error and the run is reported as CLAUDE-ERROR, so it fails closed.
- **Environment:** claude gets only PATH, HOME, USER, LOGNAME, SHELL, LANG, TERM, TMPDIR, CARGO_HOME, RUSTUP_HOME, XDG_CONFIG_HOME, XDG_DATA_HOME and the `ANTHROPIC_*`, `CLAUDE_CODE_*` and `LC_*` variables. To pass more (a proxy, say), set `ARMATURE_PASS_ENV="HTTPS_PROXY NO_PROXY"` (only exported variables are passed). Tokens such as `GH_TOKEN` and `NPM_TOKEN` stay out of the run.
- **Git:** the runner refuses `core.hooksPath`, git filter drivers and an existing `.git/commondir`. Before and after the run it compares `.git/config`, `commondir`, `config.worktree`, `objects/info`, `hooks`, `info`, `modules`, any unusual top-level name in `.git`, the checked-out ref and every ref except the run's own branch, and it requires the start commit to be an ancestor of the end commit. Symlinks in place of `hooks`, `info`, `objects` and similar are caught, and the denied folders are created before the run so they exist to be protected. Any difference ends the run as `GIT-TAMPERED` (exit 5), even when the time cap was also hit. Background `gc` and maintenance are switched off for the run. The report also says whether uncommitted changes were left, since staged work would go into your next commit. A process that detaches from claude's process group could outlive the run, so check for leftovers before gate 2.
- **The project's own `.claude/settings.json`** is loaded with the run's settings. The runner refuses it if it holds anything beyond `permissions` allow, deny and ask lists and hooks, if an allow rule is not a `Bash(...)` rule or starts a shell, interpreter or network tool, or if its `sandbox` settings differ from the template's in anything but `network.allowedDomains` (the run denies every domain anyway), or if a hook is not exactly one of the template's own commands (read from this checkout's `template/.claude/settings.json`). `statusLine` is refused.
- **Deny rules match by prefix**, so `git add -A --force` is not caught by `Bash(git add -f:*)`. They are best-effort. The sandbox, not these rules, limits what a commit hook can do during the run.

**Reads are not limited.** Sandboxed build scripts can read files in your home folder, such as `~/.config/gh` or `~/.ssh`, and the `ANTHROPIC_*` variables. With no network the only way out is a commit you later push, so read the whole diff at gate 2, and check `.github/` files, which run in CI with your repository secrets once pushed.

**Unproven (from the docs, not from a real run):** whether denying a path that does not exist yet (such as `.git/commondir`) stops a sandboxed command creating it (the runner's before and after comparison is the backstop), whether `Edit(./**)` is read as the project folder, whether the absolute `denyWrite` paths match, whether `dontAsk` allows `Edit` with that rule, whether a sandboxed `git commit` succeeds, and whether Edit rules follow symlinks. The docs name no example of `dontAsk` with `Edit` allowed. The first real run on a throwaway project shows this. A build script (`cargo build`, `npm test`) runs code, so the sandbox is the real limit there, not the allowlist.

**Deviations to confirm:** nothing was added to `template/.claude/settings.json` (the scope said "off by default in the template"), because BC chose to keep add-on files separate. The agent cannot push or run `gh`, so opening the pull request is not part of this runner: the owner opens it, or a later task (U4) does.

## Checks the runner makes on itself

- The owner check and the rules come from this factory checkout, never from the project, so a project script cannot skip them.
- Every git call ignores the project's own `core.fsmonitor` and hook settings, and hashes the plan with `--no-filters`.
- The plan is hashed again after the run. If it changed, the run is never DONE (exit 5, `PLAN-CHANGED`).
- The runner is stopped cleanly by Ctrl-C, SIGTERM or SIGHUP, which kill the whole claude process group.

## End-of-run checks (`check.sh`)

`bash capabilities/autonomous/check.sh --project DIR --base SHA` prints PASS or FAIL per check and exits 0 only if all pass. On `UNATTENDED DONE` the runner runs it, saves the lines in the report, and ends as `CHECK-FAILED` (exit 5) if any fails. It is not run after a STOP.

| Check | Fails when |
|---|---|
| `tests-unchanged` | an existing test file (a `tests/` folder, `*_test.*`, `test_*`, `*.test.*`, `*.spec.*`) is deleted or has more lines removed than added, a skip, ignore or `.only` marker is added outside markdown and `docs/`, or more test markers (`#[test]`, `#[tokio::test]`, `#[cfg(test)]`, `it(`, `test(`) or assertion lines are removed than added in the whole diff |
| `protected-untouched` | `.claude/`, `CLAUDE.md`, `.mcp.json`, `.gitmodules`, `docs/plan/plan.md`, `docs/plan/APPROVED`, those two files under `docs/plan/items/<id>/`, `.github/workflows/`, `rust-toolchain*` or `.gitattributes` changed, in any letter case. Planned CI changes also fail, so you look at them |
| `no-outside-symlinks` | a new or changed symlink has an absolute target or any `..` part (so legitimate `../x` links also fail and are for you to read), or a submodule is added |
| `reviewed-head` | a task of the slice (from `plan.md` at the base) has no single `done` row, any row has an unknown status, a done row lacks a 40-hex `head:` that is a commit, or lacks `code: PASS` and `sec: PASS`, or any file outside `docs/plan/` changed after the last reviewed head. An `owner accepted` row counts only if it was already in `progress.md` at the base |
| `nothing-merged` | the base is not an ancestor of HEAD, a merge commit is in the run, replace refs or `.git/shallow` exist, or the run ended on `main`, `master` or a detached HEAD |
| `clean-tree` | uncommitted or untracked files remain, a file is hidden by `skip-worktree` or `assume-unchanged`, or the project defines git filter drivers (then `git status` is not run, because it would run the filter) |

Limits: it only sees what git sees. Test detection is by path and by the markers above, so a test written some other way is not covered. The `PASS` text in `progress.md` is written by the agent, so the checks cannot prove a review happened, only that the record is consistent with the final code (the integrity of that record is task A2). Assertions changed inside a non-test path are seen only as line counts. A test switched off by a cfg the list does not know (for example `#[cfg(feature = "never")]` or `#[cfg(windows)]` above a test module) is not caught, so read the diff at gate 2. `pytest.skip(`, `this.skip()`, and `.skip`, `.only`, `.skipIf`, `.runIf`, `.todo` and `.fails` on `describe`, `it`, `test`, `context` or `suite` (with modifiers such as `.each` or `.concurrent`) are caught; `fit(`, `xtest(`, `fdescribe(`, `test.fixme(` and `self.skipTest(` are not. Skip detection is line-based, so a call split across lines, written as `test['skip']`, or aliased (`const s = test.skip`) is not caught, and the framework modifiers are checked only in `.js`, `.jsx`, `.ts`, `.tsx`, `.mjs`, `.cjs`, `.mts`, `.cts`, `.vue` and `.svelte` files. A multi-line `#[should_panic]` attribute is not seen. `#[should_panic]` is a count, not a pairing: it fails only when no `#[test]` attribute is added in the same run, so a run that adds an unrelated new test alongside it passes.

## Gate 2

Branch rules requiring one approval before merge are recommended, not required. For a solo owner, without them gate 2 is a convention and not a control.
