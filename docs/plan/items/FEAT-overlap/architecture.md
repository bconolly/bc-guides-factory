# Architecture: overlap warning

Item: `FEAT-overlap`. Only what this item changes. Skill paths are under `template/.claude/skills/`.

## Words used

- **Item:** one feature or bug, with a folder in `docs/plan/items/` (`template/docs/parallel-items.md`).
- **Open item:** an item a branch picks, or one with an approval marker in `docs/plan/items/<id>/` on `origin/main`, whose `docs/plan/archive/<id>/` is not on `origin/main`.
- **Entry:** one file or folder an item plans or has changed.
- **Overlap:** two entries that are equal, or where one is a folder holding the other.

## Parts

| Part | Does | Does not |
|---|---|---|
| `build-slice/plan-slices.sh` | reads task tables: today the slice, now also the Files column | read git |
| `plan-approval/check-overlap.sh <id>` | finds open items, lists their entries, prints overlaps | fetch, write, or decide |
| `plan-approval`, `build-slice`, `close-feature` | fetch, run the script, ask the owner, record the answer | read other branches themselves |
| `template/docs/parallel-items.md` | holds the four-part rule | hold steps |

No data store, transactions or events. The gate, the hooks and `settings.json` do not change.

## One home for each rule

| Rule | Home | First task |
|---|---|---|
| Find a column by its header | a `column()` function in `PLAN_SLICES_AWK`, used by `read_slices` and the new reader | T1 |
| Read a Files cell | the same awk text in `plan-slices.sh` | T1 |
| Which item a marker names | `item_named` in `template/.claude/hooks/item-dir.sh:10-23` | reused in T2 |
| Fetch command, output meaning, card and record line | `plan-approval/SKILL.md` step 4. The other two skills point to it | T3 |
| The four-part rule | a new section in `parallel-items.md` | T3 |

## Reading the Files column (T1)

`read_slices` must give the same answers as before. Its two callers, `finding-stats.sh` and `observations.sh`, do not change.

The reader takes a plan as text and gives one tab-separated line per entry: `FILE <task> <path>`, `WORD <task> <word>` or `BAD <task>`.

- Read only tables under `## Slices and tasks`. Skip fenced code, the separator and the `(example)` row, as `check-owners.sh:14-30` does.
- A row whose number of cells differs from its header is `BAD`. So is every row of a table with no Files column.
- A task id that does not match `^[A-Za-z0-9._-]+$` is reported as its line number.
- A plan with no task row gives one `BAD` line for the whole plan.

Steps for one cell:

1. An empty cell or `n/a` is `BAD`. So is a space inside a backtick pair.
2. Drop the backticks. Expand `{a,b}` once. Nested or unclosed braces are `BAD`.
3. Split on spaces, commas and semicolons. Trim brackets and closing punctuation. Drop a leading `./`.
4. A word with a `/`, or with a `.` followed by a letter, is a path. Any other word is `WORD`.
5. A path with `..`, a leading `/`, or a character outside `A-Za-z0-9._/@+*?-` is `BAD`.
6. A path with `*` or `?` becomes the folder before the first wildcard. With no such folder it is `BAD`.
7. Over 200 entries, or no path and no usable `WORD`, is `BAD`.

`BAD` never drops the readable entries of the same cell.

## Finding open items (T2)

1. Refuse a bad id, a missing `docs/plan/items/`, a missing `origin/main` or a missing `HEAD`: exit 2 with the reason.
2. List `refs/heads/` and `refs/remotes/origin/` with their commit hashes. From here use only the hash.
3. Skip `origin/HEAD`, `main` itself, and a tip already in `origin/main`.
4. Read the item folders in the tip's tree, `docs/plan/items/*` and then `docs/plan/archive/*`. Leave out ids archived on `origin/main`.
5. Pick the item. On `item/<id>` it is `<id>`. On any other branch copy the markers' text into a temporary folder and call `item_named` on it. Copy only ordinary files whose id matches the id rule.
6. Skip the item being checked. Join a local and an `origin` branch of the same item.
7. Also read every open item with a marker on `origin/main` from `origin/main` itself. When a branch picked the same item, compare both plans, so an old or hostile branch cannot hide what `origin/main` plans. An item merged part way, or finished and not yet closed, is still open. An item on `origin/main` with no marker is not added. Accepted by the owner, 26/12/2026, msg: "Yes".
8. Label it `approved` when line 2 of its marker is the blob hash of its `plan.md` and line 3 is its id. Otherwise label it `not approved`.

## Listing and comparing (T2)

- Planned entries: the plan at the branch tip, from `items/<id>/`, or from `archive/<id>/` when closed. For the item being checked, use the working copy, because it may not be committed yet. Refuse a link. A plan over 1 MB is unreadable.
- A `WORD` counts only when it is a top-level name in `origin/main` or in either item's tip, such as `Makefile`. Otherwise it is ignored and never printed, so two plans adding the same new top-level name are not matched; the `NOT SEEN` line says so (accepted by the owner, 26/12/2026, msg: "Yes").
- Changed entries: `git diff-tree -r --no-renames --name-only -z` from the merge base with `origin/main` to the tip. With no merge base, as in a shallow clone, print `UNREADABLE: <id> (changed files)`.
- Leave out `docs/plan/` on both sides.
- Compare by exact name, then by walking up each entry's parent folders. Do not use a pattern engine or shell glob.
- Set `GIT_NO_LAZY_FETCH=1` and `GIT_OPTIONAL_LOCKS=0`.

## Output (T2)

```
OVERLAP: FEAT-b (approved, last commit 24/12/2026)
  same file: src/pay.rs (planned here, changed there)
  possible: src/ui/ (planned here), src/ui/menu.rs (planned there)
UNREADABLE: FEAT-c T3 (Files)
NOTE: new or shortened name: SKILL.md (FEAT-c T4)
NOT SEEN: uncommitted or unpushed work, forks, branches no marker names, new top-level names without an extension
OVERLAP CHECK: 1 item overlaps, 1 cell unreadable
```

- Exit 0: nothing to show. Exit 1: an overlap or something unreadable. Exit 2: `OVERLAP CHECK: could not run: <reason>`.
- `none found` appears only with exit 0. `NOT SEEN` is printed on 0 and 1.
- An entry both planned and changed says `planned and changed`.
- Print only ids, dates, fixed text and paths of `A-Za-z0-9._/@+-` up to 200 characters. For any other changed name print `a file whose name cannot be shown`, still counted as an overlap.
- The items and files are sorted, so branch and row order never matter.

## The skills (T3)

The fetch: `git fetch origin '+refs/heads/*:refs/remotes/origin/*'`. No prune: the used-id search in `bugfix` needs old branches. If it fails, say "other branches may be out of date" and go on.

**plan-approval**, item mode only, in step 4, which `bugfix` also runs:
1. Fetch, run the script and show its output as data.
2. For each overlapping item, ask on its own card: the files, the rule that fits, then wait or go ahead. An id starting `BUG-` is a bug fix. The owner can correct that.
3. Record the answer in the item's `progress.md`.
4. On wait, stop before step 5. Write no marker.
5. After the marker is written, offer one commit of `docs/plan/items/<id>` by path, and remind the owner to push. Do not offer it while `bugfix` step 10 says to commit nothing under the item's folder.

**build-slice** step 1, before the slice's first task: the same check. Ask only about an open item whose latest line is not `go ahead`. On wait, record it, delete the item's marker (`rm -f -- docs/plan/items/<id>/APPROVED`, alone), commit the item's folder by path after the link check so that switching branches cannot bring the marker back, ask the owner to push, and stop. When the wait ends the owner approves again.

**close-feature** step 1: the same check, asking about every overlap, `go ahead` ones too. If the other item is a bug fix, say it merges first.

If the script exits 2, show the reason, let the owner choose, and record the answer. Stop writes or deletes no marker. In an unattended run nobody can answer, so stop as the skill already does for an owner question.

### The record line

`overlap <other id> go ahead, <dd/mm/yyyy>: "<owner's words>"`, or `wait` in place of `go ahead`. One line each, below the table, with every `|` and line break in the words replaced by a space. The latest line for an item counts. After exit 2 there is no other id, so the line is `overlap check not run, go ahead, <dd/mm/yyyy>: "<owner's words>"`, or `stop`, and it is asked each time. If `progress.md` does not exist, create it with the header `| Task | Status | Turn | Verdicts |` and its separator, then a blank line.

By reading, no record check objects:
- `progress-check.sh:77` and `review-check.sh:22` read only lines starting with `|`.
- `close-check.sh:38` complains only about a line holding `|`.
- `check-deferred.sh:10` needs two `|` to count a line.

### After a wait

The first item merges. The second then brings in `main` before it is approved. `template/.claude/settings.json:113` denies the agent `git merge`, so the text is: the owner runs, in their own terminal in this folder, `git merge --no-edit refs/remotes/origin/main`. If it reports a conflict, the owner runs, in their own terminal in this folder, `git merge --abort`, and the agent stops and says so.

At the close, waiting means stopping before step 2. Once the other item is on `main`, `close-feature` "Two features closing together" already holds the steps, with the owner running the merge.

## What a builder must know

- `tests/template_test.sh:488` caps every `SKILL.md` at 60 lines. `build-slice/SKILL.md` is at 60 now, so add to its existing lines. `plan-approval` is at 34 and `close-feature` at 53.
- `tests/template_test.sh:1229-1249` rejects a denied command in a skill, except after the exact words "owner runs, in their own terminal in this folder, ".
- `tests/template_test.sh:834` keeps the item branch rule out of `README.md`. Add only a sentence and the existing link.
- `scripts/comment-ratchet.sh` gives a new script no comment lines, and `plan-slices.sh` has none to spare.
- `item-dir.sh` can be sourced: its last block runs only when it is called directly.
- `tests/run-all.sh` and each `template/.claude/` file need a row in `docs/harness-changes/FEAT-overlap.md`.
- Avoid associative arrays in the script, as `tests/hooks_test.sh:518` asks of `check-owners.sh`.

## How to run it

n/a

## Proof

`bash tests/overlap_test.sh`. It builds a throwaway repo with a local `origin`, two items and one shared file. The proof is its output.

## Slices

### S1 Overlap warning

- **FEAT-overlap-T1 Read the Files column.** The section above. Properties: generated paths written plain, backticked or braced give the same list. Any input ends in entries or `BAD`, never a crash. `finding-stats.sh` and `observations.sh` give the same output as before.
- **FEAT-overlap-T2 Overlap check.** The three T2 sections. One list of branch and marker cases runs through both `item_resolve` and the script, and the answers must agree. Properties: if A overlaps B then B overlaps A. Branch and row order never matter. Hostile names and plan text never reach the output. Files, refs and config are the same before and after. Record the time taken with 200 branches. If the task passes 400 lines, the changed files become T2b.
- **FEAT-overlap-T3 Ask, record and check again.** The skills section, the guide and the README sentence. An example test runs both record checks with `go ahead` and `wait` lines present, with and without task rows.
  After both reviews pass, the main session copies `build-slice/SKILL.md` byte for byte to the root `.claude/skills/build-slice/`, because `tests/template_test.sh:788` compares the two. Until then that one check fails, and the reviewers are told so.

Order: S50 with its switch, then P2, then T1, T2 and T3, one after another.

### Follow-up after the merge

**FEAT-overlap-T4 Real run [owner].** Two overlapping items in a real project. Record what was shown and how many warnings were useful (AC-11, deferred in `plan.md`). Not part of S1.

## CI, deployment and cost

CI runs `tests/overlap_test.sh` through `tests/run-all.sh`. No workflow change, no new dependency, not deployed. No paid service. The cost in agent tokens and CI minutes is not estimated.

## Checks left for the tasks

| Check | Task |
|---|---|
| Both record checks accept the new lines when run | T3 |
| Time taken with many branches | T2 |
| `GIT_NO_LAZY_FETCH` works in the git versions CI uses. An older git ignores it, and then a partial clone could fetch | T2 |
| A cloud session, and one whose git host is not `github.com`, can fetch every branch | T4, the follow-up |
