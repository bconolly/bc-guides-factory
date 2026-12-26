# Proposal: bring the state machines back, one record per feature

Status: draft for the owner, 25/12/2026. Not an approved plan: no code follows from it, and it changes no approved file. D-1 to D-8 at the end need answers.

Paths are on `main` at `3b06a32`. `#169:` means the file in pull request #169 at `45a9dc8`. "P2 branch" means `template/.claude/skills/close-feature/`, which is not on `main` yet. Nothing was run for this draft. UNVERIFIED marks a guess, or a fact I was given and could not check.

## Short answer

- #169 should not be merged or rebased. It is built around one shared record, and that record is going away.
- One history file per feature does avoid the hard part, two branches adding to one hash chain, as long as one feature is built on one branch.
- No recorded problem in this repo would have been stopped by the engine. The more useful gap is smaller: in attended work, no script checks that all the code on a branch was reviewed.
- Recommendation: build that small check first (step 1, two tasks). Keep the per-feature engine (step 2, nine tasks) designed but not started, until step 1 or real use shows a need.

## Intent

From `docs/plan/intent.md:4`, confirmed 20/12/2026: illegal moves are impossible, quality is provable, and agents read a compact state instead of prose. S2 (AC-10, `docs/plan/ux.md:49`) adds the plan-approval and slice machines and moves the hooks onto the engine.

- Affected: the owner, and every session that builds in this repo. Installed projects do not get the engine: `scripts/fsm/` is not in `template/`.
- Out of scope: S3 and S4 (see Later work), unattended runs, and two features changing the same code, which has its own proposal (`FEAT-overlap`).

## Where things stand

| Fact | Source |
|---|---|
| S1 is on `main`: engine, task table, linter, tests | `scripts/fsm/`, `docs/machines/task.json`, `tests/fsm_test.sh` |
| Nothing uses it: no hook or skill calls it and no history file is committed | search of `template/.claude/` and `docs/plan/` |
| No owner acceptance or judge result for S1 was found, although AC-10 was to be planned "after the owner accepts S1" | `docs/plan/ux.md:49`; no such row in `docs/plan/progress.md` or `docs/evals.md` |
| #169 records its 18 tasks as done, plus one merge task. Most passed code review and closed on an owner acceptance of the security verdict | `#169:docs/plan/progress.md:86-105,126-127` |
| #169 is 453 commits behind, with 15 conflicting files, one failing CI run and no slice judge result | checked by the main session with git and the GitHub API, 25/12/2026 |
| The switch to one folder per feature (S50) is planned. `main` has no `docs/plan/items/` and no S50 progress row | `docs/plan/plan.md:578-589`, `docs/plan/progress.md` |

## What the engine assumes today

| # | Assumption | S1 on `main` | #169 | With one folder per feature |
|---|---|---|---|---|
| E1 | One history file | `scripts/fsm/fsm.py:51-52` | `fsm.py:66-67` | Every branch adds to the end of the same file, so every pair conflicts |
| E2 | One chain: rows numbered 1 to n, each holding the hash of the row before | `fsm.py:488-507` | `fsm.py:703-722` | Two branches both write row n+1. Joining them by hand fails `verify` |
| E3 | One database for each working folder, in the git directory | `fsm.py:224-234` | `fsm.py:382-392` | After a branch switch the database no longer matches the file, so `verify` fails (`fsm.py:638-644`). A fresh clone has no database and is refused (`fsm.py:90`) |
| E4 | One `docs/plan/progress.md`, written whole | `fsm.py:767-780`, `:797` | `fsm.py:68`, `:1053-1060`, `:1376-1386` | Writes the wrong file, and drops every line the engine does not know (below) |
| E5 | Only root files may change after a review | not built | `fsm.py:258` | Must be the feature's own files |
| E6 | One plan approval item, called `plan` | not built | `hooks/plan-gate.sh:172`, `:197` | #169 half handles features (`:199`), but only on `item/<id>` branches (`:140-142`). `main` also accepts a branch named in the marker (`template/.claude/hooks/item-dir.sh:36-41`) |
| E7 | The Stop hooks read the root record | n/a | `hooks/progress-check.sh:21`, `hooks/review-check.sh:10` | `main` already finds the feature's record with `item-dir.sh` |
| E8 | The engine is on when `docs/machines/task.json` exists | n/a | `hooks/fsm-mode.sh:2-6` | That file is already on `main`, so copying in the hooks would switch the engine on for every branch at once |

**E4 matters most.** #169 rebuilds the whole file from rows it can parse. These legal lines would be refused or lost:

- `accepted with open criteria: AC-157` (`docs/plan/progress.md:179`): the slice row pattern allows no spaces in the state (`#169:fsm.py:1103`).
- A slice judged more than once, such as S33 (`docs/plan/progress.md:154,167,168`): a repeated slice id is refused (`#169:fsm.py:1197-1198`).
- `<task id> removed by owner: "..."` and `repro-before:` lines: text outside the table is skipped on import (`#169:fsm.py:1193-1194`). P2's close check reads both (P2 branch, `close-check.sh:77-81`).
- `accepted, justicar skipped`, which P2 writes (P2 branch, `SKILL.md:16`).

So #169's cut-over would refuse the record now on `main`.

## What is already covered

| Need | Covered by | What the engine would still add |
|---|---|---|
| Two features' records do not conflict | the layout (`template/docs/parallel-items.md:29`); S50-T5 tests it | nothing |
| Row shape, both PASS or an owner quote, turn 4 needs a quote | `template/.claude/hooks/progress-check.sh:94-104` | nothing |
| A task cannot vanish, lose turns or leave `done` | the same hook, `:108-115`, from the last clean stop | a committed record instead of a local file |
| Built but not reviewed | `review-check.sh:21-27` | nothing |
| Plan approval and stale plans | `plan-gate.sh:128-133`; S50-T1 protects the item files | who, when and the owner's words. The marker already holds the date and hash |
| A finished feature: tasks done, findings settled, markers match | P2 branch, `close-check.sh:59-141` | nothing |
| Slices accepted, skipped or passed | P2 branch, `SKILL.md:16`: prose, not the script | a scripted check |
| Each step happens in order | nothing. The hook says it is left out on purpose (`progress-check.sh:11-12`) | **yes** |
| The turn is counted, not typed | nothing | **yes** |
| Both reviewers saw the same commit, and it is the current one | prose (`build-slice/SKILL.md:36-37`) | **yes**, at the moment of the move only |
| All code on the branch was reviewed | unattended runs only (`capabilities/autonomous/check.sh:49-79`) | no: it does not see a commit made after the last task closes |

**How far to trust it.** The caller types its own role, so the engine catches mistakes, not a session that reports a review that never happened (`docs/plan/security.md:21`).

**What the evidence says.** None of the 12 rows under "Reviewer misses" in `docs/evals.md` (lines 202 to 213) is about a skipped or out-of-order step. Unreviewed commits are not on that list either, so step 1 closes a gap found by reading, not one seen in use.

## Options

| | Option | For | Against |
|---|---|---|---|
| A | Drop it: close #169 and remove S1 | least to maintain, and one CI job fewer | gives up an intent you confirmed, and leaves the review gap |
| B | **Step 1 only: check that every commit was reviewed (recommended now)** | two tasks. Uses rows that already exist and changes no hook | does not check step order or keep a history |
| C | Step 2: one engine record per feature, tasks only | order, counted turns and a history, without E1 to E8 | nine tasks, and about seven commands for each task with one review turn. No recorded problem needs it yet |
| D | Rebase #169 as it is | the code exists and was reviewed | fights the new layout (E1 to E8), 15 conflicts, and loses record lines |

**Recommendation: B now, with C kept as a ready design.** Start C if either happens in the first three features built the new way: a step is skipped or recorded out of order, or you need a history that the rows and git cannot give.

## Step 1: `FEAT-reviewed` (recommended)

A script reads a feature's `progress.md` and the branch's commits. Each commit must sit inside the `base..head` range of a `done` row, or touch only `docs/plan/` or `docs/evals.md`. A merge commit counts only for lines that match neither parent. It reuses the row reading and safe git calls behind `reviewed-head`, moved to one shared place, so the rule is not written twice.

- AC-1: The script fails and names each commit on the branch that no `done` row covers and that touches anything else.
- AC-2: It fails when a `done` row's base or head is not a commit in the branch's history, or the head is not after the base.
- AC-3: `build-slice` runs it before a slice ends and `close-check.sh` runs it before a close. A failure stops both.
- AC-4: The unattended `reviewed-head` check gives the same answers as before.

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| FEAT-reviewed-T1 | Reviewed commits check | AC-1, AC-2, AC-4 | new `template/.claude/skills/build-slice/check-reviewed.sh`, `capabilities/autonomous/check.sh`, a new test suite, `tests/run-all.sh`, harness row | 320 | for generated histories, the commits reported are exactly those outside every reviewed range that touch code. Running it changes no file |
| FEAT-reviewed-T2 | Use it at slice end and close | AC-3 | `build-slice/SKILL.md` (one line), `close-feature/close-check.sh`, `tests/close_feature_test.sh`, harness row | 120 | n/a: two calls, covered by examples |

Limits: base and head are typed by the agent. A squash or rebase loses the reviewed commits, so the check must run before the merge. Whether unattended code may call a script under `template/.claude/` needs checking in its architecture step: UNVERIFIED.

## Step 2: `FEAT-engine` (design only, not recommended yet)

### Does one chain per feature avoid the hard part?

Yes, for normal work. The branch rule is one feature per branch (`parallel-items.md:27-29`), so only one branch adds to a chain, and merging `main` brings in other features' files without touching this one. Four cases remain:

| Case | Handling |
|---|---|
| Two branches build the same feature. This is possible, because `item/<id>` and a branch named in the marker can both reach it | Git reports a conflict. Keep one side whole and redo the other side's moves on the owner's word. Never join the two: `verify` refuses it |
| The folder moves to the archive at close, or back again | The file moves unchanged. The first hash includes the feature id, so a chain copied to another feature is refused |
| A pull request creates the whole chain, so its base has no earlier copy | `verify --base` then compares with an empty file and proves nothing (`fsm.py:599-616`). Instead, CI walks the commits: each older version of the file must be the start of the next one |
| A table changes after a feature closes | Archived chains are checked for hashes only. Live chains are replayed against the current table |

A force push can still replace the whole branch, chain included.

### Design

- **On only when asked.** A feature uses the engine when its folder holds `fsm-history.jsonl`. Every other branch behaves as today. This replaces E8.
- **One resolver.** The engine gets the folder from `item-dir.sh`, and refuses to run anywhere but on a feature's branch.
- **The file is the store.** Drop SQLite. A lock and an atomic rename give the same "all or nothing" write, and E3 goes away. This changes your 20/12/2026 decision (`intent.md:19`), so it is D-4.
- **It writes only its own rows.** The engine updates one task's row in place and adds new rows at the end of the table. Slice rows, notes and `repro-` lines stay byte for byte. `check` compares only task rows. This fixes E4.
- **One hook changes.** `progress-check.sh` runs `fsm.sh check` when the history file is there, and blocks if the engine is missing, fails or is too slow. `plan-gate.sh` and `review-check.sh` do not change.

### Keep, adapt or drop

| Part of #169 | Verdict | Why |
|---|---|---|
| Move rules, roles, turn counting, hash chain (S1) | keep | they do not depend on the layout |
| Head checks through git (S2-T4) | adapt | the allowed files become the feature's own (E5) |
| `closed:` and `cause:` fields (S2-T14) | keep | a `done` row needs them |
| Stop hook helper and time limit (S2-T9, T16) | adapt | new on switch, one hook only |
| `engine-mode.md` (S2-T11) | adapt | shorter, with one pointer from `build-slice` |
| Table guard (S2-T3) | adapt | add the tables and engine to the guarded paths. Leave the finer comparison to S3 |
| Import, and taking in another branch's rows (S1-T5, S2-T8, T17, T18) | drop | a feature starts empty, old records stay in the archive, and one chain has one writer |
| Plan-approval machine and gate changes (S2-T5, T10, T15) | drop | repeats the marker, hash and code owner rules in the riskiest hook |
| Slice machine (S2-T6) | drop for now | `justicar`, the hook and the close step cover it |
| Shared secret patterns (S2-T2) | separate | useful alone, but it changes both installers. Stays as findings S1-T2-code-6 and S1-T2-sec-3 |
| Separate CI job (S2-T13) | done | already on `main` (`.github/workflows/test.yml:42-49`) |

### Criteria

- AC-1: In a feature with a history file, an illegal move, a wrong role or a wrong turn is refused and changes nothing.
- AC-2: The engine reads and writes only the current feature's folder. Two feature branches that both record moves merge in either order with no conflict, and both chains still verify.
- AC-3: An edited, removed, reordered or joined chain, or one copied from another feature, fails `verify`.
- AC-4: Every line of `progress.md` that is not an engine task row survives each move unchanged.
- AC-5: A reviewed head must be the current commit. `done` is refused if anything but the feature's record changed since.
- AC-6: With a history file, the Stop hook blocks on a hand-edited task row, or a missing, failing or slow engine. Without one, every existing hook check gives the same answer.
- AC-7: CI fails when a committed history file is rewritten, shortened or deleted. A move to the archive passes.
- AC-8: One real feature is built with it, and its extra commands, blocks and cost are recorded.

These replace AC-10.1 to AC-10.7 of #169. AC-1 to AC-3, AC-6, AC-7 and AC-9 in `docs/plan/ux.md` stay. AC-4 (rebuild) and AC-8 (import) there would be retired, and AC-5 would cover task rows only.

### Tasks

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| FEAT-engine-T1 | Remove the import | none: makes room | `scripts/fsm/fsm.py`, `tests/fsm_test.sh`. Closes S1-T5-code-7, sec-2 and sec-3 | 300, mostly removed | n/a: removal; the existing properties still pass |
| FEAT-engine-T2 | File store | AC-2, AC-3 | new `scripts/fsm/store.py`, tests | 320 | any single edit, removal, reorder, join or change of id fails. A stopped write leaves the old file whole |
| FEAT-engine-T3 | Reads use the file | AC-2, AC-3 | `fsm.py`, tests | 300 | the same moves give the same state as before |
| FEAT-engine-T4 | Writes use the file, SQLite goes | AC-1, AC-2 | `fsm.py`, tests | 380 | random walks never leave the table. A refused move changes no byte |
| FEAT-engine-T5 | Head checks | AC-5 | `fsm.py`, `docs/machines/task.json`, tests | 260 | a head that is not the current commit is always refused. A git failure refuses |
| FEAT-engine-T6 | Rows in place, and `check` | AC-4 | `fsm.py`, tests | 350 | for generated records, only the moved task's row differs, and `progress-check.sh` accepts the result |
| FEAT-engine-T7 | Stop hook | AC-6 | `template/.claude/hooks/progress-check.sh`, new `fsm-mode.sh`, `tests/hooks_test.sh`, harness row | 220 | with no history file, the hook's output is the same as before for generated records |
| FEAT-engine-T8 | Histories only grow, and guide | AC-2, AC-3, AC-7 | new suite in `tests/`, `tests/run-all.sh`, `tests/harness_guard_test.sh` (paths), `build-slice/engine-mode.md` and one pointer, harness row | 300 | for generated commit histories, it passes exactly when each version starts with the one before |
| FEAT-engine-T9 | Trial on one feature **[owner]** | AC-8 | `docs/evals.md` | 20 | n/a |

If T4 or T8 passes 400 lines, split it and keep the id with a letter.

## Order, and landing beside other features

1. P2 merges, then S50, which creates the feature folders. Both proposals need them.
2. `FEAT-reviewed`. T2 edits `close-check.sh`, so it must follow P2.
3. Build three features. Then you decide on `FEAT-engine`.
4. `FEAT-engine` T1 to T6 touch only the engine, its table and its tests, which no other plan I read changes. T7 and T8 touch shared files, so they go last and in quick order.

Shared files drop from #169's 15 conflicting files to `progress-check.sh`, `build-slice/SKILL.md`, `tests/run-all.sh`, `tests/hooks_test.sh` and `tests/harness_guard_test.sh`. S50-T2 and S50-T3 change that guard, so T8 waits for them. `FEAT-proof` and S35-T8 also edit `build-slice` (`docs/plan/repo-review-proposal.md:96,111`); whichever merges second updates to match. Merging changes no behaviour, because no feature has a history file until one asks for it. The root `.claude/` copies still come only through your upgrade. To undo, delete the trial feature's history file in a reviewed commit.

## Security

For `FEAT-reviewed`:

| Threat | Handling |
|---|---|
| Tampering: unreviewed code is added after a review | AC-1 names the commit |
| Spoofing: a wider base or head is typed to cover a commit | not prevented. Both must be real commits in the history, and you see the row in the pull request |
| Tampering: code hidden in a merge commit | lines that match neither parent need review |
| Tampering: git settings or replace refs change what is read | the safe git wrapper already used by the checks |

For `FEAT-engine`:

| Threat | Handling |
|---|---|
| Spoofing: a session types another role | accepted on 20/12/2026 (`security.md:21`). Your own yes stays the real guard |
| Tampering: a chain is edited and re-hashed | caught by AC-7 once an earlier version is committed. A force push is not caught |
| Tampering: a chain is copied from another feature | the feature id is in the first hash |
| Elevation: deleting the history file turns the check off | CI fails (AC-7). The local hook cannot see it |
| Elevation: the engine is edited so `check` passes | `scripts/fsm/` and `docs/machines/` become guarded paths with a reasoned row. They have no code owner today (`.github/CODEOWNERS`) |
| Elevation: the engine is missing or hangs | the hook blocks, with a time limit |
| Information disclosure: a secret in a note or quote | the existing refusal of token-shaped text stays |
| Denial of service: a lock is left behind | a system lock ends with its process |

## Risks

| Risk | Handling |
|---|---|
| The engine costs more than it saves | the trial measures it. It starts only on D-1 |
| Owner quotes are refused: 200 plain characters is the limit, and a curly quote fails (`fsm.py:67-68`) | the session asks for a shorter reply, as #169 does. The trial counts how often |
| One bad history commit fails CI for good | rewrite the branch before merging, on your word |
| A table change breaks a live feature's chain | change tables only while no live feature has a chain |
| S1 stays on `main` unused | it costs one CI job. D-3 |

## What happens to #169

1. Close it without merging, with a comment that links here. Keep its branch, so the code and its reviews can still be read.
2. Do not carry over its history file. Its 214 rows describe a record that is moving to the archive.
3. Its deferred list is on its branch only. If `FEAT-engine` starts, its architecture step reads the open rows about kept parts. Rows about dropped parts end with it.
4. Nothing copied from it counts as reviewed. Each part goes through both reviewers again.

## Later work

- **S3, diagrams (AC-11).** Only worth doing if step 2 goes ahead. With one table it is one small task: draw it, and fail CI if the drawing differs. The finer table comparison and the guard replay that #169 left to S3 go here too.
- **S4, guidance for other projects (AC-12).** Needs no engine. A short addition to `tdd`: write the table of allowed moves first, then test every state with every event. It could be done at any time as its own feature.

## Cost

No paid service and no new package. Agent tokens and CI time: unknown. Line counts are my estimates, UNVERIFIED.

## Decisions for the owner

- **D-1, how much to build.** Recommended: step 1 now, and step 2 only after three features show a need. Others: step 2 as well, or neither.
- **D-2, close #169.** Recommended: yes, unmerged, with its branch kept.
- **D-3, S1 on `main` meanwhile.** Recommended: leave it, and decide with step 2. Removing it saves a CI job but throws away tested code you may want.
- **D-4, SQLite (only if step 2 goes ahead).** Recommended: drop it and use the file alone. This reverses your 20/12/2026 choice. Keeping it means a rebuild after every clone and branch switch.
- **D-5, plan-approval machine.** Recommended: drop it for good. The marker already does the job.
- **D-6, slice machine.** Recommended: leave it out until the trial shows a gap.
- **D-7, which feature tries the engine.** Recommended: a small one that changes no hook or installer, chosen when step 2 starts.
- **D-8, S4 guidance.** Recommended: separate it from the engine and add it to the backlog as its own small feature.

## Next step

After your answers, each feature you choose gets its own folder with architecture, security and plan files, and its own approval, before any code.
