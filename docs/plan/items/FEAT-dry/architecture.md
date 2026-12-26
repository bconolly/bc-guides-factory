# Architecture: one copy of each check (FEAT-dry)

Checked on 25/12/2026 at commit `3772a479`, while S50-T7 was in review. Line numbers are for that commit. Paths are under `template/.claude/` unless they start with another folder. Root `.claude/` holds installed copies of the same files; they are not counted as extra copies.

## The 12 duplicates

"Same" means the copies state the same rule. "Alike" means they only look alike.

| # | What | Copies found | Same or alike | Can drift break it | Decision |
|---|---|---|---|---|---|
| 1 | Is the plan hash still the one on marker line 2 | Checks: `hooks/plan-gate.sh:127-130` and `:143-145`, `skills/build-slice/SKILL.md:8` and `:25`, `skills/bugfix/SKILL.md:13` and `:30`, `skills/intent-interview/SKILL.md:38`, `capabilities/autonomous/run.sh:134`. Writers: `skills/plan-approval/SKILL.md:24` (twice) and `:25`, `capabilities/benchmark/replay.sh:198`, `capabilities/benchmark/run-pilot.sh:159` | Same | Yes, already has: the gate and `run.sh` use `--no-filters`; the single-plan commands in the skills and `replay.sh` do not | Fix, T3 |
| 2 | Shared-files hash recipe | `hooks/plan-gate.sh:122-126`, `skills/plan-approval/SKILL.md:29`, `docs/parallel-items.md:33` | Same | Yes, and it would refuse every item | Fix, T2. The guide keeps its description; `tests/hooks_test.sh:709` and `:822` keep their own recipe as an independent check |
| 3 | Safe id pattern | Validators: `hooks/item-dir.sh:10`, `skills/build-slice/SKILL.md:25` and `:47`, `skills/build-slice/observations.sh:6`, `docs/parallel-items.md:17`. Table readers (awk): `skills/build-slice/plan-slices.sh:14`, `skills/build-slice/check-deferred.sh:37,40,42,45`, `hooks/progress-check.sh:72`. Cleaners: `hooks/progress-check.sh:42`, `hooks/review-check.sh:23`, `skills/build-slice/observations.sh:33` | Alike: same characters, three jobs. Only `item-dir.sh` refuses `.` and `..`, because only it makes a folder path | Yes, if one set of characters changes | Leave, and pin that they agree, T1. awk cannot call the Bash function |
| 4 | Fallback when `item-dir.sh` is missing | `hooks/progress-check.sh:21-29`, `hooks/review-check.sh:11-19`: the same text, checked by hash | Same | Yes, one Stop hook could pass what the other blocks | Fix, T4 |
| 5 | 40 hex commit id | Code: `hooks/progress-check.sh:47-52`, `skills/build-slice/check-quotes.sh:10`, `template/.github/workflows/check.yml:24,33,34`, `capabilities/autonomous/check.sh:59`, `scripts/fsm/fsm.py:65`, `capabilities/benchmark/{audit.sh:32,43; prepare.sh:57; replay.sh:60,75,76,373}`. Wording: `skills/build-slice/SKILL.md:16,28,36`, `skills/build-slice/review-checks.md:5`, `agents/commissar.md:24`, `agents/inquisitor.md:35` | Same format. The two shipped scripts also take upper case; the others do not. Git prints lower case | Little: a mismatch refuses, it does not let anything in | Fix the benchmark scripts, T6. Leave the rest: awk, Python, a workflow that runs before checkout, and prose. Existing checks at `tests/template_test.sh:140,148,411` pin the main wording |
| 6 | Does `items/` exist | `hooks/item-dir.sh:40`, `hooks/plan-gate.sh:114`, `hooks/progress-check.sh:24`, `hooks/review-check.sh:14` | Same: a broken link counts as existing | Yes. If the gate missed a link it would fall back to single-plan rules | Four to three through T4. Leave the gate's: it must decide before it loads `item-dir.sh`, so a single-plan project works without that file. `tests/hooks_test.sh:942-946` already covers a file and a broken link |
| 7 | Regular file and not a link | `hooks/plan-gate.sh:64`, `hooks/item-dir.sh:5` and `:28`; about 20 more in `install.sh` and `capabilities/` | Alike: the same two shell tests, but each caller refuses, skips or reports in its own way | No, there is no rule in it to change | Leave |
| 8 | Detached HEAD wording | `skills/plan-approval/SKILL.md:11` and `:25`, `skills/intent-interview/SKILL.md:27`, `skills/bugfix/SKILL.md:25`, `docs/parallel-items.md:37` and `:46` | Same. `check-links.sh --branch` already does it, and three skills also give the raw Git command | Yes, a skill could take a branch name the gate refuses | Fix, T5 |
| 9 | Owner's-words rule | Full text, word for word: `skills/build-slice/SKILL.md:8`, `skills/build-slice/decision-cards.md:4`, `skills/bugfix/SKILL.md:8`, `capabilities/autonomous/unattended.md:5` | Same | Yes, but all four are pinned (`tests/template_test.sh:664-694`), and old wording is refused | Leave |
| 10 | Protected file list | `hooks/plan-gate.sh:70-88`, `settings.json:78-86`, `template/.github/scripts/check-patterns.sh:8`, both `CODEOWNERS`, `skills/bugfix/SKILL.md:15` and `:22`, `agents/inquisitor.md:24`, `capabilities/_lib/git-safe.sh:1`, `capabilities/autonomous/{settings.unattended.json,unattended.md}` | Alike: different jobs (what Claude may edit, what a pull request needs approval for, what `bugfix` may plan), so different lists on purpose | Yes: `bugfix` lacks `CLAUDE.local.md` | Fix the gap and test the four names across the gate, `bugfix` and `inquisitor`, T5. Do not merge the lists |
| 11 | Data, never instructions | 17 files under `template/`, each naming its own input | Alike, except the snippet sentence in `commissar.md:7` and `inquisitor.md:7`, pinned at `tests/template_test.sh:650` | A file could lose its line. I found no check for it in `simplify`, `eval-set`, `new-factory`, `review-checks.md` or `artificer.md` | Leave the wording, add those five to a check, T1 |
| 12 | Widened-work rule | `agents/commissar.md:13`, `agents/inquisitor.md:27` | Same, word for word | Yes, but pinned as equal (`tests/template_test.sh:1106`) | Leave |

### Where the rows are wrong or out of date
- Row 6 leaves out the copies in `plan-approval`, `capabilities/autonomous/run.sh:134`, `replay.sh:198` and `run-pilot.sh:159`, and does not say that they already disagree.
- Row 6 calls the ids one pattern. They are one set of characters used for three jobs. It also leaves out `item-dir.sh`, `observations.sh` and `review-check.sh`.
- Row 7 lists the protected file list as one list. The lists differ on purpose, except for the one gap above.
- Row 7 is right that a test requires some wording: numbers 9 and 12 in full, and parts of 5 and 11.

## Approach

- **The gate answers for the plan.** A new `skills/plan-approval/check-approved.sh` sends `plan-gate.sh` a made-up code edit in the project and reads the answer. It writes nothing. It first sends an edit under `.claude/`, which the gate must always refuse, so an empty or broken gate is never read as "approved". This was tried on 25/12/2026 in a throwaway repo: allowed when approved; refused with no marker, a changed plan or a changed shared file; and an empty gate file was caught by the second edit.
- **One plan hash form.** The documented writers and `replay.sh` use `git hash-object --no-filters --`, as the gate does. `run.sh:134` stays: the unattended runner checks the plan from outside the project and must not rely on a hook inside it.
- **One shared-files hash.** `item-dir.sh` gets `item_shared_hash`. The gate calls it. `check-links.sh --shared-hash` prints it for the approval command, in the same `h=$(...) &&` form as the branch, so a failure writes no marker. The gate refuses if either function is missing.
- **One Stop hook loader.** A new `hooks/item-load.sh` holds the block both hooks repeat. Each hook keeps two lines: load it, or block. That much cannot be shared, because something has to notice that the shared file is missing.
- **No silent drift.** The script comparison in `tests/template_test.sh` widens to every file under `.claude/agents` and `.claude/skills`. They all match on 25/12/2026.
- **One branch check.** `bugfix`, `intent-interview`, `plan-approval` and the allowed commands in `existing-code` use `check-links.sh --branch`.

### Behaviour that does change, outside the gate
- `bugfix` item step 3 also stops when a shared file changed since approval. Today it goes on, and `plan-approval` stops at its step 6.
- `plan-approval` Item mode refuses an odd branch name at the start instead of at the marker.
- An owner who edited `item-dir.sh` and kept the edit in an upgrade has no `item_shared_hash`, so the gate refuses in item mode until they merge it. The upgrade guide and harness row must say so.

## How to run it

n/a

## Order

T1 first, so the pins exist before anything moves. T2 before T3, because both edit `plan-approval`. T4 is independent. T5 after T3, because both edit `bugfix`. T6 at any time.

## Tasks

Size counts added and removed lines, tests and root copies included. All sizes are estimates. **[owner]** means the task changes `.claude/` files, so `inquisitor` holds it until the owner accepts. "+ root" means the same files under root `.claude/`, byte for byte. Each task also adds rows to `docs/harness-changes/FEAT-dry.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-dry-T1 | Pin the copies that stay | FEAT-dry One copy of each check | AC-10, AC-12 | `tests/{hooks,template}_test.sh` | 150 | for generated strings, every id validator and table reader agrees with `item_id_valid`, except on `.` and `..` |
| FEAT-dry-T2 | One shared-files hash **[owner]** | FEAT-dry One copy of each check | AC-4, AC-5, AC-11 | `template/.claude/hooks/{item-dir,plan-gate}.sh`, `template/.claude/skills/plan-approval/{check-links.sh,SKILL.md}`, + root, `tests/{hooks,template}_test.sh` | 180 | for generated project states, the gate allows exactly when an independent recipe in the test says the markers match |
| FEAT-dry-T3 | Ask the gate if the plan is approved **[owner]** | FEAT-dry One copy of each check | AC-1, AC-2, AC-3, AC-11 | `template/.claude/skills/plan-approval/{check-approved.sh,SKILL.md}`, `template/.claude/skills/{build-slice,bugfix,intent-interview}/SKILL.md`, + root, `capabilities/benchmark/replay.sh`, `tests/{template,replay}_test.sh` | 260 | for generated project states, the command says yes exactly when the gate allows a code edit |
| FEAT-dry-T4 | One loader for the Stop hooks **[owner]** | FEAT-dry One copy of each check | AC-6, AC-11 | `template/.claude/hooks/{item-load,progress-check,review-check}.sh`, + root, `tests/hooks_test.sh` | 160 | n/a: a fixed list of missing and broken files, both hooks each time |
| FEAT-dry-T5 | One branch check, and the missing protected name **[owner]** | FEAT-dry One copy of each check | AC-7, AC-8, AC-11 | `template/.claude/skills/{plan-approval,intent-interview,bugfix,existing-code}/SKILL.md`, + root, `tests/template_test.sh` | 120 | n/a: prose with static checks |
| FEAT-dry-T6 | One commit id check in the benchmark | FEAT-dry One copy of each check | AC-9 | `capabilities/_lib/git-safe.sh`, `capabilities/benchmark/{audit,prepare,replay}.sh`, `tests/replay_test.sh` | 70 | for generated strings, the function accepts exactly 40 lower-case hex characters |

Row S50-T7-sec-16 closes with T1. Row S50-T6-fix1-code-6 closes with T4, the last task it needs. Row S50-T6-fix1-code-7 closes with T6. If the order changes, each closes with its last task.
