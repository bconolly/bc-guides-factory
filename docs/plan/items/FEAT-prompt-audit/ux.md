# UX: fix the prompt audit findings (FEAT-prompt-audit)

Status: approved by the owner on 30/12/2026. No screens, so the accessibility, native control and layout questions do not apply and there are no mockups.

## What the owner sees

- `/simplify` on a small diff reports its findings without starting a subagent. On a large diff across unrelated modules it starts one for each independent part.
- Every other command behaves as it does today. `bugfix` and `intent-interview` read a companion file when the case it covers comes up.
- For each root file the owner applies by hand, a patch and the command that checks it.

## Acceptance criteria

- AC-1: The root `CLAUDE.md` holds no Rust command, domain crate, or ports and adapters rule, and still names the test and lint commands under Project. `template/CLAUDE.md` is unchanged.
- AC-2: `simplify` checks all four angles directly, and uses read-only subagents only when a large diff spans unrelated modules. The four angle names, the hand-off to the `techmarine` and the Unproven line stay.
- AC-3: The `commissar` and `inquisitor` descriptions say they run after every techmarine task, or once at the end of a slice the approved plan marks for one review. A test fails without that wording.
- AC-4: `bugfix` and `intent-interview` each have one companion file. Every line moved is word for word the same, and no line of the old skill is missing from the pair, except where a pointer replaces a heading or a step reference.
- AC-5: Both of those `SKILL.md` files say when their companion must be read, before the step that needs it.
- AC-6: No approval, owner's-words, turn cap or stop rule is removed or reworded. No test is removed or weakened: a check on moved text looks for the same text in the companion file.
- AC-7: A fresh install and an upgrade both deliver the companion files, and the root and template copies of every changed skill and agent are byte-identical once the owner has applied the root patches.
- AC-8: The full tests and lint do no worse than the baseline taken on `f66de524`.
- AC-9: The owner has written steps to disable `pr-review-toolkit`, `feature-dev` and the `code-review` plugin for this project, and a corrected line 48 for `office-hours`. No plugin file is changed by this item.
- AC-10: `/simplify` is run on one small and one large diff, and the `docs/eval-tasks.md` list is run after the wording slice and after the split. Results, or the reason a run was not made, are recorded.
