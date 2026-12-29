# Architecture: finished pull requests stop looking broken (FEAT-red-checks)

Status: approved by the owner on 30/12/2026. Checked against main at `47ffe36`.

## How to run it

n/a

## Design

- **Mac test.** The `macos` job in `test.yml` gets the condition the `windows` job already has, so it runs after a merge to `main` or by hand, not on pull requests.
- **`check.yml`** goes from one job run twice to three jobs. `check` keeps its name and stays the one required check.
  1. `tests-and-links` fetches the pull request and runs the base copy of `check.sh` with `--skip protected-untouched`. If that fails, the job is red. If it passes, it runs `check.sh` in full, and a failure there can only be protected files: the job stays green and hands on `protected: true`.
  2. `approval` runs only when `protected` is true. It names the GitHub environment `protected-changes`, whose required reviewer is the owner, so GitHub holds it until the owner approves. It has no checkout and no secret.
  3. `check` always runs, also after a failure or a cancel. It passes when `tests-and-links` passed and either no protected file changed, or GitHub's own record for this run shows an approval for `protected-changes`. Anything else fails, including an answer it cannot read.
- `check.sh` does not change.

## Why `check` reads the approval record

GitHub creates a missing environment by itself, with no reviewer, and lets the job straight through. Without the record, a project that never set this up would turn green with nobody asked. With it, that project stays red, as today. For the same reason `check` must always run: GitHub counts a skipped required check as passed.

## Can Claude approve it?

- Cloud sessions: no, as far as could be tested. On 29/12/2026 GitHub refused this session's request to the approval address with 403 "Resource not accessible by integration". Nothing was waiting at the time, so AC-8 repeats the test on a real waiting run.
- On the owner's Mac: not tested. A command line signed in to GitHub as the owner could probably approve, just as it could probably use the owner's bypass today. The written rule stays: Claude never approves.

## Choices not taken

- A label or a comment as the yes: Claude's cloud sessions act on GitHub as the owner, so they could add one.
- A line in the plan files, as `FEAT-one-approval` uses for the design: the pull request itself could write it.

## Other work on the same files

- #261 (`FEAT-false-pass`) changes `close-feature/SKILL.md` and `tests/template_test.sh`. Merge it first.
- #264 (`FEAT-one-approval`) also plans to change `close-feature/SKILL.md` and `tests/template_test.sh`, in other parts. The two fit together: its yes at close covers the shared design and is kept in `progress.md`; this one covers the final commit's protected files and is kept by GitHub. Nothing here reads or writes `docs/plan/APPROVED`, beyond the close step in force at the time. Whichever merges second takes in the other's change.
- #247 (`FEAT-quick-wins`) changes `tests/template_test.sh` too.
