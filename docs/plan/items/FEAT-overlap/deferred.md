# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-overlap-T1-code-9 | FEAT-overlap-T1 | plan-slices.sh:139: a quoted or listed fence that is never closed, then a plain fence, a table and a fence with an info string, hides that table with no BAD line | commissar | open |
| FEAT-overlap-T1-sec-4 | FEAT-overlap-T1 | plan-slices.sh:140: a marked fence opened before the tasks heading hides that heading and its rows when a second tasks section follows | inquisitor | open |
| FEAT-overlap-T1-sec-5 | FEAT-overlap-T1 | check-deferred.sh:45 and hooks/progress-check.sh:72 hold the task id pattern inline; they could use IS_ID_AWK | inquisitor | open |
| FEAT-overlap-T1-sec-6 | FEAT-overlap-T1 | close-check.sh refuses to run beside an older plan-slices.sh that an upgrade kept as owner-edited; safe, but the message does not say how to fix it | inquisitor | open |
| FEAT-overlap-T2-sec-10 | FEAT-overlap-T2 | check-overlap.sh sets GIT_NO_LAZY_FETCH, which an older git may ignore, so a partial clone there could fetch from its own remote; with git 2.43.0 here a partial clone fetched nothing and read UNREADABLE | inquisitor | open |
