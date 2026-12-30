# UX: parallel items

AC-1 to AC-13 described the state machine engine, which FEAT-yagni removed on 29/12/2026. Their ids are not used again.

## Acceptance criteria

- AC-14: With a `docs/plan/items/` folder, the plan gate maps branch `item/<id>` (id matches `^[A-Za-z0-9._-]+$`) to `docs/plan/items/<id>/` and lets code edits through only when that item's marker matches that item's `plan.md` hash. On a branch that is neither `item/<id>` nor named on line 4 of exactly one item's marker, only `docs/plan/` may be edited.
- AC-15: Editing or un-approving one item's plan never blocks code edits on another item's branch.
- AC-16: `plan-approval` and `bugfix` write, check and delete only the current item's marker.
- AC-17: `build-slice` and `eval-set` read and write the item's own `progress.md` and `deferred.md`, and two item branches merge without touching each other's plan files.
- AC-18: With no `docs/plan/items/` folder the gate, skills and markers behave exactly as today, and the existing tests pass unchanged.
- AC-19: Branch names or ids with `..`, `/` beyond the `item/` prefix, control characters or non-ASCII are refused, and the gate fails closed.
- AC-20: With a `docs/plan/items/` folder, a change to the shared files (`intent.md`, `architecture.md`, `security.md`) blocks code edits on every item branch until the owner re-approves, and an item's marker must carry that item's id on its own line.
- AC-21: The Stop hooks `progress-check.sh` and `review-check.sh` read the current item's `progress.md` (resolved by one shared helper from branch `item/<id>`, with the same id rule, git command and symlink refusals as the gate) when `docs/plan/items/` exists. On any other branch they check the root `docs/plan/progress.md`, and exit 0 only when that file is absent. The item's sidecar is `docs/plan/.progress-seen-<id>`, covered by the gate's existing `docs/plan/.progress-seen*` rule. A missing helper blocks with a clear reason. The `settings.json` ask rule also covers `docs/plan/items/*/APPROVED`. With no `items/` folder they behave as today.

# Long runs (S10 to S14): acceptance criteria

AC ids here run AC-22 to AC-31 so they do not repeat the state machines ids. They were AC-1 to AC-10 in the long runs plan.

## UX: trustworthy long-running unattended runs

No screens. The owner chose on 20/12/2026 to skip the mockups, so the acceptance criteria come from the must-haves and success measures in `docs/plan/intent.md`. They state outcomes only. How each is met is for the architecture. The previous plan's UX is in `docs/plan/archive/ux-unhobbling.md`.

### Acceptance criteria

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

# Deferred fixes (S15): acceptance criteria

No screens and no new flow, so no mockups. The criteria come from the deferred rows the owner chose to fix on 22/12/2026.

- AC-32: The template and unattended deny lists also block the combined, reordered and long spellings of force push, prune push, forced clean, forced branch delete, forced checkout and discarding switch that are named in S15-T2. A test matches example commands against the deny list and shows that a plain `git push`, with or without a branch name, stays allowed. `template/docs/bash-sandbox.md` names the spellings that still get through.
- AC-33: The cloud Stop hook runs the check scripts from the base commit, so editing or deleting them in the session cannot silence it. The check has a time limit, the hook always exits 0 or 2, and its give-up message says what really happened.
- AC-34: After an install or upgrade, both installers print one reminder while `.github/CODEOWNERS` still holds the placeholder handle, and none once it is replaced. Tests prove that an owner's edited `CODEOWNERS` survives an upgrade. `docs/installer.md` says what the upgrade prints and what the deny rules do and do not stop.
- AC-35: CI tests fail if the `bash` job stops running `harness_guard`, or runs it only on a condition, while the shards skip that suite. The upgrade proof counts a suite that fails in both the clone and the root as skipped, never as passed. The rule ledger check is shown to refuse a row whose test name does not exist.
- AC-36: `docs/plan/security.md`, the S10 spike note and `docs/harness-changes.md` match what was built. A STRIDE row is marked mitigated only with its passing test named, and anything the owner has not confirmed stays open.
- AC-37: `check.sh` gives a project in a subfolder of a repo the same verdicts as the same project at the repo root. A test file that only grew is not reported as shortened, a shortened one is, and a change to that project's `docs/plan/plan.md` or `docs/plan/APPROVED` fails `protected-untouched`. Results for a project at the repo root do not change. `template/docs/security-checks.md` says what CI does and does not do for a subfolder install.

# UX: capability setup menu and gateway, added 22/12/2026

Terminal only, no screens. The mockups are text written by the main session, and no designer agent was run. Amounts are examples. Status: mockup choices made by the owner on 22/12/2026; criteria AC-38 to AC-50 agreed by the owner on 22/12/2026.

## Owner's answers (22/12/2026)

- Menu: a numbered list, not arrow keys, so it works with screen readers, over SSH and in any terminal.
- Gateway setup: the full flow, asking for the key and all three caps.
- Used by: unattended runs only. Normal `claude` sessions are unchanged.
- Status: proxy health, and spend against each cap.
- Proxy: one shared by all projects on the computer, so the monthly cap covers them all.
- Removal: removing the last project deletes the API key and keeps the spend history until `--wipe`.
- Key storage: the system keychain (macOS Keychain, or Secret Service on Linux). On a Linux machine without a working keychain, setup refuses and says what to install.

## Mockups

The menu:

    $ cap.sh setup --project ../app

    Capabilities for ../app
      1  gateway          not added   spending caps and model routing
      2  rag              added       snippet library
      3  active-security  not added   sandboxed security scans

    Add which? (for example 1 3, or q to quit): 1 3

    Checking what they need
      gateway          ok
      active-security  missing: python3
                       Install it, then run this again.

    Continue with gateway only? [y/N]

Gateway setup:

    Anthropic API key (hidden):  ********
    Monthly cap, all projects, US$:  50
    Cap for this project, US$ a month:  20
    Default cap per unattended run, US$:  3

    Summary
      Proxy      this computer only
      Image      pinned and signature checked
      Models     opus, sonnet, haiku (pinned Claude models)
      Caps       US$50 month, US$20 project, US$3 run
      Billing    runs through the gateway are billed to
                 your API key, not your subscription
      Not covered: cloud sessions

    Install? [y/N] y

      ok  proxy healthy
      ok  each model name reaches the right model
      ok  over-cap request refused (fake provider)
      ok  real API key not visible to runs

An unattended run:

    $ cap.sh run autonomous -- --project ../app --slice S1 --max-budget-usd 3
    gateway: new key for this run, cap US$3

Status:

    $ cap.sh status gateway --project ../app

    gateway 0.1.0 (scope: local)
      proxy        healthy
      all projects US$18.20 of US$50.00 this month
      this project US$6.40 of US$20.00 this month
      last run     S1  US$1.85 of US$3.00  finished

## Acceptance criteria

- AC-38: `cap.sh setup` lists every capability that can be installed, with whether the project has it, and takes one or more numbers. An invalid choice asks again. `q`, end of input or answering no installs nothing.
- AC-39: Before installing, setup checks what each chosen capability needs, names anything missing, and offers to continue with the rest. One capability failing does not stop the others or record the failed one, and the exit code is non-zero.
- AC-40: Setup asks each capability's own questions with defaults, shows a summary, and changes nothing until the owner says yes. The questions come from the capability, so adding a capability needs no change to the menu. `rag`, `active-security` and `gateway` all have guided setup.
- AC-41: Setup can run without prompts using flags. Without a terminal and without the needed flags it refuses, and does not wait for input.
- AC-42: On a clean macOS or Linux machine with the required tools, setup leaves the gateway healthy with no file edited by hand.
- AC-43: The gateway listens on the local computer only. Its images are pinned by digest, and installation stops if the LiteLLM image's signature check fails.
- AC-44: The API key is typed hidden. It never appears in arguments, output, logs, the project or git, and unattended runs cannot see it. A run sees only its own key, which expires and is revoked when the run ends, including after a timeout or interruption.
- AC-45: A request over the run, project or monthly cap is refused, shown separately for each cap against a fake provider. `--max-budget-usd` still applies.
- AC-46: `opus`, `sonnet` and `haiku` each reach their pinned Claude model. Any other model is refused. No failure or spent cap moves a request to a different model.
- AC-47: In a project with the gateway added, the autonomous runner uses it and refuses to start if it is unhealthy. It never falls back to direct billing. In a project without it, the runner behaves as today. Normal `claude` sessions are unchanged.
- AC-48: `cap.sh status gateway` shows proxy health, and spend against the monthly, project and last run caps. It exits non-zero when the proxy is unhealthy.
- AC-49: Uninstalling removes the project's key and settings and leaves the project's files as they were. When the last project is removed, the shared containers and the stored API key go too, after a warning. The spend history stays until uninstall is run with `--wipe`.
- AC-50: Automated tests make no paid call and use no real API key. A paid check runs only after the owner approves it.

## Faster CI (S21) acceptance criteria

No screens. Approved by the owner on 22/12/2026.

- AC-82: Across the CI shards every suite in `tests/run-all.sh` runs exactly once, for any shard count. With no shard set, every suite runs as before. An invalid shard fails and never passes by running nothing.
- AC-83: The two parts of `tests/install_test.sh` together run the same checks as the whole suite, each once. With no part set, the whole suite runs.
- AC-84: CI runs every shard, one failing shard does not cancel the others, and `tests/harness_guard_test.sh` still runs directly in the `bash` job and cannot be skipped there.
- AC-85: The installer tests still run under both PowerShell 7 and Windows PowerShell 5.1 in both workflows. A run on main is never cancelled by a newer push; a pull request run still is.
- AC-86: No existing check is removed or weakened. On the pull request's own CI run the slowest shard finishes in under 8 minutes.

## Checks that cannot be fooled (S22) acceptance criteria

No screens. Approved by the owner on 23/12/2026.

- AC-87: The guard fails, naming the task and the file, when a gate test file changes in a merge in a way a clean merge of that file would not, by a mode change, through a rename, or under a name with special characters, and that task has no reasoned row.
- AC-88: When tasks share a base, a commit goes to the task whose recorded head holds it, then to a task with no usable head. An uncommitted edit never goes to a finished task. A later change to `check-patterns.sh` needs a reasoned row from its own task.
- AC-89: Any added, removed, reordered or respelled line in `test.yml` or `check.yml` fails the CI suite. Comments and blank lines are the only exception.
- AC-90: A workflow check that looks for forbidden text fails when its search cannot run, for example on an unreadable file.
- AC-91: After the `check.yml` steps run in the test, neither the token nor its base64 form is in the output, apart from the one mask line, and the clone's git config holds no auth header.
- AC-92: The suite fails when `PROTECTED` gains a class that no sample path covers, and when part 2 of the installer suite uses a function defined only in part 1.
- AC-93: The hidden character check reports a lone CR, U+0085, U+2028 and U+2029 in files under `.github/` and `.claude/`. Windows line endings and images there still pass.
- AC-94: No existing check is removed or weakened. A check that is only renamed is listed with its old and new name in `docs/harness-changes.md`.
- AC-95: On the pull request's own CI run the slowest shard finishes in under 8 minutes.

## Hidden character check and workflow pins (S23) acceptance criteria

No screens.

- AC-131: In any text file, the installed hidden character check reports a bidi control that follows a stray invalid byte. For a file that `.gitattributes` makes git check out in another encoding, it checks the text the commit holds.
- AC-132: Each report of that check is one line, with control characters in a file name shown escaped. A run with no file list names each submodule under `.github/` or `.claude/` that it did not check, and still passes.
- AC-133: A real PNG, JPEG, GIF, WebP or PDF passes that check in any folder. A file with only the name or only the first bytes of one is still checked, and so is an SVG.
- AC-134: `template/docs/security-checks.md` gives one command that leaves out a file or a submodule. A test runs the command as written there.
- AC-135: The CI suite fails when a file is added to or removed from `.github/workflows/`, except an added exact copy of a workflow of the same name in `template/.github/workflows/`, and when any installed workflow gains a second `permissions` key or write access.
- AC-136: The pinned-action checks pass only when the value of every `uses` key is itself a full commit. A commit in a comment, a `? uses` or escaped key, a lone CR or a NUL byte never hides an unpinned action.
- AC-137: No existing check is removed or weakened, apart from the image and PDF rule in AC-133 and the four Ctrl-C checks deleted in P1-T7-flaky-1, and a renamed check is listed with both names. The S22-fix1 record rows match what was built.
- AC-156: The workflow checks refuse a container image, in `container:`, `image:` or a service, unless it is pinned by its full digest. Every installed workflow and every one of this repository passes.
- AC-157: The workflow checks accept a list of plain quoted items, such as `branches: ["main"]`, and a comment that holds quotes. A comment that mentions `uses` (as a whole word) or `permissions` is still refused, with or without quotes, with two exceptions: `permissions` at the end of the `permissions:` line, and `uses` at the end of a pinned `uses:` line. Each refusal says which form is accepted.

# Second feature (P1 rest and P2): acceptance criteria

No screens. From `docs/plan/second-feature-proposal.md`, approved for planning by the owner on 22/12/2026.

- AC-52: With an approved plan and no unfinished tasks, `intent-interview` offers a new feature, creates `docs/plan/items/<id>/` and archives the root plan. With unfinished tasks it lists them and changes nothing.
- AC-53: `ux`, `architecture`, `security-plan` and `plan-approval`, and the agents they call, read and write the item's own files when an item is active. Planning a feature changes no shared file.
- AC-54: A code edit is allowed on a branch named on line 4 of exactly one approved item's marker. No match, two matches, a hostile name or a copied marker is refused.
- AC-55: `close-check.sh <id>` exits 0 only when every task row is `done`, no deferred row is `open` or `planned`, the item folder is archived whole, no live folder remains and the root marker matches the shared files. Otherwise it exits 1 and names each reason.
- AC-56: `close-feature` writes the root marker only after the owner's own yes to the shared-file diff.
- AC-57: A scripted test takes a throwaway project through feature one, close, feature two and close. The gate and hooks give the expected answer at each step, and feature two starts from the updated shared files.
- AC-58: One real run of a second feature in a test project is recorded in `docs/evals.md`, with its cost.
- AC-100: While `docs/plan/items/` exists, the gate refuses code edits when `docs`, `docs/plan`, `items` or the item folder is a symbolic link, and both Stop hooks block with a clear reason when the current `progress.md` is a link or not a regular file. With no `items/` folder nothing changes.

# UX: shared brain, added 22/12/2026

Changed on 23/12/2026: a pattern in the customer's own software, so there are no commands or screens of ours. The earlier mockups and criteria are in Git history. Design: `docs/plan/architecture-shared-brain.md`.

## Mockups

A fact, as a row in whichever tool the customer uses:

| Id | Fact | Applies to | Status | Trust | Owner | Source | Checked | Check again | Accepted by |
|---|---|---|---|---|---|---|---|---|---|
| test-command | Run all of Armature's tests with `bash tests/run-all.sh`. | armature | accepted | confirmed | maintainer | CLAUDE.md, "Test command" | 22/12/2026 | 22/03/2027 | maintainer, 23/12/2026 |

Asking, in any Claude session that can reach the tool:

    You: How do I run the tests?
    Claude: Run `bash tests/run-all.sh`.
      (test-command: CLAUDE.md, "Test command", checked 22/12/2026)

    You: Who hosts the website?
    Claude: The brain has no accepted fact on that, so I don't know. Do you want to suggest one?

Suggesting:

    Claude: I suggest a new fact, ci-windows: "The Windows check is skipped on most pull requests."
      Trust: one source. Source: pull request #177.
      It stays a suggestion until an accepter marks it accepted in <tool>.

Checking:

    You: Check the brain.
    Claude: 3 of 41 facts need attention.
      Out of date: release-steps, due 01/12/2026
      Disputed: windows-support
      No source: review-limit

## Acceptance criteria

- AC-71: The pattern defines each fact's fields in one place: id, fact, project (or all), status, trust, owner role, source, checked and check-again dates, and who accepted it.
- AC-72: Asked to check the brain, an agent lists facts that are out of date, disputed, missing a field, or accepted without a role and date. An assumption needs no source.
- AC-73: An agent answers from accepted facts only. It gives a short answer, then one line with the fact's id, source and checked date. It adds a warning only when a fact has a problem.
- AC-74: When nothing matches, the agent says it does not know and does not guess.
- AC-75: Suggestions are marked as suggestions and are never used as answers.
- AC-76: The agent instructions forbid accepting a fact, and the checklist helps the customer set access so the tool blocks it where it can.
- AC-77: The pattern says plainly when acceptance is only a team rule, because the tool cannot stop or show an agent accepting.
- AC-78: Each customer has a separate brain, and a project's instructions name exactly one.
- AC-79: The rules ban secrets and personal data. An agent that finds a likely secret names the fact and does not repeat the secret.
- AC-80: On Armature's own brain, a fresh agent session answers at least 8 of the owner's 10 questions with sources, and admits all 3 unknowns.
- AC-81: It works in a cloud session that can reach the tool. A session that cannot reach it says so and does not guess.
- AC-96: Six starter templates cover a start page, glossary, systems and data, ways of working, decisions and open questions. Each says what goes in it and has made-up examples.

The four-week upkeep measure stays in `docs/plan/intent.md`, because it cannot be checked at the end of the slice.

## Honest safeguards and headers (S31 to S34) acceptance criteria

No screens. The end of an install whose settings file was kept is in the FEAT-gate-warning section below.

- AC-101: `install.ps1` runs `install.sh` in WSL2 with the same target and options, passes back its exit code, and handles spaces, quotes, `$` and `;` in a path as plain text. With no usable WSL2 it changes nothing and says how to install it.
- AC-102: Replaced by FEAT-gate-warning/AC-1 and FEAT-gate-warning/AC-2.
- AC-103: Replaced by FEAT-gate-warning/AC-3 and FEAT-gate-warning/AC-4.
- AC-104: Every stack gets `.github/workflows/security.yml` with the hidden Unicode, gitleaks, new-dependency and Semgrep steps and the commit-size job, unchanged. `ci.yml` keeps only the Rust and web jobs. An upgrade adds the file, and says so when a kept, edited `ci.yml` still has its own copies.
- AC-105: The settings deny Claude's file tools reading the common credential locations in the home folder, such as `~/.ssh` and `~/.aws`. No existing deny is removed.
- AC-106: Upgrading `active-security` replaces a file the owner never edited and keeps one they did. If any file is kept, the new version is not recorded and `doctor` warns.
- AC-107: The fuzz run fails when `cargo fuzz list` fails.
- AC-108: The React snippet check exits non-zero when any test file fails, and auto-update then rejects the draft.
- AC-109: Every tracked file that is not exempt starts with a valid header. A CI check names each file that does not. An unreadable file or malformed header fails.
- AC-110: The comment ratchet ignores only a valid header of up to 6 lines. Any other new comment line still counts.

## Deferred list (S33 follow-up and S35) acceptance criteria

No screens. Messages only.

- AC-111: `doctor` warns after any install run through `cap.sh` that did not finish, whatever exit code the installer or a tool it runs gives, and also when the version record could not be written. It covers an install once the capability's installer has started; when `.armature` cannot be opened, `cap.sh install` stops first with a clear message.
- AC-112: After an uninstall says it kept a file, no later install or uninstall replaces or removes that file without `--force`, while the project's record `.armature/active-security.sha256` is present and undamaged. The protection ends if an install or uninstall runs while the file is gone. With a record it can tell is damaged, an install or uninstall without `--force` still keeps every file already there that the running version ships. The README says to commit that file and what happens when it is lost or damaged.
- AC-113: `cap.sh`'s own messages, and those of the `active-security` installer, hold no control characters from a project's or a capability's files. Output of other capability scripts is not covered. It never suggests a command that holds an invalid name. `status` and `uninstall` finish when a link, folder or pipe stands where a file should be.
- AC-114: A crash inside `cargo fuzz list` is reported as a tool error with exit 2, not as a crashed target.
- AC-115: Auto-update rejects a React draft that has no test. The React check fails when no test ran. A rejected draft leaves no verified stamp, and the log says which test failed. This does not cover a draft test written to attack the check, because draft tests run without a sandbox.
- AC-117: Each rule that two shipped checks share has one copy, or a test fails when the copies differ.
- AC-118: Setup stops before reading a secret when it cannot hide typing. A failed or interrupted read never reuses an earlier answer, and the secret is not passed on to other programs.
- AC-119: A new rag install gets a random database password and pinned images, and its ports are reachable from the same computer only. A failed read never replaces an existing `.env`. CI installs `srt` from a lock file with hashes.
- AC-120: Each gap listed for S35-T5 has a case that fails when the gap is put back.
- AC-121: The tests listed for S35-T6 try new generated cases on each run and print the seed, and each fails on the break named in its row.
- AC-122: An ET-8 run that aborts never counts as a pass.
- AC-123: Each record or guide named for S35-T8 matches the code and the owner's decisions. The reviewers' instructions say that a finding closed only by documentation is not fixed while it still breaks a criterion as worded.
- AC-138: Auto-update rejects a Rust draft that has no test of its own. The React check stamps an entry only when a passing test really imports it, not when the import is only in a comment or a string.
- AC-139: Each gap listed for S35-T10 has a test that fails when the gap is put back.

# UX: SRE report (S40), added 24/12/2026

A command and a text report. There are no screens. Design: `docs/plan/architecture-sre.md`.

## Mockup

The ids below are examples, and the findings table is shortened.

    # SRE report 24/12/2026 14:05 UTC, COMPLETE
    Project head 38f2c9d. Compared with: no earlier run.

    ## Summary
    6 findings: 6 medium. New 6, still open 0, gone 0. Merged 0 of 6 reported.

    ## Findings
    | Id | Severity | Status | What | Evidence | Next step |
    | SRE-repeated-miss-1f0c9a2e5d7b8c34 | medium | new | A reviewer miss was seen 4 times | docs/evals.md:188 | Add an eval task or record a decision |
    | SRE-evals-not-run-77b1d403c9e2f615 | medium | new | 5 approved eval tasks have never been run | docs/eval-tasks.md:17 | Run eval-set |

    ## Not measured
    rag | no call log given | arrives in S41

## Acceptance criteria

- AC-150: `cap.sh run sre --project DIR` needs no credentials, network or model. It reads the project's harness records and writes a dated `report.md` and `report.json` outside the repo. Exit 0 means written, 1 means written but a source could not be read (marked INCOMPLETE), and 2 means refused with nothing written.
- AC-151: The report covers evals, reviewer misses, review outcomes and missing change verdicts. Every finding cites a file and line. A source that is absent reads "not measured", never zero, and outcomes whose slice cannot be worked out are shown as "slice unknown".
- AC-152: Each run marks findings new, still open or gone against the last run, and shows findings merged against findings reported.
- AC-153: A reviewer miss stays open until an eval task names it, or `docs/sre/decisions.tsv` records the owner's decision not to add one.
- AC-154: No table text and no owner quote from the records is copied into a report. It points to the line instead.
- AC-155: `cap.sh validate` accepts the capability, nothing under `template/` changes, and the full suite and lint pass. One run on this repo is recorded in `docs/evals.md`.

## Faster CI again (S51) acceptance criteria

- AC-190: Across the CI shards every suite in `tests/run-all.sh` still runs exactly once, and the two parts of `tests/root_upgrade_test.sh` together run every check of the whole suite. With no shard or part set, everything runs as before. An invalid part fails and runs nothing.
- AC-191: No check is removed or weakened. A check that now runs its cases side by side still runs every case, and fails when any case fails or does not finish.
- AC-192: On three CI runs in a row of the pull request, the slowest shard finishes in under 8 minutes.
- AC-193: The harness guard finds the same task for a commit as before, for every commit in this repository since the Baseline and for generated histories and progress records, and its check of every task's row no longer asks git about each commit and recorded base one at a time.

# One plan per feature in this repo (S50) acceptance criteria, added 24/12/2026

No screens.

- AC-175: `docs/plan/items/<id>/plan.md` and `APPROVED` have the same code owner and protected-path treatment as the root pair, here and in the template.
- AC-176: The harness guard finds a commit's task in the root, item and archived progress records. Moving a record unchanged between those places never changes its answer. A task id found in two records, or a linked record, fails the guard.
- AC-177: Each item records harness changes in `docs/harness-changes/<id>.md`. The guard reads those files with the existing table. The Baseline line stays in `docs/harness-changes.md` and is still pinned.
- AC-178: The SRE report counts done rows from the root, item and archived records, and cites the file each came from.
- AC-179: In a throwaway repo, two item branches that each plan, approve, record progress and add a harness row merge in either order with no conflict, and each branch's gate still picks its own item.
- AC-180: After the switch, every task unfinished on `main` is in exactly one item plan with its criteria, no finished task is, and the old plan and progress record are in the archive unchanged, apart from S50-T8's own row.
- AC-181: `inquisitor` stops when a feature's named `security.md` does not exist (a bug item may have none). Work added to a bug after its first review gets a full first-turn review. The item commands refuse a linked item folder or marker.

# UX: rag use in the SRE report (S41), added 24/12/2026

Two new options and one part of the text report. No screens. The numbers are examples.

    capabilities/cap.sh run sre --project ../app -- --rag-log FILE --rag-eval FILE

    ## Harness
    - rag: read
      - Calls from every project using this rag install, 20/11/2026 to 24/12/2026: 84 searches (9 returned nothing, 2 refused), 11 entry fetches
      - Last 30 days: 40 searches (3 returned nothing, 0 refused), 6 entry fetches. Calls with no time: 31. Lines that could not be read: 0
      - Retrieval quality: hit@1 0.810, hit@3 0.930, MRR@10 0.860 over 100 queries

## Acceptance criteria

- AC-170: Every new line in the `rag` call log (`RAG_MCP_LOG`) has a UTC time. Nothing else is added to the log, and older lines with no time still count.
- AC-171: With `--rag-log FILE`, the report shows searches, searches that returned nothing, refused searches and entry fetches, in total and for the last 30 days, with the first and last day. It raises `rag-unused` when the newest timed call is more than 30 days old, and `rag-empty` when at least 10 searches in the last 30 days include at least half that returned nothing. With no log, or an empty one, `rag` reads "not measured", never zero.
- AC-172: With `--rag-eval FILE` (a `hit_rate.py --out` file), the report shows hit@1, hit@3, MRR@10 and the number of queries. A run with the `hash` embedder is marked as a smoke test, not a measure of quality.
- AC-173: No query, entry id, error text, project name or file path from either file reaches a report or an error message. Log lines that cannot be read are counted and shown. If no line can be read, or the eval file is broken, the report is INCOMPLETE with exit 1.
- AC-174: One report from a real `rag` call log is recorded in `docs/evals.md`. It belongs to the later task RAG-2, not to S41.
- AC-195: The `rag` server creates its call log so that only its owner can read it. The guide says to keep the call log and the eval file outside any repo. The README check tells options with a hyphen apart. A test feeds a line the server really logged to the report.

# UX: monitoring coverage in the SRE report (S42), added 26/12/2026

One reviewed file, `docs/sre/sre.toml`, and one new part of the text report. No screens. The names and numbers are examples. The guide, `capabilities/sre/README.md`, describes every key.

```toml
schema = 1

[[flow]]
id = "place-order"
criteria = ["AC-3", "FEAT-cart/AC-1"]
signal = { service = "shop-api", method = "POST", route = "/orders/:id" }
slo = { target = 99.5, window_days = 7, max_ms = 800 }
alert = { kind = "platform", confirmed = "20/12/2026" }

[[not_a_flow]]
criteria = ["AC-9"]
reason = "build-time check"

[[worker]]
config = "wrangler.jsonc"
env = "production"
```

```text
## Monitoring coverage
- monitoring coverage: 1 of 2 flows have a signal, a target and an alert (50%)
  As declared in docs/sre/sre.toml. Not checked against live data.
  - place-order: signal yes, target yes, alert confirmed 20/12/2026
  - sign-in: signal yes, target MISSING, alert MISSING
  - Criteria: 6 found in docs/plan/ux.md: 3 in a flow, 1 not a flow, 2 in neither
- worker logging: 2 Workers listed
  As the Wrangler files say. Not checked against what is deployed; dashboard settings can differ.
  - jobs/wrangler.toml: logs off, traces off
  - wrangler.jsonc, env production: logs kept, sampling 100%, traces off
  - 1 tracked Wrangler file is not listed

### Entries to add

In the [[flow]] with id "sign-in":

    slo = { target = , window_days = 7 }
    alert = { kind = "platform", confirmed = "" }

In jobs/wrangler.toml, change or add these settings:

    observability.logs.enabled = true
```

When Wrangler would use another file, the entry reads: "For api/wrangler.toml, Wrangler uses wrangler.json in this folder. List that file in its [[worker]] entry instead." With no `docs/sre/sre.toml`, both lines read "not measured".

## Acceptance criteria (S42)

- FEAT-sre-monitoring/AC-1: With no `docs/sre/sre.toml` the coverage reads "not measured" and the exit code does not change. A file that breaks the schema gives an INCOMPLETE report and exit 1. The reason names the entry by its position and the rule it breaks, never the file's text.
- FEAT-sre-monitoring/AC-2: Every criterion in `docs/plan/ux.md`, with or without a feature prefix, is in a flow, marked not a flow with a reason, or counted as in neither. Those in neither make one finding that cites their lines. An id in `sre.toml` that `ux.md` no longer has makes a finding too.
- FEAT-sre-monitoring/AC-3: Coverage is the flows with a signal, a target and a confirmed alert, over all flows. The report always says it is declared and not checked against live data. With no flows it reads "n/a", never 0% or 100%. Each flow with a gap makes one finding that names what is missing.
- FEAT-sre-monitoring/AC-4: For each gap the report gives the entry to add, with the target and the alert date left blank. The file is refused while either is blank, and accepted once both are filled in.
- FEAT-sre-monitoring/AC-5: For each listed Worker the report shows whether logs are kept, the sampling rate and whether traces are on, for the environment named. A finding is raised when logs are off, not kept, or not stated in the file. Wrangler files that are not listed are counted. TOML, JSON and JSON with comments give the same result.
- FEAT-sre-monitoring/AC-6: No `vars` name or value, route, service name, reason or other text from these files reaches a report, an error or the terminal. Only flow ids, environment names, file paths, criterion ids, dates, numbers and fixed words do.
- FEAT-sre-monitoring/AC-7: The guide explains the file, how to draft it with Claude and check it, what "declared" does not prove, and that dashboard settings can differ from the Wrangler file.

# Gaps in the CI and guard tests (FEAT-ci-guards, S52) acceptance criteria, added 26/12/2026

No screens.

- FEAT-ci-guards/AC-196: Each fault named in the notes of tasks 1 to 3 makes at least one check fail, shown first against the old code.
- FEAT-ci-guards/AC-197: The guard names the same task as before for every commit on main, and its generated merge test passes for 20 different starting numbers.
- FEAT-ci-guards/AC-198: A comment with "uses" only inside a longer word is accepted. Every unpinned or disguised `uses:` line refused today is still refused.
- FEAT-ci-guards/AC-199: No check is removed or weakened, and the slowest CI test job stays under 480 seconds.

# UX: overlap warning (FEAT-overlap), added 26/12/2026

Text in the session only. Shown before the approval question, before each slice and at the close:

```
OVERLAP: FEAT-b (approved, last commit 24/12/2026)
  same file: src/pay.rs (planned here, changed there)
  possible: src/ui/ (planned here), src/ui/menu.rs (planned there)
UNREADABLE: FEAT-c T3 (Files)
NOTE: new or shortened name: SKILL.md (FEAT-c T4)
NOT SEEN: uncommitted or unpushed work, forks, branches no marker names, new top-level names without an extension
OVERLAP CHECK: 1 item overlaps, 1 cell unreadable
```

Each overlapping item gets its own card, never on the approval card, with the files, the rule that fits, what waiting does, and wait or go ahead. The answer is recorded in the item's `progress.md` in the owner's words.

| When | Wait | Go ahead |
|---|---|---|
| Before approval | the plan stays unapproved, so code edits stay refused | the approval question follows |
| Before a slice | the approval marker is deleted and that is committed, so code edits are refused; the owner approves again when the wait ends | the slice starts |
| At the close | the close stops and the approval stays | the close goes on |

A wait ends when the other item is on `main`. The owner then runs `git merge --no-edit refs/remotes/origin/main`, because the agent may not merge. A failed fetch is stated and the check goes on. A check that could not run is never reported as no overlap: the owner chooses to go ahead without it or stop.

## Acceptance criteria (FEAT-overlap)

- FEAT-overlap/AC-1: For an item, the script lists every other open item that plans or has changed the same file, or a folder holding it, and says which is planned and which is changed.
- FEAT-overlap/AC-2: It finds items on local and fetched `origin` branches by the existing branch rule. A closed item that is not merged is open. An item archived on `origin/main` is not.
- FEAT-overlap/AC-3: Plain, backticked, braced, glob and folder entries are read as in the table in the source proposal. Anything unreadable is named by item and task id, and the result then never says there is no overlap.
- FEAT-overlap/AC-4: The script changes no file, branch or setting, uses no network, and runs nothing from a branch. No plan prose reaches its output. Every name it prints is plain ASCII and at most 200 characters.
- FEAT-overlap/AC-5: `plan-approval` shows the result and the matching rule, and asks wait or go ahead before, and apart from, the approval question. Wait writes no marker.
- FEAT-overlap/AC-6: `build-slice` and `close-feature` check again. Building asks only about items with no recorded `go ahead`.
- FEAT-overlap/AC-7: Each choice is recorded in the item's `progress.md` with the owner's words. Both record checks still pass with those lines present.
- FEAT-overlap/AC-8: A failed fetch or a check that could not run is stated plainly, and the owner can still go ahead.
- FEAT-overlap/AC-9: With no `docs/plan/items/` folder, behaviour is as today. `plan-gate.sh`, `item-dir.sh` and `settings.json` do not change.
- FEAT-overlap/AC-10: The guide states the four-part rule once. The skills point to it.
- FEAT-overlap/AC-11: One real run with two overlapping items is recorded in `docs/evals.md`, with how many warnings were useful.

FEAT-overlap/AC-11 is not met yet: see the intent.

# Replay notes (FEAT-replay-notes, S53) acceptance criteria, added 26/12/2026

No screens.

- FEAT-replay-notes/AC-1: Each fault named in the notes of S53-T1 makes at least one check fail, shown first against the old code. A note that asks for one copy or clearer words has a check on that copy or those words.
- FEAT-replay-notes/AC-2: No check is removed or weakened, and the slowest CI test job stays under 480 seconds.

# Progress records out of reviews (FEAT-records) acceptance criteria, added 26/12/2026

No screens.

- FEAT-records/AC-1: `build-slice` says to call `techmarine` and the two reviewers in the foreground where the session allows it, so the turn does not end while the record is uncommitted.
- FEAT-records/AC-2: Before every review turn, `build-slice` checks whether `progress.md` or `deferred.md` changed in the reviewed range. If so, it first stops for the owner if the change adds, changes or removes a row or quote and the main session did not make that change. Then it takes them out of the range in one commit that holds nothing else, and keeps their current content uncommitted in the working tree. They are committed when the task is `done`.
- FEAT-records/AC-3: A scripted test in a throwaway repository runs the command from the skill. Afterwards the reviewed range names neither file, both files on disk are byte for byte the same, and the task's other changes are still in the range. It covers a file that did not exist at the base.
- FEAT-records/AC-4: The commissar's rule on these files is word for word the same.

# Faster install tests (FEAT-install-speed, S54) acceptance criteria, added 27/12/2026

No screens.

- FEAT-install-speed/AC-1: The install tests run the same checks as before. A project that a test only needs as a starting point is a copy of one real install, and a check proves that the copy equals a fresh install, file by file, with modes and links.
- FEAT-install-speed/AC-2: Every check runs in exactly one CI test job, whether the install suite runs whole or in three parts.
- FEAT-install-speed/AC-3: Every shared CI test job of the final pull request run finishes in under 480 seconds.
- FEAT-install-speed/AC-4: When a suite fails, `tests/run-all.sh` prints each of its `FAIL` lines, as well as its last 20 lines.

# UX: closing a feature from a cloud session (FEAT-cloud-merge), added 27/12/2026

No screens. The owner types nothing new: `close-feature` runs the script. What it prints, as examples (commit ids shortened here, printed whole):

Conflicts to resolve (exit 1). With none, the count is 0 and the exit is 0:

    MERGE: main 3f2a9c1 is open in this branch, not committed. Conflicts: 2
    MERGE: this branch was at 91be04d before it
    MERGE: docs/plan/APPROVED is removed, so code edits stay refused until the owner approves

Refused, nothing changed (exit 2):

    REFUSED: there are uncommitted or untracked files. Commit or move them first

Refused, and only the owner's own terminal can do it (exit 2):

    REFUSED: main could not be fetched
    OWNER TERMINAL: this step needs the owner's own terminal

Nothing to do (exit 3):

    MERGE: this branch already holds main 3f2a9c1

Stopped part-way (exit 4):

    FAILED: git did not finish the merge. A merge is open. docs/plan/APPROVED is still there

Backed out (exit 0):

    BACKED OUT: this branch is at 91be04d again, with docs/plan/APPROVED as committed on this branch

## Acceptance criteria (FEAT-cloud-merge)

- FEAT-cloud-merge/AC-1: On an item branch with a clean copy, the script fetches `main` and leaves an uncommitted merge of exactly that commit. It makes no commit and no push.
- FEAT-cloud-merge/AC-2: Each refusal in `architecture.md` exits 2, gives one reason and leaves the branch, index and working files as they were.
- FEAT-cloud-merge/AC-3: No argument, git location variable, git setting named in `architecture.md` or old local copy of `main` changes which commit is merged or how. A failed fetch never falls back.
- FEAT-cloud-merge/AC-4: The branch is matched only through `item-dir.sh`, for a live item and for an archived one. No match, two matches or a linked folder is refused.
- FEAT-cloud-merge/AC-5: After exit 0 or 1, `docs/plan/APPROVED` is in neither the working copy nor the index, and the plan gate refuses a code edit.
- FEAT-cloud-merge/AC-6: Exit codes are as in `architecture.md`. A git failure is never reported as 0, 1 or 3.
- FEAT-cloud-merge/AC-7: No git hook of the project runs. The output holds no remote address, file name or text taken from `main`.
- FEAT-cloud-merge/AC-8: `--back-out` restores the branch, index, working files and `docs/plan/APPROVED` as they were before the merge. It refuses any open merge that is not of `origin`'s `main`.
- FEAT-cloud-merge/AC-9: `close-feature` pre-approves only the exact merge command, handles every exit code, and stops if Claude Code refuses the command. It asks the owner before backing out. The local terminal route is used only when the script prints `OWNER TERMINAL`.
- FEAT-cloud-merge/AC-10: The guides say how to close in a cloud session, name the `git pull` gap, and say what still needs the owner's terminal.
- FEAT-cloud-merge/AC-11: An unattended run cannot run the script, even while the skill is loaded. No deny rule is removed or narrowed.
- FEAT-cloud-merge/AC-12: In the scripted test, two features close together through the script, after one back out, and the gate and close check answer as expected at each step.
- FEAT-cloud-merge/AC-13: One real close in a cloud session, with `main` moved, is recorded in `docs/evals.md`. Follow-up after merge.

FEAT-cloud-merge/AC-13 was met on 27/12/2026: see the intent.

# UX: one copy of each check (FEAT-dry), added 27/12/2026

No screens. The users are the owner and agents in the owner's session.

The plan is approved and unchanged:

    $ bash .claude/skills/plan-approval/check-approved.sh
    approved

It is not. The reason is the gate's own, and the exit code is 1:

    $ bash .claude/skills/plan-approval/check-approved.sh
    check-approved: Plan changed since approval (or the marker has no hash). ...

The gate cannot be trusted to answer:

    $ bash .claude/skills/plan-approval/check-approved.sh
    check-approved: the plan gate did not refuse a protected file

## Acceptance criteria (FEAT-dry)

- FEAT-dry/AC-1: One command says whether the plan is approved and unchanged. It says yes exactly when the plan gate would allow a code edit. `build-slice`, `bugfix` and `intent-interview` use it and compare no plan hash themselves.
- FEAT-dry/AC-2: That command says no when the gate is missing, empty, broken or fails to refuse a protected file, and when `jq` is missing.
- FEAT-dry/AC-3: A plan with Windows line endings, approved with the documented commands, opens the gate with and without a Git `text` attribute.
- FEAT-dry/AC-4: The shared-files hash recipe is in one shipped script. The gate, the close check and the approval command all use it.
- FEAT-dry/AC-5: No plan gate decision changes. The old and new gates give the same answer for generated projects, and every existing gate check passes with its assertion unchanged.
- FEAT-dry/AC-10: Copies that stay are pinned: the id patterns agree with each other, and the data rule is present in every file that has it today.
- FEAT-dry/AC-11: Each changed file under `template/.claude/` has a byte-identical root copy that the owner accepted, and a harness row.
- FEAT-dry/AC-12: Every file the template ships under `.claude/agents` and `.claude/skills` is byte-identical at the root. The test fails when one drifts, and when it finds no files to compare.

The other six were dropped by the owner: see the intent.

# UX: stricter CI gates (FEAT-ci-gates), added 27/12/2026

No screens. The users read CI output and edit one text file.

A young version (exit 1):

    FLAGGED  npm:next@16.6.0-canary.37: published 26/12/2026, under 7 days ago
    To accept one, check it; then the owner adds its line to .github/new-dependency-allowlist.txt
        npm:next@16.6.0-canary.37 | <why> | expires 02/01/2027 | remove when it is 7 days old
    Wait until 02/01/2027, then run the check again.

A new Semgrep finding (exit 1) shows the rule, severity, path and line, never the matched code. A scan that did not finish (exit 2) says "This is not a finding, and not a pass".

## Acceptance criteria (FEAT-ci-gates)

- FEAT-ci-gates/AC-1: A pull request that adds or changes a locked version in `Cargo.lock`, `package-lock.json` or `npm-shrinkwrap.json` fails when that version was published less than 7 days ago. Transitive packages count. The limit is one named value.
- FEAT-ci-gates/AC-2: The check fails, with a message that says why, when a locked version has no publish date, comes from anywhere but the public registry, or cannot be looked up, or when a lock file cannot be read. It also fails when a `package.json` newly gives a dependency or an `overrides` entry a URL, git or tarball source.
- FEAT-ci-gates/AC-3: The 30-day rule for new package names gives the same answers as before, except that npm version labels it misread as a git source, such as `github-release`, are now checked, and npm entries that are really a URL, git, folder or tarball source are no longer looked up as a package name.
- FEAT-ci-gates/AC-4: An exception names the package, exact version, reason, expiry date and "remove when" condition. It clears that version only, for the 7-day rule only, and lasts at most 30 days. For a version from anywhere but the public registry, the reason must also name that source. A malformed line fails the check. An expired line clears nothing and is reported. Existing name-only lines keep working, for the 30-day rule only.
- FEAT-ci-gates/AC-5: On a pull request, a new Semgrep finding of severity `ERROR`, `HIGH` or `CRITICAL` fails the step, and so does a severity the script does not know. A finding already on the base commit does not fail it. On other events findings are reported only.
- FEAT-ci-gates/AC-6: A Semgrep run that errors, or gives output that cannot be read, fails the step on every event, with a message and exit code different from those for findings.
- FEAT-ci-gates/AC-7: A `nosemgrep` comment does not hide a finding, and `.semgrepignore` is a protected path.
- FEAT-ci-gates/AC-8: Rules in `.github/semgrep/` run with the registry rules. A rule whose test fails, or that has no test, fails the step. With no local rules the step still works.
- FEAT-ci-gates/AC-9: Output never includes the matched code, and text from a pull request cannot issue a GitHub workflow command.
- FEAT-ci-gates/AC-10: `.semgrepignore` has the same code owner and protected-path treatment as the plan files, in the template and where this repo has its own copy.

FEAT-ci-gates/AC-3 is not fully met, accepted by the owner on 27/12/2026. Three more answers changed: a package swapped in by an override or resolution is now looked up, an `NPM:` or `patch:` spec is looked up by its real name, and a `//` line is ignored.

## Acceptance criteria (FEAT-mac-runner)

No screens.

- FEAT-mac-runner/AC-1: With no `setsid` and with `perl`, a run starts, and the time cap and SIGTERM stop claude and its children.
- FEAT-mac-runner/AC-2: With neither, the run exits 2 before claude starts and the report says why.
- FEAT-mac-runner/AC-3: With `setsid`, behaviour is unchanged.
- FEAT-mac-runner/AC-4: The benchmark tools still refuse without `setsid`, before any claude call.
- FEAT-mac-runner/AC-5: The three autonomous tests pass on a macOS CI job.

# Plainer mockups from the artificer (FEAT-deslop) acceptance criteria, added 27/12/2026

No screens of our own. A sample screen and its empty state are in the item's archived `mockups/`.

- FEAT-deslop/AC-1: `artificer.md` holds all seven rules as worded in the archived `architecture.md`. A test names a key phrase from each and fails if one is missing.
- FEAT-deslop/AC-2: Every line in `artificer.md` before this change is still there, unchanged.
- FEAT-deslop/AC-3: The template and root copies are byte-identical, and the owner accepted the root copy.
- FEAT-deslop/AC-4: `docs/harness-changes/FEAT-deslop.md` has a row for each changed harness path.
- FEAT-deslop/AC-5: The owner is shown a sample screen, with its empty state, made by the artificer with the new rules. Phone and desktop screenshots are included, or the report says there was no browser.

# UX: say when the plan gate is off (FEAT-gate-warning), added 28/12/2026

Terminal output only. The last lines of an install or upgrade, after "Done", when the project's settings do not start the gate:

    PLAN GATE NOT ACTIVE: nothing stops code edits before a plan is approved.
      Missing: .claude/settings.json does not run .claude/hooks/plan-gate.sh before edits.
      Your file was not changed. The template's version is in .claude/settings.harness.json.
      Copy its "hooks", "permissions" and "sandbox" parts into your file, then delete the copy.

Other causes have the same first line and their own "Missing:" line: no non-empty hook file, or `disableAllHooks` is true. When it cannot tell:

    PLAN GATE NOT CHECKED: jq is missing, or .claude/settings.json is not valid JSON.

## Acceptance criteria (FEAT-gate-warning)

- FEAT-gate-warning/AC-1: When the plan gate is off after an install or upgrade, the last lines printed start with "PLAN GATE NOT ACTIVE" and say what is missing. When it is on, they are not printed.
- FEAT-gate-warning/AC-2: The owner's `.claude/settings.json` is never changed. The template's version is saved beside it as `.claude/settings.harness.json`, never over an existing file or link. A dry run only says it would do this.
- FEAT-gate-warning/AC-3: When `jq` is missing or the settings are not valid JSON, it says "PLAN GATE NOT CHECKED", never that the gate is on.
- FEAT-gate-warning/AC-4: `--help` prints the usage, changes nothing and exits 0. The installer never says the sandbox is on.

# UX: five workflow rules (FEAT-workflow-rules), added 28/12/2026

No screens. These are examples of what the owner is told; the exact words may differ.

## Closing while tests are not finished

    I can't close FEAT-x yet. On commit 1a2b3c4, "bash (2)" is still running on GitHub.
    Nothing was moved or archived.

## Closing when only the protected files check failed

    On commit 1a2b3c4 every GitHub check passed except "check", which failed only
    because this pull request changes protected files:
    .claude/skills/bugfix/SKILL.md, docs/plan/items/FEAT-x/plan.md
    That needs your review when you merge. I'll go on with closing.

## Closing in a project with no GitHub tests

    This project has no GitHub tests, so nothing on GitHub has checked this commit. I'll go on with closing.

## A bug that may already be known

    This may be known already: FEAT-tidy-T3 in docs/plan/items/FEAT-tidy/plan.md names the same file.
    Plan a new fix, or leave it to that task?

## Acceptance criteria (FEAT-workflow-rules)

- FEAT-workflow-rules/AC-1: With a `Review:` line in `architecture.md`, `plan-approval` tells the agent to copy it unchanged into `plan.md`. With none, it adds nothing.
- FEAT-workflow-rules/AC-2: `build-slice` says not to push to a branch with an open pull request while a required local test is failing or unfinished, or before the task's progress row is committed. A backup push to a branch with no pull request is still allowed.
- FEAT-workflow-rules/AC-3: `close-feature` stops before folding or archiving when a GitHub check or workflow run on the latest commit is failing, running, missing, never started or cannot be read. The one exception is the `check` job of the harness's `PR check` workflow, with a complete log: it may fail because protected files changed, and because tests were deleted, shortened or weakened when the owner accepts each test file by path. FEAT-check-split/AC-7 adds the same for `tests-and-links`. A project with no GitHub tests is told so and can go on.
- FEAT-workflow-rules/AC-4: `bugfix` and `build-slice` say a new fix number must be in no `progress.md` under `docs/plan`, archives included, and `bugfix` no longer starts every new bug at `FIX-1`. `bugfix` step 1 says to search every `deferred.md` and open plan first and show the owner any match.
- FEAT-workflow-rules/AC-5: `magos.md` holds the resilience bullet word for word, including the "n/a" case.
- FEAT-workflow-rules/AC-6: No hook, setting, approval rule or turn cap changes. Template and root copies match, each changed harness file has a row in the harness-changes record, and no test is removed or weakened.

# UX: review once per slice (FEAT-review-once), added 29/12/2026

No screens. The plan the owner approves holds one line for each slice reviewed once. A slice with no line is reviewed per task.

    Review: S60 once per slice, no task touches a sensitive area

When a slice marked for one review turns out to touch a sensitive area, the owner is told, for example:

    S60 was planned for one review, but T2 changed .github/workflows/test.yml.
    Both reviewers are checking everything built so far, and the rest of the slice is reviewed per task.

## Acceptance criteria (FEAT-review-once)

- FEAT-review-once/AC-1: A confirmed security finding of low severity does not make the verdict CHANGES by itself. A second copy of a security check, a change that needs the owner's acceptance and an open STRIDE row the diff touches still do.
- FEAT-review-once/AC-2: After a PASS, small findings are recorded in `deferred.md` as `open` and never start a round. Medium or higher security findings, blockers and majors are still fixed and reviewed again, or accepted by the owner.
- FEAT-review-once/AC-3: A slice with the plan line `Review: <slice id> once per slice, <reason>` is reviewed once by both reviewers, over everything the slice changed, after its last task and the full tests.
- FEAT-review-once/AC-4: Without that exact line, in an unattended run and in `bugfix`, review stays per task. `magos` writes the line only for a slice with no sensitive area, and the owner sees it before approving.
- FEAT-review-once/AC-5: `review-scope.sh` prints `slice` only when no changed, uncommitted or untracked path is protected. A protected path, a missing pattern file, a bad base or a Git failure never prints `slice`.
- FEAT-review-once/AC-6: If a slice marked for one review touches a sensitive area, both reviewers check everything built so far at once and the rest goes per task. No task is `done` without both verdicts.
- FEAT-review-once/AC-7: No hook changes. The turn caps, the owner-only decisions and the coverage check stay, and no test is removed or weakened.
- FEAT-review-once/AC-8: One real slice is built this way. Its rounds, reviewer time, size and later-found faults are in `docs/evals.md`, and the owner has seen them.
- FEAT-review-once/AC-9: After the owner's yes on AC-8, `magos` proposes one review for every slice with no sensitive area, and the README says so.
- FEAT-review-once/AC-10: When a slice marked for one review resumes after an interrupted fix round, both reviewers check everything the slice changed, as on turn 1, at the next turn number, and the count of reviewed files is checked. The turn caps do not change.

# UX: build only what is needed now (FEAT-yagni), added 29/12/2026

No screens. The exact wording is in `magos.md` and `tdd/property-tests.md`.

## Acceptance criteria (FEAT-yagni)

- FEAT-yagni/AC-1: The `magos` is told to leave out any part that no acceptance criterion, `CLAUDE.md` rule or planned security control needs, and to list what it left out.
- FEAT-yagni/AC-2: The `magos` is told when to use a state machine, to write its table and to name its end states. The `tdd` guide says how to test every state with every event.
- FEAT-yagni/AC-3: The template and root copies of each changed file match.
- FEAT-yagni/AC-4: No CI job, script or test calls the engine, and the rule that a suite skipped by the shards must run in its own job is still tested.
- FEAT-yagni/AC-5: `scripts/fsm/`, `docs/machines/` and `tests/fsm_test.sh` are gone.
- FEAT-yagni/AC-6: The pilot files are gone, and `replay.sh` behaves as before. ET-2 still qualifies.
- FEAT-yagni/AC-7: The hill-climb files are gone, and `replay.sh` behaves as before. ET-7 still qualifies.
- FEAT-yagni/AC-8: `cap.sh validate` passes, and the README files describe only what is left.
- FEAT-yagni/AC-9: Open findings about removed code are settled by the owner, and #169 is closed with a note that says why.

# UX: show weakened tests apart from protected files (FEAT-check-split), added 29/12/2026

No screens. In the list of checks on a pull request:

| What the pull request does | `check` | `tests-and-links` |
|---|---|---|
| Ordinary change | green | green |
| Changes a protected file only | red | green |
| Deletes, shortens or skips a test | red | red |
| Adds a link outside the repository, or a submodule | red | red |

Red then green means: read the protected files, then bypass. Red and red means: look at the tests or the link first.

## Acceptance criteria (FEAT-check-split)

- FEAT-check-split/AC-1: `check` keeps its name and still fails for a protected file, a weakened test, and an outside link or submodule.
- FEAT-check-split/AC-2: A second result, `tests-and-links`, is green when only protected files changed, and red for a weakened test or an outside link or submodule.
- FEAT-check-split/AC-3: `check.sh --skip protected-untouched` leaves out that one check. Any other `--skip` value exits 2, and without the option the output is as before.
- FEAT-check-split/AC-4: The unattended runner's `check.sh` refuses `--skip`.
- FEAT-check-split/AC-5: The workflow still runs only the base branch's script with a read-only token, both results always finish, and the option is fixed text in the workflow. No existing test is removed or weakened.
- FEAT-check-split/AC-6: `docs/security-checks.md` explains the two results, says that `check` is still the only one of them to require, and says that a green `tests-and-links` does not replace reading the protected files.
- FEAT-check-split/AC-7: `close-feature` goes on when `tests-and-links` failed only `tests-unchanged`, for test files the owner accepted by path. Any other failure still stops it.

# UX: rag experiment (FEAT-rag-experiment), added 29/12/2026

No screens. The owner approves the task list and each number of paid runs, and gets one result in `capabilities/rag/README.md`.

## Acceptance criteria (FEAT-rag-experiment)

- FEAT-rag-experiment/AC-1: In the library arm, the search tool is allowed under the name Claude Code gives it. A test checks the name against the server the runner starts, and the pilot shows real calls.
- FEAT-rag-experiment/AC-2: A run starts from one commit with no history, no remote, no Armature hooks and no plan files. A test looks for the finished commit and does not find it.
- FEAT-rag-experiment/AC-3: Every run has a budget and turn cap. A run that times out or hits a cap is recorded as a fail and the script goes on.
- FEAT-rag-experiment/AC-4: `run.py --qualify` makes no Claude run, and passes a task only if its hidden tests fail at the start and pass with the finished code.
- FEAT-rag-experiment/AC-5: All 12 tasks qualify, and the owner has approved the list. The React rows are removed from `tasks.csv`.
- FEAT-rag-experiment/AC-6: Arm C's 10 entries and the decision rule are frozen before the pilot.
- FEAT-rag-experiment/AC-7: The pilot's 9 runs are recorded, with the real cost per run and the number of library calls.
- FEAT-rag-experiment/AC-8: The full set runs only after the owner approves its number of runs. It was not run.
- FEAT-rag-experiment/AC-9: The result, or the early stop, is in the `rag` README, with the task count, runs per arm, model and limits.

# UX: close three security gaps (FEAT-security-gaps), added 29/12/2026

No screens.

- **Secret scan:** a check named `secrets` on each pull request here and on `main`. A hit shows the file, line and rule, never the value.
- **`armature-monitor`:** a `security` job on each pull request, and the PR check for protected files. Claude Code asks before a command reaches a host that is not on the list, and before it runs one outside the sandbox.

## Acceptance criteria (FEAT-security-gaps)

- FEAT-security-gaps/AC-1: Every pull request here, and every push to `main`, runs gitleaks over the full history. A planted fake secret fails it, and the log never shows the value.
- FEAT-security-gaps/AC-2: The 3 known test strings here are ignored by fingerprint only, and the scan passes.
- FEAT-security-gaps/AC-3: A test fails if this repo's gitleaks lines differ from the template's.
- FEAT-security-gaps/AC-4: `armature-monitor` has the template's sandbox, deny rules, hooks, agents and scripts, and its seven old agent files are gone.
- FEAT-security-gaps/AC-5: `armature-monitor`'s own CI steps are unchanged, and its full test suite passes in CI.
- FEAT-security-gaps/AC-6: `armature-monitor`'s CI runs the hidden character, gitleaks, new dependency, Semgrep and `cargo deny` checks, and they pass. Its 6 known test strings are ignored by fingerprint only.
- FEAT-security-gaps/AC-7: On the owner's Mac, Claude Code starts in `armature-monitor`, `check-sandbox.sh` passes, and the test suite result inside the sandbox is recorded.

At the close on 29/12/2026, FEAT-security-gaps/AC-5 and FEAT-security-gaps/AC-6 still needed a CI run in `armature-monitor` (its PR 16). GitHub would not start its jobs because of the account's billing.

# UX: checks that pass when they should not (FEAT-false-pass), added 29/12/2026

No screens. A change behind a protected link prints `FAIL protected-untouched: changed: <file>`. If a project's `CLAUDE.md` is a link to `AGENTS.md`, a change to `AGENTS.md` now needs the owner's merge too. A Rust snippet with no test prints `FAIL: <file>`.

## Acceptance criteria (FEAT-false-pass)

- FEAT-false-pass/AC-1: "PR check" fails, and `review-scope.sh` asks for a per-task review, when a change touches a file behind a link that stands in for a protected file or folder. "PR check" also fails when such a link is added, changed or removed. A project without such links gets the same results as today.
- FEAT-false-pass/AC-2: A Rust snippet is stamped only when at least one of its own tests ran and passed. One with no test is reported as `FAIL` and not stamped.
- FEAT-false-pass/AC-3: The closing rule reads the last lines that `check.sh` itself printed, not the end of the GitHub log. When `tests-unchanged` fails for a reason not tied to a test file the owner accepted, closing stops and shows that line.
- FEAT-false-pass/AC-4: In this repo, `review-scope.sh` prints `slice` or `task` and exits as designed, although the root `.github/scripts/check.sh` only runs the template's script. A project that installs the template gets the same results as before.

# UX: stop the mistakes that keep repeating (FEAT-repeat-mistakes), added 30/12/2026

No screens. The owner sees no new step.

## Acceptance criteria (FEAT-repeat-mistakes)

- FEAT-repeat-mistakes/AC-1: The `magos` agent says that a planned STRIDE row names task and AC ids in "Test or evidence", never a test name, because the test does not exist yet and the file is locked after approval.
- FEAT-repeat-mistakes/AC-2: `property-tests.md` says how to make a generator reach the cases that matter: build valid input and then change one part, mix it with plain random input, and check that the success branch was reached. It has one short Rust example and stays at 50 lines or fewer.
- FEAT-repeat-mistakes/AC-3: A new `common-mistakes.md` in the `tdd` skill has three notes: limits on size, count and time; invisible and look-alike characters; and opening a file once, then checking the open handle. Each says when it applies and what to do. The file is 50 lines or fewer and holds no project's name or code.
- FEAT-repeat-mistakes/AC-4: `SKILL.md` in the `tdd` skill points to `common-mistakes.md` in one line that says when to read it, so a task with no outside input, file or connection does not load it.
- FEAT-repeat-mistakes/AC-5: Every Rust example compiles and does what its note says, shown once in the task's proof. The root copies match the template, and no existing test is removed or weakened.

# UX: four quick wins (FEAT-quick-wins), added 30/12/2026

No screens.

- **`CLAUDE.md`:** the Never list says "Never write an `APPROVED` marker, or delete one outside a skill's own step, without the owner's yes in this session." The fakes rule adds that it covers the first failing run.
- **Unattended prompt:** one line before the rules, such as `Caps for this run: US$3 budget, 40 turns, 3600 seconds. The runner ends the run when one is reached.`
- **Interview:** one question at a time, the ones that would change the design most first, each with a best guess marked as a guess. When the answers left would not change the design, it stops and writes a marked assumption for each area not asked about.

## Acceptance criteria (FEAT-quick-wins)

- FEAT-quick-wins/AC-1: `install.sh` prints no C1 control character and no bidi override from a file, a path or git.
- FEAT-quick-wins/AC-2: Answers, typed or from an answers file, reach `CLAUDE.md` without those characters. Accents, emoji and other text are unchanged.
- FEAT-quick-wins/AC-3: The unattended prompt states the budget, turn and time caps the run was started with, and its first line is still exactly `UNATTENDED RUN`.
- FEAT-quick-wins/AC-4: The caps are still checked and enforced as before.
- FEAT-quick-wins/AC-5: `CLAUDE.md` and `template/CLAUDE.md` hold the marker rule.
- FEAT-quick-wins/AC-6: Both files hold the longer fakes rule, and `docs/evals.md` has its row with the result `not yet shown`.
- FEAT-quick-wins/AC-7: `intent-interview` asks design-changing questions first and gives a best guess with each.
- FEAT-quick-wins/AC-8: `intent-interview` stops when the rest would not change the design, and writes the areas not asked about as assumptions the owner can correct.

At the close on 30/12/2026, FEAT-quick-wins/AC-1 was partly met: when a write fails part way, the error printed by `mkdir`, `cp` or bash itself can still show a bidi override from the folder's path. It is open in `deferred.md` as `FEAT-quick-wins.FEAT-quick-wins-T1-code-3`.
