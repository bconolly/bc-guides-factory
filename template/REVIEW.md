# Review guide

Read by the local `/code-review` command (Claude Code v2.1.333 or later) and by the `code-reviewer` agent.

## What failure means here
The worst bug is a change that skips an approval, weakens a check or leaks a secret. Weigh every finding against that first.

## Evidence
Every claim about behaviour names a file and line. If you cannot point to one, drop the claim or say it is uncertain.

## Skip what CI checks
Do not report formatting, lint or commit size. These workflow jobs check them: `rust`, `web`, `security`, `commit-size` and `check`.

## Nits
Report at most five nits, and only after every correctness and security finding.
