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

### Long runs (S10 to S14) acceptance criteria

Full text and mockup note: `docs/plan/ux.md`. Ids run AC-22 to AC-31.

- AC-22: One check script, `.github/scripts/check.sh` (location chosen by the owner, D-1, 20/12/2026), runs in CI on every pull request. A pull request that deletes, shortens or skips a test, or changes a protected file, fails it. A pull request that changes only unprotected docs passes. The docs name the one CI job the owner requires in the branch rules.
- AC-23: A `CODEOWNERS` file lists every file that decides what passes (hooks, settings, agents, skills, workflows, the check script, the approval marker and the tests). Because the owner works alone, no review is required by it. The steps for the branch rules the owner sets in GitHub are written down.
- AC-24: The template's settings hold deny rules for commands that cannot be undone: throwing away uncommitted work, merging, publishing, deploying and deleting data. The unattended settings and the template settings draw on one list, and a test fails if the two drift apart.
- AC-25: A short `REVIEW.md` is installed. It says what failure means here, asks for a file and line as evidence, skips what CI already checks, and caps nits at five. It is listed in `CODEOWNERS`.
- AC-26: A Stop hook runs only in a cloud session and calls the same check script as CI. In a fresh clone it exits 0 when the checks pass and 2 with a test broken on purpose, and the output is shown. After repeated failures it stops sending Claude back and says the check is still failing; it never reports success. The two existing Stop hooks keep working.
- AC-27: `CLAUDE.md` is slimmed. It keeps what Claude cannot see from the code, and each kept rule says why. No rule is lost unless a deny rule, a hook or a CI check already enforces it. The slice record lists each rule that was removed or moved and where it is now enforced.
- AC-28: Armature stays a thin layer. Each addition names the Claude Code feature it uses and none rebuilds a native feature. Any exception is recorded with its reason.
- AC-29: Approvals and security still hold. Code cannot be written before the owner approves the plan, and only the owner's own message or card click accepts a finding, a drop or a slice. The existing gate tests pass, no test is deleted, skipped or weakened, and the deny rules and the sandbox are unchanged or stricter.
- AC-30: The changes reach installers on `install.sh --upgrade` and `install.ps1 -Upgrade`, this repo runs the same harness after its own upgrade, and `bash tests/run-all.sh` passes.
- AC-31: Relayed owner answers through a Projects coordinator are not built. The open question is recorded in `docs/plan/deferred.md`, and the rule that only the owner's own message in the session counts stays unchanged.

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

### Long runs (S10 to S14) tasks

Slices: S10 Shared PR check in CI, S11 Irreversible-command denies, S12 Review guide and code owners, S13 Cloud Stop hook, S14 Slim CLAUDE.md and upgrade reach. Rows already `done` in `progress.md` stay here so every AC has an owner. No app, so the walking skeleton does not apply.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S10-T1 | Native-feature spike | S10 Shared PR check in CI | AC-28 | `docs/spikes/s10-native-features.md`: each fact gets a doc URL and a quote, or "unknown". Covers `CLAUDE_CODE_REMOTE`; Stop hook exit 2, stderr, `systemMessage` and `stop_hook_active`; how deny rules merge between `--settings` and project settings; Bash deny prefix matching and compound commands; whether Claude Code's GitHub review reads `REVIEW.md`; whether agent and skill descriptions load natively; GitHub `pull_request_target` behaviour; branch-protection availability by plan; admin bypass. An unknown that blocks a later task goes to the owner before that task | 80 | n/a: research note, no logic |
| S10-T2 | Check patterns home | S10 Shared PR check in CI | AC-22, AC-29 | Add `template/.github/scripts/check-patterns.sh` with `TEST_PATH_RE`, `PROTECTED` and the skip, marker and assert patterns, moved without change. Add `.github/scripts/`, `.github/CODEOWNERS` and `REVIEW.md` to `PROTECTED`, which is stricter (AC-29). `git-safe.sh` and the autonomous `check.sh` source the file. Update the arm B `_lib` copy list in `capabilities/benchmark` if it copies git-safe.sh | 120 | `PROTECTED` matches every listed path at the root and nested. It never matches `docs/**/*.md` other than `docs/plan/APPROVED` and `plan.md`. `TEST_PATH_RE` gives the same result as before for 500 generated paths |
| S10-T3 | PR check script | S10 Shared PR check in CI | AC-22, AC-29 | `template/.github/scripts/check.sh`: the three check functions move out of `capabilities/autonomous/check.sh`, which sources them and keeps its own three. The CLI follows the contract above. New `tests/pr_check_test.sh` with fixture repos covers: deleted test, shortened test, added skip marker, changed protected file and changed `check.sh` all fail; a docs-only change passes; usage errors exit 2. `tests/autonomous_check_test.sh` is unchanged and still passes | 300 | Never panics: any argument list exits 0, 1 or 2. Generated docs-only diffs always pass. Any generated diff that touches a protected path always fails. Output lines are plain characters only |
| S10-T4 | CI job and upgrade reach | S10 Shared PR check in CI | AC-22, AC-30 | `template/.github/workflows/check.yml` with job `check`, trigger `pull_request_target` (D-2), `permissions: contents: read`, pinned checkout SHA, `persist-credentials: false` and `fetch-depth: 0`. The checkout step takes the base commit only, with no `ref:` naming the PR. The PR head commit arrives as git objects through `git fetch --no-tags origin <head sha>` (an anonymous fetch is enough in a public repo; a private repo needs a read token in the fetch step only). It is never checked out into a working tree. The base copy of `check.sh` reads it with `--head <head sha>`. Nothing from the PR is checked out, sourced, installed or run. Add `.github/workflows/check.yml` to the replace set in `install.sh` and `install.ps1`. `ci_test.sh` checks the trigger, permissions, pin, credentials and job id. It also checks that no checkout step has a `ref:`, that no `run:` line names a path outside the base checkout, and that `secrets.` appears nowhere. A paired install check (bash and pwsh) covers "upgrade replaces an unedited check.yml and keeps an edited one" | 250 | The replace-set decision for any path is the same in both installers (parity property over the template file list) |
| S10-T5 | Guard, gate list and merge-gate docs | S10 Shared PR check in CI | AC-22, AC-29 | Add `check-patterns.sh`, `check.sh` and `check.yml` to `HARNESS_PATHS`/`PER_TASK`. Add the `pr_check_test.sh` AC-22 checks to `gate-tests.txt`. Add rows to `docs/harness-changes.md`. Add a "Merge gate" section to `template/docs/security-checks.md`: name the required job `check`, give the GitHub UI steps for the branch rule, explain owner bypass for protected changes (D-3), and note that the first pull request that adds `check.yml` does not run it. A `ci_test` check keeps the docs job name equal to the job id | 150 | n/a: config and docs. The equality check is an example test |
| S11-T1 | Deny list and drift test | S11 Irreversible-command denies | AC-24, AC-29 | Add `Bash(...)` denies to `template/.claude/settings.json`. Throwing away work: `git reset --hard`, `git checkout --`, `git restore`, `git clean -f`, `git stash drop`, `git stash clear`, `git branch -D`. Merging: `git merge`, `gh pr merge`. History rewrite: `git push --force`, `-f`, `--force-with-lease`, `--mirror`, `--delete` (plain push stays allowed per D-6). Publishing: `npm publish`, `cargo publish`, `gh release create`. Deploying: `wrangler deploy`, `wrangler publish`. Deleting data: `wrangler d1 delete`, `wrangler kv namespace delete`, `wrangler r2 bucket delete`, `gh repo delete`. The exact spellings are checked against the S10-T1 notes. Add each missing entry to `settings.unattended.json`. New check: every template `Bash(` deny is in the unattended deny list, and harness_guard still sees no shrink. `template/docs/bash-sandbox.md` says the rules are prefix matches and the sandbox is the real fence. Add rows and a gate line | 150 | Unattended deny is a superset of template `Bash(` deny, checked on the real files and on generated lists. The deny lists only grow from the Baseline |
| S12-T1 | Review guide | S12 Review guide and code owners | AC-25, AC-28 | `template/REVIEW.md`, 25 lines or fewer. It says what failure means here, asks for a file and line as evidence, skips what CI already checks (names the jobs), and caps nits at five. `code-reviewer.md` gets one line telling it to apply `REVIEW.md` and drops any line that repeats it. `template_test` checks the four elements and the length. Add rows | 80 | n/a: prose. Example checks only |
| S12-T2 | Code owners | S12 Review guide and code owners | AC-23, AC-25 | `template/.github/CODEOWNERS`, copy-if-missing, with a placeholder handle (`@your-github-handle`). The Merge gate steps tell the owner to replace it. This repo's own `.github/CODEOWNERS` is written in this task with `@bconolly` (D-7). The upgrade never overwrites it, because the file is copy-if-missing. It lists hooks, settings, agents, skills, workflows, `.github/scripts/`, `docs/plan/APPROVED`, the test folders, `REVIEW.md` and `CLAUDE.md`. Its header links to the Merge gate section and says no review is required. Drift test: every protected-path class and every test-path class has a CODEOWNERS line. Add rows | 120 | Every path that `PROTECTED` matches in the template file list is covered by some CODEOWNERS pattern (checked over the real file list) |
| S13-T1 | Retry counter | S13 Cloud Stop hook | AC-26 | `next_tries` in `template/.claude/hooks/cloud-check.sh` (main guard so tests can source it). Counter store with a private folder, refusal of links, and atomic writes. `tests/cloud_check_test.sh` part 1 | 150 | A pass always resets to 0 with `pass`. A fail raises the count by 1. The verdict is `retry` while count is 3 or less, then `gave-up`. A fail never yields `pass`. Any input, including garbage, ends in a legal state. A linked counter folder is refused |
| S13-T2 | Hook and wiring | S13 Cloud Stop hook | AC-26, AC-29 | The rest of `cloud-check.sh`: `CLAUDE_CODE_REMOTE` gate, base from `git merge-base HEAD origin/HEAD` (falling back to `origin/main` then `origin/master`), a call to `.github/scripts/check.sh`, and the exit codes and messages from the contract. Add a third `Stop` entry to `template/.claude/settings.json`. `template_test` checks that all three Stop hooks are wired. Add the hook to gate-tests and harness rows | 180 | Never prints a success message. Exit code is always 0 or 2. Stderr has plain characters only, at most 200 per line |
| S13-T3 | Fresh-clone proof | S13 Cloud Stop hook | AC-26 | `tests/cloud_check_test.sh` part 2: `git clone` a fixture repo into a temp folder. Without the variable: exit 0 and no output. With it: exit 0 on a clean clone; exit 2 after a commit that weakens a test (per D-4), with the FAIL line shown; after the cap, exit 0 with "still failing". The existing `review-check.sh` and `progress-check.sh` hook tests still pass. The test prints the transcript, which is the proof | 200 | Same as S13-T1, run end to end through the clone |
| S14-T1 | Upgrade spike | S14 Slim CLAUDE.md and upgrade reach | AC-27, AC-30 | `docs/spikes/s14-claude-md-upgrade.md`: run `install.sh --upgrade` and `install.ps1 -Upgrade` on a temp project whose base has a line the new template drops, and record exactly what each prints. If neither prints a note, stop and ask the owner before S14-T4 (D-5) | 40 | n/a: research note |
| S14-T2 | Rule ledger | S14 Slim CLAUDE.md and upgrade reach | AC-27 | `docs/plan/claude-md-rules.md` lists every line of the current `template/CLAUDE.md` as kept (with why), moved (with the deny rule, hook or CI job that enforces it and its test name) or removed because Claude Code already shows it (agent and skill descriptions). The owner reviews the ledger before S14-T3 | 90 | n/a: record |
| S14-T3 | Slimmed CLAUDE.md | S14 Slim CLAUDE.md and upgrade reach | AC-27, AC-29 | Rewrite `template/CLAUDE.md` from the ledger. Each kept rule carries its why. The Project section is unchanged. Retarget `template_test.sh:73,306,742` to where the knowledge now lives (agent and skill files) with the same number of checks, and lower `CLAUDE_MD_LIMIT` to the new size, which is stricter. Add a `template_test` check that every moved rule named in the ledger has its enforcing file present. Add rows | 150 | Every ledger "moved" row names an existing enforcing file and test (checked over the ledger) |
| S14-T4 | Upgrade guidance and deferred note | S14 Slim CLAUDE.md and upgrade reach | AC-27, AC-30, AC-31 | `docs/installer.md` says which old lines the owner deletes by hand after upgrading, including in root `CLAUDE.md`, which Claude may not edit. A paired install check (bash and pwsh) covers "upgrade from the old base keeps owner lines and prints the note". Add an "Open questions (not findings)" section to `docs/plan/deferred.md` recording relayed owner answers through a Projects coordinator as not built and stating that only the owner's own message counts | 150 | The upgrade never removes an owner line (existing merge property, re-run on the slimmed template) |
| S14-T5 | Root upgrade proof | S14 Slim CLAUDE.md and upgrade reach | AC-30 | `tests/root_upgrade_test.sh`: clone this repo's HEAD into a temp folder and run `install.sh --upgrade --no-commit` on it. Assert that `check.yml`, `.github/scripts/check.sh`, `check-patterns.sh`, `CODEOWNERS`, `REVIEW.md`, `cloud-check.sh` and the new deny entries are present, then run `tests/run-all.sh` in the clone. Add to `run-all.sh` and harness rows | 120 | n/a: one end-to-end example |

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
- [ ] Plan approved: pending the owner's re-approval of the combined plan (state machines, parallel items P1 with the widened P1-T3 and P1-T5 rows and reworded AC-21, and long runs S10 to S14) after merging main, 21/12/2026
