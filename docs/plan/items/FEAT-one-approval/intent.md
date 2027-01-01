# Intent: one approval per feature (FEAT-one-approval)

Status: approved by the owner on 30/12/2026. Direction chosen by the owner on 30/12/2026.

## Problem

With a `docs/plan/items/` folder, code edits need two approvals: the feature's own marker, and the root marker `docs/plan/APPROVED`, which holds one hash of the shared `intent.md`, `architecture.md` and `security.md`.

Every close changes those files and rewrites the root marker. `merge-main.sh` also deletes the root marker each time it brings `main` into a branch, even when nothing conflicts. So one feature closing makes the owner approve again on every other open branch, though each text was already approved.

Measured on 30/12/2026: of 34 merges of `main` into a branch since 26/12/2026 that could be replayed, the root marker conflicted in 6, and in 2 of those it was the only conflict. The shared design files conflicted in 3.

On 29/12/2026 a feature merged before its close and left `main` with no root marker. Code edits stayed refused on branches that brought `main` in until another pull request restored it.

## What the owner asked for

- 30/12/2026: "Also the multi feature parallel editing isn't great, come up with some options that remove the consolidated plan approval".
- 30/12/2026, by card: "Drop it, keep one yes at close".

## Goal

Only a feature's own approval unlocks code. The owner sees a feature's changes to the shared design files once, at close, and again only if bringing `main` in conflicts in those files.

## Not in this feature

- Stopping conflicts in the shared design files themselves (the third option on the card, not chosen).
- Projects with no `docs/plan/items/` folder. Their root marker approves `plan.md` and stays as it is.
- The overlap questions, the review loop and the other close checks.
