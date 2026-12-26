# Plan: stricter CI gates (FEAT-ci-gates)

Status: approved by the owner, 26/12/2026, and again the same day with T2b added, AC-2 widened and AC-3 corrected, and with T2b covering every project. AC ids are local to this item; outside its folder write `FEAT-ci-gates/AC-1`.

## Intent

Make Armature's CI checks harder to pass by accident: a 7-day wait for every new locked dependency version, a Semgrep gate for new high-severity findings, and a protected eval task list. Source: item 1 of `docs/plan/repo-review-proposal.md`, decisions D-1 to D-5 (owner, 25/12/2026). Details: `intent.md`.

## UX and acceptance criteria

No screens. From `ux.md`, which also shows the proposed output.

- AC-1: A pull request that adds or changes a locked version in `Cargo.lock`, `package-lock.json` or `npm-shrinkwrap.json` fails when that version was published less than 7 days ago. Transitive packages count. The limit is one named value.
- AC-2: The check fails, with a message that says why, when a locked version has no publish date, comes from anywhere but the public registry, or cannot be looked up, or when a lock file cannot be read. It also fails when a `package.json` newly gives a dependency or an `overrides` entry a URL, git or tarball source.
- AC-3: The 30-day rule for new package names gives the same answers as before, except that npm version labels it misread as a git source, such as `github-release`, are now checked, and npm entries that are really a URL, git, folder or tarball source are no longer looked up as a package name.
- AC-4: An exception names the package, exact version, reason, expiry date and "remove when" condition. It clears that version only, for the 7-day rule only, and lasts at most 30 days. For a version from anywhere but the public registry, the reason must also name that source. A malformed line fails the check. An expired line clears nothing and is reported. Existing name-only lines keep working, for the 30-day rule only.
- AC-5: On a pull request, a new Semgrep finding of severity `ERROR`, `HIGH` or `CRITICAL` fails the step, and so does a severity the script does not know. A finding already on the base commit does not fail it. On other events findings are reported only.
- AC-6: A Semgrep run that errors, or gives output that cannot be read, fails the step on every event, with a message and exit code different from those for findings.
- AC-7: A `nosemgrep` comment does not hide a finding, and `.semgrepignore` is a protected path.
- AC-8: Rules in `.github/semgrep/` run with the registry rules. A rule whose test fails, or that has no test, fails the step. With no local rules the step still works.
- AC-9: Output never includes the matched code, and text from a pull request cannot issue a GitHub workflow command.
- AC-10: `docs/eval-tasks.md` and `.semgrepignore` have the same code owner and protected-path treatment as the plan files, in the template and where this repo has its own copy. `docs/eval-runs.md` has neither.
- AC-11: Eval results go in `docs/eval-runs.md`. The `eval-set` skill uses both files. The SRE report gives the same totals wherever the rows are, reads old rows left in `docs/eval-tasks.md`, and cites the file each came from.

## Architecture

Details, measurements and limits: `architecture.md`.

- `check-new-deps.py` gains the 7-day rule and dated exceptions. It compares each locked version's source as well as its number.
- `run-semgrep.py` (new) runs rule tests and one scan, and tells a finding from a scan that did not run.
- `ci_text.py` (new) makes text safe to print, for both scripts.
- Eval results move to `docs/eval-runs.md`, then the task list is protected.

## Security

Eighteen STRIDE rows in `security.md`, all open (planned). The main rule: a check that could not give an answer fails. Not solved: a red `security` job warns but does not stop a merge (Q-2, the owner's choice), and `.npmrc` and `.cargo/config.toml` are not checked.

## Cost

No paid service or new package. Version lookups: 7.5 s for 201 crates and 37 s for 1,091, measured 26/12/2026 outside GitHub. Semgrep's time in CI, CI minutes and agent tokens: unknown.

## CI and deployment

`template/.github/workflows/ci.yml` changes in T5. This repo's own workflow and suite list do not. Not deployed: projects get the change by installing or upgrading. An upgrade keeps an edited `ci.yml` and any `CODEOWNERS`, so those owners add the new lines by hand.

## Slices and tasks

1. **S-gates:** T1, T2, T2b, T3, T4, T5 in order; T6 at any time.
2. **S-evals:** T7, then T8. Waits for S-gates to be accepted and FEAT-overlap to merge.

Sizes count added and removed lines, tests included, and are estimates. A task that passes 400 lines splits and keeps its id with a letter. **[owner]** means a protected path or workflow changes, so the owner accepts it. Notes for the builder are in `architecture.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-ci-gates-T1 | Version age for Cargo **[owner]** | S-gates Stricter gates | AC-1, AC-2, AC-3, AC-9 | `template/.github/scripts/check-new-deps.py`, `template/.github/scripts/ci_text.py` (new), `tests/security_checks_test.sh` | 360 | for generated lock file pairs, exactly the entries whose kind, name, version or source is not on the base are checked; for any text, the printed form is one line and holds no `::` or `##[`; broken input exits 2, never 0 |
| FEAT-ci-gates-T2 | Version age for npm **[owner]** | S-gates Stricter gates | AC-1, AC-2 | `template/.github/scripts/check-new-deps.py`, `template/.github/scripts/dependency_files.py` (new), `tests/security_checks_test.sh` | 280 | for generated lock files with aliases, scopes, links and workspaces, every registry entry is checked and no local one is; a `resolved` that differs in any character is flagged |
| FEAT-ci-gates-T2b | Sources in package.json **[owner]** | S-gates Stricter gates | AC-2 | `template/.github/scripts/check-new-deps.py`, `template/.github/scripts/dependency_files.py`, `tests/security_checks_test.sh` | 160 | for generated `package.json` pairs with nested `overrides`, exactly the new non-registry sources are flagged |
| FEAT-ci-gates-T3 | Exceptions with an expiry **[owner]** | S-gates Stricter gates | AC-3, AC-4 | `template/.github/scripts/check-new-deps.py`, `template/.github/scripts/dependency_files.py`, `template/.github/new-dependency-allowlist.txt`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` | 300 | for generated lines, only a complete, unexpired one clears a version, and only its own; dropping any field makes it malformed; name lines give the same 30-day answers as before |
| FEAT-ci-gates-T4 | Semgrep decision script **[owner]** | S-gates Stricter gates | AC-5, AC-6, AC-7, AC-9 | `template/.github/scripts/run-semgrep.py` (new), `tests/security_checks_test.sh` | 380 | for generated Semgrep results, exit 1 exactly when a base was given and a severity blocks; every Semgrep exit code but 0 gives 2; any broken JSON gives 2; a marker planted in the code, message and error text never appears in the output |
| FEAT-ci-gates-T5 | Local rules, and turn the gate on **[owner]** | S-gates Stricter gates | AC-5, AC-6, AC-8 | `template/.github/scripts/run-semgrep.py`, `template/.github/workflows/ci.yml`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` | 280 | for generated rule test results, a failed or missing test always gives 2, whatever the scan says |
| FEAT-ci-gates-T6 | Protect `.semgrepignore` **[owner]** | S-gates Stricter gates | AC-7, AC-10 | `template/.github/scripts/check-patterns.sh`, `template/.github/CODEOWNERS`, `.github/CODEOWNERS`, `template/docs/security-checks.md`, `tests/check_patterns_test.sh`, `docs/harness-changes/FEAT-ci-gates.md` (new) | 40 | n/a: static list; the existing pattern properties cover it |
| FEAT-ci-gates-T7 | Eval results in their own file **[owner]** | S-evals Protected eval list | AC-11 | `docs/eval-tasks.md`, `docs/eval-runs.md` (new), `template/docs/eval-tasks.md`, `template/docs/eval-runs.md` (new), `template/.claude/skills/eval-set/SKILL.md`, `.claude/skills/eval-set/SKILL.md`, `capabilities/sre/project/.github/sre/records.py`, `capabilities/sre/README.md`, `README.md`, `tests/{sre,template,install}_test.sh`, `docs/harness-changes/FEAT-ci-gates.md` | 260 | for generated rows split any way across the two files, the report gives the same totals and cites the file and line each row is on |
| FEAT-ci-gates-T8 | Protect the eval task list **[owner]** | S-evals Protected eval list | AC-10 | `template/.github/scripts/check-patterns.sh`, `template/.github/CODEOWNERS`, `.github/CODEOWNERS`, `template/docs/security-checks.md`, `tests/check_patterns_test.sh`, `docs/harness-changes/FEAT-ci-gates.md` | 50 | n/a: static list; the test also proves `docs/eval-runs.md` is neither protected nor owned |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: D-1 to D-6 answered 25/12/2026; planning started on the owner's "Yes", 26/12/2026
- [x] UX mocked up: no screens; proposed output in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-11
- [x] Architecture uses DDD and vertical slices: language table and two slices in `architecture.md`
- [x] SOLID principles applied: one job per script, with the registries and Semgrep behind test seams
- [x] ACID transactions wherever there is a data store: n/a, no data store
- [x] APIs separate the tiers, with logic in the right tier: the workflow passes the base commit and holds no logic
- [x] Event driven where more than one domain is involved: n/a, no events
- [x] Authentication answered, including social logins and MFA: n/a, no sign-in
- [x] Authorisation and roles answered: unchanged from the shared `security.md`
- [x] NIST and OWASP guidance applied: vulnerable and tampered dependencies, failing closed, and no secrets in logs, in `security.md`
- [x] STRIDE table filled in for each trust boundary: 18 rows, all open (planned)
- [x] SBOM kept, and trusted libraries only: no library added
- [ ] CI security checks in place before PR acceptance: this repo's own CI runs the tests for these gates, not the gates themselves
- [x] Costs considered: see Cost; three figures are unknown
- [x] CI planned and deployment assessed: see above
- [x] Plan approved: owner, 26/12/2026
