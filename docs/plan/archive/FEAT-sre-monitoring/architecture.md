# Architecture

Read with `docs/plan/architecture.md` (sections on S40 and S41) and `docs/plan/architecture-sre.md`. This file wins where they differ for S42.

## What changes from the earlier design

| Earlier design | Now | Why |
|---|---|---|
| Six tasks, including telemetry readers | Three tasks, no telemetry | No project has any to test on |
| Coverage counts a signal only when seen in data | Coverage is declared, and says so | Same |
| Alert kind `sre-check`, judged at each run | Refused. Only `platform`, with the date the owner confirmed it | Without telemetry the check would never fire, yet would count as covered |
| Criteria from the root `plan.md`, through `check-owners.sh` | Criteria from `docs/plan/ux.md` | A closed feature's criteria move there with a prefix such as `FEAT-cart/AC-1`, and the root `plan.md` moves to the archive |
| A `stage` setting and a `check-config` command | Neither | S43 is the first to use a stage. The report already gives the reason a file is refused |

## Facts checked on 26/12/2026

- Wrangler 4.177.0 looks for `wrangler.json`, then `.jsonc`, then `.toml` (`findWranglerConfig` in its published `cli.js`).
- An environment's own `observability` replaces the top-level one whole. Without one, the top level applies (`inheritable`, same file).
- `head_sampling_rate` is short for `logs.head_sampling_rate`. Defaults: logs rate 1, `logs.persist` true, traces off ([Cloudflare docs](https://developers.cloudflare.com/workers/wrangler/configuration/)).
- What an existing Worker does with no `observability` key is not documented, so the report says "not stated in the file".

## Parts

All in `capabilities/sre/project/.github/sre/`. Standard library only.

| File | Contract |
|---|---|
| `baseline.py` (new) | `load(project)`: the checked `sre.toml`, or None. `criteria(text)`: ids and lines from `ux.md`. `coverage(config, ids)`: pure, returns counts, one row per flow, and findings |
| `wrangler.py` (new) | `logging(text, kind, env)`: pure, returns only logs, kept, rate and traces. Everything else is dropped inside this function |
| `report.py` | Schema 4: the coverage and worker rows, their checks, four rules and the entries to add |
| `sre.py`, `records.py` | Wiring. `text_of`, the size limit, the link check and the fixed reasons are reused |

- **Schema of `sre.toml`:** unknown keys are refused. A flow id is `[a-z][a-z0-9-]{0,39}` and used once; an environment name is `[A-Za-z0-9_-]{1,64}`. A target is above 0 and below 100. A date is real and not in the future. A criterion may be in several flows, but not also in `not_a_flow`. A Worker's `config` is a path inside the project to a file with one of the three names. At most 200 flows and 50 Workers.
- **Criteria:** a list line or table row starting with `AC-<n>` or `<item id>/AC-<n>`, outside fenced code. `check-owners.sh` does not know the prefix, so it is not called. A test holds the two rules together on lines without a prefix.
- **Rules, all medium:** `coverage-gap` (one per flow), `unclassified-criterion` and `criterion-not-found` (one each, with lines), `worker-logs` (one per Worker). None can be closed by a decision: mark the criterion not a flow, or fix the gap.
- **Logs:** `logs.enabled` when stated, else `enabled`. Sampling below 100% and traces off are shown, not findings, because both can be a choice about cost.
- **Report version:** 4, so the first run cannot compare with an earlier report, as in S41.
- **Upgrade:** none. Nothing is installed into a project.

## Slices and tasks

The task table is in `plan.md`. Order: T1, T2, T3. Each task ends with a working report.

Not tried on a real app yet: the draft was checked against this repo's `ux.md` only, which has no app flows.

## How to run it

n/a
