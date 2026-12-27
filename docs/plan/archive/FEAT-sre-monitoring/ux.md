# UX and acceptance criteria

## Mockups

The numbers and names are examples. The file the owner reviews, `docs/sre/sre.toml`:

```toml
schema = 1

[[flow]]
id = "place-order"
criteria = ["AC-3", "FEAT-cart/AC-1"]
signal = { service = "shop-api", method = "POST", route = "/orders/:id" }
slo = { target = 99.5, window_days = 7, max_ms = 800 }
alert = { kind = "platform", confirmed = "20/12/2026" }

[[flow]]
id = "sign-in"
criteria = ["AC-1"]
signal = { service = "shop-api", method = "POST", route = "/session" }

[[not_a_flow]]
criteria = ["AC-9"]
reason = "build-time check"

[[worker]]
config = "wrangler.jsonc"
env = "production"
```

The new part of the report:

```text
## Monitoring coverage
- monitoring coverage: 1 of 2 flows have a signal, a target and an alert (50%)
  As declared in docs/sre/sre.toml. Not checked against live data.
  - place-order: signal yes, target yes, alert confirmed 20/12/2026
  - sign-in: signal yes, target MISSING, alert MISSING
  - Criteria: 3 in a flow, 1 not a flow, 2 in neither
- worker logging: 1 Worker listed
  - wrangler.jsonc, env production: logs kept, sampling 100%, traces off
  - 1 Wrangler file is not listed

### Entries to add
In the [[flow]] with id "sign-in":
    slo = { target = , window_days = 7 }
    alert = { kind = "platform", confirmed = "" }
```

With no `docs/sre/sre.toml`, both lines read "not measured", as today, with how to turn them on.

## Acceptance criteria

- AC-1: With no `docs/sre/sre.toml` the coverage reads "not measured" and the exit code does not change. A file that breaks the schema gives an INCOMPLETE report and exit 1. The reason names the entry by its position and the rule it breaks, never the file's text.
- AC-2: Every criterion in `docs/plan/ux.md`, with or without a feature prefix, is in a flow, marked not a flow with a reason, or counted as in neither. Those in neither make one finding that cites their lines. An id in `sre.toml` that `ux.md` no longer has makes a finding too.
- AC-3: Coverage is the flows with a signal, a target and a confirmed alert, over all flows. The report always says it is declared and not checked against live data. With no flows it reads "n/a", never 0% or 100%. Each flow with a gap makes one finding that names what is missing.
- AC-4: For each gap the report gives the entry to add, with the target and the alert date left blank. The file is refused while either is blank, and accepted once both are filled in.
- AC-5: For each listed Worker the report shows whether logs are kept, the sampling rate and whether traces are on, for the environment named. A finding is raised when logs are off, not kept, or not stated in the file. Wrangler files that are not listed are counted. TOML, JSON and JSON with comments give the same result.
- AC-6: No `vars` name or value, route, service name, reason or other text from these files reaches a report, an error or the terminal. Only flow ids, environment names, file paths, criterion ids, dates, numbers and fixed words do.
- AC-7: The guide explains the file, how to draft it with Claude and check it, what "declared" does not prove, and that dashboard settings can differ from the Wrangler file.
