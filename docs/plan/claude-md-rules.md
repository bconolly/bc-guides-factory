# Rule ledger for template/CLAUDE.md (S14-T2)

Every line of the current `template/CLAUDE.md` (33 lines, at base 36b5b36) has one verdict. The owner reviews this before S14-T3 rewrites the file. Read-only record: no `CLAUDE.md` is changed by this task.

- kept: Claude cannot see it from the code, and nothing enforces it today. The reason is the thing it cannot see.
- moved: a deny rule, hook or CI job enforces it today. The enforcer, its file and its test are named. "planned" marks an enforcer this plan has not built yet.
- removed: Claude Code already shows it. Owner rule (intent.md): "The guiding rule is the thinnest possible layer: use what Claude Code does natively and do not rebuild it in Armature." Spike fact 6 (`docs/spikes/s10-native-features.md`): "skill descriptions are loaded into context so Claude knows what's available" and "Claude uses each subagent's description to decide when to delegate tasks". Neither page says CLAUDE.md must list them.

No enforcer is named that does not exist today. No row is planned: the S11-T1 deny list is not needed by any line. Paths are relative to the repo root; `T` is `tests/`.

## Ledger

| Line | Text (shortened) | Verdict | Reason or enforcer (file, test) |
|---|---|---|---|
| 1 | `# Harness rules` | kept | Title of the file Claude loads every session. |
| 2, 4, 18, 24 | blank | kept | Spacing only. No rule. |
| 3 | Built with the workflow; the plan is the source of truth for scope | kept | Which document defines scope is not visible from the code. |
| 5 | `## Always` | kept | Section heading for the kept rules. |
| 6 | Quality and security ahead of prose. Be efficient. | kept | Owner priority. No code shows it. |
| 7 | Interview first, approved plan, then code | moved | `.claude/hooks/plan-gate.sh`; `T/hooks_test.sh` "denies source path without marker". Interview-first has no enforcer. |
| 8 | Red/green TDD | kept | A working habit. Only the code-reviewer agent checks it, which is not a mechanical enforcer. |
| 9 | Property tests for pure logic ... `proptest`, `fast-check` | kept | Tooling choice not visible in the code. `T/template_test.sh:306` asserts this line. |
| 10 | Commits of 400 lines or fewer. Methods under 100 lines. | moved | `.github/scripts/check-commit-size.sh`; `T/ci_test.sh` "fails a commit of 401 lines". Method length has no enforcer. |
| 11 | Linter on every edit, tests per task, all tests at slice end | kept | Which command runs when is not in the code. `format.sh` only formats. |
| 12 | Default Rust stack: fmt, clippy, nextest commands | kept | The commands the owner's stack uses. The Project section overrides them. |
| 13 | Logic in the domain crate, API layer validates and maps | kept | Architecture intent. The code does not state the rule. |
| 14 | Platform, storage, scheduler behind traits | kept | Architecture intent. Not enforced by a tool. |
| 15 | DRY: one source of truth, search before writing a helper | kept | `check-duplicates.py` exists but `ci.yml` does not run it. It counts only exact repeated blocks, not the rule. |
| 16 | Show proof at each step | kept | Says what the report must contain. Installer merge tests use this line as a fixture (`install_test.sh:734`). |
| 17 | Comment why, not what. No build history in comments | kept | Style rule. `scripts/comment-ratchet.sh` runs only in this repo; it is not shipped in `template/`. |
| 19 | `## Never (...)` | kept | Section heading for the Never rules. |
| 20 | Never commit secrets or tokens | moved | Read denies in settings.json, `T/template_test.sh:79` "denies .dev.vars and .env reads"; gitleaks in `ci.yml`, `T/security_checks_test.sh:78`. |
| 21 | Never log tokens, API keys or presigned URLs | kept | No hook or scan sees log statements. Installer tests anchor on this line (`install_test.sh:395`). |
| 22 | Never post to a real external account from tests | kept | Fakes versus live calls is not visible in the code. The sandbox host list limits hosts only. |
| 23 | Never add a dependency without checking it | moved | `check-new-deps.py` in `ci.yml`; `T/security_checks_test.sh` "new deps: flags a package that is too new". |
| 25 | `## Agents (see .claude/agents)` | removed | Claude Code finds agents by scanning `.claude/agents/` (spike fact 6). |
| 26 | Models are set in each agent's frontmatter | removed | The frontmatter `model:` field is the setting and is shown. `T/template_test.sh:68-74` check each model. |
| 27 | `developer` writes all code, test first | removed | Shown by `developer.md` description: "Builds exactly one task ... test first ... Use for all code changes." |
| 28 | `code-reviewer`, different model, capped at three turns | removed | `code-reviewer.md` description says it runs on a different model. The turn cap is on line 33. |
| 29 | `security-reviewer` with security-audit skill, guidance mode | removed | `security-reviewer.md` description names the skill and guidance mode. |
| 30 | `reader`, cheaper, read-only; never for code or security review | removed | `reader.md` description says the same. `T/template_test.sh:73` asserts CLAUDE.md lists it and must be retargeted. |
| 31 | `judge` (optional) scores a finished slice | removed | `judge.md` description: "Optional. Scores a finished slice against its acceptance criteria". |
| 32 | Skills outside the build loop: new-factory, eval-set, simplify | removed | Skill descriptions load natively (spike fact 6). `T/template_test.sh:742` asserts it and must be retargeted. |
| 33 | Failed check goes to the developer; after three turns ask the owner | moved | `.claude/hooks/progress-check.sh`; `T/hooks_test.sh` "progress-check blocks turn 4 without an owner quote". |

## Tests that read CLAUDE.md, and the rows they depend on

| Test | Needs row | Effect on S14-T3 |
|---|---|---|
| `template_test.sh:73` "CLAUDE.md lists the reader" | 30 | Row 30 is removed, so retarget to `reader.md` (same check count). |
| `template_test.sh:306` property tests beside example tests | 9 | Row 9 is kept. Keep `property tests`, `proptest`, `fast-check`, `in the tdd skill`, `Skip with a stated reason`, or retarget. |
| `template_test.sh:742` new-factory and eval-set listed | 32 | Row 32 is removed, so retarget to the two SKILL.md files. The build-slice half stays. |
| `template_test.sh:507, 508, 618` size budget | all | `CLAUDE_MD_LIMIT=3100` and a second hard-coded 3100 at line 618. Lower both together. |
| `install_test.sh` and `install.tests.ps1` | 10, 16, 21, 23, 9 | Merge tests sed or regex on these exact lines: `Commits of 400 lines`, `Show proof at each step`, `Never log tokens`, `Never add a dependency`, `Write property tests for pure logic`. Keep them or retarget. |
| `harness_guard_test.sh:9` | file | Any change needs a reasoned `docs/harness-changes.md` row. |

## What the upgrade does with the other CLAUDE.md files (read-only context)

- Repo-root `CLAUDE.md` (42 lines here, with this project's Project section) is the owner's file. `settings.json` denies Claude `Edit(/CLAUDE.md)` (`T/template_test.sh:184`). The upgrade merges the template into it line by line and never removes an owner line (`install.sh:21-24`, `:350-356`). A line the slim template drops therefore stays there until the owner deletes it by hand. S14-T4 documents that.
- `.claude/harness-base/CLAUDE.md` is the installer's record of the template `CLAUDE.md` it last installed. It is the base of the three-way merge: a line in the base but not in the new template is "dropped by the template". Claude may not edit it (`T/template_test.sh:86`). Today it differs from the template by the DRY line (line 15).
- `.claude/harness-base/manifest.sha256` holds a sha256 per installed template file. The upgrade uses it to tell an unchanged file (replace) from an owner-edited one (keep, report). Both files are rewritten to the new template after a successful upgrade (`T/install_test.sh:567`).
- Whether the upgrade prints a note for a dropped line is spike S14-T1's question. This ledger assumes nothing about it.
