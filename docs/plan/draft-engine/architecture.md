# Architecture: one checked record per feature (FEAT-engine)

Draft for the owner, 25/12/2026. Not approved. It describes only what this feature changes. Tasks, order and owner decisions are in `plan.md`.

`#169:` means a file in pull request #169 at `45a9dc8`. Nothing was run for this draft: claims about code come from reading it. UNVERIFIED marks what a task must prove.

## How to run it

n/a

## Proof

The engine is a command-line tool with no app. Proof is the output of `bash tests/engine_test.sh` and `bash tests/engine_flow_test.sh`, then the trial row in `docs/evals.md`.

## Words used

| Word | Meaning |
|---|---|
| Item | one feature or bug with its own folder, `docs/plan/items/<id>/` |
| Record | the item's `progress.md`, which people read |
| History | the item's `fsm-history.jsonl`: one line per step, each holding a hash of the line before |
| Move | one allowed step, such as "the reviewers were called" |
| Table | a file listing the states and the allowed moves |

## Shape

One domain: the life of an item's tasks, slices and approval. No events between domains are needed.

| Tier | Files | Job |
|---|---|---|
| Rules, with no file or git access | `moves.py`, `lint.py`, `machines/{task,slice,plan-approval}.json` | given a history and a requested move, say yes or no and give the new state |
| Adapters | `history.py` (the file), `rows.py` (`progress.md`), `repo.py` (git) | read and write safely |
| Command | `fsm.sh`, `fsm.py` | check arguments, find the item, call the rules, print one line |
| Callers | skills make moves. `progress-check.sh` and `close-check.sh` only ask for a check | |

All engine files go in `template/.claude/engine/`, for three reasons:

- `plan-gate.sh` already refuses any edit under `.claude/` (`template/.claude/hooks/plan-gate.sh:70,76`), and `CODEOWNERS` covers that folder. #169 needed its own gate rule to protect `scripts/fsm/`; this needs none.
- The installer already copies and upgrades everything under `.claude/` (`install.sh:293`).
- A change under `template/.claude` already needs a reasoned row (`tests/harness_guard_test.sh:12`).

It reverses one choice of 20/12/2026: tables under `docs/machines/`, where agents may edit them (`docs/plan/intent.md:18`). That is D-5.

No engine file may pass 400 lines. The installer never splits one file across commits (`install.sh:847-852`), and a new file counts in full. New files under `template/` may hold no comment lines (`scripts/comment-ratchet.sh:104-105`); Python docstrings are allowed.

## Commands

| Command | Does |
|---|---|
| `start` | begins the item's history. Refused if one exists, or if the record already has task rows |
| `add task <id>` | adds a task as `building`, with its base commit |
| `move <task, slice or plan-approval> <id> <event>` | makes one move |
| `verdicts <id>` | records both reviewers' results for one commit in one call |
| `state`, `show` | short read-only views |
| `check` | the history is sound and the record matches it |
| `repair` | rewrites the engine's rows from the history after an interrupted write |
| `verify <file>` | checks any history file, including an archived one |

A task with one review round needs five calls: add, returned, reviewers called, verdicts, done. #169 needed seven. Today it takes about as many edits by hand.

Owner words are read from standard input, not from the command line, so the shell never sees them. The limit rises from 200 plain characters to 500. Curly quotes and accents are allowed. Control, hidden and text-direction characters are refused, and so is anything shaped like a token.

## Which item, and is the engine on?

- The item comes only from `.claude/hooks/item-dir.sh`, the existing single source. Anywhere but on an item's branch, every command except `verify` refuses.
- The engine is on for an item when `fsm-history.jsonl` is in its folder. The skill that creates the folder runs `start`.
- #169 switched on for a whole project when `docs/machines/task.json` existed (`#169:template/.claude/hooks/fsm-mode.sh:2-6`). That file is already on `main`, so that rule would switch on every branch at once. It is not used.

### Turning it off

The owner can stop using the engine for an item part way through. The owner-only move `switched_off` records their words as the last line of the history. After that the record is kept by hand and `check` only verifies the history. Nothing is deleted, so it always shows.

## Data

**The history is the only store.** SQLite goes (D-4). The database lives in one clone's git folder (`scripts/fsm/fsm.py:224-234`), so a fresh clone has none, and after a branch switch it no longer matches the file.

- **One write, all or nothing.** Take a lock on the item's folder, check the whole history, write a new copy, then rename it over the old one. A lock on a folder should work on macOS, Linux and WSL2 drives: UNVERIFIED until T2.
- **The chain belongs to its item.** The first hash includes the item id, so a history copied to another item is refused.
- **Two files change.** The history is written first, then `progress.md`. If the second write fails, `check` says so and `repair` fixes it. The history is always right.

### Does one history per item avoid the clash between branches?

Yes, for normal work. One item is built on one branch (`template/docs/parallel-items.md:27-29`), so one branch adds to one history, and merging `main` does not touch it.

| Case left | Handling |
|---|---|
| Two branches build the same item | git reports a conflict. Keep one side whole and redo the other side's moves on the owner's word. `verify` refuses a joined file |
| The folder moves to the archive, or back | the file does not change, and its id is the folder name |
| A new item's pull request has no earlier copy to compare with | CI walks the commits. Each version of the file must begin with the version before |
| A table changes later | a closed item's history is checked for hashes only. A live one is checked against the current table |

### The record: rows changed in place

The engine changes only the row it owns and adds new rows at the end of the table. Every other line stays byte for byte. #169 rebuilt the whole file from the rows it could read, and would have refused or lost lines that are legal today:

- `accepted with open criteria: AC-157` (`docs/plan/progress.md`), against `#169:scripts/fsm/fsm.py:1103`
- a slice judged more than once, such as S33, against `#169:scripts/fsm/fsm.py:1197-1198`
- `removed by owner` and `repro-` lines, which the close step reads
- the `overlap ... go ahead` lines that FEAT-overlap adds

`check` compares only task and slice rows. An engine row changed by hand, or a task row with no history, fails.

## The three tables

**Task (needed).** `building`, `built`, `reviewing`, `reviewed`, `done`, as on `main`, plus `removed`, which only the owner can choose. For a removed task, the engine writes the `<id> removed by owner: "..."` line the close step expects and leaves the row as it was, because the hook knows no such state. Review rounds are counted from the history. A reviewed commit must be the current one. A task cannot be `done` if anything but the item's own record changed since the review.

**Slice (D-2, recommended).** `building`, `judged-pass`, `judged-fail`, `accepted`. It adds one thing nothing checks today: the cap on fix rounds, counting both failed test runs and failed judgements. Compared with #169:

- A failed judgement and its fix task are written in one call. #169 left the record "pending" between the two.
- It covers the accepted forms in use: with open criteria, walking skeleton, and justicar skipped.
- Each result is a new row, so a slice can be judged more than once.

**Plan approval (D-3).** `draft`, `approved`, `stale`. Two depths:

- *Recorded (recommended).* Each approval and withdrawal goes in the history with the owner's words and the plan's hash. `check` fails when the marker and the history disagree. `plan-gate.sh` does not change.
- *Enforced by the gate, as in #169.* The gate would also ask the engine before each edit. It adds little over the marker, which already ties the approval to the exact plan. It also starts Python on every edit, and an engine fault would block all code edits.

## What relies on it

| Part | Change |
|---|---|
| `progress-check.sh` (Stop hook) | for an item with a history, runs `check`. A failure, a missing engine or Python, or more than 20 seconds blocks. With no history, it behaves as today |
| `build-slice` | makes each move through the engine. `engine-mode.md` holds the commands, with one pointer from the skill |
| `intent-interview`, `bugfix` | run `start` when they create the folder |
| `plan-approval`, `bugfix` | record approval and withdrawal |
| `close-feature`, `close-check.sh` | `check` before the move to the archive, `verify` after it. When a closed item is moved back, the withdrawal is recorded |
| `template/.github/scripts/check.sh` | new check: a committed history only ever grows. Plain Bash and git, with no Python |

`review-check.sh`, `plan-gate.sh`, `item-dir.sh` and `settings.json` do not change. `review-check.sh` reads the rows that `check` has proved.

## From one trial to the default

It cannot quietly fade, because the default is a task in this plan, not a later idea.

1. **Built, not used (S1).** New files only. Nothing calls them.
2. **Trial (S2).** The hooks and skills support it. One real feature uses it from start to close. Its pass list is fixed now: no lost line, no hand edit of the record, every block had a message that led to the fix, and the item closed.
3. **Default (S3).** `start` runs for every new item. The Stop hook also blocks an item that has task rows, no history, and no line `engine off by owner: "<words>"`. If the trial misses its pass list, the misses become fix tasks and the owner decides again before S3.

**Items already under way.** After S3 they get one block, with a message that gives the fix: the owner agrees to the `engine off` line, and the item finishes by hand. `start` does not take over a part-built record.

**Installed projects** get everything through the template (D-6). An upgrade changes nothing for a project with one plan. If Python 3 is missing, `start` refuses, the skill says so, and the owner chooses to install it or record `engine off`.

**This repo** also needs its own `.claude/` copies. The standing yes of 25/12/2026 covers copies of skills only, so the engine folder and the hook need the owner's upgrade or a separate yes.

## Kept, adapted and rewritten from #169

Nothing copied counts as reviewed. Every line goes through both reviewers again in its new task. #169 stays parked and open until T17 is done, then the owner decides.

| Part | Verdict |
|---|---|
| `lint.py`, with its fix for odd input (S2-T1) | keep |
| Move rules, roles, hash of each line, token refusal (S1) | keep, split into smaller files |
| `task.json` with the current-commit guards (S2-T4) | keep, plus `removed` |
| Git access through one small port (S2-T4) | adapt: the allowed files are the item's own |
| `closed:` and `cause:` fields (S2-T14) | adapt: the pattern still comes from the hook |
| Hook helper: fail closed, time limit (S2-T9, T16) | adapt: new on switch, one hook |
| `engine-mode.md` (S2-T11) | rewrite, shorter |
| Slice table (S2-T6), approval table (S2-T5) | adapt, as above |
| `progress.md` output, history storage, `check` (S2-T7, T8) | rewrite: rows in place, no SQLite |
| Table guard (S2-T3) | rewrite: a test holds the list of owner-only moves, and `tests/` has a code owner |
| Import, and taking in another branch's rows (S1-T5, S2-T8, T17, T18) | drop: an item starts empty and has one writer |
| Gate changes (S2-T10, T15) | drop: the new location is already protected |
| Shared secret patterns for both installers (S2-T2) | not here: S31 replaces one installer. Findings S1-T2-code-6 and S1-T2-sec-3 stay open |
| Separate CI job (S2-T13) | already on `main` |

## One home for each rule

| Rule | Home | First task |
|---|---|---|
| Allowed moves and roles | `machines/*.json` | T1 |
| History format and hashing | `history.py` | T2 |
| Guards, round counting, text limits | `moves.py` | T3 |
| Which item | `item-dir.sh` (exists) | T4 |
| Files that may change after a review | `repo.py` | T5 |
| Shape of a legal row | `progress-check.sh` (exists). The tests run the real hook on generated rows | T6 |
| "Engine is on" for hooks | `.claude/hooks/fsm-mode.sh` | T9 |
| "A history only grows" | `check.sh`. This repo's suite calls the same function | T12 |
| Commands for agents | `engine-mode.md`. Other skills point to it | T10 |

## CI, deployment and cost

- The two new suites run in the existing shards. No workflow edit is needed until T17 removes the old `fsm` job, which the owner approves.
- Not deployed. No paid service and no new package: Python's standard library only.
- Agent tokens and added CI time: unknown. The trial records both.

## Risks

| Risk | Handling |
|---|---|
| It costs more effort than it saves | the trial counts calls, blocks and refused quotes. The owner sees the numbers before S3 |
| An engine fault stops all work on an item | `repair`, then `switched_off` on the owner's word |
| A bad history commit fails CI until it is removed | rewrite the unmerged branch, on the owner's word |
| Agents skip the commands, since skills are instructions | the Stop hook compares the record with the history |
| Python is slow to start in the Stop hook | time is printed in T9. The limit is 20 seconds |
| A table change breaks a live item | change a table only while no other item is open, or make it accept every old move |
