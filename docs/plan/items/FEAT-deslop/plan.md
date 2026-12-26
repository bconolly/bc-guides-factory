# Plan: plainer mockups from the artificer (FEAT-deslop)

Status: draft, 26/12/2026. Not approved. No code until the owner approves this plan. AC ids are local to this item; outside its folder write `FEAT-deslop/AC-1`.

## Intent

Add seven rules to the artificer agent so its mockups have less text and decoration, no invented data, and the states and behaviour a build needs. Details: `intent.md`.

## UX and acceptance criteria

No screens of our own. From `ux.md`.

- AC-1: `artificer.md` holds all seven rules as worded in `architecture.md`. A test names a key phrase from each and fails if one is missing.
- AC-2: Every line in `artificer.md` before this change is still there, unchanged.
- AC-3: The template and root copies are byte-identical, and the owner accepted the root copy.
- AC-4: `docs/harness-changes/FEAT-deslop.md` has a row for each changed harness path.
- AC-5: The owner is shown a sample screen, with its empty state, made by the artificer with the new rules. Phone and desktop screenshots are included, or the report says there was no browser.

## Architecture

Seven bullets added to `artificer.md`, nothing removed. The exact wording to approve is in `architecture.md`.

## Security

Three STRIDE rows in `security.md`, all open (planned). No new permission, tool or dependency.

## Cost

No paid service. Agent tokens and CI minutes: unknown. Each later mockup run may cost more, because states are separate files.

## CI and deployment

No workflow or suite list change. The new check goes in `tests/template_test.sh`. Not deployed. Installed projects get the rules with their next upgrade.

## Slices and tasks

One slice, one task. **[owner]** means it changes `.claude/`, so `inquisitor` holds it until the owner accepts. "+ root" means the same file under root `.claude/`, byte for byte. The size is an estimate.

1. Red: add one check for a key phrase from each rule. It must fail on the current file.
2. Green: add the seven bullets to the template file and copy it to the root.
3. Run the lint commands and the full suite, then both reviewers.
4. The artificer makes the AC-5 sample in `docs/plan/items/FEAT-deslop/mockups/`, because the agent writes only under `docs/plan/`. Show it, then ask the owner to accept the root copy.

`FEAT-dry` T1 and other open work also edit `tests/template_test.sh`, so expect a small merge there.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-deslop-T1 | Add the seven rules **[owner]** | FEAT-deslop Plainer mockups | AC-1, AC-2, AC-3, AC-4, AC-5 | `template/.claude/agents/artificer.md`, + root, `tests/template_test.sh`, `docs/harness-changes/FEAT-deslop.md` | 30 | n/a: prose with a static check |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [ ] Intent framed through the interview
- [x] UX mocked up: no screens of our own; AC-5 gives a sample
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-5, from the seven rules as there are no mockups
- [x] Architecture uses DDD and vertical slices: n/a, one agent file
- [x] SOLID principles applied: n/a, no code beyond one test check
- [x] ACID transactions wherever there is a data store: n/a, no data store
- [x] APIs separate the tiers, with logic in the right tier: n/a, no API
- [x] Event driven where more than one domain is involved: n/a, one domain
- [x] Authentication answered, including social logins and MFA: unchanged, `security.md`
- [x] Authorisation and roles answered: unchanged, `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: three rows in `security.md`
- [x] SBOM kept, and trusted libraries only: no dependency added
- [ ] CI security checks in place before PR acceptance
- [x] Costs considered: no paid service; tokens unknown, see Cost
- [x] CI planned and deployment assessed: existing suite; not deployed
- [ ] Plan approved
