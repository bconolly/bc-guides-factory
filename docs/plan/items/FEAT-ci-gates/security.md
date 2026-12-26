# Security plan: stricter CI gates (FEAT-ci-gates)

Draft, 26/12/2026. No sign-in, role, secret, permission or dependency is added. Authentication, authorisation and roles are unchanged from the shared `security.md`. The new network calls are reads from the two public registries CI already uses.

The main rule: a check that could not give an answer fails.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Public registry to the lock file | Spoofing: a hijacked maintainer publishes a bad version | 7-day wait for every new locked version, transitive ones included. It does not catch one found later | T1, T2: young, old and transitive versions (AC-1) | open (planned) |
| Lock file to the version check | Tampering: an entry keeps its name and version but points at another server | The source is part of the comparison, and npm's `resolved` must equal the registry's tarball URL | T1, T2: source changed alone; `resolved` property (AC-2) | open (planned) |
| `package.json` to the version check | Tampering: a dependency or `overrides` entry names a URL while the lock file still shows the registry version | New URL, git and tarball sources in `package.json` are flagged | T2b: direct, nested and `overrides` sources (AC-2) | open (planned) |
| Lock file to the version check | Denial of service: a broken or odd file crashes the check or is skipped | Any unexpected error exits 2; an unreadable file at HEAD never counts as empty | T1, T2: broken, linked and lockfileVersion 1 files (AC-2) | open (planned) |
| Registry reply to the version check | Tampering: a missing, odd or future date is read as old enough | No fallback date; only a valid date 7 days old passes | T1, T2: missing, malformed and future dates, HTTP errors (AC-2) | open (planned) |
| Registry to CI | Denial of service: an outage blocks merges | Accepted (D-3): a check that did not run is not a pass | T1, T4: failed lookup and failed scan exit 2 (AC-2, AC-6) | open (planned) |
| Allowlist to the version check | Elevation of privilege: an agent adds its own exception, or a broad one | Protected path; exact version, at most 30 days, malformed lines fail | T3: exception property (AC-4) | open (planned) |
| Allowlist to the version check | Elevation of privilege: an exception for a young version also lets another source through | The reason must name the other source exactly | T3: same version from another source stays flagged (AC-4) | open (planned) |
| Allowlist history | Repudiation: nobody knows why an exception exists | Reason, expiry and "remove when" are required | T3: each field dropped in turn (AC-4) | open (planned) |
| Pull request code to Semgrep | Elevation of privilege: a `nosemgrep` comment or `.semgrepignore` hides a finding | `--disable-nosem`; `.semgrepignore` is protected at any depth | T4: flag asserted; T5: real run; T6: path tests (AC-7) | open (planned) |
| Pull request to the rules and scripts | Tampering: a rule is weakened, or bad code is put in the unscanned rules folder | All of `.github/` is protected. A rule with no test, or a failing one, fails | T5: failed and missing rule tests (AC-8); existing `.github/` path tests | open (planned) |
| Semgrep result to the gate | Spoofing: a scan that did not run, or an unknown severity, looks like a pass | Any non-zero exit, error entry or incomplete JSON exits 2; an unknown severity blocks | T4: exit code, JSON and severity properties (AC-5, AC-6) | open (planned) |
| Workflow to `run-semgrep.py` | Tampering: an empty base turns the gate into a report | An empty argument exits 2; one step for each kind of event | T4: empty argument; T5: both steps asserted (AC-5) | open (planned) |
| Findings to the CI log | Information disclosure: matched code holds a secret | Prints rule id, severity, path and line only. Metrics stay off | T4: planted marker never appears (AC-9) | open (planned) |
| Pull request text to the CI log | Tampering: a package or file name issues a workflow command | One shared function escapes control characters, `::` and `##[` | T1: property; T4: hostile paths and rule ids (AC-9) | open (planned) |
| Agent to the eval task list | Tampering: an agent weakens the tasks that judge it | Protected path with a code owner | T8: path tests (AC-10) | open (planned) |
| Agent to the eval results | Repudiation: a pass is recorded that did not happen | Each row needs evidence, and the owner sees it in the pull request. Not prevented | T7: skill wording (AC-11) | open (planned) |
| Results files to the SRE report | Tampering: a link, broken file or hostile text changes the report | Existing guards: no links, size and row caps, fixed reasons | T7: broken and linked results file (AC-11) | open (planned) |

## Software bill of materials and libraries

Nothing is added. The scripts use the Python standard library, and Semgrep stays pinned at 1.189.0.

## Limits

- `security` is not a required job, so a red result warns the person merging and does not stop them. Only the `check` job, which guards protected paths, is meant to be required.
- The `security` job runs the pull request's own copy of these scripts. A pull request that weakens them is stopped by the protected path, not by the scripts.
- `.npmrc` and `.cargo/config.toml` can point installs at another server, and neither is checked or protected.
- Semgrep can be made to skip code: a file it cannot fully read is listed but does not fail, and its built-in defaults skip some folders and very large files.
- An upgrade does not change an existing `CODEOWNERS` or an edited `ci.yml`. The owner updates those by hand.
