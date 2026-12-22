# Intent: state machines for the workflow and the template

## Goal
Model the workflow's lifecycles as explicit state machines, so illegal transitions are impossible, quality is provable, and agents read a compact state instead of prose.

## Scope
- The workflow itself: task lifecycle, plan approval, slice judging, later the unattended run.
- Template guidance for projects Armature installs: a skill and a `tdd` addition that have the developer write the transition table first.

## Success
- Illegal transitions are rejected by one engine and by tests.
- Property tests (random walks) show the invariants hold.
- Diagrams are generated from the tables and CI fails on drift.
- Every transition is recorded (who, when, evidence).
- Agents read a compact state file, not progress prose.

## Decisions (owner, 20/12/2026)
- Tables live under `docs/machines/` (agents can edit them after plan approval).
- Store: hybrid. SQLite is the working store (atomic transitions); a JSONL export is committed for reviewable history.
- First slice: S1 task lifecycle.
- Parallel items (owner, 20/12/2026): features and bugs progress in parallel on separate branches or worktrees, each with its own plan, marker, `progress.md` and `deferred.md` under `docs/plan/items/<id>/`. The gate picks the item from the branch name `item/<id>`. Projects with no `docs/plan/items/` folder behave as today. Slice P1 comes before S1. Detail: `parallel-items-proposal.md`.

# Long runs (S10 to S14), added 20/12/2026

The owner confirmed this intent on 20/12/2026. It is kept beside the state machines intent above; both are live.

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

# Second feature, added 22/12/2026

Approved for planning by the owner on 22/12/2026 (msg: "Approved"). It is kept beside the intents above.

What I intend to do is let an installed project plan, build and close one feature after another, so its plan files always describe the app as it is now.

- Affected: anyone adding a feature to a project that already has an approved plan.
- Out of scope: A2A, per-slice review, erosion checks, the `sre` capability, and running `capabilities/autonomous` on an item.
- Success: AC-52 to AC-58 in `docs/plan/ux.md`.
