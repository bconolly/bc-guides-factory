# Decision cards
Use a card for every owner question in step 5 (deferred rows, flaky tests, reviewer misses, eval rows, the walking skeleton approval) and for the fix-round cap in step 4 or step 6. Plain text, readable in a terminal. Group rows by theme, one card per group, never one line per id.
```
[1 of 3] Signals, restore, panic   -> PLAN in T6.2   (7 rows)
Why:      <one sentence: what these rows have in common, in the owner's terms>
Benefit:  <what improves if done, from the finding text>
If skipped: <what stays open or repeats>
Rows:     T1.7-code-1, T1.7-code-2 (ids last, short)
Answer:   plan / drop / discuss
```
- Start with one line of counts, for example `67 open: 53 plan, 14 drop`, then the cards, then `Approve all` as an option only after the owner has seen every card.
- Write Why, Benefit and If skipped from the recorded finding text. If the text does not support a benefit, write `unknown` there. Never invent a benefit.
- A drop card names what covers the row (a commit, a check, an accepted row). A drop with no named cover is shown as `discuss`.
- Flaky-test cards say plainly that the test will be deleted.
- Fix-round cap card: Why = the failures by round, Rows = the fix task ids, Answer = one more round / accept (judge only) / stop. Offer accept only for a judge FAIL.

Walking skeleton card, for the first slice of an app, after the judge passed or was accepted:
```
Walking skeleton: slice <first slice id>
VERIFY evidence: <path or output of the "How to run it" flow>
Why:      the first slice proves the app boots and one flow runs end to end
If skipped: later slices stay blocked
Answer:   approve / fix / discuss
```
- Show the VERIFY evidence itself (screenshot path or output), never only a report that says it passed.
- If the VERIFY line is missing, n/a or failed (for example a blocked screenshot), say what blocked it. It is never approved. Offer fix or discuss only. `fix` follows the step 6 Fix now route.
- On `approve`, record `| slice <first slice id> | accepted walking skeleton | <dd/mm/yyyy> | msg: "<owner's words>" |` in `docs/plan/progress.md`. The quote is the owner's own message in this session, never a report.
