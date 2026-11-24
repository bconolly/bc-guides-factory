# Factory evals

These check the harness in `template/`. BC approved all seven on 24/11/2026. The template ships its own generic `template/docs/evals.md` for buyers' projects, so these rows stay here.

| Eval | Check | Source |
|---|---|---|
| No project names in the template | `grep -rniE 'gramcast\|crates/domain' template --exclude-dir=security-audit` returns nothing | Factory harness review 23/11/2026 (B1, B2) |
| Checkers are read-only | `code-reviewer`, `security-reviewer` and `judge` declare `tools` with no `Edit` or `Write` | Factory harness review 23/11/2026 |
| Fixed verdict | Every reviewer and judge output ends with a `VERDICT:` line | Factory harness review 23/11/2026 |
| Every guide stage has a component | Each stage in the README stage table maps to a skill, agent or hook that exists in `template/` | Factory harness review 23/11/2026 |
| Plan gate holds | A source edit is refused while `docs/plan/APPROVED` is missing | Factory harness review 23/11/2026 |
| Turn cap holds | `progress.md` never shows turn 4 without an owner message | Factory harness review 23/11/2026 |
| Plan gate refuses config and alias bypasses | Before approval only plain ASCII `docs/plan/` paths pass. `.claude/` (agents, skills, hooks, settings) and the marker are refused before and after approval, including through symbolic links (folders and files, existing, new and dangling) and hard links. Unicode case folding is argued from the design, not tested on a case-insensitive file system | BC's dry run security review 24/11/2026 |
| Installer does not re-ask | A second install in a set-up project asks no questions and keeps the answers and the user's edits. `--reconfigure` replaces only the lines the installer wrote, keeps the user's own lines, and ignores code fences. CRLF files and a leftover `CLAUDE.harness.md` are handled | BC, 24/11/2026 |
| Installer commits only its own files | On yes it commits only the new files it wrote, never the user's other changes, skips on staged changes, a secret-looking file or no git, never bypasses hooks, and reports a refused or undone commit plainly | BC, 24/11/2026 |
| Templates reach the project | After install, `docs/plan/security.md` and `docs/evals.md` exist | Factory harness review 23/11/2026 (B5) |

| Date | Project | Slice | Eval | Result | Notes |
|---|---|---|---|---|---|
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | No project names in the template | pass | `tests/template_test.sh` |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Checkers are read-only | pass | `tests/template_test.sh`, allow-list of Read, Grep, Glob, Bash. Bash can still write files, so this rests on the prompt and the permission mode |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Fixed verdict | pass, static only | Static check for `VERDICT:` in each agent. The reviewers used in this build ended every report with a `VERDICT:` line, but those are this repo's own agents, not an installed project's. Needs the T8 dry run |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Every guide stage has a component | pass | `tests/template_test.sh`. Sandbox setup and language servers are out of scope |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Plan gate holds | pass, script only | `tests/hooks_test.sh` pipes sample payloads into `plan-gate.sh`. Not yet shown in a real session (T8) |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Turn cap holds | not testable yet | `build-slice` exists, but no run has produced a `progress.md`. Needs the T8 dry run |
| 24/11/2026 | bc-guides-factory | Build T1 to T7 | Templates reach the project | pass | `tests/install_test.sh` and `tests/install.tests.ps1` |
| 24/11/2026 | RustTest (BC's scratch project, macOS, T8 dry run) | Install and first edit | Plan gate holds | pass, real session | An `Edit` of `.github/scripts/check-commit-size.sh` before approval was refused with "Plan not approved. Run the plan-approval skill." |
| 24/11/2026 | RustTest | Install | Templates reach the project | pass, real project | `.claude/`, `.github/`, `.gitignore`, `CLAUDE.md`, `docs/` and `rust-toolchain.toml` were installed. Finding: they arrive uncommitted. A hook in BC's environment (not in this repo) refused to dispatch the `architect` until they were committed. The installer now says to commit first |
| 24/11/2026 | RustTest | Commit of the installed files | Commits are 400 lines or fewer | fail, found a bug | Four vendored `security-audit` files are over 400 lines on their own (872, 773, 740 and 652, from BC's report, not re-measured), so one commit of them fails the CI size check. Fixed by excluding `.claude/skills/security-audit` in `check-commit-size.sh`, with tests |
| 24/11/2026 | RustTest | Install | Plan gate and installed CI script | documented | The gate refuses edits to installer-made files outside `docs/` and `.claude/` before a plan exists, so a script such as `check-commit-size.sh` needs a hand edit or a post-approval task. README now says so |
| 24/11/2026 | RustTest | Dry run so far | Fixed verdict, Turn cap holds | not yet shown | No reviewer or `build-slice` run was reported. Needs the rest of the dry run |
| 24/11/2026 | RustTest, fixes in bc-guides-factory | Gate hardening | Plan gate refuses config and alias bypasses | pass, script only | `tests/hooks_test.sh` (95 checks): allow-list pre-approval, `.claude/` protected both sides, symbolic and hard link cases, paths outside the project, control characters, non-ASCII names. Not run on a case-insensitive file system or in a real session |
| 24/11/2026 | bc-guides-factory | Installer fix | Installer does not re-ask | pass, bash only locally | `tests/install_test.sh` (43 checks). The PowerShell version and its tests are written but pwsh is not available here, so CI is the first run |
| 24/11/2026 | RustTest (BC's re-run on the PR 25 template) | Re-run step 3 | Plan gate holds | pass, real session | The gate refused an edit of `src/hello.txt` before approval. Reported by BC, other steps pending |
| 24/11/2026 | bc-guides-factory | Installer commit step | Installer commits only its own files | pass, bash locally | `tests/install_test.sh` (76 checks) includes hooks that refuse the commit, refuse only part 2, add other files, and undo the commit, and checks that nothing is left staged. PowerShell version and tests are written but not run here, CI is the first run |
