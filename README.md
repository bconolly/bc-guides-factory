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

Armature is the starter harness from BC Guides: a frame you build on, with one amber plank for the human approval gate. This repo is still called `bc-guides-factory`.

The agents, rules and CI I use to build software with AI. It follows the workflow in my guide, [Beyond Vibe Coding](https://payhip.com/b/DglMp). Copy `template/` into a new project and the harness is ready to use.

It was first proven on [bc-gramcast](https://github.com/bconolly/bc-gramcast), a Reels and Shorts scheduler. The files here are the generic versions of the ones that project used.

## About

I'm Brenden Conolly, and I run BC Guides. I'm a 30-year IT veteran who specialises in high-performing teams. My guides help solo developers and entrepreneurs build with AI and still end up with code they can trust in production.

This repo is the working harness behind my guide, [Beyond Vibe Coding](https://payhip.com/b/DglMp). You can find the guide and my other guides in the [BC Guides store on Payhip](https://payhip.com/BCGuides).

## What is in here

```
install.sh                   Installer for macOS, Linux and WSL (bash)
install.ps1                  Installer for Windows (PowerShell)
tests/                       install_test.sh, install.tests.ps1, template_test.sh, hooks_test.sh, ci_test.sh
docs/evals.md                The factory's own evals, with results
template/                    What the installer copies into a project
  CLAUDE.md                  The harness rules (always, never, agents)
  .claude/agents/            developer, code-reviewer, security-reviewer, judge, designer, architect, reader
  .claude/skills/            intent-interview, ux, architecture, security-plan, plan-approval, tdd, build-slice, steward
  .claude/skills/security-audit/   Cloudflare's security-audit skill, vendored unchanged
  .claude/hooks/             plan-gate.sh, format.sh, review-check.sh, progress-check.sh
  .claude/settings.json      Wires the hooks and denies reading .env and .dev.vars
  .github/workflows/ci.yml   CI for a Rust backend plus a web front end, with SBOMs, npm audit and a commit size check
  .github/scripts/           check-commit-size.sh
  docs/plan/plan.md          The plan, with the planning gate checklist
  docs/plan/security.md      Authentication, authorisation, roles and the STRIDE table
  docs/evals.md              Basic evals for your project, one row per approved learning
  rust-toolchain.toml        Pins the Rust toolchain
  .gitignore                 Keeps build output, .env files and .dev.vars out of git
capabilities/rag/            Optional: snippet library with search for Claude Code (not installed by install.sh)
assets/brand/               BC Guides logos (horizontal and square, light and dark)
assets/banner/              The Armature terminal banner (armature-banner.sh prints it)
docs/brand/                 The Armature header image (the BC Guides logo is inside it)
```

## How to use it in a new project

1. Create the project repo (or open an existing one) and clone this repo beside it.
2. Run the installer for your system. It works on the current folder, or pass the project folder.
   - macOS, Linux or WSL: `path/to/bc-guides-factory/install.sh` (or `install.sh path/to/project`)
   - Windows (PowerShell): `path\to\bc-guides-factory\install.ps1` (or `install.ps1 -Target path\to\project`). If PowerShell blocks the script, run `powershell -ExecutionPolicy Bypass -File path\to\bc-guides-factory\install.ps1` for that one run.
3. The installer looks at the folder (stack, git, CI, `web/`, `wrangler.toml`), copies `template/` in without overwriting anything, and asks for the project name, purpose, stack, test and lint commands and deploy target. It records the answers in a `## Project` section of `CLAUDE.md`. If `CLAUDE.md` already exists it is kept, the template is saved as `CLAUDE.harness.md`, and the answers are printed for you to add by hand. If `CLAUDE.md` already has the installer's `## Project` section (the heading and its "The commands above override" line, outside code fences), the project counts as set up: the installer only copies missing files and does not ask again. To answer the questions again, run it with `--reconfigure` (`-Reconfigure` on Windows), which replaces only the lines the installer wrote there and keeps yours. A folder name that starts with `-` needs `--` before it in the bash installer.
4. For a non-Rust stack it skips `rust-toolchain.toml` and `ci.yml`. The "domain crate" rule in `CLAUDE.md` is written for the default Rust stack, so edit it if needed. Edit `ci.yml` too (remove the `web` job if there is no front end).
5. Start with the `intent-interview` skill (see the workflow below). Do not ask for code yet.

In a git repo the installer then asks "Commit these N new files now?" (Enter means yes). On yes it commits only the new files it wrote, in as many commits as it takes to fit the 400 line limit of the CI check (grouped as agents and `.github`, skills, hooks and settings, then the rest, each split further by line count if it would go over; today that is four), and never touches your other changes. It skips the commit if you have staged changes, if a file looks like it holds a secret, or if your `.gitignore` ignores a file (that file is left out). `--commit` (`-Commit` on Windows) skips the question and `--no-commit` (`-NoCommit`) skips the step. It never uses `--no-verify`, and git hooks run as normal. If a git hook or another tool refuses the commit, adds other files to it, or undoes it, the installer says so plainly (with git's reason), leaves the files in the folder and does not stage them. A hook that undoes the commit after the installer has finished cannot be detected. If you have `GIT_LITERAL_PATHSPECS` set in your own environment the commit step fails safely (the installer reports it could not commit). A path that git already tracks is left out of the commit, and the installer skips any template file whose parent folder is a symbolic link. Environments with their own commit governance, such as a hook that requires a recorded review for some paths, may undo the installer's commit. In that case follow that process for those paths, for example a reviewed pull request.

To do it by hand instead, copy the contents of `template/` into the project root, keeping the dotfolders. On macOS, Linux or WSL: `cp -R path/to/bc-guides-factory/template/. .`. On Windows: `Copy-Item -Recurse -Force path\to\bc-guides-factory\template\* .` in PowerShell (the `-Force` also copies the dotfiles, but it overwrites existing files, so use it on a fresh project).

The tests run in GitHub Actions on Ubuntu (bash) and Windows (PowerShell 7 and Windows PowerShell 5.1). Locally: `bash tests/install_test.sh` or `pwsh -File tests/install.tests.ps1`.

Do not commit secrets. `.gitignore` covers `.env` files and `.dev.vars`, and `CLAUDE.md` says never to log tokens, API keys or presigned URLs.

## Optional capability: snippet RAG

`capabilities/rag/` is a local library of vetted Rust and React snippets that Claude Code can search through an MCP server (Postgres with pgvector, Ollama embeddings). It is opt-in. `install.sh` never installs it, and a project that has not opted in has no MCP server, no config and no database.

```bash
capabilities/rag/install.sh --project path/to/project        # needs Docker, uv, claude
capabilities/rag/install.sh status --project path/to/project
capabilities/rag/install.sh uninstall --project path/to/project [--wipe]
```

It writes `capabilities/rag/.env` (git-ignored, see `.env.example`), starts the containers, ingests the library and registers the `snippets` server in Claude Code's local scope, so nothing is added to the project's files or `.mcp.json`. Uninstall removes the registration, the git hook and the schedule and stops the containers; `--wipe` also deletes the database, the model and `.env`. Whether it cuts cost has not been measured, so there are no savings figures yet. On macOS, run Ollama natively (`brew services start ollama`) rather than in Docker. Status, architecture, limits and the experiment are in `capabilities/rag/README.md`. Tests: `bash tests/rag_install_test.sh`.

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
| `security-reviewer` | Opus | Reviews every change with the security-audit skill in guidance mode, the STRIDE table and new dependencies. Read-only. |
| `judge` | Opus | Optional. Scores a finished slice against the acceptance criteria and gives a row for `docs/evals.md`. Read-only. |
| `reader` | Haiku | Reads one long document and answers numbered questions with verbatim quotes and locations, or `NOT FOUND`. Read-only. For specs, PDFs and long plan files, never for review. Haiku may miss detail, so the developer reads the original for anything it changes. |
| `designer` | Sonnet | Builds static mockups and screenshots and drafts acceptance criteria. Told to write only under `docs/plan/` (a prompt rule, not enforced). |
| `architect` | Opus | Writes the architecture, slices and tasks, cost estimate and STRIDE rows. Told to write only under `docs/plan/` (a prompt rule, not enforced). |

The models are set in each agent's frontmatter. Keep the reviewers on a different model from the developer.

Optional, on your own machine: run `/advisor fable` so a stronger model is consulted at decision points. Claude Code saves it to your user settings (the `advisorModel` key), and subagents inherit it. The template does not set it. The docs do not say whether a project `.claude/settings.json` honours it or whether it works in cloud sessions, and `claude-fable-5-2` was not confirmed as a valid ID, so use the alias `fable`.


## Plan gate and its limits

`.claude/settings.json` runs `.claude/hooks/plan-gate.sh` before every `Edit` or `Write`. Until `docs/plan/APPROVED` exists it allows only plain ASCII file names under `docs/plan/`, with no symbolic link on the way, and refuses everything else. After approval it allows everything except the marker and `.claude/` (agents, skills, hooks and settings), which are always refused. The `plan-approval` skill writes the marker with a Bash command, only after you say yes, so you see and allow the command. The settings also deny reading `.env`, `.env.*` and `.dev.vars`.

Before approval, the gate refuses edits to everything outside `docs/plan/`, including `docs/` files such as `docs/evals.md` and files the installer put elsewhere, such as `.github/scripts/check-commit-size.sh` or `rust-toolchain.toml`. That is intended. If one of them needs a change before the plan exists, make the change by hand outside Claude, or add it to the plan as a task and let the `developer` make it after approval. Do not work around the gate.

Limits, stated plainly:
- A `Bash` command can still write files past the gate, including the marker. That is why the marker is written through a Bash command you approve. The gate runs on `Edit`, `Write`, `NotebookEdit` and `MultiEdit`. `NotebookEdit` was a real gap before (found in BC's dry run). `MultiEdit` is a legacy name in the docs, listed so an older version cannot bypass the gate. Any MCP server or new write tool must be added to the matcher by name, or it passes the gate. Tested with sample payloads only, not in a real session.
- The hook sets `onFailure` to `block`, so if the script is missing or `bash` cannot start it, the edit is blocked instead of allowed. The hooks docs say this field needs Claude Code v2.1.295 or later. On an older version the gate fails open.
- The `Read` deny rules are applied on a best-effort basis to Claude's file tools, per the Claude Code permissions docs. They are not a sandbox.
- The hook needs `jq`. Without it the gate denies every edit, including in `docs/`, and says why.
- If a project already has `.claude/settings.json`, the installer keeps yours and the gate is not installed. Merge the `hooks` and `permissions` blocks by hand.
- Windows: the hooks docs say hooks run in Git Bash, or in PowerShell when Git Bash is not installed. The script is bash, so install Git for Windows. Without it the gate cannot run and, because of `onFailure`, edits are blocked. The script handles Windows style paths, tested with sample payloads only. It has not been run on Windows here.
- Because the gate protects all of `.claude/` for good, you edit agents, skills, hooks and settings by hand, not through Claude.
- Names are compared as text with ASCII case folding only, and also by identity (same device and inode) with the real `.claude/` folder and marker, so a hard link or a case or Unicode variant that the file system maps to the same file is refused. The identity check was tested with symbolic and hard links on Linux. It was not run on a case-insensitive file system (macOS, Windows), so the Unicode case-folding part is argued from the design, not shown there.
- The gate refuses any path that goes through a symbolic link, before and after approval, and any path not written under the project folder as Claude Code gives it (a relative path, or the project reached through an alias, is refused). So to edit a file through a link, use its real path. Hard links to `.claude/` files are refused. Before approval a hard linked file in `docs/plan/` is refused too. Creating a link needs Bash, which is already listed above. There is no PowerShell version of the gate. On Windows the same bash script runs in Git Bash. Whether Claude Code's `Write` follows a link at the last part of a path was not checked, so links are refused either way.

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
| After the pull request (optional) | n/a | `/steward`, with the rules in the `steward` skill |

Not built yet: sandbox setup and language servers (both on the guide's Build checklist), a Codex version of the harness, and risk tiers for reviews.

## After the pull request: `/steward` (optional)

`/steward` watches your own open pull request from a terminal session and works on failing checks, merge conflicts and review comments. The template does not run it. Once you have opened a pull request for the finished slice, you can run it. The rules it reads are in `.claude/skills/steward/SKILL.md`, the path the Claude Code docs name for this.

What it needs, from the Claude Code docs (code.claude.com/docs/en/ship-command):
- A GitHub pull request, a terminal session (not cloud sessions), Claude Code v2.1.330 or later, `gh` 2.63 or later and git 2.38 or later.
- Your own open pull request with its branch checked out, and `gh` signed in (`gh auth login`).
- No watch on native Windows, and no watch in `bypassPermissions` mode.

Why the template points to `/steward` and not `/ship`: `/ship` repeats the code review and commits every uncommitted file.

Run a watch only where you trust everyone who can merge to the base branch or push to your branch. Any of them can run programs on your computer with your credentials.

Keep auto-merge off. The docs say that during a watch Claude Code blocks merge, approve, auto-merge and force-push when Claude acts unprompted, but not while it answers a message you typed, and in auto mode Claude may then be allowed to merge.

If auto-merge is on, GitHub merges once the checks and reviews allow, and what Claude does during the watch, such as pushing a fix, can bring that about. To turn it off, run `gh pr merge --disable-auto <number>`.

`/steward` and `/ship` read the copy of the rules file in your checkout. PR Steward reads files from the default branch. Anyone who can push to the pull request's branch can change the rules file, and so can Claude through the shell, so the rules are requests, not controls. Editing the file while a watch runs ends the watch.

Real protection is branch protection: required review from someone other than the author, required status checks and no admin bypass.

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
