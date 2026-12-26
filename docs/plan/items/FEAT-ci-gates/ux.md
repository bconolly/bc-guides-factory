# UX: stricter CI gates (FEAT-ci-gates)

No screens. The users read CI output and edit one text file.

## Mockups

Proposed output, not built.

A young version, exit 1:

    FLAGGED  npm:zod@3.99.0: published 24/12/2026, under 7 days ago
    Wait until 31/12/2026, or ask the owner for an exception in .github/new-dependency-allowlist.txt.

An exception line. The old name-only lines still work, for the 30-day rule only:

    npm:zod@3.99.0 | fixes CVE-2026-0000 | expires 02/01/2027 | remove when 3.99.0 is 7 days old

For a version from another source, the reason starts with `from <source>`. The failure message prints the text to use.

A new Semgrep finding, exit 1. The matched code is never printed, because it could hold a secret:

    BLOCKED  python.lang.security.audit.subprocess-shell-true (ERROR) src/run.py:12
    1 new high-severity finding. Fix it, or ask the owner to review it.

A scan that did not run, exit 2:

    run-semgrep: the scan did not finish (Semgrep exit 2). This is not a finding, and not a pass.

## Acceptance criteria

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
