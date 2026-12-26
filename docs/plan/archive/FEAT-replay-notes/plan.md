# Plan

## Intent

Item `FEAT-replay-notes`, slice S53. It covers 9 open review notes on the replay tool and its tests, in one task, and closes 4 other benchmark notes without a fix. The owner chose this part of the draft on 26/12/2026. The other 14 benchmark notes stay open until the owner plans to use those tools.

## UX and acceptance criteria

No screen changes.

- AC-1: Each fault named in the notes of S53-T1 makes at least one check fail, shown first against the old code. A note that asks for one copy or clearer words has a check on that copy or those words.
- AC-2: No check is removed or weakened, and the slowest CI test job stays under 480 seconds.

## Architecture

No change to the design. Decisions are in `architecture.md` beside this file.

## Security

No new trust boundary, workflow change or dependency. Replay runs builder code only in the sandbox and spends money only after the owner approves a run; neither changes. Both reviews run.

- **Shared files:** FEAT-dry (T3 and T6), FEAT-tidy-T7 and S35-T6 plan changes to `replay.sh` or its test. None has started on a pushed branch. Whoever merges second takes main in.
- **Not included:** no paid run, no workflow, `.claude` file or dependency change, nothing deployed.

## Cost

None.

## CI and deployment

No workflow changes. Nothing is deployed.

## Slices and tasks

The notes are in the root `docs/plan/deferred.md` and are closed there. A changed gate file gets its reasoned row in `docs/harness-changes/FEAT-replay-notes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S53-T1 | Replay and its tests | S53 Replay notes | AC-1, AC-2 | `capabilities/benchmark/replay.sh`, `capabilities/benchmark/replay/README.md`, `capabilities/benchmark/plan-template.md` (only if the header needs one source there), `tests/replay_test.sh`. The plan is hashed with `--no-filters`, as the runner does. The run record names everything replay stages. The refusal message names every folder it covers. The staged task table header has one source. Tests compare the whole staged plan, try more plan shapes, and take the sandbox folder and file names from the script, with the marker entries tried as files too. Closes S9-T8-code-1, S9-T8-code-2, S9-T8-sec-1, S9-T8-sec-2, S9-T9-sec-1, S9-T9-sec-3, S9-T10-sec-2, S9-T11-sec-1, NM-1-sec-8 | 200 | for generated fixture plans, with and without a final newline, CRLF or an unticked approval line, the staged plan is the fixture plus the expected text and passes the approval check, or is refused |

## Closed without a fix

| Note | Why |
|---|---|
| S9-T3-sec-1 | Matters only if someone else can write to your own results folder |
| S9-T9-code-2 | The test keeps its own copy on purpose, to check the script independently |
| S9-T9-code-3 | A possible misreading of the word "unknown" that has not been seen. The fixtures are protected |
| S9-T10-sec-1 | Applies only if a later step fetches or pushes from the scratch project. None does today |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by card "Replay fixes only (Recommended)" and "Yes, same terms (Recommended)", 26/12/2026
