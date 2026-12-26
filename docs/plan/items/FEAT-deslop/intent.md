# Intent: plainer mockups from the artificer (FEAT-deslop)

Status: draft, 26/12/2026. Not approved. No code until the owner approves `plan.md`.

What the owner intends: "See what we can add to our UX agent", then "Yes, draft the plan for all seven additions". The seven came from a LinkedIn post by Addy Osmani on fixing AI-generated UI and the `deslop-ui` skill by Grant Evans (`gwevans/skills` on GitHub), compared with `.claude/agents/artificer.md`.

## Users and who is affected
- The owner, who reviews the mockups.
- Projects that install or upgrade Armature, because the agent file ships to them.

## Problem
- `artificer.md` covers style (tokens, one primary button, no gradients, icons or emoji) but not wordy copy, invented data, layout priority, or empty, loading and error states.
- Interaction rules are not asked for, so they can be missing from the acceptance criteria.

## Must-haves
The seven additions: copy, no invented data, less decoration, layout, states, behaviour as draft criteria, and a final pass.

## Out of scope
- Installing `deslop-ui`. It would repeat and partly contradict our rules. No `LICENSE` file was found at its repository root on 26/12/2026, so the rules are in our own words.
- Its rules on tooltips for secondary text, brand logos, icon sets and no hint text on inputs.
- Changes to `ux/SKILL.md`, `armature.css`, or any existing artificer rule.
- Checking a built app's UI. The artificer only makes mockups.

## Platform
One Markdown agent file (template and root copy) and a Bash test. No dependency.

## Success measures
- The new check fails before the change and passes after it, and the full suite passes.
- The owner sees a sample mockup made with the new rules before accepting the root copy.
