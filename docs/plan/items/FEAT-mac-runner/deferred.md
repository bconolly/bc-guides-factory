# Deferred findings

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-mac-runner-T1-code-1 | FEAT-mac-runner-T1 | if claude takes longer than the time cap to get its own process group, the timer could kill the runner itself; older than this change and very unlikely (capabilities/_lib/proc.sh:30) | commissar | open |
| FEAT-mac-runner-T1-code-2 | FEAT-mac-runner-T1 | the argument property cannot tell an empty list from one empty string; write the count first (tests/autonomous_test.sh) | commissar | open |
| FEAT-mac-runner-T1-sec-2 | FEAT-mac-runner-T1 | a process that detaches from claude's group can outlive the time cap, as the README says; check for leftovers on the first real Mac run (capabilities/_lib/proc.sh) | inquisitor | open |
| FEAT-mac-runner-T1-sec-3 | FEAT-mac-runner-T1 | a signal that lands before the child has its own group can leave a child that ignores TERM; list the groups again before KILL (capabilities/_lib/proc.sh) | inquisitor | open |
