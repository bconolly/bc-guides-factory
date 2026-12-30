# UX: finished pull requests stop looking broken (FEAT-red-checks)

Status: approved by the owner on 30/12/2026. No screens of our own; this is what GitHub shows.

| What the pull request does | `tests-and-links` | `check` |
|---|---|---|
| Ordinary change | green | green |
| Changes a protected file, not yet approved | green | waiting |
| The same, approved by the owner | green | green |
| The same, rejected by the owner | green | red |
| Weakens a test, or adds an outside link or a submodule | red | red |
| Changes a protected file in a project that has not set up the approval | green | red, as today |

`macos` no longer appears.

## What the owner does

1. Read the protected files in the pull request.
2. Open the waiting run, choose "Review deployments", tick `protected-changes`, then "Approve and deploy". GitHub calls it a deployment; nothing is deployed.
3. `check` turns green and the merge button works without the bypass.

A new push needs a new approval, because the approval belongs to one commit. So does editing the title or description, which starts the check again. Approve last, just before merging.

## Acceptance criteria

AC-1 to AC-9 are in `plan.md`.
