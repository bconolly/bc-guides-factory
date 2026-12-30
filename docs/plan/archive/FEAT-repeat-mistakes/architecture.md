# Architecture: stop the mistakes that keep repeating (FEAT-repeat-mistakes)

Text only. No code, service or dependency.

- **Place:** the notes sit beside the `tdd` skill, which the `techmarine` already loads. Supporting files are read only when needed. In the pilot, notes put straight in the instructions cost less than searching the library on all 3 tasks (one run each).
- **Size:** `SKILL.md` grows by one line. Each supporting file has a 50-line limit, held by a test.
- **One source:** a note names a limit or rule once. Generator advice goes in `property-tests.md`, not in the new file.
- **Both copies:** the template and this repo's own `.claude/` change together.
- **Undo:** revert the commit.

## Tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-repeat-mistakes-T1 | Plan rows without test names, and the four notes **[owner]** | FEAT-repeat-mistakes Notes | AC-1, AC-2, AC-3, AC-4, AC-5 | `template/.claude/agents/magos.md`, `template/.claude/skills/tdd/SKILL.md`, `template/.claude/skills/tdd/property-tests.md`, `template/.claude/skills/tdd/common-mistakes.md`, `.claude/agents/magos.md`, `.claude/skills/tdd/SKILL.md`, `.claude/skills/tdd/property-tests.md`, `.claude/skills/tdd/common-mistakes.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-repeat-mistakes.md` | 200 | none: text, no logic |

Cost: no running cost. Building it uses one `techmarine` call and two reviews. Agent tokens: unknown.
