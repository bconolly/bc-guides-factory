# Intent: state machines as design guidance

The owner planned a state machine engine for the workflow on 20/12/2026. On 29/12/2026 the owner changed it to guidance ("it's a design philosophy and better helps guide the factory toward outcomes but happy for it to be guidance"). The engine is gone. The `magos` says when to write a state table, and the `tdd` guide says how to test it. See FEAT-yagni at the end of this file.

## Decisions (owner, 20/12/2026)
- Parallel items (owner, 20/12/2026): features and bugs progress in parallel on separate branches or worktrees, each with its own plan, marker, `progress.md` and `deferred.md` under `docs/plan/items/<id>/`. The gate picks the item from the branch name `item/<id>`. Projects with no `docs/plan/items/` folder behave as today. Detail: `parallel-items-proposal.md`.

# Long runs (S10 to S14), added 20/12/2026

The owner confirmed this intent on 20/12/2026. It is kept beside the state machines intent above.

## Intent: trustworthy long-running unattended runs

Confirmed by the owner on 20/12/2026. The previous intent (unhobbling the harness) is in `docs/plan/archive/intent-unhobbling.md`.

What I intend to do is make long unattended Armature runs trustworthy, as a thin layer on top of Claude Code's own best practices, so Armature is as useful and autonomous as possible while staying safe.

### User and who else is affected

The owner is the only user, owner and reviewer. Affected are projects that install Armature (including on `install.sh --upgrade` and `install.ps1 -Upgrade`) and this repo itself.

### Problem

Armature's enforcement lives in hooks and deny rules that do not load in every session type. Its end-of-run checks run only in the local `autonomous` runner, so a pull request from any other route gets no equivalent check. The template has no `CODEOWNERS`, no `REVIEW.md` and no deny rules for commands that cannot be undone. This is not a reaction to one failed run. The guiding rule is the thinnest possible layer: use what Claude Code does natively and do not rebuild it in Armature.

### Must-haves

1. `.github/scripts/check.sh` (location chosen by the owner, 20/12/2026) runs in CI on every pull request, with a `CODEOWNERS` file for the files that decide what passes.
2. Deny rules in the template for commands that cannot be undone.
3. A short `REVIEW.md`.
4. A cloud-only Stop hook that calls the same check.
5. A slimmed `CLAUDE.md`: keep what Claude cannot see from the code, and move every rule that can be enforced into a deny rule, a hook or a CI check.

### Out of scope

- Claude Ship and Approvals.
- Deploy-key environments.
- The owner's personal auto mode and sandbox settings.
- Redesigning the local `autonomous` runner.
- The parked S8.1 and S8.2 tasks from the previous plan.
- Relayed owner answers through a Projects coordinator. This stays an open question and is not built in this plan.

### Platform

The factory repo and the template that installs into projects. Bash, Python and jq. The cloud route targets Ubuntu sessions.

### Success measures

1. A pull request that weakens a test or touches a protected file fails CI.
2. The Stop hook exits 0 on a clean clone and 2 with a broken test, shown in a fresh clone.
3. The slimmed `CLAUDE.md` loses no rule that a deny rule, hook or CI check does not already enforce, and the installer tests still pass.
4. `bash tests/run-all.sh` passes.

# Capability setup menu and gateway, added 22/12/2026

The owner confirmed this intent on 22/12/2026. It is kept beside the two intents above; all three are live.

## Intent: guided capability setup, and spending caps for local API key runs

What I intend to do is add a guided menu for adding capabilities to a project, and a new `gateway` capability that runs LiteLLM locally for budgets, policies and model routing.

### User and who else is affected

The owner is the only user. Affected are projects that have a capability added.

### Problem

Each capability has its own setup steps, and local runs billed to an API key have no spending limit across runs.

### Must-haves

1. A menu, `cap.sh setup`, that picks capabilities and guides the setup of each one: `rag`, `active-security` and `gateway`.
2. A `gateway` capability that runs LiteLLM locally, for runs billed to an API key.
3. Three caps: total monthly, per project and per unattended run.
4. `opus`, `sonnet` and `haiku` mapped to pinned Claude models through Anthropic, with room to add providers later. The reviewer never falls back to the developer's model.

### Out of scope

- Cloud sessions. The Claude Code docs say they are not part of a gateway deployment, so the caps do not cover them.
- Subscription usage.
- Non-Claude models.
- Amazon Bedrock and Google Vertex AI, for now.
- Windows.

### Platform

macOS and Linux. Bash, with Docker for LiteLLM.

### Success measures

1. On a clean machine, setup works first time without editing files by hand.
2. Unattended runs never see the real API key.
3. Uninstalling removes the containers, keys and settings, and leaves the project as it was.
4. Each model name reaches the right model.
5. A run over its run, project or monthly cap is refused. Automated tests use a fake provider. Any paid check needs the owner's approval first.

### Decisions (owner, 22/12/2026)

- New slices go in the current plan, which the owner re-approves before any code is written.

## Faster CI (S21)

Added 22/12/2026 at the owner's request: CI takes too long, so speed it up without dropping checks. Pull request CI stays, because 26 of the 92 completed "Installer tests" pull request runs from 16/12/2026 to 22/12/2026 failed. Out of scope: a faster history check in `tests/harness_guard_test.sh`, and a required merge check.

## Checks that cannot be fooled (S22)

Added 23/12/2026. The owner chose to plan the 29 open review notes about guard and CI checks that can pass when they should fail (card "Plan group 1 (Recommended)"). Six open S21 notes on the same test files are added. Success: AC-87 to AC-95. Out of scope: groups 2 to 6 of the old notes, which get their own slices, and a required merge check, which the owner chose to leave (card "Leave merges unblocked").

## Hidden character check and workflow pins (S23)

Added 23/12/2026. The owner chose a small slice for the 13 open notes that no other plan covers (card "Draft a small S23 here (Recommended)"): five about the hidden character check installed in other projects, two about workflow files, and six from S22-fix1. A false alarm found while planning is added (card "Skip real images and PDFs (Recommended)"). Success: AC-131 to AC-137. Out of scope: every other old note. Pull request #191 plans the group 4 notes in S31 and S35.

# Second feature, added 22/12/2026

Approved for planning by the owner on 22/12/2026 (msg: "Approved"). It is kept beside the intents above.

What I intend to do is let an installed project plan, build and close one feature after another, so its plan files always describe the app as it is now.

- Affected: anyone adding a feature to a project that already has an approved plan.
- Out of scope: A2A, per-slice review, erosion checks, the `sre` capability, and running `capabilities/autonomous` on an item.
- Success: AC-52 to AC-58 in `docs/plan/ux.md`.

# Shared brain, added 22/12/2026

The owner confirmed this intent on 22/12/2026. On 23/12/2026 they changed how it is delivered: a pattern that uses the customer's own software, with starter context templates. It is kept beside the intents above; all are live.

## Intent: a shared brain that people and agents can trust

What I intend to do is give any customer a shared brain that people and agents can trust. A customer is whoever owns a group of projects. The owner's own projects count as one customer.

### User and who else is affected

The owner first, then small teams as the target. Affected are the people and agents who work on a customer's projects, and projects that install Armature.

### Problem

In the owner's order of importance:

1. Knowledge is scattered across docs, chats, tools and people's heads.
2. People and their agents work from different versions of the truth.
3. Agents act on facts that are wrong or out of date.
4. Each new session starts cold, so the same things are explained again.

### Must-haves

1. Facts are kept in a tool the customer already uses, in a form that people and agents can both read.
2. Every fact has a source, an owner, a last-checked date and a trust level (assumption, one source, confirmed or disputed), and says which project it applies to, or that it applies to all of them.
3. Checks flag facts that are out of date, disputed, or missing a source or owner. An agent or the tool's own filters can do this.
4. An agent can find the relevant facts without reading everything.
5. Agents suggest facts. Only a person accepts them. How firmly this is enforced depends on the customer's tool, and the setup checklist says so.
6. There is one brain per customer, kept fully separate from every other customer's.
7. Starter context templates, so a new brain does not start from a blank page.

### Out of scope

- Personal data and customer engagement material in Armature.
- Copying or syncing data in from other tools. A fact points to its source.
- A database, search server or hosted service from Armature.
- An app for viewing and editing. It may come later, outside this repo, and would use the same format.
- Sharing between customers.
- Secrets in facts.

### Platform

Software the customer already has, with one space per customer that each of their projects points to. Armature supplies the pattern, agent instructions, setup checklist and templates.

### Success measures

Tried first on Armature itself, with its brain in a private tool outside this repo.

1. The owner writes 10 real questions. A fresh agent session answers at least 8 correctly from the brain alone and names the source each time.
2. The owner adds 3 questions the brain cannot answer. The agent says it does not know all 3 times.
3. The checks flag every fact that is out of date, disputed, or missing a source or owner.
4. An agent's suggestion never becomes an accepted fact without a person's yes.
5. After four weeks the owner still uses it, and upkeep takes under 15 minutes a week.

### Decisions (owner, 22/12/2026)

- This is an added intent. The others are unchanged.

## Honest safeguards and headers (S31 to S34)

Sixth intent: make every safeguard work or say plainly that it does not, keep one installer instead of two, and start every file with a short YAML header (S31 to S34). From the review of 23/12/2026; the owner accepted D-1 to D-3 the same day. Details: `docs/plan/safeguards-proposal.md`.

- Affected: anyone who installs or upgrades the harness, and anyone reading its files.
- Out of scope: the other findings of the 23/12/2026 review.

## Deferred list (S33 follow-up and S35)

Seventh intent: clear the deferred list. The owner chose on 23/12/2026 to plan all small findings from S33 (S33-T3 and S33-T4) and to sort the older open ones into ten groups: new work goes in S35, five rows join S31-T2 and S34-T5, GitHub settings are the owner's, and the rest stay open.

- Affected: anyone using the capabilities or the shipped checks, and maintainers of this repo.
- Out of scope: the rows the owner left open.

# SRE capability, added 24/12/2026

Full intent, confirmed by the owner on 13/12/2026 with additions on 14/12 and 17/12/2026: `docs/plan/intent-sre.md`. It is no longer parked. On 24/12/2026 the owner chose to plan the first slice only, S40: an on-demand report from the harness records, with no credentials. Success for S40: AC-150 to AC-155. S41 to S46 stay in the design and need their own approval.

## Faster CI again (S51)

Added 24/12/2026. The slowest CI job is over the 8-minute target of S21 and S22 again: 567 s and 636 s on the last two runs of pull request #198. The owner chose to plan this straight after #198 (card "Draft it after #198 (Recommended)"). Success: AC-190 to AC-193. Out of scope: the `active_security` suite, whose two long properties take most of its time, and the older open notes.

# One plan per feature in this repo (S50), added 24/12/2026

Eighth intent: let several sessions plan and build at once in this repo without conflicting on the plan. The owner chose on 24/12/2026 to switch this repo to the per-feature folders built in P1 (S50), as a one-off, before P2. Details: `docs/plan/multi-feature-switch-proposal.md`.

- Affected: the owner, and every session that plans or builds in this repo. AC-175 and AC-181 also reach installed projects that use item folders.
- Success: AC-175 to AC-181.
- Out of scope: closing a feature (P2), unattended runs on item plans, and splitting an unfinished plan in other projects.

## SRE capability: S41, added 24/12/2026

The owner chose by card, "Rag use only (Recommended)": the next slice shows how the `rag` capability is really used. Helped or hurt verdicts on harness changes are dropped. Reason, measured on this repo on 24/12/2026: with 150 finished tasks, none of the 11 merged changes to `.claude/` that this shallow clone shows could get a real verdict.

On 25/12/2026 the owner chose to move the first report from real `rag` use to later, so the code can merge without it. It is task RAG-2. RAG-1 closes the four small notes from the S41 reviews first, because two of them protect the log.

## SRE capability: S42, monitoring coverage, added 26/12/2026

Item `FEAT-sre-monitoring`. The owner chose by card, "Coverage first (Recommended)": the report shows which things a user does in an app have no monitoring, from one reviewed file, `docs/sre/sre.toml`. It also shows whether each listed Cloudflare Worker keeps its logs. For each gap it gives the entry to add and never invents a target. Success: FEAT-sre-monitoring/AC-1 to FEAT-sre-monitoring/AC-7. After the merge, one real app has the file and the owner has acted on at least one gap; nothing waits for that, and the app is not chosen yet.

Out of scope: reading telemetry, and so whether a target is met or a signal arrives. No project has telemetry (owner, 26/12/2026). It becomes a later slice, planned when a project has data, with evals for production failures (AC-R13) and retrieval quality inside an app (AC-R3).

# Gaps in the CI and guard tests (FEAT-ci-guards, S52), added 26/12/2026

It closes 21 old review notes on the harness guard and the CI tests: 16 fixed and 5 dropped by the owner. It also shares the test suites more evenly between the five CI jobs. Out of scope: workflow changes and new dependencies.

## Overlap warning (FEAT-overlap), added 26/12/2026

Item `FEAT-overlap`. Nothing compared one item's files with another's, so the owner found out at the close, when two branches conflicted. Now the owner is told before code is written, and waits or goes ahead. It warns and never blocks an edit or a merge. Two features take turns, a bug fix may run beside a feature and merges first, and two bug fixes take turns or are combined before either is built. The rule's home is `docs/parallel-items.md`. Success: FEAT-overlap/AC-1 to FEAT-overlap/AC-10.

Not done yet: FEAT-overlap/AC-11, one real run with two overlapping items, recorded in `docs/evals.md` with how many warnings were useful. It needs the owner and a real project, so it follows the merge as FEAT-overlap-T4 (owner, "Yes", 25/12/2026).

Out of scope: blocking, a CI check, locking files, clashes in meaning through different files, resolving conflicts, and projects with a single plan.

# Replay notes (FEAT-replay-notes, S53), added 26/12/2026

It fixes 9 old review notes on the replay tool and its tests, and closes 4 other benchmark notes dropped by the owner. Out of scope: the other 14 benchmark notes, which stay open until the owner plans to use those tools, and any paid run.

# Progress records out of reviews (FEAT-records), added 26/12/2026

In a cloud session a stop hook can have the main session's own progress records committed in the middle of a review. The commissar rightly blocks any change to them, so the owner had to accept a blocker that was only bookkeeping. The build steps now keep the records out of the reviewed changes, and the commissar's rule stays as it is. Out of scope: the stop hook, which belongs to the cloud environment, and who may accept a finding.

# Faster install tests (FEAT-install-speed, S54), added 27/12/2026

It brings the slowest shared CI test job back under 480 seconds after the install tests grew, without removing or weakening a check. Out of scope: the installer itself, and the Windows jobs that run only on main.

# Closing a feature from a cloud session (FEAT-cloud-merge), added 27/12/2026

When two features close at about the same time, the second needs `main` in its own branch. The agent is denied `git merge`, and a cloud session gives the owner no terminal, so `close-feature` stopped there. Now it runs one checked script that brings `main` in, and can back out. The script is a guard rail, not a fence. The owner's words, 25/12/2026: "Hmm we need to be able to manage in the cloud sessions if possible." Success: FEAT-cloud-merge/AC-1 to FEAT-cloud-merge/AC-12.

FEAT-cloud-merge/AC-13, one real close in a cloud session, followed the merge and passed on 27/12/2026 (closing FEAT-deslop, recorded in `docs/evals.md`).

Out of scope: merging anything into `main`, approving anything, unattended runs, removing or narrowing a deny rule, and the merge after an overlap wait, before an item is approved, which still needs a terminal.

# One copy of each check (FEAT-dry), added 27/12/2026

Older copies of the plan approval check had drifted apart: the approval command and the plan gate hashed a plan with Windows line endings differently, so an approved plan could stay blocked. Now one command says whether a plan is approved, by asking the gate itself, and the shared-files hash is made in one place. No plan gate decision changed. Success: FEAT-dry/AC-1 to FEAT-dry/AC-5 and FEAT-dry/AC-10 to FEAT-dry/AC-12.

Dropped by the owner on 27/12/2026, so those copies stay as they are: FEAT-dry/AC-6 to FEAT-dry/AC-9, FEAT-dry/AC-13 and FEAT-dry/AC-14.

Out of scope: new checks beyond the one that finds a drifted copy, and merging lists or patterns that only look alike.

# Stricter CI gates (FEAT-ci-gates), added 27/12/2026

Projects that install Armature get CI checks that are harder to pass by accident. A dependency version published an hour ago used to pass, and so did any transitive package; an allowlist line had no version, reason or expiry; and Semgrep never blocked anything, whether it found something or failed to run. Now a new locked version must be 7 days old, an exception names its version and expires, a new high-severity Semgrep finding fails the `security` job, and a scan that did not run is not a pass.

The owner accepted the work on 27/12/2026 with FEAT-ci-gates/AC-3 open: see `ux.md`.

Out of scope: running these checks in this repo's own CI, `yarn`, `pnpm` and Python lock files, and fixing findings a project already has. Dropped by the owner on 27/12/2026 and on the backlog: protecting `docs/eval-tasks.md`.

# Unattended runs on a stock Mac (FEAT-mac-runner), added 27/12/2026

The unattended runner refused to start on macOS, which does not ship `setsid`. The owner approved the fix by card on 27/12/2026. It replaces the choice "Refuse, document" of 13/12/2026 for the runner only; the benchmark tools still require `setsid`. Success: FEAT-mac-runner/AC-1 to FEAT-mac-runner/AC-5.

# Plainer mockups from the artificer (FEAT-deslop), added 27/12/2026

The artificer has seven more rules, so its mockups have less text and decoration, no invented data, and the states and behaviour a build needs. They came from a public post and skill on fixing AI-generated UI, rewritten in our own words. The owner's words, 26/12/2026: "See what we can add to our UX agent". Success: FEAT-deslop/AC-1 to FEAT-deslop/AC-5.

Out of scope: installing that skill, its rules on tooltips, logos, icon sets and input hints, changes to the `ux` skill or `armature.css`, and checking a built app's UI.

# Say when the plan gate is off (FEAT-gate-warning), added 28/12/2026

The installer keeps a project's own `.claude/settings.json`. If that file did not start the plan gate, nothing stopped code edits before a plan was approved, and the installer said only "Done". Now `install.sh` ends with a plain warning that says what is missing, or says it could not check. This was task S32-T1 of the safeguards work. Success: FEAT-gate-warning/AC-1 to FEAT-gate-warning/AC-4.

Out of scope: `install.ps1`, which S31 replaces with a script that runs `install.sh`, and settings outside the project, which can also turn hooks off.

# Five workflow rules (FEAT-workflow-rules), added 28/12/2026

Five gaps in the written instructions are closed. The agent now copies the one-review line into the plan, waits for tests before it pushes to an open pull request or closes a feature, never reuses a fix number, looks for known issues before planning a bug fix, and plans timeouts, retries, circuit breakers and health checks for each API. Success: FEAT-workflow-rules/AC-1 to FEAT-workflow-rules/AC-6.

Out of scope: any change to a hook, setting, approval rule or turn cap. Dropped by the owner on 27/12/2026: the test for denied commands, renaming fix ids, and the extra bugfix branch check.

# Review once per slice (FEAT-review-once), added 29/12/2026

Every task used to get both reviewers and up to three rounds, and later rounds rarely found anything serious. Now a slice with nothing sensitive in it is normally reviewed once, by both reviewers, and only something serious starts another round. Sensitive work keeps a review for every task. After a trial on one real slice, the owner chose on 29/12/2026 to make one review the normal choice. The results are in `docs/evals.md`. Success: FEAT-review-once/AC-1 to FEAT-review-once/AC-10.

Out of scope: any change to a hook, to the test rules or to who may approve.

# Build only what is needed now (FEAT-yagni), added 29/12/2026

Parts of Armature that nothing used are removed, because unused code still has to be tested, reviewed and kept up to date. The agents are told to plan only what is needed. The state machine engine, the benchmark pilot and the hill-climb tools are gone. `replay.sh` and the eval tasks stay.

Out of scope: `capabilities/autonomous`, the hooks, the reviewers' instructions and the AI pentest agent, which the owner keeps ("Not yet, keep it"). Postponed: the spending gateway ("Maybe later"). Dropped: a YAML header on every file ("If not, happy for it to go").

# Show weakened tests apart from protected files (FEAT-check-split), added 29/12/2026

`check` goes red for a changed protected file, a weakened test or an outside link. The first is normal in this repo, so the owner had to open the log to tell them apart. A second result, `tests-and-links`, now shows on each pull request. It leaves out the protected files, so it is red only when a test or a link needs a look. Success: FEAT-check-split/AC-1 to FEAT-check-split/AC-7.

Out of scope: what counts as a protected file or a weakened test, the branch rules and who can bypass them, and the unattended runner's own checks.

# Rag experiment, stopped after the pilot (FEAT-rag-experiment), added 29/12/2026

The experiment asks whether the snippet library makes Claude Code cheaper without making it worse. The runner was fixed, 12 Rust tasks were written from finished BladeTrack work, and a pilot of 9 paid runs was made. The library arm cost more on all 3 tasks (median +25.8%) and every run passed. On 29/12/2026 the owner chose "Stop here and record the result", so the full set was not run. The result and its limits are in `capabilities/rag/README.md`. Success: FEAT-rag-experiment/AC-1 to FEAT-rag-experiment/AC-9.

Out of scope: React tasks ("12 Rust tasks only"), and any change to the library, its search or the decision rule.

# Close three security gaps (FEAT-security-gaps), added 29/12/2026

A check of a "15 AI security projects" post against Armature found three gaps worth closing. This public repo had no secret scan in its own CI. `armature-monitor` had an old harness, with no Bash sandbox, no git or publish deny rules and no security checks in its CI. Nothing checks which MCP servers and plugins a project turns on. The first two are built. The owner parked the third until a project first adds a third-party server ("Approve 1 and 2, park 3"). Success: FEAT-security-gaps/AC-1 to FEAT-security-gaps/AC-7.

Out of scope: prompt filtering, a tamper-evident log and compliance mapping. Separate work, chosen by the owner: making `armature-monitor`'s tests pass inside the sandbox on a Mac.

# Checks that pass when they should not (FEAT-false-pass), added 29/12/2026

The recount of open review notes on 29/12/2026 found checks that could say all is well when it was not. "PR check" passed a change to a protected file reached through a link. A Rust snippet with no test was stamped as verified. The closing rule expected `CHECKS FAIL` at the end of the GitHub log, where GitHub adds its own lines. The owner then added a fourth fix: since the upgrade in #255, `review-scope.sh` crashed in this repo. Success: FEAT-false-pass/AC-1 to FEAT-false-pass/AC-4.

Out of scope: someone who can write inside `.git`, any workflow change, a new dependency, and the list of protected files. The owner took a fix for `hillclimb-state.sh` out, because FEAT-yagni removes that script.

# Stop the mistakes that keep repeating (FEAT-repeat-mistakes), added 30/12/2026

A review of past findings showed four mistakes that repeat in the owner's Rust projects: random test inputs that rarely reach the cases that matter, no limit on size, count or time, invisible or look-alike characters accepted, and a file checked and then opened by path. The snippet library covers none of them. Four short notes now sit beside the `tdd` skill, where the `techmarine` already looks. The `magos` no longer names a test in a planned STRIDE row, because the test does not exist yet and the file is locked after approval. Success: FEAT-repeat-mistakes/AC-1 to FEAT-repeat-mistakes/AC-5.

Not proven: that the notes prevent mistakes. It is judged later by counting these four kinds of finding in the next projects' reviews. Out of scope: a script that checks test names, any change to the snippet library, and notes on Bash.

# Four quick wins from the backlog (FEAT-quick-wins), added 30/12/2026

On 28/12/2026 the owner chose "Quick wins: items 1, 6, 7 and 8" from `backlog.md`. `CLAUDE.md` now has a rule about approval markers, and the fakes rule covers the first failing run. `install.sh` removes hidden characters that only `install.ps1` removed before. The unattended prompt states the run's budget, turn and time caps. `intent-interview` asks the questions that would change the design first, and stops when the rest would not. Success: FEAT-quick-wins/AC-1 to FEAT-quick-wins/AC-8. The owner accepted AC-1 as partly met on 30/12/2026 ("Accept 7 of 8").

Out of scope: every other backlog item, the paid eval runs, and `install.ps1`.
