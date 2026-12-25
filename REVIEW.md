# Review guide

Read by the `commissar` agent.

## Skip what CI checks
Do not report formatting, lint or commit size. The `commit-size` and `suites` jobs in `.github/workflows/test.yml` check commit size and the comment lint. A security finding is never skipped.
