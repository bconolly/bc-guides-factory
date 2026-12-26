# Plan

## Intent

Item `FEAT-sre-monitoring`, slice S42. Show which user flows of an app have no signal, target or alert, and whether its Cloudflare Workers keep their logs. Reading telemetry is a later slice, because no project has any (owner, 26/12/2026). Details: `intent.md`.

## UX and acceptance criteria

Mockups: `ux.md`.

- AC-1: With no `docs/sre/sre.toml` the coverage reads "not measured" and the exit code does not change. A file that breaks the schema gives an INCOMPLETE report and exit 1. The reason names the entry by its position and the rule it breaks, never the file's text.
- AC-2: Every criterion in `docs/plan/ux.md`, with or without a feature prefix, is in a flow, marked not a flow with a reason, or counted as in neither. Those in neither make one finding that cites their lines. An id in `sre.toml` that `ux.md` no longer has makes a finding too.
- AC-3: Coverage is the flows with a signal, a target and a confirmed alert, over all flows. The report always says it is declared and not checked against live data. With no flows it reads "n/a", never 0% or 100%. Each flow with a gap makes one finding that names what is missing.
- AC-4: For each gap the report gives the entry to add, with the target and the alert date left blank. The file is refused while either is blank, and accepted once both are filled in.
- AC-5: For each listed Worker the report shows whether logs are kept, the sampling rate and whether traces are on, for the environment named. A finding is raised when logs are off, not kept, or not stated in the file. Wrangler files that are not listed are counted. TOML, JSON and JSON with comments give the same result.
- AC-6: No `vars` name or value, route, service name, reason or other text from these files reaches a report, an error or the terminal. Only flow ids, environment names, file paths, criterion ids, dates, numbers and fixed words do.
- AC-7: The guide explains the file, how to draft it with Claude and check it, what "declared" does not prove, and that dashboard settings can differ from the Wrangler file.

## Architecture

`architecture.md` in this folder. Two new files, `baseline.py` and `wrangler.py`, join the existing `sre` command, and the report format becomes version 4.

## Security

`security.md` in this folder: five rows, all open (planned). No new secret, dependency or permission.

## Cost

No services or licences, and no model when it runs. Agent tokens to build it: unknown.

## CI and deployment

New checks go in `tests/sre_test.sh`, which CI already runs. No `.github/` change. Not deployed.

## Slices and tasks

Order: T1, T2, T3. Before each task, also check the `open` rows of the root `docs/plan/deferred.md` that name one of its files.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S42-T1 | Read the flows and find the gaps | S42 Monitoring coverage | AC-1, AC-2, AC-6 | `capabilities/sre/project/.github/sre/baseline.py` (new), `sre.py`, `records.py` and `report.py` beside it, `tests/sre_test.sh`, `docs/harness-changes.md` | 390 | every criterion is in exactly one of flow, not a flow, neither; any bytes are accepted or refused with a fixed reason; marker text never appears in any output |
| S42-T2 | Show coverage and the entries to add | S42 Monitoring coverage | AC-3, AC-4, AC-6, AC-7 | `baseline.py`, `report.py`, `sre.py`, `capabilities/sre/README.md`, `capabilities/sre/capability.json`, `tests/sre_test.sh`, `docs/harness-changes.md` | 330 | covered is never above total; an entry to add is refused while blank and accepted once filled in; a version 4 report always loads back |
| S42-T3 | Check that Workers keep their logs | S42 Monitoring coverage | AC-5, AC-6, AC-7 | `capabilities/sre/project/.github/sre/wrangler.py` (new), `baseline.py`, `report.py`, `sre.py`, `capabilities/sre/README.md`, `tests/sre_test.sh`, `docs/harness-changes.md` | 380 | removing comments never changes a string; the three formats give the same result; no `vars` name or value appears in any output |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: card answers, 26/12/2026; `intent.md`
- [x] UX mocked up: text mockup in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-7
- [x] Architecture uses DDD and vertical slices: each task ends with a working report; `architecture.md`
- [x] SOLID principles applied: pure functions, one job per file
- [x] ACID transactions wherever there is a data store: n/a: no data store. The report folder is still renamed into place
- [x] APIs separate the tiers, with logic in the right tier: readers, rules and report stay apart
- [x] Event driven where more than one domain is involved: n/a: one domain
- [x] Authentication answered, including social logins and MFA: n/a: local command
- [x] Authorisation and roles answered: n/a: local command
- [x] NIST and OWASP guidance applied: `security.md`
- [x] STRIDE table filled in for each trust boundary: five rows in `security.md`, all open (planned)
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing checks apply, no change
- [x] Costs considered: see Cost
- [x] CI planned and deployment assessed: see CI and deployment
- [x] Plan approved: by card "Approve S42 plan", 26/12/2026
