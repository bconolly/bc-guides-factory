# Intent: four quick wins (FEAT-quick-wins)

Status: draft, waiting for the owner's approval.

On 28/12/2026 the owner chose "Quick wins: items 1, 6, 7 and 8" from a review of `docs/plan/backlog.md`. Each was checked against `main` at 0d325f2 that day and is still missing.

- Item 1: two safety sentences in `CLAUDE.md`, one about approval markers and one about fakes in tests.
- Item 6: `install.sh` prints C1 control characters and bidi overrides that `install.ps1` removes. Tried with both filters, `clean` and `clean_answer`: the bytes for U+009B and U+202E came through.
- Item 7: `capabilities/autonomous/run.sh` enforces a budget, a turn cap and a time cap, and the prompt does not mention them.
- Item 8: `intent-interview` asks one question at a time, in any order, with no best guess and no point at which to stop.

- Affected: anyone who installs Armature or builds with it, and the owner's unattended runs.
- Out of scope: every other backlog item, the paid eval runs (item 2), and `install.ps1`, which already removes these characters.
- Success: AC-1 to AC-8 in `plan.md`.
