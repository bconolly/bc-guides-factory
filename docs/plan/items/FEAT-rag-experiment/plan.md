# Plan: finish and run the rag experiment (FEAT-rag-experiment)

AC ids are local to this item; outside its folder write `FEAT-rag-experiment/AC-1`.

## Intent

Find out whether the snippet library makes Claude Code cheaper without making it worse. The findings and open questions are in `intent.md`.

## UX and acceptance criteria

No screens. The proposed task list is in `ux.md`.

- AC-1: In the library arm, the search tool is allowed under the name Claude Code gives it. A test checks the name against the server the runner starts, and the pilot shows real calls.
- AC-2: A run starts from one commit with no history, no remote, no Armature hooks and no plan files. A test looks for the finished commit and does not find it.
- AC-3: Every run has a budget and turn cap. A run that times out or hits a cap is recorded as a fail and the script goes on.
- AC-4: `run.py --qualify` makes no Claude run, and passes a task only if its hidden tests fail at the start and pass with the finished code.
- AC-5: All 12 tasks qualify, and the owner has approved the list. The React rows are removed from `tasks.csv`.
- AC-6: Arm C's 10 entries and the decision rule are frozen before the pilot.
- AC-7: The pilot's 9 runs are recorded, with the real cost per run and the number of library calls.
- AC-8: The full set runs only after the owner approves its number of runs.
- AC-9: The result, or the early stop, is in `docs/evals.md` and the `rag` README, with the task count, runs per arm, model and limits.

## Architecture

Details, stages and where it runs: `architecture.md`.

## Security

Five STRIDE rows in `security.md`, all open (planned).

## Cost

Proposed limit: US$2 a run. The limit is what is being approved; the real cost is likely lower but is not known until the pilot.

| Stage | Runs | At most |
|---|---|---|
| Runner and tasks | 0 paid | nothing beyond the building agents' own tokens (unknown) |
| Pilot | 9 | US$18 |
| Full set, 3 times each | 99 more | US$198 |
| Or 2 times each | 63 more | US$126 |

Why US$2: the one measured slice cost US$6.30 for three tasks, about US$2.10 each, and that included the main session, two reviewers and the judge (`docs/evals.md`, 27/11/2026). A run here is one builder with no reviewers. The cap can overshoot a little. On a subscription the dollar figure is notional and the runs use the plan's allowance instead.

## CI and deployment

No workflow change. The new tests run in the existing `rag-python` job. CI never makes a Claude run. Not deployed.

## Slices and tasks

Sizes count added and removed lines, tests included, and are estimates.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-rag-experiment-T1 | Make the runner fair and capped | RX1 Ready to run | AC-1, AC-2, AC-3 | `capabilities/rag/experiment/run.py`, `capabilities/rag/scripts/experiment.sh`, `capabilities/rag/tests/test_experiment_run.py` | 300 | the plan of runs holds each task, arm and repeat once, and a resume never repeats a recorded run |
| FEAT-rag-experiment-T2 | Qualify tasks and warn in the analysis | RX1 Ready to run | AC-4 | `capabilities/rag/experiment/run.py`, `capabilities/rag/experiment/analyse.py`, `capabilities/rag/tests/test_experiment_run.py`, `capabilities/rag/tests/test_analyse.py` | 250 | the order of result rows never changes the analysis |
| FEAT-rag-experiment-T3 | Write tasks 1, 6 and 9, for the pilot | RX1 Ready to run | AC-5 | `capabilities/rag/experiment/tasks/`, `capabilities/rag/experiment/tasks.csv`, `capabilities/rag/experiment/repos.env` | 700, in commits of 400 or fewer | n/a: task text and copied tests |
| FEAT-rag-experiment-T4 | Write tasks 2, 3, 4 and 5 | RX1 Ready to run | AC-5 | `capabilities/rag/experiment/tasks/`, `capabilities/rag/experiment/tasks.csv` | 900, in commits of 400 or fewer | n/a: task text and copied tests |
| FEAT-rag-experiment-T5 | Write tasks 7, 8, 10, 11 and 12 | RX1 Ready to run | AC-5, AC-6 | `capabilities/rag/experiment/tasks/`, `capabilities/rag/experiment/tasks.csv`, `capabilities/rag/experiment/arms/static_ids.txt`, `capabilities/rag/experiment/arms/static_snippets.md` | 1100, in commits of 400 or fewer | n/a: task text and copied tests |
| FEAT-rag-experiment-T6 | Approve the task list, the place and the 9 runs **[owner]** | RX2 Pilot | AC-5, AC-6 | `docs/plan/items/FEAT-rag-experiment/progress.md` | 5 | n/a: owner step |
| FEAT-rag-experiment-T7 | Run the pilot and report | RX2 Pilot | AC-1, AC-7 | `capabilities/rag/.gitignore`, `capabilities/rag/experiment/runs/results.csv`, `docs/evals.md` | 30 | n/a: a run |
| FEAT-rag-experiment-T8 | Run the full set **[owner approves the number first]** | RX3 Answer | AC-8 | `capabilities/rag/experiment/runs/results.csv` | 100 | n/a: a run |
| FEAT-rag-experiment-T9 | Record the result | RX3 Answer | AC-9 | `docs/evals.md`, `capabilities/rag/README.md` | 40 | n/a: prose |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [ ] Intent framed through the interview: two decision cards answered on 29/12/2026; two questions still open, `intent.md`
- [x] UX mocked up: no screens; the task list is in `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-9
- [x] Architecture uses DDD and vertical slices: three slices, each ending in something the owner can judge
- [x] SOLID principles applied: not applicable, two existing scripts
- [x] ACID transactions wherever there is a data store: not applicable, results are one appended CSV file
- [x] APIs separate the tiers, with logic in the right tier: not applicable
- [x] Event driven where more than one domain is involved: not applicable
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in
- [x] Authorisation and roles answered: unchanged, the owner only
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: five rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing checks stay
- [ ] Costs considered: capped, but the real cost per run is unknown until the pilot
- [x] CI planned and deployment assessed: section above; not deployed
- [ ] Plan approved
