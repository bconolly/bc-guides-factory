# Plan: unattended runs on a stock Mac (FEAT-mac-runner)

Status: approved by the owner on 27/12/2026. AC ids are local to this item.

## Intent

See `intent.md`.

## UX and acceptance criteria

No screens. From `ux.md`.

- AC-1: With no `setsid` and with `perl`, a run starts, and the time cap and SIGTERM stop claude and its children.
- AC-2: With neither, the run exits 2 before claude starts and the report says why.
- AC-3: With `setsid`, behaviour is unchanged.
- AC-4: The benchmark tools still refuse without `setsid`, before any claude call.
- AC-5: The three autonomous tests pass on a macOS CI job.

## Architecture

See `architecture.md`.

## Security

Three STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. The repo is public; macOS runner minutes are expected to be free (not verified on this account). Agent tokens: unknown.

## CI and deployment

T1 adds one macOS job to `test.yml`. Not deployed.

## Slices and tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-mac-runner-T1 | Start process groups without setsid and test on macOS **[owner]** | FEAT-mac-runner Mac unattended runs | AC-1, AC-2, AC-3, AC-4, AC-5 | `capabilities/_lib/proc.sh`, `capabilities/autonomous/{run.sh,README.md}`, `capabilities/benchmark/{replay.sh,run-pilot.sh}`, `.github/workflows/test.yml`, `tests/{autonomous,replay,benchmark_pilot,benchmark_guide,ci}_test.sh`, `tests/fixtures/no-setsid.sh`, `docs/harness-changes/FEAT-mac-runner.md` | 150 | for generated argument lists, the child started through either path gets exactly those arguments |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: owner's "Yes please" and plan card, 27/12/2026; `intent.md`
- [x] UX mocked up: no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-5; `ux.md`
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: not applicable, shell scripts with no data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: three rows; `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency; `security.md`
- [x] CI security checks in place before PR acceptance: existing CI stays; `architecture.md`
- [x] Costs considered: Cost section above
- [x] CI planned and deployment assessed: CI and deployment section above; not deployed
- [x] Plan approved: by card "Approve the plan", 27/12/2026, for code edits on `claude/project-thread-kupmsa`
