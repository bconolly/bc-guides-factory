# Intent: checks that pass when they should not (FEAT-false-pass)

Status: approved by the owner on 29/12/2026.

## Problem

Three checks can say that all is well when it is not, and one written rule stops work that is fine. This plan fixes those and nothing else. They came out of the recount of open review notes on 29/12/2026.

| # | Problem | Evidence |
|---|---|---|
| 1 | "PR check" passes a change to a protected file reached through a link, and a new link named `.claude`. `review-scope.sh`, which decides how much review a change gets, follows most such links but misses one named `.claude` itself | Reproduced in a scratch project |
| 2 | A Rust snippet with no test is stamped as verified | `cargo test` with no matching test exits 0 (tried); the script stamps on exit 0 (read) |
| 3 | The closing rule wants the "PR check" log to end with `CHECKS FAIL`, but GitHub adds lines after it | Read in the log of #223 |

## What the owner asked for

- 29/12/2026: "Yes, draft the plan and the drop list", then "Approve the plan (Recommended)".
- 29/12/2026: the plan also held a fix for `capabilities/benchmark/hillclimb-state.sh`. `FEAT-yagni-T6` removes that script, so the owner took the fix out: "Take it out, drop the note (Recommended)".
- 29/12/2026: the template upgrade in #255 made `review-scope.sh` crash in this repo. The owner added the fix here: "Add it as fix 4 (Recommended)".

## Outcome

The pull request check, the review scope check and the Rust stamp fail when they should, and a finished feature can close.

## Not in this item

- `FEAT-review-once-T2-sec-8`: `review-scope.sh` can still be fooled by someone who can write inside `.git`. That needs access to the owner's computer.
- Any change to the GitHub workflow, a dependency or the list of protected files.
