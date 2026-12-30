# Intent: finished pull requests stop looking broken (FEAT-red-checks)

Status: approved by the owner on 30/12/2026. Direction chosen by the owner on 30/12/2026.

## Problem

Most pull requests show a red cross when nothing is broken, so a real failure is easy to miss. Measured on 29/12/2026 (UTC):

- `check` fails whenever a protected file changes and cannot tell that the owner accepted it. It was red on 17 of the last 20 merged pull requests looked at.
- GitHub sometimes has no free Mac. The `macos` job is then cancelled after about 15 minutes and the whole run counts as failed. That happened in 7 of the last 25 runs of `test.yml`. The job is not required to merge.

## What the owner asked for

- 30/12/2026: "When will ci work again?", with a screenshot of four open pull requests, all red.
- 30/12/2026, by card: "Fix both causes". The card said: the Mac test runs after merge, and protected changes wait for the owner's approval on GitHub, then go green. It also said the plan must first prove that Claude cannot give that approval itself.
- 30/12/2026, later: "Ditch the Mac tests I think", then "That's fine" and "You can always run the tests on the Mac if needed". This replaces running the Mac test after merge.

## Goal

Red means something is broken. Waiting means the owner has something to read and approve. Green means it can merge.

## Not in this feature

- Accepting a deleted, shortened or skipped test. That stays red and needs the owner's bypass.
- Removing the owner's bypass, or changing which checks are required.
- Testing on a Mac on GitHub. The owner's Mac can be used when needed.
