# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved.

## Intent

From `docs/plan/intent.md`, confirmed by the owner on 20/12/2026. Model the workflow's lifecycles (task, plan approval, slice judging, later the unattended run) as explicit state machines so illegal transitions are impossible, quality is provable, and agents read a compact state instead of prose. Later, give installed projects the same pattern. Owner decisions (parallel items, 20/12/2026): features and bugs run in parallel on separate branches, one plan and marker per item under `docs/plan/items/<id>/`, item chosen by branch `item/<id>`, projects without `items/` unchanged; slice P1 goes first. Owner decisions: tables under `docs/machines/`; SQLite working store with a committed JSONL export; S1 (task lifecycle) first.

Third intent, confirmed by the owner on 22/12/2026: a guided setup menu for capabilities, and a `gateway` capability that runs LiteLLM locally to cap spending on unattended runs billed to an API key (S16 to S20). Cloud sessions and subscription usage are out of scope.

Fourth intent, approved by the owner on 22/12/2026: let an installed project plan, build and close one feature after another, so its plan files always describe the app as it is now (the rest of P1, then P2). Owner decisions: the item's marker also names its branch, so `claude/...` branches work; a feature closes before merge, in the same pull request; built before S17.

Fifth intent: a shared brain for each customer that people and agents can trust, confirmed on 22/12/2026. On 23/12/2026 the owner changed it to a pattern that uses the customer's own software, with starter context templates. S30 is the only slice.

Sixth intent: make every safeguard work or say plainly that it does not, keep one installer instead of two, and start every file with a short YAML header (S31 to S34). From the review of 23/12/2026; the owner accepted D-1 to D-3 the same day. Details: `docs/plan/safeguards-proposal.md`.

Seventh intent: clear the deferred list. The owner chose on 23/12/2026 to plan all small findings from S33 (S33-T3 and S33-T4) and to sort the older open ones into ten groups: new work goes in S35, five rows join S31-T2 and S34-T5, GitHub settings are the owner's, and the rest stay open.

SRE intent, confirmed on 13/12/2026: an opt-in `sre` capability that checks how the harness and deployed apps really perform. S40 is built: an on-demand report from the harness records. S41 adds how the `rag` capability is really used (owner, 24/12/2026). The first report from real use comes later, as RAG (owner, 25/12/2026). Details: `docs/plan/intent-sre.md`.

Eighth intent: let several sessions plan and build at once in this repo without conflicting on the plan. The owner chose on 24/12/2026 to switch this repo to the per-feature folders built in P1 (S50), as a one-off, before P2. Details: `docs/plan/multi-feature-switch-proposal.md`.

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
- AC-14: With a `docs/plan/items/` folder, the plan gate maps branch `item/<id>` (id matches `^[A-Za-z0-9._-]+$`) to `docs/plan/items/<id>/` and lets code edits through only when that item's marker matches that item's `plan.md` hash. On a branch that is neither `item/<id>` nor named on line 4 of exactly one item's marker, only `docs/plan/` may be edited.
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

### Deferred fixes (S15) acceptance criteria

Same text in `docs/plan/ux.md`. Ids run AC-32 to AC-37. The deferred rows they cover are in the S15 task table.

- AC-32: The template and unattended deny lists also block the combined, reordered and long spellings of force push, prune push, forced clean, forced branch delete, forced checkout and discarding switch that are named in S15-T2. A test matches example commands against the deny list and shows that a plain `git push`, with or without a branch name, stays allowed. `template/docs/bash-sandbox.md` names the spellings that still get through.
- AC-33: The cloud Stop hook runs the check scripts from the base commit, so editing or deleting them in the session cannot silence it. The check has a time limit, the hook always exits 0 or 2, and its give-up message says what really happened.
- AC-34: After an install or upgrade, both installers print one reminder while `.github/CODEOWNERS` still holds the placeholder handle, and none once it is replaced. Tests prove that an owner's edited `CODEOWNERS` survives an upgrade. `docs/installer.md` says what the upgrade prints and what the deny rules do and do not stop.
- AC-35: CI tests fail if the `fsm` job is removed or made conditional while the `bash` job skips that suite. The upgrade proof counts a suite that fails in both the clone and the root as skipped, never as passed. The rule ledger check is shown to refuse a row whose test name does not exist.
- AC-36: `docs/plan/security.md`, the S10 spike note and `docs/harness-changes.md` match what was built. A STRIDE row is marked mitigated only with its passing test named, and anything the owner has not confirmed stays open.
- AC-37: `check.sh` gives a project in a subfolder of a repo the same verdicts as the same project at the repo root. A test file that only grew is not reported as shortened, a shortened one is, and a change to that project's `docs/plan/plan.md` or `docs/plan/APPROVED` fails `protected-untouched`. Results for a project at the repo root do not change. `template/docs/security-checks.md` says what CI does and does not do for a subfolder install.

### Capability setup menu and gateway (S16 to S20) acceptance criteria

Mockups and the owner's answers: `docs/plan/ux.md`. Agreed by the owner on 22/12/2026.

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
- AC-51: The regression test `rag publishes its ports on this computer only` passes, it fails for the reported bug before the fix, and the full suite passes (the 10 `replay` sandbox checks that already fail in the cloud container are judged by CI).

### Faster CI (S21) acceptance criteria

- AC-82: Across the CI shards every suite in `tests/run-all.sh` runs exactly once, for any shard count. With no shard set, every suite runs as before. An invalid shard fails and never passes by running nothing.
- AC-83: The two parts of `tests/install_test.sh` together run the same checks as the whole suite, each once. With no part set, the whole suite runs.
- AC-84: CI runs every shard, one failing shard does not cancel the others, and `tests/harness_guard_test.sh` still runs directly in the `bash` job and cannot be skipped there.
- AC-85: The installer tests still run under both PowerShell 7 and Windows PowerShell 5.1 in both workflows. A run on main is never cancelled by a newer push; a pull request run still is.
- AC-86: No existing check is removed or weakened. On the pull request's own CI run the slowest shard finishes in under 8 minutes.

### Checks that cannot be fooled (S22) acceptance criteria

- AC-87: The guard fails, naming the task and the file, when a gate test file changes in a merge in a way a clean merge of that file would not, by a mode change, through a rename, or under a name with special characters, and that task has no reasoned row.
- AC-88: When tasks share a base, a commit goes to the task whose recorded head holds it, then to a task with no usable head. An uncommitted edit never goes to a finished task. A later change to `check-patterns.sh` needs a reasoned row from its own task.
- AC-89: Any added, removed, reordered or respelled line in `test.yml` or in `check.yml` fails the CI suite. Comments and blank lines are the only exception.
- AC-90: A workflow check that looks for forbidden text fails when its search cannot run, for example on an unreadable file.
- AC-91: After the `check.yml` steps run in the test, neither the token nor its base64 form is in the output, apart from the one mask line, and the clone's git config holds no auth header.
- AC-92: The suite fails when `PROTECTED` gains a class that no sample path covers, and when part 2 of the installer suite uses a function defined only in part 1.
- AC-93: The hidden character check reports a lone CR, U+0085, U+2028 and U+2029 in files under `.github/` and `.claude/`. Windows line endings and images there still pass.
- AC-94: No existing check is removed or weakened. A check that is only renamed is listed with its old and new name in `docs/harness-changes.md`.
- AC-95: On the pull request's own CI run the slowest shard finishes in under 8 minutes.

### Hidden character check and workflow pins (S23) acceptance criteria

- AC-131: In any text file, the installed hidden character check reports a bidi control that follows a stray invalid byte. For a file that `.gitattributes` makes git check out in another encoding, it checks the text the commit holds.
- AC-132: Each report of that check is one line, with control characters in a file name shown escaped. A run with no file list names each submodule under `.github/` or `.claude/` that it did not check, and still passes.
- AC-133: A real PNG, JPEG, GIF, WebP or PDF passes that check in any folder. A file with only the name or only the first bytes of one is still checked, and so is an SVG.
- AC-134: `template/docs/security-checks.md` gives one command that leaves out a file or a submodule. A test runs the command as written there.
- AC-135: The CI suite fails when a file is added to or removed from `.github/workflows/`, except an added exact copy of a workflow of the same name in `template/.github/workflows/`, and when any installed workflow gains a second `permissions` key or write access.
- AC-136: The pinned-action checks pass only when the value of every `uses` key is itself a full commit. A commit in a comment, a `? uses` or escaped key, a lone CR or a NUL byte never hides an unpinned action.
- AC-137: No existing check is removed or weakened, apart from the image and PDF rule in AC-133 and the four Ctrl-C checks deleted in P1-T7-flaky-1, and a renamed check is listed with both names. The S22-fix1 record rows match what was built.
- AC-156: The workflow checks refuse a container image, in `container:`, `image:` or a service, unless it is pinned by its full digest. Every installed workflow and every one of this repository passes.
- AC-157: The workflow checks accept a list of plain quoted items, such as `branches: ["main"]`, and a comment that holds quotes. A comment that mentions `uses` or `permissions` is still refused, with or without quotes, except at the end of the `permissions:` line or, for `uses`, of a pinned `uses:` line. Each refusal says which form is accepted.

### Second feature (P1 and P2) acceptance criteria

From `docs/plan/second-feature-proposal.md`. AC-14's last sentence also changed, to allow a branch named in a marker.

- AC-52: With an approved plan and no unfinished tasks, `intent-interview` offers a new feature, creates `docs/plan/items/<id>/` and archives the root plan. With unfinished tasks it lists them and changes nothing.
- AC-53: `ux`, `architecture`, `security-plan` and `plan-approval`, and the agents they call, read and write the item's own files when an item is active. Planning a feature changes no shared file.
- AC-54: A code edit is allowed on a branch named on line 4 of exactly one approved item's marker. No match, two matches, a hostile name or a copied marker is refused.
- AC-55: `close-check.sh <id>` exits 0 only when every task row is `done`, no deferred row is `open` or `planned`, the item folder is archived whole, no live folder remains and the root marker matches the shared files. Otherwise it exits 1 and names each reason.
- AC-56: `close-feature` writes the root marker only after the owner's own yes to the shared-file diff.
- AC-57: A scripted test takes a throwaway project through feature one, close, feature two and close. The gate and hooks give the expected answer at each step, and feature two starts from the updated shared files.
- AC-58: One real run of a second feature in a test project is recorded in `docs/evals.md`, with its cost.
- AC-100: While `docs/plan/items/` exists, the gate refuses code edits when `docs`, `docs/plan`, `items` or the item folder is a symbolic link, and both Stop hooks block with a clear reason when the current `progress.md` is a link or not a regular file. With no `items/` folder nothing changes.

### Shared brain (S30) acceptance criteria

Mockups are in the shared brain section of `docs/plan/ux.md`.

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

### Honest safeguards and headers (S31 to S34) acceptance criteria

S31 replaces the PowerShell installer behind AC-30 and AC-85. Both still hold for the small script that takes its place.

- AC-101: `install.ps1` runs `install.sh` in WSL2 with the same target and options, passes back its exit code, and handles spaces, quotes, `$` and `;` in a path as plain text. With no usable WSL2 it changes nothing and says how to install it.
- AC-102: When the project's `.claude/settings.json` does not run `plan-gate.sh`, install and upgrade end with "PLAN GATE NOT ACTIVE", say what is missing, and save the template copy beside it. The owner's file is not changed.
- AC-103: The installer says the sandbox is on only when the project's settings turn it on. It warns when `jq` is missing. `--help` prints the usage and exits 0.
- AC-104: Every stack gets `.github/workflows/security.yml` with the hidden Unicode, gitleaks, new-dependency and Semgrep steps and the commit-size job, unchanged. `ci.yml` keeps only the Rust and web jobs. An upgrade adds the file, and says so when a kept, edited `ci.yml` still has its own copies.
- AC-105: The settings deny Claude's file tools reading the common credential locations in the home folder, such as `~/.ssh` and `~/.aws`. No existing deny is removed.
- AC-106: Upgrading `active-security` replaces a file the owner never edited and keeps one they did. If any file is kept, the new version is not recorded and `doctor` warns.
- AC-107: The fuzz run fails when `cargo fuzz list` fails.
- AC-108: The React snippet check exits non-zero when any test file fails, and auto-update then rejects the draft.
- AC-109: Every tracked file that is not exempt starts with a valid header. A CI check names each file that does not. An unreadable file or malformed header fails.
- AC-110: The comment ratchet ignores only a valid header of up to 6 lines. Any other new comment line still counts.

### Deferred list (S33 follow-up and S35) acceptance criteria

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
- AC-122: An ET-8 run that aborts never counts as a pass. `split.sh` works without `sha256sum` or stops with a clear message. A failed state write stops `hillclimb-state.sh`.
- AC-123: Each record or guide named for S35-T8 matches the code and the owner's decisions. The reviewers' instructions say that a finding closed only by documentation is not fixed while it still breaks a criterion as worded.
- AC-124: The scoring agent is `justicar` and the design agent is `magos` in the root `.claude/` and `template/`, with tools and models unchanged, and every check that named the old agents names the new ones with none removed or weakened.
- AC-125: The agents `designer`, `developer`, `code-reviewer`, `security-reviewer` and `reader` are `artificer`, `techmarine`, `commissar`, `inquisitor` and `servitor` in the root `.claude/` and `template/`, with tools and models unchanged. Every hook, skill, test and guide that names an agent uses the new name, no check is removed or weakened, and the state machine's role names are unchanged.
- AC-138: Auto-update rejects a Rust draft that has no test of its own. The React check stamps an entry only when a passing test really imports it, not when the import is only in a comment or a string.
- AC-139: Each gap listed for S35-T10 has a test that fails when the gap is put back.

### Rag use report (S41) and first real report (RAG) acceptance criteria

The report mockup is in the S41 section of `docs/plan/ux.md`.

- AC-170: Every new line in the `rag` call log (`RAG_MCP_LOG`) has a UTC time. Nothing else is added to the log, and older lines with no time still count.
- AC-171: With `--rag-log FILE`, the report shows searches, searches that returned nothing, refused searches and entry fetches, in total and for the last 30 days, with the first and last day. It raises `rag-unused` when the newest timed call is more than 30 days old, and `rag-empty` when at least 10 searches in the last 30 days include at least half that returned nothing. With no log, or an empty one, `rag` reads "not measured", never zero.
- AC-172: With `--rag-eval FILE` (a `hit_rate.py --out` file), the report shows hit@1, hit@3, MRR@10 and the number of queries. A run with the `hash` embedder is marked as a smoke test, not a measure of quality.
- AC-173: No query, entry id, error text, project name or file path from either file reaches a report or an error message. Log lines that cannot be read are counted and shown. If no line can be read, or the eval file is broken, the report is INCOMPLETE with exit 1.
- AC-174: One report from a real `rag` call log is recorded in `docs/evals.md`. It belongs to the later task RAG-2, not to S41.
- AC-195: The `rag` server creates its call log so that only its owner can read it. The guide says to keep the call log and the eval file outside any repo. The README check tells options with a hyphen apart. A test feeds a line the server really logged to the report.

### SRE report (S40) acceptance criteria

The report mockup is in the SRE section of `docs/plan/ux.md`.

- AC-150: `cap.sh run sre --project DIR` needs no credentials, network or model. It reads the project's harness records and writes a dated `report.md` and `report.json` outside the repo. Exit 0 means written, 1 means written but a source could not be read (marked INCOMPLETE), and 2 means refused with nothing written.
- AC-151: The report covers evals, reviewer misses, review outcomes and missing change verdicts. Every finding cites a file and line. A source that is absent reads "not measured", never zero, and outcomes whose slice cannot be worked out are shown as "slice unknown".
- AC-152: Each run marks findings new, still open or gone against the last run, and shows findings merged against findings reported.
- AC-153: A reviewer miss stays open until an eval task names it, or `docs/sre/decisions.tsv` records the owner's decision not to add one.
- AC-154: No table text and no owner quote from the records is copied into a report. It points to the line instead.
- AC-155: `cap.sh validate` accepts the capability, nothing under `template/` changes, and the full suite and lint pass. One run on this repo is recorded in `docs/evals.md`.

### Faster CI again (S51) acceptance criteria

- AC-190: Across the CI shards every suite in `tests/run-all.sh` still runs exactly once, and the two parts of `tests/root_upgrade_test.sh` together run every check of the whole suite. With no shard or part set, everything runs as before. An invalid part fails and runs nothing.
- AC-191: No check is removed or weakened. A check that now runs its cases side by side still runs every case, and fails when any case fails or does not finish.
- AC-192: On three CI runs in a row of the pull request, the slowest shard finishes in under 8 minutes.
- AC-193: The harness guard finds the same task for a commit as before, for every commit in this repository since the Baseline and for generated histories and progress records, and its check of every task's row no longer asks git about each commit and recorded base one at a time.

### One plan per feature in this repo (S50) acceptance criteria

- AC-175: `docs/plan/items/<id>/plan.md` and `APPROVED` have the same code owner and protected-path treatment as the root pair, here and in the template.
- AC-176: The harness guard finds a commit's task in the root, item and archived progress records. Moving a record unchanged between those places never changes its answer. A task id found in two records, or a linked record, fails the guard.
- AC-177: Each item records harness changes in `docs/harness-changes/<id>.md`. The guard reads those files with the existing table. The Baseline line stays in `docs/harness-changes.md` and is still pinned.
- AC-178: The SRE report counts done rows from the root, item and archived records, and cites the file each came from.
- AC-179: In a throwaway repo, two item branches that each plan, approve, record progress and add a harness row merge in either order with no conflict, and each branch's gate still picks its own item.
- AC-180: After the switch, every task unfinished on `main` is in exactly one item plan with its criteria, no finished task is, and the old plan and progress record are in the archive unchanged, apart from S50-T8's own row.
- AC-181: `inquisitor` stops when a feature's named `security.md` does not exist (a bug item may have none). Work added to a bug after its first review gets a full first-turn review. The item commands refuse a linked item folder or marker.

## Architecture

Summary of `docs/plan/architecture.md`. One transition table per machine in `docs/machines/`. A Python engine over the standard-library `sqlite3`, behind `scripts/fsm/fsm.sh`, commits state and a hash-chained history row in one transaction. A committed JSONL export rebuilds the database. `progress.md` and a compact state are generated views, so the existing hooks keep working in S1. A linter checks the tables. S1 changes no `.claude/` hook (P1 does, applied by the owner by hand because the gate protects `.claude/`); hooks move onto the engine in S2. Existing precedent: `capabilities/benchmark/hillclimb-state.sh` and `tests/hillclimb_state_test.sh`. Note: `progress-check.sh` says it deliberately checks no legal transitions, because Stop fires only at turn end; the engine checks each transition at the moment it is made.

S16 to S20: `docs/plan/architecture-gateway.md`. `cap.sh setup` reads each capability's questions from its manifest. One LiteLLM proxy and its Postgres run in Docker on the owner's computer, with the real key in the system keychain. The unattended runner gets a new capped key for each run.

S21: section "Faster CI (S21) architecture" of `docs/plan/architecture.md`. The suites run in 4 parallel jobs, `install` runs in two parts, and the two PowerShell versions run side by side.

S22: section "Checks that cannot be fooled (S22) architecture" of `docs/plan/architecture.md`. The harness guard merges one file by its path instead of whole trees, ranks which task owns a commit, and the CI suite compares `test.yml` and `check.yml` line by line.

S23: section "Hidden character check and workflow pins (S23) architecture" of `docs/plan/architecture.md`. The installed check reads both the committed text and the checkout of an encoded file, and skips real images. The CI tests read the value of each `uses` key.

S51: section "Faster CI again (S51) architecture" of `docs/plan/architecture.md`. A fifth parallel job, `root_upgrade` in two parts, the slow comment table side by side, and new weights.

P1 (rest) and P2: section "Second feature (P1 rest and P2) architecture" of `docs/plan/architecture.md`. One resolver, `item-dir.sh`, finds the plan folder for the gate, hooks and skills. A feature's design stays in its own folder until `close-feature` folds it into the shared files.

S30: `docs/plan/architecture-shared-brain.md`. Documents only: the fields and rules, agent instructions, a checklist for setting up the customer's tool, and six starter templates. No code, service or keys.

S31 to S34: section "Honest safeguards and headers (S31 to S34) architecture" of `docs/plan/architecture.md`. `install.ps1` only starts `install.sh` in WSL2. The general security checks move to their own workflow. Capability upgrades compare file hashes. One script checks headers.

S33-T3, S33-T4 and S35: no new part. Fixes stay in the files that hold the rule today (section "Deferred list (S33 follow-up and S35) architecture" of `docs/plan/architecture.md`).

S41: section "S41: rag use" of `docs/plan/architecture.md`. One new Python reader, two options and one time field in the `rag` call log. The report schema goes to 3.

S40: `docs/plan/architecture-sre.md`. Python scripts read the harness records, work out findings and write a report outside the repo. No model, network, credentials or workflow.

S50: section "One plan per feature in this repo (S50) architecture" of `docs/plan/architecture.md`. No new gate. The harness guard and the SRE report read progress records from the root, item and archive folders, and harness rows get one file per item.

## Security

Summary of `docs/plan/security.md`. No sign-in. Roles: owner, developer agent, code and security reviewers, judge; the role is declared per call and the owner's typed yes stays the real guard. Six rows for the engine: five open (planned) and one accepted by you (engine availability, with a `rebuild` recovery). The rows turn mitigated when T2, T3, T4 and T5 tests pass. No new dependency. Four P1 rows (branch name path escape, marker reuse, unparsable branch, shared files) are open (planned) and settled with you on 20/12/2026; they turn mitigated when the P1-T1 and P1-T2 tests pass.

S16 to S20: 14 rows in section "Capability setup menu and gateway (S16 to S20) security" of `docs/plan/security.md`. One accepted by the owner, and 13 open (planned), three of them with a residual risk the owner accepted. All on 22/12/2026.

S21: no new trust boundary, secret, permission or dependency (section "Faster CI (S21)" of `docs/plan/security.md`).

S22: no new trust boundary, secret, permission or dependency (section "Checks that cannot be fooled (S22)" of `docs/plan/security.md`).

S23: no new trust boundary, secret, permission or dependency (section "Hidden character check and workflow pins (S23)" of `docs/plan/security.md`). One rule becomes looser: real images and PDFs are skipped.

S51: no new trust boundary, secret, permission or dependency (section "Faster CI again (S51)" of `docs/plan/security.md`).

P1 (rest) and P2: four rows in section "Second feature (P1 rest and P2) security" of `docs/plan/security.md`, all open (planned).

S30: five rows in the shared brain section of `docs/plan/security.md`, two mitigated and three accepted by the owner on 23/12/2026, for Armature's own brain only.

S31 to S34: four rows in section "Honest safeguards and headers (S31 to S34)" of `docs/plan/security.md`, all open (planned). No new secret, permission or dependency.

S33-T3, S33-T4 and S35: four rows in section "Deferred list (S33 follow-up and S35)" of `docs/plan/security.md`, three open (planned) and one accepted. One lock file for `srt`, no new package.

S41: three rows in section "SRE rag use (S41) security" of `docs/plan/security.md`, all mitigated. No new secret, permission or dependency.

S40: four rows in the SRE section of `docs/plan/security.md`, all mitigated. The owner accepted one residual risk on 24/12/2026: a script cannot prove that a recorded decision came from the owner.

S50: five rows in section "One plan per feature in this repo (S50) security" of `docs/plan/security.md`, all open (planned). No new secret, permission or dependency.

## Cost

- Services and licences: none. SQLite and Python are already on the machine (SQLite 3.53.1 checked in this session).
- Agent tokens and time to build S1: unknown. No source yet. The slice record will log it.

- S16 to S20: tests, spikes and the self-test use a fake provider and cost nothing in model use. Gateway runs are limited by the owner's caps, with possible slight overshoot. Unknown: Claude prices and the live check cost (until S17-T1), Docker's licence terms for the owner's Mac, and container disk and memory use. Agent tokens and time to build: unknown.

- S21: standard GitHub-hosted runners are free for this public repository. Agent tokens: unknown.

- S22: no paid service. CI minutes and agent tokens: unknown.

- S23: no paid service. CI minutes and agent tokens: unknown.
- S51: no paid service. Standard GitHub-hosted runners are free for this public repository. Agent tokens: unknown.

- P1 (rest) and P2: unknown. About A$3.19 a task in one test project slice (`docs/evals.md`) would put eight agent-built tasks near A$26, as a rough guide only. No services or licences.

- S30: no new paid service. Agent tokens: unknown. The customer's tool may have its own costs.

- S31 to S34: no new service or licence. Agent tokens: unknown.

- S33-T3, S33-T4 and S35: no paid service. Agent tokens and CI minutes: unknown.

- S41: no service or licence, and no model cost per run. Agent tokens to build it: unknown.

- S40: no service or licence, and no model cost per run. Agent tokens to build it: unknown.

- S50: no paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

CI: `.github/workflows/test.yml` runs `bash tests/run-all.sh`, so adding `fsm` to the list in `tests/run-all.sh` puts the new test in CI. The new test and edits to `tests/run-all.sh` may need a reasoned row in `docs/harness-changes.md`, and an entry in `tests/fixtures/gate-tests.txt` if it counts as a gate test; to confirm in T5. Deployment: not deployed.

S16 to S20: the stub tests join `tests/run-all.sh`. S18-T5 adds a Linux Docker job and a macOS job to `.github/workflows/test.yml`, with no secrets, and needs the owner's approval. Not deployed.

S21: edits `.github/workflows/test.yml` and `.github/workflows/installer-windows-pr.yml`, approved by the owner on 22/12/2026. Not deployed.

S22: no workflow file changes. S22-T7 changes the installed `template/.github/scripts/check-hidden-unicode.sh`. Not deployed.

S23: no workflow file changes. T1, T2 and T4 change the installed `template/.github/scripts/check-hidden-unicode.sh`. Not deployed.

S51: edits two lines of `.github/workflows/test.yml` (a fifth shard). Not deployed.

P1 (rest) and P2: the new tests join `tests/run-all.sh`. No `.github/` change. Not deployed.

S30: no new tests and no `.github/` change. The existing comment and hidden-character checks cover the new files. Not deployed.

S31 to S34: S31-T2 edits both installer workflows, S32-T2 adds `security.yml` to the template, and S34-T4 adds the header check to CI. Not deployed.

S35: S35-T5 pins the `uv` version in `test.yml`, with the matching change in `tests/ci_test.sh`. S35-T2 changes scripts installed into other projects. Not deployed.

S41: no `.github/` change. Its tests join `tests/sre_test.sh` and `capabilities/rag/tests/`, which CI already runs. Not deployed.

S40: `tests/sre_test.sh` joins `tests/run-all.sh`, with a reasoned row in `docs/harness-changes.md`. No `.github/` change. Not deployed.

S50: `tests/parallel_items_test.sh` joins `tests/run-all.sh`. S50-T1 changes both `CODEOWNERS` files and the installed `check-patterns.sh`. No workflow file changes. Not deployed.

## Slices and tasks

The judge scores only the AC ids listed against a task of the slice. A per-slice check (for example a real-app screenshot) needs a task that owns it.

Each slice has a short name beside its id (for example `S1 Walking skeleton`), and each task has a Name in the table. Ids stay the key.

For a project with an app, S1 is the walking skeleton: the boot and one end-to-end flow, with VERIFY evidence. S1 is approved by the owner before S2 starts. A library with no app is exempt.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P1-T1 | Gate tests per item | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | tests/hooks_test.sh | 200 | for generated item ids and marker states, a code edit is allowed only when that item's marker matches its plan hash; any hostile id is denied |
| P1-T2 | Gate resolves item from branch (owner edits by hand) | P1 | AC-14, AC-15, AC-18, AC-19, AC-20 | .claude/hooks/plan-gate.sh, template/.claude/hooks/plan-gate.sh | 120 | same properties as P1-T1 pass |
| P1-T3a | Planning skills and agents use the item folder | P1 | AC-16, AC-17, AC-52, AC-53 | `template/.claude/skills/{intent-interview,ux,architecture,security-plan,plan-approval}/SKILL.md` (`plan-approval` writes the branch on line 4), `template/.claude/agents/{architect,designer,code-reviewer}.md` (closes P1-T3-code-11), `tests/template_test.sh`, `docs/harness-changes.md` | 300 | n/a, prose with static checks |
| P1-T4 | Docs, installer and template tests | P1 | AC-17, AC-18 | docs/plan-gate.md, README.md, template/docs/, install.sh, tests/template_test.sh, tests/install_test.sh | 200 | n/a, example tests only; existing install tests pass unchanged |
| P1-T5 | Shared resolver, hooks and settings | P1 | AC-18, AC-19, AC-21 | `template/.claude/hooks/{item-dir,plan-gate,progress-check,review-check}.sh`, `template/.claude/settings.json`, `tests/hooks_test.sh`, `docs/harness-changes.md` | 350 | gate and hooks resolve the same folder for any generated branch and id; no `items/` folder gives today's answers |
| P1-T6 | Branch named in the marker, and link protections | P1 | AC-14, AC-15, AC-54, AC-100 | `template/.claude/hooks/{item-dir,plan-gate,progress-check,review-check}.sh`, the same four files in root `.claude/hooks/` (copied after the owner accepts them, see below), `tests/hooks_test.sh`, `docs/harness-changes.md` | 260 | for generated branch names and marker sets, allowed only when exactly one marker matches; for a link at any of the guarded places, the gate never opens and the Stop hooks never pass silently |
| P1-T7 | Guide is live | P1 | AC-17, AC-18 | `template/docs/parallel-items.md` (removes "not yet active"; closes P1-T4-code-3, sec-2, sec-3), `docs/plan-gate.md`, `README.md` | 120 | n/a, docs |
| S1-T1 | Task table and linter | S1 | AC-2 | docs/machines/task.json, scripts/fsm/lint.py, tests/fsm_test.sh | 220 | lint passes a valid table; any single mutation (dropped target, duplicate event, unknown role, orphan state) fails lint |
| S1-T2 | Engine core: transition, roles, argument checks | S1 | AC-1, AC-7, AC-9 | scripts/fsm/fsm.py, scripts/fsm/fsm.sh, tests/fsm_test.sh | 300 | seeded random event walks never leave the table's states; an illegal event leaves state and history unchanged; hostile strings are refused |
| S1-T3 | Hash chain, export, verify, rebuild | S1 | AC-3, AC-4 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | rebuild(export(history)) gives the same state; any single-row edit, removal or reorder fails verify |
| S1-T4 | Generated views: progress rows and compact state | S1 | AC-5, AC-6 | scripts/fsm/fsm.py, tests/fsm_test.sh | 250 | the generated file is accepted by both Stop hooks; generating twice gives identical bytes |
| S1-T5 | Import of existing rows, run-all wiring, docs | S1 | AC-8 | scripts/fsm/fsm.py, tests/run-all.sh, tests/fsm_test.sh, docs/harness-changes.md | 250 | import then generate reproduces every row's id, state and turn |

P1-T5 and P1-T3 are done (PR #179). Build order for the rest of P1: P1-T6, P1-T3a, P1-T7. P1-T3a holds what P1-T3 did not cover. Tasks edit `template/.claude/`. `tests/hooks_test.sh` needs the four root hooks to match the template, so in P1-T6 they are copied, byte for byte, in the same pull request once both reviews are in and the owner has accepted them. The developer never edits root `.claude/`. All other root copies arrive in P2-T4.

### Close a feature (P2) tasks

Built after P1 and before S17.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| P2-T1 | Close check | P2 Close a feature | AC-55 | `template/.claude/skills/close-feature/close-check.sh`, `tests/close_feature_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 280 | for generated row states, exit 0 only when all conditions hold; row order never matters; running it changes no file |
| P2-T2 | Close skill | P2 Close a feature | AC-56 | `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md` (points to it after the last slice), `tests/template_test.sh`, `docs/harness-changes.md`, `README.md` | 180 | n/a, prose with static checks |
| P2-T3 | Two features, start to finish | P2 Close a feature | AC-57 | `tests/two_features_test.sh`, `tests/run-all.sh` | 250 | n/a, one scripted scenario |
| P2-T4 | Upgrade this repo and do a real run **[owner]** | P2 Close a feature | AC-58 | root `.claude/` through `install.sh --upgrade`, `docs/evals.md` | 40 | n/a |

### Long runs (S10 to S14) tasks

Slices: S10 Shared PR check in CI, S11 Irreversible-command denies, S12 Review guide and code owners, S13 Cloud Stop hook, S14 Slim CLAUDE.md and upgrade reach. Rows already `done` in `progress.md` stay here so every AC has an owner. No app, so the walking skeleton does not apply.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S10-T1 | Native-feature spike | S10 Shared PR check in CI | AC-28 | `docs/spikes/s10-native-features.md`: each fact gets a doc URL and a quote, or "unknown". Covers `CLAUDE_CODE_REMOTE`; Stop hook exit 2, stderr, `systemMessage` and `stop_hook_active`; how deny rules merge between `--settings` and project settings; Bash deny prefix matching and compound commands; whether Claude Code's GitHub review reads `REVIEW.md`; whether agent and skill descriptions load natively; GitHub `pull_request_target` behaviour; branch-protection availability by plan; admin bypass. An unknown that blocks a later task goes to the owner before that task | 80 | n/a: research note, no logic |
| S10-T2 | Check patterns home | S10 Shared PR check in CI | AC-22, AC-29 | Add `template/.github/scripts/check-patterns.sh` with `TEST_PATH_RE`, `PROTECTED` and the skip, marker and assert patterns, moved without change. Add `.github/scripts/`, `.github/CODEOWNERS` and `REVIEW.md` to `PROTECTED`, which is stricter (AC-29). `git-safe.sh` and the autonomous `check.sh` source the file. Update the arm B `_lib` copy list in `capabilities/benchmark` if it copies git-safe.sh | 120 | `PROTECTED` matches every listed path at the root and nested. It never matches `docs/**/*.md` other than `docs/plan/APPROVED` and `plan.md`. `TEST_PATH_RE` gives the same result as before for 500 generated paths |
| S10-T3 | PR check script | S10 Shared PR check in CI | AC-22, AC-29 | `template/.github/scripts/check.sh`: the three check functions move out of `capabilities/autonomous/check.sh`, which sources them and keeps its own three. The CLI follows the contract above. New `tests/pr_check_test.sh` with fixture repos covers: deleted test, shortened test, added skip marker, changed protected file and changed `check.sh` all fail; a docs-only change passes; usage errors exit 2. `tests/autonomous_check_test.sh` is unchanged and still passes | 300 | Never panics: any argument list exits 0, 1 or 2. Generated docs-only diffs always pass. Any generated diff that touches a protected path always fails. Output lines are plain characters only |
| S10-T4 | CI job and upgrade reach | S10 Shared PR check in CI | AC-22, AC-30 | `template/.github/workflows/check.yml` with job `check`, trigger `pull_request_target` (D-2), `permissions: contents: read`, pinned checkout SHA, `persist-credentials: false` and `fetch-depth: 0`. The checkout step takes the default branch only, with no `ref:` naming the PR. The PR head commit arrives as git objects through `git fetch --no-tags origin <head sha>` (an anonymous fetch is enough in a public repo; a private repo needs a read token in the fetch step only). It is never checked out into a working tree. The default branch's copy of `check.sh` reads it with `--head <head sha>`. Nothing from the PR is checked out, sourced, installed or run. Add `.github/workflows/check.yml` to the replace set in `install.sh` and `install.ps1`. `ci_test.sh` checks the trigger, permissions, pin, credentials and job id. It also checks that no checkout step has a `ref:`, that no `run:` line names a path outside that checkout, and that `secrets.` appears nowhere. A paired install check (bash and pwsh) covers "upgrade replaces an unedited check.yml and keeps an edited one" | 250 | The replace-set decision for any path is the same in both installers (parity property over the template file list) |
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

### Deferred fixes (S15) tasks

One slice, S15 Deferred fixes, for the rows the owner chose on 22/12/2026 ("Owner decisions on S10 to S14 rows" in `docs/plan/deferred.md`). Design reasons are in `docs/plan/architecture.md`, "Deferred fixes (S15)". No app, so the walking skeleton does not apply. S15-T7 was added the same day by card "Add a task to S15 (Recommended)", for a fault found during S15-T3. Order: T1 before T2; T7 before T6; T6 last; T3, T4, T5 and T7 otherwise stand alone. Each task adds the reasoned `docs/harness-changes.md` rows that `tests/harness_guard_test.sh` asks for, and no existing check is removed, renamed or loosened.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S15-T1 | Deny-glob facts | S15 Deferred fixes | AC-32, AC-36 | `docs/spikes/s10-native-features.md` only. Add to fact 4 a quote and URL from the Claude Code permissions page, or "unknown", for: (a) may `*` sit in the middle of a `Bash(...)` rule, and does it match across spaces; (b) can a rule express a set of letters, such as any short-flag cluster holding `f`; (c) does a trailing ` *` also match the bare command when the rule has an earlier `*`. If (a) is no or unknown, stop and ask the owner before S15-T2. Point the fact 4 consequence line at `template/docs/bash-sandbox.md` as the home of the gap list. Reword the billing line to say only page summaries were read. Retitle the last section so it no longer starts with "None" above two bullets | 30 | n/a: research note |
| S15-T2 | Git deny gaps | S15 Deferred fixes | AC-32 | `template/.claude/settings.json`, `capabilities/autonomous/settings.unattended.json`, `tests/autonomous_settings_test.sh`, `template/docs/bash-sandbox.md`, `capabilities/autonomous/README.md`, `docs/harness-changes.md`. Add to both deny lists the rules in the architecture table "S15 deny rules". The test gets one helper that treats each deny as a glob, plus a table of denied and allowed commands. The sandbox doc updates its lists of what is denied and what still gets through. The README gets one line: the unattended list repeats every template entry, even where `Bash(gh:*)` already covers it, so the drift test can compare text | 150 | For generated branch names, `git push`, `git push origin <name>` and `git push -u origin <name>` match no deny. Each listed push flag, put at any position in a generated push, matches one. The drift property still holds |
| S15-T3 | Stop hook runs the base check | S15 Deferred fixes | AC-33 | `template/.claude/hooks/cloud-check.sh`, `tests/cloud_check_test.sh`, `docs/harness-changes.md`. Copy `check.sh` and `check-patterns.sh` out of the base commit with `git cat-file blob` into a private `mktemp -d` folder, removed on exit, and run that copy. If the base has no such files, print the existing "was not run" note. Set `GIT_NO_REPLACE_OBJECTS=1` and `GIT_GRAFT_FILE=/dev/null` once at the start. Run the copy under `timeout` with a `CHECK_SECS=120` constant; a timeout falls into the existing "could not run" note. When the retry count cannot be saved, say that instead of "after 3 tries". End the script so it exits 2 only on 2, otherwise 0. The test fixtures commit their stub `check.sh`, because the hook no longer reads the working tree | 180 | For generated working-tree edits to the two scripts (deleted, `exit 0`, garbage, emptied patterns), the exit code follows the base copy. For every single byte, the hook's filter and `clean()` in `check.sh` keep the same characters. Exit code is always 0 or 2, also with stdout closed |
| S15-T4 | Installer reminder and upgrade docs | S15 Deferred fixes | AC-34 | `install.sh`, `install.ps1`, `tests/install_test.sh`, `tests/install.tests.ps1`, `docs/installer.md`. Before the closing "Done" line, both installers print one fixed-text reminder when `.github/CODEOWNERS` is a plain file that still holds `@your-github-handle`. The emptied-files upgrade fixture gets an owner-edited `CODEOWNERS` that must come through byte-equal. The "old base" fixture gets a check that no "the template no longer has" note is printed for a line of the dropped Agents section. `docs/installer.md`: the upgrade also prints an added line for the failed-check rule; no note is printed for a dropped line the owner already deleted or reworded; the deny rules stop the edit tools, not a Bash command, so root `CLAUDE.md` is owner-only by rule | 120 | n/a: one fixed message on one condition. Paired example checks in bash and PowerShell |
| S15-T5 | Honest CI and upgrade counts | S15 Deferred fixes | AC-35 | `tests/ci_test.sh`, `tests/root_upgrade_test.sh`, `tests/template_test.sh`, `docs/harness-changes.md`. `ci_test.sh`: while the `bash` job sets `ARMATURE_SKIP_FSM`, the `fsm` job must run `bash tests/fsm_test.sh`, using the existing `guard_step_ok` in strict mode and `job_has` for no `needs:`; refused variants for a missing job, `if:`, `continue-on-error` and `needs:`. `root_upgrade_test.sh`: a small `suite_verdict` function returns pass, fail or skip, and the last line reports skipped suites. `template_test.sh`: a fake ledger row with a real path and a missing test name is refused. `test.yml` is not edited | 90 | `suite_verdict`, over all four pairs of clone and root results: pass only when the clone passes, skip only when both fail, otherwise fail |
| S15-T6 | Records match the build | S15 Deferred fixes | AC-36 | `docs/plan/security.md`, `docs/plan/architecture.md`, `docs/harness-changes.md`. The row-by-row edits are in the architecture section "S15 record edits" | 60 | n/a: records only |
| S15-T7 | Subfolder project check | S15 Deferred fixes | AC-37 | `template/.github/scripts/check.sh`, `tests/pr_check_test.sh`, `template/docs/security-checks.md`, `docs/harness-changes.md`. Built before S15-T6. In `check.sh`, `init_checks` reads the project's folder prefix from git once; `check_tests` looks up the line counts by the repo-root path; `check_protected` matches each path as it is and with the prefix removed. `check-patterns.sh`, `check.yml` and the hook are not edited. The Merge gate section of the doc gets the subfolder note from the architecture section "S15 subfolder projects" | 90 | For generated changes (test grown, shortened or deleted; protected path; docs only), the same change made in a root project and in a subfolder project gives the same exit code and the same PASS or FAIL per check. A protected path in the subfolder always fails |

Deferred rows each task closes (42 in all: the 38 first chosen and 4 found while building S15-T2 and S15-T3), its proof, and the files that need your acceptance:

| Task id | Closes | VERIFY | Needs owner acceptance |
|---|---|---|---|
| S15-T1 | S10-T1-code-5, S10-T1-sec-1, S10-T1-sec-6 | Each of (a), (b), (c) shows a URL and quote, or "unknown" | none |
| S15-T2 | S11-T1-code-1, code-2, code-3, sec-3, sec-4, sec-5, sec-6, sec-7 | `bash tests/autonomous_settings_test.sh` and `bash tests/harness_guard_test.sh` pass | `template/.claude/settings.json` (protected); `settings.unattended.json` and the README (harness paths); `tests/autonomous_settings_test.sh` (gate test) |
| S15-T3 | S13-T2-code-1, code-4, sec-3, sec-4, sec-5, sec-6, sec-8, sec-9 | `bash tests/cloud_check_test.sh` passes, with the clone transcript showing exit 2 after the session's `check.sh` is replaced by `exit 0` | `template/.claude/hooks/cloud-check.sh` (protected); `tests/cloud_check_test.sh` (gate test) |
| S15-T4 | S12-T2-sec-4, S12-fix1-sec-1, S14-T1-sec-2, S14-T4-code-1, S14-T4-code-2, S14-T4-sec-1 | `bash tests/install_test.sh` and `bash tests/install_parity_test.sh` pass; `pwsh -File tests/install.tests.ps1` passes in the CI `pwsh` job if `pwsh` is not installed locally | none |
| S15-T5 | S14-fix2-code-1, S14-fix2-sec-1, S14-T5-sec-6, S14-T3-sec-2 | `bash tests/ci_test.sh`, `bash tests/template_test.sh` and `bash tests/root_upgrade_test.sh` pass, the last with its skipped count shown | `tests/ci_test.sh` and `tests/template_test.sh` (gate tests) |
| S15-T6 | S10-T1-sec-4, S10-T2-sec-6, S10-fix1-sec-1, S10-fix3-sec-5, S13-T1-sec-4, S13-T2-sec-7, S14-T3-sec-3, S14-T3-sec-4, S14-T3-sec-5, S15-T2-sec-3, S15-T3-sec-2, S15-T3-sec-3 | `bash tests/harness_guard_test.sh`, then `bash tests/run-all.sh` for the slice; each row marked mitigated names a check found in its test file | none |
| S15-T7 | S15-T3-sec-6 | `bash tests/pr_check_test.sh`, `bash tests/autonomous_check_test.sh`, `bash tests/cloud_check_test.sh`, `bash tests/ci_test.sh` and `bash tests/harness_guard_test.sh` pass; the new subfolder checks are shown failing before the fix | `template/.github/scripts/check.sh` (protected); `tests/pr_check_test.sh` (gate test) |

Checked at the end of S15: AC-32 by S15-T2; AC-33 by S15-T3; AC-34 by S15-T4; AC-35 by S15-T5; AC-36 by S15-T1 and S15-T6; AC-37 by S15-T7; `bash tests/run-all.sh` by S15-T6. The fixes reach this repo's own `.claude/` only when the owner runs `bash install.sh --upgrade .` after the merge.

### Capability setup menu and gateway (S16 to S20) tasks

Full design: `docs/plan/architecture-gateway.md`. Build order S16 to S20; S17 can run beside S16. If an S17 result breaks an agreed criterion, work stops and the owner decides before S18. No app, so the walking skeleton is exempt. **[owner]** marks a task that needs the owner's approval or their Mac.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S16-T1 | Setup block in manifests | S16 Setup menu for existing capabilities | AC-40 | `cap.sh` (`validate_one`: `setup`, optional `check` and `current` commands), `capabilities/README.md`, `tests/capabilities_test.sh` | 200 | Every existing manifest stays valid. Any single broken field in a valid setup block fails `validate`. `validate` always ends in 0 or 1 on any JSON |
| S16-T2 | Prompt helpers | S16 Setup menu for existing capabilities | AC-38, AC-40 | `capabilities/_lib/ask.sh`, `tests/ask_test.sh`, `tests/pty_run.py` (standard library), `tests/run-all.sh`, `docs/harness-changes.md`. Hidden input turns echo back on after Ctrl-C | 280 | A pick list is accepted only if every number is on the menu, and repeats collapse to one. A typed value is either refused or meets its type. A secret never appears in output. End of input always means "no" |
| S16-T3 | Numbered menu | S16 Setup menu for existing capabilities | AC-38, AC-39, AC-40 | `capabilities/_lib/setup.sh`, `cap.sh`, `tests/cap_setup_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. List, picks, requirement check, "continue with the rest", questions, summary, yes. One failure does not stop the others and the exit code is 1 | 350 | For any set of picks and failures, the recorded set equals the set that installed successfully. Without a yes, no installer is called and no file changes |
| S16-T4 | Setup without prompts | S16 Setup menu for existing capabilities | AC-41 | `capabilities/_lib/setup.sh`, `cap.sh`, `tests/cap_setup_test.sh`. `--add`, `--set`, `--secret-stdin`, `--yes`. Refuses at once without a terminal when anything needed is missing, and names the missing flag | 200 | Same answers by prompt or by flag give the same installer arguments. A secret never reaches an argument list |
| S16-T5 | rag and active-security questions | S16 Setup menu for existing capabilities | AC-40 | `rag/capability.json` (source repo, start now), `active-security/capability.json` (notes only: its scope file is the owner's authorisation, so the menu does not fill it in), `tests/cap_setup_test.sh`, `README.md`, `capabilities/README.md` | 150 | n/a: data and docs. Example tests with stub installers |
| S17-T1 | Image and model pins | S17 Gateway spikes | AC-43, AC-46 | `docs/spikes/s17-pins.md`. Newest stable LiteLLM release that is at least 30 days old on the pin date, has no open advisory against it, and passes the signature check on its digest. (v1.114.2, dated 19/12/2026, is too new today.) A Postgres digest. Both must cover amd64 and arm64. Exact `opus`, `sonnet` and `haiku` ids and every price field from Anthropic's pages, with URL and date | 80 | n/a: research note |
| S17-T2 | LiteLLM behaviour | S17 Gateway spikes | AC-43, AC-44, AC-45, AC-46 | `docs/spikes/s17-litellm.md` and throwaway scripts kept in the note. (a) Messages route: headers, system array, streaming and error bodies pass unchanged. (b) Each cap refuses separately and the fake server gets no request. (c) Team = project works without a paid licence. (d) Calendar month or rolling 30 days. (e) Stopping Postgres makes requests fail, not pass. (f) A deleted or expired key is refused at once, or how long it lingers. (g) A run key is refused on key, team, model, config and spend routes, and on any provider pass-through route that skips the model list or pricing. (h) Real key, admin key and a marked prompt are absent from logs, database and `docker inspect`. (i) How soon spend is final after a run, and whether it survives key deletion and a crash. (j) Changing a cap keeps spend. (k) JSON config, telemetry off, prices taken from our file and not fetched. (l) Entry script works in the image. (m) What cached, long-context and server-tool tokens cost in LiteLLM compared with Anthropic's price page | 250 | n/a: research note |
| S17-T3 | Isolation **[owner: runs the Mac part]** | S17 Gateway spikes | AC-44, AC-47 | `docs/spikes/s17-isolation.md`. Real `claude`, unattended settings and a fake server that scripts an allowed command, so no paid call. From inside the sandbox, try the keychain command, the Docker socket, the gateway port, the container's address and other processes' environments. Also: storing a secret with no value in the arguments; keychain prompts on macOS, over SSH and when locked; which model claude asks for when no model is set; whether a saved subscription login is ignored | 200 | n/a: research note |
| S18-T1 | Pins and config generator | S18 Local gateway | AC-43, AC-46 | `capabilities/gateway/{images.json,models.json,config.jq}`, `tests/gateway_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md` | 250 | Any generated config has exactly the three pinned models, no fallback, prices above zero and the given caps. Any missing or zero price, floating tag, provider other than `anthropic`, or release under 30 days old at its pin date is refused |
| S18-T2 | Keychain adapter | S18 Local gateway | AC-44 | `capabilities/gateway/secrets.sh`, `tests/gateway_test.sh`, with stub `security` and `secret-tool` | 220 | Set then get returns the same bytes for any printable secret. No stub ever sees a secret in its arguments. A missing or locked keychain is an error, never an empty value |
| S18-T3 | Start, stop and health | S18 Local gateway | AC-42, AC-43 | `capabilities/gateway/{compose.yml,entry.sh,lib.sh,gateway.sh}`, `tests/gateway_test.sh`. Order: verify signature on the pinned digest, pull, start, pass secrets, wait for health. `cosign` is a listed requirement | 340 | A failed or missing signature check never reaches a `docker` pull or start. Every published port starts with `127.0.0.1`. Start twice equals start once |
| S18-T4 | Fake provider and self-test | S18 Local gateway | AC-43, AC-44, AC-45, AC-46, AC-50 | `capabilities/gateway/{fake_upstream.py,selftest.sh}`, `tests/gateway_e2e_test.sh`. A separate throwaway Compose project with a fake key, using the LiteLLM image's own Python for the fake server. Checks run, project and monthly caps one at a time, three models, an unknown model, no switch on failure or spent cap, database loss, revocation and "key not visible" | 380 | For any order of the three caps, the lowest remaining one refuses. The self-test never reads the keychain and never contacts Anthropic |
| S18-T5 | End-to-end CI jobs **[owner approves `.github/` edit]** | S18 Local gateway | AC-43, AC-45, AC-50 | `.github/workflows/test.yml`, `tests/ci_test.sh`. Linux job: real Docker, signature check and `gateway_e2e_test.sh`. macOS job: menu, prompt and keychain tests without Docker. No secrets, read-only, pinned actions | 90 | n/a: config. Example checks only |
| S19-T1 | Enrol a project | S19 Unattended runs use the gateway | AC-42, AC-47 | `capabilities/_lib/{record.sh,gateway-enrolled.sh}`, `cap.sh` (uses `record.sh`), `capabilities/gateway/install.sh` (`install`), `tests/{gateway_test.sh,capabilities_test.sh}` | 380 | Enrolling twice gives the same state. Run, project and monthly caps out of order are refused. A project in either list counts as enrolled. A damaged record is refused, not read as "no" |
| S19-T2 | Run keys | S19 Unattended runs use the gateway | AC-44, AC-45 | `capabilities/gateway/run-key.sh`, `tests/gateway_test.sh` | 250 | Lifetime is never longer than the time cap plus five minutes. Any failure before minting prints no key. `end` can be called twice |
| S19-T3 | Runner uses the gateway | S19 Unattended runs use the gateway | AC-44, AC-45, AC-47 | `capabilities/autonomous/{run.sh,README.md}`, `capabilities/_lib/claude-run.sh`, `capabilities/benchmark/run-pilot.sh` (copy list), `tests/{autonomous_test.sh,benchmark_pilot_test.sh}`, `docs/harness-changes.md` (harness path, reasoned row) | 330 | Not enrolled: claude gets the same arguments and environment as before, for any caller environment. Enrolled: no `ANTHROPIC_*` or `CLAUDE_CODE_*` value from the caller gets through. Done, stop, error, timeout and signal all end with a revoke call. An unhealthy gateway never starts claude |
| S20-T1 | Status | S20 Gateway in the menu | AC-48 | `capabilities/gateway/install.sh` (`status`), `tests/gateway_test.sh`. Unknown spend is shown as `unknown`, never as zero | 150 | Exit 0 only when healthy. Any API answer, however malformed, gives plain text and no secret |
| S20-T2 | Removal | S20 Gateway in the menu | AC-49 | `capabilities/gateway/install.sh` (`uninstall`, `--wipe`, `--yes`), `cap.sh` (drops an empty local record and its folder), `tests/{gateway_test.sh,capabilities_test.sh}`. Asks before removing the last project. Refuses, with nothing changed, when Docker is not running or `--wipe` would delete other projects' history. The one existing check that reads the emptied record is changed to accept its absence, with the reason in the commit | 280 | For any sequence of add and remove, the containers and real key exist exactly while at least one project is enrolled. The volume goes only with `--wipe`. Project files are the same before and after |
| S20-T3 | Menu entry and live check | S20 Gateway in the menu | AC-40, AC-42, AC-50 | `capabilities/gateway/{capability.json,README.md,gateway.sh}` (`check`, `current`, `check-live`), `capabilities/README.md`, `README.md`, `tests/gateway_test.sh`. Setup runs the self-test before it finishes. `check-live` sends one small request per model through a capped key, and only after a typed yes. It is refused without a terminal | 300 | `current` never prints a secret. `check-live` makes no request without a yes |
| S20-T4 | Clean-machine proof **[owner runs the Mac part and approves any live check]** | S20 Gateway in the menu | AC-42, AC-44, AC-48, AC-49 | `tests/gateway_e2e_test.sh`, `docs/plan/evidence/gateway-setup.md`. Linux in CI: setup by flags, run, status, removal. macOS: the owner runs the menu once and keeps the transcript, because no CI coverage of Docker on macOS is assumed | 180 | n/a: end-to-end examples |

### BUG-8 rag ports on this computer only

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FIX-8 | rag ports on this computer only | BUG-8 | AC-51 | `capabilities/rag/docker-compose.yml` (bind both published ports to `127.0.0.1`), `tests/rag_install_test.sh`, `capabilities/rag/README.md` | 30 | n/a: a two-line config change. Example test only |

### Faster CI (S21) tasks

Order T1, T2, T3. Each task adds its reasoned rows to `docs/harness-changes.md`. The owner's approval of 22/12/2026 covers both workflow files and the `tests/ci_test.sh` changes, including the exact concurrency line it requires.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S21-T1 | Shards and install parts | S21 Faster CI | AC-82, AC-83, AC-86 | `tests/run-all.sh` (`ARMATURE_SHARD`), `tests/install_test.sh` (`ARMATURE_INSTALL_PART`), `tests/ci_test.sh`, `docs/harness-changes.md` | 200 | For shard counts 1 to 8 and generated suite lists, every suite runs in exactly one shard. Any malformed or out-of-range shard or part exits non-zero and runs nothing |
| S21-T2 | Parallel suite jobs | S21 Faster CI | AC-84, AC-86 | `.github/workflows/test.yml`, `tests/run-all.sh` (`ARMATURE_SKIP_GUARD`), `tests/ci_test.sh`, `docs/harness-changes.md` | 150 | The guard is skipped only when the variable is exactly 1. The shards named in the workflow are exactly 1 to n |
| S21-T3 | Windows side by side, main never cancelled | S21 Faster CI | AC-85, AC-86 | `.github/workflows/test.yml`, `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh`, `docs/harness-changes.md` | 100 | n/a: workflow configuration. Example checks and refused variants |

### Checks that cannot be fooled (S22) tasks

Order T1 to T9. A task that changes a gate test file adds its reasoned rows to `docs/harness-changes.md`. S22-T7 is **[owner]**: it changes a script installed into other projects.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S22-T1 | Merges and file names in the guard | S22 Checks that cannot be fooled | AC-87, AC-94 | `tests/harness_guard_test.sh`, `docs/harness-changes.md`. Closes S10-fix3-code-1, S10-fix3-code-2, S10-fix3-sec-1, S10-fix3-sec-2, S10-fix3-sec-3, S10-fix3-sec-4, S10-fix3-sec-6, S10-fix3-sec-7 | 170 | For generated two-parent merges, the skip applies only when the file's mode and bytes equal a clean three-way merge of that one path |
| S22-T2 | Who owns a commit | S22 Checks that cannot be fooled | AC-88, AC-94 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` (also row 25), `docs/plan/security.md` (row at line 54). Closes S1-fix8-code-6, S10-fix1-code-1, S10-fix1-sec-2, S10-fix1-sec-3, S10-T5-code-3, S10-T5-sec-3 | 150 | For generated rows on one base, in any order, the winner has the best rank, and an uncommitted edit never goes to a row with a head in history |
| S22-T3 | Shared helpers for the CI checks | S22 Checks that cannot be fooled | AC-90, AC-92, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md`. Closes S8.5-T1-code-5, S21-T1-sec-3, S21-T2-code-3, S21-T3-code-1 | 200 | `absent` is true only for grep exit 1, over generated text, patterns and missing files |
| S22-T4 | Exact test.yml | S22 Checks that cannot be fooled | AC-89, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md`. Closes S8.3-T1-sec-3, S8.3-T1-sec-4, S8.3-T1-sec-5, S8.4-T1-sec-1, S8.4-T1-sec-4, S15-T5-sec-1, S21-T2-code-1, S21-T2-sec-2, S21-merge1-code-1 | 180 | The existing decoy sweep, run over every line of the `bash` and `fsm` jobs, is refused exactly when it changes what runs |
| S22-T5 | Exact check.yml and token tests | S22 Checks that cannot be fooled | AC-89, AC-91, AC-94 | `tests/ci_test.sh`, `docs/harness-changes.md`. Closes S10-T4-code-4, S10-T4-sec-5 | 120 | The same decoy sweep over every line of `check.yml` |
| S22-T6 | Every protected class has a sample | S22 Checks that cannot be fooled | AC-92, AC-94 | `tests/check_patterns_test.sh`. Closes S12-T2-sec-6 | 60 | Every top-level alternative in `PROTECTED` matches at least one sample; an added random class with no sample is refused |
| S22-T7 | Hidden line breaks **[owner]** | S22 Checks that cannot be fooled | AC-93, AC-94, AC-95 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh`. Closes S8.5-T1-sec-2 | 80 | For generated text, a lone CR, U+0085, U+2028 or U+2029 is reported in a `.github/` file, and the same text with only LF or CRLF is not |
| S22-T8 | Shard timings | S22 Checks that cannot be fooled | AC-94, AC-95 | `tests/run-all.sh` (the numbers in `weight()` only), `tests/ci_test.sh` (only the check that the two install parts land in different shards), `docs/harness-changes.md`. Closes S21-T2-code-2 | 20 | The existing generated shard partitions still run every suite exactly once |
| S22-T9 | Five-run shard timings | S22 Checks that cannot be fooled | AC-94, AC-95 | `tests/run-all.sh` (the numbers in `weight()` only), `docs/harness-changes.md` | 20 | The existing generated shard partitions still run every suite exactly once |

### Hidden character check and workflow pins (S23) tasks

Order T1 to T3. T1 and T2 are **[owner]**: they change a script installed into other projects. A task that changes a gate test file adds its reasoned rows to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S23-T1 | Hidden characters that slip through **[owner]** | S23 Hidden character check and workflow pins | AC-131, AC-132, AC-137 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh`. Closes S22-T7-code-4, S22-T7-sec-2, S22-T7-sec-3, S22-T7-sec-4 | 160 | For generated text with stray bytes before or after it, a bidi control in a text file is always reported; for generated file names, every report is exactly one line |
| S23-T2 | Images, and leaving a file out **[owner]** | S23 Hidden character check and workflow pins | AC-133, AC-134, AC-137 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/security_checks_test.sh` (the check "a PDF is still scanned for the other characters" is replaced by its opposite). Closes S22-T7-code-3, S23-T1-code-4, S23-T1-code-5, S23-T1-sec-5, S23-T1-sec-6, S23-T1-sec-7, S23-T1-sec-8 | 190 | For generated content, a file is skipped only when both its name and its first bytes say the same image type or PDF |
| S23-T3 | Workflow files, permissions and pins | S23 Hidden character check and workflow pins | AC-135, AC-136, AC-137 | `tests/_lib.sh`, `tests/ci_test.sh`, `tests/template_test.sh`, `docs/harness-changes.md`. Closes S22-T4-sec-4, S22-T4-sec-5, S22-fix1-code-1, S22-fix1-code-2, S22-fix1-code-3, S22-fix1-sec-1, S22-fix1-sec-2, S22-fix1-sec-3 | 190 | For generated workflows, `actions_pinned` is true only when there is a `uses` key and the value of every one is a full commit, wherever comments, CRs, NULs and other key spellings are added |
| S23-T4 | The seven notes left from S23 **[owner]** | S23 Hidden character check and workflow pins | AC-132, AC-137, AC-156, AC-157 | `template/.github/scripts/check-hidden-unicode.sh`, `template/docs/security-checks.md`, `tests/{_lib,ci_test,template_test,active_security_test,security_checks_test}.sh`, `docs/harness-changes.md`. Closes S23-T2-sec-7, S23-T2-sec-9, S23-T3-code-5, S23-T3-sec-4, S23-T3-sec-5, S23-T3-sec-6, S23-T3-sec-7 | 170 | For generated workflows with a container image, `actions_pinned` is true only when every image ends in a full digest |
| P1-T7-flaky-1 | Delete the flaky Ctrl-C checks | S23 Hidden character check and workflow pins | AC-137 | `tests/ask_test.sh`, `docs/harness-changes.md` | 10 | n/a: deletes four checks |

### Faster CI again (S51) tasks

Order T1, T2, T3. The new weights are measured after T1, and the three runs of AC-192 start again after T3. T2 is **[owner]**: it changes a workflow file. A task that changes a gate test file adds its reasoned rows to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S51-T1 | Comment table side by side | S51 Faster CI again | AC-191 | `tests/ci_test.sh`, `docs/harness-changes.md` | 60 | n/a: the table already tries every case; a seeded wrong case, and a worker that dies, must each fail the check |
| S51-T2 | Two upgrade parts and a fifth shard **[owner]** | S51 Faster CI again | AC-190, AC-191, AC-192 | `tests/root_upgrade_test.sh` (`ARMATURE_ROOT_UPGRADE_PART`), `tests/run-all.sh`, `tests/ci_test.sh`, `.github/workflows/test.yml`, `docs/harness-changes.md` | 150 | The existing generated shard partitions still run every suite, and each part, exactly once. Any malformed part exits non-zero and runs nothing |
| S51-T3 | Faster task lookup in the guard | S51 Faster CI again | AC-191, AC-192, AC-193 | `tests/harness_guard_test.sh`, `tests/run-all.sh` (the weight of `root_upgrade:1` only), `docs/harness-changes.md` | 120 | For generated histories with merges and side branches, and generated progress rows with shared bases, missing commits and heads, the new lookup gives the same task as the old one |

### Shared brain (S30) tasks

Order T1, T2, T3, T4. T3 needs the owner to choose the tool first.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S30-T1 | Pattern and agent instructions | S30 Shared brain pattern | AC-71, AC-72, AC-73, AC-74, AC-75, AC-76, AC-77, AC-78, AC-79, AC-81 | `patterns/shared-brain/{README.md,AGENT.md}`, a link in `README.md` | 220 | n/a: documents, no logic |
| S30-T2 | Starter templates | S30 Shared brain pattern | AC-71, AC-96 | `patterns/shared-brain/templates/`, six pages | 260 | n/a: documents, no logic |
| S30-T3 | Try it on Armature's own brain **[owner]** | S30 Shared brain pattern | AC-72, AC-76, AC-80, AC-81 | `docs/spikes/s30-shared-brain.md`. The owner picks the tool, fills in the templates and accepts the facts. A fresh cloud session answers 10 questions with answers in the brain and 3 without. Records scores and problems only, no facts, questions or account names | 60 | n/a: documents, no logic |
| S30-T4 | Shorter answers and open review notes | S30 Shared brain pattern | AC-72, AC-73, AC-76 | `patterns/shared-brain/{README.md,AGENT.md}`, `docs/plan/{architecture-shared-brain,security}.md`, `docs/spikes/s30-shared-brain.md`. Short answer layout, a rule that agents leave the copied rules page alone, the six open S30 rows of `docs/plan/deferred.md`, and new status wording for the five shared brain security rows | 50 | n/a: documents, no logic |

### Honest safeguards and headers (S31 to S34) tasks

Order: S33 first, then S31, S32, S35 and S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33, S32-T3 and S35 may be built before them. S34 comes last, so headers do not collide with other edits. It does not wait for #169, which is parked (owner, 24/12/2026). Each task that changes a gate test adds its row to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S31-T1 | WSL2 check | S31 One installer | AC-101 | `docs/spikes/s31-wsl.md`. **[owner runs it on Windows]** Confirm path conversion, line endings, git ownership on a Windows drive and the exit code. Stop if any fails | 40 | n/a: research note |
| S31-T2 | Small Windows script | S31 One installer | AC-101 | `install.ps1`, `tests/install.tests.ps1`, `tests/install_parity_test.sh` (removed), `.gitattributes` (LF for shell files), both workflows, `tests/ci_test.sh`, `README.md`, `docs/installer.md`. Split into several commits: the removals alone pass 400 lines | 250 new, about 2,300 removed | any generated path reaches `install.sh` byte for byte |
| S32-T1 | Say when the gate is off | S32 Honest installer | AC-102, AC-103 | `install.sh`, `tests/install_test.sh`, `docs/installer.md`, `docs/plan-gate.md` | 200 | for generated settings files, the warning prints exactly when the gate hook is absent; the owner's file never changes |
| S32-T2 | Security checks for every stack **[owner approves the workflow]** | S32 Honest installer | AC-104 | `template/.github/workflows/{ci,security}.yml`, `install.sh`, `template/REVIEW.md`, `template/docs/security-checks.md`, `template/.claude/skills/existing-code/SKILL.md`, tests | 250 | n/a: moved configuration, checked line by line |
| S32-T3 | Home folder secrets | S32 Honest installer | AC-105 | `template/.claude/settings.json`, `tests/template_test.sh`, `README.md` | 60 | n/a: static list |
| S33-T1 | Upgrades that really upgrade | S33 Capabilities fail closed | AC-106 | `capabilities/active-security/install.sh`, `capabilities/cap.sh`, `tests/active_security_test.sh`, `tests/capabilities_test.sh` | 220 | for generated edits, an edited file is never replaced without `--force`, and an unedited one always is |
| S33-T2 | Fuzz and React failures count | S33 Capabilities fail closed | AC-107, AC-108 | active-security `run.sh`, `capabilities/rag/verify/react/verify.sh`, their tests | 100 | n/a: exit codes, example tests |
| S33-T3 | Warnings that always show | S33 Capabilities fail closed | AC-111, AC-112, AC-113, AC-114 | `capabilities/cap.sh`, active-security `install.sh` and `findings.py`, `capabilities/README.md`, their tests. Closes S33-T1-code-4, S33-T1-sec-5, S33-T1-sec-6, S33-T1-sec-7, S33-T1-sec-8, S33-T1-sec-9, S33-T1-sec-10, S33-T1-sec-11, S33-T2-code-1, S33-fix1-code-4, S33-fix1-sec-2 | 220 | for generated orders of install, stop, restore and uninstall, a file reported as kept is never replaced or removed without `--force` |
| S33-T4 | React drafts need a test | S33 Capabilities fail closed | AC-115 | `capabilities/rag/scripts/auto-update.sh`, `capabilities/rag/verify/react/verify.sh`, `tests/rag_install_test.sh`. Closes S33-T2-sec-1, S33-T2-sec-2, S33-T2-sec-3, S33-T2-sec-4 | 90 | n/a: exit codes, example tests |
| S34-T1 | Header check and ratchet | S34 Header on every file | AC-109, AC-110 | `scripts/check-headers.py`, `scripts/comment-ratchet.sh`, `tests/headers_test.sh`, `tests/comment_ratchet_test.sh`, `tests/run-all.sh`. Reports only, until S34-T4 | 280 | generated headers round-trip; a comment outside a valid header is always counted |
| S34-T2 | Headers: template | S34 Header on every file | AC-109 | `template/` | 41 files | n/a: checked by S34-T1 |
| S34-T3 | Headers: capabilities, plugins, scripts, tests | S34 Header on every file | AC-109 | those folders, `assets/` and the root files | 187 files | as above |
| S34-T4 | Headers: docs, then enforce | S34 Header on every file | AC-109 | `docs/`, `patterns/`, `.github/`, and the check turned on in CI (`test.yml`, with the matching change in `tests/ci_test.sh` that D-S22-6 needs) | 66 files | as above |
| S34-T5 | Upgrade this repo **[owner]** | S34 Header on every file | AC-109 | root `.claude/` through `install.sh --upgrade` | n/a | n/a |

### Clear the deferred list (S35) tasks

Order T2 to T10. S35-T1 and AC-116 are not used: the owner moved those rows, and two from S35-T5, to S23. Changes to agents and skills go in `template/`, and reach this repo through S34-T5. A task that changes a gate test file adds its reasoned rows to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S35-T2 | One copy of each check rule **[owner]** | S35 Clear the deferred list | AC-117 | `template/.github/scripts/{check.sh,check-commit-size.sh}`, `.github/scripts/check-commit-size.sh`, `capabilities/_lib/git-safe.sh`, `capabilities/autonomous/`, `template/.claude/{agents/code-reviewer.md,hooks/cloud-check.sh}`, `install.sh`, their tests. Closes S10-T3-sec-3, S10-T3-sec-4, S10-T3-sec-5, S10-T3-sec-7, S8.3-T3-code-2, S8.3-T3-sec-4, S8.1-T5-sec-2, S12-T1-sec-4, S15-T7-sec-6, S15-T3-sec-5 | 250 | for generated file names, both readers of the plain-name rule agree |
| S35-T3 | Secrets and answers in setup | S35 Clear the deferred list | AC-118 | `capabilities/_lib/{ask,setup}.sh`, `capabilities/README.md`, `tests/ask_test.sh`, `tests/cap_setup_test.sh`. Closes S16-T2-sec-2, S16-T2-sec-3, S16-T2-sec-4, S16-T2-sec-5, S16-T2-sec-6, S16-T2-sec-8, S16-T3-sec-1, S16-T3-sec-2, S16-T3-sec-3, S16-T4-sec-1, S16-T4-sec-2 | 200 | for generated read failures, the answer is empty and never an earlier one |
| S35-T4 | Safer rag install and locked srt **[owner approves the lock file]** | S35 Clear the deferred list | AC-119 | `capabilities/rag/{install.sh,docker-compose.yml,README.md}`, active-security `setup-ci.sh` and a lock file, `docs/plan/{security,dependencies}.md`, `tests/rag_install_test.sh`. Closes S16-T5-sec-4, S16-T5-sec-5, S16-T5-sec-6, FIX-8-sec-1, FIX-8-sec-2, FIX-8-sec-3, FIX-8-sec-4, FIX-8-sec-5, S1-fix8-sec-1 | 250 | for generated `.env` text, a rewrite keeps every other line |
| S35-T5 | Gaps in the CI guards | S35 Clear the deferred list | AC-120 | `tests/{ci,check_patterns,harness_guard}_test.sh`, `tests/fixtures/gate-tests.txt`, `.github/workflows/test.yml` (uv version), `docs/harness-changes.md`. Closes S22-T1-sec-5, S22-T3-sec-1, S22-T3-sec-3, S22-T4-sec-6, S22-T5-code-1, S22-T5-code-2, S22-T5-code-3, S22-T5-sec-1, S22-T5-sec-2, S22-T6-sec-2, S22-T6-sec-4 | 250 | the existing decoy sweeps, with NUL and token cases added |
| S35-T6 | Tests that can miss a break | S35 Clear the deferred list | AC-121 | `tests/{capabilities,ask,cap_setup,cloud_check,root_upgrade,pr_check,replay}_test.sh`. Closes S16-T1-code-1, S16-T2-code-3, S16-T3-code-2, S16-T4-code-3, S13-T3-code-1, S13-T3-sec-1, S13-T3-sec-2, S13-T3-sec-3, S14-T5-sec-5, S14-T5-sec-7, S14-T5-sec-8, S14-T5-sec-9, S15-T5-sec-2, S15-T7-sec-4, S10-fix2-code-1 | 250 | the generated cases themselves |
| S35-T7 | Benchmark results you can trust | S35 Clear the deferred list | AC-122 | `capabilities/benchmark/{split.sh,hillclimb-state.sh,replay/ET-8/task.env}`, their tests. ET-8 needs a new qualifying run on a machine with `srt`. Closes S9-T2-code-2, S9-T3-sec-5, S9-T7-code-1 | 80 | n/a: exit codes, example tests |
| S35-T8 | Records and guides | S35 Clear the deferred list | AC-123 | `capabilities/benchmark/RUN-GUIDE.md`, `docs/harness-changes.md`, `docs/plan/security.md`, `template/docs/parallel-items.md`, `docs/spikes/s30-shared-brain.md`, `patterns/shared-brain/README.md`, `template/.claude/` skills and agents (with the rule on findings closed by documentation), `install.sh`. Closes S21-T2-code-4, S21-merge1-code-2, S21-merge1-sec-3, S15-fix1-code-4, NM-1-sec-9, S16-T2-code-2, P1-T3-code-13, P1-T3-code-14, S15-T4-sec-1, S30-T4-sec-2, S30-T4-sec-3, S30-fix1-code-5, S30-fix1-sec-3 | 150 | n/a: documents, no logic |
| S35-T9 | Drafts and stamps need a real test | S35 Clear the deferred list | AC-138 | `capabilities/rag/scripts/auto-update.sh`, `capabilities/rag/verify/{react/verify.sh,rust/verify.sh}`, `capabilities/rag/README.md`, `tests/rag_install_test.sh`. Closes S33-T4-sec-4, S33-T4-sec-9, S33-T4-sec-13 | 100 | n/a: exit codes, example tests |
| S35-T10 | Small installer gaps | S35 Clear the deferred list | AC-139 | `capabilities/cap.sh`, active-security `install.sh` and `capability.json`, `capabilities/_lib/plain.sh`, `capabilities/README.md`, their tests. Closes S33-fix2-code-4, S33-fix2-sec-4, S33-fix2-sec-5, S33-fix2-sec-6, S33-fix3-code-6, S33-fix3-sec-5, S33-fix3-sec-6 | 60 | the kept-files property also draws joined lines |

### Rename two agents (REN) tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| REN-1 | Rename judge and architect | REN Rename two agents | AC-124 | `.claude/{agents,skills}/`, `template/`, `tests/{template_test,install_test}.sh`, `tests/install.tests.ps1`, `README.md`, `capabilities/`, `docs/` | 150 | n/a: a rename, no logic |
| REN-2 | Rename the mentions that arrived from main | REN Rename two agents | AC-124 | `template/.claude/skills/plan-approval/SKILL.md`, `tests/template_test.sh`, `docs/harness-changes.md` | 10 | n/a: a rename, no logic |
| REN-3 | Rename the other five agents | REN Rename two agents | AC-125 | `.claude/{agents,skills,hooks}/`, `template/`, `tests/`, `capabilities/`, `scripts/`, `README.md`, `docs/` | 400 | n/a: a rename, no logic |

### SRE report (S40) tasks

Order T1 to T4. No app, so the walking skeleton is exempt. S42 to S46 are designed but not planned.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S40-T1 | Command, findings and compare | S40 Harness report | AC-150, AC-152 | `capabilities/sre/{capability.json,run.sh}`, `sre.py` and `report.py` in `capabilities/sre/project/.github/sre/`, `tests/sre_test.sh`, `tests/run-all.sh`, `docs/harness-changes.md`. With no records, everything reads "not measured" | 380 | A report loads back equal. Finding ids do not depend on order. Any JSON given as the last report loads or is refused, never a crash. A report compared with itself has nothing new or gone |
| S40-T2 | Harness records and rules | S40 Harness report | AC-151, AC-153, AC-154 | `records.py` in the same folder, `tests/sre_test.sh`. Calls `observations.sh` for review outcomes | 360 | On any text it never raises, and every cited line exists. `T1` never matches `T1.9`. No table text or `msg:` quote reaches a report |
| S40-T3 | Decisions | S40 Harness report | AC-152, AC-153 | `decisions.py` and `report.py` in the same folder, `tests/sre_test.sh` | 240 | Row order does not matter, except that the latest decision wins. Merged is never above reported |
| S40-T4 | Docs and first run | S40 Harness report | AC-150, AC-151, AC-155 | `capabilities/sre/README.md`, `capabilities/README.md`, `README.md`, `docs/evals.md`, `tests/sre_test.sh` | 130 | n/a: documents and one recorded run |

### One plan per feature in this repo (S50) tasks

Order T1 to T7, then T8 alone. S50 comes before P2. #205 (S51) merges before T8, and no other branch changes the plan while T8 is open. #202 (S41) either merges before T8 or comes in afterwards as its own item, as #201 (S47 to S49) does. Pull request #202 also changes the SRE report code: if S50-T4 changes the report schema too, the second to merge takes the next number. Splits, if a task passes 400 lines, keep the id with a letter.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S50-T1 | Protect item plans and markers **[owner]** | S50 One plan per feature | AC-175 | `.github/CODEOWNERS`, `template/.github/CODEOWNERS`, `template/.github/scripts/check-patterns.sh`, `tests/{check_patterns,pr_check}_test.sh`, `docs/harness-changes.md` | 80 | for generated valid ids, the item pair is protected and other files in the item folder are not |
| S50-T2 | Guard reads every progress record | S50 One plan per feature | AC-176 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` | 200 | splitting one record across folders, in any order, gives the same task for every commit |
| S50-T3 | One harness-changes file per item | S50 One plan per feature | AC-177 | `tests/harness_guard_test.sh`, `docs/harness-changes.md` (header note), `capabilities/benchmark/HILLCLIMB.md` | 180 | rows split across files are accepted exactly when the joined table is |
| S50-T4 | SRE report reads items | S50 One plan per feature | AC-178 | `capabilities/sre/project/.github/sre/records.py`, `capabilities/sre/README.md`, `tests/sre_test.sh` | 200 | totals do not depend on how rows are split across folders |
| S50-T5 | Two branches merge cleanly | S50 One plan per feature | AC-179 | `tests/parallel_items_test.sh`, `tests/run-all.sh` (one line), `docs/harness-changes.md` | 200 | n/a: one scripted scenario |
| S50-T6 | Close the item review and link gaps | S50 One plan per feature | AC-181 | `template/.claude/agents/{inquisitor,commissar}.md`, `template/.claude/skills/{bugfix,plan-approval}/SKILL.md`, `tests/template_test.sh`, `docs/harness-changes.md`. Closes P1-T3a-code-8, P1-T3a-sec-24, P1-T3a-sec-25, P1-fix1-code-6, P1-fix1-code-7, P1-fix1-code-8, P1-fix1-sec-4, P1-fix1-sec-6, P1-fix1-sec-9, P1-fix1-sec-13, P1-fix1-sec-14, P1-fix1-sec-15 | 250 | n/a: prose with static checks |
| S50-T7 | Root agents and skills match the template **[owner accepts]** | S50 One plan per feature | AC-179, AC-181 | the files in root `.claude/agents/` and `.claude/skills/` that differ, copied byte for byte. `settings.json` and `cloud-check.sh` wait for P2-T4 | copy | n/a |
| S50-T8 | Make the switch **[owner approves]** | S50 One plan per feature | AC-180 | `docs/plan/` only: root plan and progress record to the archive, one item folder per group in D-2, the root marker for the shared files | moves | n/a: one-off, checked by a throwaway script whose output goes in the pull request |

### Rag use report (S41) tasks

One task. No app, so the walking skeleton is exempt.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S41-T1 | Read the rag call log and eval file | S41 Rag use report | AC-170, AC-171, AC-172, AC-173 | `capabilities/rag/rag/mcp_server.py`, `capabilities/rag/tests/test_call_log.py`, `capabilities/rag/README.md`, `rag_use.py`, `sre.py`, `report.py` and `records.py` in `capabilities/sre/project/.github/sre/`, `capabilities/sre/{capability.json,README.md}`, `tests/sre_test.sh` | 380 | Marker text in any field never reaches a report or error. Any bytes given as either file are read or refused, never a crash. Line order does not change the counts. Empty and refused searches are never more than searches |

### First real rag report (RAG) tasks

RAG-1, then RAG-2, once the owner has a project with real `rag` use. Nothing waits for them.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| RAG-1 | Protect the call log and tighten its checks | RAG First real rag report | AC-195 | `capabilities/rag/rag/mcp_server.py`, `capabilities/rag/tests/test_call_log.py`, `capabilities/rag/README.md`, `capabilities/sre/README.md`, `tests/sre_test.sh`, `docs/harness-changes.md`. Closes S41-T1-code-1, S41-T1-sec-1, S41-T1-sec-2, S41-T1-sec-3 | 60 | n/a: a file mode, guide text and two checks |
| RAG-2 | Owner step: one report from real use **[owner]** | RAG First real rag report | AC-174 | `docs/evals.md`. The owner sets `RAG_MCP_LOG` in a project that uses `rag`, works normally, runs the report and pastes the rag part | 10 | n/a: owner step |

## Deferred acceptance criteria

- AC-10: slice S2, planned after the owner accepts S1.
- AC-11: slice S3, planned after S2.
- AC-12: slice S4, planned after S3.
- AC-13: slice S5, planned after S4.

## Planning gate checklist

- [x] Intent framed through the interview: owner answered the scope, proof, speed, tables, store and first-slice questions on 20/12/2026; `intent.md`; S16 to S20 answered 22/12/2026
- [ ] UX mocked up
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-13 in `ux.md`, written after the terminal mockups; AC-38 to AC-50 agreed 22/12/2026
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [x] ACID transactions wherever there is a data store: AC-3: state and history row in one SQLite transaction; tested in S1-T3
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: `security.md`: none, local tool, owner confirmed 20/12/2026; gateway: none, local only, confirmed 22/12/2026
- [x] Authorisation and roles answered: `security.md`: authorisation and four roles, owner confirmed 20/12/2026; gateway: three roles, confirmed 22/12/2026
- [x] NIST and OWASP guidance applied: `security.md`: A01, A03, A08, A09 and NIST SSDF PS.3 noted; gateway: A01, A02, A05, A08, A09, PW.4 and PS.2
- [x] STRIDE table filled in for each trust boundary: `security.md`: six state machine rows (five open, one accepted) and four parallel items rows (all open, planned), each settled with the owner on 20/12/2026; gateway: 14 rows, residual risks accepted by the owner on 22/12/2026
- [x] SBOM kept, and trusted libraries only: no new dependency; standard-library Python only (`security.md`); S16 to S20 add the LiteLLM and Postgres images and `cosign`, chosen and checked in S17-T1
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: by card "Approve joined plan", 25/12/2026 (joins S41 with main as of #205, moves the first real rag report to RAG and adds AC-195). Earlier: by card "Approve plan with S41", 24/12/2026 (S41 and AC-170 to AC-174). Earlier: by card "Yes, correct it (Recommended)", 25/12/2026 (S51-T3 also corrects the weight of `root_upgrade:1`). Earlier: by card "Add S51-T3 (Recommended)", 24/12/2026 (adds S51-T3 and AC-193). Earlier: by card "Approve S50 and S51 joined (Recommended)", 24/12/2026 (joins S51 with S50 and the agent renames as merged on main). Earlier: by card "Rename to S51, carry on (Recommended)", 24/12/2026 (S50 and AC-180 to AC-182 become S51 and AC-190 to AC-192, because `multi-feature-switch-proposal.md` uses the old ids). Earlier: by card "Approve S50 (Recommended)", 24/12/2026 (adds S51, AC-190 to AC-192, with a fifth shard in `test.yml`). Earlier: by card "Correct the sentence (Recommended)", 24/12/2026 (names the two places in AC-157 where such a comment is accepted). Earlier: by card "Approve S23 and S33 joined (Recommended)", 24/12/2026 (joins S33 as merged on main, and limits AC-157). Earlier: by cards "Approve the joined plan (Recommended)" and "Add to S35-T10 (Recommended)", 24/12/2026 (joins S33 to S35 with S40 as merged, and adds three rows to S35-T10). Earlier: by card "Fix it and clarify AC-111 (Recommended)", 24/12/2026 (AC-111 covers an install once its installer has started). Earlier: by card "Protection ends (Recommended)", 24/12/2026 (AC-112 says when a kept file stops being protected). Earlier: by cards "Reword AC-112 (Recommended)" and "Log it and add the rule (Recommended)", 24/12/2026 (AC-112 holds for an undamaged record, and S35-T8 adds a reviewer rule). Earlier: by cards "Use the wider wording (Recommended)" and "Add them to S35 (Recommended)", 24/12/2026 (wider limit in AC-112, adds S35-T10 and AC-139). Earlier: by card "Say so in AC-112 (Recommended)", 24/12/2026 (AC-112 does not cover a record that has lost whole lines). Earlier: by card "Approve the joined plan (Recommended)", 24/12/2026 (joins REN-1 and REN-2, and adds S35-T9 and AC-138). Earlier: by card "Exclude deliberate attacks (Recommended)", 24/12/2026 (AC-115 does not cover a draft test written to attack the check). Earlier: by card "Record the limit (Recommended)", 24/12/2026 (limits the wording of AC-115 and adds one row to the security table). Earlier: by message "Approved", 23/12/2026 (limits the wording of AC-111, AC-112 and AC-113). Earlier: by card "Approve S23 and S40 joined (Recommended)", 24/12/2026. Earlier: by card "Approve plan with REN", 24/12/2026 (S40 with REN-1 and REN-2 as merged on main; the S40 criteria become AC-150 to AC-155). Earlier: by card "Approve renumbered plan", 24/12/2026 (S40 with S31 to S35 as merged on main; the S40 criteria became AC-124 to AC-129, now AC-150 to AC-155). Earlier: by card "Approve joined plan", 24/12/2026 (S40 with S30-T4 as merged on main). Earlier: by card "Approve plan with S40", 24/12/2026 (adds S40, AC-111 to AC-116, then AC-124 to AC-129). Earlier: by card "Approve S23-T4 and the deletion (Recommended)", 24/12/2026 (adds S23-T4, P1-T7-flaky-1, AC-156 and AC-157, and names the deletion in AC-137), and by card "Allow exact template copies (Recommended)", 24/12/2026 (AC-135). Earlier: by card "Approve S23 and the rename joined (Recommended)", 24/12/2026. Earlier: by card "Add the plan task (Recommended)", 24/12/2026 (adds REN-1, REN-2 and AC-124). Earlier: by cards "Renumber S23 (Recommended)" (AC-124 to AC-130 become AC-131 to AC-137, wording unchanged) and "Fix all 6 in S23-T2 (Recommended)", 24/12/2026. Earlier: by card "Approve S23 and S31 to S35 joined (Recommended)", 23/12/2026. Earlier: by card "Approve S23 (Recommended)", 23/12/2026 (adds S23 only; S23-T2 may reverse the check that a PDF is still scanned for the other characters). Earlier: by message "Approved", 23/12/2026 (joins S22-T9, and leaves S35-T1 and two rows of S35-T5 to S23). Earlier: by message "Yes", 23/12/2026 (adds S33-T3, S33-T4, S35 and AC-111 to AC-123, joined with S30-T4). Earlier: by message "Approved", 23/12/2026 (joins S31 to S34 with S22 as merged, and adds `tests/ci_test.sh` to S34-T4). Earlier: by message "yes, I approve the plan", 23/12/2026 (adds S31 to S34, AC-101 to AC-110). Earlier: by card "Approve latest S30 and S22 joined (Recommended)", 23/12/2026 (S30-T4 with S22-T9). Earlier: by card "Add S22-T9, five-run numbers (Recommended)", 23/12/2026 (adds S22-T9 only). Earlier: by card "Allow the test change (Recommended)", 23/12/2026 (S22-T8 may change one check in `tests/ci_test.sh`). Earlier: by message "Yes", 23/12/2026 (adds S30-T4, and clearer wording of AC-72 and AC-73). Earlier: by card "Approve S30 and S22 joined (Recommended)", 23/12/2026 (S30 with the wider S22-T4). Earlier: by card "Approve P1 and S22 joined (Recommended)", 23/12/2026 (P1 with the wider S22-T4). Earlier: by card "Check the whole file (Recommended)", 23/12/2026 (AC-89 and S22-T4 cover the whole of test.yml). Earlier: by message "Fix 188", 23/12/2026 (joins S30 with the plan on main). Earlier: by message "Approved", 23/12/2026 (adds S30, AC-71 to AC-81 and AC-96). Earlier: by card "Approve the joined plan", 23/12/2026 (P1 with S22-T8). Earlier: by card "Approve the combined plan", 23/12/2026 (S22 with the corrected P1). Earlier: by card "Add it to S22 (Recommended)", 23/12/2026 (adds S22-T8 only). Earlier: by card "Approve S22", 23/12/2026 (adds S22, AC-87 to AC-95). Earlier: by card "Approve combined plan", 22/12/2026 (main with S21, now AC-82 to AC-86). Earlier: S21 by message "Approved", 22/12/2026. Earlier: by the owner's message "Approved", 22/12/2026 (second feature, P1 rest and P2). Earlier: by card "Yes, approve FIX-8", 22/12/2026. Earlier: by card "Yes, approve it", 22/12/2026 (merged plan with S16 to S20). Earlier approvals: S15 to S19 numbering (now S16 to S20) by card "Yes, approve the plan", 22/12/2026. On main: by card "Yes, approve with T7", 22/12/2026 (adds S15-T7 and AC-37). Before that, the owner approved the plan by card "Yes, approve with S15", 22/12/2026. Before that, the owner approved the combined plan (state machines, parallel items P1 with the widened P1-T3 and P1-T5 rows, and long runs S10 to S14) by card "Yes, re-approve the combined plan", 21/12/2026. Main as of #206: by message "Yes", 24/12/2026 (adds S50, and S34 no longer waits for #169). Earlier: by card "Approve joined plan (Recommended)", 24/12/2026 (main as of #198 with REN-3 and AC-125). Earlier: by card "Correct the sentence (Recommended)", 24/12/2026 (names the two places in AC-157 where such a comment is accepted). Earlier: by card "Approve S23 and S33 joined (Recommended)", 24/12/2026 (joins S33 as merged on main, and limits AC-157). Earlier: by cards "Approve the joined plan (Recommended)" and "Add to S35-T10 (Recommended)", 24/12/2026 (joins S33 to S35 with S40 as merged, and adds three rows to S35-T10). Earlier: by card "Fix it and clarify AC-111 (Recommended)", 24/12/2026 (AC-111 covers an install once its installer has started). Earlier: by card "Protection ends (Recommended)", 24/12/2026 (AC-112 says when a kept file stops being protected). Earlier: by cards "Reword AC-112 (Recommended)" and "Log it and add the rule (Recommended)", 24/12/2026 (AC-112 holds for an undamaged record, and S35-T8 adds a reviewer rule). Earlier: by cards "Use the wider wording (Recommended)" and "Add them to S35 (Recommended)", 24/12/2026 (wider limit in AC-112, adds S35-T10 and AC-139). Earlier: by card "Say so in AC-112 (Recommended)", 24/12/2026 (AC-112 does not cover a record that has lost whole lines). Earlier: by card "Approve the joined plan (Recommended)", 24/12/2026 (joins REN-1 and REN-2, and adds S35-T9 and AC-138). Earlier: by card "Exclude deliberate attacks (Recommended)", 24/12/2026 (AC-115 does not cover a draft test written to attack the check). Earlier: by card "Record the limit (Recommended)", 24/12/2026 (limits the wording of AC-115 and adds one row to the security table). Earlier: by message "Approved", 23/12/2026 (limits the wording of AC-111, AC-112 and AC-113). Earlier: by card "Approve S23 and S40 joined (Recommended)", 24/12/2026. Earlier: by card "Approve plan with REN", 24/12/2026 (S40 with REN-1 and REN-2 as merged on main; the S40 criteria become AC-150 to AC-155). Earlier: by card "Approve renumbered plan", 24/12/2026 (S40 with S31 to S35 as merged on main; the S40 criteria became AC-124 to AC-129, now AC-150 to AC-155). Earlier: by card "Approve joined plan", 24/12/2026 (S40 with S30-T4 as merged on main). Earlier: by card "Approve plan with S40", 24/12/2026 (adds S40, AC-111 to AC-116, then AC-124 to AC-129). Earlier: by card "Approve S23-T4 and the deletion (Recommended)", 24/12/2026 (adds S23-T4, P1-T7-flaky-1, AC-156 and AC-157, and names the deletion in AC-137), and by card "Allow exact template copies (Recommended)", 24/12/2026 (AC-135). Earlier: by card "Approve S23 and the rename joined (Recommended)", 24/12/2026. Earlier: by card "Add the plan task (Recommended)", 24/12/2026 (adds REN-1, REN-2 and AC-124). Earlier: by cards "Renumber S23 (Recommended)" (AC-124 to AC-130 become AC-131 to AC-137, wording unchanged) and "Fix all 6 in S23-T2 (Recommended)", 24/12/2026. Earlier: by card "Approve S23 and S31 to S35 joined (Recommended)", 23/12/2026. Earlier: by card "Approve S23 (Recommended)", 23/12/2026 (adds S23 only; S23-T2 may reverse the check that a PDF is still scanned for the other characters). Earlier: by message "Approved", 23/12/2026 (joins S22-T9, and leaves S35-T1 and two rows of S35-T5 to S23). Earlier: by message "Yes", 23/12/2026 (adds S33-T3, S33-T4, S35 and AC-111 to AC-123, joined with S30-T4). Earlier: by message "Approved", 23/12/2026 (joins S31 to S34 with S22 as merged, and adds `tests/ci_test.sh` to S34-T4). Earlier: by message "yes, I approve the plan", 23/12/2026 (adds S31 to S34, AC-101 to AC-110). Earlier: by card "Approve latest S30 and S22 joined (Recommended)", 23/12/2026 (S30-T4 with S22-T9). Earlier: by card "Add S22-T9, five-run numbers (Recommended)", 23/12/2026 (adds S22-T9 only). Earlier: by card "Allow the test change (Recommended)", 23/12/2026 (S22-T8 may change one check in `tests/ci_test.sh`). Earlier: by message "Yes", 23/12/2026 (adds S30-T4, and clearer wording of AC-72 and AC-73). Earlier: by card "Approve S30 and S22 joined (Recommended)", 23/12/2026 (S30 with the wider S22-T4). Earlier: by card "Approve P1 and S22 joined (Recommended)", 23/12/2026 (P1 with the wider S22-T4). Earlier: by card "Check the whole file (Recommended)", 23/12/2026 (AC-89 and S22-T4 cover the whole of test.yml). Earlier: by message "Fix 188", 23/12/2026 (joins S30 with the plan on main). Earlier: by message "Approved", 23/12/2026 (adds S30, AC-71 to AC-81 and AC-96). Earlier: by card "Approve the joined plan", 23/12/2026 (P1 with S22-T8). Earlier: by card "Approve the combined plan", 23/12/2026 (S22 with the corrected P1). Earlier: by card "Add it to S22 (Recommended)", 23/12/2026 (adds S22-T8 only). Earlier: by card "Approve S22", 23/12/2026 (adds S22, AC-87 to AC-95). Earlier: by card "Approve combined plan", 22/12/2026 (main with S21, now AC-82 to AC-86). Earlier: S21 by message "Approved", 22/12/2026. Earlier: by the owner's message "Approved", 22/12/2026 (second feature, P1 rest and P2). Earlier: by card "Yes, approve FIX-8", 22/12/2026. Earlier: by card "Yes, approve it", 22/12/2026 (merged plan with S16 to S20). Earlier approvals: S15 to S19 numbering (now S16 to S20) by card "Yes, approve the plan", 22/12/2026. On main: by card "Yes, approve with T7", 22/12/2026 (adds S15-T7 and AC-37). Before that, the owner approved the plan by card "Yes, approve with S15", 22/12/2026. Before that, the owner approved the combined plan (state machines, parallel items P1 with the widened P1-T3 and P1-T5 rows, and long runs S10 to S14) by card "Yes, re-approve the combined plan", 21/12/2026.
