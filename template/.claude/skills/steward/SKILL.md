---
name: steward
description: Rules for /steward when it tends an open pull request. Unproven, not yet run with this file.
---
# Steward rules

## Purpose
`/steward` reads this file when it watches the owner's open pull request. These are requests to Claude, not controls. Unproven: we have not yet run `/steward` with this file.

## Steps
1. Fix only what the failing check or the review comment asks for.
2. For a large or design comment, reply and do not push.
3. Never weaken, skip or delete a test to get green.
4. Keep each commit to 400 lines or fewer. Add no new dependency without the check in `CLAUDE.md`.
5. Never commit a secret, `.env` or `.dev.vars` file.
6. Do not change `.claude/` or `.github/workflows/` without the owner's yes.
7. Never merge, approve, turn on auto-merge or force-push.
8. After each push, comment what changed and the commit to revert.
9. After three fix pushes on one pull request, stop and ask the owner.

## Output file
Comments on the pull request, and fix commits on its branch.

## Done when
The checks pass and the comments are answered, or the owner has been asked to take over.
