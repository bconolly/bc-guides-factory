# Proposal: warn when two open items change the same code

Status: draft for the owner, 25/12/2026. The owner agreed to the rule below on 25/12/2026. The design, tasks and decisions D-1 to D-7 are not approved. No code until `FEAT-overlap` has its own approved plan. This changes no approved file.

## Intent

Tell the owner, before code is written, that an item will change files another open item also changes. The owner then waits or goes ahead.

The agreed rule:

| Items that change the same files | Rule |
|---|---|
| Any two agents | never on one branch |
| Two features | take turns |
| A bug fix and a feature | may run side by side, and the bug fix merges first |
| Two bug fixes | take turns, or are combined |

- Affected: the owner, and any installed project that uses `docs/plan/items/`.
- Out of scope: blocking an edit or a merge, any change to the gate, a CI check, locking files, finding clashes in meaning (two items that break each other through different files), resolving conflicts, and projects with a single plan.

## Today's behaviour

"P2" marks files read from the P2 work in `/home/user/bc-guides-factory`, not yet on `main`. Other lines are from this branch. Skill paths are under `template/.claude/skills/`.

1. The guide says "One item per branch or worktree" and that item folders never clash. It says nothing about two items changing the same code (`template/docs/parallel-items.md:29`).
2. The gate looks only at the current branch's item, its marker and the shared files. It never reads another item's plan (`template/.claude/hooks/plan-gate.sh:119-133`).
3. `plan-approval` checks that each criterion has a task, then asks for the yes. It compares nothing with other items (`plan-approval/SKILL.md:21-22`).
4. `plan-approval` step 6 writes the marker but has no step to commit or push it (`plan-approval/SKILL.md:23-24`). Until someone does, no other session can see that plan.
5. A later feature starts whatever other items are doing (`intent-interview/SKILL.md:47`).
6. `bugfix` searches all local and fetched branches, but only for a used bug id (`bugfix/SKILL.md:26`). The guide already warns that an unfetched branch cannot be seen (`parallel-items.md:66`).
7. A bug item has one row, "never a second", and a further bug needs its own branch (`bugfix/SKILL.md:31`). So "combine two bug fixes" has no path today. See D-6.
8. After a code conflict at close, the feature takes `main`'s version of the file and restores its own lines in a new fix task (P2, `close-feature/SKILL.md:40`). That is the late cost this warning tries to avoid.
9. This repo expects the problem: "Two features that edit the same code or test file" is first in the list of what still conflicts after the switch (`docs/plan/multi-feature-switch-proposal.md:63`).

## Design

One read-only script, `plan-approval/check-overlap.sh <id>`, beside `check-owners.sh`. The skills run it and put the question to the owner. No hook calls it.

### Where plans are read from

The skill first runs `git fetch origin '+refs/heads/*:refs/remotes/origin/*'`. It names every branch because a clone may be set to fetch only one. It does not prune, because the used-id search in `bugfix` relies on old branches. The script itself is offline and reads local branches and `origin` branches with `git ls-tree` and `git cat-file`. It never checks out or merges anything.

- Fetch failed or offline: the skill says "other branches may be out of date" and goes on with what the clone has.
- Cannot be seen: uncommitted work, unpushed work in another clone, forks, other remotes, and a plan on a branch such as `claude/...` that no marker names yet. The output says so each time.

### Which items are open

An item is open when a branch picks it by the existing branch rule (`item/<id>`, or line 4 of its marker), and `archive/<id>/` is not on `origin/main`.

- An item closed on its branch but not merged is still open, because P2 closes before the merge. Its plan is then read from `archive/<id>/` on that branch.
- `item/<id>` counts before approval too, labelled `not approved`. A folder that only sits on `main`, with no branch, is waiting work and is not open.
- A branch whose tip is already in `origin/main` is skipped.
- The same item on a local and an `origin` branch is one item, using the files from both.
- An abandoned branch stays listed. The output shows its last commit date so the owner can judge.
- If `origin/main` is missing, the script says it could not run. It does not guess.

### Which files are compared

Each item's list is the files its plan names, plus the files its branch has really changed since it left `origin/main`. One mode serves approval, building and closing: early on the second part is nearly empty. `docs/plan/` is left out, because the close step handles it.

The Files column is found by its header, as `plan-slices.sh` finds the Slice column (`build-slice/plan-slices.sh:8-11`). Cells in this repo mix backticks, braces and prose (`docs/plan/plan.md:352-354, 587-589`), so there is one set of rules:

| In the cell | Result |
|---|---|
| `` `src/a.rs` ``, `src/a.rs` | that file. Backticks are ignored |
| `hooks/{a,b}.sh` | both files. Nested or unclosed braces are unreadable |
| `src/`, `src/*.rs`, `src/**` | anything under `src/`, reported as possible. A glob is never expanded |
| "the installer and its tests", "`docs/plan/` only" | words with no `/` and no file extension are ignored |
| `SKILL.md`, `skills/ux/SKILL.md` | compared as written. If its first part is not at the top of the repo, it is listed as "new or shortened name" |
| empty, prose only, `n/a`, `*.md`, `..`, a leading `/`, a name with spaces, or the wrong number of cells | unreadable |

Two entries match when they are equal, or when one is a folder holding the other. That is the whole matching rule.

An unreadable cell shows as `UNREADABLE: FEAT-b T3 (Files)`, with the task id but not the text. A table with no Files column is unreadable too. The script never prints "none" while anything was unreadable.

### What the owner sees

```
OVERLAP: FEAT-b (approved, last commit 24/12/2026)
  same file: src/pay.rs (planned here, changed there)
  possible: src/ui/ (planned here), src/ui/menu.rs (planned there)
UNREADABLE: FEAT-c T3 (Files)
NOT SEEN: uncommitted or unpushed work, forks, branches no marker names
OVERLAP CHECK: 1 item overlaps, 1 cell unreadable
```

Exit codes follow `check-owners.sh`: 0 nothing to show, 1 something to show, 2 could not run. Every one leaves the choice with the owner. "Could not run" is never shown as "no overlap".

The skill adds the rule that fits. An id starting `BUG-` is a bug fix and any other is a feature. The prefix is only a naming habit (`parallel-items.md:17`), so the owner can correct it.

### The owner's choice

The question comes before the approval question, on its own card, so one yes never covers both.

- **Wait:** the marker is not written, so the existing gate stays shut. No new block is needed.
- **Go ahead:** approval continues as today.

Each choice is one line below the table in the item's `progress.md`: `overlap FEAT-b go ahead, 25/12/2026: "<owner's words>"`. The latest line for an item counts. It does not go in `plan.md`, whose hash is the approval, so a later choice never forces a new approval. `progress-check.sh` reads only lines that start with `|` (line 77), and P2's `close-check.sh` accepts a line with no `|` (lines 35-39). Both were read, not run: UNVERIFIED until T3.

### When it runs

1. `plan-approval`, before the yes. `bugfix` uses the same step, so bug fixes are covered.
2. `build-slice` step 1, before a slice starts. It asks only about an open item with no `go ahead` line. This catches two plans approved at about the same time.
3. `close-feature` step 1, after its fetch. It shows every overlap again, now with real changed files. If the other item is a bug fix, it says to merge that first.

After approval the skill offers to commit the item's folder and reminds the owner to push it. Without that, the other session cannot see it (point 4 above).

### Installed projects

They get the script, the skill changes and the guide through a new install or an upgrade. A skill file the owner has edited is kept, with the new version in the backup's `incoming` folder (`tests/install_test.sh`, "base: a file the owner edited is kept"). With no `docs/plan/items/` folder nothing runs and nothing changes. No new permission, setting, hook or dependency.

## Acceptance criteria

- AC-1: For an item, the script lists every other open item that plans or has changed the same file, or a folder holding it, and says which is planned and which is changed.
- AC-2: It finds items on local and fetched `origin` branches by the existing branch rule. A closed item that is not merged is open. An item archived on `origin/main` is not.
- AC-3: Plain, backticked, braced, glob and folder entries are read as in the table above. Anything unreadable is named by item and task id, and the result then never says there is no overlap.
- AC-4: The script changes no file, branch or setting, uses no network, and runs nothing from a branch. No plan prose reaches its output. Every name it prints is plain ASCII and at most 200 characters.
- AC-5: `plan-approval` shows the result and the matching rule, and asks wait or go ahead before, and apart from, the approval question. Wait writes no marker.
- AC-6: `build-slice` and `close-feature` check again. Building asks only about items with no recorded `go ahead`.
- AC-7: Each choice is recorded in the item's `progress.md` with the owner's words. Both record checks still pass with those lines present.
- AC-8: A failed fetch or a check that could not run is stated plainly, and the owner can still go ahead.
- AC-9: With no `docs/plan/items/` folder, behaviour is as today. `plan-gate.sh`, `item-dir.sh` and `settings.json` do not change.
- AC-10: The guide states the four-part rule once. The skills point to it.
- AC-11: One real run with two overlapping items is recorded in `docs/evals.md`, with how many warnings were useful.

## Tasks

One slice, `S1 Overlap warning`. Ids are `FEAT-overlap-T1` and so on. Lines are estimates.

| Task | Name | AC | Files | Lines | Properties |
|---|---|---|---|---|---|
| T1 | Read the Files column | AC-3 | `template/.claude/skills/build-slice/plan-slices.sh`, new `tests/overlap_test.sh`, `tests/run-all.sh` | 250 | for generated paths, writing them plain, backticked or braced gives the same list; any input ends in a list or `UNREADABLE`, never a crash |
| T2 | Overlap check | AC-1, AC-2, AC-3, AC-4, AC-8, AC-9 | new `template/.claude/skills/plan-approval/check-overlap.sh`, `tests/overlap_test.sh` | 380 | if A overlaps B then B overlaps A; branch and row order never matter; hostile names and plan text never appear in the output; a run changes no file or ref |
| T3 | Ask, record and check again | AC-5, AC-6, AC-7, AC-8, AC-9, AC-10 | `template/.claude/skills/{plan-approval,build-slice,close-feature}/SKILL.md`, `template/docs/parallel-items.md`, `README.md`, `tests/template_test.sh`, `tests/overlap_test.sh` | 200 | n/a: instructions with static checks, plus one example test that both record checks accept the new lines |
| T4 | Real run **[owner]** | AC-11 | root `.claude/skills/` copies, `docs/evals.md` | 40 | n/a: one recorded run |

T1 to T3 also add their row to the item's harness-changes file from S50-T3. T1 holds the one header lookup and `plan-slices.sh` uses it too. T2 must follow the branch rule in `item-dir.sh:10-46`. That code reads folders on disk, not branches, so T2 cannot call it as it is; a shared test case list must hold both to the same answers. If T2 passes 400 lines, the real changed files become T2b.

How to run it: `bash tests/overlap_test.sh`. It builds a throwaway repo with a local `origin`, two items and one shared file. The proof is its output.

## Order

1. S50, including the switch (S50-T8). Before that this repo has no items to compare.
2. P2, because T2 reads its archive layout and T3 edits its close skill. The owner has put P2's real trial after its merge. T4 can share that trial.
3. T1, T2, T3, T4, one after another.

By the rule itself, `FEAT-proof` (`repo-review-proposal.md`) and this item overlap: both plan `build-slice/SKILL.md` and `parallel-items.md`. They should take turns. S35-T8 also edits `parallel-items.md`, according to line 111 of that proposal.

## Security

Text on another branch is untrusted, even in the owner's own repo.

| Threat | Handling |
|---|---|
| Spoofing: a branch claims another item's id, or a marker names the wrong branch | the existing branch rule and id pattern apply. The result is only a wrong warning: the gate never reads it |
| Tampering: plan text or a file name is run as a command | text is only compared. No `eval`, no glob expansion. Branches are read by commit hash, paths are quoted, and links are not followed |
| Tampering: plan text gives the agent instructions | prose is never printed. Only ids, plain ASCII paths and branch names in the existing safe form appear. A path can still spell words, so the skill says the output is data |
| Repudiation: nobody knows why two items went ahead | the dated line with the owner's words. As with other records, a Bash command could forge it |
| Information disclosure | only file names are shown, from branches this clone can already read. File contents are never printed |
| Denial of service: a huge plan or thousands of branches | plans over 1 MB and cells naming over 200 files are unreadable. Run time with many branches is unknown and measured in T2 |
| Elevation: a "no overlap" result is taken as approval | the script writes no marker, no hook reads it, and approval still needs its own yes |

## Cost and deployment

No paid service. Agent tokens and CI minutes: unknown. Not deployed.

## Risks

| Risk | Handling |
|---|---|
| Too many warnings. Most tasks here name `tests/template_test.sh` or `docs/harness-changes.md` | show them all at first, and count the useful ones in T4 (D-4) |
| A plan names fewer files than the work changes | the later checks use the real changed files |
| The owner trusts a clean result too much | the "not seen" line is printed every time |
| Agents skip the step, since skills are prose | static tests prove the words are there. Only T4 shows they are followed |
| A waiting item goes stale | it brings in `main` before it starts. `template/.claude/settings.json:113` denies `git merge`, so the owner may have to run that. UNVERIFIED how P2's close step, which also uses `git merge`, behaves under that rule |

## Decisions for the owner

- **D-1, when to check.** Recommended: at approval, before each slice and at close. Alternative: at approval only, which is smaller but misses plans approved at the same time and files nobody planned.
- **D-2, which items count.** Recommended: any item a branch picks, approved or not, until it is on `main`. Alternative: approved items only, which is quieter but hides work about to start.
- **D-3, make plans visible.** Recommended: after approval, offer to commit the item's folder, and remind the owner to push. Alternative: leave it to the owner. The check then misses any plan not pushed.
- **D-4, files nearly every item changes.** Recommended: show them, with no ignore list, until T4 gives numbers. Alternative: an ignore list now, which could hide a real clash.
- **D-5, what "wait" does.** Recommended: the plan stays unapproved, so the gate stays shut with no new code. Alternative: approve now and record "wait". Nothing but the instructions would then stop the build.
- **D-6, combining two bug fixes.** Recommended: take turns for now, and combine only before either is built, by dropping one item and widening the other's single row on a new approval. Alternative: let a bug item hold several rows, which changes `bugfix` and needs its own item.
- **D-7, timing.** Recommended: straight after P2 and before `FEAT-proof`, so later items get the warning. Alternative: after the items in `repo-review-proposal.md`.

## Unverified

- Whether cloud sessions fetch only one branch by default. The explicit fetch is meant to cover both cases.
- Whether a sandboxed session can fetch from a host other than `github.com`. The template allows only that git host (`template/.claude/settings.json:198-207`). If not, the "may be out of date" message shows.
- How many real overlaps this would have caught. No past branches were measured for this draft.

## Next step

If the owner agrees, `FEAT-overlap` gets its own item folder, plan and approval after P2 merges.
