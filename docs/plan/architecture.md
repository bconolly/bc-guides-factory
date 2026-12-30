# Architecture: state machines and parallel items

State machines are design guidance, not an engine (FEAT-yagni, at the end of this file).

- P1 Parallel items: per-item plan folders and markers under `docs/plan/items/<id>/`, gate resolves the item from branch `item/<id>`, skills use the item's paths. Detail: `parallel-items-proposal.md`.

# Long runs (S10 to S14) architecture

AC ids here run AC-22 to AC-31 (were AC-1 to AC-10). Decisions D-1 to D-7 below belong to this section.

## Architecture: trustworthy long-running unattended runs

Inputs: `docs/plan/intent.md` (confirmed 20/12/2026) and `docs/plan/ux.md` (AC-22 to AC-31). The previous architecture is in `docs/plan/archive/architecture-unhobbling.md`.

Guiding rule (owner): Armature is the thinnest possible layer over Claude Code and GitHub. Where a native feature exists, it is used and named (table below). Armature code is added only where nothing native does the job, and each such case is listed as an exception with its reason (AC-28).

No app. "How to run it" is n/a, so the walking skeleton is exempt.

### Facts checked in this repo (20/12/2026)

- `capabilities/autonomous/check.sh` runs six checks. Three fit any pull request: `tests-unchanged`, `protected-untouched` and `no-outside-symlinks`. The other three fit only an unattended run: `reviewed-head` needs a plan and progress record, which a bugfix pull request does not have; `nothing-merged` fails on CI's detached merge ref; `clean-tree` is always true in CI. It takes `TEST_PATH_RE` from `capabilities/_lib/git-safe.sh:4`.
- The autonomous capability installs nothing into projects (`capabilities/autonomous/capability.json`, `"project_files": []`). A check that installed projects run therefore has to live in `template/`.
- On upgrade the installer replaces files under `.claude/` and `.github/scripts/`, plus `.github/workflows/ci.yml` (`install.sh:292`, `install.ps1:138`). Every other template file is copied only when it is missing. `ci.yml` is Rust-only and is offered for removal on other stacks (`install.sh:91`), so a check that every project needs cannot live in `ci.yml`.
- On upgrade `CLAUDE.md` is merged line by line and owner lines are never removed (`install.sh:21-24`, `:350-356`). A line that the slimmed template drops stays in an installed `CLAUDE.md`. Whether the upgrade prints a note for a line dropped outright is not confirmed; spike S14-T1 checks it.
- `run.sh:149` loads the project's own `.claude/settings.json` together with `settings.unattended.json`. Claude Code merges deny rules from both, so a deny rule in the template applies to unattended runs as well.
- `scripts/comment-ratchet.sh` counts comments in `template/` (only the root `.claude/` and `.github/scripts/` are skipped), and any new file starts at 0. New scripts therefore carry no comments. Usage text goes in `usage()` and the docs. Only the owner can raise the baseline.
- `tests/harness_guard_test.sh:9` requires a reasoned row in `docs/harness-changes.md` for every change to `template/.claude`, `template/CLAUDE.md`, `capabilities/autonomous` and the gate tests. `template_test.sh:73,306,742` assert lines in `template/CLAUDE.md` (`reader`, property tests, `new-factory`, `eval-set`). Those checks are not in `gate-tests.txt`, so S14 can retarget them with reasoned rows. It does not delete them.
- No CODEOWNERS, REVIEW.md or `CLAUDE_CODE_REMOTE` appears anywhere in the repo. `tests/ci_test.sh:131,138` forbid `pull_request_target` only for `installer-windows-pr.yml` and `test.yml`.
- Task ids already in use: T1 to T12, T1.2 to T1.10, S1-fix*, S8*, S9*, FIX-*, DT-*, NM-1. This plan uses S10 to S14 so that no id repeats in `progress.md`.

### Native features used (AC-28)

| Addition | Native feature it uses | Armature code added, and why |
|---|---|---|
| Irreversible-command denies | Claude Code `permissions.deny` in `.claude/settings.json`, merged across settings sources | None beyond JSON entries and a drift test |
| Cloud Stop hook | Claude Code `Stop` hook: exit 2 blocks and sends stderr to Claude; JSON `systemMessage` shows a note to the user; the `CLAUDE_CODE_REMOTE` environment variable marks a cloud session (to be confirmed in S10-T1) | Exception: a retry counter. The native `stop_hook_active` flag says only "already continuing", not how many times, and AC-26 asks to stop after repeated failures |
| CI check | GitHub Actions job, required status check, `pull_request_target` (runs the default branch's workflow) | Exception: `check.sh`. Nothing native detects a weakened test or a changed harness file. The script is moved from the existing checker, not written fresh |
| Code owners | GitHub `CODEOWNERS` | None |
| Merge rule | GitHub branch protection or ruleset with a required check and admin bypass | None. The owner sets it in the GitHub UI by following the steps in the docs |
| Review guide | `REVIEW.md` at the repo root, read by Claude Code's GitHub code review (to be confirmed in S10-T1) and by the `code-reviewer` agent | None |
| Slimmer CLAUDE.md | Claude Code loads agent and skill descriptions by itself, and the CLAUDE.md guidance is to keep it short | None |
| Sandbox | Claude Code sandbox, unchanged | None |

### Domains and their language

| Domain | Terms (used the same way in code, tests and docs) |
|---|---|
| Change check | **PR checks**: the three checks that apply to any change (`tests-unchanged`, `protected-untouched`, `no-outside-symlinks`). **Weakened test**: a test file that was deleted or shortened, a skip marker added, or fewer test markers or assertions. **Protected path**: a file that decides what passes. Any change to one fails. **Base** and **head**: the two commits that are compared. |
| Run check | **Run-only checks**: `reviewed-head`, `nothing-merged` and `clean-tree`, used only by the unattended runner. |
| Permissions | **Irreversible command**: a command that throws away uncommitted work, merges, publishes, deploys or deletes data. **Deny list**: the `Bash(...)` entries in `permissions.deny`. |
| Session | **Cloud session**: Claude Code on the web, marked by `CLAUDE_CODE_REMOTE=true`. **Local session**: a terminal. **Unattended run**: `capabilities/autonomous/run.sh`. **Projects thread**: unknown whether repo hooks and deny rules load there, so nothing here relies on it. CI is the backstop for every session type. |
| Merge gate | **Required check**: the job id `check`. **Owner bypass**: the owner, as admin, merges a pull request whose check is red. GitHub records this. |
| Instructions | **Kept rule**: a CLAUDE.md line Claude cannot learn from the code, with its reason. **Moved rule**: a rule now enforced by a deny rule, hook or CI check, named in the rule ledger. |
| Install | **Replace set**: the template paths an upgrade replaces when the owner has not edited them. **Copy-if-missing**: every other template path. |

### Tiers and the APIs between them

1. **Sessions** (local, cloud, unattended). They call nothing directly. Claude Code runs the hooks and enforces the deny rules.
2. **Claude Code layer**: `settings.json` deny rules and three Stop hooks (`review-check.sh`, `progress-check.sh`, and the new `cloud-check.sh`).
3. **Check layer**, one script for each scope:
   - `.github/scripts/check.sh --base SHA [--head REF] [--project DIR] [--skip protected-untouched]`. Prints one line per check, `PASS <name>` or `FAIL <name>: <plain detail>`, then `CHECKS PASS` or `CHECKS FAIL`. Exits 0 when all pass, 1 on any failure, 2 on a usage error. Reads git objects only and never runs project code. When sourced, it defines the three check functions and runs nothing.
   - `capabilities/autonomous/check.sh` (existing CLI and output unchanged). Sources the shared checks and adds the three run-only checks.
4. **GitHub layer**: `.github/workflows/check.yml`, job `check`, run twice as `check` and `tests-and-links`, whose checkout sets no `ref`, so it calls the default branch's `check.sh` with `--base <merge base of the PR base and head> --head <PR head sha>`. A required status check and CODEOWNERS sit around it.

Contract for `cloud-check.sh` (Stop hook): it reads the hook JSON on stdin and uses only `session_id`, cleaned to `[A-Za-z0-9._-]`.
- Not a cloud session: exit 0, no output.
- Checks pass: exit 0, counter reset.
- Checks fail and the count is at or under the cap: exit 2, stderr carries the `FAIL` lines.
- Checks fail and the count is over the cap: exit 0 with `{"systemMessage":"check.sh is still failing after 3 tries: <names>"}`.
- No base or no `check.sh`: exit 0 with a `systemMessage` saying the check was not run.
- It never prints a success message.

### Ports and adapters

| Port | Adapter | Notes |
|---|---|---|
| Platform: git | The existing `g()` wrapper in the check scripts: no replace refs, no hooks, no fsmonitor, no attributes, no external diff or textconv | The only way the checks read a repository |
| Platform: CI | `check.yml` on GitHub-hosted `ubuntu-24.04`, the same label as `test.yml` | No secrets, `contents: read` |
| Platform: session detection | `CLAUDE_CODE_REMOTE` read in one place, `cloud-check.sh` | Unknown until S10-T1 confirms it |
| Storage | The retry counter file `${TMPDIR:-/tmp}/armature-cloud-check-<uid>/<session_id>`, in a private folder (mode 700, owned by the user, not a link), written through a temp file and `mv` | The only state added. Losing it only resets the count |
| Scheduler | n/a. GitHub triggers CI and Claude Code triggers Stop. Nothing is scheduled | |

### DRY: one home for each rule, contract or constant

| Knowledge | One home | Named first in | Reused by |
|---|---|---|---|
| Test-path pattern, protected-path pattern, skip, marker and assert patterns | `template/.github/scripts/check-patterns.sh` (assignments only) | S10-T2 | `check.sh`, `capabilities/_lib/git-safe.sh` (which drops its own `TEST_PATH_RE`), and the benchmark scripts through git-safe.sh |
| The three PR checks | `template/.github/scripts/check.sh` | S10-T3 | `capabilities/autonomous/check.sh` (sources it), `check.yml`, `cloud-check.sh` |
| Run-only checks | `capabilities/autonomous/check.sh` (existing) | n/a | runner |
| Required job id `check` | `template/.github/workflows/check.yml` | S10-T4 | docs (S10-T5). A ci_test check keeps the docs name equal to the job id |
| Branch-rule steps and bypass | a "Merge gate" section in `template/docs/security-checks.md` | S10-T5 | README and CODEOWNERS header link to it |
| Irreversible-command list | `Bash(...)` entries in `template/.claude/settings.json` `permissions.deny` | S11-T1 | `settings.unattended.json` must hold every entry (drift test) |
| Review criteria | `template/REVIEW.md` | S12-T1 | `code-reviewer.md` points to it and repeats none of it |
| Who owns what | `template/.github/CODEOWNERS` (placeholder). This repo's `.github/CODEOWNERS` holds `@bconolly` | S12-T2 | drift test against the protected pattern, run on both files |
| Retry cap (3) and counter rule | `next_tries` in `template/.claude/hooks/cloud-check.sh` | S13-T1 | hook only |
| Rule ledger (kept, moved, removed) | `docs/plan/claude-md-rules.md` | S14-T2 | slice record, docs |
| Open question on relayed answers | a prose section in `docs/plan/deferred.md`, outside the findings table so `check-deferred.sh` is unaffected | S14-T4 | n/a |
| Root copy of the harness | `template/` only. The root gets it through `install.sh --upgrade .`, run by the owner | every slice | AC-30 |

### Data stores and transaction boundaries

- Git objects are read only, by `check.sh`.
- The retry counter file is one file per session. Each write is atomic (temp file then `mv`). There are no multi-file transactions.
- Settings, CODEOWNERS, REVIEW.md and CLAUDE.md are config files written only by the developer (template) or by the installer (projects). The installer keeps its existing backup, temp file, `mv` and commit behaviour.

### Events

n/a. Each flow stays in one domain. The Stop hooks run side by side and share no state.

### Lifecycle

The retry counter has a small lifecycle (clear, failing n, gave up). It is modelled as a pure bash function, `next_tries <prev> <result> <cap>`, which prints `<count> <verdict>` with verdict `pass`, `retry` or `gave-up`. The function is tested with properties (S13-T1). No other feature has a lifecycle.

### Proof per slice

Armature is an installer and harness, not an app. Proof for each slice is test output (`bash tests/run-all.sh`, plus the slice's own test file). The block above was set to exactly `n/a` on 20/12/2026 with the owner's card click "Yes, edit it and run in parallel", so that `build-slice` step 1 lets later slices start.

### Slices in build order

Each slice stands alone, ends with `bash tests/run-all.sh` passing, and is merged before the next one starts. After each merge the owner runs `bash install.sh --upgrade .` in their own terminal (existing practice, security.md row 48). Every commit is 400 lines or fewer. Every task adds the rows that `tests/harness_guard_test.sh` asks for.

#### S10 Shared PR check in CI (AC-22, AC-28, AC-29, AC-30)

| Task | Name | Scope | Lines (est.) | AC | Properties |
|---|---|---|---|---|---|
| S10-T1 | Native-feature spike | `docs/spikes/s10-native-features.md`: each fact gets a doc URL and a quote, or "unknown". Covers `CLAUDE_CODE_REMOTE`; Stop hook exit 2, stderr, `systemMessage` and `stop_hook_active`; how deny rules merge between `--settings` and project settings; Bash deny prefix matching and compound commands; whether Claude Code's GitHub review reads `REVIEW.md`; whether agent and skill descriptions load natively; GitHub `pull_request_target` behaviour; branch-protection availability by plan; admin bypass. An unknown that blocks a later task goes to the owner before that task | 80 | AC-28 | n/a: research note, no logic |
| S10-T2 | Check patterns home | Add `template/.github/scripts/check-patterns.sh` with `TEST_PATH_RE`, `PROTECTED` and the skip, marker and assert patterns, moved without change. Add `.github/scripts/`, `.github/CODEOWNERS` and `REVIEW.md` to `PROTECTED`, which is stricter (AC-29). `git-safe.sh` and the autonomous `check.sh` source the file. Update the arm B `_lib` copy list in `capabilities/benchmark` if it copies git-safe.sh | 120 | AC-22, AC-29 | `PROTECTED` matches every listed path at the root and nested. It never matches `docs/**/*.md` other than `docs/plan/APPROVED` and `plan.md`. `TEST_PATH_RE` gives the same result as before for 500 generated paths |
| S10-T3 | PR check script | `template/.github/scripts/check.sh`: the three check functions move out of `capabilities/autonomous/check.sh`, which sources them and keeps its own three. The CLI follows the contract above. New `tests/pr_check_test.sh` with fixture repos covers: deleted test, shortened test, added skip marker, changed protected file and changed `check.sh` all fail; a docs-only change passes; usage errors exit 2. `tests/autonomous_check_test.sh` is unchanged and still passes | 300 | AC-22, AC-29 | Never panics: any argument list exits 0, 1 or 2. Generated docs-only diffs always pass. Any generated diff that touches a protected path always fails. Output lines are plain characters only |
| S10-T4 | CI job and upgrade reach | `template/.github/workflows/check.yml` with job `check`, trigger `pull_request_target` (D-2), `permissions: contents: read`, pinned checkout SHA, `persist-credentials: false` and `fetch-depth: 0`. The checkout step takes the default branch only, with no `ref:` naming the PR. The PR head commit arrives as git objects through `git fetch --no-tags origin <head sha>` (an anonymous fetch is enough in a public repo; a private repo needs a read token in the fetch step only). It is never checked out into a working tree. The default branch's copy of `check.sh` reads it with `--head <head sha>`. Nothing from the PR is checked out, sourced, installed or run. Add `.github/workflows/check.yml` to the replace set in `install.sh` and `install.ps1`. `ci_test.sh` checks the trigger, permissions, pin, credentials and job id. It also checks that no checkout step has a `ref:`, that no `run:` line names a path outside the checkout of the default branch, and that `secrets.` appears nowhere. A paired install check (bash and pwsh) covers "upgrade replaces an unedited check.yml and keeps an edited one" | 250 | AC-22, AC-30 | The replace-set decision for any path is the same in both installers (parity property over the template file list) |
| S10-T5 | Guard, gate list and merge-gate docs | Add `check-patterns.sh`, `check.sh` and `check.yml` to `HARNESS_PATHS`/`PER_TASK`. Add the `pr_check_test.sh` AC-22 checks to `gate-tests.txt`. Add rows to `docs/harness-changes.md`. Add a "Merge gate" section to `template/docs/security-checks.md`: name the required job `check`, give the GitHub UI steps for the branch rule, explain owner bypass for protected changes (D-3), and note that the first pull request that adds `check.yml` does not run it. A `ci_test` check keeps the docs job name equal to the job id | 150 | AC-22, AC-29 | n/a: config and docs. The equality check is an example test |

Checked at the end of S10: AC-22 by `tests/pr_check_test.sh` output (S10-T3) and the `ci_test` workflow checks (S10-T4); AC-28 by the spike and the native-feature table (S10-T1); AC-29 by `harness_guard_test.sh` and the gate tests passing (S10-T5); AC-30 by the install parity check (S10-T4); `bash tests/run-all.sh` passing (S10-T5).

#### S11 Irreversible-command denies (AC-24, AC-29)

| Task | Name | Scope | Lines (est.) | AC | Properties |
|---|---|---|---|---|---|
| S11-T1 | Deny list and drift test | Add `Bash(...)` denies to `template/.claude/settings.json`. Throwing away work: `git reset --hard`, `git checkout --`, `git restore`, `git clean -f`, `git stash drop`, `git stash clear`, `git branch -D`. Merging: `git merge`, `gh pr merge`. History rewrite: `git push --force`, `-f`, `--force-with-lease`, `--mirror`, `--delete` (plain push stays allowed per D-6). Publishing: `npm publish`, `cargo publish`, `gh release create`. Deploying: `wrangler deploy`, `wrangler publish`. Deleting data: `wrangler d1 delete`, `wrangler kv namespace delete`, `wrangler r2 bucket delete`, `gh repo delete`. The exact spellings are checked against the S10-T1 notes. Add each missing entry to `settings.unattended.json`. New check: every template `Bash(` deny is in the unattended deny list, and harness_guard still sees no shrink. `template/docs/bash-sandbox.md` says the rules are prefix matches and the sandbox is the real fence. Add rows and a gate line | 150 | AC-24, AC-29 | Unattended deny is a superset of template `Bash(` deny, checked on the real files and on generated lists. The deny lists only grow from the Baseline |

Checked at the end of S11: AC-24 by the drift test output (S11-T1); AC-29 by harness_guard and the gate tests (S11-T1); `bash tests/run-all.sh` (S11-T1).

#### S12 Review guide and code owners (AC-23, AC-25, AC-28)

| Task | Name | Scope | Lines (est.) | AC | Properties |
|---|---|---|---|---|---|
| S12-T1 | Review guide | `template/REVIEW.md`, 25 lines or fewer. It says what failure means here, asks for a file and line as evidence, skips what CI already checks (names the jobs), and caps nits at five. `code-reviewer.md` gets one line telling it to apply `REVIEW.md` and drops any line that repeats it. `template_test` checks the four elements and the length. Add rows | 80 | AC-25, AC-28 | n/a: prose. Example checks only |
| S12-T2 | Code owners | `template/.github/CODEOWNERS`, copy-if-missing, with a placeholder handle (`@your-github-handle`). The Merge gate steps tell the owner to replace it. This repo's own `.github/CODEOWNERS` is written in this task with `@bconolly` (D-7). The upgrade never overwrites it, because the file is copy-if-missing. It lists hooks, settings, agents, skills, workflows, `.github/scripts/`, `docs/plan/APPROVED`, the test folders, `REVIEW.md` and `CLAUDE.md`. Its header links to the Merge gate section and says no review is required. Drift test: every protected-path class and every test-path class has a CODEOWNERS line. Add rows | 120 | AC-23, AC-25 | Every path that `PROTECTED` matches in the template file list is covered by some CODEOWNERS pattern (checked over the real file list) |

Checked at the end of S12: AC-23 by the drift test (S12-T2) and the Merge gate steps from S10-T5, which S12-T2 links; AC-25 by the template_test checks (S12-T1) and the CODEOWNERS line (S12-T2); `bash tests/run-all.sh` (S12-T2).

#### S13 Cloud Stop hook (AC-26, AC-29)

| Task | Name | Scope | Lines (est.) | AC | Properties |
|---|---|---|---|---|---|
| S13-T1 | Retry counter | `next_tries` in `template/.claude/hooks/cloud-check.sh` (main guard so tests can source it). Counter store with a private folder, refusal of links, and atomic writes. `tests/cloud_check_test.sh` part 1 | 150 | AC-26 | A pass always resets to 0 with `pass`. A fail raises the count by 1. The verdict is `retry` while count is 3 or less, then `gave-up`. A fail never yields `pass`. Any input, including garbage, ends in a legal state. A linked counter folder is refused |
| S13-T2 | Hook and wiring | The rest of `cloud-check.sh`: `CLAUDE_CODE_REMOTE` gate, base from `git merge-base HEAD origin/HEAD` (falling back to `origin/main` then `origin/master`), a call to `.github/scripts/check.sh`, and the exit codes and messages from the contract. Add a third `Stop` entry to `template/.claude/settings.json`. `template_test` checks that all three Stop hooks are wired. Add the hook to gate-tests and harness rows | 180 | AC-26, AC-29 | Never prints a success message. Exit code is always 0 or 2. Stderr has plain characters only, at most 200 per line |
| S13-T3 | Fresh-clone proof | `tests/cloud_check_test.sh` part 2: `git clone` a fixture repo into a temp folder. Without the variable: exit 0 and no output. With it: exit 0 on a clean clone; exit 2 after a commit that weakens a test (per D-4), with the FAIL line shown; after the cap, exit 0 with "still failing". The existing `review-check.sh` and `progress-check.sh` hook tests still pass. The test prints the transcript, which is the proof | 200 | AC-26 | Same as S13-T1, run end to end through the clone |

Checked at the end of S13: AC-26 by the `tests/cloud_check_test.sh` transcript (S13-T3); AC-29 by the gate tests and harness_guard (S13-T2); `bash tests/run-all.sh` (S13-T3). A real cloud session run is optional evidence for the owner and is not needed to pass.

#### S14 Slim CLAUDE.md and upgrade reach (AC-27, AC-30, AC-31)

| Task | Name | Scope | Lines (est.) | AC | Properties |
|---|---|---|---|---|---|
| S14-T1 | Upgrade spike | `docs/spikes/s14-claude-md-upgrade.md`: run `install.sh --upgrade` and `install.ps1 -Upgrade` on a temp project whose base has a line the new template drops, and record exactly what each prints. If neither prints a note, stop and ask the owner before S14-T4 (D-5) | 40 | AC-27, AC-30 | n/a: research note |
| S14-T2 | Rule ledger | `docs/plan/claude-md-rules.md` lists every line of the current `template/CLAUDE.md` as kept (with why), moved (with the deny rule, hook or CI job that enforces it and its test name) or removed because Claude Code already shows it (agent and skill descriptions). The owner reviews the ledger before S14-T3 | 90 | AC-27 | n/a: record |
| S14-T3 | Slimmed CLAUDE.md | Rewrite `template/CLAUDE.md` from the ledger. Each kept rule carries its why. The Project section is unchanged. Retarget `template_test.sh:73,306,742` to where the knowledge now lives (agent and skill files) with the same number of checks, and lower `CLAUDE_MD_LIMIT` to the new size, which is stricter. Add a `template_test` check that every moved rule named in the ledger has its enforcing file present. Add rows | 150 | AC-27, AC-29 | Every ledger "moved" row names an existing enforcing file and test (checked over the ledger) |
| S14-T4 | Upgrade guidance and deferred note | `docs/installer.md` says which old lines the owner deletes by hand after upgrading, including in root `CLAUDE.md`, which Claude may not edit. A paired install check (bash and pwsh) covers "upgrade from the old base keeps owner lines and prints the note". Add an "Open questions (not findings)" section to `docs/plan/deferred.md` recording relayed owner answers through a Projects coordinator as not built and stating that only the owner's own message counts | 150 | AC-27, AC-30, AC-31 | The upgrade never removes an owner line (existing merge property, re-run on the slimmed template) |
| S14-T5 | Root upgrade proof | `tests/root_upgrade_test.sh`: clone this repo's HEAD into a temp folder and run `install.sh --upgrade --no-commit` on it. Assert that `check.yml`, `.github/scripts/check.sh`, `check-patterns.sh`, `CODEOWNERS`, `REVIEW.md`, `cloud-check.sh` and the new deny entries are present, then run `tests/run-all.sh` in the clone. Add to `run-all.sh` and harness rows | 120 | AC-30 | n/a: one end-to-end example |

Checked at the end of S14: AC-27 by the ledger (S14-T2) and template_test (S14-T3); AC-30 by the root upgrade transcript (S14-T5) and the paired install checks (S14-T4); AC-31 by the deferred.md section (S14-T4); AC-29 by harness_guard (S14-T3); `bash tests/run-all.sh` (S14-T5).

#### AC coverage

| AC | Tasks |
|---|---|
| AC-22 | S10-T2, T3, T4, T5 |
| AC-23 | S12-T2, S10-T5 (steps) |
| AC-24 | S11-T1 |
| AC-25 | S12-T1, S12-T2 |
| AC-26 | S13-T1, T2, T3 |
| AC-27 | S14-T1, T2, T3, T4 |
| AC-28 | S10-T1, S12-T1, native-feature table |
| AC-29 | S10-T2, T3, T5, S11-T1, S13-T2, S14-T3 |
| AC-30 | S10-T4, S14-T1, T4, T5 |
| AC-31 | S14-T4 |

### CI and deploy

- Not deployed.
- This repo's CI: `.github/workflows/test.yml` is unchanged. It runs `harness_guard_test.sh` and `run-all.sh`, which pick up every new test. The `check` job reaches this repo only through the owner's root upgrade (`.github/workflows/check.yml` is copied from the template). The pull request that first adds it does not run it, because `pull_request_target` uses the default branch's workflow.
- Installed projects: `check.yml` is stack-independent and sits beside the Rust-only `ci.yml`. The owner makes `check` a required status check (Merge gate steps).
- This repo touches protected paths in most pull requests (`template/.claude/` matches `PROTECTED`), so its `check` job will often be red, and the owner merges with bypass after reading the FAIL line (D-3).

### Cost estimate

| Item | Figure | Source |
|---|---|---|
| Model spend added by `check.sh`, `cloud-check.sh` or CI | none: they make no model calls | the design above |
| Extra Claude turns from the Stop hook | at most 3 extra turns each time a cloud session tries to stop while the check is failing. Cost per turn is unknown | cap set in S13-T1. Turn cost: unknown |
| GitHub Actions minutes for `check` | This repo is public (owner, 20/12/2026). GitHub billing docs say standard hosted runners are free for public repositories; S10-T1 quotes the page. Run time is unknown until the first run. Minutes for installed private projects depend on their plan: unknown | GitHub docs, "About billing for GitHub Actions" (to be quoted in S10-T1) |
| Branch protection or rulesets | available for this public repo. Private installed projects need a paid plan (the owner is on Pro or Max per owner, 20/12/2026). Price unknown | GitHub docs, "About protected branches" (availability by plan), to be quoted in S10-T1 |
| Claude Code cloud sessions | unchanged by this plan. Unknown | n/a |

### Decisions

The owner answered in chat on 20/12/2026, relayed by the coordinator. Quoted option labels are the owner's.

- D-1: the check script lives at `.github/scripts/check.sh` (the recommended option). AC-22 in `docs/plan/ux.md` is updated to match.
- D-2: "pull_request_target (Recommended)". The design never checks out or runs pull request code. Only the default branch is checked out, and the PR head comes in as git objects that the default branch's `check.sh` reads (S10-T4).
- D-3: "You merge with admin bypass (Recommended)". The Merge gate docs (S10-T5) describe the bypass. This repo will use it on most pull requests.
- D-4: "A weakened test (Recommended)". The Stop hook runs the same `check.sh` as CI and runs no test command.
- D-5: "You delete them by hand (Recommended)". This still depends on spike S14-T1 confirming the upgrade prints a note. If it does not, the owner is asked again before S14-T4.
- D-6: "Deny force, mirror and delete pushes only (Recommended)". A plain `git push` stays allowed in the template (S11-T1).
- D-7: "@bconolly in this repo". The template ships a placeholder handle, and this repo's own `.github/CODEOWNERS` uses `@bconolly` (S12-T2). The repo is public and the owner is on Pro or Max, so branch rules are available. The `check` job only advises until the owner turns them on.

### OPEN QUESTIONS

None.

# Deferred fixes (S15) architecture

One slice that closes the 38 deferred rows the owner chose on 22/12/2026, and 4 rows found while building it. Tasks, files, row ids and proof are in `docs/plan/plan.md`, "Deferred fixes (S15) tasks"; this section holds only the design. No new domain, tier, port, data store, event, dependency or lifecycle. CI workflows and deployment are unchanged. Added model cost: none, because nothing here calls a model.

### S15 deny rules

A rule that covers every short-flag cluster is not safe for `git push`: with `*` matching any text, `git push -*f*` would also block `git push -u origin feature`, which D-6 keeps allowed. So push clusters are listed one by one. `git clean` can take the broad rule, because the worst case is a blocked dry run. Whether the native syntax can express a set of letters is unknown; S15-T1 looks it up.

| Command | Rules added to both lists |
|---|---|
| Push, forced | `Bash(git push -uf *)`, `Bash(git push -fu *)`, `Bash(git push * -uf*)`, `Bash(git push * -fu*)` |
| Push, prune | `Bash(git push --prune*)`, `Bash(git push * --prune*)` |
| Clean | `Bash(git clean -*f*)`, which covers `-dxf`, `-d -f` and `-n -f` |
| Branch delete | `Bash(git branch * -D*)`, `Bash(git branch -df *)`, `Bash(git branch -fd *)`, `Bash(git branch -d -f *)`, `Bash(git branch --force *)`, `Bash(git branch * --force*)`. The `--force` rules also stop a forced branch move, which can lose commits too |
| Checkout | `Bash(git checkout -f *)`, `Bash(git checkout --force *)`, `Bash(git checkout . *)` |
| Switch | `Bash(git switch -f *)`, `Bash(git switch --force *)`, `Bash(git switch --discard-changes *)` |

- Closed by documentation, not rules: other clusters such as `git push -vf`, a path or branch before the flag (`git clean src -f`, `git branch x -d -f`), `git checkout <ref> -- <file>`, `git checkout -B`, `git switch -C`, and `gh api` merge or delete calls (D-8). The set of spellings has no end, the rules are text matches, and the sandbox and the branch rule are the real fence. The one gap list is in `template/docs/bash-sandbox.md`.
- The glob helper in the test is a model of Claude Code's matcher, built from the quoted docs. It does not run the real matcher, and the test name says so.
- `Bash(gh pr merge *)` stays in the unattended list. Removing it would break the text comparison in the drift test, so a README line explains it.

### S15 Stop hook

- **Base copy.** The two scripts come from the merge-base commit that the hook already finds. `check.sh` loads `check-patterns.sh` from its own folder, so both files are copied out together.
- **No fourth git wrapper.** The hook uses only `git merge-base` and `git cat-file blob`. These run no hooks, diff drivers or text conversion, so the two environment variables that switch off replace refs and grafts are enough. Merging the three existing wrappers stays open (S10-T3-sec-4).
- **Filter.** The hook keeps its own line filter, because sourcing a script from an older base into the hook would run unknown code there. A drift check compares it with `clean()` byte by byte, the same approach as the deny-list drift test.
- **Time limit.** The limit is in the hook, not the settings `timeout` field, so the user sees the existing "could not run" note and a test can prove it. 120 seconds is a chosen margin, not a measurement; the real run time on a large diff is unknown. A timeout never blocks, and CI still runs the check.
- **Limits that stay.** A branch whose base has no `check.sh` gets the "was not run" note. A session can move its own local `origin/main` ref, and moving `origin/HEAD` or `origin/master`, or changing other local history the merge base is worked out from, has the same effect, so the hook stays advisory and CI is the gate (D-9).

### S15 subfolder projects

- **Cause.** `git diff` prints paths from the repo root, but `check.sh` runs git inside the project folder. The line-count lookup then finds nothing, which counts as "shortened", and the anchored `^docs/plan/` part of `PROTECTED` never matches `pkg/app/docs/plan/plan.md`.
- **Fix.** `init_checks` sets `prefix` once from `git rev-parse --show-prefix` (empty at the repo root). `check_tests` uses the pathspec `:(top,literal)<path>`. `check_protected` tests the path as printed and again with `prefix` removed. `PROTECTED` is not loosened or unanchored, because a test in `check_patterns_test.sh` fixes its reach under `docs/plan`. `pr_check_main` declares `prefix` local.
- **Not `git diff --relative`.** It is a smaller edit, but it drops every change outside the project from the check, including the repo root's `.claude/`, `.github/` and `CLAUDE.md`. That choice is D-10.
- **Scope today, and kept.** Deleted and shortened tests, protected files and symlinks are judged across the whole repo. The scan for skip markers and lost assertions already covers only the project folder. So a sibling project's weakened test can block this project's Stop hook, up to the retry cap.
- **Unattended runner.** Not affected: `run.sh` refuses a project that is not the top of its repo, so `prefix` is empty there.
- **When it takes effect.** The Stop hook runs the base commit's `check.sh`, so a subfolder project gets the fix only once the upgraded script is on its base branch.
- **CI for a subfolder install.** GitHub loads workflows only from the repo root's `.github/workflows/`, so the installed `pkg/app/.github/workflows/check.yml` does not run and there is no `check` job from it. Copying that file to the root is not enough: it calls `.github/scripts/check.sh` from the root and passes no `--project`, so that project's plan and approval files would not be matched. Whether GitHub applies a `CODEOWNERS` file in a subfolder is unknown here. `security-checks.md` says the first two points and that running the check from a root workflow has not been tested. Building such a workflow is not in this task (D-11).

### S15 record edits

All in S15-T6. "Row" means the table row with that boundary name in `docs/plan/security.md`.

| Record | Edit | Closes |
|---|---|---|
| Row "pull request content to the CI `check` job", and the two places in this file that say "base branch's workflow" | GitHub runs the default branch's workflow | S10-T1-sec-4 |
| Row "harness text changes to deny rules and sandbox" (it appears twice) | In the first copy, add: when tasks share a base, a commit goes to the row whose recorded head holds it; a clean merge is skipped when git's own merge gives the same file; residuals are a forged head and an edit moved by rename detection. The second copy's mitigation cell then points to the first, so the text has one home | S10-fix1-sec-1, S10-fix3-sec-5 |
| Row "`check.sh` output to Claude" | Say the filter removes control characters and limits length. Plain words in a file name can still reach Claude | S13-T2-sec-7 |
| Row "agent to the Stop hook retry counter" | Add: two session ids that clean to the same 64 characters share one counter; negligible for UUID ids. Documentation only, because refusing such ids would change a tested rule for no real gain | S13-T1-sec-4 |
| Row "slimmed CLAUDE.md to agent behaviour" | Say the check proves that the enforcer and test name exist, not that the test exercises the rule. Add the trade-off in ledger row 29, accepted by the owner (card, 22/12/2026, "Yes, I accept it (Recommended)"): "security-reviewer reviews every change" now lives only in agent and skill text | S14-T3-sec-3, S14-T3-sec-5 |
| No edit | The "old base:" checks from S14-T4 already use all of the old Agents section, in both test files (`tests/fixtures/claude-md-old-base.md`), so no new fixture is needed | S14-T3-sec-4 |
| `docs/harness-changes.md`, the S10-T2 "Review fix" row | Add to its reason that the edited line is in `template/.github/scripts/check-patterns.sh`. The Item stays, because the guard reads it | S10-T2-sec-6 |
| Status of the ten "Trustworthy runs" rows | Mark mitigated, naming the passing check and keeping any accepted residual. "Agent session to merge on GitHub" stays open until the owner confirms the branch rule (S14-fix2-sec-2) | S15-T2-sec-3 (the irreversible-commands row); the rest are a scope item |
| Row "agent session to the check scripts the Stop hook runs" | Mark mitigated, naming the passing `tests/cloud_check_test.sh` check, and replace "residual not yet accepted" with the D-9 acceptance (card, 22/12/2026) | S15-T3-sec-2 |
| D-9 in this file, "Limits that stay" above, and the residual in the same row | Say that moving `origin/HEAD` or `origin/master`, or changing other local history the merge base is worked out from, has the same effect as moving `origin/main`. Keep the card quote unchanged and say the card named only `origin/main` | S15-T3-sec-3 |
| Row "subfolder project to `check.sh` verdicts" | Mark mitigated only after S15-T7 passes, naming its check. The missing CI gate follows the owner's answer to D-11 | scope item |

### S15 decisions

- D-8 (decided by card, 22/12/2026, "List as a gap (Recommended)"): `gh api` merge and delete calls are listed as a gap, not denied. `api.github.com` is not on the template's sandbox allowlist, so a local session has to ask first. That allowlist is not enforced in cloud sessions, where the branch rule is the fence for merges.
- D-9 (accepted by card, 22/12/2026, "Accept (Recommended)"): a session can still mislead the Stop hook by moving its own local `origin/main` ref. The hook is advisory and CI is the gate. Moving `origin/HEAD` or `origin/master`, or changing other local history the merge base is worked out from, has the same effect; the card named only `origin/main`.
- Unknown until S15-T1: how native deny rules treat a `*` in the middle. Rules from S11-T1 already rely on it. If the docs do not confirm it, S15-T2 waits for the owner.

### S15 OPEN QUESTIONS

- D-10 (decided by card, 22/12/2026, "Keep (Recommended)"): `check.sh` keeps judging changes elsewhere in the repo for a subfolder project. A sibling project's change can block this project's Stop hook.
- D-11 (decided by card, 22/12/2026, "Accept and document (Recommended)"): a subfolder install has no CI `check` job; S15-T7 documents it.


## How to run it

n/a

# Capability setup menu and gateway (S16 to S20) architecture

Added 22/12/2026, proposed. AC-38 to AC-50. The full design, slices and open questions are in `docs/plan/architecture-gateway.md`. The sections above are unchanged and still live.

# Faster CI (S21) architecture

Added 22/12/2026. AC-82 to AC-86.

- Baseline: the `bash` job took a median of 1288 s over its last 10 passing runs. In run 51154417456 the slowest suites were `install` 563 s, `root_upgrade` 215 s, `harness_guard` 157 s and `replay` 153 s.
- `tests/run-all.sh` stays the one list of suites. It takes `ARMATURE_SHARD=<i>/<n>` and assigns suites to shards from measured weights, with a default weight for a suite that has none, so a new suite always lands in one shard. Weights affect balance only, never whether a suite runs.
- `tests/install_test.sh` takes `ARMATURE_INSTALL_PART=1` or `2`, cut at the "a replaced or kept settings.json" section (about 299 s and 264 s). Helpers and constants used by both parts move above the cut. The file is not moved or re-indented, so the diff stays small.
- `test.yml`: a new `suites` job runs 4 shards with `fail-fast: false`. The `bash` job keeps the direct guard step, which `tests/ci_test.sh` requires. The shards skip the repeat of `harness_guard` with an exact `ARMATURE_SKIP_GUARD=1`. `harness_guard` stays in the suite list, so a local full run is unchanged.
- Separate runners rather than parallel suites on one runner, so timing-sensitive suites do not compete for the same cores.
- `cancel-in-progress` becomes true for pull requests only. The Windows jobs run one PowerShell version per matrix entry.

# Second feature (P1 rest and P2) architecture

Background: `docs/plan/second-feature-proposal.md`. Decisions (owner, 22/12/2026, msg: "Approved"):

- D-1: line 4 of an item's marker holds the branch name. The gate uses it when the branch is not `item/<id>`, and exactly one item must match.
- D-2: a feature closes before merge, in the same pull request.
- D-3: built before S17. This repo keeps its single plan until S17 to S20 are finished or moved.
- D-4 (owner, 23/12/2026, msg: "You copy them, after my yes (Recommended)"): one-off exception to the rule that the session never edits root `.claude/`. In P1-T6 the main session copies `item-dir.sh`, `plan-gate.sh`, `progress-check.sh` and `review-check.sh` from the template, only after both reviews and the owner's acceptance of those versions.

- **One resolver.** `.claude/hooks/item-dir.sh` prints the plan folder for the current branch: `docs/plan` with no `items/` folder, else `docs/plan/items/<id>`. The gate, both Stop hooks and every skill call it. Nothing else parses a branch name. It also refuses links in the path (AC-100).
- **A feature's design stays in its folder.** `items/<id>/` holds the feature's own `intent.md`, `ux.md`, `architecture.md`, `security.md` and `plan.md`, each describing only what changes. The shared files change only at close, so planning one feature never blocks another. AC-20 stays as it is.
- **Closing a feature.** A new `close-feature` skill runs on the feature's branch after its last slice, before the pull request merges:
  1. Check that every task is `done` and every slice has a judge pass, an owner acceptance or an owner skip.
  2. Ask the owner to drop each open deferred finding or carry it to the root `deferred.md`.
  3. Fold the feature's changes into the shared `intent.md`, `ux.md`, `architecture.md` and `security.md`, written as the app is now, not as history. Prefix folded criteria with the item id.
  4. Move the folder to `docs/plan/archive/<id>/`.
  5. Show the owner the shared-file diff and ask for a yes. Only then write the root marker.
  6. Run `close-check.sh`.
- **First feature on an existing project.** `intent-interview` offers "new feature" when a plan is approved. If the root plan has unfinished tasks it stops and lists them. Otherwise it archives the root plan, creates the first item and asks for the root marker to be approved in its new form.
- **Two features closing together.** The second one merges main, folds its changes in again and asks for the root approval again. It never picks one side of a marker conflict.

# Shared brain (S30) architecture

Added 22/12/2026, changed to a pattern on 23/12/2026 and approved the same day. AC-71 to AC-81 and AC-96. See `docs/plan/architecture-shared-brain.md`.

# Checks that cannot be fooled (S22) architecture

Added 23/12/2026, approved the same day (card "Approve S22"). AC-87 to AC-95.

The slice closes review notes about guards that can pass when they should fail. It covers 35 rows of `docs/plan/deferred.md`: 31 need work, 3 are already covered and 1 needs an owner decision. It adds no app, data store, event, dependency or trust boundary. How to run it: n/a (test and script changes; proof is the suite output and the pull request's CI run).

### S22 design

- **Pin, do not blocklist.** The whole of `test.yml` and the whole of `check.yml` are compared line by line with their expected text (D-S22-6). A job pinned on its own can be hidden inside text that an unpinned job leaves open. A tab, quoted key, escape or extra step is then refused whatever GitHub makes of it, so nobody has to find out whether GitHub accepts tabs. The existing blocklist checks stay.
- **Clean merges (`mechanical_merge`).** Merge only the file in question, by its path: take its blob from both parents and their merge base, run `git merge-file`, and skip the merge only when that exits 0 and gives the merged commit's bytes. The file's mode must also equal the clean merge of the three modes. A side with no such file, more than one merge base, or any failed read means "not clean". That is the rule for merges up to the cutoff; for later merges see D-S22-4, where a one-sided add or delete, or a result that is clean against every merge base, is clean. After the cutoff, commits are also read with full history, so a merge cannot hide an ordinary commit behind it. This replaces `git merge-tree`, which merges whole trees and follows renames.
- **Unusual file names.** `tasks_unrecorded` reads names NUL-separated and with `--no-renames`.
- **Commit ownership (`task_of`).** When rows share a base, rank them: recorded head holds the commit, then no usable head, then head excludes the commit. The first row still wins an equal rank. An uncommitted edit never belongs to a row whose recorded head is in this history.
- **`check-patterns.sh` becomes per-task from a cutoff.** The cutoff is `f797c6528b28ac37e5678a1cf6ccfee4a5e9f33b` (`origin/main` on 23/12/2026). Only commits in `<cutoff>..HEAD` need a row from their own task, so 4213f59, f110b8c and f910ef3 are never attributed if they are ancestors of the cutoff. The guard fails if the cutoff is missing from the clone or is not an ancestor of HEAD. The path also stays in `HARNESS_PATHS`, so the existing row since the Baseline is still required.
- **Hidden line breaks.** The new class (CR not followed by LF, U+0085, U+2028, U+2029) applies only under `.github/` and `.claude/`. It does not apply to every strict path, because strict files are scanned even when binary and an image under `docs/plan/` can contain a bare CR byte. Under those two folders a binary file is skipped for this class only, unless it is `.yml` or `.yaml`.

One home for each shared piece:

| Piece | Home | First task |
|---|---|---|
| `absent`: true only when grep exits 1 | `tests/ci_test.sh` | S22-T3 |
| `edit_refused`: edit a file, require that it changed, require refusal | `tests/ci_test.sh` | S22-T3 |
| `ra_without <names>`: every suite except the named ones ran once | `tests/ci_test.sh` | S22-T3 |
| `job_is <file> <job> <expected>`: exact job text | `tests/ci_test.sh` | S22-T4 |

### S22 checked on 23/12/2026

Run by the main session with git 2.43.0 on this repo's history since the Baseline (18 merge and file pairs that the guard looks at):

- `git -c merge.renames=false merge-tree` and `git merge-tree -X no-renames` still moved an edit into the renamed file. So the gap in S10-fix3-sec-1 is real, and neither option closes it.
- 17 of the 18 pairs have a non-zero `merge-tree` exit, mostly because another file conflicted. So requiring exit 0 from it would flag clean merges.
- The one-file merge gives the same skip or count answer as today's guard for all 18 pairs, and counts the rename fixture as a change.
- 4213f59, f110b8c and f910ef3 are ancestors of the cutoff. No commit after the cutoff changes `check-patterns.sh`. No file under `tests/` was renamed since the Baseline.
- All 18 pairs pass the mode comparison.
- `git log -z --name-only --format='C %H'` puts a newline before the first name of an ordinary commit, but a NUL before the first name of a merge. So S22-T1 lists the commits first, then reads each commit's names with `-z`.
- The new ranking gives the same owner as today's `task_of` for all 239 commits since the Baseline that touch the guarded paths, and for an uncommitted edit.
- If a commit fails a new rule while a task is built, report the commit and its files. Add a reasoned late row only if the change is real; otherwise ask the owner.

### S22 acceptance criteria

- AC-87: The guard fails, naming the task and the file, when a gate test file changes in a merge in a way a clean merge of that file would not, by a mode change, through a rename, or under a name with special characters, and that task has no reasoned row.
- AC-88: When tasks share a base, a commit goes to the task whose recorded head holds it, then to a task with no usable head. An uncommitted edit never goes to a finished task. A later change to `check-patterns.sh` needs a reasoned row from its own task.
- AC-89: Any added, removed, reordered or respelled line in `test.yml` or `check.yml` fails the CI suite. Comments and blank lines are the only exception.
- AC-90: A workflow check that looks for forbidden text fails when its search cannot run, for example on an unreadable file.
- AC-91: After the `check.yml` steps run in the test, neither the token nor its base64 form is in the output, apart from the one mask line, and the clone's git config holds no auth header.
- AC-92: The suite fails when `PROTECTED` gains a class that no sample path covers, and when part 2 of the installer suite uses a function defined only in part 1.
- AC-93: The hidden character check reports a lone CR, U+0085, U+2028 and U+2029 in files under `.github/` and `.claude/`. Windows line endings and images there still pass.
- AC-94: No existing check is removed or weakened. A check that is only renamed is listed with its old and new name in `docs/harness-changes.md`.
- AC-95: On the pull request's own CI run the slowest shard finishes in under 8 minutes.

### S22 tasks, in build order

Line counts are estimates. Every task that changes a gate test file also adds its own row to `docs/harness-changes.md`.

| Task | Name | AC ids | Files | Lines | Properties | Rows closed |
|---|---|---|---|---|---|---|
| S22-T1 | Merges and file names in the guard | AC-87, AC-94 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` | 170 | For generated two-parent merges, the skip applies only when the file's mode and bytes equal a clean three-way merge of that one path | S10-fix3-code-1, S10-fix3-code-2, S10-fix3-sec-1, S10-fix3-sec-2, S10-fix3-sec-3, S10-fix3-sec-4, S10-fix3-sec-6, S10-fix3-sec-7 |
| S22-T2 | Who owns a commit | AC-88, AC-94 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` (also row 25), `docs/plan/security.md` (row at line 54) | 150 | For generated rows on one base, in any order, the winner has the best rank, and an uncommitted edit never goes to a row with a head in history | S1-fix8-code-6, S10-fix1-code-1, S10-fix1-sec-2, S10-fix1-sec-3, S10-T5-code-3, S10-T5-sec-3 |
| S22-T3 | Shared helpers for the CI checks | AC-90, AC-92, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md` | 200 | `absent` is true only for grep exit 1, over generated text, patterns and missing files | S8.5-T1-code-5, S21-T1-sec-3, S21-T2-code-3, S21-T3-code-1 |
| S22-T4 | Exact test.yml | AC-89, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md` | 180 | The existing decoy sweep, run over every line of the `bash` and `fsm` jobs, is refused exactly when it changes what runs | S8.3-T1-sec-3, S8.3-T1-sec-4, S8.3-T1-sec-5, S8.4-T1-sec-1, S8.4-T1-sec-4, S15-T5-sec-1, S21-T2-code-1, S21-T2-sec-2, S21-merge1-code-1 |
| S22-T5 | Exact check.yml and token tests | AC-89, AC-91, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md` | 120 | The same decoy sweep over every line of `check.yml` | S10-T4-code-4, S10-T4-sec-5 |
| S22-T6 | Every protected class has a sample | AC-92, AC-94 | `tests/check_patterns_test.sh` | 60 | Every top-level alternative in `PROTECTED` matches at least one sample; an added random class with no sample is refused | S12-T2-sec-6 |
| S22-T7 | Hidden line breaks **[owner]** | AC-93, AC-94, AC-95 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` | 80 | For generated text, a lone CR, U+0085, U+2028 or U+2029 is reported in a `.github/` file, and the same text with only LF or CRLF is not | S8.5-T1-sec-2 |
| S22-T8 | Shard timings | AC-94, AC-95 | `tests/run-all.sh` (the numbers in `weight()` only), `tests/ci_test.sh` (one check), `docs/harness-changes.md` | 20 | The existing generated shard partitions still run every suite exactly once | S21-T2-code-2 |
| S22-T9 | Five-run shard timings | AC-94, AC-95 | `tests/run-all.sh` (the numbers in `weight()` only), `docs/harness-changes.md` | 20 | The existing generated shard partitions still run every suite exactly once | none |

- S22-T7 is **[owner]** because it changes `template/.github/`, which is installed into other projects. A project with one of these characters in `.github/` or `.claude/` will start to fail its security job after an upgrade. No other task touches `.github/`, `template/.github/`, `.claude/` or `learnings.md`.
- The root copy `.github/scripts/check-hidden-unicode.sh` is not changed. No root workflow runs it, and the lint command uses the template copy. It is refreshed at the next root upgrade.
- S22-T2 also runs `tests/root_upgrade_test.sh`, which runs the guard in a clone with uncommitted files.
- S22-T8 takes its numbers from the pull request's own CI logs. On 23/12/2026 (run on 0f5f80b) the shards took 248, 258, 376 and 423 s; `pr_check` took 83 s against a weight of 43, and `ci` 57 s against 26. Only the split changes, not which suites run.
- S22-T9 takes the mean of five green runs, because `root_upgrade` took 219 to 324 s across them and 251 and 316 s on the same files. With the two-run numbers the slowest shard on pull request 194 took 437 s.
- AC-95 is read from the pull request once every task is in, S22-T9 included. The slowest shard was 322 s for S21 (`docs/evals.md`, 23/12/2026); the effect of S22 is unknown until measured.
- CI and deploy: no workflow changes. Cost: no paid service is used; the change in CI minutes is unknown.

### S22 rows and outcomes

| Row | Outcome |
|---|---|
| S1-fix8-code-6 | Still true. T2 adds the 7 to 40 hex rule to both texts. The behaviour is already tested |
| FIX-1-code-2 | Already covered by FIX-4: the `LIB_OK` marker in `lib_check_ok`, and the check "lib_check_ok fails for a helper that exits 0 before any count is checked" |
| S8.1-T5-sec-1 | Already covered by S8.2-T3: `lock-files.txt` is in `PER_TASK`, with the check "tasks_unrecorded reports a task that changed lock-files.txt when only an earlier task has a row for it". Listed twice in `deferred.md`, once as fixed |
| S10-fix1-code-1 | Still true. T2 ranks the rows |
| S10-fix1-sec-2 | Still true, local only. T2 |
| S10-fix1-sec-3 | Still true. T2 adds the test |
| S10-fix3-code-1 | Still true. T1 adds an uncommitted edit at a clean merge and a three-parent merge |
| S10-fix3-code-2 | Still true. T1 uses the one-file merge's own exit status |
| S10-fix3-sec-1 | Confirmed on 23/12/2026 with a rename fixture. T1 |
| S10-fix3-sec-2 | Duplicate of S10-fix3-code-2. T1 |
| S10-fix3-sec-3 | Still true. T1 compares the mode too |
| S10-fix3-sec-4 | Still true. T1 refuses a missing side |
| S10-fix3-sec-6 | Still true. T1 |
| S10-fix3-sec-7 | Still true. T1 |
| S10-T5-code-3 | Still true. T2 uses the cutoff |
| S10-T5-sec-3 | Duplicate of S10-T5-code-3. T2 |
| S12-T2-sec-6 | Still true. T6 |
| S8.1-T6-sec-4 | Already covered by S8.2-T3: `Skip` in `tests/install.tests.ps1` (line 8) counts a failure off Windows. Listed twice in `deferred.md`, once as fixed. One skip bypasses it: the unreadable-parent checks when run as root with no `CI` variable |
| S8.3-T1-sec-3 | Still true for `bash`, `fsm` and `check.yml`; the other checked jobs refuse tabs already. T4 pins the jobs, T5 pins `check.yml` |
| S8.3-T1-sec-4 | Still true. T4 counts a run line only on the step line or at step-key indent |
| S8.3-T1-sec-5 | Still true. T4 renames the fixture and adds one that is what the old name says |
| S8.4-T1-sec-1 | Still true of `pr_plain`, but the real `test.yml` is protected by the exact top-level check `top_ok`. T4 adds refused variants for the three spellings |
| S8.4-T1-sec-4 | Still true. T4 refuses an expression opener or a backslash in those values |
| S8.5-T1-code-5 | Still true. T3 |
| S8.5-T1-sec-2 | Still true. T7 |
| S10-T4-code-4 | Still true. T5 |
| S10-T4-sec-5 | Still true. T5 |
| S10-T4-sec-6 | Dropped by the owner, D-S22-1 below |
| S15-T5-sec-1 | Covered on the real file by `repeats_ok` (S21-T2), still true of `fsm_job_ok`. T4 closes it with S21-merge1-code-1 |
| S21-T1-sec-3 | Still true. T3 makes `parts_shape` refuse it. The four functions defined in part 1 today are used only there |
| S21-T2-code-1 | Still true. T4 |
| S21-T2-code-3 | Still true. T3 |
| S21-T2-sec-2 | Duplicate of S21-T2-code-1. T4 |
| S21-T3-code-1 | Still true, and `fsm_refused` is a further copy. T3 |
| S21-merge1-code-1 | Still true. T4 corrects both check names and calls `unskippable` |

### S22 decisions (owner, 23/12/2026)

- D-S22-1: `check.yml` keeps passing the auth header as it does now. Card: "Drop S10-T4-sec-6 (Recommended)".
- D-S22-2: S22-T7 makes the installed hidden character check stricter, for `.github/` and `.claude/` only. Card: "Approve stricter check (Recommended)".
- D-S22-3: `check-patterns.sh` becomes per-task from the cutoff commit. Older commits keep the one row they have. Card: "Approve S22".
- D-S22-4: a merge after the cutoff commit that drops one side's change to a gate test file or per-task path is also reported, even when the result equals the other parent. Merges up to the cutoff keep the rules they had, so f312279 and fe31963, which kept main's version, are not re-judged. Measured on 23/12/2026: applied to all 124 merges since the Baseline, those two are the only ones this rule adds. Card: "Start from today's main (Recommended)".
- D-S22-5: S22-T8 is added to update the shard timings, after S22-T7. Card: "Add it to S22 (Recommended)".
- D-S22-6: S22-T4 pins the whole of `test.yml`, not only the `bash`, `fsm` and `pwsh` jobs. A change to `test.yml` then needs a matching change in `tests/ci_test.sh` in the same commit. Card: "Check the whole file (Recommended)".
- D-S22-7: S22-T8 may change the check that the two install parts land in different shards. It named shards 1 and 2; now each part must run in exactly one shard, and not the same one. Card: "Allow the test change (Recommended)".
- D-S22-8: S22-T9 bases the shard timings on five CI runs instead of two. Card: "Add S22-T9, five-run numbers (Recommended)".

## Honest safeguards and headers (S31 to S34) architecture

- **One installer.** `install.sh` holds all the logic. `install.ps1` finds WSL2, converts the path and passes arguments as a list, never as a joined command string.
- **Security checks for every stack.** The `security` and `commit-size` jobs move from the template's `ci.yml` to `security.yml`, unchanged. `security.yml` joins the files an upgrade can replace.
- **Capability upgrades.** The installer records a sha256 for each file it writes. A match on disk means the owner never edited it, so it can be replaced.
- **Headers.** `scripts/check-headers.py` holds the only list of exempt files. The ratchet and the check use one definition of a valid header.

### Header rule

The header is the first thing in the file, after a `#!` line if there is one. It uses the file's own comment marker: plain `---` in Markdown, `# ---` in shell, Python, PowerShell, YAML and TOML, `// ---` in Rust and TypeScript, `-- ---` in SQL.

    #!/usr/bin/env bash
    # ---
    # name: cloud-check
    # description: Stop hook. In cloud sessions, runs the base branch's copy of check.sh and asks for a fix up to three times.
    # ---

Exempt, listed in one place in the check:
- Formats with no comments: JSON, JSONL, CSV, images.
- Generated or exact-content files: lock files, hash manifests, test fixtures, `docs/plan/APPROVED`, empty placeholders.
- HTML, CSS and SVG assets, `LICENSE` and `.env` files.
- The vendored `security-audit` skill, which must not be edited here.
- The files in D-2, if accepted.

The comment ratchet stops counting a valid header of up to 6 lines. Without that change every new header fails it. The description replaces an opening comment that says the same thing. Limits and security notes stay.

## Deferred list (S33 follow-up and S35) architecture

- **No new part.** Each fix goes in the file that already holds the rule. Where a rule has two copies, one is removed, or a test compares them when both must exist (an installed script cannot read the factory).
- **Kept files.** `uninstall` saves a record of the files it kept instead of deleting the record.
- **Refused or failed.** `cap.sh` keeps its warning on every non-zero exit. There is no special code for a refusal.
- **Locked `srt`.** `setup-ci.sh` installs from a lock file with hashes. It lists the packages used today.

# Hidden character check and workflow pins (S23) architecture

Added 23/12/2026, approved the same day (card "Approve S23 (Recommended)"). AC-131 to AC-137. The slice closes 13 rows of `docs/plan/deferred.md` and one false alarm found while planning. It adds no app, data store, event, dependency or trust boundary. How to run it: n/a (script and test changes; proof is the suite output and the pull request's CI run).

### S23 design

- **Encoding.** A file with a `working-tree-encoding` attribute is read twice, from git's index and from the checkout, and a hidden character in either is reported. Each can hold one that the other does not. The attribute is read from the index too, because `.gitattributes` can encode itself. The checkout is scanned with NUL bytes and any byte order mark removed, and the encoding's name never turns a rule off.
- **Stray bytes.** `replace_stray_bytes` runs on every line that is scanned. Outside instruction files, a file is skipped only when Perl counts it as binary and it has a NUL in its first 8000 bytes.
- **File names.** Every message that prints a name escapes control characters in it.
- **Submodules.** A run with no file list prints one line for each submodule under `.github/` or `.claude/`. It does not change the exit code.
- **Images and PDFs.** One rule, `is_pdf` made wider: the name and the first bytes must agree on PNG, JPEG, GIF, WebP or PDF. Such a file is skipped for every class, judged on the file on disk, unless it has a `working-tree-encoding` attribute. A binary file with any other name is still checked, as now.
- **Leaving a file out.** The guide gives a `git ls-files` command with an exclude for each path, and says to exclude submodules the same way. The test takes the command from the guide.
- **Pins.** `actions_pinned` accepts a line only if the whole line is a plain `uses:` key with `owner/repo@<40 hex>` and an optional comment. Any other line holding `uses`, a `?` key or an escaped key is refused, and so is a file with a CR. The search treats every file as text.
- **Workflow files.** The names in `.github/workflows/` must equal a fixed list. `read_only` runs on every installed workflow, found by folder, so a new one is covered without a test edit.
- **Shared text.** The SBOM order check and the threshold pattern move to `tests/_lib.sh`, one copy each.
- CI and deploy: no workflow changes. Cost: no paid service is used; the change in CI minutes is unknown.

### S23 checked on 23/12/2026

- The same commit was reported (exit 1) with a normal checkout and passed (exit 0) with `working-tree-encoding=UTF-16LE`.
- `\xff` just before U+202E in a `.rs` file passed. With the stray byte rule on every text file it is reported, 300 generated Latin-1 and Windows-1252 files gave no report, and this repository's own result is unchanged.
- A file name holding a newline and an escape code printed both as they are.
- With a submodule, a file list that leaves out one file exits 123, because the submodule is "not a regular file". Leaving out the submodule too exits 0.
- Of 40 real image files, 23 were reported under `.github/`, and the same 23 under `docs/plan/mockups/`, where the `designer` agent saves screenshots. Almost all reports were U+00AD, which is two bytes that occur by chance in compressed data.
- `actions_pinned` passed `uses: a/b@v4 # @<commit>`, a `? uses` key, an escaped key, and an unpinned action after a late NUL byte. It already refused an unpinned action after a CR or a late invalid byte. The new line rule refused all six, and passed all five real workflow files.
- Not known: whether GitHub's workflow parser ends a line at U+0085, U+2028 or U+2029. The check does not depend on it.

### S23 tasks, in build order

| Task id | Name | AC ids | Files | Size (lines) | Properties | Closes |
|---|---|---|---|---|---|---|
| S23-T1 | Hidden characters that slip through **[owner]** | AC-131, AC-132, AC-137 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` | 160 | For generated text with stray bytes before or after it, a bidi control in a text file is always reported; for generated file names, every report is exactly one line | S22-T7-code-4, S22-T7-sec-2, S22-T7-sec-3, S22-T7-sec-4 |
| S23-T2 | Images, and leaving a file out **[owner]** | AC-133, AC-134, AC-137 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` (the check "a PDF is still scanned for the other characters" is replaced by its opposite) | 190 | For generated content, a file is skipped only when both its name and its first bytes say the same image type or PDF | S22-T7-code-3, S23-T1-code-4, S23-T1-code-5, S23-T1-sec-5, S23-T1-sec-6, S23-T1-sec-7, S23-T1-sec-8 |
| S23-T3 | Workflow files, permissions and pins | AC-135, AC-136, AC-137 | `tests/_lib.sh`, `tests/ci_test.sh`, `tests/template_test.sh`, `docs/harness-changes.md` | 190 | For generated workflows, `actions_pinned` is true only when there is a `uses` key and the value of every one is a full commit, wherever comments, CRs, NULs and other key spellings are added | S22-T4-sec-4, S22-T4-sec-5, S22-fix1-code-1, S22-fix1-code-2, S22-fix1-code-3, S22-fix1-sec-1, S22-fix1-sec-2, S22-fix1-sec-3 |
| S23-T4 | The seven notes left from S23 **[owner]** | AC-132, AC-137, AC-156, AC-157 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/{_lib,ci_test,template_test,active_security_test,security_checks_test}.sh`, `docs/harness-changes.md` | 170 | For generated workflows with a container image, `actions_pinned` is true only when every image ends in a full digest | S23-T2-sec-7, S23-T2-sec-9, S23-T3-code-5, S23-T3-sec-4, S23-T3-sec-5, S23-T3-sec-6, S23-T3-sec-7 |
| P1-T7-flaky-1 | Delete the flaky Ctrl-C checks | AC-137 | `tests/ask_test.sh`, `docs/harness-changes.md` | 10 | n/a | P1-T7-flaky-1 |

- Pull request #191 (S31 to S35) also changes `tests/ci_test.sh` and `tests/template_test.sh`, and adds an installed workflow in S32-T2. Whichever merges second takes in the other.

### S23 decisions (owner, 23/12/2026)

- D-S23-1: a small S23 holds the 13 notes; the rest of group 4 stays in S31 and S35. Card: "Draft a small S23 here (Recommended)".
- D-S23-2: real images and PDFs are skipped by the hidden character check. Card: "Skip real images and PDFs (Recommended)".
- D-S23-3: S23-T2 replaces the check that a PDF is still scanned for the other characters with its opposite. Card: "Approve S23 (Recommended)".
- D-S23-4: the criteria move from AC-124 to AC-130 to AC-131 to AC-137, because S40 (pull request #195) uses the old numbers. Card: "Renumber S23 (Recommended)".
- D-S23-5: the changes S23-T1 makes to the installed check are accepted, including the two design lines on encoding and stray bytes above. Card: "Accept S23-T1-sec-3 (Recommended)".
- D-S23-6: S23-T2 also fixes the six notes left from S23-T1. Card: "Fix all 6 in S23-T2 (Recommended)".
- D-S23-7: the changes S23-T2 makes to the installed check are accepted. Card: "Accept S23-T2-sec-1 (Recommended)".
- D-S23-8: S23-T4 fixes the seven notes left from S23 before the slice closes. Card: "Fix them in S23 first". File names in the log also show default-ignorable characters escaped. `read_only` moves to `tests/_lib.sh` and replaces the two older searches. Container images need a full digest (AC-156); no workflow uses one today. The forms in AC-157 are accepted without reopening a gap closed in S23-T3.
- D-S23-9: the four checks for a caller that catches Ctrl-C (INT) during a hidden key entry are deleted from `tests/ask_test.sh`, because they failed 1 of 22 runs. Card: "Delete the test". The same checks for TERM and HUP stay, and so do the ones for Ctrl-C with no handler in the reader.
- D-S23-10: the check on `.github/workflows/` also allows an exact copy of a template workflow of the same name, because an upgrade of this repository adds `check.yml`. Any other added file is refused. Built in S23-fix1. Card: "Allow exact template copies (Recommended)".
- D-S23-11: S23-T4 reverses the S23-T3 check that refused a quotation mark in a comment above the permissions block, as AC-157 needs. A quote left open outside a comment is still refused. Card: "Allow quotes in comments (Recommended)".
- D-S23-12: the change S23-T4 makes to the installed check is accepted. Card: "Accept S23-T4-sec-2 (Recommended)".
- D-S23-13: AC-157 has a limit: a comment that mentions `uses` or `permissions` is still refused, because those rules search the whole file. Card: "Approve S23 and S33 joined (Recommended)". S23-fix2 fixes the other comments, after the justicar found AC-157 partly met. Card: "Fix now (Recommended)". Two places accept one, because the real key on that line is still checked in full: `permissions` in a comment at the end of the `permissions:` line, and `uses` in a comment at the end of a pinned `uses:` line. Card: "Correct the sentence (Recommended)".
- D-S23-14: S23 closes with AC-157 partly met. The `uses` rule matches the letters inside a longer word, so a comment such as `# pauses at night` is refused. Card: "Accept AC-157 as it is (Recommended)".

# SRE capability (S40) architecture

Full design for S40 to S46, with the owner's decisions of 24/12/2026: `docs/plan/architecture-sre.md`. Only S40 is planned: scripts read the harness records, work out findings and write a report outside the repo. S40 has no model, network, credentials, workflow or plugin.

# Faster CI again (S51) architecture

Added 24/12/2026. AC-190 to AC-193.

- **Measured on 24/12/2026.** The suites of the four shards took about 1850 s in total on the last two runs of pull request #198 (b09340b and 7433b7a). Four equal shards would take about 465 s each plus setup, so better weights alone cannot reach the target. `root_upgrade` took 460 s and 376 s, `active_security` 177 s and 157 s against a weight of 5, `ci` 127 s and 158 s against 64, and `sre` 57 s and 64 s against 5.
- **The comment table (T1).** The check "comments: every form at every line of a valid workflow is accepted, but for the listed positions" took 58 s of the 167 s of `ci` on the build machine, and `ci` runs twice, once inside `root_upgrade`. Its cases run in four background groups, with the `sweep_bg` and `sweep_ok` helpers that the decoy sweeps already use. Same cases, same expectations.
- **Two parts (T2).** `root_upgrade_test.sh` takes `ARMATURE_ROOT_UPGRADE_PART=1` or `2`, like `install_test.sh`. Each part clones and upgrades, and checks the result. Part 1 then runs `harness_guard` in the clone, part 2 the other four suites. `run-all.sh` clears a stray value, as it does for `install`.
- **Fifth shard (T2).** `test.yml` gets shard 5 of 5. Expected: about 360 s of suites in each shard, plus setup, which took a median of 17 s and once 157 s. That is an estimate until the pull request has run.
- **Weights (T2).** New numbers in `weight()` for every suite over 10 s, as the median of the pull request's own runs after T1. Weights affect balance only, never whether a suite runs.
- D-S51-1: the plan and the two-line edit of `.github/workflows/test.yml` are approved on 24/12/2026. Card: "Approve S50 (Recommended)". The change is still signed off after both reviews.
- D-S51-2: S50 becomes S51 and goes before the switch to one plan folder per feature, which uses the id S50. Card: "Rename to S51, carry on (Recommended)".
- D-S51-3: the weights for `root_upgrade:1` (250), `root_upgrade:2` (140) and `ci` (121) were set as estimates before the parts had run on CI, and are kept. In the first two runs with five shards the parts took 258 s and 157 s, then 248 s and 135 s, and `ci` 79 s, then 119 s. The slowest shard took 412 s (32ccdd7), then 424 s (a293ed2).
- D-S51-4: the third run took 511 s (00c1ace), so AC-192 was missed. S51-T3 is added. Card: "Add S51-T3 (Recommended)".
- D-S51-5: S51-T3 also corrects the weight of `root_upgrade:1` from 250 to 69, its time on CI with the faster lookup (6c077ce, where the slowest shard took 371 s). Card: "Yes, correct it (Recommended)", 25/12/2026.
- S51 timings (AC-192), slowest shard on CI: before S51-T3, 412, 424 and 511 s (32ccdd7, a293ed2, 00c1ace), which missed the target. With the final code, run 1 took 325 s (5e20f35), run 2 took 381 s (668709a) and run 3 took 362 s (9c6dff2), so AC-192 is met. A fourth run took 348 s (1775ff2).
- **Task lookup (T3).** `task_of` in `harness_guard_test.sh` starts about three git commands for every recorded base, for every changed file of every commit. That one check took 385 s of the suite's 434 s on the build machine, and it grows with commits times tasks. The new lookup reads a commit's ancestors once, and counts each base once. The rules do not change: the newest base wins, then the row whose recorded head holds the commit, then a row with no usable head. In a trial over 61 commits it gave the same answers in 2 s instead of 177 s.

# One plan per feature in this repo (S50) architecture

Added 24/12/2026. Blockers, the steps of the switch, risks and decisions: `docs/plan/multi-feature-switch-proposal.md`. The layout and gate rules stay in `template/docs/parallel-items.md`.

- **No new gate.** P1's resolver and gate are used as they are.
- **Records are read from three places.** The root `docs/plan/`, `docs/plan/items/<id>/`, and folders under `docs/plan/archive/` that hold a `progress.md`. The harness guard and the SRE report each keep their own reader: the guard is the trust root and sources nothing it audits.
- **Harness rows per item.** `docs/harness-changes.md` keeps the Baseline and the old rows. New rows go in `docs/harness-changes/<id>.md`, with the same table.
- **Task ids are unique across the repo.** New ones start with the item id. The guard refuses an id found in two records.
- **The switch moves files and edits no history.** Old records go to the archive unchanged.

## S41: rag use

`rag_use.py` joins `capabilities/sre/project/.github/sre/`. It turns the call log and a `hit_rate.py` file into counts, days and scores, and drops all other text as it reads each line. `report.py` keeps the finding rules and the text report. The report schema goes from 2 to 3, so the first S41 run cannot compare with an S40 report: the header says so, and every finding reads "new" once. `mcp_server.py` adds one time field in `_log`. The log is one file per computer, not per project, so the counts cover every project that uses that `rag` install, and the report says so. The limits (30 days, 10 searches, half) are starting values, not measurements.

## S42: monitoring coverage

Item `FEAT-sre-monitoring`. Where this differs from `docs/plan/architecture-sre.md`, this section wins for S42.

| Earlier design | Now | Why |
|---|---|---|
| Coverage counts a signal only when seen in data | Coverage is declared, and the report says so | No project has telemetry to test on |
| Alert kind `sre-check`, judged at each run | Refused. Only `platform`, with the date the owner confirmed it | Without telemetry the check would never fire, yet would count as covered |
| Criteria from the root `plan.md`, through `check-owners.sh` | Criteria from `docs/plan/ux.md`, with or without a feature prefix | A closed feature's criteria move there |
| A `stage` setting and a `check-config` command | Neither | S43 is the first to use a stage |

- **`baseline.py`** reads `sre.toml` and the criteria, and works out the coverage. A signal is a `service` with a `method` and `route`, or a `service` with a `job` for anything that is not a web request. An alert date is not after tomorrow (UTC), because Australia is ahead of UTC. Unknown keys are refused. Limits: 200 flows, 50 Workers and 2000 criteria.
- **`wrangler.py`** returns whether logs are on, persisted and kept, the sampling rate, traces, and whether an environment has its own `observability` block. Everything else in the file, `vars` included, is dropped there.
- **Which Wrangler file:** `wrangler.json` in the Worker's folder and then each folder above it, inside the project only, then the same for `.jsonc`, then `.toml`, as Wrangler 4.177.0 does. An environment's own `observability` replaces the top-level one whole.
- **TOML is checked before it is parsed.** `records.toml_of` refuses a file over 256 KB or a name with more than 16 dots, because `tomllib` used 132 MB on a 48 KB file of deep names.
- **Rules, all medium:** `coverage-gap`, `unclassified-criterion`, `criterion-not-found` and `worker-logs`. None can be closed by a decision: fix the gap or mark the criterion not a flow. Sampling below 100% and traces off are shown, not findings.
- **Settings are named, not given as a block to paste.** A block could define a table twice, or drop sampling and traces the file already sets.
- **Report schema 4.** The first run cannot compare with an earlier report, as in S41.
- **Not tried on a real app yet.**

# Gaps in the CI and guard tests (FEAT-ci-guards, S52) architecture

No change to the design; test files only.

- The guard uses one merge rule, `clean_merge`, on both sides of the cutoff. It finds a check's first version by ancestry over the full history, and reports a git failure instead of reading it as "no such check".
- `committed_as_read` in `tests/_lib.sh` fails when git settings would make a workflow file that the tests read differ from the committed one that GitHub runs.
- The two split suites share one part check, `split_part` and `in_part`, in `tests/_lib.sh`.
- The numbers in `weight()` in `tests/run-all.sh` are average seconds measured in CI. Measure them again when a job gets close to the limit in AC-199.
- The owner's decisions, D-S52-1 to D-S52-4, are in `docs/plan/archive/FEAT-ci-guards/architecture.md`.

# Overlap warning (FEAT-overlap) architecture

Added 26/12/2026. The full design is in the item's archived `architecture.md`.

- **Reading the Files column:** `plan-slices.sh` in `build-slice` holds the only reader, `plan_files`, and the only task id rule, `IS_ID_AWK`. It reads plain, backticked, braced, glob and folder entries. Anything it cannot read is named, never skipped.
- **The check:** `check-overlap.sh <id>` in `plan-approval` reads branches by commit hash with plain git reads. It fetches nothing, writes nothing outside its own temporary folder and runs nothing from a branch. Exit 0: nothing to show. Exit 1: an overlap or something unreadable. Exit 2: it could not run, with the reason.
- **Which items count:** any item that a local or fetched `origin` branch picks, by the same branch rule as the gate, approved or not, until it is archived on `main`. An item whose plan is on `main` with work left counts too. Each item's plans from its branches and `main` are pooled, so a branch cannot hide what `main` says.
- **The approval rule is copied:** the check holds a third copy of the marker and branch rule. The owner accepted that on 26/12/2026 and dropped the task to merge the copies on 27/12/2026, so it stays. A shared list of cases runs through both the gate's resolver and the check.
- **The skills:** `plan-approval` step 4 is the one home of the steps, the card and the record line. `build-slice` step 1 and `close-feature` step 1 point to it. No hook runs the check and the gate never reads its result.
- **The record line,** below the table in the item's `progress.md`: `overlap <other id> go ahead, <dd/mm/yyyy>: "<owner's words>"`, or `wait`. The latest line for an item counts. After exit 2: `overlap check not run, go ahead, ...`, or `stop`.
- **Removing a marker is committed,** except while a task is in flight, because a branch switch would otherwise bring the approval back.
- **`main` is named in full,** `refs/remotes/origin/main`, in every merge and comparison of these skills. A pushed tag named `origin/main` arrives with a fetch and wins over the short name (reproduced 26/12/2026).
- **Time:** 200 branches in 8 to 11 seconds with git 2.43.0.

# Replay notes (FEAT-replay-notes, S53) architecture

No change to the design.

- Replay marks its staged plan with the hash taken without filters, as the runner does. It refuses, before any spend, a task whose `.gitattributes` would convert the plan, because the Baseline harness's plan gate hashes with filters and would block every code edit.
- The staged task table takes its header from `capabilities/benchmark/plan-template.md`, without the Name column. Replay refuses a template that is not a plain file or whose header does not fit its rows. A reorder or rename among the last three columns is caught only by `tests/replay_test.sh`.
- The owner's decision, D-S53-1, is in `docs/plan/archive/FEAT-replay-notes/architecture.md`.

# Progress records out of reviews (FEAT-records) architecture

Only the build steps change. The commissar reads `git diff <base>...HEAD`, so what counts is the difference between the base and the head, not the commits between them.

- `build-slice` calls the agents in the foreground where the session allows it, so the turn stays open and the records stay uncommitted.
- Before every reviewer call it checks the reviewed range for the two record files. If they are there, it shows the difference, stops for the owner on any change the main session did not make, then commits the base version with `git reset -q <base> -- <names>`. That changes only the index, so the current rows stay on disk until the commit at `done`.
- The first design used `git restore --staged`, which the shipped settings deny. The owner accepted the change on 26/12/2026.

# Faster install tests (FEAT-install-speed, S54) architecture

No change to the installer or to anything a project receives.

- `base_install` in `tests/install_test.sh` copies one real install, but only into an ordinary target: an empty folder below the temporary folder, with a plain path, no link on the way and no `.git` at or above it. Any other target gets a real install.
- `split` in `tests/run-all.sh` is the one place that gives the number of parts of a suite: three for install, two for root_upgrade. `split_part` in `tests/_lib.sh` reads it.
- GitHub runs eight shared test jobs, `suites (1)` to `suites (8)`. All eight belong in the required checks on main, because a change of weights can move a suite to another job.
- The owner's decisions, D-S54-1 and D-S54-2, and the measurements are in `docs/plan/archive/FEAT-install-speed/architecture.md`.

# Closing a feature from a cloud session (FEAT-cloud-merge) architecture

Added 27/12/2026. The full design, with every refusal, is in the item's archived `architecture.md`.

- **The script:** `merge-main.sh` in `close-feature` takes no argument but `--back-out`. It checks, fetches `origin`'s `main` by its full name, fixes the commit id, opens an uncommitted merge of exactly that commit and removes the root `APPROVED`. It never commits, pushes, resolves a conflict or approves. It needs git 2.38 or later.
- **The item:** found only through `item_resolve` and `item_named` in `item-dir.sh`, live or archived. `item_named` now also reports how many items matched, so two matches are refused. What `item-dir.sh` answers to the gate is unchanged.
- **Exits:** 0 merged with no conflicts, or backed out. 1 merged, with conflicts. 2 refused, nothing changed. 3 `main` is already in. 4 failed part-way. Any other code counts as 4. `OWNER TERMINAL` marks a refusal that only the owner's own terminal can get past.
- **Partial copies,** as in a cloud session, get the whole history first. Then `main` is fetched once more on its own.
- **Git's settings:** hooks, both files and those set in git's settings, `fsmonitor`, remembered conflict answers and autostash are off, and the merge method is fixed. Password helpers stay allowed (owner, 27/12/2026).
- **Backing out** needs an open merge of `origin`'s `main`. It deletes conflict work, so the skill asks the owner first and it is not pre-approved.
- **The permission:** the skill's header pre-approves the one exact command. No deny rule changed, and unattended runs deny the script.
- **`git pull` stays open** as a known gap, because a deny would also block `git pull --ff-only` (owner, 25/12/2026).

# One copy of each check (FEAT-dry) architecture

Added 27/12/2026. The full list of copies, with the reason each one stays, is in the item's archived `architecture.md`.

- **Is the plan approved:** `check-approved.sh` in `plan-approval` sends the plan gate a made-up code edit and reads the answer. It first sends an edit the gate must always refuse, so an empty or broken gate is never read as a yes. A yes needs exit 0 and no output from the gate. It writes nothing. `build-slice`, `bugfix` and `intent-interview` use it and compare no hash themselves.
- **Its request** is built before it is handed over. A request that fails or is empty is a no. Nothing is passed through a pipe, so a gate that reads nothing adds no error line.
- **The shared-files hash:** `item_shared_hash` in `item-dir.sh` is the only shipped recipe. The gate, `close-check.sh` and `check-links.sh --shared-hash` use it. If it is missing, the gate refuses.
- **The plan hash:** the approval commands hash the file without Git's line-ending filters, as the gate does.
- **Copies that stay:** the item marker check (gate, close check and overlap check), the Stop hook fallback, the task id rule, the raw branch commands and the commit id checks. The owner dropped the work to merge them on 27/12/2026. Tests pin that the id patterns agree.
- **Drift:** a test compares every file under `template/.claude/agents` and `template/.claude/skills` with its root copy, byte for byte.

# Stricter CI gates (FEAT-ci-gates) architecture

Added 27/12/2026. The full design is in the item's archived `architecture.md`. `scripts/` means `template/.github/scripts/`. These ship to projects; this repo's own CI does not run them on itself.

- **`scripts/check-new-deps.py`:** the 30-day rule for new names, and a 7-day rule for every version that `Cargo.lock`, `package-lock.json` or `npm-shrinkwrap.json` gains, transitive ones included. The source is part of the comparison, and npm's `resolved` and `integrity` must be the registry's. A new URL, git or tarball source in a `package.json` is flagged. Exit 0 none flagged, 1 flagged, 2 no answer.
- **`scripts/dependency_files.py`:** reads manifests, lock files and specs. It talks to nothing outside.
- **`scripts/run-semgrep.py`:** installs the pinned Semgrep outside the checkout, tests the project's own rules in `.github/semgrep/`, runs one scan and decides from its JSON. Exit 0 no blocking finding or no base given, 1 a new finding of severity `ERROR`, `HIGH`, `CRITICAL` or unknown, 2 no result. The version is set there and nowhere else.
- **`scripts/ci_text.py`:** makes any text safe to print on one line, for both scripts.
- **Exceptions** are lines in `.github/new-dependency-allowlist.txt` with the exact version, reason, expiry (at most 30 days) and "remove when". For another source, the reason must name it. Old name-only lines still clear the 30-day rule only.
- **`ci.yml`:** two Semgrep steps, one for pull requests that passes the base, one for other events that only reports findings. Neither has `continue-on-error`.
- **`.semgrepignore`** is in `PROTECTED` and both `CODEOWNERS`.
- **Only `check` is meant to be a required job.** A red `security` job warns the person merging.
- **Upgrades:** an edited `ci.yml` and an existing `CODEOWNERS` are kept, so the owner adds those lines by hand. The scripts arrive when unedited.

# Unattended runs on a stock Mac (FEAT-mac-runner) architecture

Added 27/12/2026.

- **`capabilities/_lib/proc.sh`** is the one place that starts and stops process groups. It uses `setsid` when present, otherwise `perl` with `POSIX::setsid` and `exec`, which keeps the process ID. With neither, the runner refuses.
- **Replay** (`replay.sh`) still requires real `setsid`, because it has other Mac gaps.
- **CI:** the `macos` job in `test.yml` runs the three autonomous tests with `/bin/bash` and a fake claude.
- **Not proven:** claude's login with the cleared environment, the macOS sandbox with these settings, and `git commit` inside it.

# Plainer mockups from the artificer (FEAT-deslop) architecture

Added 27/12/2026. The rules are in `.claude/agents/artificer.md` and its template copy, byte for byte the same. No other agent or skill repeats them.

- **What they cover:** copy, no invented data, decoration, layout, states, behaviour as draft criteria, and a final pass before reporting.
- **States:** each empty, loading or error state is its own file, `<screen>-<state>.html`, so each screen keeps one dominant element.
- **An owner's own design system** replaces tokens and roles only. The rules still apply.
- **Limit:** `tests/template_test.sh` proves the words are there, not that the agent follows them. More states mean more files and tokens per screen; how many is unknown.

# Say when the plan gate is off (FEAT-gate-warning) architecture

Added 28/12/2026. The accepted forms are listed in `docs/installer.md`, the one source for them.

- **One check:** `gate_why` in `install.sh` reads the project's settings with `jq`, never as text, and answers active, off or unknown. `gate_report` prints the result last, for an install, an upgrade and a dry run. The exit code does not change.
- **Active** means the hook file is a normal, non-empty file, `disableAllHooks` is not true, and `PreToolUse` entries run that file for both `Edit` and `Write`. Commands, hook fields and matchers are allow-lists of forms known to work. Anything else warns, so an unusual setup that does work can get a false warning.
- **Unknown** when `jq` is missing or the file is not valid JSON. It is never reported as active.
- **Saved copy:** `save_new` writes a template copy beside the owner's file, for `settings.harness.json` and `CLAUDE.harness.md`: only when nothing has that name, never through a link, and kept out of git.
- **Limits:** only `Edit` and `Write` are checked, not `NotebookEdit`. Settings outside the project's `.claude/settings.json` are not checked. With `onFailure` left out or `"continue"`, a hook that crashes lets the edit through although the gate counts as active.

# Five workflow rules (FEAT-workflow-rules) architecture

Added 28/12/2026. Wording in four skills and one agent, byte for byte the same in `template/.claude/` and `.claude/`. No script, hook or setting changed. The exact wording is in those files.

- **Review line:** `plan-approval` step 2 copies each `Review:` line from `architecture.md` into `plan.md` unchanged.
- **Pushing:** `build-slice` step 2 holds a push to an open pull request until the required tests pass and the task's row is committed.
- **Closing:** `close-feature` step 1 reads every check and workflow run on the latest commit. The `check` job may fail for protected files, because an item's own plan and marker are protected and it would otherwise fail on every item. A deleted, shortened or weakened test needs the owner's yes for each file.
- **Fix numbers:** `build-slice` step 6 and `bugfix` step 4 take a number found in no `progress.md`, archives included.
- **Known issues:** `bugfix` step 1 searches every `deferred.md` and every open `plan.md` first.
- **Resilience:** `magos` plans the timeout, retry policy, circuit breaker and health endpoints for each outbound dependency and served API, or writes "n/a" with a reason.
- **Limits:** these are instructions with text checks, not controls, so an agent can still miss one. Two branches can pick the same fix number. A close redone after a merge starts at step 5 and does not read the GitHub checks again. When GitHub cannot run the tests, a feature cannot close until they run.

# Review once per slice (FEAT-review-once) architecture

Added 29/12/2026. Wording in three agents and the `build-slice` skill, and one script, `review-scope.sh`. They are the same in `template/.claude/` and `.claude/`. No hook changed.

- **Small findings:** commissar `minor` findings, hardening notes and confirmed low security findings are recorded in `deferred.md` and never start a round. A second copy of a security check, a change that needs the owner's acceptance and an open STRIDE row the diff touches still block.
- **Review line:** `magos` writes `Review: <slice id> once per slice, <reason>` for a slice with two or more code tasks and no sensitive area, as the normal choice. Unsure means per task. No line, or any other wording, means per task, and so do unattended runs and `bugfix`.
- **Sensitive areas:** security checks, sign-in, roles, secrets and permissions; approvals and the plan gate; CI; anything that deletes or overwrites a person's data or files, installers included; real external accounts and payments.
- **Run-time check:** after each task `review-scope.sh <base>`, run from the base commit, compares every changed, uncommitted and untracked path with `PROTECTED` in `check-patterns.sh`. Anything but `slice` sends everything built so far to both reviewers at once and the rest of the slice goes per task.
- **Record:** a built task waits as `building` with `waits for slice review`. All rows reach `done` together with one `head:`. After an interrupted fix round both reviewers do a `full review`.
- **Limits:** the script cannot see that ordinary code deletes data, so the plan line and the reviewers cover that. It can miss a change behind a link already in the base, or one hidden by Git settings. A slice with one code task and other documents gets no line, so it is reviewed per task. Resuming an interrupted fix round has not been tried in a real run. Most tasks in this repo change protected files and stay per task.

# Build only what is needed now (FEAT-yagni) architecture

Added 29/12/2026. No component, dependency or data store is added.

- **YAGNI:** `magos` keeps only parts that trace to an acceptance criterion, a rule in `CLAUDE.md` or a security control in the plan, and lists the rest under "Left out, not needed yet".
- **State machines:** `magos` asks for one table of states, events and allowed moves when there are three or more states or a wrong move would cause harm. It names the end states, failed and refused ones too. `property-tests.md` says to try every state with every event.
- **Engine removed:** `scripts/fsm/`, `docs/machines/`, `tests/fsm_test.sh`, the `fsm` job and `ARMATURE_SKIP_FSM`. `harness_guard` is the one suite the shards skip, and `tests/ci_test.sh` checks that it runs in the `bash` job.
- **Benchmark:** the pilot and hill-climb tools are removed, and the capability has no `run` command. Kept: `replay.sh`, `replay-summary.sh`, `audit.sh`, `replay/` and `plan-template.md`, which holds the task table header `replay.sh` reads. No helper in `capabilities/_lib/` was removed.
- **ET-2 and ET-7** test code that is gone from `main`. Replay takes both the code and the tests from the commits in each `task.env`, and both still qualified on 29/12/2026.
- **Sandbox message:** when `srt` will not start, the message no longer names a guide file. It ships with `active-security`, now 0.3.2.
- **Limits:** the YAGNI and state machine lines are instructions with text checks, not controls. Git keeps the removed code.

# Show weakened tests apart from protected files (FEAT-check-split) architecture

Added 29/12/2026. One new option in `check.sh`, a matrix in `check.yml` and one more exception in the `close-feature` skill. The template and root copies of `check.yml` and the skill match.

- **Two results, one job:** `check.yml` runs its one job twice with a matrix, as `check` with every check and as `tests-and-links` without the protected file check. The job id stays `check`, and `fail-fast` is off so that one red run does not cancel the other. A second job would have copied the steps that use the token.
- **Required check:** `check` keeps its name and everything it checks, and stays the only one of the two to require. Moving the test check out of it would have let a deleted test through in projects that require only `check`.
- **Option:** `--skip protected-untouched` is the only value; any other is a usage error. It is fixed text in the workflow. The unattended runner's `check.sh` refuses it.
- **Closing:** `close-feature` lets `tests-and-links` be red only on `tests-unchanged`, for test files the owner accepted by path.
- **Limits:** a weakened test shows as two red results. GitHub runs the base branch's workflow, so the new result shows only on pull requests opened or pushed to after the merge, and the names on GitHub were not yet seen when this was written. A pull request can add its own green job with the same name; the real result still shows, and `check` is red because a workflow file changed.

# Rag experiment (FEAT-rag-experiment) architecture

Added 29/12/2026. Scripts and data in `capabilities/rag/experiment/`. No dependency is added to the factory. How to run it, the result and the faults to fix before more paid runs are in `capabilities/rag/README.md`.

- **Runner:** `run.py` builds a one-commit copy of the starting tree without `.claude/` and `docs/plan/`, adds the finished commit's Cargo files, applies the arm, runs Claude under a budget and turn cap, then grades with hidden tests. It refuses a paid run unless `--approved-runs` equals the runs still to do.
- **Isolation:** `isolate.py` runs Claude and the grading as a separate user with a fresh home. It refuses a user who is root, has `sudo` without a password, or can read the tasks, results or source repo. It uses the shared guards in `capabilities/_lib/` and `replay.sh`.
- **Database:** `reset-task-db.sh` remakes a Postgres cluster of its own on port 5440 before the checks, each run and each grading.
- **Qualify:** `run.py --qualify` shows, with no Claude run, that a task's hidden tests fail at the start and pass on the finished code.
- **Place:** a throwaway cloud machine only. Linux and root are needed.
- **Limits:** the full set was not run. The runner saves only the last turn's tokens when a background task wakes Claude again, ignores the model when it skips recorded runs, and the analysis counts a missing cost or turn count as 0.

# Close three security gaps (FEAT-security-gaps) architecture

Added 29/12/2026. No component or data store is added. gitleaks 8.30.1 was already the template's pinned tool.

- **Secret scan here:** `.github/workflows/secrets.yml` has one job, `secrets`: read-only, full history, no stored credentials. It is its own file because `tests/ci_test.sh` pins `test.yml` line by line.
- **One script:** `template/.github/scripts/run-gitleaks.sh` holds the pinned install and the scan. The template's `ci.yml` and `secrets.yml` both call it. It ignores `gitleaks:allow` comments, so a comment cannot hide a real secret; projects that relied on one need a fingerprint in `.gitleaksignore` after they upgrade.
- **Ignore list:** `.gitleaksignore` holds whole fingerprints only (commit, file, rule and line), 3 here and 6 in `armature-monitor`, all made-up test strings. A test in each repo refuses any other form and a `.gitleaks.toml`.
- **`armature-monitor`, in its own pull request:** `install.sh --upgrade`, the seven old agent files removed, its own `ci.yml` kept with the template's `security` job and a `cargo deny` step added, and `CODEOWNERS` with the owner's handle. The upgrade replaces the deny rule `Read(**/.git/**)` with `Edit(**/.git/hooks/**)`.
- **Sandbox on a Mac:** it works, but 248 of `armature-monitor`'s 1,357 tests fail inside it. The errors read come from opening local ports, writing to `/tmp` and starting Chrome. All pass outside it.
- **Limits:** the scan finds a secret after the push, so a hit still means rotating it. It misses a secret added only in a merge commit's conflict resolution, and a hit on any branch fails every pull request.
- **Parked: agent tools check (SG3).** Its design is in `docs/plan/archive/FEAT-security-gaps/architecture.md`.

# Checks that pass when they should not (FEAT-false-pass) architecture

Added 29/12/2026. No new part: each fix is in the file that already held the rule.

- **Links to protected files:** `check.sh` follows each link committed on the base or the head, links to links included. A change at or below what a protected path really reads is reported, and so is adding, changing or removing a link on the way there. Both sides are read from Git, and link targets are data. Over 500 protected links, or a link that grows without end, fails with `links-not-followed`. A project without such links gets the same results as before.
- **Review scope:** `review-scope.sh` follows links with the same functions, loaded from `check.sh`. When the root `check.sh` only starts the template's script, as in this repo, and equals the base's, it loads the pair in `template/.github/scripts`; otherwise the project's own. The pair must equal the base's. If it cannot be loaded, the answer is `task`.
- **Rust stamp:** `capabilities/rag/verify/rust/verify.sh` stamps an entry only when `cargo test` exits 0 and reports at least one passed test of that entry.
- **Closing rule:** `close-feature` reads the last result line `check.sh` printed, for both `check` and `tests-and-links`. It stops when `tests-unchanged` failed for a reason not tied to a test file the owner accepted. A reason that names no file, such as `assertions-lost`, is tied only when the diff shows every changed line behind it is in accepted test files. This is a written rule, not a control.

# Stop the mistakes that keep repeating (FEAT-repeat-mistakes) architecture

Added 30/12/2026. Text only: no code, service or dependency.

- **Generator advice** is in `property-tests.md`, the one place for it.
- **The other three notes** are in `common-mistakes.md`, a supporting file of the `tdd` skill. One line in `SKILL.md` says when to read it, so a task with no outside input, file or connection does not load it.
- **Size:** both supporting files have a 50-line limit, held by `tests/template_test.sh`.
- **The STRIDE rule** is in `magos.md`: a planned row names its task and AC ids, never a test name.

# Four quick wins (FEAT-quick-wins) architecture

Added 30/12/2026. No component, dependency or data store is added.

- **Installer text:** in `install.sh`, `clean` (keeps newlines) and `clean_answer` (removes them) share one helper. It removes the UTF-8 bytes of U+0080 to U+009F, U+202A to U+202E and U+2066 to U+2069, the same set as `StripCtl` in `install.ps1`. It repeats until none is left, because taking one out can join the bytes around it into another. Other text is unchanged. It is not proven on bash 3.2 or on a Mac.
- **Caps line:** `capabilities/autonomous/run.sh` builds it from the budget, turns and seconds after they are checked as numbers. The caps are enforced as before. The budget can overshoot.
- **Harness text:** the rules and the interview steps are the same in the root and in `template/`. `tests/template_test.sh` holds the wording as text only, and limits `template/CLAUDE.md` to 2400 characters.
- **Not done:** `eval-set` was not re-run, because it is paid.
