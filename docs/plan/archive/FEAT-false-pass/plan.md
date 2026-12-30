# Plan: checks that pass when they should not (FEAT-false-pass)

Status: approved by the owner on 29/12/2026, and again the same day with AC-4 and T4 added. AC ids are local to this item; outside its folder write `FEAT-false-pass/AC-1`.

## Intent

Three checks can say that all is well when it is not, and one written rule stops work that is fine. This plan fixes those and nothing else. They came out of the recount of open review notes on 29/12/2026. Evidence: `intent.md`.

## UX and acceptance criteria

No screens. Example messages are in `ux.md`.

- AC-1: "PR check" fails, and `review-scope.sh` asks for a per-task review, when a change touches a file behind a link that stands in for a protected file or folder. "PR check" also fails when such a link is added, changed or removed. A project without such links gets the same results as today.
- AC-2: A Rust snippet is stamped only when at least one of its own tests ran and passed. One with no test is reported as `FAIL` and not stamped.
- AC-3: The closing rule reads the last lines that `check.sh` itself printed, not the end of the GitHub log. When `tests-unchanged` fails for a reason not tied to a test file the owner accepted, closing stops and shows that line.
- AC-4: In this repo, `review-scope.sh` prints `slice` or `task` and exits as designed, although the root `.github/scripts/check.sh` only runs the template's script. A project that installs the template gets the same results as before.

## Architecture

The rule for each fix is in `architecture.md`. No new part.

## Security

One STRIDE row in `security.md`, open (planned).

## Cost

No paid service or real model call. Agent token use: unknown.

## CI and deployment

No workflow or suite list changes. The new cases go in existing suites. Not deployed. Installed projects get T1, T3 and T4 with their next upgrade. The pull request needs the owner's bypass, because T1, T3 and T4 change protected files.

## Slices and tasks

One slice, FP1, reviewed per task, because T1, T3 and T4 change protected files. Files under root `.claude/` are byte for byte copies of the template. Sizes are estimates. **[owner]** marks changes to protected files.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-false-pass-T1 | Follow links to protected files **[owner]** | FP1 Checks that pass when they should not | AC-1 | `template/.github/scripts/check.sh`, `template/.claude/skills/build-slice/review-scope.sh`, `.claude/skills/build-slice/review-scope.sh`, `tests/pr_check_test.sh`, `tests/hooks_test.sh` | 140 | for generated folders and links, a change behind a protected link is always reported and any other change never is |
| FEAT-false-pass-T2 | No Rust stamp without a test | FP1 Checks that pass when they should not | AC-2 | `capabilities/rag/verify/rust/verify.sh`, `tests/rag_install_test.sh` | 50 | none: three fixed cases (passes, fails, has no test) |
| FEAT-false-pass-T3 | Correct the closing rule **[owner]** | FP1 Checks that pass when they should not | AC-3 | `template/.claude/skills/close-feature/SKILL.md`, `.claude/skills/close-feature/SKILL.md`, `tests/template_test.sh` | 20 | none: wording with fixed checks |
| FEAT-false-pass-T4 | Stop the review scope check crashing here **[owner]** | FP1 Checks that pass when they should not | AC-4 | `template/.claude/skills/build-slice/review-scope.sh`, `.claude/skills/build-slice/review-scope.sh`, `tests/hooks_test.sh` | 30 | none: fixed cases for both layouts |

Order: T1, T2, T4, then T3 once #257 has merged.

Changed skills and gate tests also get their rows in `docs/harness-changes/FEAT-false-pass.md`.

## Notes this closes

- T1: FEAT-review-once-T2-sec-12, FEAT-review-once-T2-code-7, FEAT-review-once-T2-sec-7
- T2: S33-T4-sec-9
- T3: FEAT-workflow-rules-T1-code-3, FEAT-workflow-rules-T1-code-4

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview: the owner's answers of 29/12/2026; `intent.md`
- [x] UX mocked up: example messages, no screens; `ux.md`
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-4
- [x] Architecture uses DDD and vertical slices: not applicable, three small script and wording fixes; one slice
- [x] SOLID principles applied: one copy of the link rule, in `check.sh`; `architecture.md`
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, no API
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: unchanged, no sign-in; `security.md`
- [x] Authorisation and roles answered: unchanged, only the owner approves; `security.md`
- [ ] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary: one row, open (planned); `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: existing CI stays
- [ ] Costs considered: agent token use is unknown
- [x] CI planned and deployment assessed: section above; not deployed
- [x] Plan approved: "Approve the plan (Recommended)" and "Take it out, drop the note (Recommended)", 29/12/2026, for code edits on `claude/magical-pascal-e8hujx`; AC-4 and T4 added: "Add it as fix 4 (Recommended)", 29/12/2026
