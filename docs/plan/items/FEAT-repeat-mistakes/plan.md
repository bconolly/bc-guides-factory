# Plan: stop the mistakes that keep repeating (FEAT-repeat-mistakes)

## Intent

Put short notes on the four mistakes that repeat most where the code-writing agent already looks, and stop plans naming tests that do not exist yet. Evidence and scope are in `intent.md`.

## UX and acceptance criteria

No screens.

- AC-1: The `magos` agent says that a planned STRIDE row names task and AC ids in "Test or evidence", never a test name, because the test does not exist yet and the file is locked after approval.
- AC-2: `property-tests.md` says how to make a generator reach the cases that matter: build valid input and then change one part, mix it with plain random input, and check that the success branch was reached. It has one short Rust example and stays at 50 lines or fewer.
- AC-3: A new `common-mistakes.md` in the `tdd` skill has three notes: limits on size, count and time; invisible and look-alike characters; and opening a file once, then checking the open handle. Each says when it applies and what to do. The file is 50 lines or fewer and holds no project's name or code.
- AC-4: `SKILL.md` in the `tdd` skill points to `common-mistakes.md` in one line that says when to read it, so a task with no outside input, file or connection does not load it.
- AC-5: Every Rust example compiles and does what its note says, shown once in the task's proof. The root copies match the template, and no existing test is removed or weakened.

## Architecture

Text only, beside the `tdd` skill. Details: `architecture.md`.

## Security

Three STRIDE rows in `security.md`, all open (planned).

## Cost

No running cost. Agent tokens: unknown.

## CI and deployment

New checks go in `tests/template_test.sh`. Not deployed. Installed projects get it with their next upgrade.

## Slices and tasks

One slice, one task, reviewed by both reviewers. **[owner]** means it changes `.claude/` files, so the `inquisitor` holds it until the owner accepts.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FEAT-repeat-mistakes-T1 | Plan rows without test names, and the four notes **[owner]** | FEAT-repeat-mistakes Notes | AC-1, AC-2, AC-3, AC-4, AC-5 | `template/.claude/agents/magos.md`, `template/.claude/skills/tdd/SKILL.md`, `template/.claude/skills/tdd/property-tests.md`, `template/.claude/skills/tdd/common-mistakes.md`, `.claude/agents/magos.md`, `.claude/skills/tdd/SKILL.md`, `.claude/skills/tdd/property-tests.md`, `.claude/skills/tdd/common-mistakes.md`, `tests/template_test.sh`, `docs/harness-changes/FEAT-repeat-mistakes.md` | 200 | none: text, no logic |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: `intent.md`, from the owner's questions and answers of 29 and 30/12/2026
- [x] UX mocked up: not applicable, no screen
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-5
- [x] Architecture uses DDD and vertical slices: not applicable, text only, one slice
- [x] SOLID principles applied: not applicable, text only
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, no API
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: not applicable, no login
- [x] Authorisation and roles answered: not applicable, no roles
- [x] NIST and OWASP guidance applied: the shared `security.md` applies
- [x] STRIDE table filled in for each trust boundary: three rows in `security.md`
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: the existing checks run on the pull request
- [x] Costs considered: see Cost
- [x] CI planned and deployment assessed: existing workflow; installed projects get it with their next upgrade
- [x] Plan approved
