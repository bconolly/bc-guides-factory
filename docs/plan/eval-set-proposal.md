# Proposed eval-set changes (draft, 15/12/2026)

Status: proposal only, with BC's answers to the open questions recorded (15/12/2026). Nothing under `.claude/` or `docs/` (other than this file) has been edited. `eval-set` says the owner edits `.claude/` files by hand, so this is for BC to approve and apply.

Source for the method: https://code.claude.com/docs/en/eval-builder (recall and noise measured separately, repeated runs, variance check before accepting a change, holdout). Anything marked **Decision** is mine, not from the page.

## Why

Today `eval-set` tests the builder (ET-1 to ET-3, script-graded replays). Nothing tests `code-reviewer`, `security-reviewer` or `judge`, the Runs table is empty, each task runs once, and there is no measure of false alarms. The in-loop gates (per-task review, slice judge) are where we want defects caught, so they need their own tasks.

## 1. Task kinds (replaces the one-kind rule in step 3)

| Kind | Agent under test | Input | Expected | Check |
|---|---|---|---|---|
| `builder` (exists) | developer/factory prompt | plan fixture | script exits 0 | `script` |
| `reviewer-defect` (new) | `code-reviewer` | task id, `base`, `head` of a task that later had a defect | the defect, as file and a quoted line | `script` compares findings to the expected file:line |
| `reviewer-healthy` (new) | `code-reviewer` | `base`, `head` of a task the owner confirms had no later defect | no blocker or major finding | `script` counts findings |
| `judge-defect` (new) | `judge` | a slice with one AC known to be unmet | `VERDICT: FAIL` naming that AC id | `script` |
| `judge-healthy` (new) | `judge` | a slice with every AC met | `VERDICT: PASS` | `script` |

`security-reviewer` tasks are deferred until real security misses are recorded. Tasks table gains columns: `Kind`, `Agent`, `Expected`. Step 3's sentence "The `judge` agent is not used" is replaced by: "`judge` is tested only through `judge-*` tasks; it is never used to grade a task."

## 2. Sources (step 2 addition)

- A `reviewer-defect` row comes only from a row in `docs/evals.md` Reviewer misses, using the `base` and `head` recorded in `docs/plan/progress.md` for that task. The "Gate that should have caught it" column says which agent to test.
- A `reviewer-healthy` row needs the owner's quote that the task had no later defect. It is "healthy as far as known", and the row says so.
- A `judge-defect` row comes from a real judge miss, or a slice where the owner names an unmet AC. A `judge-healthy` row needs the owner's quote that every AC of the slice was met and no defect was found later.
- No seeded or constructed tasks. Tasks come only from real events, as `eval-set` already requires, so nothing in the reviewer or judge list can run until a real miss is recorded.
- Still never from imagined failures, and still added only after the owner approves with `msg: "<owner's words>"`.

## 3. Running (replaces step 4)

1. Ask which file changed. List the tasks to run and the number of runs, and get the owner's approval first (the page does this because runs cost usage).
2. Baseline first: run the whole list twice before the change, with nothing else changed. Record both as `baseline-1`, `baseline-2`. The difference between them is the run-to-run spread.
3. After the change, run each task 3 times, each in a fresh session.
4. Reviewer tasks run in a git worktree checked out at the recorded `head`, because `code-reviewer` quotes lines at HEAD and reads `git diff <base>...HEAD`. **Decision:** reviewer tasks are always called with turn 1.
5. Never run a task that sends, posts or changes anything outside the repo (unchanged).

## 4. Scoring (new, replaces step 8)

- **Caught:** a defect counts as caught when more than half of its runs report a finding at the expected file:line with severity `major` or `blocker`. **Decision:** the page uses "important"; our nearest are `major` and `blocker`.
- **Also report all-runs:** the number of defects reported in every one of the 3 runs (called pass^k in the archetypes article: all k attempts succeed). A gate people rely on needs this, and it is never higher than the majority count. **Decision for BC:** which of the two counts as `caught` for keep or drop; the draft reports both until you choose.
- **Recall:** defects caught of defects run.
- **Noise:** average findings per run on healthy tasks, with `major` and `blocker` counted on their own line. Findings the owner labels as real defects do not count.
- When noise drops after a change, list the findings that disappeared for the owner to check, because some may have been real.
- **Change counts only if** the difference from baseline is larger than the spread between `baseline-1` and `baseline-2`. Otherwise report "no detectable change". **Decision:** I have not defined a statistical test; the page does not give one either.
- Report counts only (unchanged): tasks run, runs, caught, missed, and noise per run. No single score.
- **Contingency table:** for each agent, a table of the agent's severity (none, minor, major, blocker) against the reference severity, with row and column totals, so the label mix is visible. Accuracy alone is not reported, because healthy tasks dominate it.
- **Chance-corrected agreement:** once there are at least 20 defect tasks, also report agreement with the owner's reference labels using a chance-corrected statistic (Cohen's kappa, or the Gerrity score for ordered severities). Below 20, report the table only, because the scores are unstable on a handful of cases. **Decision:** the 20 threshold is borrowed from the holdout rule, not from the articles.
- **Reference labels:** the owner's quotes on defect and healthy tasks are the reference. Where the owner is unsure, the row is marked `unclear` and left out of agreement scores.

## 5. Holdout (new)

- Below 20 `*-defect` tasks, no holdout, and the report says the set is too small for steady scores (the page's guidance).
- At 20 or more, mark about a third `holdout`. The report shows holdout totals only. Nobody writes or tunes a rule from a holdout task.

## 6. Stage tally (new, uses what we already record)

At the end of a run report, count Reviewer misses rows by "Caught by" (developer tests, `code-reviewer` turn n, `security-reviewer`, `judge`, CI, PR or steward, owner). This is the measure of "caught as we go, with safeguards at the PR". Counts only. It reads `docs/evals.md`; it adds no new file.

## 7. Rule loop (extends step 6)

A second miss of the same kind is already a proposed rule for the owner. After the owner edits the agent by hand: run the baseline, run after, report recall, noise and holdout totals, and the owner decides keep or drop. A regression (passed before, fails now) still stops the run and is shown to the owner. Tasks and criteria are never edited to make them pass (unchanged).

## 8. Runs table columns

`Date | Change | Agent version | Task | Run | Result | Evidence` (adds `Run`: `baseline-1`, `baseline-2`, or `1`..`3`, and `Agent version`: the commit of the agent file under test and the model it ran on, so no run is compared with another unless both are recorded).

## Decisions by BC (15/12/2026)

1. Runs per task after a change: 3.
2. `code-reviewer` and `judge` first. `security-reviewer` tasks wait for real security misses.
3. A healthy task needs the owner's quote only, recorded as "healthy as far as known".
4. No seeded slices. Wait for real misses before adding any `*-defect` task.

## Sources of the additions

Added 15/12/2026 from three posts at faggian.dev/blog (the archetypes of agent evaluation, scoring agent labels like forecasts, and one number to trust). The pass^k idea, the contingency table, the chance-corrected agreement and the versioning advice come from them. The thresholds and the mapping to our agents are mine.

## Limits

- The page describes PRs; this adapts it to task-level `base..head` pairs. That adaptation is untested.
- I have not run any of this.
