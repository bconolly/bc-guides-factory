# Intent: fix the prompt audit findings (FEAT-prompt-audit)

Status: confirmed by the owner on 30/12/2026.

## User and who else is affected

The owner, running Claude Code in this project, and anyone who installs the Armature template. The `simplify`, reviewer and long-skill changes ship to them too.

## Problem

A prompt audit on 30/12/2026 found instructions that do not fit this project, contradict each other, start more agents than needed, or bury the normal path in special cases.

## Must-haves

- Finding 1: remove the Rust rules from the root `CLAUDE.md` only. The template keeps them, as `docs/plan/claude-md-rules.md` records.
- Finding 2: `simplify` uses subagents only for a large diff across unrelated modules.
- Finding 3: the `commissar` and `inquisitor` descriptions allow for one review per slice when the approved plan marks the slice.
- Finding 5: split `bugfix` and `intent-interview` into a main file plus a companion file, moving the text word for word. The owner agreed on 30/12/2026 to drop the `build-slice` split.
- Findings 6 to 11: give the owner the plugin steps, and a corrected line 48 for the `office-hours` skill. The owner applies them.

## Out of scope

- Finding 4, three agents for each change, stays as it is: the owner's "1 yes", 30/12/2026.
- Any change to a hook, a turn cap or an approval rule, and any weakened test.
- The text of the AWS, `deep-research` and `comps-analysis` skills, which are maintained elsewhere.
- The tests that carry on when `mktemp -d` fails. That is a separate bug.

## Platform

Markdown skill and agent files, and Bash tests. No app, no screens, not deployed.

## How success is measured

- The full tests and lint do no worse than the baseline.
- Root and template copies of the changed skills and agents match.
- Every approval rule is still present after the split.
- `/simplify` starts no subagent on a small diff.
