# Backlog

Work the owner wants done later, not in the current slice. Each line has the date it was added and where it came from.

- 10/12/2026, slice 8 interview: better automatic stack detection in the installers, for repos with no root manifest.
- 10/12/2026, slice 8 interview: split up the 812-line `install.sh` (`docs/plan/existing-code.md`, Obvious risks).
- 10/12/2026, slice 8 interview: review which files count as Rust-only (`install.sh:203`).
- 11/12/2026, unhobbling review (claude.dev "Unhobbling agent harnesses", 08/12/2026): review once per slice as a completion check, instead of both reviewers after every task; keep per-task review only where a boundary matters (`.claude/`, `.github/`, auth). Measure cost and score with `eval-set` before and after.
- 11/12/2026, unhobbling review: offer the agents instead of making delegation mandatory ("`developer` writes all code"), and say when delegating is worth it.
- 11/12/2026, unhobbling review: show the real time, turn and budget caps in the unattended prompt (`capabilities/autonomous/run.sh:203-206` sets them but does not tell Claude).
- 11/12/2026, unhobbling review, lower priority: shorten the step-by-step process in `build-slice` and `bugfix` to the boundary rules; give a reason for each kept "never" rule; move mutation and coverage to slice end; set effort in agent frontmatter; add a general problem-report path for unattended runs; add real tasks to `docs/eval-tasks.md` (it holds only the example row) so the changes can be measured.
- 11/12/2026, unhobbling review (with the Osmani "ratchet"): add a removal step to match the add-a-rule step (`code-reviewer.md`, Reviewer misses table). When the model changes, review the rules in `CLAUDE.md`, agents and skills for removal, and re-run `eval-set` before and after.
- 11/12/2026, unhobbling review: do first. Check that `/doctor prompt-audit` and `/claude-api harness-audit` exist in the installed Claude Code, run them, and add real tasks to `docs/eval-tasks.md` as a baseline before changing any agent, skill or hook.
- 11/12/2026, unhobbling review: trim the developer's fixed 15-field report (`template/.claude/agents/developer.md`) to the fields the main session acts on (task, changed files, red and green, needs owner approval, not done).
- 11/12/2026, unhobbling architecture: measuring tasks from the owner's own projects (intake, fixture check, secret scan), dropped from S1 by the owner.
- 15/12/2026, S8.1 architecture: make bash `clean` and `ask` (`install.sh:83`, `:691`) strip C1 controls and bidi overrides as PowerShell `StripCtl` does. Owner chose a later task.
- 17/12/2026, belai-additions architecture (Q9): a template CI job that runs `run-tests.sh` for non-Rust stacks. Owner chose none for now.
- 25/12/2026, switch to one plan per feature: later state machine slice S2, no task rows yet, planned after the owner accepts S1. #169 (state machines S2, AC-10) stays parked until P2 is done. AC-10: Later slice S2: the plan-approval and slice machines, and `.claude/` hooks calling the engine and failing closed. Planned after the owner accepts S1.
- 25/12/2026, switch to one plan per feature: later state machine slice S3, no task rows yet, planned after S2. AC-11: Later slice S3: Mermaid diagrams generated from the tables, and a CI check that fails when a committed diagram drifts from its table.
- 25/12/2026, switch to one plan per feature: later state machine slice S4, no task rows yet, planned after S3. AC-12: Later slice S4: a `state-machines` skill and a `tdd` addition for installed projects, with the exhaustive transition test pattern for Rust `proptest` and TypeScript `fast-check`.
- 25/12/2026, switch to one plan per feature: later state machine slice S5, no task rows yet, planned after S4. AC-13: Later slice S5: `docs/eval-tasks.md` is re-run after the agent and skill edits, and the result is recorded in `docs/evals.md`.
