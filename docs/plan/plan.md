# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved.

## Intent

From `docs/plan/intent.md`, confirmed by the owner on 20/12/2026. Model the workflow's lifecycles (task, plan approval, slice judging, later the unattended run) as explicit state machines so illegal transitions are impossible, quality is provable, and agents read a compact state instead of prose. Later, give installed projects the same pattern. Owner decisions (parallel items, 20/12/2026): features and bugs run in parallel on separate branches, one plan and marker per item under `docs/plan/items/<id>/`, item chosen by branch `item/<id>`, projects without `items/` unchanged; slice P1 goes first. Owner decisions: tables under `docs/machines/`; SQLite working store with a committed JSONL export; S1 (task lifecycle) first.

## UX and acceptance criteria

No screens. Terminal mockups and the criteria are in `docs/plan/ux.md`. No designer agent was run; the mockups are text written by the main session.

- AC-1: `fsm.sh transition <machine> <id> <event> --role <role>` moves an item along the table in `docs/machines/<machine>.json` and prints the old and new state. An event that is not allowed from the current state, an unknown machine, id or event, or a role the table does not allow for that event exits non-zero and leaves the state and history unchanged.
- AC-2: `docs/machines/task.json` defines the task states `building`, `built`, `reviewing`, `reviewed` and `done`, with the events, roles and owner-only moves from `docs/plan/security.md`. `fsm.sh lint` exits non-zero on an unreachable state, a dead end that is not terminal, two transitions for one state and event, or an unknown role or state name.
- AC-3: A transition writes the new state and its history row in one transaction, and each history row holds the hash of the row before it. `fsm.sh verify` exits non-zero when a row is edited, removed or reordered.
- AC-4: `fsm.sh export` writes the history as JSONL. `fsm.sh rebuild` recreates a database from that export with the same state for every item, and `verify` replays the export and compares it with the database.
- AC-5: `fsm.sh progress` generates `docs/plan/progress.md` rows in the existing format (id, state, turn, cell). The hooks `progress-check.sh` and `review-check.sh` and the tests that read the file accept a generated file unchanged.
- AC-6: `fsm.sh state <machine>` prints one short line per item that is not terminal, so an agent reads state without reading `progress.md` or the plan.
- AC-7: Hostile input is refused with no change to state or history: shell or SQL metacharacters in the machine, id, event or role; control characters or a token-shaped string in a note; a note that is too long.
- AC-8: A one-off `fsm.sh import-progress` reads the existing `docs/plan/progress.md` and records each row as an imported transition, keeping the row's original cell text as its note. The generated file then reproduces every row's id, state and turn.
- AC-9: If Python or the database is missing, unreadable or fails `verify`, `fsm.sh` exits non-zero with a clear message and writes nothing.
- AC-14: With a `docs/plan/items/` folder, the plan gate maps branch `item/<id>` (id matches `^[A-Za-z0-9._-]+$`) to `docs/plan/items/<id>/` and lets code edits through only when that item's marker matches that item's `plan.md` hash. On any other branch only `docs/plan/` may be edited.
- AC-15: Editing or un-approving one item's plan never blocks code edits on another item's branch.
- AC-16: `plan-approval` and `bugfix` write, check and delete only the current item's marker.
- AC-17: `build-slice` and `eval-set` read and write the item's own `progress.md` and `deferred.md`, and two item branches merge without touching each other's plan files.
- AC-18: With no `docs/plan/items/` folder the gate, skills and markers behave exactly as today, and the existing tests pass unchanged.
- AC-19: Branch names or ids with `..`, `/` beyond the `item/` prefix, control characters or non-ASCII are refused, and the gate fails closed.
- AC-20: With a `docs/plan/items/` folder, a change to the shared files (`intent.md`, `architecture.md`, `security.md`) blocks code edits on every item branch until the owner re-approves, and an item's marker must carry that item's id on its own line.
- AC-21: The Stop hooks `progress-check.sh` and `review-check.sh` read the current item's `progress.md` (resolved by one shared helper from branch `item/<id>`, with the same id rule, git command and symlink refusals as the gate) when `docs/plan/items/` exists. On any other branch they check the root `docs/plan/progress.md`, and exit 0 only when that file is absent. The item's sidecar is `docs/plan/.progress-seen-<id>`, covered by the gate's existing `docs/plan/.progress-seen*` rule. A missing helper blocks with a clear reason. The `settings.json` ask rule also covers `docs/plan/items/*/APPROVED`. With no `items/` folder they behave as today.
- AC-10: Later slice S2: the plan-approval and slice machines, and `.claude/` hooks calling the engine and failing closed. Planned after the owner accepts S1.
- AC-11: Later slice S3: Mermaid diagrams generated from the tables, and a CI check that fails when a committed diagram drifts from its table.
- AC-12: Later slice S4: a `state-machines` skill and a `tdd` addition for installed projects, with the exhaustive transition test pattern for Rust `proptest` and TypeScript `fast-check`.
- AC-13: Later slice S5: `docs/eval-tasks.md` is re-run after the agent and skill edits, and the result is recorded in `docs/evals.md`.

## Architecture

Summary of `docs/plan/architecture.md`. One transition table per machine in `docs/machines/`. A Python engine over the standard-library `sqlite3`, behind `scripts/fsm/fsm.sh`, commits state and a hash-chained history row in one transaction. A committed JSONL export rebuilds the database. `progress.md` and a compact state are generated views, so the existing hooks keep working in S1. A linter checks the tables. S1 changes no `.claude/` hook (P1 does, applied by the owner by hand because the gate protects `.claude/`); hooks move onto the engine in S2. Existing precedent: `capabilities/benchmark/hillclimb-state.sh` and `tests/hillclimb_state_test.sh`. Note: `progress-check.sh` says it deliberately checks no legal transitions, because Stop fires only at turn end; the engine checks each transition at the moment it is made.

## Security

Summary of `docs/plan/security.md`. No sign-in. Roles: owner, developer agent, code and security reviewers, judge; the role is declared per call and the owner's typed yes stays the real guard. Six rows for the engine: five open (planned) and one accepted by you (engine availability, with a `rebuild` recovery). The rows turn mitigated when T2, T3, T4 and T5 tests pass. No new dependency. Four P1 rows (branch name path escape, marker reuse, unparsable branch, shared files) are open (planned) and settled with you on 20/12/2026; they turn mitigated when the P1-T1 and P1-T2 tests pass.

## Cost

- Services and licences: none. SQLite and Python are already on the machine (SQLite 3.53.1 checked in this session).
- Agent tokens and time to build S1: unknown. No source yet. The slice record will log it.

## CI and deployment

CI: `.github/workflows/test.yml` runs `bash tests/run-all.sh`, so adding `fsm` to the list in `tests/run-all.sh` puts the new test in CI. The new test and edits to `tests/run-all.sh` may need a reasoned row in `docs/harness-changes.md`, and an entry in `tests/fixtures/gate-tests.txt` if it counts as a gate test; to confirm in T5. Deployment: not deployed.

## Slices and tasks

The judge scores only the AC ids listed against a task of the slice. A per-slice check (for example a real-app screenshot) needs a task that owns it.

Each slice has a short name beside its id (for example `S1 Walking skeleton`), and each task has a Name in the table. Ids stay the key.

For a project with an app, S1 is the walking skeleton: the boot and one end-to-end flow, with VERIFY evidence. S1 is approved by the owner before S2 starts. A library with no app is exempt.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P1-T1 | Gate tests per item | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | tests/hooks_test.sh | 200 | for generated item ids and marker states, a code edit is allowed only when that item's marker matches its plan hash; any hostile id is denied |
| P1-T2 | Gate resolves item from branch (owner edits by hand) | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | .claude/hooks/plan-gate.sh, template/.claude/hooks/plan-gate.sh | 120 | same properties as P1-T1 pass |
| P1-T3 | Skills use item paths (owner edits by hand) | P1 | AC-16, AC-17 | .claude/skills/plan-approval/SKILL.md, .claude/skills/bugfix/SKILL.md, .claude/skills/build-slice/SKILL.md, .claude/skills/eval-set/SKILL.md, .claude/skills/intent-interview/SKILL.md, .claude/skills/existing-code/SKILL.md, .claude/agents/developer.md, .claude/agents/judge.md, .claude/agents/code-reviewer.md, template copies | 300 | n/a, prose and shell checks; reviewers check each item path |
| P1-T4 | Docs, installer and template tests | P1 | AC-17, AC-18 | docs/plan-gate.md, README.md, template/docs/, install.sh, tests/template_test.sh, tests/install_test.sh | 200 | n/a, example tests only; existing install tests pass unchanged |
| P1-T5 | Hooks, settings and reviewer use item paths (owner edits by hand) | P1 | AC-21 | .claude/hooks/progress-check.sh, .claude/hooks/review-check.sh, .claude/hooks/item-dir.sh, .claude/hooks/plan-gate.sh (sources item-dir.sh as the one resolver), .claude/settings.json, .claude/agents/security-reviewer.md, template copies, tests/hooks_test.sh, tests/template_test.sh, docs/harness-changes.md | 350 | n/a, shell and config; reviewers check each item path and that no items/ folder leaves behaviour unchanged |
| S1-T1 | Task table and linter | S1 | AC-2 | docs/machines/task.json, scripts/fsm/lint.py, tests/fsm_test.sh | 220 | lint passes a valid table; any single mutation (dropped target, duplicate event, unknown role, orphan state) fails lint |
| S1-T2 | Engine core: transition, roles, argument checks | S1 | AC-1, AC-7, AC-9 | scripts/fsm/fsm.py, scripts/fsm/fsm.sh, tests/fsm_test.sh | 300 | seeded random event walks never leave the table's states; an illegal event leaves state and history unchanged; hostile strings are refused |
| S1-T3 | Hash chain, export, verify, rebuild | S1 | AC-3, AC-4 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | rebuild(export(history)) gives the same state; any single-row edit, removal or reorder fails verify |
| S1-T4 | Generated views: progress rows and compact state | S1 | AC-5, AC-6 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | the generated file is accepted by both Stop hooks; generating twice gives identical bytes |
| S1-T5 | Import of existing rows, run-all wiring, docs | S1 | AC-8 | scripts/fsm/fsm.py, tests/run-all.sh, tests/fsm_test.sh, docs/harness-changes.md | 250 | import then generate reproduces every row's id, state and turn |

## Deferred acceptance criteria

- AC-10: slice S2, planned after the owner accepts S1.
- AC-11: slice S3, planned after S2.
- AC-12: slice S4, planned after S3.
- AC-13: slice S5, planned after S4.

## Planning gate checklist

- [x] Intent framed through the interview: owner answered the scope, proof, speed, tables, store and first-slice questions on 20/12/2026; `intent.md`
- [ ] UX mocked up
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-13 in `ux.md`, written after the terminal mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: AC-3: state and history row in one SQLite transaction; tested in S1-T3
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: `security.md`: none, local tool, owner confirmed 20/12/2026
- [x] Authorisation and roles answered: `security.md`: authorisation and four roles, owner confirmed 20/12/2026
- [x] NIST and OWASP guidance applied: `security.md`: A01, A03, A08, A09 and NIST SSDF PS.3 noted
- [x] STRIDE table filled in for each trust boundary: `security.md`: six state machine rows (five open, one accepted) and four parallel items rows (all open, planned), each settled with the owner on 20/12/2026
- [x] SBOM kept, and trusted libraries only: no new dependency; standard-library Python only (`security.md`)
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: owner said "Approve" on a card in the session, 20/12/2026 (P1-T5 row widened)
