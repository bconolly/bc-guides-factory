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
- 25/12/2026, owner ("Yes please"), P2 session: `FEAT-overlap`, a rule and a check for open items that change the same code, planned after P2 merges. Rule: never two agents on one branch; two features that change the same files take turns; a bug fix may run beside a feature and merges first; two bug fixes in the same files take turns or are combined. Check: when an item's plan is approved, compare its task files with those of other open items and show the overlap, so the owner chooses to wait or go ahead. A warning, not a block, because files such as route lists are often shared harmlessly. Limits to settle in its plan: it sees only pushed plans and listed files.
