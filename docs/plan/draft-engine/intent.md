# Intent: one checked record per feature (FEAT-engine)

Draft for the owner, 25/12/2026. Not approved. It becomes `docs/plan/items/FEAT-engine/intent.md` once item folders exist.

## Statement

What I intend to do is have a small program, the engine, keep each feature's task record. Steps can then only happen in the allowed order, review rounds are counted instead of typed, and every step keeps who, when and the evidence. The hooks and skills rely on it, and it becomes the normal way to build a new feature.

It carries on the owner's intent of 20/12/2026 (`docs/plan/intent.md`, first section). The owner chose "Keep the full engine" on 25/12/2026, over building a small review check first.

## User and who else is affected

- The owner, and every session that builds in this repo.
- Projects that install Armature and use a folder per feature. Projects with one plan see no change.

## Problem

- The hook that checks the record says it does not check that steps happen in order (`template/.claude/hooks/progress-check.sh:11-12`).
- Review rounds and fix rounds are typed by the agent. The limit on fix rounds is only an instruction (`template/.claude/skills/build-slice/SKILL.md`, step 6).
- The first engine is on `main`, but nothing uses it. The second part (#169) assumes one shared record, which is going away.
- No recorded problem in `docs/evals.md` was caused by a step out of order. This is a safeguard, not a fix for something that has already gone wrong.

## Must-haves

1. One history per feature, so features on different branches never clash over it.
2. A step out of order, by the wrong role, or in the wrong review round is refused.
3. The hooks and skills depend on it. A feature that uses it cannot go back to a hand-kept record without the owner's recorded words.
4. Nothing the owner or another skill wrote in the record is lost.
5. A set path from one trial feature to the default for new features, here and in installed projects.
6. If the engine is broken or missing, work stops with a clear message. It never carries on unchecked.

## Out of scope

- Diagrams (S3) and guidance for other projects' own state machines (S4) from the 20/12/2026 intent.
- Unattended runs, which do not support feature folders yet.
- Projects with a single plan, and features already under way when the engine becomes the default.
- Proving who made a step. An agent can still claim a role it does not have, so the owner's own yes stays the real guard.

## Platform

macOS, Linux and WSL2, with Bash and Python 3. Python is a new need for installed projects that use the engine.

## Success

- AC-1 to AC-15 in `plan.md` hold. AC-16 and AC-17 are optional.
- One real feature is built, approved and closed with the engine, with no hand edit of its record.
- Every new feature after the switch either uses the engine or shows the owner's words for turning it off.
