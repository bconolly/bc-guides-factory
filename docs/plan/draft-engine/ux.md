# UX: one checked record per feature (FEAT-engine)

Draft for the owner, 25/12/2026. Not approved. There are no screens: the owner sees messages in the session and the same `progress.md` as today. The wording below is a sample. The acceptance criteria are in `plan.md`.

Every message says what is wrong, that nothing was changed (when that is so), and what to do next. None of them prints the text it refused.

## Normal work

The agent runs a command for each step and gets one line back. The owner does nothing new.

```
$ bash .claude/engine/fsm.sh move task FEAT-pay-T2 reviewers_called --role developer
FEAT-pay-T2: built -> reviewing (round 1)
```

## A refused move (AC-1, AC-2, AC-6)

```
refused: FEAT-pay-T2 is "built", so it cannot be "done" yet. Next step: call the reviewers. Nothing was changed.
refused: FEAT-pay-T2 changed after its review (src/pay.rs). Review it again. Nothing was changed.
refused: a fourth review round needs the owner's words. Ask the owner. Nothing was changed.
```

- **The agent** does the step that was missed. It never edits the record to get past a refusal.
- **The owner** is asked only when their words are needed, on a normal question card.

## A blocked stop (AC-9)

Claude tries to finish its turn, and the hook holds it back:

```
The record for FEAT-pay does not match its history: the row for FEAT-pay-T2 was changed by hand. Run: bash .claude/engine/fsm.sh repair. Do not edit the row.
```

- **The agent** runs `repair`, which puts the engine's rows back from the history, and tells the owner what differed. Notes and other lines are not touched.
- **The owner** sees that report and need not act.

## A stuck engine, and how to get out

| What the owner sees | What it means | Way out |
|---|---|---|
| "Python 3 is not installed" | the engine cannot run | install Python 3, then carry on |
| "The engine is missing or did not answer in 20 seconds" | its files are damaged, or something hangs | the owner runs the Armature upgrade to restore the files |
| "The history is not sound at line 14" | the history file was changed or damaged | the agent stops and shows the owner. On their yes, the last good committed copy is brought back and later steps are done again |
| the same block again after `repair` | a fault in the engine | turn the engine off for this feature (below) if it can still run, and report the fault |

The agent tries `repair` once, then stops and asks. It never deletes the history. Claude Code itself ends a turn after 8 blocked stops in a row (`template/.claude/hooks/review-check.sh:6`), so a session cannot loop for ever.

## Turning it off for one feature

Only the owner can choose this. The agent asks on a card:

> Turn off the engine for FEAT-pay? Its record will be kept by hand from here. What is recorded so far stays. Other features are not affected.
> - Keep it on (Recommended)
> - Turn it off for this feature

- **The engine was in use:** the owner's words become the last line of the history (`switched_off`). It cannot be turned on again for that feature.
- **It was never started**, for example because Python is missing: one line goes in `progress.md`, `engine off by owner: "<words>"`.
- **The engine cannot run at all:** it cannot record `switched_off`, so its files must be restored first.

Either way the choice shows in the pull request.

## A feature already under way when the engine becomes the default (AC-13)

One block, once:

```
FEAT-old has tasks but no history. Ask the owner to agree to finish it without the engine, then add the line: engine off by owner: "<their words>"
```
