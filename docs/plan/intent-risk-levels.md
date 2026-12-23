# Intent: risk levels

Match the amount of review to the risk of a change. The owner confirmed this on 23/12/2026. It is not in the approved plan.

Parked by the owner on 23/12/2026. The design found that too few Armature changes would qualify to repay the cost (`docs/plan/architecture-risk-levels.md`, "Does it pay?"). Look at it again when an ordinary product project uses Armature, and count that project's own changes first.

It follows the article "The path to an AI-native SDLC: where and how to start" (Anthropic, 17/12/2026, https://claude.com/resources/articles/the-path-to-an-ai-native-sdlc-where-and-how-to-start), which suggests sorting changes by risk and lightening review only as a team's own results support it.

## Users

- The owner first, on Armature itself.
- Then other projects that install Armature and choose to use it.

## Problem

Every change gets the same two reviewers and up to three rounds, whatever its size. In the owner's order:

1. Small changes take too long and use too many review runs.
2. Armature cannot show how review can match risk.
3. Risky changes do not stand out from the rest.
4. The owner is asked to approve too many small things.

## Must-haves

- Written policies set the starting level of each change. A change they do not cover gets the full review.
- People and AI can raise a level. Only a person can lower one, and the record says who and why.
- Low-risk changes move from two reviewers to one combined code and security review, only after proof:
  1. Replay past low-risk changes and compare the single review with what the two reviewers found.
  2. Then 10 live low-risk changes in a row, with both kinds of review running and no serious problem missed by the single one.
  3. The owner decides whether to switch.
- One serious miss in the trial restarts the count. After the switch, one serious miss brings back the full review until the owner decides otherwise.
- Documents go first. Small code changes come second, with their own proof. They must be covered by tests and touch nothing on the critical list.
- The critical list starts with sign-in, payments, secrets, agent instructions and the checks themselves. A document that agents follow as instructions is never low risk.
- Serious problems found late in critical changes are recorded, so a later version can decide whether those changes need more checking.

## Out of scope

- Extra steps for critical changes.
- Dropping AI review completely.
- Merging without the owner's approval.
- Changes to the plan approval step.
- Usage and cost tracking for each team.
- Production monitoring (`docs/plan/intent-sre.md`).

## Platform

Armature first. Then an option other projects can switch on, off by default. Each project writes its own critical list and runs its own trial. Until it passes, it keeps the full review.

## Success

- Speed: half the review runs for each low-risk change, from about 3 to 1.5.
- Quality: no serious problem turns up later in a low-risk change that had the lighter review.
- The trial records time from start to finish. The owner sets a time target from that figure.

The starting figure is an estimate from 10 past document-only tasks in `docs/plan/progress.md`: five took one round and five took two, counting both reviewers in every round.

## To check during design

- Whether the record keeps enough wording of past findings to compare against. If not, the replay must run both kinds of review again.
- Whether there are enough past changes. Of 135 finished tasks, 114 could be sorted by the files they touched: 10 were documents only, 3 were documents with instructions that agents follow, and 101 touched code or settings.
- The owner still approves every plan and merge, so this version may do little for the fourth problem.
