# Review guide

Read by the local `/code-review` command (Claude Code v2.1.333 or later) and by the `code-reviewer` agent.

## What failure means here
The worst bug is a change that skips an approval, weakens a check or leaks a secret. Weigh every finding against that first.

## Evidence
Every claim about behaviour names a file and line. If you cannot point to one, drop the claim or say it is uncertain. For a missing check, name the file and line where it should be.

## Skip what CI checks
Do not report formatting, lint or commit size. These workflow jobs check them: `rust`, `web` and `commit-size`. The `check` job fails a change that deletes, shortens or skips a test or touches a protected file; do not report that failure itself. A security finding is never skipped.

## Nits
Report at most five nits, and only after every correctness and security finding.
