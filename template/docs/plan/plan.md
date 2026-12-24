# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved.

## Intent

Summary of docs/plan/intent.md.

## UX and acceptance criteria

Acceptance criteria with ids (AC-1, AC-2 and so on), from docs/plan/ux.md. Start each one on its own line, as `- AC-1: ...`.

## Architecture

Summary of docs/plan/architecture.md.

## Security

Summary of docs/plan/security.md.

## Cost

Estimate, with a source for each figure or "unknown".

## CI and deployment

How CI runs and where the project deploys.

## Slices and tasks

The justicar scores only the AC ids listed against a task of the slice. A per-slice check (for example a real-app screenshot) needs a task that owns it.

Each slice has a short name beside its id (for example `S1 Walking skeleton`), and each task has a Name in the table. Ids stay the key.

For a project with an app, S1 is the walking skeleton: the boot and one end-to-end flow, with VERIFY evidence. S1 is approved by the owner before S2 starts. A library with no app is exempt.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| (example) T1 | Parser | S1 | AC-1 | src/lib.rs | 120 | parse(print(x)) == x |

## Deferred acceptance criteria

An acceptance criterion with no task goes here with a written reason, as `- AC-9: reason`. An id with no reason counts as unowned. Review findings go in deferred.md instead.

## Planning gate checklist

- [ ] Intent framed through the interview
- [ ] UX mocked up
- [ ] Goals and acceptance criteria written from the mockups
- [ ] Architecture uses DDD and vertical slices
- [ ] SOLID principles applied
- [ ] ACID transactions wherever there is a data store
- [ ] APIs separate the tiers, with logic in the right tier
- [ ] Event driven where more than one domain is involved
- [ ] Authentication answered, including social logins and MFA
- [ ] Authorisation and roles answered
- [ ] NIST and OWASP guidance applied
- [ ] STRIDE table filled in for each trust boundary
- [ ] SBOM kept, and trusted libraries only
- [ ] CI security checks in place before PR acceptance
- [ ] Costs considered
- [ ] CI planned and deployment assessed
- [ ] Plan approved
