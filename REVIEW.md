# Review guide

Read by the `commissar` agent.

## Skip what CI checks
Do not report formatting, commit size or the comment lint. The `commit-size` and `suites` jobs in `.github/workflows/test.yml` check the last two. The `bash` job in `.github/workflows/test.yml` runs the hidden-character check over this repo. A security finding is never skipped.
