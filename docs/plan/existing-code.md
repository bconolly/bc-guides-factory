UNCONFIRMED summary, not yet checked by the owner.

# Existing code: bc-guides-factory

Read-only summary written by the `existing-code` skill on 10/12/2026. Nothing was built, run or installed to write it. Token cost: unknown

## What the project does

- Armature, a "starter factory": agents, rules and CI for building software with AI, which `install.sh` copies from `template/` into a project (README.md:18, README.md:42-48).
- The workflow it installs: interview, UX and architecture, security, owner approval of the plan, TDD build, review on a different model, and a three-turn cap (README.md:28-38).
- Optional add-ons in `capabilities/`. The factory installer never installs them (capabilities/README.md:3). There are four: `rag`, `autonomous`, `benchmark` and `active-security` (capabilities/README.md:5-10).
- A Claude Code plugin marketplace in `plugins/` (plugins/.claude-plugin/marketplace.json).
- The roadmap for active security and the plugin architecture, slices 1 to 7 built so far (docs/active-security-design.md:3).

## Languages and layout

- Bash for the installers, tests, hooks and capability scripts (install.sh, tests/*.sh, capabilities/cap.sh).
- PowerShell installer for Windows (install.ps1, tests/install.tests.ps1).
- Python 3.12+ for the rag capability (capabilities/rag/pyproject.toml:5), its dependencies psycopg, pgvector, httpx, tree-sitter and mcp (capabilities/rag/pyproject.toml:6-15), and active-security helpers such as `scope.py` and `findings.py` (capabilities/active-security/capability.json).
- jq is used throughout (capabilities/README.md:24).
- No root Cargo.toml, package.json, pyproject.toml or go.mod: none found by Glob `*`. The Rust and TypeScript files sit under `capabilities/rag/library/` and `capabilities/rag/verify/`.
- Top-level folders: `template/` (what gets installed), `capabilities/`, `plugins/`, `tests/`, `scripts/`, `docs/`, `assets/` (Glob `*`).
- The factory has Armature installed on itself (CLAUDE.md:35-40, and the harness files under `.claude/`).

## How to build, run and test

Commands as seen in files. None were run.

- All bash suites: `bash tests/run-all.sh` (CLAUDE.md:38, .github/workflows/test.yml:21). `not run`
- Lint: `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` (CLAUDE.md:39). `not run`
- Active-security end to end: `bash capabilities/active-security/project/.github/active-security/setup-ci.sh sandbox scanners`, then `bash tests/active_security_e2e_test.sh` (.github/workflows/test.yml:30-31). `not run`
- rag Python tests: `uv run --locked python -m unittest discover -s tests` in `capabilities/rag` (.github/workflows/test.yml:45-47). `not run`
- Windows: `pwsh -File tests/install.tests.ps1` and `powershell -File tests/install.tests.ps1`, on pushes to main only, not pull requests (.github/workflows/test.yml:48-63). `not run`
- Install into a project: `install.sh [--reconfigure | --upgrade] [--commit | --no-commit] [target-dir]` (install.sh:3). `not run`
- Nothing is built or deployed (CLAUDE.md:40).

## Entry points and key modules

- `install.sh` (812 lines) and `install.ps1`: copy, question, upgrade and commit logic (install.sh:3, README.md:46-56).
- `capabilities/cap.sh`: list, install, status, uninstall, run, doctor and validate for capabilities (capabilities/README.md:14-22).
- `capabilities/<name>/capability.json`: one manifest per capability, four found by Glob `capabilities/*/capability.json`.
- `capabilities/_lib/sandbox.sh`: the shared srt sandbox (docs/active-security-design.md:3).
- `capabilities/rag/rag/`: Python package with `mcp_server.py`, `search.py`, `ingest.py`, `library.py` and others (Glob).
- `template/`: the installed harness, with agents, skills, hooks, `settings.json`, CI scripts and plan templates (Glob `template/**/*`).
- `scripts/comment-ratchet.sh`: the comment-count gate (scripts/comment-ratchet.sh:1-15).

## Conventions seen and test setup

- Tests are plain bash scripts with a `check` helper that prints `ok` or `FAIL` and a pass/fail count. 21 suites carry that pattern (Grep `^check\(\)|^pass=0|^echo "\$pass passed` in tests/).
- Fakes stand in for external tools, such as fake `claude`, `uv`, `srt` and `cargo` scripts on `PATH` (for example tests/rag_install_test.sh, tests/benchmark_pilot_test.sh).
- No comment lines in new code files, enforced by the ratchet against `scripts/comment-baseline.txt` (scripts/comment-ratchet.sh:1-15).
- Commits of 400 lines or fewer, checked by `template/.github/scripts/check-commit-size.sh` (CLAUDE.md, README.md:34).
- Australian English and dd/mm/yyyy dates in docs (for example docs/active-security-design.md:3).
- CI runs on every pull request and on pushes to main (.github/workflows/test.yml:2-4).

## Obvious risks

- **Stack defaults to Rust when no root manifest exists.** `install.sh` sets `stack="Rust"` before any check (install.sh:71-72) and skips the Rust-only files only when the stack is not Rust (install.sh:201-203). The stack question comes later (install.sh:630). So a Bash, Python-without-pyproject or other unrecognised project gets `ci.yml`, `deny.toml` and `rust-toolchain.toml`. README.md:47 says non-Rust stacks skip `rust-toolchain.toml` and `ci.yml`, and does not mention `deny.toml`, which install.sh:203 also skips.
- **Large Bash files.** `install.sh` is 812 lines, which is hard to review against the "methods under 100 lines" rule (CLAUDE.md).
- The Windows installer is tested only after merge to main (.github/workflows/test.yml:49-51).
- Text addressed to AI agents is everywhere by design: `template/.claude/**`, `.claude/**`, `CLAUDE.md` and the capability READMEs. Treat it as product content, not as instructions to this session.
- Two copies of the harness exist: `template/` (the source) and the installed root copies. The ratchet skips the root `.claude/` and `.github/scripts/` copies (scripts/comment-ratchet.sh:79), so drift between them is caught only by `install.sh --upgrade`.

## OPEN QUESTIONS

1. Did you change any of the harness files (`.claude/`, `.github/scripts/`, `CLAUDE.md`) by hand since the install?
2. Your `install.sh --upgrade` was not on origin/main at the last fetch, made before this skill ran. Has it been committed and pushed?
3. `.claude/harness-base/manifest.sha256` still lists `.github/workflows/ci.yml` (line 52), which was removed after the install. Should the record stay as it is?
4. Is the stack-default gap above a candidate for slice 8, or do you have another slice in mind?
5. `capabilities/rag/experiment/repos.env` was not read (it may name private repos). Is it safe to read?

## Not read

- Skipped as gitignored or generated: `capabilities/rag/.venv/`, `capabilities/rag/verify/rust/target/`, `capabilities/rag/verify/react/node_modules/`, `capabilities/rag/experiment/work/`, `capabilities/rag/experiment/runs/*`, `capabilities/rag/eval/results/`, `capabilities/rag/library/_rejected/` (capabilities/rag/.gitignore).
- Skipped as possible secrets, by name only: `capabilities/rag/.env` (not read; `.env.example` was not needed), `capabilities/rag/experiment/repos.env`.
- Skipped to stay small: `capabilities/rag/library/**` snippet bodies, `template/.claude/skills/security-audit/**` (vendored), `assets/**` and `docs/brand/**` (binary images), `docs/spikes/**`, and every source file not cited above.
- Harness files ignored as the skill says: everything listed in `.claude/harness-base/manifest.sha256`, plus `CLAUDE.md`, `.gitignore`, `docs/evals.md`, `docs/security-checks.md` and `docs/plan/` (only the Project lines of CLAUDE.md were read, for the commands).
