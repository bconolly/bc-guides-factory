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

Armature is the starter factory from BC Guides: a frame you build on based on Rust and React. It holds the agents, rules and CI I use to build software with AI, following my guide, [Beyond Vibe Coding](https://payhip.com/b/DglMp). Copy `template/` into a new project and the factory is ready.

I'm Brenden Conolly, and I run BC Guides. I have 30 years in technology and specialise in building high performing teams, and my guides help solo developers and entrepreneurs build with AI and still end up with code they can trust in production. The guides are in the [BC Guides store on Payhip](https://payhip.com/BCGuides).

## The workflow

<p align="center">
  <img src="docs/brand/workflow/workflow.svg" alt="Armature workflow: interview, UX, architecture and security, then your approval at the amber approval step, then a build, review and fix loop that stops after three turns and asks you, ending in a pull request" width="900">
</p>

Plan first, then build and check.

1. **Interview.** The AI interviews you to frame the intent. No code.
2. **UX, then architecture.** Mockups become goals and acceptance criteria. Architecture follows DDD, vertical slices and SOLID, with ACID transactions wherever there is a data store.
3. **Security, cost and CI.** Authentication, authorisation and roles are answered up front. Fill in `docs/plan/security.md` for each trust boundary.
4. **Plan approval.** Nothing is built until you approve the plan.
5. **Build with red/green TDD.** Commits of 400 lines or fewer, methods under 100 lines. Write property tests for logic (`proptest`, `fast-check`). Report survivors from mutation testing on changed code, and coverage, as signals only, never gates (`mutation-and-coverage.md`). Linter on every edit, task tests on every task, all tests when a slice is done.
6. **Review on a different model.** The reviewers run on a different model from the developer.
7. **Three turn cap.** The reviewer and developer go back and forth for at most three turns. After that, stop and ask the owner. Running it as a fully autonomous loop that keeps retrying until it finishes isn't bad, but you learn and improve less from it.

Any failed check goes back to the developer.

## How to use it in a new project

1. Create the project repo (or open an existing one) and put a copy of this repo (`bc-guides-factory`) beside it.
2. Run the installer. It works on the current folder, or pass the project folder.
   - macOS, Linux or WSL: `path/to/bc-guides-factory/install.sh` (or `install.sh path/to/project`)
   - Windows (PowerShell): `path\to\bc-guides-factory\install.ps1` (or `install.ps1 -Target path\to\project`). If PowerShell blocks the script, run `powershell -ExecutionPolicy Bypass -File path\to\bc-guides-factory\install.ps1` for that one run.
3. The installer asks for the project name, purpose, stack, test and lint commands and deploy target, then copies `template/` in without overwriting anything. The stack is asked before the copy, so it knows which files to write. It records the answers in a `## Project` section of `CLAUDE.md`. An existing `CLAUDE.md` is kept and the template is saved as `CLAUDE.harness.md`. To answer the questions again, use `--reconfigure` (`-Reconfigure` on Windows).
4. For a non-Rust stack it skips `rust-toolchain.toml`, `deny.toml` and `ci.yml` (the three Rust-only files). Edit the "domain crate" rule in `CLAUDE.md`. Edit `ci.yml` only for a Rust stack (remove the `web` job if there is no front end).
5. Start with the `intent-interview` skill. For an existing codebase you may first run `existing-code` (optional). Do not ask for code yet.

In a git repo the installer offers to commit only the new files it wrote, in commits that fit the 400 line limit. `--commit` (`-Commit`) skips the question and `--no-commit` (`-NoCommit`) skips the step. It never uses `--no-verify`. The full rules for existing files, hooks and failures are in [docs/installer.md](docs/installer.md), which also has the manual copy steps.

### Upgrading a project

To bring an installed project up to this repo's latest template, run the installer with `--upgrade` (`-Upgrade` on Windows) in your own terminal, not inside Claude Code. Commit or stash your changes first. Open a new Claude Code session afterwards so it reads the new files.

If the project's `CLAUDE.md` records a non-Rust stack, the upgrade lists any of the three Rust-only files that are unchanged from the template and asks one question for the whole list. It copies them to the backup first and commits the removals with the rest of the upgrade. A changed or uncommitted file is kept and named. With no `- Stack:` line there is no offer. On Windows the files are always kept.

The answer rule and the Windows output are in [docs/installer.md](docs/installer.md).

Tests: `bash tests/install_test.sh` or `pwsh -File tests/install.tests.ps1`. CI runs the bash tests on Ubuntu for every pull request, and the PowerShell tests with the Ubuntu runner's own `pwsh` (the `pwsh` job, which also runs the removal and commit checks). The PowerShell tests run on Windows for pushes to main, and for pull requests that touch `install.ps1` or `tests/install.tests.ps1`.

## Optional capabilities

`capabilities/` holds opt-in add-ons. Each one has a manifest (`capability.json`), and one command, `capabilities/cap.sh`, lists, installs, checks and removes them:

```bash
capabilities/cap.sh setup --project path/to/project    # guided setup from a numbered menu
capabilities/cap.sh list --project path/to/project
capabilities/cap.sh install rag --project path/to/project
capabilities/cap.sh doctor --project path/to/project   # after a factory upgrade
```

`setup` lists what can be installed, takes one or more numbers, checks what each needs, asks its questions, shows a summary and installs only after you say yes. To run it without prompts, see the flags in `capabilities/README.md`.

`capabilities/active-security/` adds sandboxed active tests (cargo-fuzz, Schemathesis, Nuclei, ZAP baseline) that run only against targets the owner approves in `docs/plan/scope.toml`, with Claude Code skills in the `plugins/` marketplace. Details: `capabilities/active-security/README.md`. Tests: `bash tests/active_security_test.sh`.

A project records what it has installed in `.armature/`. The contract, the scopes and the manifest fields are in `capabilities/README.md`. Tests: `bash tests/capabilities_test.sh`.

### Snippet RAG

`capabilities/rag/` is a local library of vetted Rust and React snippets that Claude Code can search through an MCP server (Postgres with pgvector, Ollama embeddings). It is opt-in, and a project that has not opted in has no MCP server, config or database. Why Rust and React? Because they're the most effective languages in the author's opinion for AI work. If you want to extend that support you can.

```bash
capabilities/rag/install.sh --project path/to/project        # needs Docker, uv, claude
capabilities/rag/install.sh status --project path/to/project
capabilities/rag/install.sh uninstall --project path/to/project [--wipe]
```

It writes `capabilities/rag/.env` (git-ignored, see `.env.example`), starts the containers, ingests the library and registers the `snippets` server in Claude Code's local scope. Uninstall removes the registration, the git hook and the schedule and stops the containers. `--wipe` also deletes the database, the model and `.env`. On macOS, run Ollama natively (`brew services start ollama`). Details are in `capabilities/rag/README.md`. Tests: `bash tests/rag_install_test.sh`.

## Agents

| Agent | Model | Job |
|---|---|---|
| `developer` | Sonnet | Builds one task, test first. Writes all the code. |
| `code-reviewer` | Opus | Reviews each task's diff for correctness, design and tests. Read-only. At most 8 findings per turn. |
| `security-reviewer` | Opus | Reviews every change with the security-audit skill in guidance mode, the STRIDE table and new dependencies. Read-only. Both reviewers also name `mcp__plugin_armature-rag_snippets__search_snippets` and `mcp__plugin_armature-rag_snippets__get_snippet`, used only if you installed the optional snippet library (`capabilities/rag/`). Not yet verified in a real session. |
| `judge` | Opus | Optional. Scores a finished slice against the acceptance criteria and gives a row for `docs/evals.md`. Read-only. |
| `reader` | Haiku | Reads one long document and answers numbered questions with verbatim quotes and locations, or `NOT FOUND`. Read-only. For specs, PDFs and long plan files, never for review. Haiku may miss detail, so the developer reads the original for anything it changes. |
| `doc-writer` | Haiku | Writes release notes and updates READMEs from a commit log or diff, only when you ask. No shell, so the main session passes the log or diff in. Told to edit only READMEs and release notes (a prompt rule, not enforced). |
| `designer` | Sonnet | Builds static mockups and screenshots and drafts acceptance criteria. Told to write only under `docs/plan/` (a prompt rule, not enforced). |
| `architect` | Opus | Writes the architecture, slices and tasks, cost estimate and STRIDE rows. Told to write only under `docs/plan/` (a prompt rule, not enforced). |

The models are set in each agent's frontmatter. Keep the reviewers on a different model from the developer.

Optional: run `/advisor fable` on your own machine so a stronger model is consulted at decision points.

## Plan gate

Nothing is built until you approve the plan, and a hook holds the line.

- **Before approval.** `.claude/hooks/plan-gate.sh` runs before every `Edit`, `Write`, `NotebookEdit` and `MultiEdit`.
- **After approval.** It allows everything except the approval marker and `.claude/`, which are always refused. You edit agents, skills, hooks and settings by hand.
- **The marker.** The `plan-approval` skill writes `docs/plan/APPROVED` with a Bash command, only after you say yes.
- **Secrets.** The settings deny reading secret files by name.
- **Parallel work.** Planned, not yet active: features and bugs run in parallel, each with its own plan and marker (see `template/docs/parallel-items.md`).
- **Needs.** `jq` and, on Windows, Git for Windows.
- **Limits.** It is not a sandbox. A Bash command can write past it, so do not work around the gate. Bash itself runs in Claude Code's sandbox, which limits writes to the project folder and network access to an allowlist (see `template/docs/bash-sandbox.md`). The full list is in [docs/plan-gate.md](docs/plan-gate.md).

## Where each stage of the guide lives

| Guide stage | Chapter | Component |
|---|---|---|
| Intent interview | 2 | `intent-interview` skill |
| UX mockups to acceptance criteria | 3 | `ux` skill and `designer` agent |
| Architecture | 4 | `architecture` skill and `architect` agent |
| Security, cost, CI and deploy | 5, 11 | `security-plan` skill, STRIDE table, `ci.yml` (audit, SBOM, commit size, and a `security` job: hidden Unicode, gitleaks, new-dependency age, cargo-deny, Semgrep report; see `docs/security-checks.md`) |
| Approval gate | 6 | `plan-approval` skill and `plan-gate.sh` hook |
| TDD build | 7 | `tdd` skill (with `property-tests.md` and `mutation-and-coverage.md`), `developer` agent, `format.sh` hook |
| Review, judge, three turn cap | 8, 9 | `build-slice` skill, `code-reviewer`, `security-reviewer`, `judge`, `review-check.sh` hook |
| Rules for things you can't take back | 12 | The Never list in `CLAUDE.md` and the deny rules in `settings.json` |
| Existing code read first (optional) | n/a | `existing-code` skill, read-only, writes `docs/plan/existing-code.md` for the interview to read |
| Fixing a defect (already built project) | 7, 8 | `bugfix` skill: a failing regression test (or, for a behaviour-preserving change such as a rename, a change route), a one-row plan you approve, then `build-slice` with both reviewers |
| Re-run a fixed task list after a harness change (optional) | n/a | `eval-set` skill and `docs/eval-tasks.md`: tasks and criteria taken from real failures, re-run after any change to an agent, skill or hook |
| Shared agent workflow for other recurring work (optional) | n/a | `new-factory` skill: notice, plan, shadow run, then improve, with a one-page brief in `docs/factories/` |
| Clean up a change for reuse, simplification, efficiency and altitude (optional) | n/a | `/simplify` skill: four read-only review angles, fixes go to the `developer` agent. Unproven |
| After the pull request (optional) | n/a | `/steward`, with the rules in the `steward` skill |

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
