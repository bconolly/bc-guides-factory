# Plan

## Intent

Item `FEAT-records`: stop the main session's own progress records from blocking a review, without loosening the review rule. See `intent.md`.

## UX and acceptance criteria

No screens.

- AC-1: `build-slice` says to call `techmarine` and the two reviewers in the foreground where the session allows it, so the turn does not end while the record is uncommitted.
- AC-2: Before every review turn, `build-slice` checks whether `progress.md` or `deferred.md` changed in the reviewed range. If so, it first stops for the owner if the change holds a row or quote the main session did not write. Then it takes them out of the range in one commit that holds nothing else, and keeps their current content uncommitted in the working tree. They are committed when the task is `done`.
- AC-3: A scripted test in a throwaway repository runs the command from the skill. Afterwards the reviewed range names neither file, both files on disk are byte for byte the same, and the task's other changes are still in the range. It covers a file that did not exist at the base.
- AC-4: The commissar's rule on these files is word for word the same.

## Architecture

Two additions to the build steps: keep the turn open during reviews, and take the records out of the reviewed range if they got in. See `architecture.md`.

## Security

Two rows, both open (planned). See `security.md`.

## Cost

No service or licence. Agent tokens: unknown.

## CI and deployment

The test runs in the existing `tests/hooks_test.sh`. No workflow change. Not deployed.

## Slices and tasks

Closes FEAT-tidy-T1-code-6, whose row is in `docs/plan/items/FEAT-tidy/deferred.md`. The owner accepts one finding on the change to `.claude/`, which the inquisitor always reports.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-records-T1 | Keep progress records out of reviewed changes **[owner accepts]** | S1 Records out of review | AC-1, AC-2, AC-3, AC-4 | `template/.claude/skills/build-slice/SKILL.md`, `.claude/skills/build-slice/SKILL.md`, `tests/hooks_test.sh`, `docs/harness-changes/FEAT-records.md` | 60 | n/a: prose, and one scripted example with a file present and absent at the base |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: draft agreed by the owner on 23/12/2026 (`intent.md`)
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA: none added (`security.md`)
- [x] Authorisation and roles answered: no roles added (`security.md`)
- [x] NIST and OWASP guidance applied: A08 (`security.md`)
- [x] STRIDE table filled in for each trust boundary: two rows, open until FEAT-records-T1 is built (`security.md`)
- [x] SBOM kept, and trusted libraries only: no dependency added
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [x] CI planned and deployment assessed: runs in the existing `tests/hooks_test.sh`, no workflow change; not deployed
- [x] Plan approved: by the owner on a card, "Yes, approve the plan", 26/12/2026, for code edits on `claude/loving-meitner-ab4r90`
