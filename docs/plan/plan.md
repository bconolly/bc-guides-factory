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
- AC-10: Slice S2: the plan-approval and slice machines, and `.claude/` hooks calling the engine and failing closed. Split into AC-10.1 to AC-10.7 below so the judge can score each part.
- AC-10.1: `docs/machines/plan-approval.json` has the states `draft`, `approved` and `stale`. `approve` (from draft or stale) and `withdraw` are owner-only, and need an owner quote and a 40-hex `plan_hash`. `plan_changed` (approved to stale) is refused while the hash is unchanged. Lint passes, and illegal moves change nothing.
- AC-10.2: `docs/machines/slice.json` has the states `building`, `judged-pass`, `judged-fail` and `accepted`. The judge records pass or fail. Acceptance is owner-only and needs a quote. Fix rounds are capped at 4, and round 4 needs an owner quote. Generated slice rows pass `progress-check.sh`.
- AC-10.3: in a project that has `docs/machines/task.json` or `docs/plan/fsm-history.jsonl`, `review-check.sh`, `progress-check.sh` and `plan-gate.sh` read state through `fsm.sh`. In these cases the Stop hooks block, and plan-gate denies every edit outside `docs/plan/`, each with a clear message: python3 or `fsm.sh` is missing, the database is missing or corrupt, `verify` fails, or `progress.md` differs from the generated view. In a project with neither file, every existing hook check passes unchanged.
- AC-10.4: a reviewer head and the `reviewers_done` head must equal `git rev-parse HEAD`. `both_pass` is refused when any file outside the allowed list changed between the head and HEAD.
- AC-10.5: the harness guard fails when an owner-only transition is removed from a table, or opened to another role, compared with the table's first committed version, unless a reasoned row covers it. Each task that changes a file in `docs/machines/` needs its own row.
- AC-10.6: every `add` and `transition` rewrites the export and `progress.md` after its commit. The real `progress.md` (task and slice rows, in file order) is imported, `verify` passes, and the export is committed.
- AC-10.7: the secret patterns live in one data file that the engine, `install.sh` and `install.ps1` all read. If the file is missing or unreadable, each reader fails closed.
- AC-14: With a `docs/plan/items/` folder, the plan gate maps branch `item/<id>` (id matches `^[A-Za-z0-9._-]+$`) to `docs/plan/items/<id>/` and lets code edits through only when that item's marker matches that item's `plan.md` hash. On any other branch only `docs/plan/` may be edited.
- AC-15: Editing or un-approving one item's plan never blocks code edits on another item's branch.
- AC-16: `plan-approval` and `bugfix` write, check and delete only the current item's marker.
- AC-17: `build-slice` and `eval-set` read and write the item's own `progress.md` and `deferred.md`, and two item branches merge without touching each other's plan files.
- AC-18: With no `docs/plan/items/` folder the gate, skills and markers behave exactly as today, and the existing tests pass unchanged.
- AC-19: Branch names or ids with `..`, `/` beyond the `item/` prefix, control characters or non-ASCII are refused, and the gate fails closed.
- AC-20: With a `docs/plan/items/` folder, a change to the shared files (`intent.md`, `architecture.md`, `security.md`) blocks code edits on every item branch until the owner re-approves, and an item's marker must carry that item's id on its own line.
- AC-21: The Stop hooks `progress-check.sh` and `review-check.sh` read the current item's `progress.md` (resolved by one shared helper from branch `item/<id>`, with the same id rule, git command and symlink refusals as the gate) when `docs/plan/items/` exists. On any other branch they check the root `docs/plan/progress.md`, and exit 0 only when that file is absent. The item's sidecar is `docs/plan/.progress-seen-<id>`, covered by the gate's existing `docs/plan/.progress-seen*` rule. A missing helper blocks with a clear reason. The `settings.json` ask rule also covers `docs/plan/items/*/APPROVED`. With no `items/` folder they behave as today.
- AC-11: Later slice S3: Mermaid diagrams generated from the tables, and a CI check that fails when a committed diagram drifts from its table.
- AC-12: Later slice S4: a `state-machines` skill and a `tdd` addition for installed projects, with the exhaustive transition test pattern for Rust `proptest` and TypeScript `fast-check`.
- AC-13: Later slice S5: `docs/eval-tasks.md` is re-run after the agent and skill edits, and the result is recorded in `docs/evals.md`.

## Architecture

Summary of `docs/plan/architecture.md`. One transition table per machine in `docs/machines/`. A Python engine over the standard-library `sqlite3`, behind `scripts/fsm/fsm.sh`, commits state and a hash-chained history row in one transaction. A committed JSONL export rebuilds the database. `progress.md` and a compact state are generated views, so the existing hooks keep working in S1. A linter checks the tables. S1 changes no `.claude/` hook (P1 does, applied by the owner by hand because the gate protects `.claude/`); hooks move onto the engine in S2. Existing precedent: `capabilities/benchmark/hillclimb-state.sh` and `tests/hillclimb_state_test.sh`. Note: `progress-check.sh` says it deliberately checks no legal transitions, because Stop fires only at turn end; the engine checks each transition at the moment it is made.

S2 (reasoning in `docs/plan/s2-draft.md`): two more tables, `plan-approval` and `slice`. A `Repo` port in the engine checks reviewer heads against the real HEAD. Every write also rewrites the export and `progress.md`, and `fsm.sh check` compares them. The template hooks switch to the engine only when `docs/machines/task.json` or `docs/plan/fsm-history.jsonl` exists, and then fail closed. Hooks only read; no hook fires a transition. The skills move rows only through `fsm.sh`. One shared secret-pattern file is read by the engine and both installers. The root `.claude/` changes only when the owner runs `install.sh --upgrade .` after the merge. "How to run it" in `architecture.md` is `n/a`: a command-line library with no app; proof is test output.

## Security

Summary of `docs/plan/security.md`. No sign-in. Roles: owner, developer agent, code and security reviewers, judge; the role is declared per call and the owner's typed yes stays the real guard. Six rows for the engine: five open (planned) and one accepted by you (engine availability, with a `rebuild` recovery). The rows turn mitigated when T2, T3, T4 and T5 tests pass. No new dependency. Four P1 rows (branch name path escape, marker reuse, unparsable branch, shared files) are open (planned) and settled with you on 20/12/2026; they turn mitigated when the P1-T1 and P1-T2 tests pass.

S2 adds five rows, all open (planned in S2): the engine-mode signal to the hooks, the engine to git, the engine to the live progress hook, owner approval recorded in the engine, and the shared secret-pattern file. S2 also plans to close rows 52, 57 (residual), 59, 60 (residual) and 61.

## Cost

- Services and licences: none. SQLite and Python are already on the machine (SQLite 3.53.1 checked in this session).
- Agent tokens and time to build S1: unknown. No source yet. The slice record will log it.
- S2: no new service, licence or dependency (Python standard library, git, bash and jq, already in use). Agent tokens and time: unknown, no source yet.

## CI and deployment

CI: `.github/workflows/test.yml` runs `bash tests/run-all.sh`, so adding `fsm` to the list in `tests/run-all.sh` puts the new test in CI. The new test and edits to `tests/run-all.sh` may need a reasoned row in `docs/harness-changes.md`, and an entry in `tests/fixtures/gate-tests.txt` if it counts as a gate test; to confirm in T5. Deployment: not deployed.

S2 edits nothing under `.github/`. Its tests run in the existing `bash tests/run-all.sh` CI job, and the pwsh suite runs in the existing `pwsh` job. S2-T12 adds `fsm-history.jsonl` to `template/.github/scripts/lock-files.txt` (the root commit-size check runs the template script), so the generated export is left out of the 400-line count; the owner confirms that line when the task runs. The CI `rebuild` then `verify --base` step stays in S3.

## Slices and tasks

The judge scores only the AC ids listed against a task of the slice. A per-slice check (for example a real-app screenshot) needs a task that owns it.

Each slice has a short name beside its id (for example `S1 Walking skeleton`), and each task has a Name in the table. Ids stay the key.

For a project with an app, S1 is the walking skeleton: the boot and one end-to-end flow, with VERIFY evidence. S1 is approved by the owner before S2 starts. A library with no app is exempt.

### P1 Parallel items

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P1-T1 | Gate tests per item | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | tests/hooks_test.sh | 200 | for generated item ids and marker states, a code edit is allowed only when that item's marker matches its plan hash; any hostile id is denied |
| P1-T2 | Gate resolves item from branch (owner edits by hand) | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | .claude/hooks/plan-gate.sh, template/.claude/hooks/plan-gate.sh | 120 | same properties as P1-T1 pass |
| P1-T3 | Skills use item paths (owner edits by hand) | P1 | AC-16, AC-17 | .claude/skills/plan-approval/SKILL.md, .claude/skills/bugfix/SKILL.md, .claude/skills/build-slice/SKILL.md, .claude/skills/eval-set/SKILL.md, .claude/skills/intent-interview/SKILL.md, .claude/skills/existing-code/SKILL.md, .claude/agents/developer.md, .claude/agents/judge.md, .claude/agents/code-reviewer.md, template copies | 300 | n/a, prose and shell checks; reviewers check each item path |
| P1-T4 | Docs, installer and template tests | P1 | AC-17, AC-18 | docs/plan-gate.md, README.md, template/docs/, install.sh, tests/template_test.sh, tests/install_test.sh | 200 | n/a, example tests only; existing install tests pass unchanged |
| P1-T5 | Hooks, settings and reviewer use item paths (owner edits by hand) | P1 | AC-21 | .claude/hooks/progress-check.sh, .claude/hooks/review-check.sh, .claude/hooks/item-dir.sh, .claude/hooks/plan-gate.sh (sources item-dir.sh as the one resolver), .claude/settings.json, .claude/agents/security-reviewer.md, template copies, tests/hooks_test.sh, tests/template_test.sh, docs/harness-changes.md | 350 | n/a, shell and config; reviewers check each item path and that no items/ folder leaves behaviour unchanged |

### S1 Task lifecycle

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S1-T1 | Task table and linter | S1 | AC-2 | docs/machines/task.json, scripts/fsm/lint.py, tests/fsm_test.sh | 220 | lint passes a valid table; any single mutation (dropped target, duplicate event, unknown role, orphan state) fails lint |
| S1-T2 | Engine core: transition, roles, argument checks | S1 | AC-1, AC-7, AC-9 | scripts/fsm/fsm.py, scripts/fsm/fsm.sh, tests/fsm_test.sh | 300 | seeded random event walks never leave the table's states; an illegal event leaves state and history unchanged; hostile strings are refused |
| S1-T3 | Hash chain, export, verify, rebuild | S1 | AC-3, AC-4 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | rebuild(export(history)) gives the same state; any single-row edit, removal or reorder fails verify |
| S1-T4 | Generated views: progress rows and compact state | S1 | AC-5, AC-6 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | the generated file is accepted by both Stop hooks; generating twice gives identical bytes |
| S1-T5 | Import of existing rows, run-all wiring, docs | S1 | AC-8 | scripts/fsm/fsm.py, tests/run-all.sh, tests/fsm_test.sh, docs/harness-changes.md | 250 | import then generate reproduces every row's id, state and turn |

### S2 Approval and slice machines, hooks on the engine

Reasoning, the one home for each rule and the protected paths: `docs/plan/s2-draft.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties | Proof |
|---|---|---|---|---|---|---|---|
| S2-T1 | Lint and import tidy-ups | S2 | AC-2, AC-7, AC-8 | scripts/fsm/lint.py, scripts/fsm/fsm.py, tests/fsm_test.sh | 150 | lint returns problems and never raises for any JSON value in any top-level key (S1-T1-sec-4); for each importable state and turn 0 to 4, the engine's guard turn equals the turn shown (S1-T5-code-7); no refusal message contains any byte of the offending line, only its line number (S1-T5-sec-2) | `bash tests/fsm_test.sh` summary |
| S2-T2 | Shared secret patterns | S2 | AC-7, AC-10.7 | scripts/secret-patterns.txt, scripts/fsm/fsm.py, install.sh, install.ps1, tests/fsm_test.sh, tests/install_test.sh, tests/install.tests.ps1, tests/harness_guard_test.sh (add the file to `PER_TASK`), docs/harness-changes.md | 220 | the same seeded strings get the same verdict from Python, `grep -E` and .NET for every pattern; the engine refuses every note it refused before (a superset); a missing or unreadable file means refuse (engine) or do not commit (installers) (S1-T2-code-6, S1-T2-sec-3) | `bash tests/fsm_test.sh`, `bash tests/install_test.sh`, pwsh suite in CI |
| S2-T3 | Table guard test | S2 | AC-10.5 | tests/harness_guard_test.sh, tests/fixtures/gate-tests.txt (owner confirms the line), docs/harness-changes.md | 180 | for seeded tables: dropping any owner-only event or adding a non-owner role to one fails unless a reasoned row covers it; adding an owner-only event or tightening roles passes; a table change with no row for its task fails (STRIDE row 59) | `bash tests/harness_guard_test.sh` summary |
| S2-T4 | Real HEAD checks behind a Repo port | S2 | AC-1, AC-10.4 | scripts/fsm/fsm.py, docs/machines/task.json (adds guards, needs a T3 row), tests/fsm_test.sh, docs/harness-changes.md | 250 | a head that is not HEAD is always refused, and nothing is written; `both_pass` with any changed path outside `HEAD_CHECK_ALLOWED` is refused; if git fails, the move is refused (S1-T2-sec-9) | `bash tests/fsm_test.sh` in temp git repos |
| S2-T5 | Plan-approval machine | S2 | AC-10.1, AC-6 | docs/machines/plan-approval.json, scripts/fsm/fsm.py (guards `plan_hash_is_40_hex`, `plan_hash_differs`, attr `plan_hash`, read-only `show <machine> <id>`), tests/fsm_test.sh, docs/harness-changes.md | 250 | seeded random event walks never leave the table's states; `approved` is reached only by the owner role with a quote and a hash; `plan_changed` with an equal hash changes nothing; `show` is read-only and prints only allowlisted attrs | `bash tests/fsm_test.sh`; `fsm.sh lint docs/machines/plan-approval.json` output |
| S2-T6 | Slice machine and slice rows in the view | S2 | AC-10.2, AC-5 | docs/machines/slice.json, scripts/fsm/fsm.py (event count helper, round guards, slice rows rendered in history order across machines, only for judged-fail and accepted), tests/fsm_test.sh, docs/harness-changes.md | 300 | random walks stay legal; round 5 is never reachable and round 4 needs an owner quote; the generated file for seeded task and slice histories passes `progress-check.sh` (the hook is the oracle); generating twice gives identical bytes | `bash tests/fsm_test.sh` |
| S2-T7 | Hook rule as the one source | S2 | AC-5, AC-8 | scripts/fsm/fsm.py (`check_with_hook`: runs `.claude/hooks/progress-check.sh` with an argv list in a 0700 temp project; a missing hook means refuse), tests/fsm_test.sh | 150 | import and `progress --out` refuse exactly the rows the hook blocks, for seeded rows (S1-T5-sec-3); the temp dir is always removed; no shell string is built | `bash tests/fsm_test.sh` |
| S2-T8 | Views follow every write; slice import; `check` command | S2 | AC-10.6, AC-4, AC-8 | scripts/fsm/fsm.py (import slice rows in file order; replay accepts imported slice rows; `add`/`transition` rewrite the export and `progress.md`; `fsm.sh check` = verify plus `progress.md` equal to the view), tests/fsm_test.sh (also imports a copy of the real `progress.md` into a temp database) | 280 | import then generate keeps every row's id, state, turn and the relative order of slice and fix rows; after any write, `check` passes; a hand edit to `progress.md` or the export fails `check` | `bash tests/fsm_test.sh`, including the real-file import line |
| S2-T9 | Stop hooks on the engine, fail closed | S2 | AC-10.3 | template/.claude/hooks/fsm-mode.sh (new), template/.claude/hooks/progress-check.sh, template/.claude/hooks/review-check.sh, tests/hooks_test.sh, docs/harness-changes.md | 280 | with neither signal file, every existing hook check gives the same result; with either one, each failure case (no python3, no `fsm.sh`, missing or corrupt database, failed verify, view drift) blocks, never passes; review-check lists exactly the engine's `built` items | `bash tests/hooks_test.sh` summary |
| S2-T10 | Plan gate on the engine, fail closed | S2 | AC-10.3, AC-10.1 | template/.claude/hooks/plan-gate.sh, tests/hooks_test.sh, docs/harness-changes.md | 200 | in engine mode, code edits are allowed only when the marker hash, the engine's approved hash and the current plan hash all agree; any engine failure allows `docs/plan/` only; without engine mode, every existing gate check gives the same result; time per call is printed in the proof | `bash tests/hooks_test.sh` summary with timing |
| S2-T11 | Skills move rows through the engine | S2 | AC-10.3, AC-10.6 | template/.claude/skills/build-slice/SKILL.md, template/.claude/skills/plan-approval/SKILL.md, template/.claude/skills/bugfix/SKILL.md (marker removal fires `withdraw`), tests/template_test.sh, docs/harness-changes.md | 150 | n/a: prose only, no pure logic. The existing gate wording checks in `tests/template_test.sh` stay green, and a new check covers the engine-mode sentences | `bash tests/template_test.sh` summary |
| S2-T12 | Cut-over of the factory's own record | S2 | AC-10.6, AC-10.3 | template/.github/scripts/lock-files.txt (adds `fsm-history.jsonl`; the owner confirms the line when the task runs), install.ps1 (the `$lockRe` list gains `fsm-history\.jsonl`, so the Windows installer reads the same names as lock-files.txt; tests/ci_test.sh checks it), template/.claude/skills/build-slice/SKILL.md and, owner-applied, the root .claude/skills/build-slice/SKILL.md (one sentence telling the build loop to read build-slice/engine-mode.md in engine mode; both copies stay identical and the 60-line cap holds), docs/harness-changes.md (reasoned row for lock-files.txt), docs/plan/fsm-history.jsonl (generated), docs/plan/progress.md (generated), docs/plan/security.md (rows 52, 57, 59, 60, 61 and the five S2 rows), docs/plan/deferred.md | 10 hand-written lines plus generated data; the export is left out of the commit count and the regenerated `progress.md` counts | n/a: runs the commands built in T1 to T8, no new logic. `fsm.sh check` and `verify --base main` pass | `fsm.sh verify` and `fsm.sh state task` output, plus `bash tests/run-all.sh` for the slice |
| S2-T13 | The fsm suite in its own CI job | S2 | AC-8 | tests/run-all.sh (skips `fsm` when `ARMATURE_SKIP_FSM=1`), .github/workflows/test.yml (new job running `bash tests/fsm_test.sh`; the owner applies the edit), tests/ci_test.sh, docs/harness-changes.md | 60 | n/a: workflow wiring, no pure logic. With the variable set, `run-all.sh` runs every other suite and not `fsm`; without it, nothing changes; the new job's timeout is at most 20 minutes | `bash tests/run-all.sh` with and without the variable; `bash tests/ci_test.sh` summary |
| S2-T14 | `closed:` and `cause:` as engine fields | S2 | AC-10.6, AC-5 | scripts/fsm/fsm.py (the done row's `closed:` list and `cause:` token are stored as their own attributes, checked against the id and token patterns the progress hook uses, and printed unescaped and last in the cell before any owner quote), tests/fsm_test.sh, docs/harness-changes.md | 150 | import then generate keeps `closed:` and `cause:` exactly as written and in the order the hook requires; a seeded set of done rows with `closed:` lists passes `progress-check.sh` and `finding-stats.sh` after generation; a malformed list is refused when written; the colon escaping of ordinary notes does not change | `bash tests/fsm_test.sh` |
| S2-T15 | Guard the engine's own scripts | S2 | AC-10.6, AC-5 | template/.claude/hooks/plan-gate.sh (in engine mode, Edit, Write, MultiEdit and NotebookEdit of anything under scripts/fsm/ are denied unless the approved plan.md has the whole line `Engine edits: allowed`; the same path checks as for other protected names, so case, links and hard links do not get round it), tests/hooks_test.sh, docs/harness-changes.md, docs/plan/security.md (rows 61, 63: residual now Bash writes only) | 80 | without engine mode nothing changes; in engine mode an edit under scripts/fsm/ is denied without the line, allowed with it in an approved plan, denied when the line is added after approval (stale hash) or only quoted inside another line; case variants, symlinks and hard links are denied | `bash tests/hooks_test.sh` |
| S2-T16 | Close the fail-open gaps | S2 | AC-10.6, AC-5 | scripts/secret-patterns.txt readers (a CRLF pattern file must still match), template/.claude/hooks/fsm-mode.sh (a time limit without `timeout`; unset FSM_DB for hook calls), template/.claude/hooks/progress-check.sh and review-check.sh (block when fsm-mode.sh loads without its functions), template/.claude/hooks/plan-gate.sh (deny when `find` is missing; a symlinked file in scripts/fsm/ does not let its target be edited; a symlink inside .claude/ does not let its target be edited either), tests/hooks_test.sh, tests/install_test.sh, docs/harness-changes.md, docs/plan/security.md | 150 | each gap has a failing test first: CRLF patterns still match; with no `timeout` a hanging engine is stopped and Stop blocks; a hollow fsm-mode.sh blocks; FSM_DB set in the session is ignored; no `find` denies; the symlink target is denied | `bash tests/hooks_test.sh` and `bash tests/install_test.sh` |
| S2-T17 | Take in another branch's progress rows | S2 | AC-10.3, AC-10.6 | scripts/fsm/fsm.py (`import-progress --add-missing <file>`), tests/fsm_test.sh, template engine-mode.md, docs/harness-changes.md, docs/plan/security.md | 150 | adds only the items the record lacks, appended to the hash chain as imported rows; refuses the whole file if an item held by both differs, if the file fails the progress check, or if the current record does not verify; `check` passes afterwards; property: adding twice changes nothing and earlier history rows are unchanged | `bash tests/fsm_test.sh` |

Order: T1 and T2 are independent. T3 comes before any table change (T4, T5, T6). T7 comes before T8. T9 and T10 need T8's `check`. T11 follows T9 and T10. T13 is independent and can run any time after T5. T14 comes before T11's skills are used on the live record and before T12. T12 is last. After T12 is merged, the owner runs `install.sh --upgrade .`, so the root hooks and skills switch to the engine. Until then, the main session must not hand-edit `progress.md`.

Slice-end VERIFY for S2 (owned by S2-T12): `bash tests/run-all.sh` passes, and `fsm.sh check` prints ok on the factory repo.

## Deferred acceptance criteria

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
- [x] STRIDE table filled in for each trust boundary: `security.md`: six S1 state machine rows (rows 52, 58 and 61 still open, 57 and 60 mitigated, 59 mitigated in S2-T3, 62 accepted), five S2 rows (open or mitigated as the tasks land) and four parallel items rows (all open, planned), each settled with the owner on 20/12/2026
- [x] SBOM kept, and trusted libraries only: no new dependency; standard-library Python only (`security.md`)
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: S1 approved by the owner ("Approved", 20/12/2026); S2 approved by the owner ("Approve the plan with S2", 20/12/2026); parallel items P1 approved by the owner ("Approve", 20/12/2026); the combined plan approved by the owner ("Approve the combined plan", 20/12/2026); S2-T13 added and the plan approved by the owner ("Approve the plan with S2-T13", 20/12/2026); S2-T14 added and the plan approved by the owner ("Approve the plan with S2-T14", 21/12/2026); the S2-T12 pointer sentence added and the plan approved by the owner ("Approve the plan with the S2-T12 pointer", 21/12/2026); install.ps1 added to the S2-T12 row and the plan approved by the owner ("Approve the plan with install.ps1", 21/12/2026); S2-T15 added and the plan approved by the owner ("Approve the plan with S2-T15", 21/12/2026); S2-T16 added and the plan approved by the owner ("Approve the plan with S2-T16", 22/12/2026); the .claude/ symlink gap added to S2-T16 and the plan approved by the owner ("Fix all, add SR-1 (Recommended)", 22/12/2026); S2-T17 added and the plan approved by the owner ("Approve the plan with S2-T17", 22/12/2026)
