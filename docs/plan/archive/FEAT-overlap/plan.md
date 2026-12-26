# Plan

Item: `FEAT-overlap`, warn when two open items change the same code. Source: `docs/plan/overlap-proposal.md`.

## Intent

Before code is written, tell the owner that an item will change files another open item also changes. The owner waits or goes ahead. A warning, never a block. See `intent.md`.

## UX and acceptance criteria

The owner sees a short text result and one card for each overlapping item. No screen. See `ux.md`.

- AC-1: For an item, the script lists every other open item that plans or has changed the same file, or a folder holding it, and says which is planned and which is changed.
- AC-2: It finds items on local and fetched `origin` branches by the existing branch rule. A closed item that is not merged is open. An item archived on `origin/main` is not.
- AC-3: Plain, backticked, braced, glob and folder entries are read as in the table in the source proposal. Anything unreadable is named by item and task id, and the result then never says there is no overlap.
- AC-4: The script changes no file, branch or setting, uses no network, and runs nothing from a branch. No plan prose reaches its output. Every name it prints is plain ASCII and at most 200 characters.
- AC-5: `plan-approval` shows the result and the matching rule, and asks wait or go ahead before, and apart from, the approval question. Wait writes no marker.
- AC-6: `build-slice` and `close-feature` check again. Building asks only about items with no recorded `go ahead`.
- AC-7: Each choice is recorded in the item's `progress.md` with the owner's words. Both record checks still pass with those lines present.
- AC-8: A failed fetch or a check that could not run is stated plainly, and the owner can still go ahead.
- AC-9: With no `docs/plan/items/` folder, behaviour is as today. `plan-gate.sh`, `item-dir.sh` and `settings.json` do not change.
- AC-10: The guide states the four-part rule once. The skills point to it.
- AC-11: One real run with two overlapping items is recorded in `docs/evals.md`, with how many warnings were useful.

## Architecture

One read-only script beside `check-owners.sh`, one shared reader for the Files column, and a step in three skills. No hook, gate or settings change. See `architecture.md`.

## Security

Other branches are untrusted text: compared, never run, and never printed as prose. Eight STRIDE rows, all open until built. See `security.md`.

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

`tests/overlap_test.sh` joins `tests/run-all.sh`. No workflow change. Not deployed.

## Slices and tasks

S1 Overlap warning. There is no app, so no walking skeleton. Build in order, after S50's switch and P2.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-overlap-T1 | Read the Files column | S1 | AC-3 | `template/.claude/skills/build-slice/plan-slices.sh`, `tests/overlap_test.sh` (new), `tests/run-all.sh`, `docs/harness-changes/FEAT-overlap.md` | 250 | for generated paths, writing them plain, backticked or braced gives the same list; any input ends in a list or an unreadable mark, never a crash |
| FEAT-overlap-T2 | Overlap check | S1 | AC-1, AC-2, AC-3, AC-4, AC-8, AC-9 | `template/.claude/skills/plan-approval/check-overlap.sh` (new), `tests/overlap_test.sh`, `docs/harness-changes/FEAT-overlap.md` | 380 | if A overlaps B then B overlaps A; branch and row order never matter; hostile names and plan text never appear in the output; a run changes no file or ref |
| FEAT-overlap-T3 | Ask, record and check again | S1 | AC-5, AC-6, AC-7, AC-8, AC-9, AC-10 | `template/.claude/skills/{plan-approval,build-slice,close-feature}/SKILL.md`, `template/docs/parallel-items.md`, `README.md`, `tests/template_test.sh`, `tests/overlap_test.sh`, `docs/harness-changes/FEAT-overlap.md`, `.claude/skills/build-slice/SKILL.md` (exact copy of the template file, made by the main session after both reviews pass) | 200 | n/a: instructions with static checks, plus one example test that both record checks accept the new lines |

## Differs from the draft

The owner said yes to 1 and 2 on 25/12/2026 ("Yes"), after approving the build on a card the same day ("Yes, plan, build and merge (Recommended)").

1. **The real run is a follow-up. Accepted by the owner, 25/12/2026, msg: "Yes".** The draft has it as task T4. `close-check.sh` needs every task in this table done or removed by the owner, and `build-slice` runs the full tests only when every task is done, so the item could not close while T4 waits. AC-11 is therefore in the deferred section below, and T4 is done after the merge. On a no, T4 goes back in the table and the merge waits for it.
2. **"Wait" at a later slice deletes the marker. Accepted by the owner, 25/12/2026, msg: "Yes".** The draft covers wait only before approval. By a later slice the marker exists, so the gate would stay open. The item's marker is deleted as `plan-approval` step 8 does, and the owner approves again when the wait ends. That follows D-5. On a no, the agent only stops, and the gate stays open.
3. **T3 copies one skill file to the root.** The draft leaves root copies to T4, but `tests/template_test.sh:788` needs the root `build-slice/SKILL.md` to equal the template copy. The main session reports the owner's yes for P2 and FEAT-overlap on 25/12/2026, `msg: "Yes, exact copies of skills only (Recommended)"`. The main session copies the file after both reviews pass, not the techmarine.
4. **Names such as `Makefile`.** The draft ignores a word with no `/` and no extension, so `src/a.rs, Makefile` would silently miss one file and break AC-3. Here such a word counts when it is a top-level name in the repo. This can only add a warning.
5. **Names with spaces.** The draft calls them unreadable. That can only be seen inside backticks. Without them, `my file.md` is read as `file.md`.
6. **Reusing the branch rule.** The draft says `item-dir.sh` cannot be called. `item_named` can, on a temporary folder of marker text, so the marker rule is not written twice. The shared test cases stay. AC-4 still holds: nothing in the project changes.
7. **"How to run it" is `n/a`.** With no app, any other text makes `build-slice` ask for a walking skeleton approval. The draft's command is under "Proof" in `architecture.md`.
8. **The owner runs `git merge`.** New since the draft. The wait and close steps in `architecture.md` fit this.

## Deferred acceptance criteria

- AC-11: the real run needs the owner and two overlapping items in a real project, so it is done after the merge as the follow-up FEAT-overlap-T4. Waiting for the owner's yes, see point 1 above.

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [x] Plan approved: 25/12/2026, card "Yes, plan, build and merge (Recommended)", then "Yes" to points 1 and 2 above
