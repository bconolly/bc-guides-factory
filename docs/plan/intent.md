# Intent: unhobbling the harness

Confirmed by the owner on 11/12/2026. Slice 8's intent is in `docs/plan/archive/intent-slice-8.md`.

What I intend to do is make the harness get out of Claude's way, without losing the boundaries.

## Users and who is affected
- The owner, running builds with the factory.
- People who install Armature into their projects. They get the change on upgrade.
- This factory repo, which runs the same harness.

## Problem
First-pass code quality, security included, is lower than the owner wants, and the rework costs time and money. The goal is high quality on the first pass. For example, `/simplify` regularly finds duplicate code, which the harness should prevent as it goes.

## Must-haves
- Keep the outcomes: owner approvals, evals and continuous improvement, security, and traceability of what was done.
- How each outcome is achieved is open to change. Outcomes over outputs.

## Out of scope
Nothing, unless it fundamentally changes what the factory does.

## Platform
Claude Code only. The harness is Markdown, Bash, Python and jq, installed by `install.sh` and `install.ps1`.

## Success measure
Each better than a baseline measured before the change:
- `/simplify` and reviewer findings per task, duplicate code in particular.
- Review turns per task.
- Cost and time per slice.
- Scores on `docs/eval-tasks.md`.

Starting input: the unhobbling lines dated 11/12/2026 in `docs/plan/backlog.md`.
