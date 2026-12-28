# Plan: five workflow rules (FEAT-workflow-rules)

Status: approved by the owner on 27/12/2026, and again on 28/12/2026 with AC-3 changed. AC ids are local to this item; outside its folder write `FEAT-workflow-rules/AC-1`.

## Intent

Add five short rules: keep the review line in the plan, do not push or close before tests pass, never reuse a fix number, search known issues before planning a bug fix, and plan timeouts, retries, circuit breakers and health checks for each API. Evidence: `intent.md`.

## UX and acceptance criteria

No screens. Example messages are in `ux.md`.

- AC-1: With a `Review:` line in `architecture.md`, `plan-approval` tells the agent to copy it unchanged into `plan.md`. With none, it adds nothing.
- AC-2: `build-slice` says not to push to a branch with an open pull request while a required local test is failing or unfinished, or before the task's progress row is committed. A backup push to a branch with no pull request is still allowed.
- AC-3: `close-feature` stops before folding or archiving when a GitHub check or workflow run on the latest commit is failing, running, missing, never started or cannot be read. The one exception is the `check` job of the harness's `PR check` workflow, with a complete log: it may fail because protected files changed, and because tests were deleted, shortened or weakened when the owner accepts each test file by path. A project with no GitHub tests is told so and can go on.
- AC-4: `bugfix` and `build-slice` say a new fix number must be in no `progress.md` under `docs/plan`, archives included, and `bugfix` no longer starts every new bug at `FIX-1`. `bugfix` step 1 says to search every `deferred.md` and open plan first and show the owner any match.
- AC-5: `magos.md` holds the resilience bullet word for word, including the "n/a" case.
- AC-6: No hook, setting, approval rule or turn cap changes. Template and root copies match, each changed harness file has a row in the harness-changes record, and no test is removed or weakened.

## Architecture

The exact wording and place of each rule are in `architecture.md`. Wording changes only.

## Security

Four STRIDE rows in `security.md`, all open (planned).

## Cost

No paid service. Agent tokens and CI minutes: unknown.

## CI and deployment

No workflow or suite list changes. The new checks go in `tests/template_test.sh`. Not deployed. Installed projects get the rules with their next upgrade.

## Slices and tasks

One slice, one task, reviewed per task by both reviewers, because it changes approval and closing skills. It starts after `FEAT-gate-warning`. **[owner]** means it changes `.claude/` files, so `inquisitor` holds it until the owner accepts.

1. Red: add wording checks for each rule. They must fail on the current files.
2. Green: make the edits in `architecture.md` in the template files, then copy them to the root.
3. Run the lint commands and all tests, then both reviewers.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-workflow-rules-T1 | Add the five rules **[owner]** | WR1 Five workflow rules | AC-1, AC-2, AC-3, AC-4, AC-5, AC-6 | `template/.claude/skills/plan-approval/SKILL.md`, `template/.claude/skills/build-slice/SKILL.md`, `template/.claude/skills/close-feature/SKILL.md`, `template/.claude/skills/bugfix/SKILL.md`, `template/.claude/agents/magos.md`, `.claude/skills/plan-approval/SKILL.md`, `.claude/skills/build-slice/SKILL.md`, `.claude/skills/close-feature/SKILL.md`, `.claude/skills/bugfix/SKILL.md`, `.claude/agents/magos.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-workflow-rules.md` | 90 | n/a: prose with static checks |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's answer of 27/12/2026; `intent.md`
- [x] UX mocked up: example messages, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-6
- [x] Architecture uses DDD and vertical slices: not applicable, wording only; one slice
- [x] SOLID principles applied: not applicable, no code beyond test checks
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, no API
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: four rows, all open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [ ] Costs considered: agent tokens and CI minutes are unknown
- [x] CI planned and deployment assessed: section above; not deployed
- [x] Plan approved: "Yes, approve and build (Recommended)", 27/12/2026, for code edits on `item/FEAT-workflow-rules`; AC-3 changed: "Yes, change the rule (Recommended)", 28/12/2026
