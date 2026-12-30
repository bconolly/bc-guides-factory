<p align="center">
  <img src="docs/brand/armature-variant-B-dark.png" alt="Armature by BC Guides" width="720">
</p>

# Armature

```text
  ┃   ┃   ┃    █████╗ ██████╗ ███╗   ███╗ █████╗ ████████╗██╗   ██╗██████╗ ███████╗
  ┣━━━╋━━━┫   ██╔══██╗██╔══██╗████╗ ████║██╔══██╗╚══██╔══╝██║   ██║██╔══██╗██╔════╝
  ┃   ┃   ┃   ███████║██████╔╝██╔████╔██║███████║   ██║   ██║   ██║██████╔╝█████╗  
  ┣━━━╋▬▬▬┫   ██╔══██║██╔══██╗██║╚██╔╝██║██╔══██║   ██║   ██║   ██║██╔══██╗██╔══╝  
  ┃   ┃   ┃   ██║  ██║██║  ██║██║ ╚═╝ ██║██║  ██║   ██║   ╚██████╔╝██║  ██║███████╗
  ┣━━━╋━━━┫   ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝     ╚═╝╚═╝  ╚═╝   ╚═╝    ╚═════╝ ╚═╝  ╚═╝╚══════╝

             by BC Guides
```

Armature is the starter factory from BC Guides. It is a frame to build on, based on Rust and React, with the agents, rules and CI I use to build software with AI. It follows my guide, [Beyond Vibe Coding](https://payhip.com/b/DglMp). Copy `template/` into a new project and you are ready to start.

I'm Brenden Conolly and I run BC Guides. I have 30 years in technology and specialise in building high performing teams. My guides help solo developers and entrepreneurs build with AI and still end up with code they can trust in production. You can find them in the [BC Guides store on Payhip](https://payhip.com/BCGuides).

## Contents

- [The workflow](#the-workflow)
- [Get started](#get-started)
- [Agents](#agents)
- [Skills by stage](#skills-by-stage)
- [Safety](#safety)
- [Optional capabilities](#optional-capabilities)
- [After the pull request](#after-the-pull-request-steward-optional)

## The workflow

<p align="center">
  <img src="docs/brand/workflow/workflow.svg" alt="Armature workflow, top to bottom: a crab walks through interview, UX mockups, architecture and security, then waits at an amber gate for your approval. Once you approve, it goes round a build, review and fix loop that stops after three turns and asks you, and a passing build ends as a pull request" width="560">
</p>

Plan first, then build and check.

1. **Interview.** The AI asks what you want to build. No code yet.
2. **UX, then architecture.** Mockups become goals and acceptance criteria. The architecture follows DDD, vertical slices and SOLID, with ACID transactions wherever there is a data store.
3. **Security, cost and CI.** You answer the authentication, authorisation and roles questions up front, and fill in `docs/plan/security.md` for each trust boundary.
4. **Approval.** Nothing is built until you approve the plan.
5. **Build.** Red/green TDD, commits of 400 lines or fewer and methods under 100 lines. Logic gets property tests (`proptest`, `fast-check`). The techmarine is told to run the linter on every edit, task tests on every task and all tests when a slice is done. Results from mutation testing and coverage are signals, never gates (`mutation-and-coverage.md`).
6. **Review.** The reviewers run on a different model from the techmarine. By default both reviewers check a slice once, at its end, when nothing in it is sensitive. Sensitive slices, slices without the plan line that says so and unattended runs are reviewed after every task. You choose when you approve the plan.
7. **Stop at three.** Techmarine and reviewers get at most three turns, then you are asked. A loop that retries until it finishes isn't bad, but you learn less from it.

Any failed check goes back to the techmarine.

## Get started

1. Create your project repo (or open an existing one) and put a copy of this repo (`bc-guides-factory`) beside it.
2. From your project folder, run the installer. You can also pass the project folder.
   - macOS, Linux or WSL: `path/to/bc-guides-factory/install.sh` (or `install.sh path/to/project`)
   - Windows (PowerShell): `path\to\bc-guides-factory\install.ps1` (or `install.ps1 -Target path\to\project`). If PowerShell blocks the script, run `powershell -ExecutionPolicy Bypass -File path\to\bc-guides-factory\install.ps1` for that one run.
3. Answer its questions: project name, purpose, stack, test and lint commands and deploy target. It copies `template/` in without overwriting anything, and records your answers in the `## Project` section of `CLAUDE.md`. An existing `CLAUDE.md` is kept, and the template is saved as `CLAUDE.harness.md`. To answer again, use `--reconfigure` (`-Reconfigure` on Windows).
4. Not using Rust? The installer skips `rust-toolchain.toml`, `deny.toml` and `ci.yml`. Edit the "domain crate" rule in `CLAUDE.md`. Edit `ci.yml` only for a Rust stack (remove the `web` job if there is no front end).
5. Start Claude Code and run the `intent-interview` skill. For an existing codebase you may first run `existing-code` (optional). Don't ask for code yet.

In a git repo, the installer offers to commit the new files it wrote. `--commit` (`-Commit`) skips the question and `--no-commit` (`-NoCommit`) skips the step. It never uses `--no-verify`. See [docs/installer.md](docs/installer.md) for how it treats existing files, and for manual copy steps.

**You need:** `jq`. On Linux and WSL2, bubblewrap and socat for the [Bash sandbox](template/docs/bash-sandbox.md). On Windows, run Claude Code inside WSL2, as it refuses to start in the project on native Windows.

### Upgrade a project

Commit or stash your changes, then run the installer with `--upgrade` (`-Upgrade` on Windows) in your own terminal, not inside Claude Code. Files it replaces are backed up to `.harness-backup/` first. Open a new Claude Code session afterwards so it reads the new files.

For a non-Rust stack, the upgrade lists any unchanged Rust-only files and asks once whether to remove them. Windows always keeps them. Details are in [docs/installer.md](docs/installer.md).

### Tests

`bash tests/run-all.sh` runs the bash tests. The installer also has PowerShell tests: `pwsh -File tests/install.tests.ps1`.

## Agents

| Agent | Model | Job |
|---|---|---|
| `techmarine` | Sonnet | Builds one task, test first. Writes all the code. |
| `commissar` | Opus | Reviews each task's diff, or a whole slice's when it is reviewed once, for correctness, design and tests. Read-only. |
| `inquisitor` | Opus | Reviews every change with the security-audit skill in guidance mode, the STRIDE table and new dependencies. Read-only. Both reviewers also name `mcp__plugin_armature-rag_snippets__search_snippets` and `mcp__plugin_armature-rag_snippets__get_snippet`, used only if you installed the optional snippet library (`capabilities/rag/`). Not yet verified in a real session. |
| `justicar` | Opus | Optional. Scores a finished slice against the acceptance criteria and gives a row for `docs/evals.md`. Read-only. |
| `servitor` | Haiku | Reads one long document and answers numbered questions with verbatim quotes and locations, or `NOT FOUND`. Read-only. For specs, PDFs and long plan files, never for review. Haiku may miss detail, so the techmarine reads the original for anything it changes. |
| `doc-writer` | Haiku | Writes release notes and updates READMEs from a commit log or diff, only when you ask. No shell, so the main session passes the log or diff in. Told to edit only READMEs and release notes (a prompt rule, not enforced). |
| `artificer` | Sonnet | Builds static mockups and screenshots and drafts acceptance criteria. Told to write only under `docs/plan/` (a prompt rule, not enforced). |
| `magos` | Opus | Writes the architecture, slices and tasks, cost estimate and STRIDE rows. Told to write only under `docs/plan/` (a prompt rule, not enforced). |

Each agent's model is set in its frontmatter. Keep the reviewers on a different model from the techmarine.

Optional: run `/advisor fable` on your own machine so a stronger model is consulted at decision points.

## Skills by stage

| Guide stage | Chapter | Component |
|---|---|---|
| Intent interview | 2 | `intent-interview` skill |
| UX mockups to acceptance criteria | 3 | `ux` skill and `artificer` agent |
| Architecture | 4 | `architecture` skill and `magos` agent |
| Security, cost, CI and deploy | 5, 11 | `security-plan` skill, STRIDE table, `ci.yml` (audit, SBOM, commit size, and a `security` job: hidden Unicode, gitleaks, new-dependency and version age, cargo-deny, Semgrep, which fails the job for a new high-severity finding on a pull request; see `template/docs/security-checks.md`) |
| Approval gate | 6 | `plan-approval` skill and `plan-gate.sh` hook |
| TDD build | 7 | `tdd` skill (with `property-tests.md` and `mutation-and-coverage.md`), `techmarine` agent, `format.sh` hook |
| Review, justicar, three turn cap | 8, 9 | `build-slice` skill, `commissar`, `inquisitor`, `justicar`, `review-check.sh` hook |
| Rules for things you can't take back | 12 | The Never list in `CLAUDE.md` and the deny rules in `settings.json` |
| Existing code read first (optional) | n/a | `existing-code` skill, read-only, writes `docs/plan/existing-code.md` for the interview to read |
| Fixing a defect (already built project) | 7, 8 | `bugfix` skill: a failing regression test (or, for a behaviour-preserving change such as a rename, a change route), a one-row plan you approve, then `build-slice` with both reviewers |
| Closing a finished feature or bug, before merge | n/a | `close-feature` skill: folds it into the shared plan files, archives it, asks for your yes, then runs `close-check.sh`. Closing also works from a cloud session |
| Re-run a fixed task list after a harness change (optional) | n/a | `eval-set` skill and `docs/eval-tasks.md`: tasks and criteria taken from real failures, re-run after any change to an agent, skill or hook |
| Shared agent workflow for other recurring work (optional) | n/a | `new-factory` skill: notice, plan, shadow run, then improve, with a one-page brief in `docs/factories/` |
| Clean up a change for reuse, simplification, efficiency and altitude (optional) | n/a | `/simplify` skill: four review angles, read-only subagents only for a large diff, fixes go to the `techmarine` agent. Unproven |
| After the pull request (optional) | n/a | `/steward`, with the rules in the `steward` skill |

## Safety

A hook holds the plan gate, so approval is more than a request. If your project already had a `.claude/settings.json`, the installer keeps yours, so the gate, secret rules and sandbox are not set up. Copy the `hooks`, `permissions` and `sandbox` blocks from `template/.claude/settings.json` by hand (see [docs/plan-gate.md](docs/plan-gate.md)).

- **Before approval**, edits are allowed only under `docs/plan/`.
- **After approval**, edits are allowed except to `.claude/`, the root `CLAUDE.md`, `CLAUDE.local.md`, `.mcp.json`, `docs/plan/learnings.md` and the approval marker. You change `.claude/`, `CLAUDE.md` and `.mcp.json` by hand.
- **If the plan changes**, only `docs/plan/` can be edited until you approve again.
- **Secrets.** The settings deny reading secret files by name.
- **Bash** runs in Claude Code's sandbox, which limits writes to the project folder and a temp folder, and network access to an allowlist. See its [limits](template/docs/bash-sandbox.md).
- **CI** (the Rust `ci.yml`) checks for hidden Unicode, leaked secrets, new dependencies that don't exist or are very recent and more. See [template/docs/security-checks.md](template/docs/security-checks.md).

The gate is not a sandbox. A Bash command can write past it, so don't work around it. The full limits are in [docs/plan-gate.md](docs/plan-gate.md).

Features can be planned and built in parallel, each with its own plan. Before approval, before each slice and at the close, you are warned when two open items change the same files, and you choose to wait or go ahead. See [template/docs/parallel-items.md](template/docs/parallel-items.md).

## Optional capabilities

`capabilities/` holds add-ons. The installer never adds them. One command lists, installs, checks and removes them:

```bash
capabilities/cap.sh setup --project path/to/project    # guided setup from a numbered menu
capabilities/cap.sh list --project path/to/project
capabilities/cap.sh install rag --project path/to/project
capabilities/cap.sh doctor --project path/to/project   # after an upgrade
```

| Capability | What it does |
|---|---|
| [`rag`](capabilities/rag/README.md) | A local library of vetted Rust and React snippets that Claude Code can search. |
| [`active-security`](capabilities/active-security/README.md) | Sandboxed active tests (cargo-fuzz, Schemathesis, Nuclei, ZAP baseline) against targets you approve in `docs/plan/scope.toml`. |
| [`autonomous`](capabilities/autonomous/README.md) | One unattended build of a slice, between your approval and your merge. Unproven. |
| [`benchmark`](capabilities/benchmark/README.md) | Replays the factory's eval tasks to compare harness versions. Needs `autonomous`. |
| [`sre`](capabilities/sre/README.md) | A report on your harness records: evals, reviewer misses, review outcomes and change verdicts. Written outside the repo. |

A project records what it has installed in `.armature/`. See [capabilities/README.md](capabilities/README.md).

### Snippet library (`rag`)

It uses an MCP server, Postgres with pgvector and Ollama embeddings. Until you opt in, a project has no server, config or database. Why Rust and React? In my view they are the most effective languages for AI work. You can extend it if you like.

```bash
capabilities/rag/install.sh --project path/to/project        # needs Docker, uv, claude
capabilities/rag/install.sh status --project path/to/project
capabilities/rag/install.sh uninstall --project path/to/project [--wipe]
```

`--wipe` also deletes the database, the model and `capabilities/rag/.env`. On macOS, run Ollama natively (`brew services start ollama`).

### Shared brain pattern

Not a capability, and `cap.sh` does not install it. [`patterns/shared-brain/`](patterns/shared-brain/README.md) is documents to copy, for keeping facts that people and agents can trust in a tool you already use.

## After the pull request: `/steward` (optional)

`/steward` watches your own open pull request from a terminal session and works on failing checks, merge conflicts and review comments. The template does not run it. Its rules are in `.claude/skills/steward/SKILL.md`.

- It needs a GitHub pull request, a terminal session (not cloud sessions), Claude Code v2.1.330 or later, `gh` 2.63 or later (signed in with `gh auth login`) and git 2.38 or later. There is no watch on native Windows or in `bypassPermissions` mode.
- The template points to `/steward` and not `/ship` because `/ship` repeats the code review and commits every uncommitted file.
- Keep auto-merge off (`gh pr merge --disable-auto <number>`). Run a watch only where you trust everyone who can merge to the base branch or push to your branch, because any of them can run programs on your computer with your credentials.
- Anyone who can push to the pull request's branch can change the rules file, so the rules are requests, not controls. Real protection is branch protection.

## Related repos

| Repo | Role |
|---|---|
| [bc-guides-mods](https://github.com/bconolly/bc-guides-mods) | Claude Code mods, such as the tracker plugin. Public. |

## Licences

The template is licensed under the BC Guides Template Licence (see `LICENSE`). In short: if you bought it, use and modify it in your own and your clients' projects, and don't share or resell it.

The vendored `security-audit` skill is from [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill), MIT licence, Cloudflare, Inc. It is vendored at commit `c1c8a8c` (see `template/.claude/skills/security-audit/SOURCE.md`). Do not edit it here. Update it by re-vendoring.

The BC Guides logos are for BC Guides products. The guide itself is not in this repo.
