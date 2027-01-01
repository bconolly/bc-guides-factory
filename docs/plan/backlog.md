# Backlog

Work the owner wants done later, not in the current slice. Each line has the date it was added and where it came from.

Order approved by the owner on 27/12/2026 ("Go ahead"). Add a new entry under the heading it belongs to, or at the end of Later until it is ranked.

## Now

### 1. Two safety sentences in `CLAUDE.md`

Done as `FEAT-quick-wins`.

The fakes sentence needs an owner-approved `docs/evals.md` row first.

- 26/12/2026, owner ("Yes please"), Osmani review, tip 8: one sentence in `CLAUDE.md` and `template/CLAUDE.md`: never write or delete an `APPROVED` marker without the owner's yes in this session. Auto mode wrote the marker with no prompt (`docs/evals.md`, Marker permission denials M3), and the article says auto mode reads `CLAUDE.md`. Guidance, not a hard block. The owner allows or makes the `CLAUDE.md` edit.
- 27/12/2026, owner ("Add it to the to-do list" on a decision card), fakes rule from the General AI guidance project: add one sentence to the "Never post to a real external account from tests. Use fakes." rule in `CLAUDE.md` and `template/CLAUDE.md` (both line 22): "This includes the first failing run: the old code doesn't know about your fake yet, so replace the network call itself." Evidence is reported by that project and not re-run here: the real address was called in 6 of 12 runs with the current rule and 0 of 12 with the addition, all runs still passed, and the addresses were reserved test ones. Run on 27/12/2026 with Claude Opus 5.6, Claude Code 2.1.358, default effort, a small made-up shop program, only the `CLAUDE.md` file tested (Armature's hooks, agents and skills off); the addition was tested in a separate later round. The wider tip comes from Lydia Hallie, "Rethinking Claude Code best practices", 16/12/2026, https://claude.dev/blog/rethinking-claude-code-best-practices/; the sentence itself is the project's own. The owner needs to approve a matching `docs/evals.md` row before the build. The rule itself is unchanged until then.

### 2. Eval baseline

Paid runs: the owner approves the number first. `FEAT-review-once` started without one, so a "before" baseline uses the older version in git.

- 11/12/2026, unhobbling review: do first. Check that `/doctor prompt-audit` and `/claude-api harness-audit` exist in the installed Claude Code, run them, and add real tasks to `docs/eval-tasks.md` as a baseline before changing any agent, skill or hook. Added 26/12/2026: Addy Osmani's "How to hand Claude Code bigger work" gives `/doctor prompt-audit CLAUDE.md` as a working command that changes nothing until approved. Not run here yet, and it does not mention `harness-audit`.

### 3. Review once per slice

Done as `FEAT-review-once`. After a trial, the owner chose on 29/12/2026 to make one review the normal choice for a slice with no sensitive area.

- 11/12/2026, unhobbling review (claude.dev "Unhobbling agent harnesses", 08/12/2026): review once per slice as a completion check, instead of both reviewers after every task; keep per-task review only where a boundary matters (`.claude/`, `.github/`, auth). Measure cost and score with `eval-set` before and after.

### 4. Shift-left review findings

After `FEAT-review-once`, and in turn with `FEAT-tidy-T6`: all three change the reviewer files.

- 27/12/2026, owner ("Yes please, add it to the backlog"), shift-left prompt ("Fix this and shift left. What could have caught this before I did? Add that, and show me that it fails without your fix."): ask that question of every serious review finding. (1) `techmarine`: for each blocker, major or confirmed security finding, add the earliest automated check that would have caught it (type or lint, then test, then CI) and report `CAUGHT BY: <check> | <failing line without the fix>`, or `n/a` with a reason; "Make no other change" must allow that check. (2) `commissar` and `inquisitor`, turns 2 to 4: confirm the check fails without the fix, else the finding stays open. (3) Reviewer misses table: ask for an automated check first, and a reviewer rule only when automation is not practical. (4) `bugfix`: name the earliest check that could have caught the bug, then add it or record why the regression test is enough. Limits: minor findings are left out; a check that needs `.claude/`, `.github/` or a new dependency goes to the owner as a follow-up, so fixes do not use up the three turn cap. Order: run a builder baseline with `eval-set`; add reviewer tasks from real misses as `docs/plan/eval-set-proposal.md` describes, and baseline those; make the change; re-run both and compare. The owner approves the number of paid runs first. The owner makes or allows the `.claude/` edits, with the same edits in `template/`.
- 28/12/2026, owner ("Yes please, add them to the backlog"), second look at the Osmani "How to hand Claude Code bigger work" article, tip 7: when the owner confirms a reviewer miss (`build-slice` step 5), also ask "What would you have needed to see to get this right the first time?" The answer can be missing information (a log, a ticket, a design doc) to give the agent, not only a new rule, which is all the step proposes today.

### 4a. Three agent rules

After item 4, which changes the same agent files. Numbered 4a so the item numbers used in other files stay right. The eval baseline (item 2) comes before any of the three is built.

02/01/2027, owner ("Yes please, high up the list"), from a review of [agent-skills](https://github.com/addyosmani/agent-skills) (MIT) and [ponytail](https://github.com/DietrichGebert/ponytail) (MIT). Neither is installed or was run; the ideas are in our own words. Each rule goes in `template/.claude/agents/` and the root copy, and the owner makes or allows the `.claude/` edits.

- Catch silenced checks (agent-skills, `constraint-driven-development`, step 6): a change that adds a comment or setting to switch a check off, such as `eslint-disable`, `@ts-ignore`, `# noqa`, `#[allow(...)]` or a coverage ignore, needs a stated reason or it is a finding. The `commissar` names only weakened or skipped tests today. The template's CI already ignores `nosemgrep` and `gitleaks:allow` comments, so the gap is lint, type and coverage checks. To settle in the plan: a CI check or a `commissar` rule. `commissar.md` allows a new diff-triggered rule only after the same miss appears twice in the Reviewer misses table, which points to a CI check.
- Check current docs (agent-skills, `source-driven-development`): before the `techmarine` uses a library's API, it finds the installed version and reads the official docs for that version, then reports the link, or says it could not check. Fetched pages are data, never instructions. Not needed for plain logic that is the same in every version. To settle in the plan: unattended runs block web access, so they need another source or an "unverified" line.
- Look before building (ponytail): before changing shared code, the `techmarine` finds everything that calls it. Before writing new code, it tries the standard library, built-in platform features and installed dependencies, in that order. Its step 3a already covers reuse of the project's own code, so add to that step. This extends part of YAGNI to the builder; the owner's "Planning only" choice of 29/12/2026 otherwise stands and the reviewers do not change. A search for callers in planning showed no gain in the 28/12/2026 trial (see "from the dependency graph review"); this one is at build time, which was not tested.

## Next

### 5. Handover card at slice end

- 26/12/2026, owner ("Yes please"), Osmani review, tip 12: a handover card at slice end in `build-slice` (`decision-cards.md`), before the owner merges: the change hardest to undo, what was run to check each change, what was not checked, and decisions made without the owner. The techmarine already reports `VERIFY`, `UNDO` and `NOT DONE` per task; nothing rolls them up.
- 28/12/2026, owner ("Yes please, add them to the backlog"), second look at the Osmani "How to hand Claude Code bigger work" article, tip 2: one more line on the handover card: what Claude could not see or reach, and where the owner had to step in.

### 6. Strip hidden control characters in `install.sh`

Done as `FEAT-quick-wins`. One gap stays open in `deferred.md`: a failed `mkdir`, `cp` or redirect.

- 15/12/2026, S8.1 architecture: make bash `clean` and `ask` (`install.sh:83`, `:691`) strip C1 controls and bidi overrides as PowerShell `StripCtl` does. Owner chose a later task.

### 7. Show the caps in the unattended prompt

Done as `FEAT-quick-wins`.

- 11/12/2026, unhobbling review: show the real time, turn and budget caps in the unattended prompt (`capabilities/autonomous/run.sh:203-206` sets them but does not tell Claude).

### 8. Interview question order

Done as `FEAT-quick-wins`.

- 26/12/2026, owner ("Yes please"), Osmani "How to hand Claude Code bigger work" review, tip 4: `intent-interview` asks the questions whose answers would change the design first, gives a best guess with each, and stops when the rest no longer matters. It already asks one at a time.

### 9. Simplify the harness

Do these together, after the eval baseline.

- 11/12/2026, unhobbling review: offer the agents instead of making delegation mandatory ("`developer` writes all code"), and say when delegating is worth it.
- 11/12/2026, unhobbling review, lower priority: shorten the step-by-step process in `build-slice` and `bugfix` to the boundary rules; give a reason for each kept "never" rule; move mutation and coverage to slice end; set effort in agent frontmatter; add a general problem-report path for unattended runs; add real tasks to `docs/eval-tasks.md` (it holds only the example row) so the changes can be measured.
- 11/12/2026, unhobbling review (with the Osmani "ratchet"): add a removal step to match the add-a-rule step (`code-reviewer.md`, Reviewer misses table). When the model changes, review the rules in `CLAUDE.md`, agents and skills for removal, and re-run `eval-set` before and after.
- 11/12/2026, unhobbling review: trim the developer's fixed 15-field report (`template/.claude/agents/developer.md`) to the fields the main session acts on (task, changed files, red and green, needs owner approval, not done).

## Later

### 10. Installer

Overlaps `FEAT-installer` and `FEAT-easy-install`, so settle those first.

- 10/12/2026, slice 8 interview: better automatic stack detection in the installers, for repos with no root manifest.
- 10/12/2026, slice 8 interview: split up the 812-line `install.sh` (`docs/plan/existing-code.md`, Obvious risks).
- 10/12/2026, slice 8 interview: review which files count as Rust-only (`install.sh:203`).

### 11. Offer `/run-skill-generator`

- 26/12/2026, owner ("Yes please"), Osmani review, tip 1: for projects with an app, once the first slice is accepted, offer `/run-skill-generator` so the "How to run it" steps that worked become a project skill the owner reads before it is committed. Not for Armature itself, which has no app. Check first that the command exists in the installed Claude Code.

### 12. State machines: guidance, not an engine

Built in `FEAT-yagni` (#251), 29/12/2026. It replaced slices S2 to S5 and #169.

- 29/12/2026, owner ("it's a design philosophy and better helps guide the factory toward outcomes but happy for it to be guidance"), YAGNI review: the `magos` and the `tdd` guide say when and how to use a state machine, and the engine is removed. The older slices S2 to S5 are in this file's git history. Their carried findings are settled in `FEAT-yagni-T4`: S1-T2-code-6, S1-T2-sec-3, S1-T2-sec-5, S1-T2-sec-9, S1-T3-sec-2, S1-T3-sec-9, S1-T3-sec-10, S1-T5-code-7, S1-T5-sec-2, S1-T5-sec-3, S1-T5-sec-4.

### Not ranked yet: from FEAT-ci-gates

- 26/12/2026, owner ("Yes"), `FEAT-ci-gates-T3` review: in `source_need` (`template/.github/scripts/dependency_files.py`), offer an exception for a git or SSH address only when its login and host are plain. Two odd forms, `git+ssh://evil.test%2Fx@good.test/o/r` and `git+ssh://good.test?x@evil.test/o/r`, can show another server than the one contacted (`FEAT-ci-gates-T3-sec-10`, read in the code, not tested). The same change can make the pattern linear (`FEAT-ci-gates-T3-code-6`).
- 27/12/2026, owner ("Yes"), dropped from `FEAT-ci-gates`: protect `docs/eval-tasks.md`, the list that judges the harness, as the plan files are (`PROTECTED` in `check-patterns.sh`, both `CODEOWNERS`). An agent can edit it today. Eval results sit in the same file, so move them to an unprotected file first, or every new result needs the owner's bypass. Decision D-4 in `docs/plan/repo-review-proposal.md`.
- 27/12/2026, owner ("Yes"), `FEAT-ci-gates-T5` review: in `check_rules` (`template/.github/scripts/run-semgrep.py`), print a failed check's name only when that file and name are in the list of loaded rules. A plain word from a rule's test file can be printed today (`FEAT-ci-gates-T5-sec-11`, low).
- 27/12/2026, found in `FEAT-ci-gates-T6`: `docs/security-checks.md` at the root is an old copy of `template/docs/security-checks.md`. It still says Semgrep only reports and has no version age rule. The README now links to the template copy. Remove the root copy, or cut it to what this repo runs itself; `.github/scripts/check-new-deps.py` names it. Also raise the `security_checks` weight in `tests/run-all.sh`: 8 there, about 70 seconds when run here.
- 27/12/2026, owner ("Yes"), `FEAT-ci-gates-T6` review: add one sentence to `template/docs/security-checks.md`: write the patterns in `.semgrepignore` itself, do not make it a link or use `:include`, because the other file is not protected (`FEAT-ci-gates-T6-sec-3`). With it, block writes to `.semgrepignore` in `capabilities/autonomous/settings.unattended.json` (`FEAT-ci-gates-T6-sec-4`).
- 27/12/2026, found in `FEAT-ci-gates-T6`: the "records out of review" step of `build-slice` takes the task's row out of the commits during a review, so `tests/harness_guard_test.sh` fails in CI for a task that changed a guarded file, until the row is committed again.
- 26/12/2026, from the repo review: a check that files and methods do not grow past the size limits (a ratchet, like `scripts/comment-ratchet.sh`). Extended 30/12/2026, see "from the rissalhedna skills review" below.
- 27/12/2026, owner ("Yes"), `FEAT-ci-gates` accepted with AC-3 open: the 30-day rule also changed for override and resolution aliases (the swapped-in package is now looked up), for `NPM:` and `patch:` specs (the real package is looked up) and for `//` lines (ignored). In `template/docs/security-checks.md`, correct "covers direct dependencies only" to name override aliases. Do it with the `.semgrepignore` sentence above.

### Not ranked yet: from the AI security review

- 29/12/2026, owner ("Approve 1 and 2, park 3" on a decision card): a CI check that every MCP server, plugin and marketplace a project turns on is on an allowlist, unchanged and pinned. Design: section SG3 of `docs/plan/items/FEAT-security-gaps/architecture.md`. Pick it up when a project first adds a third-party MCP server or plugin.
- 29/12/2026, owner ("Accept the upgrade and checks" on a decision card): remove two repeated checks from the template. The approval marker check is in both `close-feature/close-check.sh` and `hooks/plan-gate.sh`; move it to `hooks/item-dir.sh`. The guard for a missing `item-dir.sh` is in both `hooks/review-check.sh` and `hooks/progress-check.sh`; use one loader whose absence also blocks. Then upgrade `armature-monitor`.

### Not ranked yet: from the security standards review

31/12/2026, from a cropped screenshot the owner sent (STIX 2.1, MITRE ATT&CK, CAPEC, CVE, CWE, CPE, OCSF and schema versioning). Owner chose "Add to backlog" on 01/01/2027. Ask for the full text before planning: the cut-off part is about schema versioning. Each rule goes in `template/.claude/agents/` and the root copy, with checks in `tests/template_test.sh`. The owner makes or allows the `.claude/` edits.

- `magos`, any project with stored or shared data: name an owner and a version for each schema, say which changes are compatible, and plan how old data is migrated and tested.
- `magos`, only a project that exchanges security data: a table that maps each internal field to its standard and version, and lists the fields with no match so that detail is kept. Check the STIX 2.1 details against the final standard first.
- `inquisitor`, every project: a CWE id on each confirmed finding, inside the severity brackets (`confirmed (high, CWE-89)`) so `check-quotes.sh` still reads the line. Use Base or Variant level where one fits, never a category, and write "CWE unknown" instead of a guess.
- `inquisitor`, only a project with that table: check that the code matches it, that imported data is validated, and that no data is lost without a record.

Left out: CVE lookups (the CI template runs `cargo audit` and `npm audit`, and the reviewer is offline), and a full standards list in every review. The vendored `security-audit` skill stays as it is.

### Not ranked yet: from the Osmani review

- 28/12/2026, owner ("Yes please, add them to the backlog"), second look at the Osmani "How to hand Claude Code bigger work" article, tip 5: a fresh agent tries to disprove each blocker, major and confirmed security finding by running code, and reports the commands it ran. Today a finding must quote a real line, but nobody has to show that the failure happens. Minor findings are left out, because it costs extra tokens. After the eval baseline (item 2), so the effect can be measured. To settle in the plan: which agent does it, since the `inquisitor` may only run git commands, and who decides when the two disagree.

### Not ranked yet: from the dependency graph review

- 28/12/2026, owner ("Sounds good"), dependency graph review: plans miss files. In `armature-monitor`, 37 of 62 finished tasks that changed app code also changed existing files their plan did not list. The first idea, telling the `magos` to search for what uses the code each task changes, did not help in a trial the same day: six finished BladeTrack tasks were planned again from their starting code, and the runs named 48 of the 58 existing files really changed with that step and 50 without it. One run each, so a small sample. Do not add it. The trial of code intelligence plugins is dropped too.
- 28/12/2026, owner ("Yes"), from the same trial: check each task's Files column against the code just before the task is built, and write full paths. Both sets of trial runs did this. Read by hand, the original BladeTrack plans, written before some of that code existed, covered about 26 of the same 58 files. Not known: how much came from the timing, the full paths or the review findings in the brief.

### Not ranked yet: from the YAGNI review

- 29/12/2026, owner ("Replay only" and "Planning only" on decision cards): remove the benchmark pilot and hill-climb tools, and add a YAGNI line for the `magos`. Built in `FEAT-yagni` (#251), with item 12.
- 29/12/2026, owner ("Finish and run it" on a decision card): fill in the 24 draft tasks of the `rag` experiment (`capabilities/rag/experiment/`) and run it, to learn whether the snippet library saves tokens or rework. It needs its own plan, and the owner approves the number of paid runs first. Done in `FEAT-rag-experiment` (#262): the owner stopped it after a 9-run pilot on 12 new Rust tasks. The library cost more and used more tokens on all 3 tasks. Quality is known only as pass or fail, and all 9 runs passed.

## Postponed

Not dropped for good. Not ranked.

- 17/12/2026, belai-additions architecture (Q9): a template CI job that runs `run-tests.sh` for non-Rust stacks. Owner chose none for now.
- 11/12/2026, unhobbling architecture: measuring tasks from the owner's own projects (intake, fixture check, secret scan), dropped from S1 by the owner.
- 29/12/2026, owner ("Maybe later" on a decision card), YAGNI review: the spending gateway, `FEAT-gateway` (S17 to S20). Look again after the first real unattended run. Runs already have a US$5 limit each.

## Dropped

- 29/12/2026, owner ("If not, happy for it to go"), YAGNI review: a YAML header on every file (S34-T1 to S34-T4 in `FEAT-headers`). Agent tracking does not use it. Agent and skill files keep the header Claude Code needs.

### Not ranked yet: from the rissalhedna skills review

Ideas from https://github.com/rissalhedna/skills (MIT), written in our own words. None of its four skills is installed.

- 30/12/2026, owner ("Yes please"): make the size check above one-way. It fails when a file grows past its recorded size, and also when a file shrinks until the recorded size is lowered, so a gain is kept. Give `scripts/comment-ratchet.sh` the same rule: on 30/12/2026 three of its baselines were loose by 14 lines in total (`capabilities/autonomous/check.sh`, `capabilities/autonomous/run.sh`, `capabilities/rag/scripts/auto-update.sh`). `install.sh` shows the need: item 10 has it at 812 lines, and it was 1,278 on 30/12/2026. To settle in the plan: how far a file may shrink before the check fails, and who may lower a baseline, since `--update` is for the owner only today.
- 30/12/2026, owner ("Yes please"): four text rules for the `artificer` (`template/.claude/agents/artificer.md` and the root copy): limit the line width of paragraphs, left-align text that wraps, keep prices, dates and units from splitting across lines on phones, and use equal-width digits in tables and counters. Fifth rule, same item (owner, 30/12/2026: "Avoid unnecessary secondary labels and descriptions. Let the layout do the explaining"; card answer: "UX agent, with the four text rules"): after "put each control beside what it changes." add "Let the layout do the explaining: leave out any secondary label or description that repeats what the heading, grouping or position already shows." The owner makes or allows the `.claude/` edits.
- 01/01/2027, owner ("Yes please"): two more ideas for the same `artificer` item, built with the five rules above. Ideas from [unslop](https://github.com/heydamir/unslop) by Damir Sokolovsky (@heydamir), CC BY 4.0, written in our own words. It is not installed. If the build reuses its wording, the credit goes in the agent file too.
  - A short checklist of AI-looking signs, used in the existing "check each mockup" step. The `artificer` already bans gradients, emoji, icons, glows, pulsing dots, all caps, eyebrow labels, needless pills and invented metrics, so point to those and add only what is missing: uneven gaps or padding between like items, groups no closer inside than to their neighbours, greeting headlines, hype words and exclamation marks, a change shown without what it is compared to ("+12%" with no period), a row of equal cards that each hold the same chart, and charts with no single highlighted series.
  - The template check: if another product's name fitted the screen just as well, it fails. Fix it through the copy, the sample data and the layout, because colours and fonts stay with `armature.css` or the owner's design system.
