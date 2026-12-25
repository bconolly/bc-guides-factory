---
name: ux
description: Design the user experience first. Mock up screens with the artificer agent and turn the agreed mockups into numbered acceptance criteria.
---
# UX first

## Purpose
Design the experience before the architecture. The mockups become the acceptance criteria that the justicar scores later.

## Steps
With `docs/plan/items/`, follow `plan-approval` Item mode: the files named below are the item's, in `<D>`; read the shared ones too, for the app as it is now. Give `<D>` to the agent. The shared `armature.css` is not replaced for one feature.

1. Read `docs/plan/intent.md`. Stop and say so if it is missing.
2. Ask the owner the three questions, one at a time:
   - Do you want it to be an accessible app?
   - Do you want native controls for the platform?
   - Do you need to support different layouts?
3. Call the `artificer` agent with `docs/plan/intent.md` and the answers. Tell it to use `docs/plan/mockups/armature.css`. If the owner has their own design system, replace that file with theirs first.
4. Show the owner the mockups and the screenshots the artificer reports. If the artificer says it had no browser for screenshots, say so and do not claim any.
5. Take the owner's feedback and call `artificer` again. Repeat until the owner is happy.
6. Write numbered acceptance criteria, AC-1 and up. Each one must be checkable by a test or a screenshot.
7. Write the criteria and the mockup list to `docs/plan/ux.md`.
8. Do not record secrets, credentials or personal data in plan files.

## Output file
`docs/plan/ux.md`, with the owner's answers, the mockup files in `docs/plan/mockups/`, and the numbered criteria.

## Done when
The owner has agreed the mockups and the criteria, and `docs/plan/ux.md` is written.
