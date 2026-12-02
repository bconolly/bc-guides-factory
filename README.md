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

Armature is the starter harness from BC Guides: a frame you build on, with one amber plank for the human approval gate. It holds the agents, rules and CI I use to build software with AI, following my guide, [Beyond Vibe Coding](https://payhip.com/b/DglMp). Copy `template/` into a new project and the harness is ready. It was first proven on [bc-gramcast](https://github.com/bconolly/bc-gramcast). This repo is still called `bc-guides-factory`.

I'm Brenden Conolly, and I run BC Guides. I'm a 30-year IT veteran who specialises in high-performing teams, and my guides help solo developers and entrepreneurs build with AI and still end up with code they can trust in production. The guides are in the [BC Guides store on Payhip](https://payhip.com/BCGuides).

## What is in here

```
install.sh, install.ps1      Installers (macOS, Linux and WSL; Windows PowerShell)
tests/                       Installer, template, hook and CI tests
docs/evals.md                The factory's own evals, with results
docs/installer.md            Installer details
docs/plan-gate.md            Plan gate limits
template/                    What the installer copies into a project
  CLAUDE.md                  The harness rules (always, never, agents)
  .claude/agents/            developer, code-reviewer, security-reviewer, judge, designer, architect, reader
  .claude/skills/            intent-interview, ux, architecture, security-plan, plan-approval, tdd, build-slice, bugfix, steward, existing-code (optional)
  .claude/skills/security-audit/   Cloudflare's security-audit skill, vendored unchanged
  .claude/hooks/             plan-gate.sh, format.sh, review-check.sh, progress-check.sh
  .claude/settings.json      Wires the hooks and denies reading secret files (.env, .dev.vars, keys, .git)
  .github/                   ci.yml (Rust backend plus web front end, SBOMs, npm audit) and check-commit-size.sh
  docs/plan/                 plan.md (with the planning gate checklist) and security.md (including the STRIDE table)
  docs/evals.md              Basic evals for your project, one row per approved learning
  rust-toolchain.toml, .gitignore
capabilities/rag/            Optional snippet library with search (not installed by install.sh)
capabilities/benchmark/      Optional pilot harness for a small Armature benchmark (unproven, never run; see RUN-GUIDE.md there)
assets/brand/                BC Guides logos
assets/banner/               The Armature terminal banner (armature-banner.sh prints it)
docs/brand/                  The Armature header image (the BC Guides logo is inside it)
```

## How to use it in a new project

1. Create the project repo (or open an existing one) and clone this repo beside it.
2. Run the installer. It works on the current folder, or pass the project folder.
   - macOS, Linux or WSL: `path/to/bc-guides-factory/install.sh` (or `install.sh path/to/project`)
   - Windows (PowerShell): `path\to\bc-guides-factory\install.ps1` (or `install.ps1 -Target path\to\project`). If PowerShell blocks the script, run `powershell -ExecutionPolicy Bypass -File path\to\bc-guides-factory\install.ps1` for that one run.
3. The installer copies `template/` in without overwriting anything and asks for the project name, purpose, stack, test and lint commands and deploy target. It records the answers in a `## Project` section of `CLAUDE.md`. An existing `CLAUDE.md` is kept and the template is saved as `CLAUDE.harness.md`. To answer the questions again, use `--reconfigure` (`-Reconfigure` on Windows).
4. For a non-Rust stack it skips `rust-toolchain.toml` and `ci.yml`. Edit the "domain crate" rule in `CLAUDE.md`, and edit `ci.yml` (remove the `web` job if there is no front end).
5. Start with the `intent-interview` skill. For an existing codebase you may first run `existing-code` (optional). Do not ask for code yet.

In a git repo the installer offers to commit only the new files it wrote, in commits that fit the 400 line limit. `--commit` (`-Commit`) skips the question and `--no-commit` (`-NoCommit`) skips the step. It never uses `--no-verify`. The full rules for existing files, hooks and failures are in [docs/installer.md](docs/installer.md), which also has the manual copy steps.

### Upgrading a project

To bring an installed project up to this repo's latest template, run the installer with `--upgrade` (`-Upgrade` on Windows) in your own terminal, not inside Claude Code. Commit or stash your changes first. Open a new Claude Code session afterwards so it reads the new files.

- It replaces `.claude/`, `.github/scripts/` and `.github/workflows/ci.yml`. It never touches `docs/plan`, `docs/evals.md`, `deferred.md` or your own files.
- Before replacing a file it copies yours to `.harness-backup/<timestamp>/`. A file you edited since the last install is kept, and the new version goes in `.harness-backup/<timestamp>/incoming/` for you to compare.
- `.claude/harness-base/` records the template as last installed. The upgrade compares against it to tell your edits from the template's changes, and merges new template lines into `CLAUDE.md` without removing yours.
- A project installed before the base existed has none. The first upgrade then replaces files that differ (with a backup), leaves `CLAUDE.md` alone and writes `CLAUDE.harness.md` to compare by hand.

Details are in [docs/installer.md](docs/installer.md).

Tests: `bash tests/install_test.sh` or `pwsh -File tests/install.tests.ps1`. CI runs them on Ubuntu and Windows.

## Optional capability: snippet RAG

`capabilities/rag/` is a local library of vetted Rust and React snippets that Claude Code can search through an MCP server (Postgres with pgvector, Ollama embeddings). It is opt-in, and a project that has not opted in has no MCP server, config or database.

```bash
capabilities/rag/install.sh --project path/to/project        # needs Docker, uv, claude
capabilities/rag/install.sh status --project path/to/project
capabilities/rag/install.sh uninstall --project path/to/project [--wipe]
```

It writes `capabilities/rag/.env` (git-ignored, see `.env.example`), starts the containers, ingests the library and registers the `snippets` server in Claude Code's local scope. Uninstall removes the registration, the git hook and the schedule and stops the containers. `--wipe` also deletes the database, the model and `.env`. Whether it cuts cost has not been measured. On macOS, run Ollama natively (`brew services start ollama`). Details are in `capabilities/rag/README.md`. Tests: `bash tests/rag_install_test.sh`.

## The workflow

Plan first, then build and check.

1. **Interview.** The AI interviews you to frame the intent. No code.
2. **UX, then architecture.** Mockups become goals and acceptance criteria. Architecture follows DDD, vertical slices and SOLID, with ACID transactions wherever there is a data store.
3. **Security, cost and CI.** Authentication, authorisation and roles are answered up front. Fill in `docs/plan/security.md` for each trust boundary.
4. **Plan approval.** Nothing is built until you approve the plan.
5. **Build with red/green TDD.** Commits of 400 lines or fewer, methods under 100 lines. Write property tests for logic (`proptest`, `fast-check`). Report survivors from mutation testing on changed code, and coverage, as signals only, never gates (`mutation-and-coverage.md`). Linter on every edit, task tests on every task, all tests when a slice is done.
6. **Review on a different model.** The reviewers run on a different model from the developer.
7. **Three-turn cap.** The reviewer and developer go back and forth for at most three turns. After that, stop and ask the owner.

Any failed check goes back to the developer.


## Agents

| Agent | Model | Job |
|---|---|---|
| `developer` | Sonnet | Builds one task, test first. Writes all the code. |
| `code-reviewer` | Opus | Reviews each task's diff for correctness, design and tests. Read-only. At most 8 findings per turn. |
| `security-reviewer` | Opus | Reviews every change with the security-audit skill in guidance mode, the STRIDE table and new dependencies. Read-only. Both reviewers also name `mcp__snippets__search_snippets` and `mcp__snippets__get_snippet`, used only if you installed the optional snippet library (`capabilities/rag/`). Not yet verified in a real session. |
| `judge` | Opus | Optional. Scores a finished slice against the acceptance criteria and gives a row for `docs/evals.md`. Read-only. |
| `reader` | Haiku | Reads one long document and answers numbered questions with verbatim quotes and locations, or `NOT FOUND`. Read-only. For specs, PDFs and long plan files, never for review. Haiku may miss detail, so the developer reads the original for anything it changes. |
| `designer` | Sonnet | Builds static mockups and screenshots and drafts acceptance criteria. Told to write only under `docs/plan/` (a prompt rule, not enforced). |
| `architect` | Opus | Writes the architecture, slices and tasks, cost estimate and STRIDE rows. Told to write only under `docs/plan/` (a prompt rule, not enforced). |


The models are set in each agent's frontmatter. Keep the reviewers on a different model from the developer.

Optional: run `/advisor fable` on your own machine so a stronger model is consulted at decision points. It is saved to your user settings and subagents inherit it. The template does not set it. The docs do not say whether a project `.claude/settings.json` honours it or whether it works in cloud sessions, and `claude-fable-5-2` was not confirmed as a valid ID, so use the alias `fable`.

## Plan gate

`.claude/settings.json` runs `.claude/hooks/plan-gate.sh` before every `Edit` or `Write`. Until `docs/plan/APPROVED` exists it allows only plain ASCII file names under `docs/plan/` and refuses everything else, including `docs/evals.md`, `.github/` and `rust-toolchain.toml`. After approval it allows everything except the marker and `.claude/`, which are always refused, so you edit agents, skills, hooks and settings by hand. The `plan-approval` skill writes the marker with a Bash command, only after you say yes. `settings.json` sets edits to the marker to `ask` (not `deny`), so Claude Code may show you the exact command to allow. Whether it prompts is not settled (eval M1 in `docs/evals.md`): in auto mode the marker write ran with no prompt (RustTest 02/12/2026), so the owner's own yes in the conversation is the gate and the ask rule may not prompt. If Claude Code shows a hard denial instead, Claude stops and tells you. Allowing the prompt is not approval of the plan, and you should never choose "don't ask again" on this prompt. The settings also deny reading secret files by name, such as `.env`, `.env.keys`, `.env.prod`, `.dev.vars` and `.dev.vars.*` (so `.dev.vars.example` too), `secrets.json`, keys and `.git/`. `.env.example`, `.env.sample` and source like `secrets.rs` stay readable. Do not work around the gate.

It needs `jq` and, on Windows, Git for Windows. It is not a sandbox, and a Bash command can write past it. The full list of limits, including what was and was not tested, is in [docs/plan-gate.md](docs/plan-gate.md).

## Where each stage of the guide lives

| Guide stage | Chapter | Component |
|---|---|---|
| Intent interview | 2 | `intent-interview` skill |
| UX mockups to acceptance criteria | 3 | `ux` skill and `designer` agent |
| Architecture | 4 | `architecture` skill and `architect` agent |
| Security, cost, CI and deploy | 5, 11 | `security-plan` skill, STRIDE table, `ci.yml` (audit, SBOM, commit size) |
| Approval gate | 6 | `plan-approval` skill and `plan-gate.sh` hook |
| TDD build | 7 | `tdd` skill (with `property-tests.md` and `mutation-and-coverage.md`), `developer` agent, `format.sh` hook |
| Review, judge, three-turn cap | 8, 9 | `build-slice` skill, `code-reviewer`, `security-reviewer`, `judge`, `review-check.sh` hook |
| Rules for things you can't take back | 12 | The Never list in `CLAUDE.md` and the deny rules in `settings.json` |
| Existing code read first (optional) | n/a | `existing-code` skill, read-only, writes `docs/plan/existing-code.md` for the interview to read |
| Fixing a defect (already built project) | 7, 8 | `bugfix` skill: a failing regression test (or, for a behaviour-preserving change such as a rename, a change route), a one-row plan you approve, then `build-slice` with both reviewers |
| After the pull request (optional) | n/a | `/steward`, with the rules in the `steward` skill |

Not built yet: sandbox setup and language servers (both on the guide's Build checklist), a Codex version of the harness, and risk tiers for reviews.

## After the pull request: `/steward` (optional)

`/steward` watches your own open pull request from a terminal session and works on failing checks, merge conflicts and review comments. The template does not run it. The rules it reads are in `.claude/skills/steward/SKILL.md`.

What it needs, from the Claude Code docs (code.claude.com/docs/en/ship-command):
- A GitHub pull request, a terminal session (not cloud sessions), Claude Code v2.1.330 or later, `gh` 2.63 or later and git 2.38 or later.
- Your own open pull request with its branch checked out, and `gh` signed in (`gh auth login`).
- No watch on native Windows, and no watch in `bypassPermissions` mode.

The template points to `/steward` and not `/ship` because `/ship` repeats the code review and commits every uncommitted file.

Run a watch only where you trust everyone who can merge to the base branch or push to your branch. Any of them can run programs on your computer with your credentials.

Keep auto-merge off. During a watch Claude Code blocks merge, approve, auto-merge and force-push when Claude acts unprompted, but not while it answers a message you typed. If auto-merge is on, GitHub merges once checks and reviews allow, and a fix Claude pushes can bring that about. To turn it off, run `gh pr merge --disable-auto <number>`.

Anyone who can push to the pull request's branch can change the rules file, and so can Claude through the shell, so the rules are requests, not controls. Editing the file while a watch runs ends the watch. Real protection is branch protection: required review from someone other than the author, required status checks and no admin bypass.

Unproven: we have not yet run `/steward` with this file. The three-push stop is a request to Claude, not a control.

## Related repos

| Repo | Role |
|---|---|
| [bc-gramcast](https://github.com/bconolly/bc-gramcast) | The worked example. Public, MIT. |
| [bc-guides-skills](https://github.com/bconolly/bc-guides-skills) | My own skills, such as `bc-guides-brand`. Private. The stage skills of this harness live in `template/.claude/skills/`, not there. |
| [bc-guides](https://github.com/bconolly/bc-guides) | The guides. Private. |
| [bc-guides-hq](https://github.com/bconolly/bc-guides-hq) | The home repo that points at the others. Private. |
| [bc-guides-mods](https://github.com/bconolly/bc-guides-mods) | Claude Code mods, such as the tracker plugin. Public. |

## Licences

The template is licensed under the BC Guides Template Licence (see `LICENSE`). In short: if you bought it, use and modify it in your own and your clients' projects, and don't share or resell it.

The vendored `security-audit` skill is from [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill), MIT licence, Cloudflare, Inc. It is vendored at commit `c1c8a8c` (see `template/.claude/skills/security-audit/SOURCE.md`). Do not edit it here. Update it by re-vendoring.

The BC Guides logos are for BC Guides products. The guide itself is not in this repo.
