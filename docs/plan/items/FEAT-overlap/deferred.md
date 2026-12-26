# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-overlap-T1-code-9 | FEAT-overlap-T1 | plan-slices.sh:139: a quoted or listed fence that is never closed, then a plain fence, a table and a fence with an info string, hides that table with no BAD line | commissar | open |
| FEAT-overlap-T1-sec-4 | FEAT-overlap-T1 | plan-slices.sh:140: a marked fence opened before the tasks heading hides that heading and its rows when a second tasks section follows | inquisitor | open |
| FEAT-overlap-T1-sec-5 | FEAT-overlap-T1 | check-deferred.sh:45 and hooks/progress-check.sh:72 hold the task id pattern inline; they could use IS_ID_AWK | inquisitor | open |
| FEAT-overlap-T1-sec-6 | FEAT-overlap-T1 | close-check.sh refuses to run beside an older plan-slices.sh that an upgrade kept as owner-edited; safe, but the message does not say how to fix it | inquisitor | open |
| FEAT-overlap-T2-sec-10 | FEAT-overlap-T2 | check-overlap.sh sets GIT_NO_LAZY_FETCH, which an older git may ignore, so a partial clone there could fetch from its own remote; with git 2.43.0 here a partial clone fetched nothing and read UNREADABLE | inquisitor | open |
| FEAT-overlap-T3-code-11 | FEAT-overlap-T3 | plan-approval step 8: when a task is in flight the marker delete is not committed, and nothing says to commit it once the row is done; a branch switch could restore a marker that still matches if plan.md is unchanged or changed back | commissar | open |
| FEAT-overlap-T3-sec-3 | FEAT-overlap-T3 | the record line does not say which files were accepted, one go ahead also covers a later and larger overlap, and the lines are not shown to the owner for confirmation at the start of a session | inquisitor | open |
| FEAT-overlap-T3-sec-4 | FEAT-overlap-T3 | anyone who can push can add many item branches naming common files, each giving the owner a card and stopping an unattended run; consider one summary card above a set number | inquisitor | open |
| FEAT-overlap-T3-sec-5 | FEAT-overlap-T3 | plan-approval does not state the item id rule before the first command that uses the id, as close-feature does; older than this feature | inquisitor | open |
| FEAT-overlap-T3-sec-6 | FEAT-overlap-T3 | short branch names that a pushed tag could imitate remain in build-slice/decision-cards.md:43 (origin/main) and hooks/cloud-check.sh:54 (origin/HEAD, origin/main, origin/master) | inquisitor | open |
