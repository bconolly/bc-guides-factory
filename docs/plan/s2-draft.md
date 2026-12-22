# S2 draft: approval and slice machines, hooks on the engine

Draft only. `plan.md` is approved (hash in `docs/plan/APPROVED:2`) and stays untouched until the owner approves S2. Then these rows move into `plan.md`, the AC-10 split below moves into `ux.md`, the STRIDE rows move into `security.md`, and the owner approves again.

Status 20/12/2026: the owner answered Q1 to Q4 (see Open questions). The tasks, AC-10.1 to AC-10.7, the STRIDE rows and the `How to run it` block are now folded into `plan.md`, `ux.md`, `security.md` and `architecture.md`, waiting for the owner's re-approval. This file stays as the record of the reasoning.

## Facts this draft rests on

- S2 scope: AC-10 (`docs/plan/ux.md:41`): the plan-approval and slice machines, and `.claude/` hooks that call the engine and fail closed.
- Machines named in `docs/plan/architecture.md:13-14`: `plan-approval` (draft, approved, stale) and `slice` (building, judged-pass, judged-fail). The slice states the build loop uses today are `judged-fail` and `accepted` (with open criteria, walking skeleton, or plain) (`.claude/skills/build-slice/SKILL.md:21-22`).
- `progress.md` is still written by hand. No `docs/plan/fsm-history.jsonl` is committed yet, so S1 built the import but it was never run on the real file. `import-progress` leaves slice rows out (`scripts/fsm/fsm.py:849-860`), and replay refuses imported rows for any machine but `task` (`fsm.py:456-457`).
- The hooks read `progress.md` with awk only: `.claude/hooks/progress-check.sh:32-110` and `.claude/hooks/review-check.sh:13-15`. `plan-gate.sh:98-114` checks the marker and the plan blob hash. The template copies under `template/.claude/hooks/` match them line for line where they touch these files (grep of both trees).
- Projects that Armature installs get the template hooks but not `scripts/fsm/` (there is no `template/scripts/`). So the engine call has to be conditional, and the template behaviour without the engine must stay as it is.
- Root `.claude/` is updated only by the owner, with `install.sh --upgrade .` (`security.md:56`). The developer edits `template/.claude/`, which is a harness path: each change needs a reasoned row in `docs/harness-changes.md` (`tests/harness_guard_test.sh:9`).
- Hook checks named in `tests/fixtures/gate-tests.txt:3-24` must keep their names and behaviour, or carry a reasoned `changed` row.
- Every commit counts lines in `docs/plan/` too. Only lock files and the vendored audit skill are left out (`template/.github/scripts/check-commit-size.sh:18-24`).
- Open deferred rows planned in S2: S1-T1-sec-4 (`deferred.md:209`), S1-T2-code-6 (`:210`), S1-T2-sec-3 (`:211`), S1-T2-sec-9 (`:214`), S1-T5-code-7 (`:221`), S1-T5-sec-2 (`:222`), S1-T5-sec-3 (`:223`). STRIDE row 59 (table guard test, `security.md:59`) and row 61 (hooks fail closed, `security.md:61`) are planned for S2 too.
- In code that exists today, the secret patterns live in three places: `install.sh:821`, `install.ps1:986` and `TOKEN_SHAPES` at `fsm.py:77-79`. `security.md:64` records that an earlier shared `secret-re.txt` was dropped and that the installers "keep their existing inline secret pattern unchanged". The owner's S2 choice (one source for the secret patterns) replaces that note, so Q3 asks whether the installers are in scope. Answered: all three readers (Q3).

## Prerequisite for starting S2 (owner action at re-approval)

`build-slice` step 1 stops any slice after the first unless the "How to run it" block in `architecture.md` is exactly `n/a`, or an `accepted walking skeleton` row exists (`.claude/skills/build-slice/SKILL.md:25`). `architecture.md` has no such block, and `progress.md` has no such row. The engine is a command-line library with no app, and this repo has used n/a before (`docs/plan/archive/architecture-unhobbling.md:321`). So the S2 plan update should add `## How to run it` with `n/a` to `architecture.md`. Proof for each task lands in the output of `bash tests/run-all.sh`.

## Acceptance criteria for S2 (AC-10, split so the judge can score them)

- AC-10.1: `docs/machines/plan-approval.json` has the states `draft`, `approved` and `stale`. `approve` (from draft or stale) and `withdraw` are owner-only, and need an owner quote and a 40-hex `plan_hash`. `plan_changed` (approved to stale) is refused while the hash is unchanged. Lint passes, and illegal moves change nothing.
- AC-10.2: `docs/machines/slice.json` has the states `building`, `judged-pass`, `judged-fail` and `accepted`. The judge records pass or fail. Acceptance is owner-only and needs a quote. Fix rounds are capped at 4, and round 4 needs an owner quote. Generated slice rows pass `progress-check.sh`.
- AC-10.3: in a project that has `docs/machines/task.json` or `docs/plan/fsm-history.jsonl`, `review-check.sh`, `progress-check.sh` and `plan-gate.sh` read state through `fsm.sh`. In these cases the Stop hooks block, and plan-gate denies every edit outside `docs/plan/`, each with a clear message: python3 or `fsm.sh` is missing, the database is missing or corrupt, `verify` fails, or `progress.md` differs from the generated view. In a project with neither file, every existing hook check passes unchanged.
- AC-10.4: a reviewer head and the `reviewers_done` head must equal `git rev-parse HEAD`. `both_pass` is refused when any file outside the allowed list changed between the head and HEAD.
- AC-10.5: the harness guard fails when an owner-only transition is removed from a table, or opened to another role, compared with the table's first committed version, unless a reasoned row covers it. Each task that changes a file in `docs/machines/` needs its own row.
- AC-10.6: every `add` and `transition` rewrites the export and `progress.md` after its commit. The real `progress.md` (task and slice rows, in file order) is imported, `verify` passes, and the export is committed.
- AC-10.7: the secret patterns live in one data file that the engine, `install.sh` and `install.ps1` all read (Q3). If the file is missing or unreadable, each reader fails closed.

## One home for each rule (named in the first task that needs it)

| Knowledge | Home | First task |
|---|---|---|
| Secret-shaped patterns shared by the engine and the installers | `scripts/secret-patterns.txt` (patterns that read the same in POSIX ERE, Python `re` and .NET). The engine's extra shapes stay in `fsm.py` as additions | S2-T2 |
| Owner-only baseline comparison of the tables | `tests/harness_guard_test.sh` (existing guard, existing `PER_TASK` walk) | S2-T3 |
| Git access (HEAD, changed paths) | One `Repo` port in `fsm.py` with a git adapter over the existing `_git` (`fsm.py:592`). Guards call only the port | S2-T4 |
| Paths allowed to change after the review head | `HEAD_CHECK_ALLOWED` in `fsm.py`. The skill names the engine instead of keeping a second list (`build-slice/SKILL.md:37` today) | S2-T4 |
| Counting an item's events (task turn, slice fix round) | One helper in `fsm.py`, which replaces the inline count at `fsm.py:403-405` | S2-T6 |
| Done-row and turn-4 rules for a progress row | `progress-check.sh` awk only. The engine runs the live hook on the rendered text, and `_check_hook_rules` (`fsm.py:840-845`) is deleted | S2-T7 |
| Engine-mode test and the fail-closed engine call for hooks | `template/.claude/hooks/fsm-mode.sh`, sourced by the three hooks | S2-T9 |
| Plan blob hash | Computed in `plan-gate.sh:105-110` (hook) and by `git hash-object` in the plan-approval skill (as today). The engine only stores and returns it | S2-T5 |

## Design decisions in this draft (architect, inside AC-10)

- Hooks only read. No hook fires a transition. `stale` is entered by `plan_changed`, which the plan-approval or build-slice step fires when it sees a hash mismatch, as step 1 already checks (`build-slice/SKILL.md:25`). Meanwhile plan-gate treats "approved, hash differs" as stale, as it does today (`plan-gate.sh:112-113`).
- In engine mode the marker stays, and plan-gate requires the marker hash and the engine's approved hash to agree. Template projects keep using the marker alone.
- If the engine fails in plan-gate, plan-gate acts as if the plan were not approved: only `docs/plan/` can be edited. So code edits are closed, and the fix (`fsm.sh rebuild`) is a Bash command the owner sees.
- `add` and `transition` write the export and `progress.md` after the database commit. A crash between the two shows up as a `verify` or view mismatch, and the fix is `fsm.sh export` and `fsm.sh progress --out`.

## Slices and tasks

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
| S2-T12 | Cut-over of the factory's own record | S2 | AC-10.6, AC-10.3 | template/.github/scripts/lock-files.txt (adds `fsm-history.jsonl`; the owner confirms the line when the task runs), docs/harness-changes.md (reasoned row for lock-files.txt), docs/plan/fsm-history.jsonl (generated), docs/plan/progress.md (generated), docs/plan/security.md (rows 52, 57, 59, 60, 61 and the new rows below), docs/plan/deferred.md | 10 hand-written lines plus generated data; the export is left out of the commit count (Q4) and the regenerated `progress.md` counts | n/a: runs the commands built in T1 to T8, no new logic. `fsm.sh check` and `verify --base main` pass | `fsm.sh verify` and `fsm.sh state task` output, plus `bash tests/run-all.sh` for the slice |

Order: T1 and T2 are independent. T3 comes before any table change (T4, T5, T6). T7 comes before T8. T9 and T10 need T8's `check`. T11 follows T9 and T10. T12 is last, and it picks up the S2 rows themselves. After T12 is merged, the owner runs `install.sh --upgrade .`, so the root hooks and skills switch to the engine. Until then, the main session must not hand-edit `progress.md` (the old hooks would not see drift).

Slice-end VERIFY (owned by S2-T12): `bash tests/run-all.sh` passes, and `fsm.sh check` prints ok on the factory repo.

## Protected paths and owner actions

- Root `.claude/` (hooks, skills, settings): no S2 task edits it. The developer edits `template/.claude/`. The owner copies it to the root with `install.sh --upgrade .` after the merge (`security.md:56`).
- `template/.claude/` and `tests/harness_guard_test.sh`: harness paths. Each task that changes them needs a reasoned row in `docs/harness-changes.md`, and the security reviewer reviews each one.
- `tests/fixtures/gate-tests.txt`: the owner confirms new gate lines (`gate-tests.txt:2`): S2-T3, and any new hook gate check in T9 or T10.
- `.github/`: no S2 task edits it. The CI `rebuild` then `verify --base` step stays in S3 (`security.md:58`).
- `docs/machines/*.json`: agents may edit them after approval (`intent.md:18`). From S2-T3 on, each change needs a reasoned row.

## Proposed STRIDE rows (append to `security.md` on approval)

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| State machines: engine-mode signal to the hooks (`docs/machines/task.json`, `docs/plan/fsm-history.jsonl`) | Tampering, Elevation of privilege | Either file switches the engine checks on. With engine mode on, a missing engine is a block or deny, never a skip. The export is committed, so deleting it shows in the diff. Residual: a Bash command that removes both files turns the engine checks off (same class as row 52) | S2-T9, S2-T10: one signal present with the engine missing blocks | open (planned in S2) |
| State machines: engine to git (`Repo` port) | Spoofing, Tampering | Argv lists only, no shell. Refs are full-matched as 40 hex before use. A git failure refuses the move | S2-T4: a fake HEAD, a git failure and an out-of-list change are all refused | open (planned in S2) |
| State machines: engine to the live progress hook (`check_with_hook`) | Tampering, Elevation of privilege | Fixed path under the repository root, argv list, 0700 temp project dir, a missing hook means refuse. The hook is a protected path (plan-gate denies Edit) | S2-T7 | open (planned in S2) |
| State machines: owner approval recorded in the engine (`plan-approval`) | Spoofing, Repudiation | `approve` and `withdraw` are owner-only and need the owner's quote and the plan hash. History keeps who, when, hash and quote. In engine mode plan-gate requires the marker and the engine to agree. The owner's typed yes stays the real guard (role is declared) | S2-T5, S2-T10 | open (planned in S2) |
| State machines: shared secret pattern file to the engine and the installers | Tampering, Information disclosure | One file in `PER_TASK` (reasoned row per change). A missing or unreadable file fails closed in every reader. A weakened file weakens all readers at once, so reviewers check each row | S2-T2 | open (planned in S2) |

Existing rows S2 should close: 52 (any edit to `progress.md`, Bash included, now fails `fsm.sh check` at Stop; residual moves to row 58), 57 (residual S1-T2-sec-9 closed by S2-T4), 59 (S2-T3), 60 (residual third copy closed by S2-T2) and 61 (S2-T9, S2-T10).

## Cost

- Services and licences: none. Python's standard library, git, bash and jq are already in use (`security.md:77`). No new dependency.
- Agent tokens and time to build S2: unknown. There is no source yet. The slice record will log it.

## Open questions

- Q1 Engine-mode signal: switch the engine checks on when `docs/machines/task.json` or `docs/plan/fsm-history.jsonl` exists (recommended; template projects without them are unchanged), or only in this factory repo, through a fixed path check?
- Q2 Skills in S2: let S2-T11 change the template `build-slice`, `plan-approval` and `bugfix` skills so that rows move only through `fsm.sh` (recommended: without it, the new Stop hooks block every hand edit to `progress.md`), or leave the skills for a later slice and keep the drift check off?
- Q3 Secret pattern scope: read the shared file from the engine and both installers (recommended; this replaces the note at `security.md:64` that the installers keep their own inline pattern), or from the engine only?
- Q4 Cut-over size: the first export (85 rows, more with long notes split) and the regenerated `progress.md` will likely pass 400 changed lines in one commit. Either add `fsm-history.jsonl` to `template/.github/scripts/lock-files.txt` as a generated file, so it is left out of the count (a `PER_TASK` path with a reasoned row), or accept one oversized data commit for S2-T12.

Owner answers, 20/12/2026:

- Q1: "When the tables exist (Recommended)". Engine checks switch on when `docs/machines/task.json` or `docs/plan/fsm-history.jsonl` exists. Applied in AC-10.3, S2-T9 and S2-T10.
- Q2: "Yes (Recommended)". S2-T11 changes the template `build-slice`, `plan-approval` and `bugfix` skills so rows move only through `fsm.sh`.
- Q3: "Yes, all three (Recommended)". The engine, `install.sh` and `install.ps1` read one shared secret-pattern file. Applied in AC-10.7 and S2-T2. This replaces the installer clause of the note at `security.md:64`.
- Q4: "Add to lock-files.txt (Recommended)". S2-T12 adds `fsm-history.jsonl` to `template/.github/scripts/lock-files.txt` as a generated file, with a reasoned row in `docs/harness-changes.md`. The owner confirms that line when the task runs. The root `.github/scripts/check-commit-size.sh` runs the template script, so the factory's own CI uses the same list. Side effect: installed projects also leave any `fsm-history.jsonl` out of the count. The export stays in the diff, and `verify` replays it.
