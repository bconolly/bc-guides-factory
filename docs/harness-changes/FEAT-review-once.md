# Harness changes: FEAT-review-once

| Date | Slice | Task | Item | Change | Reason | AC |
|---|---|---|---|---|---|---|
| 27/12 | RO1 | FEAT-review-once-T1 | template/.claude/agents/inquisitor.md | changed | A confirmed finding of low or informational severity no longer makes the verdict CHANGES by itself. A second copy of a security check, a change that needs the owner's acceptance and an open STRIDE row the diff touches still do, and a second copy is now labelled `second copy:`. A finding with no stated severity still does. Severity is rated by effect. | AC-1, AC-7 |
| 27/12 | RO1 | FEAT-review-once-T1 | template/.claude/skills/build-slice/SKILL.md | changed | A small security finding is recorded in `deferred.md` like a `minor` one, and small findings never go back to the techmarine on their own or after a PASS. Owner acceptance no longer needs to name small ids, and both acceptance paths apply the done rules. Serious is defined, and when owner acceptance is the only reason for CHANGES the owner is asked and the techmarine is not called. | AC-2, AC-7 |
| 27/12 | RO1 | FEAT-review-once-T1 | template/.claude/skills/build-slice/review-checks.md | changed | A small finding whose quote cannot be found is recorded, not sent to the techmarine. | AC-2 |
| 27/12 | RO1 | FEAT-review-once-T1 | tests/template_test.sh | changed | Adds checks for the new wording, including the kinds that still block. The deferral check now pins the three kinds that may be deferred. No check is removed. | AC-1, AC-2, AC-7 |
