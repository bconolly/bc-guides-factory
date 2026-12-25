# Proposal: adopt ideas from seven public repos

Status: draft, 25/12/2026. Waiting for the owner's answers to D-1 to D-6. Nothing here is approved and no code may be written from it. It changes no approved file.

## Intent

Make Armature's checks harder to pass by accident, and make the proof behind "done" easier for the owner to judge.

- Affected: the owner first, then every project that installs Armature.
- Out of scope: risk levels (parked by the owner, 23/12/2026), more review agents, agents that write their own rules, automatic merging, and any new paid service.

## Sources

Read only. Nothing was run, and no code is copied: the ideas are written fresh.

| Repo | Commit | What we take |
|---|---|---|
| stablyai/orca | `365fc4ab` | version age, test anti-patterns, agent-exit note |
| OpenHands/OpenHands | `b2060e8` | version age including transitive packages, evidence rules |
| onlook-dev/onlook | `8240281` | version age, UX variations, glossary, worktree note |
| aaif-goose/goose | `250d77d` | "remove when" on exceptions, repeat-call stop, failure notes |
| dyad-sh/dyad | `f205727` | flaky test proof, unused infrastructure check |
| semgrep/semgrep | `1ddf676` | baseline scans, exit codes, local rules |
| The-PR-Agent/pr-agent | `7d2f080` | failure scenarios, "needs a human check", sibling check |

## Problem (read from this repo)

1. `check-new-deps.py` checks when a package was first published, and only for newly added direct names. A version published an hour ago passes, and so does any transitive package.
2. The allowlist holds names only: no version, reason or expiry.
3. Semgrep runs with `--error` and `continue-on-error: true`. It exits 1 for findings and 2 or more for errors, and both are ignored, so a scan that never ran does not fail CI.
4. `docs/eval-tasks.md` is not a protected path, so an agent can weaken the list that judges it.
5. `tdd` and `commissar` name no test anti-patterns. "Flaky" means "repeated runs", with no number.
6. `justicar` cannot say "a person must check this", and has no rule on which evidence suits which behaviour.
7. `bugfix` does not ask for the same bug in similar code.
8. Installed projects get no pull request template.
9. `ux` shows one mockup per screen, so the owner has nothing to compare it with.
10. Unattended runs have turn, time and budget caps, but no stop for the same call repeated over and over.

## Design

Three items, each on its own branch, using the layout from S50. Task ids start with the item id and criteria are numbered inside the item.

### Item 1: `FEAT-ci-gates`

- AC-1: A pull request that adds or changes a locked version in `Cargo.lock` or `package-lock.json` fails when that version is less than 7 days old. This includes transitive packages. A registry error fails the check.
- AC-2: The existing 30-day rule for new package names still holds.
- AC-3: An exception names the package, exact version, reason, expiry date and "remove when" condition. An expired, incomplete or malformed exception fails. Existing name-only lines still work, for the 30-day rule only.
- AC-4: On a pull request, a new high-severity Semgrep finding fails CI. A finding already on the base commit does not.
- AC-5: A Semgrep run that errors fails CI, with a message different from the one for findings.
- AC-6: Semgrep rules in `.github/semgrep/` run with the registry rules. Each needs a test, and a failing rule test fails CI. With no local rules the step still works.
- AC-7: `docs/eval-tasks.md` has the same code owner and protected-path treatment as the plan files, here and in the template.

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| T1 | Semgrep trial **[owner reads the result]** | AC-4, AC-5 | `docs/spikes/semgrep-gate.md`. On a real CI run, record exit codes, run time and noise for `p/default` with a baseline commit | 40 | n/a: research note |
| T2 | Version age | AC-1, AC-2 | `template/.github/scripts/check-new-deps.py`, `tests/security_checks_test.sh` | 250 | for generated lock file pairs, exactly the added or changed versions are checked |
| T3 | Exceptions with an expiry | AC-3 | the same script, the allowlist header, `template/docs/security-checks.md`, tests | 180 | for generated lines, only a complete and unexpired one lets a version through |
| T4 | Semgrep gate **[owner approves the workflow]** | AC-4, AC-5, AC-6 | new `template/.github/scripts/run-semgrep.sh`, the CI step, `template/docs/security-checks.md`, tests | 220 | every exit code other than 0 and 1 is reported as an error |
| T5 | Protect the eval list **[owner]** | AC-7 | both `CODEOWNERS` files, `check-patterns.sh`, its test | 40 | n/a: static list |

T4 stays report only if T1 shows too much noise. S32-T2 (AC-104) later moves this step to `security.yml`. Keeping the logic in a script makes that a one-line move.

### Item 2: `FEAT-loop-stop`

- AC-1: In an unattended run, the sixth identical tool call in a row (same tool, same input) is refused with a message saying why. A different call resets the count.
- AC-2: The count is kept outside the project, so the agent cannot reset it. If the count cannot be read or written, the call is refused.
- AC-3: Attended sessions do not change.

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| T1 | Repeat-call stop | AC-1 to AC-3 | `capabilities/autonomous/{settings.unattended.json,run.sh,README.md}`, a new hook script, `tests/autonomous_test.sh` | 200 | for generated call sequences, a call is refused exactly when it is the sixth or later identical one in a row |

Architecture must first confirm that the hook can write its count inside the run's sandbox while the agent cannot.

### Item 3: `FEAT-proof`

- AC-1: `tdd` names the test anti-patterns, and `commissar` checks for them: testing a mock instead of the code, repeating the implementation, asserting only that nothing threw, and a guard with no test that fails when the guard is removed.
- AC-2: A test counts as flaky only after 10 runs on the same code with retries off, in one command, with at least one pass and one fail. A fix needs 10 passes in 10 runs.
- AC-3: `justicar` can mark a criterion `needs a human check`, with what to look at. The verdict is then not PASS until the owner answers.
- AC-4: `justicar` and `bugfix` say which evidence suits which behaviour: before and after on the same setup for a fix, video or a frame sequence for timing, a screenshot for layout. A mockup is never proof.
- AC-5: `bugfix` searches for the same bug in similar code, and lists each place as fixed, not affected or needing its own row.
- AC-6: `commissar` flags infrastructure that nothing uses, such as a table that is never read or written, unless a later task in the plan uses it.
- AC-7: Installed projects get a pull request template: Problem, Before and after, Proof, Risk. Risk holds up to three failure scenarios: what breaks, what triggers it, what would detect it and whether this change tests it. An existing template is never replaced.
- AC-8: For a new screen, `ux` offers the first mockup beside two variations that each change one thing. Design questions put a recommended answer first. Intent questions stay neutral.
- AC-9: `architecture.md` has a short glossary of the project's own terms.
- AC-10: A failed eval or benchmark row quotes the failed assertion and names the kind of failure: misread task, right approach with a bug, ran out of time, went off track, or the check expected something the task did not say.
- AC-11: `build-slice` says that silence is not proof an agent has finished. `parallel-items.md` says each worktree needs its own dependency install.
- AC-12: When the same kind of review miss is seen twice and a pattern can catch it, the rule proposed to the owner is a Semgrep rule.

| Task | Name | AC | Files | Lines (estimate) | Properties |
|---|---|---|---|---|---|
| T1 | Baseline eval run **[owner approves the cost]** | none: enables the rest | `docs/eval-tasks.md` (Runs table) | 10 | n/a |
| T2 | Test quality | AC-1, AC-2, AC-6 | `template/.claude/skills/tdd/`, `agents/{techmarine,commissar}.md` | 80 | n/a: instructions |
| T3 | Evidence | AC-3, AC-4, AC-5 | `agents/justicar.md`, `skills/{bugfix,build-slice}/SKILL.md`, `capabilities/autonomous/unattended.md` | 100 | n/a: instructions |
| T4 | Pull request template | AC-7 | new `template/.github/pull_request_template.md`, `install.sh` if needed, install tests | 80 | n/a: one static file |
| T5 | UX variations and glossary | AC-8, AC-9 | `skills/ux/SKILL.md`, `agents/{artificer,magos}.md` | 60 | n/a: instructions |
| T6 | Notes and failure labels | AC-10, AC-11, AC-12 | `skills/{eval-set,build-slice}/SKILL.md`, `docs/evals.md`, `docs/parallel-items.md`, `capabilities/benchmark/` guide | 60 | n/a: instructions |
| T7 | Re-run the evals **[owner approves the cost]** | none: checks T2 to T6 | `docs/eval-tasks.md` (Runs table) | 10 | n/a |

Paths without a root are under `template/.claude/`, or `template/` for `docs/`. Text checks go in `tests/template_test.sh`. They prove the rule is present, not that agents follow it; only T7 and real use can show that. The backlog asks for shorter instructions, so each rule is one or two lines and replaces weaker wording where it can.

## Order

1. S50 finishes first. It changes `CODEOWNERS`, `check-patterns.sh`, `commissar` and `bugfix`, and creates the item layout.
2. `FEAT-ci-gates`, the largest security gain.
3. `FEAT-loop-stop`. It shares no planned file with item 1 and can run beside it.
4. `FEAT-proof`. AC-12 needs the local rules from item 1.

Overlaps: S35-T8 also edits template skills, agents and `parallel-items.md`, and #169 (parked) edits `bugfix` and `build-slice`. Whichever merges second updates to match. Changes under `template/` reach this repo's own `.claude/` only through the owner's upgrade.

## Security

| Threat | Handling |
|---|---|
| Spoofing: a hijacked maintainer publishes a bad version | the 7-day wait gives others time to find it. It does not catch one found later |
| Tampering: an agent adds its own exception, Semgrep rule or eval change | all three sit in protected paths, so the owner must review the change |
| Repudiation: nobody knows why an exception exists | reason, expiry and "remove when" are required |
| Information disclosure | Semgrep keeps `--metrics=off`. The loop count stores a hash, never the call's text. The PR template says no secrets or presigned URLs |
| Denial of service: a registry outage blocks merges | accepted for AC-1, as today. For Semgrep, see D-3 |
| Elevation: the loop hook is used to allow a call | it can only refuse, never approve |

An urgent security fix less than 7 days old needs an exception, so the owner stays in control of that trade.

## Cost and deployment

No paid service and no new package. Semgrep is already pinned in CI. The eval runs use agent tokens: cost unknown until T1. CI time for version lookups and the baseline scan: unknown, measured in item 1. Not deployed.

## Decisions for the owner

| Id | Question | Recommended | Alternative |
|---|---|---|---|
| D-1 | How old must a version be? | 7 days, as OpenHands uses | 2 days, as Onlook uses: fewer exceptions, less protection |
| D-2 | Which Semgrep findings block? | New high-severity ones only, after the trial | All new findings, or stay report only |
| D-3 | What if the Semgrep registry is down? | Fail, because a scan that did not run is not a pass | Warn only: no blocked merges, but the gap in problem 3 stays |
| D-4 | Protect the whole eval list? | Yes. Recording a run then needs the owner's merge | Protect the Tasks table only: more code |
| D-5 | Run the evals before and after `FEAT-proof`? | Yes. There is no recorded run to compare with | Skip: cheaper, but no evidence that the new rules help or harm |
| D-6 | When? | Straight after S50, `FEAT-ci-gates` first | After `FEAT-close` (P2) |

## Not adopted

| Idea | Source | Why |
|---|---|---|
| File or method size limit that can only shrink | Orca | to the backlog: useful mainly for existing codebases |
| Risk ratings for each change | goose, PR-Agent | risk levels are parked |
| Agents that update their own rules | Dyad | only the owner approves a lasting rule |
| Planning debates and larger review fleets | Dyad | more review runs, when the backlog asks for fewer |
| A second AI that checks each command | goose | it allows the command when the checker fails |
| Automatic approval and merging of updates | goose | the owner approves every merge |
| Descriptions written only by people | Semgrep | agents open the pull requests here |
| Tests as the exception | Orca | conflicts with test first |

## Next step

After the owner answers D-1 to D-6 and S50 has merged, each item gets its own architecture, security and plan files, and its own approval, before any code.
