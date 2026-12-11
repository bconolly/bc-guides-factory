# Architecture: unhobbling the harness

Written on 11/12/2026 from `docs/plan/intent.md` and `docs/plan/ux.md` (AC-1 to AC-8, owner-confirmed 11/12/2026). The unhobbling lines dated 11/12/2026 in `docs/plan/backlog.md` were read as starting input, not requirements. Guidance: the claude.dev post "Unhobbling agent harnesses" (08/12/2026), as summarised by the owner. Slice 8's architecture is in `docs/plan/archive/architecture-slice-8.md`. Line numbers refer to files as read on 11/12/2026. `docs/plan/learnings.md` holds no lines yet.

## Summary

Measure first, then change, then measure again on the same tasks.

1. S1 builds a measurement path and records a baseline. It changes no text that Claude reads. Eval tasks are replays of real, finished factory tasks, run unattended in a scratch project with a given harness version installed, then audited by a fixed auditor (the reviewer and `/simplify` texts as they are at the baseline commit) plus a deterministic duplicate-block counter. Cost, turns and time come from the `claude -p` JSON result that `run.sh` already records.
2. S2 moves verification to finished work. Each task gets deterministic checks (tests, lint, a new duplicate-block check, the test-protection check) with specific failures sent back and a retry cap. Both reviewers run once per slice as the final, skeptical check, plus per task only where a boundary is touched. The record keeps commits, approvals and verdicts.
3. S3 shortens the rules: goal, reason and completion criteria instead of scripted steps, delegation offered instead of mandatory, a reason for every kept "never", the developer report trimmed, resource limits shown in unattended runs, a problem-report path, and a removal step for rules when the model changes.
4. S4 ships it through `install.sh --upgrade` and `install.ps1 -Upgrade`, the owner upgrades this repo's root copy by hand, and the same measures are run again beside the baseline.

The review placement in S2, the agent line-up in S3 and the root-copy route in S4 rest on owner decisions (OPEN QUESTIONS Q1 to Q3). S2 to S4 are written for the suggested options and are re-planned if the owner picks another.

## Decisions

None yet. The owner's answers to OPEN QUESTIONS go here, as in slice 8.

## Domains and their language

Four domains. Events between them are listed further down.

| Domain | Term | Meaning |
|---|---|---|
| Measurement | Eval task (`ET-<n>`) | A row in `docs/eval-tasks.md` whose input is a replay fixture, approved by the owner (AC-1). |
| Measurement | Replay fixture | `capabilities/benchmark/replay/<ET-id>/`: `task.env` (original base and head commits, check command), a one-task `plan.md` and an `architecture.md` whose "How to run it" is `n/a`. |
| Measurement | Harness ref | The factory commit whose `template/` and `capabilities/autonomous/` are put into the scratch project and used to run it. `before` = the Baseline commit, `after` = the commit at the end of S3. |
| Measurement | Instrument ref | The factory commit whose replay runner, auditor and duplicate counter do the measuring. The same instrument ref is used for both arms and recorded in every run folder. |
| Measurement | Baseline commit | The factory HEAD before S1's first task, recorded once as `Baseline: <40 hex>` in `docs/harness-changes.md`. Every "unchanged or stricter" check compares against it. |
| Measurement | Run folder | `~/.armature-eval/runs/<ET-id>-<arm>-<n>/` (outside every project): `report.md` from `run.sh`, `grade.txt`, `audit.txt`, `measures.tsv`. |
| Measurement | Fixed auditor | One read-only `claude -p` pass over a run's final diff, using `code-reviewer.md`, `security-reviewer.md` and `simplify/SKILL.md` read from the Baseline commit with `git show`, so both arms are judged by the same text. |
| Measurement | Duplicate block | A run of at least `MIN_LINES` consecutive normalised lines added by a diff that also occurs elsewhere in the tree at the head. Counted by `check-duplicates.py`. |
| Measurement | M1 to M4 | M1 findings per task (in-harness reviewer findings from `closed:` tokens, fixed-auditor findings, `/simplify` findings, duplicate blocks on their own). M2 review turns per task. M3 cost (US$) and wall time per slice. M4 eval-task score (checks passed of run). Defined once, in `docs/evals.md`, "Unhobbling measures". |
| Verification | Task checks | The deterministic checks run on a finished task: the project's lint and task tests, `check-duplicates.py --fail`, `check-tests-kept.sh`, `check-commit-size.sh`. Success prints one line, a failure prints the specific lines. |
| Verification | Boundary task | A task whose diff touches a path listed by `boundary.sh`, or whose plan row says `Review: task`. Reviewed by both reviewers before `done`. |
| Verification | Slice review | One review of `<slice base>...<head>` by both reviewers, recorded as the task row `<slice id>-review`, which uses the normal task states and the existing three-turn cap. |
| Verification | Round | One pass of task checks or one review turn. The turn column counts rounds. Round 4 needs the owner's quote, as today. |
| Rules | Rule | A line in `CLAUDE.md`, an agent or a skill that tells Claude what to do. A kept rule says when it applies and why. |
| Rules | Boundary rule | A rule enforced by a hook, a deny rule, the sandbox or a script, or one that guards an owner-only action. These are kept. |
| Rules | Change record | `docs/harness-changes.md`: one row per rule, step, agent or test removed, changed or added, with the reason and AC id (AC-3, AC-7). |
| Rules | Model change review | The `eval-set` route run when the model id differs from the last recorded run: list rules, propose removals with reasons, the owner chooses, eval set re-run before and after (AC-6). |
| Distribution | Upgrade | `install.sh --upgrade` and `install.ps1 -Upgrade`, unchanged in design. They carry every template change. |
| Distribution | Root copy | This repo's own `CLAUDE.md` and `.claude/`. Changed only by the owner running the upgrade in their own terminal (Q3). |

## Tiers and the APIs between them

No server or network service. The tiers are scripts and the files between them.

1. Owner entry points: `capabilities/benchmark/replay.sh` (spends money, refuses without `--approved-by-owner`), `install.sh --upgrade`, and Claude Code sessions running the skills.
2. Runners: `capabilities/autonomous/run.sh` (unchanged contract: caps in, `report.md` out), `capabilities/benchmark/audit.sh`.
3. Pure checks (no model, no network): `check-duplicates.py`, `check-tests-kept.sh`, `boundary.sh`, `progress-rules.awk`, `replay-summary.sh`.
4. Records: `docs/evals.md`, `docs/eval-tasks.md`, `docs/harness-changes.md`, `docs/plan/progress.md`, run folders.

### Contracts

| Script (home) | Contract | First task |
|---|---|---|
| `template/.github/scripts/check-duplicates.py` | `check-duplicates.py --base <sha> [--head <ref>] [--fail] [--min-lines N]`. Reads git blobs only. Prints `DUP <new path>:<line> = <existing path>:<line> (<n> lines)` per block, then `DUP-BLOCKS: <n>`. Exit 0 in report mode; with `--fail`, exit 1 when n > 0. Exit 2 on bad arguments. Skips binary files, vendored `security-audit`, lock files and paths in `.github/duplicate-allowlist.txt` (pairs with a reason). `MIN_LINES` is a constant in this file only. Normalising strips leading and trailing white space and drops blank lines. | T1.3 |
| `capabilities/_lib/claude-run.sh` | Sourced. `claude_env` builds the environment allowlist now inline at `run.sh:181-198`. `claude_invoke <dir> <prompt> <settings> [args]` runs `claude -p` with `env -i`. `run.sh` and `audit.sh` both call it. | T1.4 |
| `capabilities/benchmark/replay.sh` | `replay.sh --approved-by-owner --task ET-n --harness-ref <sha> --instrument-ref <sha> --run <n> --max-budget-usd N [--max-turns N] [--timeout-secs N] --out <dir>`. Builds the scratch project from `git archive <task base>` into a fresh repository (no later commits exist in it), removes the root harness, installs `template/` from the harness ref with piped answers, writes the fixture plan, architecture and `APPROVED` (gate pre-satisfied, stated in the run folder), branches and commits, then runs `run.sh` from a `git archive` of the harness ref's `capabilities/autonomous/` and `template/`. Grades by copying the result outside the scratch tree and running the fixture's check against the original head's tests through `capabilities/_lib/sandbox.sh`. Writes the run folder through a temp folder and `mv`. | T1.5, T1.6 |
| `capabilities/benchmark/audit.sh` | `audit.sh --run-dir <dir> --baseline <sha>`. Writes the final diff to a file, runs `check-duplicates.py` (report mode), runs the fixed auditor through `claude_invoke` with only Read, Grep and Glob allowed, and counts output lines that start with `CR-`, `SR-` or `SIMPLIFY |`. Writes `audit.txt` and appends to `measures.tsv`. Model text is never executed or echoed beyond the counted prefixes. | T1.7 |
| `capabilities/benchmark/replay-summary.sh` | `replay-summary.sh <runs root> [--task ET-n]`. Reads `measures.tsv` files, prints the markdown rows for "Unhobbling measures": per task and arm, runs, median cost, median wall seconds, mean rounds per task, findings (in-harness, auditor, `/simplify`, duplicate blocks), checks passed. Unknown stays `unknown`. Order of folders does not change the output. | T1.8 |
| `template/.github/scripts/check-tests-kept.sh` | Moved from `check_tests` in `capabilities/autonomous/check.sh:50-89`, unchanged in logic: `check-tests-kept.sh --base <sha> [--head <ref>]` prints `PASS tests-unchanged` or `FAIL tests-unchanged: <reasons>`. `check.sh` calls it from the factory checkout, as it already does for `check-owners.sh`. | T2.1 |
| `template/.claude/hooks/boundary.sh` | `boundary.sh --base <sha> [--head <ref>] [--plan docs/plan/plan.md --task <id>]`. Prints `BOUNDARY <path>` for each changed path under `.claude/`, `.github/`, any `CLAUDE.md` or `CLAUDE.local.md`, `.mcp.json`, `docs/plan/APPROVED`, a dependency manifest (`Cargo.toml`, `package.json`, `pyproject.toml`, `go.mod`, `requirements*.txt`), and any symlink or file-type change; plus `BOUNDARY plan-row` when the task's `Review` cell is `task`. Exit 0 with no output when nothing matches. This is the one list. `security-reviewer.md` step 5 points to it instead of repeating it. | T2.2 |
| `template/.claude/hooks/progress-rules.awk` | Shared awk functions: `state_ok(st)`, `done_ok(cell, boundary)`, `closed_ok(cell, turn)`. `progress-check.sh` and `capabilities/autonomous/check.sh` both load it with `awk -f`. | T2.3 |
| `template/.claude/skills/build-slice/task-checks.sh` | `task-checks.sh <base>`: runs `check-duplicates.py --fail`, `check-tests-kept.sh`, `check-commit-size.sh` on `<base>..HEAD`, prints only failures and one summary line `TASK-CHECKS: pass` or `TASK-CHECKS: fail <n>`. The project's own lint and test commands stay with the session that runs them, from `CLAUDE.md`, and are never parsed by a script. | T2.4 |

## Ports (traits) for platform, storage and scheduler

Bash, Python and jq have no traits. The seams that tests replace:

- Model: the `claude` command on `PATH`. Every test uses a fake `claude` that writes fixed JSON, as `tests/autonomous_test.sh` does. No test calls a real model or spends money.
- Version control: `g()` wrappers with hooks, fsmonitor and filters off (pattern from `run.sh:48` and `check.sh:40`).
- Sandbox: `capabilities/_lib/sandbox.sh` for grading builder code. The `srt` fake in tests.
- Storage: files and run folders. Writes go to a temp path, then `mv`.
- Scheduler: none. Every paid run is started by the owner.

## DRY: one home for each rule, contract or constant

| Knowledge | Home | Named in |
|---|---|---|
| Baseline commit | `docs/harness-changes.md`, `Baseline:` line | T1.2 |
| Gate test names that must survive (AC-3) | `tests/fixtures/gate-tests.txt` | T1.2 |
| "Deny and sandbox unchanged or stricter" (AC-4) | `tests/harness_guard_test.sh`, compared with `git show <Baseline>:` of each settings file, so there is no snapshot copy | T1.2 |
| Measure definitions M1 to M4 | `docs/evals.md`, "Unhobbling measures" | T1.2 |
| `MIN_LINES` and duplicate normalising | `check-duplicates.py` | T1.3 |
| Claude environment allowlist and invocation | `capabilities/_lib/claude-run.sh` (moved out of `run.sh`) | T1.4 |
| Replay fixture format | `capabilities/benchmark/replay/README.md` | T1.5 |
| Fixed auditor text | the Baseline commit, read with `git show`, never copied | T1.7 |
| Parsing `total_cost_usd` and `num_turns` | stays in `run.sh` (`report.md`). Replay reads `report.md`, never the JSON again. The existing second copy in `capabilities/benchmark/bookkeeping.sh` is left alone and noted in `docs/plan/deferred.md` | T1.6 |
| Test-protection check | `check-tests-kept.sh` (moved from `check.sh`) | T2.1 |
| Boundary path list | `boundary.sh` | T2.2 |
| Task and review state rules | `progress-rules.awk`, with the prose table in `build-slice/SKILL.md` "States" as its only description | T2.3 |
| Retry cap (3 rounds, round 4 with an owner quote) | `build-slice/SKILL.md` States table, enforced by `progress-rules.awk` | T2.3 |
| Stop codes for unattended runs, the new `TASK-PROBLEM` and `ENV-PROBLEM` included | `capabilities/autonomous/unattended.md` table | T3.5 |
| Resource caps shown to Claude | `run.sh` prompt, from the same variables it passes to `claude` | T3.5 |
| Owner's-words definition | unchanged, the existing `OQ_DEF` text (`tests/template_test.sh:651-661`) | n/a |

## Data stores and transaction boundaries

No database. File stores:

- `docs/evals.md`: the measure definitions, the baseline rows and the after rows, side by side. Rows come from `replay-summary.sh` output, pasted whole, never typed by hand.
- `docs/eval-tasks.md`: the ET rows (owner-approved, `msg: "` quote) and the Runs table.
- `docs/harness-changes.md` (new): `Baseline:` line, then | Date | Slice | Task | Item | Change | Reason | AC |. Every path changed since the Baseline commit under `template/.claude/`, `template/CLAUDE.md`, `capabilities/autonomous/` or `tests/` gate checks has a row (checked by `tests/harness_guard_test.sh`).
- `docs/plan/progress.md`: task rows, now also `<slice id>-review` rows. Format below.
- Run folders outside every project. A run folder is complete or absent: written in a temp folder, moved into place last. `measures.tsv` is appended only after `audit.sh` finishes.

Transaction boundaries: one replay run is one unit (scratch project, run, grade, audit, move). A refused or interrupted run leaves no run folder. In the repo, records are committed between tasks, as today.

## Lifecycle state

Used, because review placement changes the task lifecycle.

```
State     = building | built | reviewing | reviewed | done
Row kinds = task | <slice id>-review

building  -> built      writer returned (developer or main session)
built     -> done       plain task only: task checks pass, boundary.sh prints nothing; cell gets head:, checks: pass
built     -> building   task checks fail; round + 1; failures go back verbatim
built     -> reviewing  boundary task or review row; both reviewers called in the same edit
reviewing -> reviewed   both reviewers returned; head:, code:, sec: in the cell
reviewed  -> done       code: PASS and sec: PASS and head check passes, or owner accepted <ids> with msg: "
reviewed  -> building   CHANGES; round + 1
any round 4             needs msg: " in the cell; round 5 never
```

`done_ok` accepts exactly three cell forms: `code: PASS` and `sec: PASS`; `owner accepted` with `msg: "`; or `checks: pass` with a 40-hex `head:` when `boundary.sh --base <base> --head <head>` prints nothing. The `<slice id>-review` row may only use the first two. A slice cannot reach the judge until its review row is `done`. The hook still does not check that each step was one legal transition (Stop fires once per turn, `progress-check.sh:11-12`), but `progress-rules.awk` has a transition function `next_ok(from, to, cell)` that the hook uses with the `.progress-seen` sidecar, and it is tested on every pair of states.

## Events

More than one domain is involved, so the cross-domain events are named. Each is a record in a file, read by the next step. There is no bus.

| Event | From | To | Record |
|---|---|---|---|
| ReviewerMissConfirmed | Verification (slice end) | Measurement | a Reviewer misses row in `docs/evals.md`, then an ET proposal in `eval-set` (existing) |
| HarnessChanged | Rules | Measurement, Distribution | a row in `docs/harness-changes.md`; the eval set is re-run (`eval-set` step 4) |
| ModelChanged | Measurement (a run's model id differs from the last row) | Rules | a model change review entry in `docs/eval-tasks.md` Runs |
| BaselineApproved | Measurement | Rules | the owner's quote on the baseline rows in `docs/evals.md`. S2 does not start without it |

## How to run it

n/a

## Driving the measurement by hand

Not an app. This is the flow the S1 tasks prove and the owner runs.

1. `bash capabilities/benchmark/replay.sh --approved-by-owner --task ET-1 --harness-ref <Baseline> --instrument-ref <S1 head> --run 1 --max-budget-usd 5 --out ~/.armature-eval/runs`
2. `bash capabilities/benchmark/audit.sh --run-dir ~/.armature-eval/runs/ET-1-before-1 --baseline <Baseline>`
3. `bash capabilities/benchmark/replay-summary.sh ~/.armature-eval/runs`

Proof lands in: the test output of `bash tests/run-all.sh` (fake `claude`) for every task, and for the real runs the run folders plus the rows pasted into `docs/evals.md`, "Unhobbling measures".

## Slices in build order

Each task: red test first, then the change, then `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` and the task's suite. New code files carry no comment lines. `bash tests/run-all.sh` at the end of each slice. Every task that removes or changes a rule, step, agent or test adds its rows to `docs/harness-changes.md` in the same commit; the guard test from T1.2 fails otherwise. Each task that changes text pinned by `tests/template_test.sh` changes those checks in the same commit and names each changed or removed check in that record (AC-3).

### S1: measurement and baseline (changes no text Claude reads)

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T1.1 | Spike, owner-run, before T1.3. In the owner's installed Claude Code: does `/doctor prompt-audit` exist, does `/claude-api harness-audit` exist (run each if so); does agent frontmatter accept an `effort` field; does `claude -p --output-format json` report the model id and include subagent cost in `total_cost_usd`; does one real `run.sh` run finish on a two-line toy plan (it is unproven, `docs/evals.md:152-155`). Answers recorded with their source. | `docs/spikes/unhobbling-s1.md` | 40 | AC-1, AC-6 | n/a: findings only, no code |
| T1.2 | Guards and the record. `docs/harness-changes.md` with `Baseline:` (HEAD before T1.1). `tests/fixtures/gate-tests.txt`: the check names in `tests/hooks_test.sh` and `tests/template_test.sh` that test the plan gate, the owner's-words rule, turn caps, acceptance and `check.sh` (list proposed in the task, the owner confirms it). `tests/harness_guard_test.sh`: (a) template and unattended settings deny and ask lists are supersets of the Baseline's, sandbox `enabled` and `failIfUnavailable` still true, `allowedDomains` a subset; (b) every name in the gate list is still a check, or has a "removed" or "changed" row with a reason; (c) every changed harness path since Baseline has a row. Added to `tests/run-all.sh`. "Unhobbling measures" section with M1 to M4 in `docs/evals.md`. | `docs/harness-changes.md`, `tests/fixtures/gate-tests.txt`, `tests/harness_guard_test.sh`, `tests/run-all.sh`, `docs/evals.md` | 260 | AC-3, AC-4, AC-7 | Superset check on generated settings (seeded loop of about 200): adding any rule keeps a pass, removing any Baseline rule fails, reordering never changes the result |
| T1.3 | Duplicate-block counter, report mode only in S1. | `template/.github/scripts/check-duplicates.py`, `tests/dup_blocks_test.sh`, `tests/run-all.sh` | 300 | AC-1 | Seeded generated repos: a diff adding no lines gives 0; adding a verbatim copy of an existing block of at least `MIN_LINES` gives at least 1; white space changes never change the count; never raises on binary or non-UTF-8 input |
| T1.4 | Move the environment allowlist and the `claude -p` call out of `run.sh` into `claude-run.sh`. A test captures the prompt, arguments and environment the fake `claude` receives before the move and asserts they are byte-equal after. | `capabilities/_lib/claude-run.sh`, `capabilities/autonomous/run.sh`, `tests/autonomous_test.sh` | 150 | AC-1, AC-4 | No variable outside the allowlist reaches `claude`, for generated environment names (seeded loop) |
| T1.5 | `replay.sh`, prepare half: argument checks, scratch project from `git archive`, harness install from the harness ref, fixture plan and `APPROVED`, branch and commit. Fixture format in `replay/README.md`. Tests with a fake factory history: no commit after the task base exists in the scratch repository; the installed `template/` is byte-equal to the harness ref's. | `capabilities/benchmark/replay.sh`, `capabilities/benchmark/replay/README.md`, `tests/replay_test.sh` | 300 | AC-1 | Scratch object store holds no object reachable only from commits after the base |
| T1.6 | `replay.sh`, run and grade half: refuses without `--approved-by-owner`, runs the harness ref's `run.sh`, grades in the sandbox from a copy, writes the run folder atomically. Tests with fake `claude` and `srt`: a refused run leaves no folder; a forged `test result: ok` from builder code is graded from the reference check's exit code only. | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 250 | AC-1 | Run folder is complete or absent after any exit code from 0 to 6 |
| T1.7 | `audit.sh` with the fixed auditor. Tests with fake `claude`: only `CR-`, `SR-`, `SIMPLIFY |` lines are counted; prompt-injection text in the diff is not executed and not copied into `measures.tsv`. | `capabilities/benchmark/audit.sh`, `tests/replay_test.sh` | 220 | AC-1 | Counts equal the number of prefixed lines for generated outputs; `measures.tsv` never holds a byte outside `[A-Za-z0-9 ._:,/=-]` and tab |
| T1.8 | `replay-summary.sh`. | `capabilities/benchmark/replay-summary.sh`, `tests/replay_test.sh`, `tests/run-all.sh` | 150 | AC-1 | Output is independent of folder order; median and mean correct on generated inputs; `unknown` never becomes a number |
| T1.9 | Eval tasks. Propose ET rows and fixtures from finished factory tasks with no owner acceptance in their record and behaviour tests at their head. First candidate: slice 8 T2 (base `193bd4a44ef63aab5d495a28c48d9da9b44ef29d`, head `0c225029ed414e41ed76960646359157dec98a03`, `docs/plan/progress.md:6`). The owner approves each row (AC-1), quoted. | `docs/eval-tasks.md`, `capabilities/benchmark/replay/ET-*/` | 200 | AC-1 | n/a: fixtures and rows, no logic |
| T1.10 | Baseline. The owner runs the flow above for each ET, `k` runs each (Q4), with harness ref = Baseline. Also recorded: the in-harness figures of slice 8's finished tasks (`finding-stats.sh` on `progress.md`) and the T1.1 audit outputs if they exist. Rows pasted from `replay-summary.sh`. The owner approves the baseline in their own words (BaselineApproved). | `docs/evals.md`, `docs/eval-tasks.md` | 80 | AC-1 | n/a: records only |

Checked at the end of S1: AC-1 (T1.1, T1.3 to T1.10). Part delivered in S1 of shared criteria: AC-3, AC-4, AC-7 get their guards (T1.2); they are met only when S4 ends.

### S2: verification on finished work (rests on Q1, option a)

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T2.1 | Move `check_tests` to `check-tests-kept.sh`; `check.sh` calls it. Existing `tests/autonomous_check_test.sh` passes unchanged. | `template/.github/scripts/check-tests-kept.sh`, `capabilities/autonomous/check.sh`, `tests/autonomous_check_test.sh` | 150 | AC-4 | Same pass or fail as before the move for generated diffs (seeded) |
| T2.2 | `boundary.sh`; `security-reviewer.md` step 5 points to it; plan template gets a `Review` column (`task` or `slice`). | `template/.claude/hooks/boundary.sh`, `template/.claude/agents/security-reviewer.md`, `template/docs/plan/plan.md`, `tests/hooks_test.sh`, `tests/template_test.sh` | 220 | AC-4 | Every path in the list is reported for add, modify, delete and type change; a path outside the list never is |
| T2.3 | `progress-rules.awk` with the lifecycle above; `progress-check.sh` and `check.sh` load it; `review-check.sh` message names the review row. | `template/.claude/hooks/progress-rules.awk`, `template/.claude/hooks/progress-check.sh`, `template/.claude/hooks/review-check.sh`, `capabilities/autonomous/check.sh`, `tests/hooks_test.sh` | 350 | AC-3, AC-5 | `next_ok` tested on all 25 state pairs; a done row stays done; round never drops; `checks: pass` is refused when `boundary.sh` prints anything |
| T2.4 | `build-slice` rewritten around the lifecycle: task checks per task with failures sent back and the round cap, boundary tasks reviewed per task, `<slice id>-review` after the full test run and before the judge. `task-checks.sh`. `review-checks.md` coverage uses the slice range. Owner-only steps unchanged. | `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/build-slice/task-checks.sh`, `template/.claude/skills/build-slice/review-checks.md`, `tests/template_test.sh` | 350 | AC-3, AC-4, AC-5, AC-7 | `task-checks.sh` exit status is 0 exactly when every check passes (generated combinations) |
| T2.5 | Reviewers take a task or slice range; turn 1 reviews the whole range. `effort` set in frontmatter only if T1.1 says the field works. | `template/.claude/agents/code-reviewer.md`, `template/.claude/agents/security-reviewer.md`, `tests/template_test.sh` | 150 | AC-4, AC-5 | n/a: prompt text, checked by `template_test.sh` |
| T2.6 | `bugfix` and `unattended.md` follow the same lifecycle; `finding-stats.sh` and `observations.sh` read review rows. | `template/.claude/skills/bugfix/SKILL.md`, `capabilities/autonomous/unattended.md`, `template/.claude/skills/build-slice/finding-stats.sh`, `template/.claude/skills/build-slice/observations.sh`, `tests/hooks_test.sh`, `tests/template_test.sh` | 300 | AC-3, AC-5 | Finding counts are unchanged for an old-format `progress.md` (regression) |

Checked at the end of S2: AC-3 (T2.3, T2.6), AC-4 (T2.1, T2.2, T2.4, T2.5), AC-5 (T2.3 to T2.6), AC-7 (T2.4). S2 part of AC-3, AC-4, AC-5: the gates and the record work with the new lifecycle.

### S3: leaner rules (rests on Q2, option a)

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T3.1 | `template/CLAUDE.md`: agents offered with when delegation pays (a task whose context would crowd the session, or independent tasks in parallel), the reviewers stay separate from whoever wrote the code, a reason on each "never", outdated lines removed. Stays within the 3,100 character budget (`tests/template_test.sh:506`). | `template/CLAUDE.md`, `tests/template_test.sh` | 120 | AC-3, AC-7 | n/a: text |
| T3.2 | `developer.md` report trimmed to the fields a caller reads (TASK, CHANGED, RED, GREEN, VERIFY, CARRIED, NEW DEPENDENCIES, NEEDS OWNER APPROVAL, NOT DONE with FLAKY); `tdd` moves mutation and coverage to slice end; steps replaced by goal, reasons and completion criteria. | `template/.claude/agents/developer.md`, `template/.claude/skills/tdd/SKILL.md`, `tests/template_test.sh` | 200 | AC-3, AC-7 | n/a: text |
| T3.3 | Remaining skills shortened to goal, reasons, completion criteria and boundary rules: `decision-cards.md`, `simplify` (report to the session; the writer fixes), `plan-approval` checks kept. | `template/.claude/skills/*`, `tests/template_test.sh` | 300 | AC-3, AC-7 | n/a: text |
| T3.4 | `eval-set` model change route and the rule-removal step paired with the existing add-a-rule step. Records the model id per run (source per T1.1). | `template/.claude/skills/eval-set/SKILL.md`, `template/docs/eval-tasks.md`, `template/.claude/agents/code-reviewer.md`, `tests/template_test.sh` | 180 | AC-6, AC-7 | n/a: text |
| T3.5 | `run.sh` prompt states the turn, budget and time caps from its own variables, says to finish within them, names the early stops to avoid and keeps the owner stops. `unattended.md` adds `TASK-PROBLEM` and `ENV-PROBLEM` stop codes, never counted as done. | `capabilities/autonomous/run.sh`, `capabilities/autonomous/unattended.md`, `tests/autonomous_test.sh`, `tests/template_test.sh` | 150 | AC-4, AC-7 | The caps in the prompt equal the caps passed to `claude` for generated valid inputs |

Checked at the end of S3: AC-3 (T3.1 to T3.3), AC-4 (T3.5), AC-6 (T3.4), AC-7 (T3.1 to T3.5).

### S4: ship and re-measure (rests on Q3, option a)

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T4.1 | bash: a project installed from `git archive <Baseline> template` upgrades to the current template; unchanged files become byte-equal, an owner-edited file is kept, the deny rules do not shrink. | `tests/install_test.sh` | 120 | AC-8 | n/a: end-to-end check |
| T4.2 | PowerShell twin of T4.1, same check names. | `tests/install.tests.ps1` | 120 | AC-8 | n/a |
| T4.3 | Docs: README and `docs/installer.md` describe the review placement, delegation and the measurement path. | `README.md`, `docs/installer.md`, `tests/template_test.sh` | 100 | AC-7 | n/a |
| T4.4 | Owner step: the owner runs `bash install.sh --upgrade .` in their own terminal and commits. Then a check that each root `.claude/` file listed in the manifest is byte-equal to `template/`, and that the root `CLAUDE.md` holds every template line outside `## Project`. | `tests/template_test.sh` | 60 | AC-8 | n/a |
| T4.5 | After-measures: the owner runs the same ETs, same `k`, harness ref = S3 head, same instrument ref. Rows beside the baseline. For each of M1 to M4: better, or the owner accepts the gap in their own words. The full `bash tests/run-all.sh` summary is the slice proof. | `docs/evals.md`, `docs/eval-tasks.md` | 80 | AC-2, AC-3, AC-4 | n/a: records |

Checked at the end of S4: AC-2 (T4.5), AC-3 and AC-4 (T4.5: the guard suite and all gate tests pass on the final tree), AC-7 (T4.3, and the guard test), AC-8 (T4.1, T4.2, T4.4).

Dependencies: T1.1 before T1.3 and T1.5. T1.9 needs T1.5 to T1.8. T1.10 needs T1.9 and the owner. S2 needs BaselineApproved. T2.3 needs T2.2. T2.4 needs T2.1 to T2.3. T3.4 needs T1.1's answer on the model id. T4.4 needs S2 and S3 merged. T4.5 needs T4.4 only if Q3 picks dogfooding.

## Design notes

- Single responsibility: each new script does one check; the skills call them. Shared lists live in one script (`boundary.sh`) or one awk file.
- What is not built: no reviewer on every tool call, no per-stage evaluators, no "double-check" instruction, no new agent.
- Limits to read the numbers with: replays are factory tasks (bash), not the owner's Rust or TypeScript projects; unattended runs pre-satisfy the plan gate; a model change between baseline and after runs confounds the comparison, so each run folder records the model id when T1.1 shows it is available; fewer review passes can lower in-harness finding counts without better code, which is why the fixed auditor counts are the main M1 figure.

## CI and deploy

- CI: `.github/workflows/test.yml` keeps running `bash tests/run-all.sh` on every pull request. New suites (`harness_guard`, `dup_blocks`, `replay`) join the list in `tests/run-all.sh`. No CI job calls a real model. The Windows jobs pick up T4.2 through the existing triggers.
- Deploy: none. Changes reach projects through `install.sh --upgrade` and `install.ps1 -Upgrade`, and this repo through the owner's own upgrade run.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| Cap per unattended run | US$5 ceiling, can overshoot | `capabilities/autonomous/run.sh:14,22` |
| Observed slice cost, for scale | A$9.58 (US$6.30) for a three-task slice, about A$3.19 a task | `docs/evals.md:93` (owner's session panel, test project S4) |
| One replay run (one task, judge included) | unknown | Not measured. T1.10 measures it |
| One fixed-auditor pass | unknown | Not measured |
| Baseline and after, build runs only | at most (ET count x `k` x US$5) per arm, plus overshoot | The cap above; ET count and `k` are Q4 |
| GitHub Actions minutes | unknown | Not checked |
| Tokens to build S1 to S4 | unknown | Not measured |

## OPEN QUESTIONS

1. Q1, where review sits. (a) Suggested: task checks on every task, both reviewers per task only for boundary tasks, both reviewers once per slice before the judge, every change security-reviewed before merge. (b) Security reviewer on every task, code reviewer once per slice. (c) Both per task, as today.
2. Q2, which agents stay. (a) Suggested: all stay; `developer` is offered, not mandatory; `code-reviewer`, `security-reviewer` and `judge` stay separate final checkers; `reader`, `architect`, `designer` unchanged. If the main session writes code it may run on the same model as the reviewers, so "a different model from the developer" holds only when `developer` is used. (b) As (a) and the judge folds into the slice code review. (c) Developer stays mandatory.
3. Q3, root copy. (a) Suggested: you run `bash install.sh --upgrade .` in your own terminal after each harness slice is merged, so the factory builds later slices with the new harness. (b) Once, after S3. The session never runs it, because the deny rules on the root `.claude/` and `CLAUDE.md` are there on purpose.
4. Q4, measurement size and spend. Runs per task per arm (suggested 3), the number of ETs (suggested 3), a total spend ceiling for S1 and S4, and whether you can add tasks from your own projects (they are not in this repo).
5. Q5, the duplicate check. Block a task on a new duplicate block from S2 (suggested, with `.github/duplicate-allowlist.txt` for reasoned exceptions, which counts as a boundary path), or report only. `MIN_LINES` is set from the baseline data, with your approval.
6. Q6, AC-5. Is a plain task's record (commits, `checks: pass`, head) plus the slice review row's verdicts over the slice range enough for "the review verdicts" of every task?
7. Q7, slice 8 is still open (`docs/plan/progress.md:7`, T3 `building`). Finish slice 8 first (suggested: it changes no harness text, and its records add to the baseline), or park it.
