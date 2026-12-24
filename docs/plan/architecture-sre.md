# Architecture: the `sre` capability

Written on 24/12/2026 from `docs/plan/intent-sre.md` (owner-confirmed 13/12/2026, with additions on 14/12 and 17/12/2026). This file does not change the live plan files. No code is written until the owner approves a plan for this set.

`docs/plan/learnings.md` holds no lines. There are no screens, so there is no UX file. This file sets the report format, commands and exit codes. Line numbers are as read on 24/12/2026.

## Summary

A capability under `capabilities/sre/` reads records, works out findings and writes a dated report.

1. **Scripts do all the counting.** Collecting, normalising, coverage, SLO results, comparison with the last run and change verdicts need no model and no model key. The same input gives the same report.
2. **A model is used in one place:** the diagnose stage, on demand, in the owner's own Claude Code session. Scheduled runs call no model.
3. **Text from outside never gets past the collector.** Only numbers, dates, enum values, ids the owner declared, and strings already in the repo are kept. That one rule covers both prompt injection and personal data.
4. **The first slice (S40) needs no credentials** and is useful on this repo straight away (see "What S40 shows on this repo today").

| Slice | What the owner gets | Needs |
|---|---|---|
| S40 | Harness report from this repo's own records | nothing |
| S41 | `rag` use, and verdicts on harness changes | S40 |
| S42 | Monitoring baseline: flows, SLOs, alerts, Wrangler checks, telemetry from files | S40 |
| S43 | Scheduled shadow runs, GitHub as a live source, deploy and alert triggers | S42 |
| S44 | Diagnose stage and hand-over to `bugfix` | S42 |
| S45 | Cloudflare as a live source | S43 and a passed spike |
| S46 | Proposal pull requests, when the owner ends shadow | S43 |

### Where this differs from the brief

- **Point 2, three separate jobs.** Agreed as a rule, but v1 has no model job at all, so no model key is stored in GitHub. "Adding a model job later" gives the shape if the owner wants one.
- **Alert to run.** The entry point and its limits are built. Connecting an alert sender is not, because no project has alerts yet.

## Acceptance criteria used here

Proposed ids. `check-owners.sh` accepts only `AC-<number>` (line 12), so it would not see `AC-R1` and would never report it as unowned. **When the plan is written these must become plain `AC-<n>` ids**, from the next free number after PR #191.

| Id | Criterion | Source in the intent |
|---|---|---|
| AC-R1 | An on-demand run with no credentials reads the harness records and writes a dated report. Every finding cites its evidence | Must-have 1 |
| AC-R2 | The report covers evals, reviewer misses and review outcomes. A source that is absent is shown as "not measured", never as zero | Must-have 5 |
| AC-R3 | The report shows `rag` use from its call log and, when given, retrieval quality from `hit_rate.py`. RAG inside an app is watched as a flow | Must-have 5, problem 4 |
| AC-R4 | Each run marks findings new, still open or gone against the last run, and shows findings merged against findings reported | Measure 1 |
| AC-R5 | Coverage is the share of user flows with a signal seen in data, an SLO and an alert. Every acceptance criterion is mapped to a flow or marked not a flow; unmapped ones are listed | Must-have 2, measure 2 |
| AC-R6 | For each gap the report proposes the missing signal, SLO, alert or Wrangler setting | Must-have 2 |
| AC-R7 | No message, URL, query, header, body, address, user id, trace id, issue title or commit message reaches a report, a commit, a log or a model | Users, line 4 |
| AC-R8 | Runs start on demand, on a schedule and after a deploy. In shadow no job holds a write permission | Must-haves 3, 4 |
| AC-R9 | An alert can start a run. Repeats of one alert, and total alert and deploy runs, are capped | Must-have 4 |
| AC-R10 | Files and OpenTelemetry exports work with no network. GitHub deploys, workflow runs and labelled issues are the first live source | Platform |
| AC-R11 | Each merged change gets one verdict (helped, hurt, no observed effect or confounded) on the first run after its measuring window | Measure 3 |
| AC-R12 | A read-only diagnose stage turns a finding into a checked diagnosis and a proposed failing test that `bugfix` can use, for app code and Wrangler config | Must-have 6 |
| AC-R13 | Each reviewer miss or production failure stays open until an eval task names it or the owner records a decision not to add one | Measure 4 |
| AC-R14 | Cloudflare is read through one fixed query with a token shown to be read-only. Without such a token the adapter stays off | Platform |
| AC-R15 | Nothing changes production. After shadow, the loop opens only pull requests holding a proposal. The code or config change goes through the developer and both reviewers, and the owner merges | Must-have 3, out of scope 1 |
| AC-R16 | It installs, reports status and uninstalls through `cap.sh`. The agent and skill ship only in the plugin. Nothing under `template/` changes. `bash tests/run-all.sh` and the lint command pass | Platform |

## Evidence

| Claim | Status | Source |
|---|---|---|
| `cap.sh run` works on this repo; `cap.sh install` refuses it | Checked | `do_run` (`cap.sh:211`) never calls `resolve_project`; `do_install` does (`cap.sh:129`) |
| A `project` scope capability must have install and uninstall commands; `none` must not | Checked | `cap.sh:107-108`. So S40 ships as `none` and S43 changes it to `project` |
| A suite listed in `tests/run-all.sh` runs in CI with no change to `test.yml`, which is pinned line by line | Checked | `run-all.sh:11`, `ci_test.sh` `test_yml_ok`. The line in `capabilities/README.md:85` asking for a `test.yml` entry is out of date |
| Review outcomes per slice are already counted | Checked | `.claude/skills/build-slice/observations.sh` |
| The `rag` log has no time or session field, and stores the query text | Checked | `mcp_server.py:55-59,82-87`. Use over time cannot be measured until S41-T1 adds a time |
| `confounded` includes "one run is the only evidence" | Checked | `docs/evals.md:57` |
| `bugfix` treats pasted text as data, and cannot change `.claude/` or `.github/` | Checked | `bugfix/SKILL.md` steps 1 and 9 |
| Logs are kept at most 7 days; `observability.enabled` turns on logs only; traces and issues are off by default | Cloudflare docs, checked by the coordinator 24/12/2026 | Design effect: run daily where telemetry is read |
| Telemetry is read with a POST, and the API reference lists only a Write permission for it | Cloudflare API reference, same check | Whether a read-only token works is UNVERIFIED: S45-T1 |
| Untrusted issues and job logs expose a workflow to prompt injection | `claude-code-action` security doc, same check | No model in CI in v1 |
| OTLP JSON layout and attribute names; whether named Wrangler environments inherit `observability` | UNVERIFIED | S42-T1 |
| A run started with `GITHUB_TOKEN` can start `workflow_dispatch`; pull requests it opens do not start CI; concurrency keeps one waiting run; artefact retention and who can download from a public repo | UNVERIFIED | S43-T1 |
| A plugin can ship an agent whose `tools:` list limits it | UNVERIFIED. `docs/spikes/plugin-reach/` tested plugin skills and MCP servers, not plugin agents | S44-T1 |

## What S40 shows on this repo today

From the committed records, with no credentials:

- 4 rows in the Reviewer misses table (`docs/evals.md:186-189`), and none is named as the source of an eval task in `docs/eval-tasks.md`. Expected: 4 `miss-without-eval` findings.
- One of them was seen 4 times (`docs/evals.md:188`). Expected: 1 `repeated-miss` finding.
- 5 approved eval tasks and an empty Runs table (`docs/eval-tasks.md:15-18`). Expected: 1 `evals-not-run` finding.
- Every change verdict still `not yet` in the results table, as one count with line numbers.
- Findings fixed, deferred, accepted and withdrawn, and tasks that needed review turn 3 or 4, per slice. `observations.sh` takes slices from the current plan; the command hands it a copy in which a Slice cell such as `S40 Harness report` holds only its id and the rows of a task table with no Slice column are left out. A task the copy gives no slice reads as slice "unknown" (62 done tasks on this repo on 24/12/2026), except a fix task, which reads as the id before `-fixN`.
- `rag`: "not measured", unless a call log is given.

## Domains and their language

| Domain | Term | Meaning |
|---|---|---|
| Monitoring | Flow | Something a user does, declared by the owner, linked to one or more acceptance criteria |
| Monitoring | Signal | How a flow is recognised in telemetry (service, method, route pattern) |
| Monitoring | SLO | Good events over total events for a flow, with a target the owner sets. Good means outcome `ok` and, if set, within `max_ms` |
| Monitoring | Alert | `sre-check` (judged at each run, so as slow as the schedule) or `platform` (set up by the owner, recorded with the date they confirmed it) |
| Monitoring | Coverage | Flows with a signal seen in this window's data, a target and an alert, over all flows. A signal never seen does not count |
| Findings | Finding | Rule, subject, severity, evidence. The id stays the same between runs |
| Findings | Decision | The owner's recorded answer to a finding |
| Findings | Verdict | The four words defined in `docs/evals.md:57`. Not redefined here |
| Diagnosis | Diagnosis | Cause with a quoted line, evidence, and a proposed failing test |
| Operation | Stage | `shadow` or `propose`. Only the owner changes it |

## Tiers and the APIs between them

No server.

1. **Sources:** harness files, export files, the GitHub API, the Cloudflare API.
2. **Collectors:** turn a source into closed records. The only code that touches outside text.
3. **Rules:** pure functions from records to findings.
4. **Report:** `report.json` for machines, `report.md` for people.
5. **Consumers:** the owner, the diagnose skill, the proposal job. They read `report.json`, never a source.

### Files

Python lives in `capabilities/sre/project/.github/sre/`, because CI runs it inside the project. Standard library only. Python 3.11 or later is needed for `tomllib`, as `active-security` already needs. New files carry no `#` comments, because `scripts/comment-ratchet.sh` starts a new file at 0; docstrings are allowed.

| File | Contract | First task |
|---|---|---|
| `sre.py` | The one command (below) | S40-T1 |
| `report.py` | `finding(rule, subject, severity, evidence, detail)`, `load_report` (checks the schema), `compare(old, new)`, `render(report)`. Id: `SRE-<rule>-<first 8 hex of sha256(rule, subject)>` | S40-T1 |
| `records.py` | Reads the misses, results, eval task and run tables; calls `observations.sh`. Holds the harness rules | S40-T2 |
| `decisions.py` | Reads `docs/sre/decisions.tsv` | S40-T3 |
| `rag_use.py` | Reads the `rag` log and a `hit_rate.py --out` file. Drops the query while parsing the line | S41-T1 |
| `verdict.py` | `verdict(before, after, changes)` returns one of the four words and a reason. Holds the thresholds | S41-T2 |
| `baseline.py` | Reads and checks `docs/sre/sre.toml`; coverage; SLO results | S42-T2 |
| `wrangler.py` | Reads `wrangler.toml`, `.json` or `.jsonc`. Returns only the `observability` settings per environment. Never returns `vars` | S42-T3 |
| `telemetry.py` | The field allowlist, and readers for JSONL and OTLP JSON | S42-T4 |
| `github_source.py` | Deploys, workflow runs and labelled issues, through `gh api` | S43-T4 |
| `gate.py` | May this trigger start a run? | S43-T5 |
| `diagnosis.py` | Builds the evidence pack; checks a diagnosis | S44-T2 |
| `cloudflare_source.py` | One fixed telemetry query | S45-T2 |
| `propose.py` | Turns one checked finding into one proposal file and one decision row | S46-T1 |

### Commands and exit codes

```
capabilities/cap.sh run sre --project DIR -- [--out DIR] [--previous FILE] [--telemetry FILE]... [--rag-log FILE] [--rag-eval FILE]
python3 -B .github/sre/sre.py report --project DIR [the same options]
python3 -B .github/sre/sre.py check-config --project DIR
python3 -B .github/sre/sre.py check-diagnosis FILE --project DIR
```

| Exit | Meaning |
|---|---|
| 0 | Report written, with or without findings. For the checks: valid |
| 1 | Report written, but a source could not be read, so it is marked INCOMPLETE. For the checks: not valid |
| 2 | Refused. Nothing written (bad argument, symbolic link, an `--out` folder that is not empty) |

An absent source is "not measured" and exits 0. A source that is present but broken exits 1.

### Report format

`report.md` always has these sections in this order. `report.json` holds the same facts under `"schema": 2`.

```
# SRE report 24/12/2026 14:05 UTC, COMPLETE
Project head <sha>. Window: 23/12/2026 14:05 to 24/12/2026 14:05. Compared with: <run id or "no earlier run">.
## Summary              findings by severity; new, still open, gone; merged of reported; coverage n of m
## Findings             id | severity | status | what | evidence | next step
## Monitoring coverage  flow | criteria | signal seen | SLO | alert | gap
## Harness              evals, reviewer misses, review outcomes, rag
## Change verdicts      change | verdict | reason
## Not measured         source | why | how to turn it on
```

`what` is a fixed sentence per rule with ids and numbers filled in. Evidence is `path:line` in the repo, or a source name with a count and window. Table text such as "What slipped" is pointed to, never copied.

## Data: what is kept, where and for how long

### The field allowlist (home: `telemetry.py`)

A telemetry event keeps only these fields. Everything else is dropped as it is read, before any write.

| Field | Kept as |
|---|---|
| time | the hour |
| service, method, route | the id of the declared flow it matches. No match: added to an "unmatched" count and nothing else kept |
| outcome | `ok`, `error` or `empty` (`empty` is a retrieval that found nothing) |
| status | `2xx` to `5xx` |
| duration | a number, used for the good-event count |
| error type | only if that exact name is in the repo's tracked source, else `other` |
| code location | only if that path is a tracked file, with a line number, else dropped |

An attacker or an end user can therefore add to a count, but cannot put words into a report. GitHub follows the same rule: numbers, dates, commit ids, conclusions, workflow file paths, declared environment names and declared labels are kept; titles, bodies, branch names, actors, commit messages and job logs are not requested, or are dropped. Collector errors print the source name and the reason, never the input.

This is stricter than masking, which has to recognise every kind of personal data. The cost is that a report says where and how often, not what the message said. The owner opens the platform's own dashboard for that.

### Where things live

| Thing | Where | Why |
|---|---|---|
| `docs/sre/sre.toml` | Committed. The one home for stage, flows, SLOs, alerts and source settings | Reviewed like code. Holds no secret |
| `docs/sre/decisions.tsv` | Committed. Finding id, date, decision (`accepted`, `declined`, `no-eval`, `merged`), reference, owner's words | The only record needed for "acted on" |
| `docs/sre/proposals/` | Committed only by merging a proposal pull request (S46) | |
| Reports, on demand | `~/.armature-sre/runs/<project>-<path hash>/<date-time>/`, outside the repo as `autonomous` does | Cannot be committed by accident |
| Reports, scheduled | A build artefact and the run's summary page | A commit would need a write token |
| State from the last run | The previous `report.json`: the newest local folder, or the artefact of the last completed run | No separate state file |

If the last report has expired, the run says "no earlier run" and exits 0. Decisions are never lost, because they are committed. An artefact is not treated as private: the allowlist applies to it in full, and see open question 3 for public repos.

Transaction boundary: a run writes to a temporary folder and renames it at the end, so a stopped run leaves nothing that a later run could compare with.

## How user flows are found

1. The criteria come from the project's `plan.md`. The rule for finding them already lives in `check-owners.sh`, so it is called, not copied. Given a temporary copy of the plan with the "Slices and tasks" and "Deferred acceptance criteria" headings renamed, it reports every id as unowned, which is the full list.
2. `docs/sre/sre.toml` maps each id to a flow or lists it as not a flow, with a reason.
3. An id in neither list is an `unclassified-criterion` finding, so the share cannot be raised by leaving flows out.
4. The skill (S44) suggests the mapping in the owner's session. The owner approves it.

```toml
schema = 1
stage = "shadow"

[[flow]]
id = "place-order"
criteria = ["AC-3", "AC-4"]
signal = { service = "shop-api", method = "POST", route = "/orders/:id" }
slo = { target = 99.5, window_days = 7, max_ms = 800 }
alert = { kind = "sre-check" }

[[not_a_flow]]
criteria = ["AC-9"]
reason = "build-time check"
```

The numbers are only an example. The loop never invents a target: a proposal shows the measured rate beside a blank target. RAG inside an app is an ordinary flow whose app reports `empty` when retrieval finds nothing. The first version reads the root `docs/plan/plan.md` only.

This repo has no app flows, so its coverage section reads "n/a, no `docs/sre/sre.toml`".

## Findings, verdicts and decisions

| Rule | Severity | Raised when |
|---|---|---|
| `slo-missed` | high | A flow is below its target with enough events |
| `workflow-failing` | medium | A default-branch workflow's latest run failed |
| `coverage-gap`, `unclassified-criterion` | medium | See coverage |
| `wrangler-observability` | medium | Logs or traces are off, or the sampling rate is below 1, in a Worker that serves a flow |
| `miss-without-eval`, `failure-without-eval` | medium | No eval task names it and there is no `no-eval` decision |
| `repeated-miss` | medium | "Times seen" is 2 or more, or two rows name the same gate, and there is no `no-eval` decision at that count |
| `evals-not-run` | medium | Files under `.claude/` or `template/.claude/` changed after the last eval run, or approved tasks have never been run |
| `verdict-missing`, `rag-unused`, `rag-empty` | low | Counts from the records |

**Change verdicts.** One function for apps and the harness, both as good over total: for apps, good events per flow either side of a deploy; for the harness, tasks closed before review turn 3, either side of the change.

- More than one change in the window, or too few events: `confounded`, with the reason.
- Otherwise `helped` or `hurt` when the difference is at least 1 percentage point and at least 3 standard errors; else `no observed effect`.
- A deploy less than 24 hours old is listed as "awaiting" and judged on the next run.

These thresholds are starting values, not measurements. On this repo most verdicts will be `confounded`, because slices bundle several changes. That is the honest answer, and the report says so. The script never edits `docs/evals.md`.

**Failures to evals.** A finding from a real failure stays open until an eval task's Source names its id (or the miss's task id), or a `no-eval` decision exists. Adding the task stays with the `eval-set` skill and the owner's approval.

**Lifecycle.** A finding's status is worked out each run from the last report and the decisions file, so there is no state machine to store. The stage has two values and one owner-made move, checked by `baseline.py`.

## Triggers and limits

One workflow, `sre.yml`, with two triggers only: `schedule` and `workflow_dispatch` with `trigger` (`manual`, `deploy` or `alert`) and `signal`.

- **Schedule:** daily where telemetry is read, because logs last 7 days and a weekly run would have no slack. The window starts where the last one ended, to a maximum of 7 days, and a gap is reported. This repo reads only committed files, so weekly is enough.
- **Deploy:** the project's deploy workflow starts the run as its last step. The docs give the step to paste.
- **Alert:** the sender starts the run through the GitHub API with a token limited to starting workflows on that one repo. `signal` must be a flow id already in `sre.toml`; anything else is refused and not echoed.

`gate.py` reads the recent run list and allows at most 1 alert run per flow per hour, 6 alert runs a day and 12 deploy runs a day. A manual run is always allowed. One run at a time, and a waiting run is replaced by a newer one. These are design defaults in one place. If the run list cannot be read, alert and deploy runs are refused. A sender can still start many short gate jobs, so its token is revoked if misused.

## Trust layout in GitHub Actions

| Job | Reads outside text | Model | Can write to the repo |
|---|---|---|---|
| `gate` | no | no | no |
| `collect` | yes, dropped at once by the allowlist | no | no. Read-only `contents`, `actions`, `issues`, `deployments`, and the Cloudflare token in one step only |
| `propose` (S46, only at stage `propose`) | no, only a checked `report.json` | no | yes: `contents` and `pull-requests` |
| Diagnose (the owner's session) | no, only `report.json` and the repo | yes | the agent has Read, Grep and Glob only |

No job holds two of the three risky things. Every job runs only from the default branch, pins actions to a full commit, and keeps no git credentials after checkout, as `security-active.yml` does. There is no `pull_request` trigger, so a fork cannot reach the token.

### Adding a model job later

If wanted: a fourth job with a model key, `contents: read`, no Cloudflare token and no network tools. It reads `report.json` and writes `diagnosis.json`, which `check-diagnosis` checks before any other job reads it. It needs a spending cap first; `capabilities/_lib/claude-run.sh` and `spend.sh` are the pieces to reuse.

## Diagnose and hand-over

1. The owner asks the `sre` skill to diagnose a finding id.
2. `diagnosis.py` builds an evidence pack from `report.json`: the finding, counts by hour, the suspect deploy, the files it changed, code locations, and the Wrangler observability settings.
3. The skill calls the plugin agent `sre-diagnostician` (Read, Grep, Glob; no Bash, edits or web). It returns JSON: `finding`, `kind` (`app` or `iac`), `cause` (path, line, quoted line), `reasoning`, `other_causes`, `confidence`, and `test` (path, name, body).
4. `check-diagnosis` checks the schema and sizes, requires the test path to match `TEST_PATH_RE` (`check-patterns.sh:1`), and checks the quote with the existing `check-quotes.sh`.
5. The skill tells the owner to run `bugfix` with that file. `bugfix` already treats it as data, writes the plan row, asks for approval and shows the test failing first. `sre` never runs the proposed test.

For Wrangler config the proposed test reads the config file and checks the setting. If a project has no way to run one, `bugfix` step 2 already gives the owner the choice. A cause under `.github/` or `.claude/` is marked "owner edits by hand", because `bugfix` step 9 refuses those paths.

## Ports, reuse and one home for each rule

There are no traits in Python. The seams that tests replace: the project folder, `HOME`, the clock (one `now` argument), and `gh` and the Cloudflare call as one injected function each. No test uses the network or a model.

| Knowledge | Home |
|---|---|
| Finding shape and id, report schema | `report.py` (S40-T1) |
| Review outcome counts | `observations.sh`, called |
| Which lines are acceptance criteria | `check-owners.sh`, called (S42-T2) |
| Eval tables and harness rules | `records.py` (S40-T2) |
| Verdict words | `docs/evals.md:57`. Thresholds in `verdict.py` (S41-T2) |
| Flows, SLOs, alerts, stage | The project's `docs/sre/sre.toml`. Its schema in `baseline.py` (S42-T2) |
| Field allowlist | `telemetry.py` (S42-T4). The GitHub and Cloudflare readers call it |
| Trigger limits | `gate.py` (S43-T5) |
| Installing files into a project | `capabilities/_lib/project-files.sh`, moved out of `active-security/install.sh` so both use it (S43-T2) |
| Quote and test path checks | `check-quotes.sh`, `TEST_PATH_RE`, called (S44-T2) |

Events between domains are rows in files: a finding in `report.json`, a decision in `decisions.tsv`, a diagnosis file, a proposal file. There is no bus.

## How to run it

n/a. This is harness tooling, not an app. S40 is still the slice the owner approves before S41 starts.

By hand after S40: `capabilities/cap.sh run sre --project .` in this repo. Expect the findings listed under "What S40 shows", exit 0, and the path of the report. Proof lands in the output of `bash tests/sre_test.sh`, and that report, pasted into the slice's pull request.

## Slices and tasks

Each task is test first, 400 lines or fewer, and ends with the lint command and `bash tests/sre_test.sh`. `bash tests/run-all.sh` runs at the end of each slice. Property tests are seeded loops with Python's `random.Random(seed)`, as the repo adds no test framework. Changing `tests/run-all.sh` needs a row in `docs/harness-changes.md`. All Python paths below are under `capabilities/sre/project/.github/sre/`. In the AC column, R1 means AC-R1.

| Task | What | Files | Lines | AC | Properties |
|---|---|---|---|---|---|
| **S40-T1** | Manifest (scope `none`), `run.sh`, the `report` command, finding shape, render and compare. No records: everything "not measured" | `capabilities/sre/capability.json`, `run.sh`, `sre.py`, `report.py`, `tests/sre_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 380 | R1, R4 | Report loads back equal. Ids do not depend on order. Any JSON as `--previous` loads or is refused, never a crash. Comparing a report with itself gives nothing new or gone |
| **S40-T2** | Harness records and rules | `records.py`, tests | 360 | R1, R2, R13 | On any text: never raises, and evidence lines exist. `T1` never matches `T1.9`. No table text or `msg:` quote reaches a report |
| **S40-T3** | Decisions file; merged against reported | `decisions.py`, `report.py`, tests | 240 | R4, R13 | Row order does not matter except the latest decision wins. Merged is never above reported |
| **S40-T4** | README, row in `capabilities/README.md`, proof run on this repo | docs, tests | 130 | R1, R2, R16 | n/a: docs and a run |
| **S41-T1** | Add `ts` to the `rag` log. Read the log and a `hit_rate.py` result | `capabilities/rag/rag/mcp_server.py`, `capabilities/rag/tests/`, `rag_use.py`, tests | 280 | R3, R7 | No byte of any query reaches the report. Old lines with no time still count |
| **S41-T2** | Verdict function, used for harness changes | `verdict.py`, `records.py`, tests | 300 | R11 | Always one of four words. Swapping before and after swaps helped and hurt. Two or more changes is always `confounded` |
| **S41-T3** | Owner step: turn on `RAG_MCP_LOG` in a project that uses `rag`, work normally, run the report | row in `docs/evals.md` | 10 | R3 | n/a: owner step |
| **S42-T1** | Spike from public docs: OTLP JSON layout and attribute names; Wrangler environment inheritance; synthetic fixtures | `docs/spikes/sre-formats.md`, `tests/fixtures/sre/` | 150 | R7, R10 | n/a: findings only |
| **S42-T2** | `sre.toml` schema, criteria list, coverage, `check-config` | `baseline.py`, `sre.py`, tests | 380 | R5, R15 | Every criterion is in exactly one of flow, not a flow, unclassified. Covered is never above total. Any TOML is accepted or refused with a reason |
| **S42-T3** | Wrangler reader and its rule | `wrangler.py`, tests | 280 | R6, R7 | Comment removal never changes a string. The three formats give the same result. No `vars` name or value is ever returned |
| **S42-T4** | Allowlist and JSONL reader, with size limits | `telemetry.py`, tests | 360 | R7, R10 | Canary strings placed in every field never appear in any output or error. Counts add up to the events read |
| **S42-T5** | OTLP JSON reader | `telemetry.py`, tests | 250 | R7, R10 | The same events as OTLP and JSONL give the same records. Same canary property |
| **S42-T6** | SLO results, `failure-without-eval`, and proposed entries for each gap. Proof on a fixture project | `baseline.py`, `report.py`, tests | 330 | R3, R5, R6, R13 | The rate is between 0 and 1. A proposed entry passes `check-config` once its target is filled in |
| **S43-T1** | Spike, owner-run on a private scratch repo: the GitHub claims marked UNVERIFIED | `docs/spikes/sre-github.md` | 60 | R8, R9 | n/a: findings only |
| **S43-T2** | Move the file copier into `_lib/project-files.sh`. `active-security` output unchanged | `capabilities/_lib/project-files.sh`, `active-security/install.sh`, tests | 260 | R16 | Install then uninstall leaves the project as it was. A file the owner changed is never removed |
| **S43-T3** | Installer, seed `sre.toml`, scope becomes `project` | `capabilities/sre/install.sh`, `capability.json`, `seed/docs/sre/sre.toml`, tests | 220 | R16 | The same two, for `sre` |
| **S43-T4** | GitHub reader and `workflow-failing` | `github_source.py`, tests | 300 | R7, R10 | Canary titles, bodies, branches and names never appear. A failed call gives INCOMPLETE, never zero |
| **S43-T5** | Trigger limits, and no telemetry collection on a public repo unless `sre.toml` opts in | `gate.py`, `baseline.py`, tests | 260 | R7, R8, R9 | For any run list the caps hold. An unknown signal or unreadable list is refused. Manual is always allowed. Unknown repo visibility counts as public |
| **S43-T6** | Shadow workflow for projects, a weekly one for this repo, and the deploy step in the docs | `project/.github/workflows/sre.yml`, `.github/workflows/sre-harness.yml`, `capabilities/sre/README.md`, tests | 280 | R8, R9 | n/a: config. Tests refuse any write permission, unpinned action or extra trigger |
| **S43-T7** | Verdicts for deployed changes | `verdict.py`, `github_source.py`, tests | 220 | R11 | Every merged change in the window appears once, with a verdict or "awaiting" |
| **S43-T8** | Owner step: one scheduled, one deploy and one repeated alert run on a real project | row in `docs/evals.md` | 10 | R8, R9, R10 | n/a: owner step |
| **S44-T1** | Spike: does a plugin agent load, and does its `tools:` list limit it? Extends `docs/spikes/plugin-reach/` | that folder | 60 | R12 | n/a: findings only |
| **S44-T2** | Evidence pack and `check-diagnosis` | `diagnosis.py`, `sre.py`, tests | 350 | R12 | Any JSON is accepted or refused, never a crash. A path outside the repo, a missing quote or a non-test path is always refused |
| **S44-T3** | Plugin: `sre` skill (run, explain, map flows, diagnose, record a decision, offer an eval task) and the agent | `plugins/armature-sre/`, `marketplace.json`, tests | 260 | R5, R12, R13, R16 | n/a: prompt text, checked for tools and names |
| **S44-T4** | Owner step: diagnose one seeded app fault and one seeded Wrangler fault, each through `bugfix` to a failing test | rows in `docs/evals.md` | 20 | R12 | n/a: owner step |
| **S45-T1** | Spike, owner-run: does a token with only read permissions run the query, and what does the reply look like? Shape recorded with made-up values, no token | `docs/spikes/sre-cloudflare.md` | 60 | R14 | n/a: findings only |
| **S45-T2** | Cloudflare reader. Fixed host, path and query; no redirects; token from the environment only | `cloudflare_source.py`, tests | 300 | R7, R14 | The canary property. The token never appears in any output or error |
| **S45-T3** | Workflow step, token set-up steps, one live run by the owner | `sre.yml`, README, tests | 150 | R14 | n/a: config and owner step |
| **S46-T1** | One finding to one proposal file and one decision row | `propose.py`, tests | 300 | R15 | Writes exactly two allowed paths for any input. Refuses at `shadow`. The same finding is never proposed twice |
| **S46-T2** | `propose` job: at most one open pull request | `sre.yml`, tests | 220 | R15 | n/a: config. Tests refuse a write permission in any other job |
| **S46-T3** | Owner step: write the brief with `new-factory`, move the stage, merge one proposal and build it with `bugfix` or `build-slice` | `docs/factories/sre.md`, README | 90 | R4, R15 | n/a: owner step |

Checked at the end of each slice, with the task that proves it:

- **S40:** R1, R2, R16 (T4); R4 for new, open and gone (T1, T3); R13 for misses (T2).
- **S41:** R3 for the `rag` capability (T1, T3); R11 for the harness (T2).
- **S42:** R5 and R6 (T6); R7 for files (T4, T5); R10 for files (T5); R3 for RAG in apps and R13 for failures (T6).
- **S43:** R8, R9 and R10 for GitHub (T8); R11 for apps (T7); R16 for install (T3).
- **S44:** R12 (T4); R16 for the plugin (T3). **S45:** R14 and R7 for Cloudflare (T3). **S46:** R15, and R4 for merged findings (T3).

Dependencies: each spike comes before the task that uses it. S44 needs S42, not S43. S45-T2 starts only if S45-T1 passes, or on the owner's answer to open question 4. Nothing depends on the unbuilt belai-additions set. If its `run-tests.sh` is built first, `bugfix` uses it and `sre` needs no change.

## Cut or deferred

- **Cut:** hosting telemetry, paging, auto-merge and auto-fix (out of scope in the intent); Terraform; comparing live Cloudflare settings with the config; a dashboard page; storing raw telemetry.
- **Deferred:** a model in scheduled runs; connecting an alert sender; platform alerts created by the loop; other platforms; plans under `docs/plan/items/`; trends over more than two runs; a count of old deferred findings, which `build-slice` step 5 already shows.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| Model cost of on-demand and scheduled reports | none | They call no model |
| Model cost of one diagnosis | unknown | Not measured. S44-T4 records it |
| GitHub Actions minutes | unknown | Not checked. S43-T8 records the run time |
| Cloudflare queries | unknown | Not checked. Log ingestion is 0.5 GB a day on Free and 5 TB a day on Workers Paid (Cloudflare docs, checked by the coordinator 24/12/2026) |
| Building S40 to S46 | unknown | For scale only: one three-task slice cost A$9.58 (US$6.30) on 27/11/2026, `docs/evals.md:93` |

## CI and deploy

- `tests/sre_test.sh` joins `tests/run-all.sh`. `test.yml` does not change. No CI test calls a model or a live API.
- Not deployed. Projects get it with `cap.sh install sre`. This repo runs it from `capabilities/sre/`.
- No new package. `gh` is needed only for the GitHub source.

## Security answers

- **Authentication:** no sign-in. GitHub uses the workflow's own short-lived token, or the owner's `gh` login on demand. The Cloudflare token is a secret on a GitHub environment limited to the default branch.
- **Authorisation:** reports need read access only. Writing needs stage `propose`, which changes only by a merged edit to `sre.toml`.
- **Roles:** the owner sets targets, records decisions, moves the stage and merges. Collaborators review. The agent can only read. An alert sender can only ask for a run.
- **Standards:** those in `docs/plan/security.md`; here mainly broken access control, prompt injection and personal data.

## STRIDE for the new trust boundaries

These belong to this set and move to `docs/plan/security.md` when the plan is approved. Every row is planned, and none is accepted by the owner yet.

| Boundary | Threat | Mitigation | Test or evidence |
|---|---|---|---|
| Telemetry, issues and runs to the collector | Tampering: text written to steer a model or break the report | Allowlist of closed values; no free text kept; fixed sentences | Canary properties, S42-T4, S42-T5, S43-T4, S45-T2 |
| End users' data to reports and models | Information disclosure | Dropped as it is read; hours, not exact times; flow ids, not URLs; collector errors never print input | Same |
| Large or broken exports | Denial of service | Size and count limits; INCOMPLETE and exit 1 | S42-T4 |
| Attacker traffic to the numbers | Tampering: fake errors cause a false finding | Not prevented. Findings only propose, and the owner decides. **Residual risk to accept** | n/a |
| Report to the diagnose agent | Elevation of privilege | Closed report; agent has Read, Grep and Glob only | S44-T1, S44-T3 |
| Agent output to `bugfix` | Tampering: a wrong cause or harmful test | Schema, quote and path checks; never run by `sre`; plan approval and both reviewers | S44-T2 |
| Alert sender to GitHub | Spoofing and denial of service | Token that can only start workflows on one repo; declared flow ids only; caps; fails closed | S43-T5. Short gate jobs can still be started |
| Someone with write access to the workflow | Elevation of privilege: run an edited copy to read the token | Token on an environment limited to the default branch | S43-T1, S45-T3 |
| `collect` job to Cloudflare | Elevation of privilege: a token that can also write | Read-only token proved first, else the adapter stays off; fixed query; no redirects | S45-T1, S45-T2 |
| Token to logs and artefacts | Information disclosure | Read from the environment in one step; never in arguments, errors or reports | S45-T2 |
| Artefacts and reports in a public repo | Information disclosure: error rates and flow names visible | Allowlist; telemetry collection refuses on a public repo unless the owner opts in (question 3) | S43-T5 |
| Previous artefact to the next run | Tampering | Same schema check as any input; only closed values carry forward, never free text | S40-T1 |
| `propose` job to the repo | Elevation of privilege: a write token pushes elsewhere | Separate job, no model, no outside text; two fixed paths; owner merges. The token could still push to an unprotected `main` (question 5) | S46-T1, S46-T2 |
| Decisions file | Repudiation: an acceptance the owner did not give | Committed with the owner's words and reviewed; a script cannot prove who said it. **Residual risk to accept**, as for `progress.md` | S40-T3 |
| Installer to the project | Tampering through a symbolic link | The existing `check_path` guard, moved and reused | S43-T2 |

## Decisions (owner, 24/12/2026, by card)

| Question | Answer |
|---|---|
| First plan | S40 only. S41 to S46 are planned later |
| 1 What a pull request holds after shadow | A proposal |
| 2 A model in scheduled runs | No, for now |
| 3 Telemetry in a public repo | Not collected on a schedule unless `sre.toml` opts in |
| Earlier findings of a source that could not be read | Listed as "not checked", with their own count |
| Does `no-eval` close a `repeated-miss`? | Yes, until it recurs: a higher count opens it again |
| 4 and 5 | Not asked yet. They matter only for S45 and S46 |

In the live plan S40's criteria are AC-150 to AC-155.

## OPEN QUESTIONS

Questions 1 to 3 are answered above.

1. **After shadow, what does a scheduled pull request hold?** Recommended: a proposal. Merging it means "accepted", and the change is then built in your session with the developer and both reviewers, as its own pull request. Otherwise it holds finished code: that needs the unattended runner, which has not yet done a real run (`autonomous/README.md:5`), and a model key in GitHub.
2. **Should scheduled runs call a model?** Recommended: no for v1. You run the diagnosis when you read the report. Otherwise a fourth job, a stored key and a spending cap are added, and an alert at night would have a diagnosis waiting in the morning.
3. **In a public repo, may error rates and flow names be visible to others?** Recommended: no by default. Telemetry is collected on a schedule only in private repos unless `sre.toml` says otherwise; harness reports still run. Otherwise that check is dropped.
4. **If Cloudflare only accepts a token that can also write, what then?** Recommended: leave the adapter off and use OpenTelemetry exports. Otherwise you accept a stored token with more power than the job needs, and the security table records it.
5. **Will you require pull requests on `main` before leaving shadow?** Recommended: yes, for each project that moves to `propose`. Otherwise the proposal job's token could push straight to `main`, and you would accept that risk. You chose to leave merges on this repo unblocked on 23/12/2026, so this repo can stay in shadow.
