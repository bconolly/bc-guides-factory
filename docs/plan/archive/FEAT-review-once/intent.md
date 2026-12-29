# Intent: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026.

## Problem

Every task gets both reviewers, and up to three rounds. Later rounds rarely find anything serious, and they hold work up.

- Sample of 12 tasks with two or more rounds (21 later rounds): 6 of 12 second rounds found something serious, and 1 of 9 third or fourth rounds did.
- The owner's planted-fault test (37 faults in a JavaScript shop): both reviewers, once per slice, caught every fault at about a quarter to a third of the cost. The coordinator saw the owner's summary, not the results file. Nothing like it has been run on Bash or on written instructions.
- A confirmed security finding of low severity forces another round today, whatever its size.

## What the owner asked for

- 27/12/2026: "Keep per-task review for anything that can delete data or touch real accounts. I'll approve the improvement plan before anything is built."
- 27/12/2026: the test summary, which recommends both reviewers once per slice; per-task review for security, approvals, CI, deleting data or real accounts; one fix round, reviewed again only after a serious or security fix; small findings that do not hold work up.
- 27/12/2026: "Yes please, write up the review change now".

## Outcome

Most slices are reviewed once, by both reviewers. Sensitive work keeps its per-task review. A round happens only for something serious.

## Not in this item

"Answer once here", the other improvement ideas, any change to a hook, to the test rules or to who may approve.
