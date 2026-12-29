# Architecture: close three security gaps (FEAT-security-gaps)

No new component or data store. gitleaks 8.30.1 is already the template's pinned tool.

## How to run it

n/a

## SG1: secret scan in this repo

- A new workflow, `.github/workflows/secrets.yml`, with one job, `secrets`: read-only, full history, no stored credentials, the same install and scan lines as the template's `ci.yml`. A test compares the two, so the version cannot drift.
- It is its own file because FEAT-yagni is changing `test.yml`, and `tests/ci_test.sh` pins that file line by line.
- `.gitleaksignore` lists the 3 known test strings by fingerprint (commit, file, rule and line), so a new secret in the same file is still caught.

## SG2: `armature-monitor`

A separate pull request in that repo, on branch `claude/project-thread-fmomj1`. This plan covers it; that repo's own finished plan is not changed.

- `install.sh --upgrade` from this repo's `main`, after a dry run. On 29/12/2026 the dry run gave 21 files to replace, 41 to add and 1 to keep (`ci.yml`).
- The seven old agent files (`architect`, `code-reviewer`, `designer`, `developer`, `judge`, `reader`, `security-reviewer`) are deleted. They match the recorded base, so no edits of the owner's are lost.
- `ci.yml` gains the template's `security` job and the `cargo deny` step. Everything else in that file stays.
- `.gitleaksignore` lists the 6 known test strings.
- `.github/CODEOWNERS` gets the owner's handle in place of the placeholder.
- The upgrade drops the deny rule `Read(**/.git/**)`. The template replaced it with `Edit(**/.git/hooks/**)`.

Known risk: that repo's tests open ports on `127.0.0.1` and start headless Chrome. On a Mac the sandbox may block both. The settings reference lists `sandbox.network.allowLocalBinding` for the ports; nothing was found about Chrome. A cloud session cannot test this, so T4 runs on the owner's Mac. If the tests fail there, the fix is that setting or an unsandboxed run that asks first, and the owner picks.

## SG3: agent tools check (parked by the owner on 29/12/2026)

- `template/.github/scripts/check-agent-tools.py`, run in the `security` job. It reads tracked files only, starts no server and uses no network.
- It reads every tracked `.mcp.json`, and `enabledPlugins`, `extraKnownMarketplaces` and `enableAllProjectMcpServers` in `.claude/settings.json`.
- Each server, plugin and marketplace must be in `.github/agent-tools-allowlist.txt` with a hash of its config, so a changed command or address needs the owner again. That file is protected already.
- An `npx` or `uvx` package with no exact version fails. So does `enableAllProjectMcpServers: true`. A file it cannot read exits 2.

It cannot see servers in a person's own settings or claude.ai connectors, or a remote server that changes behind the same address.
