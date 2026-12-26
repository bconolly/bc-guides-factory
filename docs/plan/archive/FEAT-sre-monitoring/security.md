# Security plan

Item `FEAT-sre-monitoring`. Read with `docs/plan/security.md`, sections "SRE capability (S40) security" and "SRE rag use (S41) security".

Authentication, authorisation, roles and state machines: none. A local command, run by the owner, with no network, credentials or stored state.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| Wrangler file to the report | Information disclosure: `vars` can hold secrets | Only the logging settings and whether an environment has its own block leave the parser. Errors are fixed words | S42-T3: marker text in every other field never appears in a report or error | mitigated (S42-T3): `no_secret_in_a_wrangler_file_reaches_any_output` |
| `sre.toml` and `ux.md` to the report | Information disclosure, Tampering: text written to steer a reader or model | Only flow ids, listed paths, environment names, dates and numbers of a fixed shape. Routes, services and reasons are never copied | S42-T1, S42-T2: same marker test | mitigated (S42-T1, S42-T2): `no_marked_text_reaches_any_output` |
| Path in `sre.toml` to the file system | Information disclosure: reading outside the project | Must be inside the project with a Wrangler file name. Links are refused | S42-T3: `..`, absolute and linked paths | mitigated (S42-T3): `a_broken_listed_file_leaves_the_coverage_shown`, `a_link_to_nothing_is_not_an_absent_file` |
| Large or broken files to the parser | Denial of service | The S40 size limit, count limits, and a refusal on deep nesting | S42-T1, S42-T3: any bytes are accepted or refused with a fixed reason | mitigated (S42-T1, S42-T3): `broken_files_have_fixed_reasons`, `any_wrangler_bytes_are_read_or_refused` |
| Report to the owner | Repudiation: declared coverage taken as proof | The report and guide say "declared, not checked against live data" every time | S42-T2, S42-T3 | mitigated (S42-T2, S42-T3): `the_report_states_what_was_checked`, `the_lines_are_said_to_come_from_the_files` |

Residual: the owner can declare a signal or alert that does not exist. Only telemetry can show that.

## Standards that apply

OWASP Top 10 2021 A01, A03 and A09. NIST SSDF PW.5 and PW.8.

## Software bill of materials and libraries

No new dependency, secret, permission, workflow or action.
