# sre

A report on a project's harness records, run when you ask. It needs no credentials, network or model. It needs `bash`, `python3` and, for `cap.sh`, `jq`. It also uses `git`. Without `git`, the head reads "unknown". Once an eval run is recorded, the evals source also cannot be read without it. Nothing is installed into the project.

## Run it

```bash
capabilities/cap.sh run sre --project ../app [-- --out DIR --previous FILE --rag-log FILE --rag-eval FILE]
```

| Option | What it does |
|---|---|
| `--project DIR` | The project to report on. The default is the current folder |
| `--out DIR` | Where to write this report. The folder must be empty or new, and outside the project |
| `--previous FILE` | A `report.json` to compare with |
| `--rag-log FILE` | The `rag` call log. See [Rag use](#rag-use) |
| `--rag-eval FILE` | A results file from `python -m eval.hit_rate --out FILE`, run in `capabilities/rag` |

| Exit code | Meaning |
|---|---|
| 0 | The report was written |
| 1 | The report was written, but a source could not be read. It is marked INCOMPLETE |
| 2 | Refused. Nothing was written |

## Where reports go

Each run writes `report.md` and `report.json` to `~/.armature-sre/runs/<project>-<path hash>/<date-time>/`, or to `--out`. Each run is compared with the newest earlier run in the default folder, or with `--previous`. Later runs do not find a report written with `--out`. In the default folder, an earlier report that cannot be loaded is passed over. If one is found but none can be loaded, the report header says so. A `--previous` file that is missing, damaged or from another report version is refused: exit 2, and nothing is written.

## What it reads

| Source | Record |
|---|---|
| evals | The Tasks and Runs tables in `docs/eval-tasks.md`, and commits to `.claude/` and `template/.claude/` |
| reviewer misses | The `## Reviewer misses` table in `docs/evals.md` |
| review outcomes | Done rows in each `progress.md`, with slices from the `plan.md` beside it. See [Record folders](#record-folders) |
| change verdicts | Tables in `docs/evals.md` whose last column is `Verdict` |
| monitoring coverage | `docs/sre/sre.toml`, and the criteria in `docs/plan/ux.md`. See [Monitoring coverage](#monitoring-coverage) |
| worker logging | The Wrangler files listed in `docs/sre/sre.toml`, and the names of tracked files. See [Worker logging](#worker-logging) |
| rag | The files given with `--rag-log` and `--rag-eval`. Both may sit outside the project |

It copies no free text and no quotes from these records into a report. It takes only ids, dates, counts, scores and line numbers, and it names the file. The `rag` files are named "rag call log" and "rag eval", never by their path.

## Monitoring coverage

List the app's user flows in `docs/sre/sre.toml`. The report then shows which flows have no signal, target or alert, which criteria no flow covers, and whether the Workers you list keep their logs. Reading it needs Python 3.11 or newer. The file may be at most 256 KB, and a key may have at most 16 dots.

```toml
schema = 1

[[flow]]
id = "place-order"
criteria = ["AC-3", "FEAT-cart/AC-1"]
signal = { service = "shop-api", method = "POST", route = "/orders/:id" }
slo = { target = 99.5, window_days = 7, max_ms = 800 }
alert = { kind = "platform", confirmed = "20/12/2026" }

[[not_a_flow]]
criteria = ["AC-9"]
reason = "build-time check"

[[worker]]
config = "wrangler.jsonc"
env = "production"
```

| Table | Keys |
|---|---|
| `[[flow]]` | Write each flow as its own `[[flow]]` table, not as an inline `flow = [...]` list. `id` (a lowercase letter, then up to 39 lowercase letters, digits or `-`; used once). Optional: `criteria`, `signal` (`service` with `method` and `route` for a web request, or `service` with `job` for anything else), `slo` (`target` above 0 and below 100, `window_days` from 1 to 90, optional `max_ms` from 1 to 600000), `alert` (`kind = "platform"` and the date you confirmed it, not after tomorrow (UTC)) |
| `[[not_a_flow]]` | `criteria` (one or more, none of them in a flow) and `reason` |
| `[[worker]]` | `config`, the path inside the project to a `wrangler.toml`, `wrangler.json` or `wrangler.jsonc`, up to 200 characters of letters, digits, `.`, `_`, `-` and `/`, not starting with `www.`. Optional: `env`, the environment you deploy, else the top level is read. See [Worker logging](#worker-logging) |

- Unknown keys are refused. So are the same `config` and `env` listed twice, more than 200 flows, 50 Workers or 2000 criteria.
- A criterion is a line of `docs/plan/ux.md`, outside fenced code, that starts with `AC-<n>` or `<item id>/AC-<n>`, as a list item, a table row, a `###` heading or plain text.
- The source is INCOMPLETE when `sre.toml` breaks a rule, or `ux.md` is missing, has no criteria or leaves a code block open. The report names the file, the entry by its position and the rule, never the text.
- From these two files the report takes only flow ids, alert dates, counts, line numbers, and each Worker's `config` path and `env` name. Criterion ids, services, routes, jobs and reasons are never copied, so give a flow an id you are happy to see in a report.

### Draft it with Claude, then check it

1. Ask Claude to draft `docs/sre/sre.toml` from `docs/plan/ux.md` and the code, one flow for each thing a user does. Ask it to leave `slo` and `alert` out.
2. Review every line yourself. A target is your decision, and an alert date means you saw the alert set up on the platform.
3. Run the report. A broken file is named with the entry and the rule it breaks.
4. Under "Entries to add", copy the lines straight under the `id` line of the flow they name, above any sub-table such as `[flow.signal]`. Fill in every blank: the file is refused while one is left. For a missing signal, use one of the two forms. `window_days = 7` is a starting value you can change.
5. Run the report again.

### What the figure means

A flow is covered when it has a signal, a target and an alert. The share is rounded down, so 100% means every flow. With no flows it reads "n/a".

It is what you declared, not checked against live data. It does not prove that the service or route exists, that the signal is received, that the target is met or that the alert still fires.

The report also shows how many criteria it found in `ux.md`, and the lines that name an id which no line defines. Look there for a criterion written in another form, such as a checkbox or a `##` heading, or hidden by a code fence that does not match. A line that only mentions an old id is listed too, and so is an example id inside a code block. The list stops at 2000 lines and then says there may be more.

These forms are not seen: letters or digits joined to the front (`xAC-30`), `ac-30`, `AC30`, `AC 30`, and the second number of a range written `AC-1..30` or `AC-1, 30`.

An item id in bold, brackets or backticks before the slash, as in `**FEAT-cart**/AC-1`, is read as the plain `AC-1`. Write the whole id together, as `FEAT-cart/AC-1`.

## Worker logging

List each Worker as a `[[worker]]` entry in `sre.toml`. For each, the report shows for the environment named whether logs are kept, the sampling rate and whether traces are on.

- A finding is raised when logs are off, not kept (`persist = false`, or a sampling rate of 0) or not stated in the file.
- A finding is also raised when Wrangler would use another file. It looks for `wrangler.json` in the Worker's folder and then each folder above it, then does the same for `.jsonc`, then `.toml`, so a `wrangler.json` higher up beats a `wrangler.toml` beside the Worker. Only folders inside the project are looked at. A file passed with `--config`, or a build tool's redirect under `.wrangler/deploy`, is not considered.
- An environment's own `observability` replaces the top-level one whole. Without one, it inherits the top level.
- `logs.invocation_logs = false` is not reported.
- One byte order mark at the start of a Wrangler file is passed over, as Wrangler does. `sre.toml` may not have one.
- Sampling below 100% and traces off are shown, not findings. Both can be a choice about cost.
- Tracked Wrangler files that no entry lists are counted, not named. Without a list from git the count reads "unknown".
- The source is INCOMPLETE when a listed file is missing, linked, broken or over 256 KB, lacks the environment, or has a setting of the wrong type. The report names the entry by its position and a fixed reason.
- Only the `observability` settings are read. No `vars`, routes or other text is copied into a report.

"Entries to add" names each setting to change or add, such as `observability.logs.enabled = true`. These are names, not lines to paste: your file may already have the table or object they belong in. Set each one where it belongs, and leave the other settings as they are.

In `wrangler.toml`, `env.production.observability.logs.enabled = true` is the `enabled` key of this table:

```text
[env.production.observability.logs]
enabled = true
```

In `wrangler.json` or `wrangler.jsonc`, it is this key:

```text
{ "env": { "production": { "observability": { "logs": { "enabled": true } } } } }
```

A name without `env.` is a top-level setting. It is named when the environment has no `observability` of its own, and changing it affects every environment that inherits it.

The file is all that is read. Settings made in the Cloudflare dashboard can differ from it and are not seen. Workers Logs keeps logs for 7 days at most, and has usage limits and pricing: see [Workers Logs](https://developers.cloudflare.com/workers/observability/logs/workers-logs/).

## Rag use

To turn the call log on, set `RAG_MCP_LOG` to a file path in `capabilities/rag/.env`, then restart Claude Code. Work as normal, then give the same file to `--rag-log`.

- The log holds your query text and the time of each call, so it shows when you worked. It stays on your computer, and the report takes none of its text.
- It is one file for a `rag` install, not one for a project. The counts cover every project that uses that install.
- The log is read only up to 5 MB. A larger file is refused and `rag` reads "could not be read". Move the old log away to start a new one.
- Lines written before the log had times count in the totals, but not in the figures for the last 30 days. The report says how many calls have no time. A time more than one day ahead of this computer's clock is counted the same way.
- A line that cannot be read is counted and shown. If no line can be read, the report is INCOMPLETE.
- A file that is not there, or an empty log, reads "not measured".
- The limits for the findings (30 days, 10 searches, half of them) are starting values, not measurements.

The report's format is now version 4, so the first run with it cannot compare with an earlier report. The header says so, and every finding reads "new" once.

## What each finding means

| Rule | Severity | Meaning |
|---|---|---|
| `miss-without-eval` | medium | A reviewer miss has no eval task and no `no-eval` decision. An eval task covers it when its Source column names a task id from the miss, or the finding id. See [Task ids](#task-ids) |
| `repeated-miss` | medium | A miss was seen two times or more, or two or more misses name the same gate. Only a `no-eval` decision closes it |
| `evals-not-run` | medium | Eval tasks have never been run, or the harness has a commit dated after the last eval run |
| `verdict-missing` | low | Rows in a `Verdict` table have no verdict (`helped`, `hurt`, `no observed effect` or `confounded`) |
| `rag-unused` | low | The newest timed call in the `rag` call log is more than 30 days old |
| `rag-empty` | low | At least 10 searches in the last 30 days, and at least half of them returned nothing |
| `unclassified-criterion` | medium | Criteria in `ux.md` are in no flow and not marked not a flow. It cites their lines |
| `criterion-not-found` | medium | `sre.toml` names a criterion that `ux.md` does not have. It cites the lines of `sre.toml` |
| `coverage-gap` | medium | A flow has no signal, target or alert. One for each such flow, naming what is missing. It cites the lines of `sre.toml` that hold the flow's id |
| `worker-logs` | medium | A listed Worker's logs are off, not kept or not stated in the file, or Wrangler reads another file. One for each such Worker. It cites the listed file, at line 1 |

Review outcomes are counts for each slice. They are not findings.

Each finding has a mark:

- **new**: not reported in the last run.
- **still open**: reported before and still true.
- **gone**: no longer reported: fixed, closed or its record changed. It is listed once.
- **not checked**: this run could not judge it, so it is kept. Its source was not read, or the decisions file could not be read. A `rag` finding reads this in a run without `--rag-log`.

Other words in a report:

- **not measured**: the source has no record. It is never shown as zero.
- **INCOMPLETE**: a source is there but could not be read. This includes the decisions file.
- **Slice unknown**: the slice of a review outcome cannot be worked out from the `plan.md` beside its `progress.md`. The task has no row there, its task table has no Slice column, or its Slice cell does not start with a slice id such as `S1`, `BUG-8` or `REN`. An item id such as `FEAT-close` is a slice id too. An id of capital letters alone counts only when the task id starts with it, as `REN-1` does. A fix task with no row, such as `S8-fix1` or `NM-1-fix1`, is counted under `S8` or `NM-1` instead.

## Task ids

The report reads these as ids, each at most 40 characters:

- Capitals then a number, such as `S8`, `T9` or `REN-1`, with tails such as `-T5`, `.2`, `-fix1`, `-code-2`, `-sec-3`, `-flaky-1` or `-merge1`. A task number after `T` may end in one lowercase letter, as in `P1-T3a`.
- A feature item and its tasks: `FEAT-close`, `FEAT-close-T5`. The slug is one to four words of up to 12 lowercase letters and digits, joined by `-`.
- A bug item's task, written outside its folder: `BUG-7/FIX-1`. It and `BUG-7` cover each other. `BUG-3/FIX-1` does not cover it.

Each may take the same tails. Any other word is not copied into a report. An item folder may have a name outside this form: its tasks then close no miss by id, and a slice named after it reads "unknown".

## Record folders

Review outcomes are counted from three places. Any of them may be absent:

- `docs/plan/`
- `docs/plan/items/<id>/`
- `docs/plan/archive/<name>/`, where the folder holds a `progress.md`. Files lying directly in `archive/` are not records.

Counts for one slice add up over all of them, and each line is cited with its file, so a record folder's name appears in the report. A row that is in two of them is counted twice: the report reads what each record says and does not judge which copy is right. The limits of 2000 done rows and 60 seconds cover all of them together.

The source is never counted in part. It reads "could not be read", and the report is INCOMPLETE, when any one of these is true:

- A record cannot be read.
- `items/`, `archive/`, anything at any depth inside them, or a record file is a symbolic link.
- `items/`, `archive/` or a record file is named in another letter case, such as `Progress.md`. This holds for every file the report reads from the project.
- A `progress.md` under `items/` or `archive/` is not directly inside one folder there, as in `archive/progress.md` or `archive/items/<id>/progress.md`.
- A folder with a `progress.md` has a name that is not an item id: up to 64 ASCII letters, digits, `.`, `_` and `-`.
- `items/` and `archive/` hold more than 20000 files and folders between them, counted at every depth.

## Record a decision

Add a row to `docs/sre/decisions.tsv` in the project. Only the owner should add rows to it. The command only reads this file. Each row has five columns, separated by tab characters, with no header line:

1. The finding id, copied from the report.
2. The date, as dd/mm/yyyy.
3. The decision word.
4. A reference. It may be empty.
5. The owner's words. They must not be empty.

An example row (the id is made up):

```
SRE-miss-without-eval-0123456789abcdef	24/12/2026	no-eval	chat	No eval task for this one.
```

| Word | What it does |
|---|---|
| `no-eval` | Closes a reviewer miss (`miss-without-eval` or `repeated-miss`). The report counts it under "Closed by decision". It closes no other finding |
| `merged` | Counts the finding in "Merged N of M reported". The finding stays listed |
| `accepted` | Records the decision. The finding stays listed |
| `declined` | Records the decision. The finding stays listed |

- The latest date wins for each finding.
- Two different words on the same latest day close nothing.
- A date after tomorrow (UTC) refuses the whole file.
- A bad row also refuses the whole file. The run exits 1 and each reviewer miss reads "not checked".

A decision stops applying when the finding's record changes:

- A miss reopens if its date, its task ids or its "What slipped" text changes.
- Adding or removing an identical row (same date, task and text) reopens those rows.
- A repeated miss also reopens when its count changes, up or down.
- A finding about a shared gate reopens when the gate text changes, or when the misses that name it change. A change only to capitals or spacing in the gate text does not count.
- The `rag-unused` and `rag-empty` findings keep one id each, so a decision on one still applies after it is gone and raised again.

Each reopened finding has another id, so it needs its own decision. A record put back as it was takes its old id, and the old decision applies again.

After an upgrade that adds forms to [Task ids](#task-ids), such as item ids or letter suffixes, a miss row naming one gets a new finding id, so it needs a new decision.

## Limits

- A script cannot prove who recorded a decision.
- The check for links and the open are two steps, by path. A program that writes to the project during the run could swap a folder between them. It is left so: such a program can already change the records themselves, and the report copies no free text from them.
- A decision that is not committed still counts.
- In a project folder owned by another user, the head reads "unknown" and checks that use git can fail.
- Review outcomes for tasks with no row in the `plan.md` beside their `progress.md` read "unknown". A fix task is the exception: it reads as the id before `-fixN`.
- Monitoring coverage is what `sre.toml` declares. No finding there does not mean the flows are monitored.
- Worker logging is what the Wrangler file says, not what is deployed.
- The command changes no evals, plans or code.
