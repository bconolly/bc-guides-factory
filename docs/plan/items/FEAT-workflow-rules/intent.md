# Intent: five workflow rules (FEAT-workflow-rules)

Status: approved by the owner on 27/12/2026.

## Problem

Five gaps in the written instructions. Checked against `origin/main` at `b46cce9d` on 27/12/2026: all five are still there.

- **Review line:** `magos` writes it in `architecture.md` and `build-slice` reads it from `plan.md`, but `plan-approval` never says to copy it. Found by reading; no failure seen. If it is lost, review stays per task, which is safe.
- **Pushing and closing too early:** #235 failed the harness guard because a push went out before its progress row. `FEAT-overlap` had to be reopened after it was closed.
- **Reused fix ids:** `S1-fix1` clashed with an archived record. `FIX-1` clashed too, so BUG-1 was renumbered to `FIX-9` and approved again.
- **Known bugs:** `bugfix` does not say to look for an existing finding or plan before planning a fix.
- **Resilience:** `magos` does not ask for timeouts, retries, circuit breakers or health checks. The owner asked for this rule; no failure is recorded.

## What the owner asked for

- 27/12/2026: asked whether to write up the five rules as a formal plan for final approval, the owner chose "Yes, and drop the three (Recommended)".
- 18/12/2026: "Go with option 1 and the architect change" (the resilience rule).

## Outcome

The agent keeps the review line, waits for tests before it pushes or closes, never reuses a fix number, looks for known issues first, and plans for failing APIs.

## Not in this item

- Dropped by the owner: the test for denied commands, renaming fix ids, and the extra bugfix branch check.
- Left for later: the link gap in the pull request check, and "Answer once here".
- Any change to a hook, setting, approval rule or turn cap.
