# Decision cards
Use a card for every owner question in step 5 (deferred rows, flaky tests, reviewer misses, eval rows, learnings). Plain text, readable in a terminal. Group rows by theme, one card per group, never one line per id, except learnings: one card per lasting correction.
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


## Learning card
One card per lasting correction, only from an owner message in this session (quote it). Scope defaults to the narrowest that fits: a file or folder, then the project. Skip a correction already in `docs/plan/learnings.md` (count it for the evals row, never offer it again).
```
Keep for next time?  "<owner's words, quoted>"
Scope:   <narrowest scope>
Answer:   keep / no
```
Each kept line goes in `docs/plan/learnings.md`, one line per learning, with `n` the next number:
`- L<n> (dd/mm/yyyy, scope: <narrowest scope>): <one sentence in the owner's words>`
Propose a row in `docs/evals.md` for each kept line. Never write one until the owner confirms.
Only the card answer writes `docs/plan/learnings.md`. Edit and Write are refused, so the owner sees and allows each Bash command:
1. Before: `git diff --quiet HEAD -- docs/plan/learnings.md` must pass and the file must be tracked. If not, show the owner the diff and stop.
2. Append: `cat >> docs/plan/learnings.md <<'LEARNING_EOF_7f3a'`, the one line (no line break inside it), `LEARNING_EOF_7f3a`. If the file is missing, write the template header first in the same command.
3. After: show `git diff -- docs/plan/learnings.md`. Commit only if the added lines are exactly the kept lines, with the commit from step 5 of the skill (subject `docs: learnings slice <slice id>`).
4. Show the owner any commit touching the file whose subject is not `docs: learnings slice` before they run the RAG ingest. The ingest is only run by the owner, never from an agent turn.
