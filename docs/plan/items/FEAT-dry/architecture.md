# Architecture: one copy of each check (FEAT-dry)

Status: approved with `plan.md`, 26/12/2026.

Checked on 26/12/2026 at commit `30331a5b`, after FEAT-close, FEAT-tidy-T2 and FEAT-overlap merged. Line numbers are for that commit. On that day the code was read, and nothing was run. "Tried" means run on 25/12/2026 at commit `3772a479`. Paths are under `template/.claude/` unless they start with another folder. Root `.claude/` holds installed copies of the same files; they are not counted as extra copies.

## The 12 duplicates

"Same" means the copies state the same rule. "Alike" means they only look alike.

| # | What | Copies found | Same or alike | Can drift break it | Decision |
|---|---|---|---|---|---|
| 1 | Is the plan hash still the one on marker line 2 (for an item, is line 3 its id) | Scripts: `hooks/plan-gate.sh:127-131` (item) and `:143-145` (single plan), `skills/close-feature/close-check.sh:129-135`, `skills/plan-approval/check-overlap.sh:136-148`, `capabilities/autonomous/run.sh:141`. Skills: `skills/build-slice/SKILL.md:8` and `:25`, `skills/bugfix/SKILL.md:13` and `:30`, `skills/intent-interview/SKILL.md:38`, `skills/close-feature/SKILL.md:14`. Writers: `skills/plan-approval/SKILL.md:38` (twice) and `:39`, `capabilities/benchmark/replay.sh:204`, `capabilities/benchmark/run-pilot.sh:159` | Same | Yes, already has: the scripts use `--no-filters`; the single-plan commands in the skills do not | Fix: skills and writers T3, the three item checks T7. `replay.sh` is already done |
| 2 | Shared-files hash recipe | `hooks/plan-gate.sh:122-126`, `skills/close-feature/close-check.sh:141`, `skills/plan-approval/SKILL.md:44`, `docs/parallel-items.md:33` | Same | Yes, and it would refuse every item | Fix, T2. The guide keeps its description; `tests/hooks_test.sh:709` and `:822` keep their own recipe as an independent check |
| 3 | Safe id pattern | Validators: `hooks/item-dir.sh:10`, `skills/build-slice/SKILL.md:25` and `:47`, `skills/build-slice/observations.sh:6`, `skills/close-feature/SKILL.md:11`, `docs/parallel-items.md:17`. Table readers (awk): `skills/build-slice/plan-slices.sh:2` (shared as `IS_ID_AWK`), `skills/build-slice/check-deferred.sh:37,40,42,45`, `hooks/progress-check.sh:72`, `skills/close-feature/close-check.sh:38,80`. Cleaners: `hooks/progress-check.sh:42`, `hooks/review-check.sh:23`, `skills/build-slice/observations.sh:33` | Alike: same characters, three jobs. Only the folder rule refuses `.`, `..` and a leading `-` | Yes, if one set of characters changes | `check-deferred.sh` uses `IS_ID_AWK`, T8. Leave the rest, and pin that they agree, T1 |
| 4 | Fallback when `item-dir.sh` is missing | `hooks/progress-check.sh:21-28`, `hooks/review-check.sh:11-18`: the same text | Same | Yes, one Stop hook could pass what the other blocks | Fix, T4 |
| 5 | 40 hex commit id | Code: `hooks/progress-check.sh:47-52`, `skills/build-slice/check-quotes.sh:10`, `template/.github/workflows/check.yml:24,33,34`, `capabilities/autonomous/check.sh:59`, `scripts/fsm/fsm.py:65`, `capabilities/benchmark/{audit.sh:32,43; prepare.sh:57; replay.sh:61,76,77,92,381}`. Wording: `skills/build-slice/SKILL.md:16,28,36`, `skills/build-slice/review-checks.md:5`, `agents/commissar.md:24`, `agents/inquisitor.md:35` | Same format. The two shipped scripts also take upper case; the others do not. Git prints lower case | Little: a mismatch refuses, it does not let anything in | Fix the benchmark scripts, T6, but not `replay.sh:92`, which finds a line with `sed`. Leave the rest: awk, Python, a workflow that runs before checkout, and prose. Existing checks at `tests/template_test.sh:140,148,411` pin the main wording |
| 6 | Does `items/` exist | `hooks/item-dir.sh:47`, `hooks/plan-gate.sh:114`, `hooks/progress-check.sh:24`, `hooks/review-check.sh:14`. `capabilities/autonomous/run.sh:112` now runs `item-dir.sh` for this | Same: a broken link counts as existing | Yes. If the gate missed a link it would fall back to single-plan rules | Four to three through T4. Leave the gate's: it must decide before it loads `item-dir.sh`, so a single-plan project works without that file. `tests/hooks_test.sh:942-946` already covers a file and a broken link |
| 7 | Regular file and not a link | `hooks/plan-gate.sh:64`, `hooks/item-dir.sh:5` and `:35`, `skills/close-feature/close-check.sh:29`; more in `install.sh` and `capabilities/` | Alike: the same two shell tests, but each caller refuses, skips or reports in its own way | No, there is no rule in it to change | Leave |
| 8 | Named branch, and detached HEAD wording | `skills/plan-approval/SKILL.md:11` and `:39`, `skills/intent-interview/SKILL.md:27`, `skills/bugfix/SKILL.md:25`, `skills/existing-code/SKILL.md:13`, `skills/plan-approval/check-overlap.sh:208`, `docs/parallel-items.md:37` and `:46` | Same. `item_branch_of` in `item-dir.sh` and `check-links.sh --branch` already do it | Yes, a skill could take a branch name the gate refuses | Fix: skills T5, `check-overlap.sh` T7. The guide stays |
| 9 | Owner's-words rule | Full text, word for word: `skills/build-slice/SKILL.md:8`, `skills/build-slice/decision-cards.md:4`, `skills/bugfix/SKILL.md:8`, `capabilities/autonomous/unattended.md:5`. `close-feature` points to it | Same | Yes, but all four are pinned (`tests/template_test.sh:664-694`), and old wording is refused | Leave |
| 10 | Protected file list | `hooks/plan-gate.sh:70-88`, `settings.json:78-88`, `template/.github/scripts/check-patterns.sh:8`, both `CODEOWNERS`, `skills/bugfix/SKILL.md:15` and `:22`, `agents/inquisitor.md:24`, `capabilities/_lib/git-safe.sh:1`, `capabilities/autonomous/{settings.unattended.json,unattended.md}` | Alike: different jobs (what Claude may edit, what a pull request needs approval for, what `bugfix` may plan), so different lists on purpose | Yes: `bugfix` lacks `CLAUDE.local.md` | Fix the gap and test the four names across the gate, `bugfix` and `inquisitor`, T5. Do not merge the lists |
| 11 | Data, never instructions | 19 files under `template/`, each naming its own input | Alike, except the snippet sentence in `commissar.md:7` and `inquisitor.md:7`, pinned at `tests/template_test.sh:650` | A file could lose its line. I found no check for it in `simplify`, `eval-set`, `new-factory`, `review-checks.md` or `artificer.md` | Leave the wording, add those five to a check, T1 |
| 12 | Widened-work rule | `agents/commissar.md:13`, `agents/inquisitor.md:27` | Same, word for word | Yes, but pinned as equal (`tests/template_test.sh:1282-1283`) | Leave |

### Where the rows are wrong or out of date
- Row 6 leaves out the copies in `plan-approval`, `run.sh`, `replay.sh`, `run-pilot.sh` and the newer `close-feature` and `check-overlap.sh`, and does not say that they already disagree.
- Row 6 calls the ids one pattern. They are one set of characters used for three jobs.
- Row 7 lists the protected file list as one list. The lists differ on purpose, except for the one gap above.
- Row 7 is right that a test requires some wording: numbers 9 and 12 in full, and parts of 5 and 11.

### How the three item marker checks differ today

| Case | Gate | Close check | Overlap check | After T7 |
|---|---|---|---|---|
| Carriage return, space or tab on line 2 or 3 | Dropped, anywhere on the line | The same, but it first refuses a marker with a carriage return inside a line | Dropped, anywhere on the line | The gate's reading. The close check keeps its extra refusal |
| NUL byte | Dropped by the shell | The marker is refused first | Dropped by the shell | Same |
| Line 2 or 3 missing, or no plan hash | No match | No match | No match | Same |
| Marker is a link or not a file | Refused | Refused | `UNREADABLE` | Same: each caller tests this before it asks |
| `plan.md` is a link | Refused | Refused | The plan is `UNREADABLE`, but the label compares the link's own hash, so it can say "approved" | The label says "not approved" |
| `plan.md` whose line endings Git converts | Hash of the file | Hash of the file | Hash Git stored, so an approved item can show "not approved" | Same. It is a label, and it errs on the safe side |
| Marker over 99,999 bytes | Read | Read | `UNREADABLE` | Same |

The gate's reading wins, so no gate or close answer changes. Line 4, the branch, is another rule: only one final carriage return is dropped. `item_named` already holds it once.

## Approach

- **The gate answers for the plan.** A new `skills/plan-approval/check-approved.sh` sends `plan-gate.sh` a made-up code edit in the project and reads the answer. It writes nothing. It first sends an edit under `.claude/`, which the gate must always refuse, so an empty or broken gate is never read as "approved". This was tried in a throwaway repo: allowed when approved; refused with no marker, a changed plan or a changed shared file; and an empty gate file was caught by the second edit.
- **One plan hash form.** The documented writers use `git hash-object --no-filters --`, as the gate does. `replay.sh:204` already does, and also refuses a plan that Git would convert, for the older harness it tests; that stays. `run.sh:141` stays: the unattended runner checks the plan from outside the project and must not rely on a hook inside it.
- **One shared-files hash.** `item-dir.sh` gets `item_shared_hash`. The gate and `close-check.sh` call it. `check-links.sh --shared-hash` prints it for the approval command, in the same `h=$(...) &&` form as the branch. The command also needs `h` not to be empty, so a failure writes no marker. The gate refuses if either function is missing.
- **One item marker check.** `item-dir.sh` gets `item_marker_line` (the gate's own reader, moved as it is) and `item_marker_matches <marker file> <plan hash> <id>`. The hash is a value, not a path, because the overlap check takes it from another branch. The marker can be a file, because that check already copies it to its temporary folder. The gate clears both names before it loads `item-dir.sh`, and refuses if one is missing.
- **One reader copy stays.** `plan-gate.sh:106` keeps `marker_line` for single-plan projects, which must work without `item-dir.sh` (`tests/hooks_test.sh:1012-1013`). T7 runs the same lines through both. `inquisitor` will report this pair, and the owner accepts it with the task.
- **`close-feature` step 1 keeps its marker line in words.** The gate cannot answer there: after a merge the root marker may be gone, and on a resume the folder is in the archive. `close-check.sh` checks again with the shared function before the commit. T7 tests that the command in the skill gives a hash the function accepts.
- **The task id rule.** `check-deferred.sh` loads `plan-slices.sh` from its own folder, as `observations.sh` and `finding-stats.sh` do, and exits 2 if it cannot. `progress-check.sh` keeps its own copy, pinned by T1: a Stop hook that loads a skill file would block every session when that skill is missing or edited, and `item-dir.sh` may not set a variable when it is loaded (`tests/template_test.sh:1358-1361`).
- **One Stop hook loader.** A new `hooks/item-load.sh` holds the block both hooks repeat. Each hook keeps two lines: load it, or block. That much cannot be shared, because something has to notice that the shared file is missing.
- **No silent drift.** The script comparison in `tests/template_test.sh:761-767` widens to every file under `.claude/agents` and `.claude/skills`. They all matched on 25/12/2026. The Markdown files were not compared again on 26/12/2026.
- **One branch check.** `bugfix`, `intent-interview`, `plan-approval` and the allowed commands in `existing-code` use `check-links.sh --branch`. `check-overlap.sh` uses `item_branch_of`.

### Behaviour that does change, outside the gate
- `bugfix` item step 3 also stops when a shared file changed since approval. Today it goes on, and `plan-approval` stops at its step 6.
- `plan-approval` Item mode refuses an odd branch name at the start instead of at the marker.
- The overlap check shows "not approved" for an item whose `plan.md` is a link.
- `check-deferred.sh` exits 2 when `plan-slices.sh` is missing or broken.
- An owner who edited `item-dir.sh` and kept the edit in an upgrade lacks the new functions. Until they merge it, the gate refuses in item mode, and `check-links.sh`, the close check and the overlap check stop. `docs/installer.md` and the harness row must say so.

## How to run it

n/a

## Order

T1, T2, T7, T3, T5, T4, T8, T6. T1 comes first, so the pins exist before anything moves. T7 follows T2, because both edit the gate, `item-dir.sh` and `close-check.sh`. T2 comes before T3, because both edit `plan-approval`, and T5 after T3, because both edit `bugfix`. T4, T6 and T8 can go at any time after T1.

Other open items that change the same files. Read in this checkout; plans on other branches were not read.

| Files | Also changed by | Order |
|---|---|---|
| `plan-approval`, `bugfix`, `check-links.sh`, `check-deferred.sh`, `tests/{hooks,template}_test.sh` | FEAT-tidy-T5 | It already waits for T1, T2, T3 and T5. It should wait for T7 and T8 too |
| `replay.sh`, `tests/replay_test.sh` (T6) | FEAT-tidy-T7, S35-T6 | T6 first. T3 no longer changes them |
| `capabilities/_lib/git-safe.sh` (T6) | S35-T2 | T6 first |
| Skills under `template/.claude/` | S35-T8 | FEAT-dry first |
| `existing-code/SKILL.md` (T5) | S32-T2 | Any order, the later one rebases |
| Root `.claude/`, `tests/template_test.sh` | Root upgrades in FEAT-close (P2-T4) and FEAT-headers (S34-T5) | Any order, the later one rebases |

FEAT-deferred (S35) has no progress record in this checkout.

## Tasks

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-dry.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-dry-T1 | Pin the copies that stay | FEAT-dry One copy of each check | AC-10, AC-12 | `tests/{hooks,template}_test.sh` | 160 | for generated strings, every id validator and table reader agrees with `item_id_valid`, except on `.`, `..` and ids that start with `-` |
| FEAT-dry-T2 | One shared-files hash **[owner]** | FEAT-dry One copy of each check | AC-4, AC-5, AC-11 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, `template/.claude/skills/close-feature/close-check.sh`, + root, `docs/installer.md`, `tests/{hooks,template,close_feature}_test.sh`, `tests/_lib.sh` | 230 | for generated project states, the gate allows exactly when an independent recipe in the test says the markers match |
| FEAT-dry-T3 | Ask the gate if the plan is approved **[owner]** | FEAT-dry One copy of each check | AC-1, AC-2, AC-3, AC-11 | `template/.claude/skills/plan-approval/{check-approved.sh,SKILL.md}`, `template/.claude/skills/{build-slice,bugfix,intent-interview}/SKILL.md`, + root, `tests/template_test.sh` | 250 | for generated project states, the command says yes exactly when the gate allows a code edit |
| FEAT-dry-T4 | One loader for the Stop hooks **[owner]** | FEAT-dry One copy of each check | AC-6, AC-11 | `template/.claude/hooks/{item-load,progress-check,review-check}.sh`, + root, `tests/hooks_test.sh` | 160 | n/a: a fixed list of missing and broken files, both hooks each time |
| FEAT-dry-T5 | One branch check, and the missing protected name **[owner]** | FEAT-dry One copy of each check | AC-7, AC-8, AC-11 | `template/.claude/skills/{plan-approval,intent-interview,bugfix,existing-code}/SKILL.md`, + root, `tests/template_test.sh` | 130 | n/a: prose with static checks |
| FEAT-dry-T6 | One commit id check in the benchmark | FEAT-dry One copy of each check | AC-9 | `capabilities/_lib/git-safe.sh`, `capabilities/benchmark/{audit,prepare,replay}.sh`, `tests/replay_test.sh` | 70 | for generated strings, the function accepts exactly 40 lower-case hex characters |
| FEAT-dry-T7 | One item marker check **[owner]** | FEAT-dry One copy of each check | AC-5, AC-7, AC-11, AC-13 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/close-feature/close-check.sh`, `template/.claude/skills/plan-approval/check-overlap.sh`, + root, `docs/installer.md`, `tests/{hooks,template,close_feature,overlap}_test.sh` | 260 | for generated markers, the gate, the close check and the overlap label agree, except in the cases `architecture.md` lists; the gate's two line readers agree |
| FEAT-dry-T8 | One task id rule in the findings check **[owner]** | FEAT-dry One copy of each check | AC-11, AC-14 | `template/.claude/skills/build-slice/check-deferred.sh`, + root, `tests/hooks_test.sh` | 80 | for generated finding rows, the check gives the answer an independent rule in the test gives |

Rows in `docs/plan/deferred.md`, and the task that closes each. If the order changes, each closes with its last task.

- S50-T7-sec-16: T1.
- P1-T6-sec-8 (the Stop hook fallback): T4.
- S50-T6-fix1-code-6: T8, after T1, T2, T7, T3 and T4.
- FEAT-overlap.FEAT-overlap-T1-sec-5: T8. The `progress-check.sh` half stays, pinned by T1.
- S50-T6-fix1-code-7: T6, after T1, T4 and T5.

T7 also ends the owner's acceptance of FEAT-overlap-T2-sec-6, which has no deferred row. `docs/plan/architecture.md:642` still says there is a third copy. That file is shared, so correct it when this item closes.

T3 changes checks that pin the old hash wording (`tests/template_test.sh:494`, `:593`, `:707`, `:709`), and T5 changes those that pin the raw branch command (`:957`, `:993`, `:1013`, `:1042`, `:1486`). They test skill text, not gate decisions. Each keeps an equal check of the new wording.
