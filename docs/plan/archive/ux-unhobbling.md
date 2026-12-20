# UX: unhobbling the harness

No screens. The owner chose on 11/12/2026 to skip the UX step, so the acceptance criteria come from the must-haves and success measures in `docs/plan/intent.md`. They state outcomes only. How each is met is for the architecture. Slice 8's UX is in `docs/plan/archive/ux-slice-8.md`.

## Acceptance criteria

- AC-1: Before any harness change, a baseline for the four success measures is recorded in `docs/evals.md`: findings per task from the reviewers and `/simplify` (duplicate code counted on its own), review turns per task, cost and time per slice, and scores on the tasks in `docs/eval-tasks.md`. The owner approves the eval tasks.
- AC-2: After the change, the same four measures are re-run on the same tasks and recorded beside the baseline. Each is better than the baseline, or the owner accepts the gap in their own words.
- AC-3: Approvals still hold. Code cannot be written before the owner approves the plan, and only the owner's own message or card click accepts a finding, a drop or a slice. The existing tests for these gates pass, and a test that is removed or changed is named, with the reason, in the slice record.
- AC-4: Security still holds. Every change is security-reviewed before it is merged. The deny rules and the sandbox are unchanged or stricter.
- AC-5: Traceability still holds. For every task, the record shows what changed (commits), who approved what, and the review verdicts.
- AC-6: Evals and improvement still hold. Reviewer misses still lead to the eval set. When the model changes, there is also a step that reviews the harness rules for removal and re-runs the eval set.
- AC-7: Every rule, step or agent that is removed or changed is listed in the slice record with its reason.
- AC-8: The changes reach installers on `install.sh --upgrade` and `install.ps1 -Upgrade`, this repo runs the same harness after its own upgrade, and `bash tests/run-all.sh` passes.
