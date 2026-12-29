# Plan: close three security gaps (FEAT-security-gaps)

AC ids are local to this item; outside its folder write `FEAT-security-gaps/AC-1`.

## Intent

Give this repo and `armature-monitor` the protections the template already gives other projects. Details and evidence: `intent.md`.

## UX and acceptance criteria

No screens. What the owner sees is in `ux.md`.

- AC-1: Every pull request here, and every push to `main`, runs gitleaks over the full history. A planted fake secret fails it, and the log never shows the value.
- AC-2: The 3 known test strings here are ignored by fingerprint only, and the scan passes.
- AC-3: A test fails if this repo's gitleaks lines differ from the template's.
- AC-4: `armature-monitor` has the template's sandbox, deny rules, hooks, agents and scripts, and its seven old agent files are gone.
- AC-5: `armature-monitor`'s own CI steps are unchanged, and its full test suite passes in CI.
- AC-6: `armature-monitor`'s CI runs the hidden character, gitleaks, new dependency, Semgrep and `cargo deny` checks, and they pass. Its 6 known test strings are ignored by fingerprint only.
- AC-7: On the owner's Mac, Claude Code starts in `armature-monitor`, `check-sandbox.sh` passes, and the test suite result inside the sandbox is recorded.

## Architecture

Details: `architecture.md`. One new workflow here, and the existing upgrade and one CI job in `armature-monitor`.

## Security

Four STRIDE rows in `security.md`, all open (planned), and one parked with SG3.

## Cost

No paid service and no paid eval run. GitHub Actions: free for this public repo. `armature-monitor` is private, so its new job uses the account's included minutes; the amount is unknown. Agent tokens: unknown.

## CI and deployment

Not deployed. The PR check fails on protected files in both repos, for the owner to review. After T1 merges, the owner adds `secrets` to the required checks on `main`.

## Slices and tasks

Two slices, reviewed per task, because both touch CI or permissions. They do not depend on each other. SG3 (agent tools check) is parked.

T2, T3 and T4 change `armature-monitor`, in their own pull request there. File names in those rows are in that repo. Sizes count added and removed lines, tests included, and are estimates.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-security-gaps-T1 | Scan this repo for secrets **[owner approves the workflow]** | SG1 Secret scan | AC-1, AC-2, AC-3 | `.github/workflows/secrets.yml`, `.gitleaksignore`, `tests/security_checks_test.sh`, `docs/harness-changes/FEAT-security-gaps.md` | 90 | n/a: configuration with static checks |
| FEAT-security-gaps-T2 | Upgrade the harness in armature-monitor **[owner merges]** | SG2 Monitor | AC-4, AC-5 | armature-monitor: the installer's list, seven old agent files, the code owners file | installer output, in commits of 400 or fewer | n/a: files copied by the tested installer |
| FEAT-security-gaps-T3 | Add the security job in armature-monitor **[owner merges]** | SG2 Monitor | AC-5, AC-6 | armature-monitor: `ci.yml`, `.gitleaksignore` | 70 | n/a: configuration, proved by its CI run |
| FEAT-security-gaps-T4 | Try the sandbox on the Mac **[owner]** | SG2 Monitor | AC-7 | `docs/harness-changes/FEAT-security-gaps.md` | 10 | n/a: a manual check |

## Deferred acceptance criteria

Parked by the owner on 29/12/2026, with SG3. In `docs/plan/backlog.md`.

- AC-8: An MCP server, plugin or marketplace that is not on the allowlist, or whose config changed since it was listed, fails the check. Deferred: SG3 waits until a project first adds a third-party MCP server or plugin.
- AC-9: An `npx` or `uvx` server with no exact version fails, and so does approving every server at once. Deferred: SG3 waits until a project first adds a third-party MCP server or plugin.
- AC-10: The check starts no server and uses no network, and a file it cannot read fails it. Deferred: SG3 waits until a project first adds a third-party MCP server or plugin.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's messages of 29/12/2026 ("Yes please" to planning the three fixes); `intent.md`
- [x] UX mocked up: no screens; check output in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-7, with AC-8 to AC-10 deferred
- [x] Architecture uses DDD and vertical slices: two slices; `architecture.md`
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, scripts and configuration
- [x] Event driven where more than one domain is involved: not applicable
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in
- [x] Authorisation and roles answered: unchanged, the owner only
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: four rows open (planned), one parked; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency; gitleaks is the template's pinned version
- [x] CI security checks in place before PR acceptance: this item adds them
- [ ] Costs considered: Actions minutes for the private repo and agent tokens are unknown
- [x] CI planned and deployment assessed: section above; not deployed
- [x] Plan approved: "Approve 1 and 2, park 3" on a card, 29/12/2026, for code edits on `claude/project-thread-fmomj1`
