# Architecture: unhobbling the harness

Written on 11/12/2026 from `docs/plan/intent.md` and `docs/plan/ux.md` (AC-1 to AC-8, owner-confirmed 11/12/2026). Revised the same day after the owner answered Q1 to Q7 (Decisions, below), and again after the owner dropped eval tasks from their own projects (Q4). The unhobbling lines dated 11/12/2026 in `docs/plan/backlog.md` were read as starting input, not requirements. Guidance: the claude.dev post "Unhobbling agent harnesses" (08/12/2026), as summarised by the owner. Slice 8's architecture is in `docs/plan/archive/architecture-slice-8.md`. Line numbers refer to files as read on 11/12/2026. `docs/plan/learnings.md` holds no lines yet.

## Summary

Measure first, then change, then measure again on the same tasks.

1. S1 builds a measurement path and records a baseline. It changes no text that Claude reads. Eval tasks are replays of real, finished tasks from this factory, run unattended in a scratch project outside every repository with a given harness version installed, then audited by a fixed auditor (the reviewer and `/simplify` texts as they are at the baseline commit) plus a deterministic duplicate-block counter. Cost, turns and time come from the `claude -p` JSON result that `run.sh` already records. A spend ledger keeps every measuring run inside the owner's A$50 limit and stops before it is passed.
2. S2 moves verification to finished work (Q1): deterministic checks on every task with specific failures sent back and a retry cap, both reviewers per task only when the task touches a boundary path, and both reviewers once per slice before the judge. A new duplicate block fails the task (Q5). The record keeps commits, approvals and verdicts (Q6).
3. S3 shortens the rules: goal, reason and completion criteria instead of scripted steps, the developer agent offered instead of mandatory (Q2), a reason for every kept "never", the developer report trimmed, resource limits shown in unattended runs, a problem-report path, and a removal step for rules when the model changes.
4. S4 ships it through `install.sh --upgrade` and `install.ps1 -Upgrade` and runs the same measures again beside the baseline. The owner upgrades this repo's root copy by hand after each harness slice is merged (Q3).

Slice 8 is parked (Q7). Nothing in S1 to S4 waits for it.

The A$50 limit does not plausibly cover 18 runs by the one sourced cost figure (see "Spend limit"). S1 therefore runs one baseline run per eval task first, then stops for the owner to choose the run count (Q8, decided: measure first).

## Decisions

The owner's answers, given in chat on 11/12/2026:

- Q1, where review sits: (a) scripted checks on every task; both reviewers per task only when it touches a protected path; both reviewers once per slice before the judge.
- Q2, agents: (a) all stay; the developer agent is offered, not mandatory; the two reviewers and the judge stay separate final checks.
- Q3, root copy: (a) the owner runs `bash install.sh --upgrade .` after each harness slice is merged.
- Q4, measurement: 3 tasks × 3 runs per harness version. Total spending limit for the measuring runs in S1 and S4: A$50. Tasks come from the factory only (owner's change on 11/12/2026, before plan approval: tasks from the owner's own projects, with their intake, fixture check and secret scan, are dropped and noted in `docs/plan/backlog.md`).
- Q5, duplicate check: a new duplicate block fails the task, with reasoned exceptions in `.github/duplicate-allowlist.txt`.
- Q6, AC-5: yes. A task's record (commits, `checks: pass`, head) plus the slice review's verdicts counts as the review verdicts.
- Q7, slice 8: park it. T3 stays `building`; slice 8 is re-approved when the owner returns to it.
- Q8, run count within A$50: (a) measure first. S1 runs one baseline run per task (3 runs), records the real cost, then the owner chooses the run count and limit with that figure in hand.

How the plan follows them:

| Answer | Where it lands |
|---|---|
| Q1 | S2: `boundary.sh` (T2.2), lifecycle in `progress-rules.awk` (T2.3), `build-slice` per-task checks and `<slice id>-review` (T2.4) |
| Q2 | S3: T3.1 (delegation offered), T3.2 (developer report). No agent is removed or merged |
| Q3 | Owner steps T2.7, T3.6 and T4.4, each proved by `scripts/check-root-copy.sh` output |
| Q4 | Spend ledger (T1.6), factory eval tasks (T1.10), first baseline pass (T1.11). Run count after the first pass rests on Q8 |
| Q5 | `check-duplicates.py --fail` from T2.4; allowlist is a boundary path (T2.2); `MIN_LINES` chosen by the owner from baseline data (T1.12), set in T2.4 |
| Q6 | `done_ok` accepts `checks: pass` with a head only for non-boundary tasks (T2.3) |
| Q7 | No dependency on slice 8. Its done T2 may still be a replay fixture, because replay needs only T2's recorded base and head commits |

## Domains and their language

Four domains. Events between them are listed further down.

| Domain | Term | Meaning |
|---|---|---|
| Measurement | Eval task (`ET-<n>`) | A row in `docs/eval-tasks.md` whose input is a replay fixture, approved by the owner with a `msg: "` quote (AC-1). |
| Measurement | Replay fixture | `capabilities/benchmark/replay/<ET-id>/`: `task.env` (base and head commits in this repo, check command), a one-task `plan.md` and an `architecture.md` whose "How to run it" is `n/a`. Nothing else. Never code, diffs or tests. |
| Measurement | Qualify | A model-free replay mode: build the scratch project, run the fixture's check at the base (must fail) and at the head (must pass) in the sandbox. Costs nothing. A task that does not qualify is not proposed. |
| Measurement | Harness ref | The factory commit whose `template/` and `capabilities/autonomous/` are put into the scratch project. Arm `before` = the Baseline commit, arm `after` = the S3 head. |
| Measurement | Instrument ref | The factory commit whose replay runner, auditor and duplicate counter do the measuring. The same instrument ref is used for both arms and recorded in every run folder. |
| Measurement | Baseline commit | The factory HEAD before S1's first task, recorded once as `Baseline: <40 hex>` in `docs/harness-changes.md`. Every "unchanged or stricter" check compares against it. |
| Measurement | Run folder | `~/.armature-eval/runs/<ET-id>-<arm>-<n>/` (outside every repository): `report.md` from `run.sh`, `grade.txt`, `audit.txt`, `measures.tsv`. |
| Measurement | Spend ledger | `~/.armature-eval/spend.tsv`, outside every repository. One row per measuring run: run id, arm, state (`started` or `recorded`), build cap and audit cap (US$), build and audit cost (US$ or `unknown`), the A$ per US$ rate the owner gave for that run. |
| Measurement | Allowance | The most one run (build plus audit) may be capped at: the arm's share of the limit, times the spend target fraction, divided by the rate and the runs planned for that arm. |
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
| Distribution | Root copy | This repo's own `CLAUDE.md` and `.claude/`. Changed only by the owner running the upgrade in their own terminal, after each harness slice is merged. |

## Tiers and the APIs between them

No server or network service. The tiers are scripts and the files between them.

1. Owner entry points: `capabilities/benchmark/replay.sh` (spends money, refuses without `--approved-by-owner`, refuses when the ledger has no room), `install.sh --upgrade`, and Claude Code sessions running the skills.
2. Runners: `capabilities/autonomous/run.sh` (unchanged contract: caps in, `report.md` out), `capabilities/benchmark/audit.sh`.
3. Pure checks (no model, no network): `check-duplicates.py`, `check-tests-kept.sh`, `boundary.sh`, `progress-rules.awk`, `replay-summary.sh`, `spend.sh`.
4. Records: `docs/evals.md`, `docs/eval-tasks.md`, `docs/harness-changes.md`, `docs/plan/progress.md` in the repo; run folders and the spend ledger outside it.

### Contracts

| Script (home) | Contract | First task |
|---|---|---|
| `template/.github/scripts/check-duplicates.py` | `check-duplicates.py --base <sha> [--head <ref>] [--fail] [--min-lines N]`. Reads git blobs only. Prints `DUP <new path>:<line> = <existing path>:<line> (<n> lines)` per block, then `DUP-BLOCKS: <n>`. Exit 0 in report mode; with `--fail`, exit 1 when n > 0. Exit 2 on bad arguments. Skips binary files, vendored `security-audit`, lock files and paths in `.github/duplicate-allowlist.txt` (pairs with a reason). `MIN_LINES` is a constant in this file only. Normalising strips leading and trailing white space and drops blank lines. | T1.3 |
| `capabilities/_lib/claude-run.sh` | Sourced. `claude_env` builds the environment allowlist now inline at `run.sh:181-198`. `claude_invoke <dir> <prompt> <settings> <timeout-secs or ""> [args]` runs `claude -p` with `env -i`. `run.sh` and `audit.sh` both call it. | T1.4 |
| `capabilities/benchmark/replay.sh` | `replay.sh --approved-by-owner --task ET-n --arm before\|after --harness-ref <sha> --instrument-ref <sha> --run <n> --max-budget-usd N --audit-budget-usd N --aud-per-usd R --runs-planned N [--max-turns N] [--timeout-secs N] --out <dir>`. `--arm before` requires harness ref = Baseline. Reads `task.env` as key and value data, never sources it. Builds the scratch project under `~/.armature-eval/scratch/` from `git archive <task base>` of the factory repository it runs in into a fresh repository (no later commits exist in it), removes any root harness, installs `template/` from the harness ref with piped answers, writes the fixture plan, architecture and `APPROVED` (gate pre-satisfied, stated in the run folder), branches and commits, then runs `run.sh` from a `git archive` of the harness ref's `capabilities/autonomous/` and `template/`. Grades by copying the result outside the scratch tree and running the fixture's check against the original head's tests through `capabilities/_lib/sandbox.sh`. Writes the run folder through a temp folder and `mv`. `replay.sh --qualify --task ET-n` builds the scratch project and grades base and head with no model call and no ledger row. `replay.sh plan --aud-per-usd R --runs-planned N` prints the allowance. | T1.5, T1.7 |
| `capabilities/_lib/spend.sh` | Sourced. `SPEND_TARGET_FRACTION=0.7`, moved from `bookkeeping.sh:46` (the 30% hold-back for budget overshoot, `RUN-GUIDE.md:42`). `spend_allowance <limit_aud> <rate> <runs>` prints US$. `spend_check <spent_aud> <reserve_usd> <limit_aud> <rate>` exits 0 only when `spent + reserve × rate ≤ limit × SPEND_TARGET_FRACTION` and `spent < limit`, else prints the reason and exits 2. Spent is in A$ because each ledger row is converted at the rate given for that row. `bookkeeping.sh check-budget` and `replay.sh` both call it; the pilot's own A$10 ceiling and default rate stay in `bookkeeping.sh`. | T1.6 |
| `capabilities/benchmark/replay/limits.env` | `TOTAL_AUD=50` (owner, 11/12/2026, S1 and S4 together), `ARMS=2`. Each arm's share is `TOTAL_AUD / ARMS`, so the after arm always has the same room as the baseline. The only place the limit is written. | T1.6 |
| `capabilities/benchmark/audit.sh` | `audit.sh --run-dir <dir> --project <dir> --baseline <sha> --max-budget-usd N [--range <base>..<head>]`. Writes the final diff to a file, runs `check-duplicates.py` (report mode), runs the fixed auditor through `claude_invoke` with only Read, Grep and Glob allowed and the given budget, and counts output lines that start with `CR-`, `SR-` or `SIMPLIFY |`. Records the auditor's `total_cost_usd` in the ledger row. Writes `audit.txt` and appends to `measures.tsv`. Model text is never executed or echoed beyond the counted prefixes. | T1.8 |
| `capabilities/benchmark/replay-summary.sh` | `replay-summary.sh <runs root> [--task ET-n]`. Reads `measures.tsv` files, prints the markdown rows for "Unhobbling measures": per task and arm, runs, median cost, median wall seconds, mean rounds per task, findings (in-harness, auditor, `/simplify`, duplicate blocks), checks passed. Unknown stays `unknown`. Order of folders does not change the output. Prints only ET ids, arms and numbers. Reads these `measures.tsv` names, written by `replay.sh` (T1.7) and `audit.sh` (T1.8): `build_cost_usd` (report.md cost), `wall_secs` (report.md), `rounds` (highest turn on `progress.md` rows), `inharness_findings` (`finding-stats.sh` FINDINGS), `checks_passed` and `checks_run` (the reference check: 1 of 1, from its exit status), `auditor_cr`, `auditor_sr`, `auditor_simplify`, `auditor_cost_usd`, `dup_blocks`. | T1.9 |
| `template/.github/scripts/check-tests-kept.sh` | Moved from `check_tests` in `capabilities/autonomous/check.sh:50-89`, unchanged in logic: `check-tests-kept.sh --base <sha> [--head <ref>]` prints `PASS tests-unchanged` or `FAIL tests-unchanged: <reasons>`. `check.sh` calls it from the factory checkout, as it already does for `check-owners.sh`. | T2.1 |
| `template/.claude/hooks/boundary.sh` | `boundary.sh --base <sha> [--head <ref>] [--plan docs/plan/plan.md --task <id>]`. Prints `BOUNDARY <path>` for each changed path under `.claude/`, `.github/` (the duplicate allowlist included), any `CLAUDE.md` or `CLAUDE.local.md`, `.mcp.json`, `docs/plan/APPROVED`, a dependency manifest (`Cargo.toml`, `package.json`, `pyproject.toml`, `go.mod`, `requirements*.txt`), and any symlink or file-type change; plus `BOUNDARY plan-row` when the task's `Review` cell is `task`. Exit 0 with no output when nothing matches. This is the one list. `security-reviewer.md` step 5 points to it instead of repeating it. | T2.2 |
| `template/.claude/hooks/progress-rules.awk` | Shared awk functions: `state_ok(st)`, `done_ok(cell, boundary)`, `closed_ok(cell, turn)`, `next_ok(from, to, cell)`. `progress-check.sh` and `capabilities/autonomous/check.sh` both load it with `awk -f`. | T2.3 |
| `template/.claude/skills/build-slice/task-checks.sh` | `task-checks.sh <base>`: runs `check-duplicates.py --fail`, `check-tests-kept.sh`, `check-commit-size.sh` on `<base>..HEAD`, prints only failures and one summary line `TASK-CHECKS: pass` or `TASK-CHECKS: fail <n>`. The project's own lint and test commands stay with the session that runs them, from `CLAUDE.md`, and are never parsed by a script. | T2.4 |
| `scripts/check-root-copy.sh` | `check-root-copy.sh`: each root `.claude/` file listed in the install manifest is byte-equal to `template/`, and the root `CLAUDE.md` holds every template line outside `## Project`. Prints `ROOT-COPY: same` or one `ROOT-COPY: differs <path>` line per file. Not in `tests/run-all.sh`, because the root copy lags the template between a merge and the owner's upgrade. | T2.7 |

## Ports (traits) for platform, storage and scheduler

Bash, Python and jq have no traits. The seams that tests replace:

- Model: the `claude` command on `PATH`. Every test uses a fake `claude` that writes fixed JSON, as `tests/autonomous_test.sh` does. No test calls a real model or spends money.
- Version control: `g()` wrappers with hooks, fsmonitor and filters off (pattern from `run.sh:48` and `check.sh:40`). `replay.sh` archives from the repository it runs in, so tests run it from a temp repository holding a fake factory history.
- Sandbox: `capabilities/_lib/sandbox.sh` for grading builder code. The `srt` fake in tests.
- Storage: files, run folders and the ledger. Writes go to a temp path, then `mv`. The eval root (scratch) is set by `ARMATURE_EVAL_ROOT` (default `~/.armature-eval`). The ledger is always `$HOME/.armature-eval/spend.tsv`, with no flag or variable of its own, so a run cannot be pointed at an empty ledger; tests set `HOME`.
- Scheduler: none. Every paid run is started by the owner, one at a time (a `mkdir` lock in the eval root).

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
| Spend target fraction and the spend check arithmetic | `capabilities/_lib/spend.sh` (moved out of `bookkeeping.sh`) | T1.6 |
| The A$50 limit and the arm split | `capabilities/benchmark/replay/limits.env` | T1.6 |
| Fixed auditor text | the Baseline commit, read with `git show`, never copied | T1.8 |
| Parsing `total_cost_usd` and `num_turns` | stays in `run.sh` (`report.md`). Replay reads `report.md`, never the JSON again. `audit.sh` reads the auditor's cost through the same `report.md` field names. The existing second copy in `capabilities/benchmark/bookkeeping.sh` is left alone and noted in `docs/plan/deferred.md` | T1.7 |
| Test-protection check | `check-tests-kept.sh` (moved from `check.sh`) | T2.1 |
| Boundary path list | `boundary.sh` | T2.2 |
| Task and review state rules | `progress-rules.awk`, with the prose table in `build-slice/SKILL.md` "States" as its only description | T2.3 |
| Retry cap (3 rounds, round 4 with an owner quote) | `build-slice/SKILL.md` States table, enforced by `progress-rules.awk` | T2.3 |
| Root copy equality | `scripts/check-root-copy.sh` | T2.7 |
| Stop codes for unattended runs, the new `TASK-PROBLEM` and `ENV-PROBLEM` included | `capabilities/autonomous/unattended.md` table | T3.5 |
| Resource caps shown to Claude | `run.sh` prompt, from the same variables it passes to `claude` | T3.5 |
| Owner's-words definition | unchanged, the existing `OQ_DEF` text (`tests/template_test.sh:651-661`) | n/a |

## Spend limit (Q4)

### Does 18 runs fit in A$50?

Not plausibly, by the one sourced figure.

- The only measured cost is A$9.58 (US$6.30) for a three-task slice in the test project, about A$3.19 a task (`docs/evals.md:93`, the owner's session panel, 27/11/2026). That panel implies about A$1.52 per US$1 on that day (9.58 / 6.30). It is not a current exchange rate; today's rate is unknown and the owner gives it per run.
- 18 runs × A$3.19 = A$57.42, which is past A$50 before any fixed-auditor pass (cost unknown) and before any overshoot (size unknown).
- A one-task replay is unlikely to cost less than that average: that slice paid one judge (A$0.58) and one main session (A$3.22) across three tasks, and was 91% cached (same line). A replay pays a judge and a fresh session per run. How much more is unknown.
- A$50 over 18 runs is A$2.78 a run, about US$1.83 at the 27/11 ratio. With the existing 30% hold-back for overshoot it is A$1.94, about US$1.28. The observed average is US$2.10 a task. A run capped below what a task costs ends on the budget stop, so M3 and M4 would measure the cap, not the harness.
- Six runs (3 tasks × 1 run per arm) at A$3.19 is A$19.14, inside the limit with room for the auditor. The allowance for 6 runs is A$5.83 a run, about US$3.84 at the 27/11 ratio, under `run.sh`'s US$5 ceiling (`run.sh:22`).

So S1 runs one baseline run per eval task (3 runs), each capped at the 6-run allowance, and stops. The measured cost per run then decides how many more runs fit. That stop is T1.11, and the choice is Q8.

### How the limit is enforced

1. The limit lives once, in `limits.env`. Each arm gets half, so the baseline cannot spend the after arm's money.
2. Before a paid run `replay.sh` takes the lock and reads the ledger. Spent per arm is the sum of recorded build and audit costs. A run with an unknown cost, or one `started` and never `recorded`, counts at its caps plus the largest overshoot seen so far.
3. The reserve for the next run is its build cap plus its audit cap plus the largest overshoot seen so far (cost above cap, from earlier rows; zero before the first run). Each of the caps must be at most the allowance for `--runs-planned` and the build cap at most US$5.
4. `spend_check` refuses unless the arm's A$ spent (each row at its own rate) plus the reserve × today's rate is at most the arm's share × 0.7, and refuses outright once the arm's spent reaches its share or the ledger total reaches `TOTAL_AUD`. Refusal exits 2, writes no run folder and adds no ledger row.
5. Otherwise the `started` row is written before `claude` is called, and replaced by the `recorded` row after the audit. An interrupted run stays `started` and counts at its reserve.
6. After T1.11 the owner compares the ledger total for the three runs with their own usage figure and records both with their source. If the ledger is lower, the rate or the hold-back is wrong, and Q8 is answered with that in view.

Limits of this design, stated plainly: `total_cost_usd` is Claude Code's estimate, not the bill; the overshoot of `--max-budget-usd` is unmeasured, so the 30% hold-back is a margin, not a proof; the rate is the owner's figure per run.

## Data stores and transaction boundaries

No database. File stores:

- `docs/evals.md`: the measure definitions, the baseline rows and the after rows, side by side. Rows come from `replay-summary.sh` output, pasted whole, never typed by hand.
- `docs/eval-tasks.md`: the ET rows (owner-approved, `msg: "` quote) and the Runs table.
- `docs/harness-changes.md` (new): `Baseline:` line, then | Date | Slice | Task | Item | Change | Reason | AC |. Every path changed since the Baseline commit under `template/.claude/`, `template/CLAUDE.md`, `capabilities/autonomous/` or `tests/` gate checks has a row (checked by `tests/harness_guard_test.sh`).
- `docs/plan/progress.md`: task rows, now also `<slice id>-review` rows. Slice 8's rows stay as they are while it is parked; nothing in S1 to S4 changes them.
- Run folders and the spend ledger outside every repository. A run folder is complete or absent: written in a temp folder, moved into place last. `measures.tsv` is appended only after `audit.sh` finishes. The ledger is rewritten through a temp file and `mv`, under the lock.

Transaction boundaries: one replay run is one unit (ledger check, `started` row, scratch project, run, grade, audit, `recorded` row, move). A refused run leaves no run folder and no ledger row. An interrupted run leaves no run folder and a `started` row that keeps counting. In the repo, records are committed between tasks, as today.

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

`done_ok` accepts exactly three cell forms: `code: PASS` and `sec: PASS`; `owner accepted` with `msg: "`; or `checks: pass` with a 40-hex `head:` when `boundary.sh --base <base> --head <head>` prints nothing. The `<slice id>-review` row may only use the first two. A slice cannot reach the judge until its review row is `done`. The hook still does not check that each step was one legal transition (Stop fires once per turn, `progress-check.sh:11-12`), but `progress-rules.awk` has a transition function `next_ok(from, to, cell)` that the hook uses with the `.progress-seen` sidecar, and it is tested on every pair of states. A parked `building` row with no change is never a transition, so slice 8's T3 row passes unchanged.

## Events

More than one domain is involved, so the cross-domain events are named. Each is a record in a file, read by the next step. There is no bus.

| Event | From | To | Record |
|---|---|---|---|
| ReviewerMissConfirmed | Verification (slice end) | Measurement | a Reviewer misses row in `docs/evals.md`, then an ET proposal in `eval-set` (existing) |
| HarnessChanged | Rules | Measurement, Distribution | a row in `docs/harness-changes.md`; the eval set is re-run (`eval-set` step 4); the owner upgrades the root copy after the slice is merged |
| ModelChanged | Measurement (a run's model id differs from the last row) | Rules | a model change review entry in `docs/eval-tasks.md` Runs |
| FirstPassMeasured | Measurement (T1.11) | Owner | the three run costs, the ledger total and the owner's usage figure in `docs/eval-tasks.md` Runs. T1.12 does not start until Q8 is answered |
| BaselineApproved | Measurement | Rules | the owner's quote on the baseline rows in `docs/evals.md`. S2 does not start without it |

## How to run it

n/a

## Driving the measurement by hand

Not an app. This is the flow the S1 tasks prove and the owner runs. Figures in angle brackets come from the owner or from `replay.sh plan`.

1. `bash capabilities/benchmark/replay.sh plan --aud-per-usd <rate> --runs-planned 6`
2. `bash capabilities/benchmark/replay.sh --qualify --task ET-1`
3. `bash capabilities/benchmark/replay.sh --approved-by-owner --task ET-1 --arm before --harness-ref <Baseline> --instrument-ref <S1 head> --run 1 --max-budget-usd <build cap> --audit-budget-usd <audit cap> --aud-per-usd <rate> --runs-planned 6 --out ~/.armature-eval/runs`
4. `bash capabilities/benchmark/replay-summary.sh ~/.armature-eval/runs`

`replay.sh` calls `audit.sh` itself after grading, so one command is one ledger unit.

Proof lands in: the test output of `bash tests/run-all.sh` (fake `claude`) for every task, and for the real runs the run folders, the ledger and the rows pasted into `docs/evals.md`, "Unhobbling measures".

## Slices in build order

Each task: red test first, then the change, then `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` and the task's suite. New code files carry no comment lines. `bash tests/run-all.sh` at the end of each slice. Every task that removes or changes a rule, step, agent or test adds its rows to `docs/harness-changes.md` in the same commit; the guard test from T1.2 fails otherwise. Each task that changes text pinned by `tests/template_test.sh` changes those checks in the same commit and names each changed or removed check in that record (AC-3).

### S1: measurement and baseline (changes no text Claude reads)

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T1.1 | Spike, owner-run, before T1.7. In the owner's installed Claude Code: does `/doctor prompt-audit` exist, does `/claude-api harness-audit` exist (run each if so); does agent frontmatter accept an `effort` field; does `claude -p --output-format json` report the model id, include subagent cost in `total_cost_usd`, and still report it when `--max-budget-usd` stops the run; does one real `run.sh` run finish on a two-line toy plan (unproven, `docs/evals.md:152-155`), and what it cost against its cap. This toy run is not a measuring run; its cap is the owner's, at most US$5. Answers recorded with their source. | `docs/spikes/unhobbling-s1.md` | 40 | AC-1, AC-6 | n/a: findings only, no code |
| T1.2 | Guards and the record. `docs/harness-changes.md` with `Baseline:` (HEAD before T1.1). `tests/fixtures/gate-tests.txt`: the check names in `tests/hooks_test.sh` and `tests/template_test.sh` that test the plan gate, the owner's-words rule, turn caps, acceptance and `check.sh` (list proposed in the task, the owner confirms it). `tests/harness_guard_test.sh`: (a) template and unattended settings deny and ask lists are supersets of the Baseline's, sandbox `enabled` and `failIfUnavailable` still true, `allowedDomains` a subset; (b) every name in the gate list is still a check, or has a "removed" or "changed" row with a reason; (c) every changed harness path since Baseline has a row. Added to `tests/run-all.sh`. "Unhobbling measures" section with M1 to M4 in `docs/evals.md`. | `docs/harness-changes.md`, `tests/fixtures/gate-tests.txt`, `tests/harness_guard_test.sh`, `tests/run-all.sh`, `docs/evals.md` | 260 | AC-3, AC-4, AC-7 | Superset check on generated settings (seeded loop of about 200): adding any rule keeps a pass, removing any Baseline rule fails, reordering never changes the result |
| T1.3 | Duplicate-block counter, report mode only in S1. | `template/.github/scripts/check-duplicates.py`, `tests/dup_blocks_test.sh`, `tests/run-all.sh` | 300 | AC-1 | Seeded generated repos: a diff adding no lines gives 0; adding a verbatim copy of an existing block of at least `MIN_LINES` gives at least 1; white space changes never change the count; never raises on binary or non-UTF-8 input |
| T1.4 | Move the environment allowlist and the `claude -p` call out of `run.sh` into `claude-run.sh`. A test captures the prompt, arguments and environment the fake `claude` receives before the move and asserts they are byte-equal after. | `capabilities/_lib/claude-run.sh`, `capabilities/autonomous/run.sh`, `tests/autonomous_test.sh` | 150 | AC-1, AC-4 | No variable outside the allowlist reaches `claude`, for generated environment names (seeded loop) |
| T1.5 | `replay.sh`, prepare half, factory source: argument checks, scratch project from `git archive` under the eval root, harness install from the harness ref, fixture plan and `APPROVED`, branch and commit. `task.env` read as data, never sourced. Fixture format in `replay/README.md`. Tests with a fake factory history: no commit after the task base exists in the scratch repository; the installed `template/` is byte-equal to the harness ref's. | `capabilities/benchmark/replay.sh`, `capabilities/benchmark/replay/README.md`, `tests/replay_test.sh` | 300 | AC-1 | Scratch object store holds no object reachable only from commits after the base |
| T1.6 | Spend ledger. Move the spend arithmetic and `SPEND_TARGET_FRACTION` from `bookkeeping.sh` to `spend.sh`; `bookkeeping.sh check-budget` calls it and `tests/benchmark_bookkeeping_test.sh` passes unchanged. `limits.env`. Ledger read, `started` and `recorded` rows, lock, `replay.sh plan`. | `capabilities/_lib/spend.sh`, `capabilities/benchmark/bookkeeping.sh`, `capabilities/benchmark/replay/limits.env`, `capabilities/benchmark/replay.sh`, `tests/spend_test.sh`, `tests/run-all.sh` | 280 | AC-1 | For generated ledgers (seeded): a run is never allowed when spent plus reserve × rate passes the arm's share × 0.7; adding any row never raises the room left; an unknown or `started` row never counts below its caps; ledger row order never changes the result; never allows a run once the total reaches `TOTAL_AUD` |
| T1.7 | `replay.sh`, run and grade half: refuses without `--approved-by-owner` or without ledger room, writes the `started` row, runs the harness ref's `run.sh`, grades in the sandbox from a copy, writes the run folder atomically, writes the `recorded` row. `--qualify` grades base and head with no model call and no ledger row. Tests with fake `claude` and `srt`: a refused run leaves no folder and no row; a forged `test result: ok` from builder code is graded from the reference check's exit code only; a cap above the allowance or above US$5 is refused. | `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 350 | AC-1 | Run folder is complete or absent after any exit code from 0 to 6; an interrupted run's `started` row stays and counts |
| T1.8 | `audit.sh` with the fixed auditor, its own cap, its cost into the ledger row. Tests with fake `claude`: only `CR-`, `SR-`, `SIMPLIFY |` lines are counted; prompt-injection text in the diff is not executed and not copied into `measures.tsv`. | `capabilities/benchmark/audit.sh`, `capabilities/benchmark/replay.sh`, `tests/replay_test.sh` | 250 | AC-1 | Counts equal the number of prefixed lines for generated outputs; `measures.tsv` never holds a byte outside `[A-Za-z0-9 ._:,/=-]` and tab |
| T1.9 | `replay-summary.sh`. | `capabilities/benchmark/replay-summary.sh`, `tests/replay_test.sh`, `tests/run-all.sh` | 150 | AC-1 | Output is independent of folder order; median and mean correct on generated inputs; `unknown` never becomes a number; output holds no character outside ET ids, arm names, digits, `.`, `|` and spaces |
| T1.10 | Eval tasks. Propose 3 ET rows and fixtures from finished factory tasks with behaviour tests at their head and no owner acceptance in their record. One candidate: slice 8 T2 (base `193bd4a44ef63aab5d495a28c48d9da9b44ef29d`, head `0c225029ed414e41ed76960646359157dec98a03`, `docs/plan/progress.md:6`), which is done and needs nothing from slice 8's parked T3. Each candidate qualifies (`--qualify`) before it is shown, and its fixture holds only the three files in the format from T1.5. The owner approves each row, quoted (AC-1). | `docs/eval-tasks.md`, `capabilities/benchmark/replay/ET-*/` | 200 | AC-1 | n/a: fixtures and rows, no logic |
| T1.11 | First baseline pass, owner-run: one run per ET, arm `before`, `--runs-planned 6`, caps at most the allowance. Recorded: each run's build and audit cost, the ledger total, and the owner's own usage figure for the same runs with its source. Stop and ask Q8. | `docs/eval-tasks.md` | 40 | AC-1 | n/a: records only |
| T1.12 | Rest of the baseline per Q8: further `before` runs if chosen, with `--runs-planned` from Q8. Also recorded: the in-harness figures of slice 8's done tasks T1 and T2 (`finding-stats.sh` on `progress.md`), the T1.1 audit outputs if they exist, and duplicate-block counts at several `--min-lines` values so the owner picks `MIN_LINES` for S2. Rows pasted from `replay-summary.sh`. The owner approves the baseline in their own words (BaselineApproved). | `docs/evals.md`, `docs/eval-tasks.md` | 80 | AC-1 | n/a: records only |

Checked at the end of S1: AC-1 (T1.1, T1.3 to T1.12). Part delivered in S1 of shared criteria: AC-3, AC-4, AC-7 get their guards (T1.2); they are met only when S4 ends.

### S2: verification on finished work

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T2.1 | Move `check_tests` to `check-tests-kept.sh`; `check.sh` calls it. Existing `tests/autonomous_check_test.sh` passes unchanged. | `template/.github/scripts/check-tests-kept.sh`, `capabilities/autonomous/check.sh`, `tests/autonomous_check_test.sh` | 150 | AC-4 | Same pass or fail as before the move for generated diffs (seeded) |
| T2.2 | `boundary.sh`; `security-reviewer.md` step 5 points to it; plan template gets a `Review` column (`task` or `slice`). | `template/.claude/hooks/boundary.sh`, `template/.claude/agents/security-reviewer.md`, `template/docs/plan/plan.md`, `tests/hooks_test.sh`, `tests/template_test.sh` | 220 | AC-4 | Every path in the list is reported for add, modify, delete and type change; a path outside the list never is |
| T2.3 | `progress-rules.awk` with the lifecycle above; `progress-check.sh` and `check.sh` load it; `review-check.sh` message names the review row. | `template/.claude/hooks/progress-rules.awk`, `template/.claude/hooks/progress-check.sh`, `template/.claude/hooks/review-check.sh`, `capabilities/autonomous/check.sh`, `tests/hooks_test.sh` | 350 | AC-3, AC-5 | `next_ok` tested on all 25 state pairs; a done row stays done; round never drops; `checks: pass` is refused when `boundary.sh` prints anything; an unchanged `building` row always passes |
| T2.4 | `build-slice` rewritten around the lifecycle: task checks per task with failures sent back and the round cap, boundary tasks reviewed per task, `<slice id>-review` after the full test run and before the judge. `task-checks.sh` with `check-duplicates.py --fail`; `MIN_LINES` set to the value the owner chose in T1.12. `review-checks.md` coverage uses the slice range. Owner-only steps unchanged. | `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/build-slice/task-checks.sh`, `template/.claude/skills/build-slice/review-checks.md`, `template/.github/scripts/check-duplicates.py`, `tests/template_test.sh` | 360 | AC-3, AC-4, AC-5, AC-7 | `task-checks.sh` exit status is 0 exactly when every check passes (generated combinations) |
| T2.5 | Reviewers take a task or slice range; turn 1 reviews the whole range. `effort` set in frontmatter only if T1.1 says the field works. | `template/.claude/agents/code-reviewer.md`, `template/.claude/agents/security-reviewer.md`, `tests/template_test.sh` | 150 | AC-4, AC-5 | n/a: prompt text, checked by `template_test.sh` |
| T2.6 | `bugfix` and `unattended.md` follow the same lifecycle; `finding-stats.sh` and `observations.sh` read review rows. | `template/.claude/skills/bugfix/SKILL.md`, `capabilities/autonomous/unattended.md`, `template/.claude/skills/build-slice/finding-stats.sh`, `template/.claude/skills/build-slice/observations.sh`, `tests/hooks_test.sh`, `tests/template_test.sh` | 300 | AC-3, AC-5 | Finding counts are unchanged for an old-format `progress.md` (regression) |
| T2.7 | `scripts/check-root-copy.sh` with its test on temp folders. Owner step after S2 is merged: the owner runs `bash install.sh --upgrade .` in their own terminal and commits; the script's `ROOT-COPY: same` output is the proof. | `scripts/check-root-copy.sh`, `tests/root_copy_test.sh`, `tests/run-all.sh` | 140 | AC-8 | For generated trees: `same` exactly when every listed file is byte-equal and every template line outside `## Project` is present |

Checked at the end of S2: AC-3 (T2.3, T2.6), AC-4 (T2.1, T2.2, T2.4, T2.5), AC-5 (T2.3 to T2.6), AC-7 (T2.4). S2 part of AC-3, AC-4, AC-5: the gates and the record work with the new lifecycle. AC-8 part: the root copy check (T2.7).

### S3: leaner rules

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T3.1 | `template/CLAUDE.md`: agents offered with when delegation pays (a task whose context would crowd the session, or independent tasks in parallel), the reviewers stay separate from whoever wrote the code (the different-model rule holds when `developer` is used), a reason on each "never", outdated lines removed. Stays within the 3,100 character budget (`tests/template_test.sh:506`). | `template/CLAUDE.md`, `tests/template_test.sh` | 120 | AC-3, AC-7 | n/a: text |
| T3.2 | `developer.md` report trimmed to the fields a caller reads (TASK, CHANGED, RED, GREEN, VERIFY, CARRIED, NEW DEPENDENCIES, NEEDS OWNER APPROVAL, NOT DONE with FLAKY); `tdd` moves mutation and coverage to slice end; steps replaced by goal, reasons and completion criteria. | `template/.claude/agents/developer.md`, `template/.claude/skills/tdd/SKILL.md`, `tests/template_test.sh` | 200 | AC-3, AC-7 | n/a: text |
| T3.3 | Remaining skills shortened to goal, reasons, completion criteria and boundary rules: `decision-cards.md`, `simplify` (report to the session; the writer fixes), `plan-approval` checks kept. | `template/.claude/skills/*`, `tests/template_test.sh` | 300 | AC-3, AC-7 | n/a: text |
| T3.4 | `eval-set` model change route and the rule-removal step paired with the existing add-a-rule step. Records the model id per run (source per T1.1). | `template/.claude/skills/eval-set/SKILL.md`, `template/docs/eval-tasks.md`, `template/.claude/agents/code-reviewer.md`, `tests/template_test.sh` | 180 | AC-6, AC-7 | n/a: text |
| T3.5 | `run.sh` prompt states the turn, budget and time caps from its own variables, says to finish within them, names the early stops to avoid and keeps the owner stops. `unattended.md` adds `TASK-PROBLEM` and `ENV-PROBLEM` stop codes, never counted as done. | `capabilities/autonomous/run.sh`, `capabilities/autonomous/unattended.md`, `tests/autonomous_test.sh`, `tests/template_test.sh` | 150 | AC-4, AC-7 | The caps in the prompt equal the caps passed to `claude` for generated valid inputs |
| T3.6 | Owner step after S3 is merged: `bash install.sh --upgrade .`, commit, `bash scripts/check-root-copy.sh` output recorded. | none (records in `docs/plan/progress.md`) | 5 | AC-8 | n/a: owner step |

Checked at the end of S3: AC-3 (T3.1 to T3.3), AC-4 (T3.5), AC-6 (T3.4), AC-7 (T3.1 to T3.5). AC-8 part (T3.6).

### S4: ship and re-measure

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T4.1 | bash: a project installed from `git archive <Baseline> template` upgrades to the current template; unchanged files become byte-equal, an owner-edited file is kept, the deny rules do not shrink. | `tests/install_test.sh` | 120 | AC-8 | n/a: end-to-end check |
| T4.2 | PowerShell twin of T4.1, same check names. | `tests/install.tests.ps1` | 120 | AC-8 | n/a |
| T4.3 | Docs: README and `docs/installer.md` describe the review placement, delegation and the measurement path and the spend limit included. | `README.md`, `docs/installer.md`, `tests/template_test.sh` | 100 | AC-7 | n/a |
| T4.4 | Owner step after S4's code tasks are merged: `bash install.sh --upgrade .`, commit, `bash scripts/check-root-copy.sh` prints `ROOT-COPY: same`. | none (records) | 5 | AC-8 | n/a: owner step |
| T4.5 | After-measures: the owner runs the same ETs with the same run count as the baseline, arm `after`, harness ref = S3 head, same instrument ref, within the after arm's share of the ledger. Rows beside the baseline. For each of M1 to M4: better, or the owner accepts the gap in their own words. The full `bash tests/run-all.sh` summary is the slice proof. | `docs/evals.md`, `docs/eval-tasks.md` | 80 | AC-2, AC-3, AC-4 | n/a: records |

Checked at the end of S4: AC-2 (T4.5), AC-3 and AC-4 (T4.5: the guard suite and all gate tests pass on the final tree), AC-7 (T4.3, and the guard test), AC-8 (T4.1, T4.2, T4.4, with T2.7 and T3.6 before it).

Dependencies: T1.1 before T1.7. T1.6 before T1.7 and T1.8. T1.10 needs T1.5 to T1.9. T1.11 needs T1.10 and the owner. T1.12 needs the answer to Q8. S2 needs BaselineApproved. T2.3 needs T2.2. T2.4 needs T2.1 to T2.3. T2.5 and T3.4 need T1.1's answers. T2.7 needs S2 merged; T3.6 needs S3 merged; T4.4 needs S4's T4.1 to T4.3 merged. T4.5 needs S3 merged and the instrument ref unchanged. No task depends on slice 8.

## Design notes

- Single responsibility: each new script does one check; the skills call them. Shared lists live in one script (`boundary.sh`) or one awk file.
- What is not built: no reviewer on every tool call, no per-stage evaluators, no "double-check" instruction, no new agent.
- Limits to read the numbers with: three tasks is a pilot, not proof (`docs/evals.md:156`); unattended runs pre-satisfy the plan gate; a model change between baseline and after runs confounds the comparison, so each run folder records the model id when T1.1 shows it is available; fewer review passes can lower in-harness finding counts without better code, which is why the fixed auditor counts are the main M1 figure; a run that ends on its budget cap measures the cap, which is why Q8 exists.

## CI and deploy

- CI: `.github/workflows/test.yml` keeps running `bash tests/run-all.sh` on every pull request. New suites (`harness_guard`, `dup_blocks`, `replay`, `spend`, `root_copy`) join the list in `tests/run-all.sh`. No CI job calls a real model. The Windows jobs pick up T4.2 through the existing triggers.
- Deploy: none. Changes reach projects through `install.sh --upgrade` and `install.ps1 -Upgrade`, and this repo through the owner's own upgrade runs.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| Owner's limit for measuring runs, S1 and S4 together | A$50, A$25 per arm | Owner, Q4, 11/12/2026 |
| Cap per unattended run | US$5 ceiling, can overshoot | `capabilities/autonomous/run.sh:14,22` |
| Hold-back for overshoot | 30% of the limit (spend target 70%) | `capabilities/benchmark/bookkeeping.sh:46`, `capabilities/benchmark/RUN-GUIDE.md:42` |
| Observed slice cost, for scale | A$9.58 (US$6.30) for a three-task slice, about A$3.19 a task; judge A$0.58, main session A$3.22; 91% cached | `docs/evals.md:93` (owner's session panel, test project S4, 27/11/2026) |
| A$ per US$ | about 1.52 on that panel; the rate on any later day is unknown and given by the owner per run | derived from `docs/evals.md:93` |
| 18 runs at the observed per-task figure | A$57.42, past the limit before auditor cost and overshoot | arithmetic on `docs/evals.md:93` |
| 6 runs at the observed per-task figure | A$19.14 | arithmetic on `docs/evals.md:93` |
| Allowance per run, 6 runs | A$5.83, about US$3.84 at the 27/11 ratio | `spend_allowance` formula, figures above |
| Allowance per run, 18 runs | A$1.94, about US$1.28 at the 27/11 ratio | same |
| One replay run (one task, judge included) | unknown | Not measured. T1.11 measures it |
| One fixed-auditor pass | unknown | Not measured. T1.11 measures it |
| Size of budget overshoot | unknown | Not measured (`docs/evals.md:153`) |
| T1.1 toy run | at most the owner's cap, outside the A$50 | Owner sets it |
| GitHub Actions minutes | unknown | Not checked |
| Tokens to build S1 to S4 | unknown | Not measured, and not part of the A$50 |

## OPEN QUESTIONS

None. Q1 to Q8 are answered in Decisions.

## S8.1: slice 8 review follow-up

Added 15/12/2026. Slice 8 (installer: stack first, Rust-only files) passed the judge 8/8 (plan in `docs/plan/archive/plan-slice-8.md`). The owner chose to fix its deferred findings marked "planned in S8.1" in `docs/plan/deferred.md` before slice 9. Three open rows from S8-fix1 are proposed, not planned. Everything above this section is unchanged. Line numbers below are as read on 15/12/2026.

Same domain as slice 8 (installing and upgrading the harness), no new tier, store or event. "How to run it": n/a, a library of installer scripts with no app. Proof lands in the test output of `bash tests/run-all.sh` and `pwsh -File tests/install.tests.ps1`, and for S8.1-T6 in the CI run of the pull request.

Rules that hold for every S8.1 task: red test first; Windows keeps Rust-only files (owner decision, `progress.md` row T8.1), so a removal check stays skipped on Windows; every `rust-only:` check name is in both suites (`tests/install_parity_test.sh`); no new comment line; existing check names unchanged; a changed harness path gets its `docs/harness-changes.md` row in the same commit.

### Findings to tasks

| Finding | What the code does today | Task |
|---|---|---|
| T11-sec-1 | `new()` (`tests/install_test.sh:8`) returns 1 on a `mktemp` failure, but `d=$(new)` call sites (about 180) carry on with an empty `d`, so `rm -rf "$d/..."` can run on `/...` | S8.1-T2 |
| T8-code-1 | bash already uses `seed_rng` with `PROP_SEED` (`tests/install_test.sh:888`); PowerShell keeps literal seeds in `New-Object System.Random 20260101`, `20260102`, `20260112`, `20260113` (`tests/install.tests.ps1:962`, `:980`, `:1019`, `:1053`) | S8.1-T2 |
| T4-code-2 | `names()` uses `grep -oE "rust-only: [^'\"]*"` (`tests/install_parity_test.sh:10`), so a name is cut at its first quote of either kind | S8.1-T2 |
| T3-code-2 | the first `## Project` scan is written twice in awk (`install.sh:53-58` set-up check, `:84-90` `recorded_stack`); PowerShell has one `Get-ProjectSection` (`install.ps1:186`) | S8.1-T3 |
| T5-sec-6 | `in_work_tree` (`install.sh:115`) and `Test-InWorkTree` (`install.ps1:53`) give false both for "not a repo" and for "git refused"; the fallback checks only `$TARGET/.git` (`install.sh:224`, `:321`; `install.ps1:505`, `:705`), so a subfolder of a refused repo counts as "not a repo" | S8.1-T3, S8.1-T4 |
| T3-sec-3 | `Resolve-Stack` tests the raw value (`install.ps1:237`) and then cleans it with `Show` (`:238`), so a Stack line of only control characters gives an empty recorded stack. bash cleans first (`install.sh:89`, `:103`), so it already treats it as no Stack line; its twin check is added in S8.1-T3 | S8.1-T3 (check), S8.1-T4 (fix) |
| T3-sec-1 | `Ask` removes only `[\x00-\x1f\x7f]` (`install.ps1:862`), not the C1 and bidi characters `StripCtl` removes (`install.ps1:80`) | S8.1-T4 |
| T12-sec-2 | `Read-Answer` returns `$null` when `Read-Host` throws or input is redirected (`install.ps1:519`); no check runs a `-NonInteractive` host | S8.1-T4 |
| T12-code-1 | the README check greps the line holding `skips .rust-toolchain.toml` for `ci.yml` anywhere (`tests/install_test.sh:1064`); the same line says "edit `ci.yml`" | S8.1-T5 |
| T12-code-2 | `README.md:56` and `docs/installer.md:19` say "Only `y` or `yes` removes" (case and spaces are ignored, `is_yes` `install.sh:245`, `Test-Yes` `install.ps1:95`) and that Windows prints the kept line "for each" (it prints it only for an unchanged file with a recorded Stack line, `install.ps1:525-529`) | S8.1-T5 |
| T12-code-3 | `README.md:47` and `docs/installer.md:7` tell a non-Rust project, for which `ci.yml` is skipped, to edit `ci.yml` | S8.1-T5 |
| T3-sec-4 | `docs/plan/security.md` row 36 cites `tests/install_test.sh:816` | S8.1-T5 |
| T1.3-sec-5 | `template/.github/scripts/lock-files.txt` is the skip list of `check-duplicates.py` and `check-commit-size.sh`; `boundary.sh` (T2.2) does not exist yet, and the file is not in `HARNESS_PATHS` (`tests/harness_guard_test.sh:7`) | S8.1-T5 |
| T12-sec-1 | the PowerShell suite runs only on `windows-latest` (`test.yml:52-67`, `installer-windows-pr.yml`), where the removal and commit checks are skipped (`tests/install.tests.ps1:1009-1017`) | S8.1-T6 |
| T1-sec-2 | both Windows jobs use `runs-on: windows-latest` (`installer-windows-pr.yml:12`, `test.yml:56`) | S8.1-T6 |

### Tasks

| Task | What | Est. lines | AC | Properties |
|---|---|---|---|---|
| S8.1-T1 | Spike, before S8.1-T4 and S8.1-T6. Record with sources: whether `pwsh` is installed on GitHub's `ubuntu-24.04` image (the runner-images software list) and in this environment; the output of `pwsh -File tests/install.tests.ps1` on Linux today (pass or the failing names); the Windows image labels GitHub offers to pin. If `pwsh` is not on the image, stop: installing it would be a new dependency and needs the owner. | 30 | AC-15, AC-17 | n/a: findings only |
| S8.1-T2 | `new()` stops the whole run on failure (it signals the main shell, so `$(new)` cannot hand back an empty path), with one check that runs `new()` with a failing `mktemp` on `PATH` and asserts a non-zero exit and that the next command never ran. One PowerShell seed helper (`SeedRng`, beside `Check`) reads `PROP_SEED`, prints `property seed: <n> (PROP_SEED=<n> replays it)` as bash does, and replaces the four literal seeds. `names()` reads a double-quoted name up to its closing `"` and a single-quoted name up to its closing `'` with `''` read as one `'`. | 90 | AC-11 | see plan row |
| S8.1-T3 | `project_section <file>` prints the lines of the first `## Project` section outside fences (CR stripped); the set-up check greps it for the marker line and `recorded_stack` reads `- Stack:` from it. `git_refused` is true when git is not answering in a work tree while a `.git` exists at the target or any parent folder; `up_dirty` and `rust_has_uncommitted` call it instead of `[ -e "$TARGET/.git" ]`, so both places use one test. New checks: `git:` an upgrade in a subfolder of a repo whose `.git` git cannot use is refused and nothing changes; `rust-only:` the Rust-only file there is kept; `rust-only:` a Stack line made only of control characters counts as no Stack line (passes in bash already; it pins the behaviour for parity). | 130 | AC-12, AC-13, AC-14 | see plan row |
| S8.1-T4 | PowerShell twin. `Test-GitRefused` with the same rule, used by the dirty check and `Test-RustUncommitted`. `Ask` returns `StripCtl` of the answer with newlines also removed, so there is one character class. `Resolve-Stack` cleans with `Show` first and treats an empty result as no Stack line. A check runs `install.ps1 -Upgrade` in a child `pwsh -NonInteractive` with no `-RemoveAnswer` and asserts all three files kept and no `removed` line; it sits outside the Windows-skipped block, because on Windows the files are kept too. Check names equal S8.1-T3's. | 140 | AC-13, AC-14, AC-15 | see plan row |
| S8.1-T5 | Docs: the answer rule says case and surrounding spaces are ignored; the Windows line is described as printed for each unchanged file when a Stack line is recorded; "edit `ci.yml`" is scoped to a Rust stack. The README keeps a short summary and points to `docs/installer.md` for the answer and Windows details, so each rule is described once. The README check matches the whole phrase "skips `rust-toolchain.toml`, `deny.toml` and `ci.yml`". Row 36 of `security.md` cites "stack: a control character in the recorded Stack line is not printed" and the other checks by name. `template/.github/scripts/lock-files.txt` joins `HARNESS_PATHS`, with a row for each of its changes since the Baseline and a `changed` row for `tests/harness_guard_test.sh`. | 80 | AC-16, AC-18 | see plan row |
| S8.1-T6 | Owner approval first (`.github/workflows`). A `pwsh` job in `test.yml` on `ubuntu-24.04` (the label the srt jobs already pin), every pull request, pinned checkout, `persist-credentials: false`, running `pwsh -File tests/install.tests.ps1`. Both Windows jobs pin the label chosen from S8.1-T1. `tests/ci_test.sh`: the pwsh job checks, and "both Windows jobs use the same pinned label, not windows-latest". `security.md` rows 31, 33, 34 name the Linux pwsh job as where their PowerShell removal and commit checks run. README "Tests" line updated. | 60 | AC-17 | see plan row |

Checked at the end of S8.1: AC-11 (S8.1-T2), AC-12 (S8.1-T3), AC-13 (S8.1-T3, S8.1-T4), AC-14 (S8.1-T3, S8.1-T4), AC-15 (S8.1-T1, S8.1-T4), AC-16 (S8.1-T5), AC-17 (S8.1-T1, S8.1-T6), AC-18 (S8.1-T5). The slice proof is the full `bash tests/run-all.sh` summary plus the `pwsh` suite summary, from S8.1-T6's CI job when approved, else from a local `pwsh` run per S8.1-T1.

### One home for each piece

| Knowledge | Home | Named in |
|---|---|---|
| First `## Project` section outside fences | bash `project_section` in `install.sh`; PowerShell `Get-ProjectSection` (exists) | S8.1-T3 |
| "git refused" versus "not a repo" | bash `git_refused`; PowerShell `Test-GitRefused`; twins, same rule | S8.1-T3, S8.1-T4 |
| Characters removed from text shown or written by `install.ps1` | `StripCtl` (exists); `Ask` and `Show` call it | S8.1-T4 |
| Property seed and its replay line | bash `seed_rng` (exists); PowerShell `SeedRng` | S8.1-T2 |
| Pinned Windows runner label | written in each workflow (YAML cannot share it across files); `tests/ci_test.sh` requires them equal, as it does for the srt jobs' Ubuntu label | S8.1-T6 |
| Answer and Windows-keep rules in prose | `docs/installer.md`; the README points to it | S8.1-T5 |

T2.2 addendum (unhobbling S2, not built yet): its boundary test gets an explicit case that `.github/scripts/lock-files.txt` is reported, because the duplicate counter skips what it names (T1.3-sec-5). The `.github/` entry already covers the path.

### Security, CI and cost

- No new trust boundary. The pwsh job sits in `test.yml`, behind the same `pull_request` trigger, read-only token and dropped credentials as STRIDE row 35 and its `test.yml` checks. S8.1 changes the wording or evidence of rows 31, 33, 34 and 36 only, so no STRIDE row is added.
- CI: as above; nothing new calls a model or a real account. Deploy: none.
- Cost: GitHub Actions minutes for the new Linux job: unknown, not checked. Windows minutes after pinning: unknown, unchanged in count. Tokens to build S8.1: unknown, not measured. No paid model run.

### S8.1 decisions

Answered by the owner on 15/12/2026:

| Question | Answer |
|---|---|
| Approve S8.1-T6's change to `.github/workflows/test.yml` and `installer-windows-pr.yml` (a pwsh job on Ubuntu for every pull request; a pinned Windows label)? | "Approve (Recommended)" |
| Plan the three open S8-fix1 rows in S8.1-T7 (AC-19)? | "Drop". T7 and AC-19 are removed, and the three rows are dropped by the owner |
| T1.3-sec-5: a harness path now plus a named case in T2.2, or move the row to T2.2? | "Guard now + T2.2 (Recommended)" |
| Should bash `clean` and `ask` strip the same set as `StripCtl`? | "Later task (Recommended)". Recorded in `docs/plan/backlog.md`, not in S8.1 |
