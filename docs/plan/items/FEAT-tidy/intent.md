# Intent: clear the S50 list (FEAT-tidy)

Status: draft, 25/12/2026. Not approved. No code until the owner approves `plan.md`.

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

## Open questions (owner only)

1. **Will you make the new `check` job required here?** Only you can set it on GitHub. Of the last 20 merged pull requests, 17 would have needed your bypass, because most work here touches tests, `.claude/`, `.github/`, a plan or a marker.
   - Recommendation: yes. Stopping those is the purpose. If no, T1 still shows a red check, and row S50-T1-sec-3 stays open or is accepted in your words.
2. **Should unattended runs refuse a project that has `docs/plan/items`?** The runner needs a root `plan.md` today, so such projects mostly cannot run now. Item patterns in the sandbox settings would do nothing on Linux.
   - Recommendation: yes, refuse with a clear message.
3. **May these five rows be left, each with a written reason?** S50-T4-sec-2 (needs another process writing during the report), S50-T4-sec-5 (documented, and the guard here refuses it), S50-T5-fix1-sec-7 (only after you removed an unfinished task), T1.10-sec-3 (Mac grading is untested) and T1.10-sec-4 (srt has no size option).
   - Recommendation: yes. The tasks write the reason in the guide; the row closes on your words.
4. **For Ubuntu 26.04 and self-hosted runners, is a written warning enough?** The other choice is a CI job on 26.04 that is allowed to fail.
   - Recommendation: the warning only. Add the job when you want to move to 26.04.
5. **Do you accept byte copies into root `.claude/` for T5 and T6?**
   - Recommendation: yes, one acceptance per task, after both reviews.
