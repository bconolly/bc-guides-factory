# Architecture: fix the prompt audit findings (FEAT-prompt-audit)

Status: approved by the owner on 30/12/2026. The base is `f66de524b65cc875483c974b70eddf623fb36fff`, and every line number here is from it.

## How to run it

n/a

## What this item does not have

No app, network call, data store, event, port, dependency or hook change, so there is no timeout, retry, health check or transaction to plan.

## Slices and order

1. PA1 Wording: T1 to T4.
2. PA2 Plugins: T5. Steps for the owner, no repo code.
3. PA3 Split the long skills: T6 and T7, one skill each, then T8, which checks the result. It can be dropped whole, or one task at a time, without touching PA1 and PA2.

Splitting `build-slice` was considered and dropped by the owner on 30/12/2026: it saved about a twentieth of the file and moved approval text.

Review mode:

- PA1 is reviewed per task.
- PA2 is reviewed per task. It has one task and no code.
- PA3 is reviewed per task.

One review per slice is now the normal choice, but not here. T1 to T3, T6 and T7 change `CLAUDE.md` or `.claude/` files, which `review-scope.sh` counts as protected, so it would send the slice back to per task. PA3 also moves approval text.

## How green is judged

- The suite cannot fully pass on this Mac, even unchanged, because some tests need GNU tools (`cp -t`, `grep -P`) or a newer bash (`mapfile`, which bash 3.2 lacks). So take a baseline on `f66de524` first and keep the names of its failing checks.
- On this Mac, a commit is green when its failing set is the same as the baseline's, apart from the red checks in the table below on a first commit. The new checks must pass.
- The full pass is the Linux CI on the pull request.
- The check "every file the template ships under agents and skills, ..." already fails here, though `diff` finds no difference. So it proves nothing on this Mac: `cmp` on each pair of files is the local proof between the two commits.
- Run tests only in a throwaway clone, never in the project folder. `mktemp -d` fails in the sandbox, and the tests then write into the folder they run from.

## How a template task stays green

The template and the root copy are compared byte for byte, so a template change alone turns a check red. Each such task therefore has two commits:

1. The techmarine writes the failing check, changes `template/`, adds the rows in `docs/harness-changes/FEAT-prompt-audit.md` and commits. Only the comparison checks below may be red now.
2. The task's report asks for the root copy under `NEEDS OWNER APPROVAL`. The owner runs the `cp` line for that task, and `cmp` on the same two files prints nothing. That is the second commit.

Both reviewers are called after the second commit, once it is green as above. Do not push between the two.

| Red between the commits (`tests/template_test.sh`) | Tasks |
|---|---|
| 814, "every file the template ships under agents and skills, ... is byte-identical at the root, ..." (on Linux; on this Mac it is red all the time) | T2, T3, T6, T7 |
| 1975, "the files with the five rules are byte-identical in root and template (WR AC-6)" | T6 |

A copy is used instead of a patch file because the two files must be equal anyway. Only `CLAUDE.md` needs a patch.

## PA1 Wording

### T1 Rust rules out of the root CLAUDE.md

The owner applies this with `git apply`. Claude is refused edits to the file.

```diff
--- a/CLAUDE.md
+++ b/CLAUDE.md
@@ -8,8 +8,5 @@
 - Red/green TDD: write a failing test, make it pass, then refactor.
-- Write property tests for pure logic, parsers, serialisation and state transitions, beside the example tests: Rust `proptest`, TypeScript and JavaScript `fast-check`. Details are in the `tdd` skill. Skip with a stated reason when a task has no such logic.
+- Write property tests for pure logic, parsers, serialisation and state transitions, beside the example tests: TypeScript and JavaScript `fast-check`. Details are in the `tdd` skill. Skip with a stated reason when a task has no such logic.
 - Commits of 400 lines or fewer. Methods under 100 lines.
-- Linter on every edit, task tests on every task, all tests when a slice is done. Default Rust stack:
-  `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo nextest run --workspace`.
-- Logic lives in the domain crate. The API layer only validates and maps.
-- Platform, storage and scheduler code sit behind traits (ports and adapters).
+- Linter on every edit, task tests on every task, all tests when a slice is done. The commands are under Project.
 - DRY: keep one source of truth for each piece of knowledge (a rule, a constant, a check, a parsing or guard step). Do not repeat code: search for an existing helper before writing one and call it, and when the same logic is needed a second time, extract it and call it from both places instead of copying it. Code that is only similar in shape, not in meaning, is not a copy. This covers tests, scripts, prompts and docs too.
```

- The patch leaves the "Never" section alone. Checks at 545 and 546 in `tests/template_test.sh` now pin two of its lines in the root file.
- Line 43, `- The commands above override the default Rust commands in "Always".`, must stay. `install.sh` line 87 and `install.ps1` line 230 look for its start to tell that the project is set up. Without it the installer asks its questions again.
- An upgrade does not bring the lines back: they are in the recorded base, and only lines new since the base are added.
- No test is added for the owner's own file. The check, from the project root, prints `ok`:

```bash
! grep -nE 'cargo|proptest|domain crate|ports and adapters' CLAUDE.md && grep -q '^- Test command: bash tests/run-all.sh$' CLAUDE.md && grep -q '^- Lint command: bash scripts/comment-ratchet.sh' CLAUDE.md && grep -q '^- The commands above override the default' CLAUDE.md && git diff --quiet f66de524 -- template/CLAUDE.md && echo ok
```

### T2 Simplify without extra agents

In `simplify/SKILL.md`. The angles, step 6 and the Unproven line do not change.

- Line 12: `2. Check the diff yourself from the four angles below. Use read-only subagents only when a large diff spans unrelated modules: one for each independent part, each given that part of the diff and all four angles, launched in one message.`
- Line 17: `   Record each finding with file, line, a one-line summary and the concrete cost.`
- Line 18: `3. Wait for any subagents, then look for repeats across their parts yourself. Merge findings that point at the same line or mechanism. Check each one against the code yourself.`

Two changes from the first draft. That draft left a diff that is large but in one module without a rule. And a subagent that sees one part cannot see code repeated in another, so step 3 now covers it.

`README.md` line 108 says "four read-only review angles". It becomes "four review angles, read-only subagents only for a large diff". `capabilities/benchmark/audit.sh` reads this skill from a fixed commit, so past measurements do not move.

### T3 Reviewer descriptions

- `commissar`: `Reviews the diff of one task, or of a slice marked for one review, for correctness, design and tests. Read-only. Run after every techmarine task, or once at the end of a slice the approved plan marks for one review, on a different model from the techmarine.`
- `inquisitor`: `Security review of the diff of one task, or of a slice marked for one review, using Cloudflare's security-audit skill in guidance mode, plus the STRIDE table and new dependencies. Read-only. Run after every techmarine task, or once at the end of a slice the approved plan marks for one review.`

One check reads both descriptions with `fm` and looks for the shared words. The bodies do not change.

### T4 Try simplify and re-run the eval list

Run `/simplify` on one small diff and on one large diff across unrelated modules, and count the subagents. Then run `docs/eval-tasks.md`, or record why not: each task starts a real `claude` session and costs money, so the owner says yes first. `/simplify` results go in `docs/evals.md`, and the list's in the Runs table of `docs/eval-tasks.md`. The Unproven line stays, as AC-2 says. Once this has run it is out of date, so add a `deferred.md` row to remove it.

## PA2 Plugins

### T5 Plugin steps for the owner

The steps go in `owner-steps.md` in this item's folder.

- All three plugins, and `office-hours`, are on this machine as copies synced from the owner's Claude account. An edit to a copy can be lost at the next sync, so line 48 is changed where the owner edits the plugin.
- Turning off: in this project, open `/plugin`, choose each of `pr-review-toolkit`, `feature-dev` and `code-review`, and disable it for this project only. Start a new session and check that their agents and commands are gone. Not tested for synced plugins: if `/plugin` offers no choice for one project, record that and stop. Turning a plugin off everywhere is the owner's separate choice.
- `office-hours` line 48 sends a formed plan straight to premises, which skips step 3, "Competitive analysis (always)". New line: `If the user already has a fully formed plan, keep only a short reality check here, then go on to the competitive analysis, the premises and the alternatives.`

## PA3 Split the long skills

### Rules for each split

- The moved block is contiguous and word for word. `SKILL.md` keeps the condition that leads to it, and a pointer before the first step that needs it.
- The companion starts with a title and a short note on what "step" and "below" mean there. The moved block is the end of the file.
- Section and step names stay in `SKILL.md`. So `plan-approval` (lines 41 and 45), `existing-code` (line 12) and `docs/parallel-items.md` need no change: "`bugfix` step 10" and "New feature step 4" still lead to the right text.
- Checks on moved text look in the companion. A check that some text is absent looks in both files, or it would get weaker.
- The 60-line limit is for `SKILL.md` only. The two `tdd` notes have a tested limit of 50 lines. Both companions here are well under that, so no new limit is added.

### T6 Bugfix item mode

- Companion: `bugfix/item-mode.md`. Moves lines 24 to 32, from `10. Item mode (` to `    - Records: once the row is`.
- Line 24 becomes: ``10. Item mode (`docs/plan/items/` exists): `item-mode.md` beside this skill is this step. Read all of it before step 1 and follow it with steps 1 to 9. With no `docs/plan/items/` folder, skip it.``
- Line 8: "read step 10 first" becomes "read `item-mode.md` beside this skill first (step 10)".
- Companion note: ``Read this with `SKILL.md` when `docs/plan/items/` exists. Step numbers are those of `SKILL.md`, and step 10 is this file.``

Checks in `tests/template_test.sh`:

- To the companion: every `doc_run`, `doc_cmd` and `lk_refuses` on `$bf` (in `bug_flow`, `bug_refusals`, `refused`, `bug_ids`, `bug_after_removal`, `bug_widen`, `bug_offer`, `lk_project`, `lk_no_walk` and `bug_records`, and at 1456 and 1458), the check at 1181, and `step10.md` at 1208. The checks that read `step10.md` (1209, 1232, 1422, 1425, 1426, 1709, 1711) then stay as they are.
- Split over both files: 1971.
- Both files, for absent text or an em dash: 612, 616, 627, 1930 (`hash-object`), 1972.
- `ov_once` (1748) and the "take turns" check (1762) read only `*/SKILL.md`. Widen both to `*/*.md`, or a second copy in a companion goes unseen. No companion on the base holds any of that text, so both still pass.
- The deny and link-check scans (1394, 1677) already read every `.md` file.

### T7 Intent interview, new feature

- Companion: `intent-interview/new-feature.md`. Moves lines 29 to 49, from `Check the branch before anything moves` to `A further feature (`. They are one unbroken block. The heading `## New feature` (28) stays, and so does the new question text in steps 3 and 4 (13 to 22).
- Under the heading: ``Read `new-feature.md` beside this skill, all of it, before you do any New feature step. It holds the branch check, the steps for the first and for a further feature, and their stops.``
- Companion note: ``This is the New feature section of `SKILL.md`. "Step 1" and "step 2 above" are steps of `SKILL.md`. A number without the word "step", and a "New feature step" named elsewhere, is in the list here.``

Checks:

- To the companion: 986 to 989, 1083, 1088, 1118 to 1121, 1682, 1700, and every `doc_run`, `doc_cmd` and `lk_refuses` on `$II` (1037, 1042, 1045, 1115, 1136, 1462, 1465, 1468). Also `tests/two_features_test.sh` line 23.
- Split over both files: 985, 1081, 1084.
- 1930: the only `check-approved.sh` in this skill is in the moved text, so for this skill the check looks in the companion.
- Both files, for absent text or a count: 987, 990, 1120, 1121, 1930, and 551 ("in any order"), in the template and the root.
- No change: 549 and 550, which pin steps 3 and 4 in both copies of `SKILL.md`, and the step 1 checks (456, 469, 470, 472, 473, 563, 564, 570).

No check named in `tests/fixtures/gate-tests.txt` changes in T6 or T7.

### T8 Install, upgrade and eval check

Install into an empty scratch project, and upgrade a scratch project installed from `f66de524`. Both must hold every companion that was built. Then run the eval list again as in T4.

### Proof that nothing was lost

Run once per split against the task's base, by the techmarine and again by `commissar`. It is not kept in the suite, because it would stop every later wording change.

```bash
old() { git show "<base>:template/.claude/skills/$1/SKILL.md"; }
pair() { cat "template/.claude/skills/$1/SKILL.md" "template/.claude/skills/$1/$2"; }
lines() { sed '/^$/d' | LC_ALL=C sort; }
comm -23 <(old bugfix | lines) <(pair bugfix item-mode.md | lines)
cmp <(old bugfix | sed -n 24,32p) <(tail -n 9 template/.claude/skills/bugfix/item-mode.md)
```

`comm` prints old lines missing from the pair: only line 8 for `bugfix`, nothing for `intent-interview`. `comm -13` prints only the pointer and the companion's title and note, plus the new line 8 for `bugfix`. `cmp` prints nothing: use `29,49p` with `tail -n 21` for `new-feature.md`.

### What the split saves

Shares are judged by eye, not measured.

| Skill | Text moved | Who gains |
|---|---|---|
| `intent-interview` | about half | projects at their first plan |
| `bugfix` | about a third | projects with no `docs/plan/items/` |

This repo has `docs/plan/items/`, so here `bugfix` always reads both files, and so does each new feature. To drop a split, take that skill's name out of AC-4 and AC-5 in `ux.md` before approval.

## What a new file in a skill folder needs

- `install.sh` and `install.ps1` walk the whole template, and an upgrade adds a file the project's manifest does not name. No change. `tests/install_test.sh` already compares a fresh install with the whole template and covers a file new to it.
- `prebase-files.txt` must not name the new files. It lists what the oldest template had, and a file on it is not added.
- `scripts/doctor.sh` checks no skill file. No change.
- `.claude/harness-base/` is written by the next upgrade. Nobody edits it by hand.
- `tests/harness_guard_test.sh` needs a row for each new `template/.claude/` file, and a row for `tests/template_test.sh` with each task's own id. They go in `docs/harness-changes/FEAT-prompt-audit.md`, not the main file.

## One home for each rule

The moved text has one home, the companion. T6 widens `ov_once` and the "take turns" check for all companions, so T7 does not. If T6 is dropped, T7 does it.

## Left out, not needed yet

- A lasting test that every old line is still in the pair. It would stop later wording changes.
- A length limit for companion files.

## Other work on the same files

On the base, FEAT-tidy is approved and not finished: T1, T2, T4 and T9 are done. Its T5 changes `bugfix/SKILL.md` and its T6 changes both reviewer files. Neither has started. Whichever item merges second takes the other's wording, and T5 there would then edit `item-mode.md`. The overlap check at approval will ask about it.

## Cost

No paid service. Agent tokens and CI minutes: unknown. The eval list starts paid `claude` sessions, twice: cost unknown.

## CI and deployment

No workflow or suite list changes. Not deployed. Installed projects get the change with their next upgrade.

## Tasks

Size counts added and removed lines in both commits. All sizes are estimates. **[owner]** means the owner applies the root copy or patch. "+ root" means the same files under root `.claude/`, byte for byte. Each task that changes `template/` or `tests/` also adds rows to `docs/harness-changes/FEAT-prompt-audit.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-prompt-audit-T1 | Rust rules out of the root CLAUDE.md **[owner]** | PA1 Wording | AC-1, AC-8 | `CLAUDE.md` | 10 | n/a: prose, checked by one command |
| FEAT-prompt-audit-T2 | Simplify without extra agents **[owner]** | PA1 Wording | AC-2, AC-7, AC-8 | `template/.claude/skills/simplify/SKILL.md`, + root, `README.md`, `tests/template_test.sh` | 30 | n/a: prose with static checks |
| FEAT-prompt-audit-T3 | Reviewer descriptions **[owner]** | PA1 Wording | AC-3, AC-6, AC-7, AC-8 | `template/.claude/agents/{commissar,inquisitor}.md`, + root, `tests/template_test.sh` | 25 | n/a: prose with static checks |
| FEAT-prompt-audit-T4 | Try simplify and re-run the eval list | PA1 Wording | AC-2, AC-8, AC-10 | `docs/evals.md`, `docs/eval-tasks.md` | 15 | n/a: record of runs |
| FEAT-prompt-audit-T5 | Plugin steps for the owner | PA2 Plugins | AC-9 | `docs/plan/items/FEAT-prompt-audit/owner-steps.md` | 40 | n/a: steps for the owner |
| FEAT-prompt-audit-T6 | Split bugfix item mode **[owner]** | PA3 Split the long skills | AC-4, AC-5, AC-6, AC-7, AC-8 | `template/.claude/skills/bugfix/{SKILL,item-mode}.md`, + root, `tests/template_test.sh` | 180 | every non-empty line of the old skill is in the pair as often as before, and the moved block is the same bytes in the same order; run once against the base |
| FEAT-prompt-audit-T7 | Split intent-interview new feature **[owner]** | PA3 Split the long skills | AC-4, AC-5, AC-6, AC-7, AC-8 | `template/.claude/skills/intent-interview/{SKILL,new-feature}.md`, + root, `tests/{template,two_features}_test.sh` | 190 | as T6 |
| FEAT-prompt-audit-T8 | Install, upgrade and eval check | PA3 Split the long skills | AC-7, AC-8, AC-10 | `docs/evals.md`, `docs/eval-tasks.md` | 15 | n/a: record of runs |
