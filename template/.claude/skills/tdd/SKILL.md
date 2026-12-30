---
name: tdd
description: Red, green, refactor for one task, with what to check when and what proof to keep. Preloaded into the techmarine agent.
---
# Test-driven development

## Purpose
The techmarine always works test first. Each change is small, proven and checked.

## Steps
When the task reads outside input, opens a file or uses a connection, read `common-mistakes.md` in this folder first.

1. Red: write a failing test for the next behaviour. Run it. Keep the failing line.
2. Green: write just enough code to make it pass. Run the test again.
3. Properties: when the task row names Properties, write one property test per property. Run it red first where possible and keep the failing line. See `property-tests.md` in this folder.
4. Mutation and coverage: when the task changes logic, run mutation on the changed code and coverage, as `mutation-and-coverage.md` in this folder says. This is report only. Fix each survivor with a real assertion or explain it, and never edit a test just to move a number.
5. Refactor: tidy up while the tests are green, then repeat from step 1.
6. Never delete or weaken a test, and never skip one, except a test proven flaky (it passes and fails on the same code across repeated runs). Do not delete it yourself first: report `FLAKY: <test>, <runs and failure signature>` under NOT DONE. Delete only when the main session's instructions name the accepted `<task id>-flaky-<n>` id.
7. Integration test: write one when the task crosses a port or a tier.
8. End-to-end test and screenshot: write them when the task changes a screen.
9. Keep a commit to 400 lines or fewer, and a method under 100 lines.
10. Security still applies while coding. Validate input at every boundary.

## When to check what

| When | Run |
|---|---|
| Every edit | The linter |
| Every task | The tests for that task |
| Every finished slice | All tests |

If any check fails, the work goes back to the techmarine.

## Proof to keep
The failing test line, the passing summary line, the lint result, and a screenshot for UI work. Report them in the techmarine's fixed format. Do not claim a result you did not see.

## Output file
None. The proof goes in the techmarine's report.

## Done when
The task's tests pass, the linter is clean, and the proof is in the report, and each named property has a passing test, or `n/a` is stated with a reason, and mutation and coverage results are reported or `n/a` is stated with a reason.
