# Plan: show weakened tests apart from protected files (FEAT-check-split)

Status: approved by the owner on 29/12/2026. AC ids are local to this item; outside its folder write `FEAT-check-split/AC-1`.

## Intent

Let the owner tell from the list of checks whether `check` is red only because protected files changed. Evidence and the owner's words are in `intent.md`.

## UX and acceptance criteria

No screens. The table of results is in `ux.md`.

- AC-1: `check` keeps its name and still fails for a protected file, a weakened test, and an outside link or submodule.
- AC-2: A second result, `tests-and-links`, is green when only protected files changed, and red for a weakened test or an outside link or submodule.
- AC-3: `check.sh --skip protected-untouched` leaves out that one check. Any other `--skip` value exits 2, and without the option the output is as today.
- AC-4: The unattended runner's `check.sh` refuses `--skip`.
- AC-5: The workflow still runs only the base branch's script with a read-only token, both results always finish, and the option is fixed text in the workflow. No existing test is removed or weakened.
- AC-6: `docs/security-checks.md` explains the two results, says that `check` is still the only one of them to require, and says that a green `tests-and-links` does not replace reading the protected files.
- AC-7: `close-feature` goes on when `tests-and-links` failed only `tests-unchanged`, for test files the owner accepted by path. Any other failure still stops it.

## Architecture

Details: `architecture.md`. One new option in `check.sh`, and a two-entry matrix in `check.yml`. No branch rule changes.

## Security

Three STRIDE rows in `security.md`, all open (planned).

## Cost

One more short Linux job for each pull request push. `check` took 4 to 9 seconds on the six pull requests of 29/12/2026. No paid service. Agent tokens: unknown.

## CI and deployment

Changes the `check.yml` workflow here and in the template. New checks go in existing test files. Not deployed. Installed projects get it with their next upgrade and need no settings change.

## Slices and tasks

One slice, reviewed per task by both reviewers, because it changes CI. **[owner]** means the task changes `.github/` and `.claude/` files, so `inquisitor` holds it until the owner accepts.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-check-split-T1 | Add the `tests-and-links` result **[owner]** | CS1 Two results | AC-1, AC-2, AC-3, AC-4, AC-5, AC-6, AC-7 | `template/.github/scripts/check.sh`, `template/.github/workflows/check.yml`, `.github/workflows/check.yml`, `template/docs/security-checks.md`, `template/.claude/skills/close-feature/SKILL.md`, `.claude/skills/close-feature/SKILL.md`, `tests/template_test.sh`, `tests/pr_check_test.sh`, `tests/ci_test.sh`, `tests/autonomous_check_test.sh`, `docs/harness-changes/FEAT-check-split.md` | 180 | for generated changes, the result with `--skip` equals the full result with the protected file line left out |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's message of 29/12/2026; `intent.md`
- [x] UX mocked up: a table of results, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-7
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner bypasses `check`; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: three rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [x] Costs considered: Cost section above
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: "Approve the plan", 29/12/2026, for code edits on `claude/project-thread-e3c0nd`; AC-7 and `close-feature` added: "Approve the plan change", 29/12/2026
