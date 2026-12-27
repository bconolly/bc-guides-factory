# Architecture

Item `FEAT-cloud-merge`. Only what this item changes. Read with `docs/plan/architecture.md`. Skill paths are under `template/.claude/skills/`. Git behaviour marked "tried" was seen in a throwaway repo on 26/12/2026 (git 2.43.0).

**Builds only after `FEAT-overlap` merges.** Its T3 changes the same `close-feature/SKILL.md`, `parallel-items.md` and `tests/template_test.sh`. Re-read all three before T5.

## Parts

| Part | Does | Does not |
|---|---|---|
| `close-feature/merge-main.sh` (new) | checks, fetches, opens the merge, removes the root marker, backs out | commit, push, resolve conflicts or approve |
| `close-feature/SKILL.md` | runs it, asks the owner, resolves conflicts | hold any of the checks |
| `settings.unattended.json` | denies the script | change any other rule |

No data store, transactions, events or tiers. `template/.claude/settings.json` and the plan gate do not change. `item-dir.sh` gains one value, the number of matches `item_named` found; what it answers to the gate stays the same (owner, 26/12/2026).

**A guard rail, not a fence.** An agent can already run `git pull` and get the same merge with no checks.

## One home for each rule

| Rule | Home | First task |
|---|---|---|
| Which item a branch belongs to | `item_resolve` and `item_named` in `.claude/hooks/item-dir.sh` | reused in T1 |
| No links in the plan folders | `plan-approval/check-links.sh`, with `--root` and `--archive` | reused in T1 |
| Refusals and exit codes | `merge-main.sh` | T1 |
| How git is called (hooks and settings off) | one function in `merge-main.sh` | T1 |
| What to do on each exit code | `close-feature/SKILL.md`, "Two features closing together" step 1 | T5 |

## The script

### Arguments

None, or exactly `--back-out`. It runs only from the project root, as `check-links.sh` does. It clears `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and git's other location variables. It loads `item-dir.sh` the way `close-check.sh` does: drop any function of the same name, load, check they exist, else refuse.

The whole script sits in one function called on its last line, because the merge can replace the script file while it runs.

### Finding the item

1. `item_resolve`. State `item` is a live item: go on. State `legacy` is refused.
2. A link in the way, or two live matches, is refused here, before the archive is looked at.
3. Otherwise the item may be archived already, which is the usual case when a second feature has closed. Call `item_named` on `docs/plan/archive`. It matches marker line 4 with the branch. `plan-approval` step 6 writes line 4 on `item/<id>` branches too, so one call covers both kinds of branch.
4. No match is refused. So are two matches, which happen when a branch name is used again. The guide already says never to do that.

### Refusals, in this order (exit 2)

1. An unknown argument, not the project root, or `item-dir.sh` does not load.
2. No repository, no branch checked out, or the branch is `main` or `master`.
3. `check-links.sh --root` or `--archive` fails.
4. The branch has no item.
5. A merge, rebase, cherry-pick, revert or patch is already open.
6. There are uncommitted or untracked files. `docs/plan/.progress-seen*` is left out of this check: `template/.gitignore` ignores it, but a project with its own `.gitignore` may not, and the progress hook writes it all the time.
7. `branch.<name>.mergeOptions` is set, which can change how the merge is done (tried: `-s ours` dropped `main`'s change with no warning).
8. The fetch fails, `origin` has no `main`, or the history is still partial afterwards. Adds the `OWNER TERMINAL` line.
9. The branch and `main` share no history.
10. A file that `main` adds is already here as an ignored file. Git overwrites it without asking, and backing out deletes it (tried).
11. A file or folder that `main` changes cannot be written, as in the local sandbox. Adds the `OWNER TERMINAL` line. This tests every changed path, not a fixed list, and is the same test in a cloud session.

After the fetch, a branch that already holds `main` exits 3, before checks 9 to 11. The script also refuses, before anything changes: git older than 2.38, a folder rename that git cannot settle, a file that `main` changes but git has been told to ignore edits to (assume-unchanged or skip-worktree), and an `APPROVED` that git does not track. A merge driver set up in the local git settings can still keep one side silently, which is within the accepted settings limit.

A refusal after the fetch can leave newly fetched history. That changes no branch or file.

### Fetching

- Normal copy: `git fetch` of `+refs/heads/main:refs/remotes/origin/main` only. No tags, submodules or pruning. The terminal password prompt is off. A saved-password helper may still open its own prompt (owner, 27/12/2026: "Allow helpers").
- Partial copy, as in a cloud session: `git fetch --unshallow` with every branch, because fetching `main` alone can leave the item's own branch partial. Tried from a cloud session on this repo with an unpushed branch: it worked.
- Then read the full commit id once and use the id from there on.

### Merging

1. `git merge --no-ff --no-commit -m "Merge origin/main <id> into <branch>" <id>`, with git hooks, `fsmonitor`, remembered conflict answers and autostash off, and `pull.twohead` set to `ort`. That setting could otherwise choose a method that drops `main`'s changes (tried: `ours` did, and `ort` on the command line put it right).
2. Check that exactly one `MERGE_HEAD` exists and that it is that id.
3. `git rm` the root `docs/plan/APPROVED`, and check it is gone from the index and the disk. A missing one is fine.
4. Count the conflicts now, so a conflict in the marker alone is not counted.

| Exit | Meaning | State |
|---|---|---|
| 0 | merge open, no conflicts; or backed out | `APPROVED` removed; or as before the merge |
| 1 | merge open, with conflicts | `APPROVED` removed |
| 2 | refused | branch, index and files unchanged |
| 3 | already holds `main` | unchanged, `APPROVED` still valid |
| 4 | failed part-way | the output says whether a merge is open and whether `APPROVED` is there |

A run that is cut off gives another code. The skill treats every other code as 4.

### Backing out

`--back-out` needs one open merge whose commit is in `origin`'s `main` as last fetched, else exit 2. Then `git merge --abort`. If git refuses because a file was edited after it was staged, exit 4, nothing changed: stage the file and try again. It needs no item match, because it can only undo.

It throws away conflict work, so it is not pre-approved and the skill asks the owner first. The script cannot check that yes.

## `APPROVED` and the item's state

| Item | After the merge | Way on (already in the skill) |
|---|---|---|
| Archived, closed or part closed | gate shut | commit the merge, fold again, new yes, steps 5 and 6 |
| Not archived | gate shut: its own marker is not enough without the root one | commit the merge, then close from step 1 |
| Either, with a code conflict | gate shut | the shared-files yes, then Moving it back and the fix row |

`close-feature` already settles when the gate opens for a code fix, so this item adds nothing there.

## Changes to `close-feature/SKILL.md` (T5)

The file is 53 lines, the limit is 60, and `FEAT-overlap` adds to it first. This item adds at most 2 lines.

1. **Header.** Add `allowed-tools: Bash(bash .claude/skills/close-feature/merge-main.sh)`. No wildcard and no `--back-out`.
2. **"Two features closing together", step 1.** Replace from "Run `git fetch origin`" up to "Never merge another way." The sentence "Go on only if `git rev-parse -q --verify MERGE_HEAD` prints exactly..." stays, for both routes. The new text says:
   - The owner approved this script as the one way to bring `main` in. Run `bash .claude/skills/close-feature/merge-main.sh` exactly so, on its own. Never merge another way.
   - In an unattended run, stop here.
   - 0 or 1: go on. 3: `main` has not moved, so carry on where you were. 2: show the reason, and put right only your own uncommitted work. 4 or any other code: show the output and stop.
   - If Claude Code asks, the owner allows it once. If it refuses, stop and say so. The owner can type `/close-feature` again, and you come back to this step.
   - If Auto mode blocks it, stop and say so. Never try another spelling.
   - Only on `OWNER TERMINAL`: in a cloud session the owner has no terminal in this folder: stop and say this step needs a local session. Else the owner fetches and runs today's merge command in their own terminal.
   - To back out, ask the owner. On their yes, run the script with `--back-out`. If that fails and the output names a step, the agent does that step and runs it again. If it still fails, a cloud session says it needs a local session, and on a local computer the owner runs the abort in their own terminal.
3. **Step 2.** `git rm -f -- docs/plan/APPROVED` becomes `git rm -f --ignore-unmatch -- docs/plan/APPROVED && [ ! -e docs/plan/APPROVED ]`. Today's command fails when the script has removed the file already.
4. **The code conflict paragraph.** "or backs out with the abort in step 1" becomes "or backs out as in step 1".

**Why a refusal can happen.** The documentation says "the grant clears when you send a message after the turn that invokes the skill ends", and "the classifier can block a Bash or PowerShell command listed in `allowed-tools`" ([skills](https://code.claude.com/docs/en/skills)). Closing has several owner answers, so a typed reply can end the pre-approval before this step. Typing `/close-feature` again gives it back. A live item then repeats step 1 of the skill, and an archived one goes through Resuming.

## Checks in `tests/template_test.sh` that change (T5)

| Line today | Change |
|---|---|
| 1132 | the text "or backs out with the abort in step 1" follows the new wording. The cloud sentence keeps its exact words, so that part stays |
| 1191, in `cl_resolve` | looks for the new `git rm` command, and runs it both with the marker there and with it gone |

Kept as they are: 1130, 1131, 1133, 1134, 1184 (the terminal command is still in the skill) and 1277 (no denied command). New checks cover the exact header line, no wildcard, each exit code, the refusal wording and `--back-out` after a yes. Each changed or added check is covered by a row in `docs/harness-changes/FEAT-cloud-merge.md`. No check is removed.

## Other tests

- `tests/two_features_test.sh:189-223`: keep today's merge check, abort it, give the repo a local `origin`, then run the script, back out, run it again and go on with the scenario.
- `tests/template_test.sh:767` needs every template script to match the root copy. So T1 to T3 each end with an exact copy of the script to `.claude/skills/close-feature/`, made by the main session after both reviews pass (owner, 26/12/2026: "Yes, exact copies only"). Until then that one check fails, and the reviewers are told so. Line 769 needs the same for `docs/parallel-items.md` in T5.
- `tests/harness_guard_test.sh` already covers all of `template/.claude` and `capabilities/autonomous`. The guard does not change.

## Unattended runs (T4)

These runs refuse anything not on their allow list. `allowed-tools` in a loaded skill may add to that list there: UNVERIFIED. A deny wins over an allow, so T4 adds `Bash(bash .claude/skills/close-feature/merge-main.sh*)`, and **T4 lands before T5** adds the header. The runs also have no network and cannot write to `.claude`.

## How to run it

n/a

## Proof

`bash tests/merge_main_test.sh` and `bash tests/two_features_test.sh`. The proof is their output.

## Slices and tasks

No app, so no walking skeleton. Build in order. Line counts are estimates and include tests and root copies. Every task adds its rows to `docs/harness-changes/FEAT-cloud-merge.md` (new in T1).

- **S1 The script**: T1 to T4.
- **S2 The skill uses it**: T5 and T6.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-cloud-merge-T1 | Checks before anything changes | S1 | AC-2, AC-4 | `template/.claude/skills/close-feature/merge-main.sh` (new), `.claude/skills/close-feature/merge-main.sh` (new, exact copy), `template/.claude/hooks/item-dir.sh` (reports how many live items matched), `.claude/hooks/item-dir.sh` (exact copy), `tests/merge_main_test.sh` (new), `tests/run-all.sh`, `docs/harness-changes/FEAT-cloud-merge.md` (new) | 340 | for generated branches and markers, an item is found exactly when `item-dir.sh` finds one live or archived; every refusal leaves the branch, index and files the same |
| FEAT-cloud-merge-T2 | Fetch and merge | S1 | AC-1, AC-2, AC-3, AC-5, AC-6, AC-7 | the same script, copy and test, `tests/run-all.sh` (measured weight), `docs/harness-changes/FEAT-cloud-merge.md` | 380 | for generated histories, exit 0 or 1 means that exact commit is open with no `APPROVED`, exit 2 or 3 changes no file, and hostile names never reach the output |
| FEAT-cloud-merge-T3 | Back out | S1 | AC-6, AC-8 | the same script, copy and test, `docs/harness-changes/FEAT-cloud-merge.md` | 170 | for generated conflicts, merge then back out gives the starting state |
| FEAT-cloud-merge-T4 | Unattended stays shut | S1 | AC-11 | `capabilities/autonomous/settings.unattended.json`, `capabilities/autonomous/README.md`, `tests/autonomous_settings_test.sh`, `tests/fixtures/gate-tests.txt` (pins the new check), `docs/harness-changes/FEAT-cloud-merge.md` | 40 | n/a: static list |
| FEAT-cloud-merge-T5 | Skill and guides | S2 | AC-9, AC-10 | `template/.claude/skills/close-feature/SKILL.md`, `template/docs/parallel-items.md`, `docs/parallel-items.md` (exact copy), `template/docs/bash-sandbox.md`, `README.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-cloud-merge.md` | 170 | n/a: instructions with static checks |
| FEAT-cloud-merge-T6 | Two features through the script | S2 | AC-5, AC-8, AC-12 | `tests/two_features_test.sh`, `docs/harness-changes/FEAT-cloud-merge.md` | 90 | n/a: one scripted scenario |

AC-13 is a follow-up after this item merges, not a task here (owner, 26/12/2026): the owner upgrades the root copy, then one real cloud close is recorded in `docs/evals.md`.

If T2 passes 400 lines, checks 9 to 11 become T2b.

## What the guides say (T5)

- `parallel-items.md`, "Closing an item": closing works in a cloud session. Taking turns makes conflicts rarer. Close in a session opened on this one repository, because in a cloud thread inside a claude.ai project the settings and plan gate do not load.
- `parallel-items.md`: what still needs the owner's terminal. Undoing a merge after it is committed, an `OWNER TERMINAL` refusal, and a project whose main branch is not called `main` (its owner also changes the command there).
- `bash-sandbox.md`: `git pull` can merge and no rule stops it. It is left open on purpose, because a deny would also block `git pull --ff-only`.
- `README.md` line 105: closing also works from a cloud session. No branch rules there, because `tests/template_test.sh:844` refuses them.

## Not covered

`FEAT-overlap` tells the owner to run `git merge --no-edit origin/main` after a wait, before the item is approved. That also needs a terminal. This script refuses a `claude/...` branch with no marker, so that step still stops in a cloud session. The owner chose a later item for it, 26/12/2026.

## Checks left for the tasks

| Check | Task |
|---|---|
| In the local sandbox, does the clean check see stray files, and does the write test notice a protected path? | T2 |
| Does the pre-approval work in the cloud app's own chat? The trial used the command line | AC-13 follow-up |

## CI, deployment and cost

`tests/merge_main_test.sh` joins the list in `tests/run-all.sh`, with a shard weight measured in T2. No workflow change and no new dependency. Not deployed: installed projects get it when they upgrade. No paid service. Agent tokens and CI minutes: unknown.
