# UX: state machine engine (command line)

No screens. The users are the owner and agents in the owner's session. Mockups are terminal output, written before the criteria.

## Mockups

A legal transition prints the new state and the row it wrote:

    $ fsm.sh transition task S1-T1 built --role developer --note "head: 5b0306c"
    task S1-T1: building -> built (history #14)

An illegal event, an unknown name or the wrong role changes nothing and exits non-zero:

    $ fsm.sh transition task S1-T1 done --role developer
    refused: event "done" is not allowed from "building" for role "developer"

The compact state agents read, one line per open task:

    $ fsm.sh state task
    S1-T1 reviewing turn 1

The table linter:

    $ fsm.sh lint docs/machines/task.json
    ok: 5 states, 7 events, no unreachable state, no dead end, no ambiguity

    $ fsm.sh verify
    FAIL: history #9 does not match its hash chain

## Acceptance criteria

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
- AC-35: CI tests fail if the `fsm` job is removed or made conditional while the `bash` job skips that suite. The upgrade proof counts a suite that fails in both the clone and the root as skipped, never as passed. The rule ledger check is shown to refuse a row whose test name does not exist.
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
