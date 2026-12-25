# Review guide

Read by the `commissar` agent.

## Skip what CI checks
Do not report formatting, commit size or the comment lint. The `commit-size` and `suites` jobs in `.github/workflows/test.yml` check the last two. CI does not run the hidden-character check over this repo, so report a hidden character. A security finding is never skipped.
