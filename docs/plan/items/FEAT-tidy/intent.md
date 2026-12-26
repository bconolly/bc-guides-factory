# Intent: clear the S50 list (FEAT-tidy)

Status: the owner approved `plan.md` on 26/12/2026.

What the owner intends: close the findings left open by slice S50 (one plan per feature). The owner said yes to planning these. Source: 25 `open` rows in `docs/plan/deferred.md`, 6 older rows that are still true and have no task, and 2 left by P2. The other 35 older rows are sorted in `old-findings.md`: they are fixed, wait for S2 or S3, or need the owner to close them.

## Users and who is affected
- The owner, who merges here and accepts every `.claude/` and `.github/` change.
- Agents that build and review in this repo.
- Projects that install or upgrade Armature, for the skills, agents and capabilities.

## Problem
- In this repo a pull request can change a plan or an approval marker and merge with no failing check. The owner is told, and nothing stops it.
- The unattended settings name the root marker, not item markers. Other checks limit the harm today, but the run does not say it needs a single plan.
- Several checks skip what they cannot read and do not say so: the harness guard, the SRE report and the deferred check.
- Six older rows were planned in tasks that no longer exist.

## Must-haves
- A change to a plan or marker fails a check here, and the owner can require that check.
- What a check cannot read, it reports.
- Every carried row ends in a fix, or in a reason in the owner's words.

## Out of scope
- Rows that FEAT-dry or FEAT-deferred (S35) already carry, and anything in FEAT-close.
- The state machine rows for S2 and S3.
- Unattended runs with one plan per feature.
- Moving to a newer srt or to Ubuntu 26.04.

## Platform
Bash, Python, jq, GitHub Actions and Markdown in this repo. No screens, no new dependency.

## Success measures
- All 33 rows can be closed.
- After T1 and the owner's setting, a test pull request that changes a marker cannot merge without a bypass.
- No existing check is removed or made weaker, except the one that accepts a repeated id inside one record, which is reversed.

## Owner's answers (cards, 26/12/2026)

1. Make the new `check` job required here, once T1 is merged: "Yes, require it (Recommended)". The owner knows that 17 of the 20 merged pull requests before 25/12/2026 would have needed their bypass, and that another session can then no longer merge those for them.
2. Unattended runs refuse a project that has `docs/plan/items`: "Yes, refuse clearly (Recommended)".
3. Leave five rows, each with a written reason: "Yes, leave all five (Recommended)". The task that writes the reason closes the row with these words.
   - S50-T4-sec-2: needs another process writing during the report.
   - S50-T4-sec-5: documented, and the guard here refuses it.
   - S50-T5-fix1-sec-7: only after the owner removed an unfinished task.
   - T1.10-sec-3: Mac grading is untested.
   - T1.10-sec-4: srt has no size option.
4. Ubuntu 26.04 and self-hosted runners get a written warning, not a CI job: "Yes, warning only (Recommended)".
5. Byte copies into root `.claude/` for T5 and T6: "Yes, copy them (Recommended)". The owner still accepts each task's files after both reviews.
6. Close S1-T1-sec-4 as not reproduced: "Yes, close it (Recommended)". Done in `docs/plan/deferred.md`.
7. GitHub blocks the trigger of the new check in public repositories. Allow it in the settings, for `check.yml` only: "Allow it in settings (Recommended)". The owner adds the policy.
8. Add a task that puts this setting in the guide: "Yes, add the task (Recommended)". The changed plan was approved by card the same day: "Yes, approve it (Recommended)".
