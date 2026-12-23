# Architecture: risk levels (parked)

Written on 23/12/2026 from `docs/plan/intent-risk-levels.md` (owner-confirmed 23/12/2026). Parked by the owner on 23/12/2026, with the open questions unanswered: nothing here changes the live plan. Building starts only after the owner approves a plan that includes it. `docs/plan/learnings.md` holds no lines. Line numbers refer to files as read on 23/12/2026.

UX: none needed. The owner sees one line per change, one report and one decision card, all described below.

Not verified: this design was written with file reading only. No git command and no test was run. Anything that depends on past commits is marked "to check in RL1-T2".

## Summary

1. A small script sorts each change into `low-docs`, `low-code`, `standard` or `critical` from the files it touches and a policy file only the owner edits. Anything uncovered, mixed or odd gets the full review.
2. One new read-only agent, `combined-reviewer`, follows the two existing reviewers' own instruction files and returns both verdicts. The record keeps its format, so no hook changes.
3. A trial (replay, then 10 live changes in a row) compares it with the two reviewers. The owner switches it on by hand. One serious miss turns it off again.
4. With no policy file, everything works exactly as today. That is the "off by default".

**Will it pay for itself? For documents alone, not soon.** At most 6 of the 10 past document tasks are low risk under this policy. They used about 18 of about 492 review runs, so halving them saves about 9 runs, or 2%. Building and trialling the document phase costs about 50 runs. See "Does it pay?". The design therefore starts with RL1, which sorts and counts only, followed by a stop-or-go decision.

## Answers from the evidence

### 1. Is the wording of past findings kept?

Only partly, and not the part that matters.

| Place | What it holds | Evidence |
|---|---|---|
| `closed:` in `progress.md` | Ids, turn and outcome letter only. "Never finding text" | `template/.claude/skills/build-slice/SKILL.md:38` |
| `deferred.md` | A one-line summary, in the session's words, of deferred findings only | `SKILL.md:41` |
| Serious findings | May never be deferred, so they have no summary there | `SKILL.md:40` |
| Severity | Not recorded | `template/.claude/skills/build-slice/observations.sh:55` |
| Reviewer reports | May not be saved, apart from a scratch file that is then deleted | `review-checks.md:2`, `:12` |
| `docs/evals.md` Reviewer misses | Problems found after both reviewers passed: four rows, none for a document task | `docs/evals.md:186-191` |
| Git history | Fix commits show what was changed, not the finding or its severity. Some exist here, for example `166efe7`, "correct the shared brain trial record (S30-T3 review)" | `.git/logs/HEAD:48` |
| `docs/plan/archive/` | Plans, designs and markers. No review reports | file list |

This clone is shallow (22 cut points in `.git/shallow`). Not seen: commit bodies, diffs, pull request comments, and whether every commit the replay needs is present.

So, as the intent says for this case, the replay runs both kinds of review again.

### 2. Do the 10 past document tasks still count as low risk?

No, at most 6. The caller's measurement gave counts, not ids. The ids below are rebuilt from the plan rows, and they match its totals (five at one round, five at two, eight with findings). Real file lists: to check in RL1-T2.

| Task | Rounds | File | Level here |
|---|---|---|---|
| S8.1-T1 | 1 | `docs/spikes/s8.1-runners.md` | low-docs |
| S14-T1 | 1 | `docs/spikes/s14-claude-md-upgrade.md` | low-docs |
| S15-T1 | 1 | `docs/spikes/s10-native-features.md` | low-docs by path. It set facts for the deny rules, so a careful person would raise it |
| S10-T1 | 2 | `docs/spikes/s10-native-features.md` | the same |
| S30-T3 | 2 | `docs/spikes/s30-shared-brain.md` | low-docs, unless it also touched `security.md` |
| S30-fix1 | 2 | `docs/spikes/s30-shared-brain.md` | the same |
| FIX-7 | 1 | `docs/plan/security.md` | critical: reviewers check changes against it (`security-reviewer.md:21`) |
| S15-T6 | 1 | `security.md`, `architecture.md`, `harness-changes.md` | critical: the guard test reads the last one (`tests/harness_guard_test.sh:4`) |
| S15-fix1 | 2 | `security.md` and probably the rule ledger | critical |
| S14-T2 | 2 | `docs/plan/claude-md-rules.md` | critical: a test reads it (`tests/template_test.sh:826`) and it decides which agent rules go |

Six of the 114 sortable tasks is about 1 in 19, not 1 in 11. The 6 used 9 rounds, so 18 runs, or 3 each. That agrees with the intent's starting figure.

## Draft acceptance criteria

The plan gives them `AC-<n>` numbers, because `check-owners.sh` needs that form.

| Id | Criterion |
|---|---|
| AC-R1 | The sorter gives one level for any set of changed files. Anything uncovered, mixed, unreadable or in error gets the full review |
| AC-R2 | No policy can make the fixed critical list, or a document agents follow, low risk. The policy is read from the commit before the change |
| AC-R3 | People and AI can raise a level. A lower level is used only with a line holding the owner's words and reason |
| AC-R4 | The past tasks are sorted and counted, and the owner decides whether to go on before any review changes |
| AC-R5 | The combined review covers every check of both reviewers and records two verdicts. The Stop hooks and `finding-stats.sh` work unchanged |
| AC-R6 | The replay and trial compare blind first-round reviews. A separate agent judges matches, and doubt counts as a miss |
| AC-R7 | The single review is used only when the owner has switched it on, 10 live matches in a row are recorded, and no later miss is recorded |
| AC-R8 | A serious miss restarts the trial or, after the switch, brings back the full review with no owner action needed |
| AC-R9 | The report shows review runs and start-to-finish time for each level |
| AC-R10 | Serious problems found late in critical changes are recorded |
| AC-R11 | Small code changes have their own rules, replay, count and switch |
| AC-R12 | With no policy file, installs and upgrades behave as today, on Bash and PowerShell. An upgrade never changes a project's policy |

## Domains and their language

| Domain | Term | Meaning |
|---|---|---|
| Risk | Level | `low-docs`, `low-code`, `standard`, `critical`, in rising order |
| Risk | Floor | The critical list built into the script. A policy can add to it, never remove from it |
| Risk | Policy | `.claude/skills/build-slice/risk-policy.txt`. Its absence means the feature is off |
| Trial | Kind | `docs` or `code`. Each has its own count and switch |
| Trial | Serious | A code `blocker` or `major`, or any `confirmed` security finding: exactly what makes a reviewer say CHANGES today (`code-reviewer.md:27`, `security-reviewer.md:38`). `needs_validation`, minors and hardening notes are not serious |
| Trial | Match | The single review raised every serious problem the two reviewers raised that was not later withdrawn |
| Trial | Miss | It did not, or raised it only as a minor or a note |
| Review (existing) | Turn, verdict, `closed:` | Unchanged |

## Tiers and contracts

No server. The main session calls scripts and agents, which read files and git.

### Policy file

Plain lines. `*` stays inside one folder and `**` crosses folders. The file sits in the build-slice skill folder because edits there are already refused twice: by the plan gate (`plan-gate.sh:70`) and by a deny rule (`template/.claude/settings.json:84`). The template never ships a file with this name, and the installer leaves unknown files in `.claude/` alone (`install.sh:666-668`). A commented example, `risk-policy.example.txt`, ships beside it.

Draft for Armature, which the owner writes by hand:

```
critical template/**
critical tests/**
critical scripts/**
critical docs/machines/**
critical install.sh
critical install.ps1
critical capabilities/autonomous/**
critical capabilities/benchmark/HILLCLIMB.md
critical docs/harness-changes.md
critical docs/plan/security.md
critical docs/plan/claude-md-rules.md
critical docs/plan/architecture*.md
low-docs docs/spikes/*.md
low-docs README.md
low-docs docs/installer.md
switch docs trial
sample docs 5
```

`switch docs` takes `trial` or `on <n>`, where `<n>` is the number of misses the owner has seen and accepted. Any new miss makes the real count higher than `<n>`, so the full review returns by itself. To switch it back on, the owner raises the number.

### Scripts and agent

All under `template/.claude/`. New scripts carry no comments, because the comment ratchet starts new files at zero. Usage text goes in `usage()`.

| Item | Contract |
|---|---|
| `skills/build-slice/risk-level.sh` | `files <path>...` for a plan row, `diff <base> <head>` for a change. Prints one line: `RISK: <level> REVIEW: full\|trial\|sample\|single WHY: <rule>`. Any error prints `RISK: standard REVIEW: full` and exits 2. No policy prints `RISK: off REVIEW: full`. Uses `git diff --raw -z --no-renames`, so both names of a renamed file count |
| `skills/build-slice/risk-trial.sh` | `status` prints the count, misses and state for each kind. `report` prints runs and time. `risk-level.sh` sources its counting function |
| `skills/build-slice/risk-levels.md` | The caller's steps. `SKILL.md` is at its 60-line limit (`tests/template_test.sh:686`), so existing lines there point to this file and no line is added |
| `agents/combined-reviewer.md` | See "The single combined review" |

### The policy: who sorts, when and how

The floor, built into the script:

- **Critical:** everything `PROTECTED` matches in `.github/scripts/check-patterns.sh:8` (reused, not copied); `AGENTS.md`, `AGENT.md` and `SKILL.md` anywhere; `docs/plan/learnings.md` and `risk-trial.md`; and any path with a part named for sign-in, sessions, payments, billing, secrets, tokens or credentials.
- **Never low:** the rest of `docs/plan/`, because agents plan and build from it; test files (`TEST_PATH_RE`); dependency and lock files; and anything deleted, renamed, linked, binary or executable, or with an unusual name.

Then:

1. **At `building`**, the session passes the task's planned files to the script and records the level. A plan row it cannot read as plain paths is `standard`. `plan-approval` step 4 shows the owner the critical tasks the same way, so they stand out.
2. **Before every review turn**, the script sorts the real diff. The level used is the highest of the planned, sorted and raised levels, so this step can only raise it.
3. **Mixed changes** take the highest level of any file. One uncovered file means the full review.
4. **If the level rises after a single review**, both reviewers do a full first-round style review on the next turn. The turn cap still applies.
5. **A change cannot loosen its own review.** The script reads the policy from `<base>`, the way reviewers use the base `REVIEW.md` (`code-reviewer.md:16`). Changing the policy is itself critical.

The script judges paths, not meaning. It cannot tell that a spike note holds a dangerous instruction. That is why low risk is a short list of named places, and why every reviewer can raise the level. Bug fixes keep the full review in the document phase, because `bugfix` requires both reviewers (`bugfix/SKILL.md:30`). Unattended runs always use the full review.

### Raising and lowering

- **Raising:** the session, developer or a reviewer may raise at any time. The row says `raised: <from> by <who>`. No quote is needed.
- **Lowering:** only the owner, by their own message or card click in this session, under the existing rule (`SKILL.md:8`). It is one line below the table: `risk-lowered <task id> <from> to <to>: "<owner's words>"`. If the words give no reason, the session asks for one. The session reconfirms these lines at resume, like other owner entries (`SKILL.md:26`).
- The line must not use the `msg: "` prefix. `progress-check.sh:99` accepts any `msg: "` in a row as the quote that allows a fourth turn. The repro lines already avoid it for a similar reason (`bugfix/SKILL.md:20`).
- A change the owner lowered does not count in the trial.

**What a script can prove:** that a lowered row has a line in the right form, and that the sorted level was higher. **What it cannot prove:** who typed it. The hook says so of every quote (`progress-check.sh:14`), and commits do not help, because the agent makes them (`.git/logs/HEAD`). The controls are the owner reading these lines at resume and slice end, and the pull request. Lowering a whole class of files means editing the policy, which the edit tools refuse to do for an agent. A Bash command could still get past that (`plan-gate.sh:8`).

### The single combined review

**A new, thin agent.** It reads `code-reviewer.md` and `security-reviewer.md` and does everything in both, including the parts of the security-audit skill they name. It lists only its differences. Copying their rules would let the copies drift. A mode inside `code-reviewer` would lengthen a prompt that every normal review loads.

| Security check that must not be lost | How it is kept |
|---|---|
| Security-audit skill in guidance mode, with companion files | Step 1 and 2 of `security-reviewer.md`, followed as written |
| STRIDE rows the change touches | Step 3. `security.md` itself is never low risk |
| New dependencies | Step 4. Manifests are never low risk |
| Owner-gated files always reported | Step 5. They are all in the floor, so meeting one also raises the level |
| Hidden instructions, secrets, private details, unsafe commands to copy, false claims of protection | Named in the new agent, because these are the main risks in documents |

- **Tools and model:** the same read-only tools as the reviewers. `opus`, while the developer is `sonnet`, so the "different model" rule holds. The change must be written by the `developer` agent. A test compares the two model lines.
- **Output:** the same `CR-` and `SR-` lines, coverage, `HEAD:`, `TURN:` and `VERDICT:`, plus `CODE: PASS|CHANGES`, `SEC: PASS|CHANGES` and `RISK: ok | raise <reason>`. `check-quotes.sh` works as it is (`check-quotes.sh:35`).
- **Known weakness:** one agent doing two jobs may look less hard at each. Only the trial can show that.

**Record.** Hooks and `check.sh` require `code: PASS` and `sec: PASS` (`progress-check.sh:101`, `capabilities/autonomous/check.sh:62`). The row keeps both, from the two verdict lines, and says how they were reached:

`| S31-T2 | done | 1 | base: <sha>, start: 05/01/2027 09:14, head: <sha>, code: PASS, sec: PASS, risk: low-docs, review: single, closed: code-1@1d |`

`closed:` stays last and unchanged, so `finding-stats.sh` and `observations.sh` need no edit. The new parts are written only when a policy exists. `check.sh` refuses `review: single` in an unattended run.

## The trial

**Replay.** By the original record, only three of the six tasks can show a serious miss: S10-T1, S30-T3 and S30-fix1. They needed a second round, which happens only after a CHANGES verdict (`SKILL.md:42`). In the other three, every finding was deferred or there was none, so no serious finding was recorded.

- Default: replay those three. Each runs the two reviewers and the combined reviewer once, on the version first reviewed. That is 9 runs plus up to 3 match checks: **up to 12 runs**. All six would be up to 24.
- Each replay uses a scratch clone holding only the history up to that version. Otherwise a reviewer could find the old findings in `deferred.md`.
- All three agents use today's instructions, so the comparison is fair.
- Replay results are shown to the owner but do not count towards the 10.

**Live trial.** For a change the policy sorts as low:

1. In the first round, all three reviewers are called in one message with the same task and commits. None is told about the trial or the others, and none sees another's report.
2. If neither of the two found anything serious, the result is `match` with no further run.
3. Otherwise the `judge` agent, in a fresh call, gets the two serious lists unlabelled and in random order, and pairs problems with the same cause. It wrote neither list. Doubt is a miss. The session, which gains from a pass, never decides.
4. Anything serious that only the single review found also goes to the developer.
5. Later rounds use the two reviewers only, because they check fixes and do not review afresh (`code-reviewer.md:12`). So the trial does not test a single reviewer on fix rounds. After the switch, a level raise or a turn 3 is the backstop.
6. The result is recorded when the task is done, when withdrawn findings are known.

**Where the count is kept.** `docs/plan/risk-trial.md`, one line per result:

`| <dd/mm/yyyy> | docs | replay, live, sample or later | <task id> | match or miss | <finding ids, and a one-line summary of any miss> |`

It is not kept in `progress.md`, because a miss found weeks later must restart the count at that point in time. Summaries follow the `deferred.md` rules (`SKILL.md:41`). The count is the number of live matches since the last miss. A line that cannot be read counts as a miss. The file is committed with the progress record, so `SKILL.md:37` and `:45` name it too.

**The switch.** At 10 in a row, a card shows the owner the result lines, the report and the two reviewers' false alarms. To switch on, the owner edits the policy. For Armature the owner must also edit the root `CLAUDE.md`, which says both reviewers check every change. Agents may not edit either.

**After the switch, how a miss is noticed.** Mostly it would not be, unless something looks. Two ways:

- **Sample.** Every fifth low-risk change also gets the two reviewers, blind, as in the trial. This raises the average from 1.5 runs to about 2.0 (Q3).
- **Later finds.** When the judge, CI, a later review or the owner finds a serious problem in a change marked `review: single`, the session adds a `later` miss at once. It does not wait for the owner, because this only adds caution. The Reviewer misses row still needs the owner (`SKILL.md:48`).

**How strong is the proof?** Modest. If half the changes hold a serious problem, as 3 of the 6 did, ten live changes test the single reviewer about five times. One that misses 45% of serious problems would still pass five tests about 1 time in 20.

## Lifecycle state

Worked out from the policy and the log each time, never stored.

| State | When | Review of a low-risk change |
|---|---|---|
| `off` | No policy, or no `switch` line for the kind | full |
| `trial` | `switch <kind> trial` | both kinds |
| `not-proven` | `on <n>`, but the log has never held 10 live matches in a row | both kinds |
| `on` | `on <n>`, proven, and misses are `<n>` or fewer | single, with samples |
| `returned` | `on <n>`, proven, and misses are more than `<n>` | full, until the owner decides |

Matches are read from `<base>`. Misses are the higher of `<base>` and the working copy, so a new miss counts at once and an uncommitted edit cannot hide one.

## Measures

| Measure | Source |
|---|---|
| Review runs | Turn number and `review:`. Full is 2 for each turn, single is 1, trial and sample are 2 for each turn plus 1. Repeat calls for coverage or quotes are not recorded, so this is a small undercount |
| Match checks | One for each trial line that names a serious finding |
| Start | `start:`, written with the `building` row |
| Finish | Time of the commit that first shows the row as `done` |

Past time cannot be measured well. A task's `base` can be hours older than its start: for S30-T3 the first commit came 4 hours 54 minutes after its base (`.git/logs/HEAD:45-46`). From a clearer start, S30-T4 took 13 minutes (`:55`, `:61`). Times include waiting for the owner. The owner sets a target from the trial's figures.

**Late problems in critical changes.** A critical row gets `late: <ids>` for serious findings first raised in round 2 or later. Problems found after both reviewers passed go to the Reviewer misses table, as today. Nothing acts on either in this version.

## Does it pay?

Counted from `progress.md`: 135 done tasks used 246 rounds (51 at one, 62 at two, 17 at three, 5 at four), so about 492 runs, or 3.6 a task.

| Item | Review runs | Basis |
|---|---|---|
| Build RL1 (2 tasks) | about 7 | 3.6 a task |
| Build RL2 (3 code and text tasks) | about 11 | the same |
| Reviews of the record tasks | about 4 | assumed: about one round each for two |
| Replay | up to 12 | 3 tasks |
| Live trial, extra work | about 15 | 10 extra reviews and about 5 match checks |
| **Document phase** | **about 50** | |
| Saved for each low-risk change | 1.5, or about 1.0 with samples | 3 down to 1.5 or 2.0 |

- It breaks even after about 33 low-risk document changes without samples, or 50 with them.
- There were 6 in the first 14 days (10/12 to 23/12/2026). At that pace, the 10 live changes take about 23 days, and breaking even takes about 11 weeks more without samples or 17 with them.
- If all 10 past document tasks had counted, the pace would be faster but the saving still only about 3% of all runs.
- **Small code changes** are the larger group (101 tasks), but in this repo most code is itself on the critical list: hooks, installers, tests, agent text. How many would qualify is unknown until RL1-T2 counts them.
- Fewer approvals: little change, as the intent already says.

What it does deliver early is risky changes standing out, and a worked example for other projects. Those come mostly from RL1.

### Counts checked after the design, 23/12/2026

The build session compared the base and head commits of the 114 sortable tasks. It used a rough critical list matched on file names, so treat these as estimates.

- **Small code changes under this policy:** 1 of 101 would qualify (`FIX-6`, 2 lines). Every other code task touches a test or something else on the critical list.
- **If ordinary tests were allowed:** at most 23 code tasks of 100 changed lines or fewer. They used 70 review runs, so halving them saves about 35 of 492, or 7%. Several of the 23 change tests that check Armature itself, which the intent lists as critical, so the real figure is lower.
- **Skipping a reviewer in repeat rounds is not a safe shortcut.** Rounds after the first used 222 of the 492 runs. In 62 of those runs the reviewer had no fix of its own to recheck. In 30 of the 62, the record shows that reviewer with a finding deferred or withdrawn in that round, or one fixed in a later round.

This does most of what RL1-T2 was for. Armature is mostly checks, installers and agent instructions, so other kinds of project may differ. That has not been measured.

## DRY: one home for each rule

| Knowledge | Home | First task |
|---|---|---|
| Critical floor, level order, path matching | `risk-level.sh` (sources `check-patterns.sh`) | RL1-T1 |
| A project's own lists and switch | `risk-policy.txt` | RL1-T2 |
| Count, misses, states, log format, run arithmetic | `risk-trial.sh` | RL2-T1 |
| Meaning of "serious" and "miss", caller steps | `risk-levels.md` | RL2-T3 |
| Review rules | The two existing reviewer files | none, reused |
| Owner's-words rule | `SKILL.md:8` | none, reused |

`new-factory` uses the same idea of a shadow stage, but it says it is not for this project's own build (`new-factory/SKILL.md:8`), so its brief is not used. After the owner changes a skill or agent, `eval-set` is run as its own rules require.

## Ports, data stores and events

- **Seams for tests:** git runs against temporary repos. The policy and log are plain files in them. No test calls a model.
- **Data:** no database. One log line is added in the same commit as the `done` row. A task cut off before that has no line and does not count.
- **Events between domains:** `miss recorded` (review to risk) returns the full review. `level raised` (review to risk) adds the second reviewer. Both are file records.

## How to run it

n/a. This is harness tooling, not an app. RL1 is still the slice the owner approves before anything else starts.

By hand: `bash .claude/skills/build-slice/risk-level.sh diff <base> <head>` and `bash .claude/skills/build-slice/risk-trial.sh status`. Proof is the output of `bash tests/risk_level_test.sh` and `bash tests/run-all.sh`.

## Slices in build order

Every task that changes `template/.claude/` or `capabilities/autonomous/` adds its rows to `docs/harness-changes.md`. Property tests are seeded loops, as elsewhere in `tests/`. New suites join `tests/run-all.sh`.

**Before RL2-T4:** this repo's root files are older than the template. The root has no `.github/scripts/check-patterns.sh` and no `plan-slices.sh`. The owner's upgrade (live task P2-T4) must reach the root first. Until then the sorter can be run from `template/`, and at the root it falls back to the full review.

### RL1 Sort and count (no review changes)

| Task | Name | What and tests | Files | Lines | AC | Properties |
|---|---|---|---|---|---|---|
| RL1-T1 | Risk sorter | The script and example policy. Tests: each floor entry, uncovered, mixed, rename, link, binary, odd names, missing policy, missing `check-patterns.sh`, policy changed in the same diff | `risk-level.sh`, `risk-policy.example.txt`, `tests/risk_level_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 380 | AC-R1, AC-R2 | Adding a file never lowers a level. File order never matters. No generated policy makes a floor path low. Any input gives one valid line, and every error gives `full` |
| RL1-T2 | Count the past **[owner]** | In a full clone, sort every past task. Record counts by level, sizes of possible small code changes, the real file lists of the 10, and whether the replay versions exist. The owner writes the policy, then chooses stop or go | `docs/spikes/risk-levels-count.md`, root `risk-policy.txt` (owner) | 80 | AC-R4 | n/a: a record |

**Stop here** if the count does not justify the rest. The sorter can stay as a label.

### RL2 Documents on trial

| Task | Name | What and tests | Files | Lines | AC | Properties |
|---|---|---|---|---|---|---|
| RL2-T1 | Trial log and report | Count, states, run and time report. Tests: each state, restart, return after a miss, unreadable line, sample turn | `risk-trial.sh`, `risk-level.sh`, `tests/risk_trial_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 350 | AC-R7, AC-R8, AC-R9 | For generated logs: `single` only with a past run of 10 and no unaccepted miss. A miss always resets the count. Adding a miss never moves towards `single`. Any text gives a legal state |
| RL2-T2 | Combined reviewer | The agent, and a short "match two lists" mode in `judge.md`. Tests: read-only tools, model differs from the developer, reads both reviewer files, output lines, doubt is a miss | `combined-reviewer.md`, `judge.md`, `tests/template_test.sh`, `README.md`, `docs/harness-changes.md` | 150 | AC-R5, AC-R6 | n/a: agent text |
| RL2-T3 | Wire it into the build loop | Caller steps, row parts, raising, lowering, late problems. Tests: `SKILL.md` stays within 60 lines; example rows pass both Stop hooks, `finding-stats.sh`, `observations.sh` and the `fsm` import; unattended `single` is refused | `risk-levels.md`, `build-slice/SKILL.md`, `review-checks.md`, `plan-approval/SKILL.md`, `capabilities/autonomous/{unattended.md,check.sh}`, `tests/{template,hooks,autonomous_check}_test.sh`, `docs/harness-changes.md` | 300 | AC-R3, AC-R5, AC-R6, AC-R10 | For generated `done` rows, adding the new parts never changes a hook's answer or the finding counts |
| RL2-T4 | Upgrade and replay **[owner]** | The owner upgrades the root in their own terminal. Then the replay runs, and its lines and summary are recorded | root `.claude/` (owner), `docs/plan/risk-trial.md` | 30 | AC-R6 | n/a: a record |

### RL3 Documents switch

Other slices carry on while the trial collects its 10.

| Task | Name | What and tests | Files | Lines | AC | Properties |
|---|---|---|---|---|---|---|
| RL3-T1 | Ten live changes | Lines added as low-risk document tasks finish. Any miss restarts the count | `docs/plan/risk-trial.md` | 20 | AC-R6, AC-R8 | n/a: a record |
| RL3-T2 | Report and switch **[owner]** | The report, then the card. If yes, the owner edits the policy and root `CLAUDE.md`. The owner also sets the time target | `docs/evals.md`, owner's files | 20 | AC-R7, AC-R9 | n/a: a decision |

### RL4 Small code changes

Starts only after RL3 and only if RL1-T2 found enough of them.

| Task | Name | What and tests | Files | Lines | AC | Properties |
|---|---|---|---|---|---|---|
| RL4-T1 | Small code rules | `low-code <path> <test file>` lines, and a size limit the owner sets from the RL1-T2 sizes. Low only if every code file is listed, its named test is changed in the same diff, no test is deleted, shortened or skipped (reuse `check_tests` in `check.sh`), and nothing is critical. The combined reviewer must confirm the tests exercise the change. `bugfix` text allows the single review once switched on | `risk-level.sh`, `risk-levels.md`, `combined-reviewer.md`, `bugfix/SKILL.md`, `tests/{risk_level,template}_test.sh`, `docs/harness-changes.md` | 300 | AC-R11 | Removing the test change, or adding any unlisted file, never leaves a change low. Larger never means lower |
| RL4-T2 | Code replay, trial and switch **[owner]** | As for documents, with its own lines, 10 in a row and switch | `docs/plan/risk-trial.md`, `docs/evals.md`, owner's policy | 40 | AC-R11 | n/a: records |

In Armature, `tests/**` is critical in the draft policy, so no code change with a test could qualify. RL4-T1 has the owner narrow that line to the gate tests, or stop.

### RL5 Option for other projects

| Task | Name | What and tests | Files | Lines | AC | Properties |
|---|---|---|---|---|---|---|
| RL5-T1 | Guide and Bash upgrade | How to switch it on: copy the example, write your own critical list, run your own trial. Tests: a fresh install has no policy and prints `off`; an upgrade leaves a policy byte for byte the same; a project with its own edited `SKILL.md` keeps the full review | `template/docs/risk-levels.md`, `README.md`, `docs/installer.md`, `tests/install_test.sh` | 200 | AC-R12 | For generated policy files, an upgrade never changes a byte |
| RL5-T2 | PowerShell upgrade | The same checks | `tests/install.tests.ps1` | 120 | AC-R12 | The same |

**How it reaches projects.** It cannot be a `capabilities/` add-on, because those never write into `.claude/` (`capabilities/README.md:52`). It ships in `template/`, does nothing without a policy, and needs no installer change: new files are added on upgrade (`install.sh:304-306`), and an edited `SKILL.md` is kept with the new one saved beside the backup (`install.sh:603-607`). Files may reach other projects during RL2, switched off. The guide comes only in RL5.

Checked at slice end: RL1 AC-R1, R2, R4. RL2 AC-R3, R5, R6 (replay), R7 to R9 (by test), R10. RL3 AC-R6 to R9 (live). RL4 AC-R11. RL5 AC-R12. `bash tests/run-all.sh` belongs to the last building task of each slice.

## CI and deploy

The new suites run in the existing jobs. No workflow change, no new dependency, no model call in CI. Not deployed.

## Cost

| Item | Figure | Source |
|---|---|---|
| Review runs | See "Does it pay?" | `progress.md` counts and stated assumptions |
| Price of one review run | unknown | Not recorded |
| Token use of the combined review | unknown | It reads both instruction files, so one run may cost more than one of today's. RL2-T4 can record it |
| Services and licences | none | Bash, awk and git only |

## STRIDE for the new trust boundaries

Not in `docs/plan/security.md` until a plan is approved. All open (planned).

| Boundary | Threat | Mitigation | Test or evidence |
|---|---|---|---|
| Change to the sorter | Tampering: a change edits the policy to lighten its own review | Policy read from the base commit. Policy path is critical | RL1-T1 |
| Agent to the policy | Elevation of privilege: an agent switches on the single review | Refused by the plan gate and a deny rule. Needs 10 recorded matches as well. Residual: a Bash command can write both files. The owner sees it in the pull request | RL1-T1, RL2-T1, existing gate tests |
| Agent to the trial log | Tampering: false matches or a removed miss | Matches read from the base commit, and committed history shows removals. Residual: the script trusts what was committed. The owner reads the lines before switching | RL2-T1 |
| Agent to the owner's words | Spoofing and repudiation: a made-up lowering | Quote rule, reconfirmed at resume, kept out of the `msg: "` form. Residual: a script cannot prove who spoke | RL2-T3 |
| File names to the sorter | Tampering: odd names, links or renames hide a critical file | Null-separated raw diff, no rename detection, odd names never low, output reduced to safe characters | RL1-T1 properties |
| Document text to the combined reviewer | Tampering: text tells the reviewer to pass it | Reviewed text is data. Reviewer is read-only. Places agents take instructions from are never low. Residual: one reviewer is easier to fool than two | RL2-T2, trial |
| Reviewer to reviewer | Information disclosure: one sees another's findings | Same-message calls, no mention of the trial, scratch clone for replay. Residual: a reviewer can read the repo's records | RL2-T3 text check |
| Sorter failure | Denial of protection: an error skips a review | Every error gives the full review | RL1-T1 |
| Upgrade to a project | Tampering: an upgrade switches it on or changes a policy | The template never ships the policy file | RL5-T1, RL5-T2 |

## Out of scope

As in the intent: extra steps for critical changes, dropping AI review, merging without the owner, the plan approval step, team cost tracking and production monitoring.

## OPEN QUESTIONS

1. **How far should we go now?** (a) Build RL1 only, then decide from real counts. (b) Approve the whole document phase now. (c) Leave it parked. Recommended: (a). It costs about 7 review runs and shows whether the other 43 or so are worth spending.
2. **How many past changes should we replay?** (a) The three that had problems sent back, up to 12 runs. (b) All six, up to 24. Recommended: (a). The other three had no serious problem on record, so they can hardly show a miss.
3. **After the switch, how often should the two reviewers double-check?** (a) 1 in 5, about 2.0 runs a change. (b) 1 in 10, about 1.75. (c) Never, 1.5. Recommended: (a). Without it, a miss would probably go unseen. It does fall short of your 1.5 target.
4. **Should research notes that set security rules count as low risk?** (a) Yes, all notes in `docs/spikes/`, and anyone can raise one. (b) No, only notes that do not feed a security rule, which someone must judge each time. Recommended: (a). It is a simple rule a script can apply, and the trial will show if it is wrong.
