# Plan: build only what is needed now (FEAT-yagni)

AC ids are local to this item; outside its folder write `FEAT-yagni/AC-1`.

## Intent

Remove what nothing uses, and tell the agents to plan only what is needed. The owner's answers and the evidence: `intent.md`.

## UX and acceptance criteria

No screens. The exact wording is in `ux.md`.

- AC-1: The `magos` is told to leave out any part that no acceptance criterion or `CLAUDE.md` rule needs, and to list what it left out.
- AC-2: The `magos` is told when to use a state machine, to write its table and to name its end states. The `tdd` guide says how to test every state with every event.
- AC-3: The template and root copies of each changed file match.
- AC-4: No CI job, script or test calls the engine, and the rule that a suite skipped by the shards must run in its own job is still tested.
- AC-5: `scripts/fsm/`, `docs/machines/` and `tests/fsm_test.sh` are gone.
- AC-6: The pilot files are gone, and `replay.sh` behaves as before. ET-2 still qualifies.
- AC-7: The hill-climb files are gone, and `replay.sh` behaves as before. ET-7 still qualifies.
- AC-8: `cap.sh validate` passes, and the README files describe only what is left.
- AC-9: Open findings about removed code are settled by the owner, and #169 is closed with a note that says why.

## Architecture

Details and order of work: `architecture.md`. Guidance first, then the engine, then the benchmark tools.

## Security

Three STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service and no paid eval run. Agent tokens: unknown. CI: one job fewer; `fsm` took about two minutes on 28/12/2026.

## CI and deployment

T3 changes `.github/workflows/test.yml`, which the owner approves. The PR check is expected to fail on protected files, for the owner to review. Not deployed. Projects get the YG1 wording with their next upgrade.

## Slices and tasks

Reviewed per task: YG1 touches `.claude/`, YG2 touches CI, and YG3 touches code that limits spending. Sizes count added and removed lines, tests included, and are estimates.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-yagni-T1 | YAGNI line for planning **[owner]** | YG1 Guidance | AC-1, AC-3 | `template/.claude/agents/magos.md`, `.claude/agents/magos.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-yagni.md` | 20 | n/a: prose with static checks |
| FEAT-yagni-T2 | State machine guidance **[owner]** | YG1 Guidance | AC-2, AC-3 | `template/.claude/agents/magos.md`, `.claude/agents/magos.md`, `template/.claude/skills/tdd/property-tests.md`, `.claude/skills/tdd/property-tests.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-yagni.md` | 30 | n/a: prose with static checks |
| FEAT-yagni-T3 | Take the engine out of CI **[owner approves the workflow]** | YG2 Engine | AC-4 | `.github/workflows/test.yml`, `tests/ci_test.sh`, `tests/run-all.sh`, `docs/harness-changes/FEAT-yagni.md` | 250 | n/a: existing sweeps of the workflow checks stay |
| FEAT-yagni-T4 | Remove the engine **[owner settles the findings and #169]** | YG2 Engine | AC-5, AC-9 | `scripts/fsm/`, `docs/machines/`, `tests/fsm_test.sh`, `docs/plan/deferred.md`, `docs/harness-changes/FEAT-yagni.md` | 1900, in commits of 400 or fewer | n/a: deletion |
| FEAT-yagni-T5 | Remove the pilot | YG3 Benchmark | AC-6, AC-8 | `capabilities/benchmark/`, `capabilities/README.md`, `README.md`, `tests/run-all.sh`, `tests/replay_test.sh`, `tests/benchmark_bookkeeping_test.sh`, `tests/benchmark_guide_test.sh`, `tests/benchmark_hidden_test.sh`, `tests/benchmark_pilot_test.sh`, `tests/benchmark_prepare_test.sh`, `tests/benchmark_evals_test.sh`, `docs/harness-changes/FEAT-yagni.md` | 1350, in commits of 400 or fewer | n/a: deletion |
| FEAT-yagni-T6 | Remove the hill-climb tools | YG3 Benchmark | AC-7, AC-8 | `capabilities/benchmark/`, `tests/run-all.sh`, `tests/hillclimb_state_test.sh`, `tests/mine_tasks_test.sh`, `tests/split_test.sh`, `docs/plan/items/FEAT-deferred/plan.md`, `docs/harness-changes/FEAT-yagni.md` | 700, in commits of 400 or fewer | n/a: deletion |

T6 also cuts `split.sh` and `hillclimb-state.sh` from S35-T7 in `FEAT-deferred`; its ET-8 part stays.

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner answered seven questions on 29/12/2026; `intent.md`
- [x] UX mocked up: no screens; exact wording in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-9
- [x] Architecture uses DDD and vertical slices: three slices; `architecture.md`
- [x] SOLID principles applied: not applicable, wording and deletions
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable
- [x] Event driven where more than one domain is involved: not applicable
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in
- [x] Authorisation and roles answered: unchanged, the owner only
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: three rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing checks stay
- [ ] Costs considered: agent tokens are unknown
- [x] CI planned and deployment assessed: section above; not deployed
- [x] Plan approved: by card "Approve the plan", 29/12/2026
