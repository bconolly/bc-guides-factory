# Architecture: review once per slice (FEAT-review-once)

Status: approved by the owner on 27/12/2026. Checked against main at `109bac85`.

## How to run it

n/a

## Part 1: small findings do not start a round (T1)

- `inquisitor`: a confirmed finding of low severity no longer makes the verdict CHANGES by itself. Two kinds still do, at any severity: a second copy of a security check (step 4a) and a change that needs the owner's acceptance (step 5). An open STRIDE row the diff touches still blocks.
- `commissar`: no change. A `minor` finding already leaves the verdict at PASS.
- `build-slice`: a low security finding is recorded in `deferred.md` like a `minor` one. After a PASS, small findings are recorded and never sent back. When something serious is sent back, small ones may go with it.
- So a second round follows only a serious or security fix, or an owner-only file, and a third only when the second still finds one. The caps of three, and four with the owner's words, stay.

## Part 2: one review per slice (T2)

- The plan holds `Review: <slice id> once per slice, <reason>`. `magos` writes it only when no task touches a sensitive area. The owner approves it with the plan. No line, or any other wording, means per task.
- Sensitive areas: security checks, sign-in, roles, secrets and permissions; approvals and the plan gate; CI; anything that deletes or overwrites a person's data or files, installers included; real external accounts and payments.
- `review-scope.sh <base>` compares the changed paths since `<base>`, uncommitted and untracked files included, with `PROTECTED` in `check-patterns.sh`, looked up in `.github/scripts/` and then `template/.github/scripts/`. It prints `slice`, or `task: <path>`. A missing pattern file, a bad base or a Git failure prints `task` and exits 2. It cannot see that ordinary code deletes data, so the plan line, the techmarine's report and the reviewers cover that.
- The record needs no hook change:
  1. Each task is built and tested as now. Its row stays `building`, with `waits for slice review` in the last cell. The Stop hooks already allow a `building` row.
  2. After each task the caller runs `review-scope.sh` from the slice's first `base:`. On anything but `slice`, both reviewers check everything built so far at once, and the rest of the slice goes per task.
  3. After the last task the full tests run first. Then every row goes to `reviewing`, and both reviewers get the slice's first base and one shared turn number.
  4. A finding belongs to the task whose file it names, or to the last task that changed that file. All rows reach `done` together, with the same `head:`.
- On resume, a row that says `waits for slice review` is shown to the owner like any other `building` row, but is not built again once they confirm it.
- On resume after an interrupted fix round the caller says `full review`, and both reviewers check the whole slice as on turn 1, at the next turn number (T5).
- `build-slice/SKILL.md` is at its 60 line limit, so the steps go in `review-checks.md` and the skill points to them.
- Unattended runs and `bugfix` stay per task. A bug has one task, so nothing changes for it.

## Part 3: trial, then the default (T3, T4)

T3 runs one real slice this way and records rounds, reviewer time, slice size, and anything found later by CI, the justicar or the owner. T4 makes one review the normal choice for slices with no sensitive area. It starts only on the owner's own yes after seeing T3.

Known limit: most tasks in this repo change `.claude/` or `.github/`, so they stay per task. Here, most of the saving comes from part 1. Projects that use Armature should gain more from part 2. Neither saving has been measured on real work.

## Other work on the same files

FEAT-dry (#235) changes `build-slice/SKILL.md` and merges first. FEAT-tidy-T6 (paused) changes both reviewer files; whichever is second takes the other's wording.
