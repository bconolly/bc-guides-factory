# Plan: say when the plan gate is off (FEAT-gate-warning)

AC ids are local to this item; outside its folder write `FEAT-gate-warning/AC-1`.

## Intent

When a project's own settings leave the plan gate off, the installer must say so instead of finishing with "Done". Details and evidence: `intent.md`. This replaces S32-T1 in `FEAT-installer`.

## UX and acceptance criteria

No screens. The messages are in `ux.md`.

- AC-1: When the plan gate is off after an install or upgrade, the last lines printed start with "PLAN GATE NOT ACTIVE" and say what is missing. When it is on, they are not printed.
- AC-2: The owner's `.claude/settings.json` is never changed. The template's version is saved beside it as `.claude/settings.harness.json`, never over an existing file or link. A dry run only says it would do this.
- AC-3: When `jq` is missing or the settings are not valid JSON, it says "PLAN GATE NOT CHECKED", never that the gate is on.
- AC-4: `--help` prints the usage, changes nothing and exits 0. The installer never says the sandbox is on.

## Architecture

Details: `architecture.md`. One function in `install.sh` reads the settings with `jq`, and one place prints the result.

## Security

Three STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. Agent tokens: unknown. GitHub Actions minutes: the branch is pushed once, when the task is finished, because this month's minutes have run out.

## CI and deployment

No workflow or suite list changes. The checks go in `tests/install_test.sh`. Not deployed.

## Slices and tasks

One slice, one task, reviewed by both reviewers. The size counts added and removed lines, tests included, and is an estimate.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-gate-warning-T1 | Say when the gate is off | GW1 Honest installer | AC-1, AC-2, AC-3, AC-4 | `install.sh`, `tests/install_test.sh`, `docs/installer.md`, `docs/plan-gate.md`, `docs/harness-changes/FEAT-gate-warning.md` | 220 | for generated settings files, the warning prints exactly when the gate is off, and the owner's file never changes |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: accepted on 23/12/2026, `docs/plan/safeguards-proposal.md`; `intent.md`
- [x] UX mocked up: terminal output, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-4
- [x] Architecture uses DDD and vertical slices: one slice, one script; `architecture.md`
- [x] SOLID principles applied: one function decides, one place prints; `architecture.md`
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, one script
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in
- [x] Authorisation and roles answered: unchanged, the owner only
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: three rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [ ] Costs considered: agent tokens are unknown
- [x] CI planned and deployment assessed: section above; not deployed
- [x] Plan approved: "Yes, approve the FEAT-gate-warning plan and start building", 27/12/2026, for code edits on `item/FEAT-gate-warning`
