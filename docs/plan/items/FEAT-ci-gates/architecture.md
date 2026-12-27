# Architecture: stricter CI gates (FEAT-ci-gates)

Draft, 26/12/2026. Describes only what this item changes. `scripts/` below means `template/.github/scripts/`.

## Checked on 26/12/2026

Measured by the main session unless a row says "read".

| Fact | Result |
|---|---|
| crates.io sparse index | One JSON line per version, with `vers` and `pubtime`. None missing in any version of serde, tokio, anyhow or libc |
| npm packument | `time[<version>]` and `versions[v].dist.tarball`. The one for typescript is 16 MB, fetched in 0.3 s |
| Lookup time, 8 threads | 1,091 crates in 37 s, 201 crates in 7.5 s, 182 npm versions in 8 s. No missing dates |
| Semgrep 1.189.0 exit codes | 0 without `--error`, even with findings. With `--error` and a finding, 1. Bad baseline or registry unreachable, 2. Unknown or missing config, broken rule file, or a rules folder with no rules, 7 |
| A file that does not parse | A `warn` entry in JSON `errors`; the exit code does not change |
| `--baseline-commit` | Reports only new findings. An old finding in a renamed file is not new |
| `--severity` | `ERROR` drops HIGH and CRITICAL rules, and `HIGH` is refused with exit 2. So the script reads severity from the JSON |
| Rules in `p/default` | 722 WARNING, 310 ERROR, 31 INFO, 11 MEDIUM |
| Hiding a finding | `# nosemgrep` and `.semgrepignore` both work. `--disable-nosem` stops the first |
| `semgrep scan --test` | 0 on pass, 1 on a failed rule test, but 0 when a rule has no test: read `config_missing_tests` in the JSON. Wrong results outside a Git repo |
| Noise | `p/default` replayed over this repo's last 24 merges: 0 blocking findings |
| Reachable from this environment | semgrep.dev, index.crates.io, registry.npmjs.org |
| Installer (read) | `install.sh` replaces unedited files under `.claude/` and `.github/scripts/`, `ci.yml` and `check.yml`. All other template files, `CODEOWNERS`, the allowlist and `docs/` included, are copied only when missing |
| Required check (read) | `template/docs/security-checks.md` asks the owner to require only the job `check`, not `security` |

The trial in the proposal (its T1) is dropped: these rows answer it.

**Still not measured:** noise in Rust and web projects (this repo is mostly Bash, Python and documents); Semgrep's run time on a GitHub runner and on a large repo; whether an old finding counts as new when the code on its line is edited; git, private or bundled npm entries in real lock files; what `--test` says about a test file with no annotations (T5 checks it).

## Language

| Term | Meaning |
|---|---|
| Locked version | One package entry in a lock file: kind, name, version and source |
| Public source | crates.io, or the exact tarball URL npm publishes for that name and version |
| Name line | Old allowlist form, `npm:zod`. Clears the 30-day rule for a new name |
| Exception | New allowlist form, with version, reason, expiry and "remove when". Clears one locked version |
| Blocking finding | A Semgrep finding that is not on the base commit and has severity `ERROR`, `HIGH`, `CRITICAL` or one the script does not know |

## Parts

| Part | Does | Talks to |
|---|---|---|
| `security` job in `ci.yml` | Passes the base commit and nothing else. No logic | the two scripts |
| `scripts/check-new-deps.py` | 30-day rule (as now), 7-day rule, exceptions | Git, crates.io, npm |
| `scripts/dependency_files.py` (new) | Reads manifests and lock files. Split out because the installer cannot commit a file over 400 lines | nothing |
| `scripts/run-semgrep.py` (new) | Rule tests, one scan, decides pass or fail | Git, Semgrep |
| `scripts/ci_text.py` (new) | Makes any text safe to print on one line | nothing |
| `check-patterns.sh`, `CODEOWNERS` | Protected paths | the `check` job |
| `docs/eval-runs.md` (new) | Eval results | the `eval-set` skill, the SRE report |

Outside services sit behind one seam each, so tests use fakes: the existing `ARMATURE_DEPS_REGISTRY_FIXTURE` and `ARMATURE_NOW` for the registries and clock, and a fake `pipx` on `PATH` for Semgrep, so no setting in the script can point the gate at another program. No database, transaction, event or lifecycle.

## Version age

1. List lock files with `git ls-tree` at HEAD and at the base, each from its own commit, so a moved folder is not checked again.
2. Read locked versions. Take those at HEAD that are not at the base.
3. Each needs a publish date at least 7 days old from the public registry, or an exception. The limit is one constant, `MIN_VERSION_AGE_DAYS`. `--min-age-days` still sets only the 30-day rule.

- **The source is part of the comparison.** Without it, a pull request could point `serde` at a git repo, keep the version number, and not be checked at all.
- **Cargo:** an entry with no `source` is a workspace or path crate and is skipped. crates.io entries are looked up. Anything else needs an exception.
- **npm:** the root, workspace folders and `link` entries are not looked up. The `name` field is used for aliases. Only the shape npm itself writes is accepted, because npm reads more fields than a lock file shows at a glance:
  - `lockfileVersion` is 2 or 3, and no entry has a key that starts with `_`.
  - `resolved` equals the registry's tarball URL, and `integrity` equals the registry's. An entry with no `resolved` is flagged unless it is bundled in its parent. npm's `omit-lockfile-registry-resolved` setting therefore gets every new entry flagged.
  - An entry with `hasShrinkwrap` is flagged: npm would install from that package's own lock file, which nothing here checks.
  - A URL, git or file source inside an entry's own dependencies is flagged.
- **`package.json` sources are checked too**, in every project, whatever its package manager. `npm ci` installs a URL named in `package.json` or its `overrides` even when the lock file still shows the registry version. Folder and workspace specs are skipped.
- **An unreadable lock file** fails at HEAD. At the base it counts as empty, which checks more, not less. Otherwise a project could never move off lockfileVersion 1.
- **No fallback dates.** A missing, odd or future date is never a pass.
- One lookup per crate or npm package, 8 threads. Output is sorted, so it does not depend on which lookup finishes first.

| Result | Exit |
|---|---|
| All versions pass or are excepted | 0 |
| A version is too young, has no date, is not in the registry, or has another source | 1 |
| A lookup failed, a lock file or the allowlist cannot be read, bad arguments, or any unexpected error | 2 |

## Exceptions

They live in `.github/new-dependency-allowlist.txt`, in the format in `ux.md`. One parser reads both forms.

- A `#` starts a comment at the start of a line or after a space. Name lines keep today's looser rule. Git sources contain `#`, so exceptions cannot use it.
- Expiry is a real date, at most 30 days after today, and counts to the end of that day in UTC. The file has no creation date, so "at most 30 days" is measured from the day the check runs.
- A malformed line exits 2 and gives its line number. A line that is neither form is malformed, even if it was silently ignored before.
- An expired line is reported and clears nothing. It does not fail the check by itself.
- **Another source must be named.** For a version that is not from the public source, the reason must start with `from <source>`, exactly as in the lock file. Otherwise an exception for a young `npm:zod@3.99.0` would also let through a lock file that points `zod` at another server. The failure message prints the text to use.
- An exception is needed only until the pull request merges, because the version is then on the base. A git or private dependency does not need renewing every 30 days.
- A brand new package with a brand new version needs both lines.

## Semgrep

`run-semgrep.py [BASE_SHA]`. With no argument it only reports findings. An empty argument is an error, so a lost variable cannot turn the gate off. The workflow has two steps with opposite conditions: one for pull requests that passes the base, one for other events that passes nothing. Neither has `continue-on-error`.

1. If `.github/semgrep/` holds a `.yml` or `.yaml` file, run the rule tests. A failed test or a rule with no test exits 2: the rules cannot be trusted, so there is no result.
2. Run one scan: `--config p/default`, the local rules if there are any, `--json --metrics=off --disable-nosem --timeout 30 --exclude .github/semgrep`, and `--baseline-commit` when there is a base. No `--error`, so any exit code but 0 means the scan did not finish.
3. Read the JSON and decide.

| Result | Exit |
|---|---|
| No blocking finding, or no base given | 0 |
| A blocking finding on a pull request | 1 |
| Rule test failed or missing, any non-zero Semgrep exit, a JSON error of level `error`, a warning that is not a parse error in a named file (a rule timeout, for example), unreadable or incomplete JSON, over 9 minutes in total, bad arguments, or any unexpected error | 2 |

- It prints only the rule id, severity, path and line, all through `ci_text.py`. It never prints the matched code, Semgrep's message (rules can copy code into it) or Semgrep's own error text.
- Files Semgrep could only partly read are listed, not failed.
- Semgrep is installed with `pipx install` from an empty temporary folder and run by its full path, because pipx and pip run code they find in their working folder. The rule tests and the scan share one install and one time limit.
- The version `semgrep==1.189.0` is a constant in the script and nowhere else. The step limit stays 10 minutes.
- `.github/semgrep/` is not shipped. A project makes it when a real miss needs a rule. The installer never touches it.
- **A false positive needs no exception file.** The owner merges it once, and it is then on the base. `security` is not a required job, so this needs no bypass unless the owner made it required. The guide says so.

## Eval files

- `docs/eval-tasks.md` keeps the Tasks table. `docs/eval-runs.md` gets the Runs table. The task list becomes protected and the results do not (D-4).
- `eval-set` writes rows only to `docs/eval-runs.md`, and also reads old rows in `docs/eval-tasks.md` when it compares runs.
- `records.py` reads Runs rows from both files as one list, and each row remembers its file. If the last run is on the same date in both, it cites `docs/eval-runs.md`. A broken results file is "could not be read", not "no runs".
- Old rows are not moved. An upgrade adds the missing results file and leaves the task file alone.

## DRY: one home for each rule

| Rule | Home | First task |
|---|---|---|
| Safe one-line printing (control characters, `::`, `##[`) | `scripts/ci_text.py` | T1, reused by T4 |
| 7-day limit, public source and registry access | `check-new-deps.py` | T1, reused by T2 |
| Allowlist lines, both forms | one parser in `check-new-deps.py` | T3 |
| Semgrep version, flags and severities | `run-semgrep.py` | T4 |
| Protected paths | `PROTECTED` in `check-patterns.sh`; existing tests keep both `CODEOWNERS` in step | T6, T8 |
| Reading Runs rows | one function in `records.py` | T7 |

`check-hidden-unicode.sh` does its own escaping in Perl and stays as it is. T1 runs the same samples through both, so they cannot drift. Tests run the scripts with `python3 -I`, which leaves the script's folder off the import path, so each script adds its own folder first.

## Upgrading a project

- Unedited `ci.yml`: gets the new gate. Edited `ci.yml`: is kept, so Semgrep stays report only until the owner merges the new step. The version age rule still arrives, through the script.
- `CODEOWNERS` is never replaced. The owner adds the two new lines by hand. The merge gate protects both paths without them, through `check-patterns.sh`.
- `template/docs/security-checks.md` and the allowlist header reach new installs only, so failure messages show the exception format themselves.

## How to run it

n/a: CI scripts, no app, so no walking skeleton. Proof is the output of `bash tests/security_checks_test.sh`, `bash tests/check_patterns_test.sh` and `bash tests/sre_test.sh`. T5 also puts one real Semgrep run and one real registry run in the pull request: a clean pass, a planted finding, and a scan that cannot reach the registry.

## Slices and order

1. **S-gates Stricter gates:** T1, T2, T2b, T3, T4, T5, T6, in that order. T1 to T3 change the same script. T6 can go at any time.
2. **S-evals Protected eval list:** T7, then T8. Starts after S-gates is accepted and FEAT-overlap has merged, because both edit `README.md` and `tests/template_test.sh`. T8 comes last, so recording a result never needs the owner's bypass.

S-gates does not touch those two files, `build-slice`, `plan-approval`, `close-feature`, `parallel-items.md` or `run-all.sh`. The `README.md` line that calls Semgrep a report is therefore fixed in T7.

## Tasks

Sizes count added and removed lines, tests included, and are estimates. **[owner]** means a protected path or workflow changes, so the owner accepts it. Every file under `.github/` is protected, so T1 to T6 all need the owner.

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

Notes for the builder:
- **T2:** reads `npm-shrinkwrap.json` with the same code as `package-lock.json`, and checks both when both exist.
- **T3:** a source flagged in `package.json` has no version, so T3 decides how an exception names it. An exception can also clear an entry with no `resolved` or with `hasShrinkwrap`, but only when its reason names that problem, as for another source. The failure message prints the line to use. The guide says how to regenerate a lock file that has no `resolved`, and that a `Cargo.lock` or npm lock file in a submodule, or not committed, is not checked.
- **T5:** `tests/security_checks_test.sh:463` asserts that Semgrep is report only. It must change to assert both steps, no `continue-on-error` and no version in the workflow. A rule test file with no annotations must count as no test; check how Semgrep reports it before writing that test.
- **T6:** matches `.semgrepignore` at any depth. **T8:** matches `docs/eval-tasks.md` at the project root only, as for the plan files. Its sample must not be added to the nested list at `tests/check_patterns_test.sh:26`.
- **T7:** an install test proves that an upgrade keeps old result rows. The root skill file is a byte for byte copy of the template's.
- **Harness rows** are needed in T6 and T8 (`check-patterns.sh`) and T7 (`template/.claude/`). The other files are not harness paths.

## CI and deployment

This repo's CI already runs the three test files. It does not run the new gates on itself, by the intent. Tests use fakes and never the network. Not deployed: projects get the change by installing or upgrading.

## Overlaps

| Work | Overlap | Handling |
|---|---|---|
| FEAT-overlap | `README.md`, `tests/template_test.sh` | S-evals waits for it |
| FEAT-installer S32-T2 (AC-104) | moves the `security` job to `security.yml`; also edits `security-checks.md` | whichever merges second updates. The steps only call scripts, so they move as they are. Its "unchanged" then means the new steps |
| PR #211 | `tests/ci_test.sh`, `tests/harness_guard_test.sh`, `tests/_lib.sh` | no planned file is shared |

## Cost

| Item | Cost | Source |
|---|---|---|
| New services or packages | none | intent |
| Version lookups | 7.5 s to 37 s for 201 to 1,091 crates | measured 26/12/2026, not on a GitHub runner |
| Semgrep run time in CI | unknown, capped at 10 minutes as today | not measured |
| GitHub Actions minutes | unknown | depends on the project's plan |

## Limits

- The gates run in the `security` job. A red job does not stop a merge unless the owner makes it required (Q-2).
- `.npmrc` and `.cargo/config.toml` can point installs at another server. The check reads lock files only.
- Semgrep also skips files by its own defaults, such as some test and vendor folders and very large files. The gate does not change that.
- `p/default` comes from semgrep.dev and changes over time, so the same commit can get a different answer on another day.
- The 7-day rule does not cover the tools CI installs for itself, such as Semgrep's own dependencies.
- If the pull request's recorded base is older than the main branch it was merged with for CI, changes from main can be checked too. That can block wrongly, but it lets nothing through.
- An npm package bundled inside another is looked up like any other. If its version was never published, it needs an exception.

## Questions, answered by the owner 26/12/2026

The owner took both suggested answers.

- **Q-1:** should the 7-day rule also read `npm-shrinkwrap.json`? `npm ci` uses it in place of `package-lock.json` when both exist, so adding one would go around AC-1. Suggested: yes. It has the same format, and AC-1 would name it.
- **Q-2:** should the guide tell owners to make `security` a required check? Suggested: no, leave only `check` required, and state plainly that a red `security` job is a warning to the person merging. If yes, a Semgrep false positive or a registry outage needs the owner's bypass.
