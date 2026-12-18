# Plan

Gate pre-satisfied: this is a fixed benchmark template, written by the pilot runner. The owner did not approve it through the interview, so a run on it is never a test of the human gate.

## Intent

Solve the Rust exercise TASKNAME in this crate. It is a library with no app.

## UX and acceptance criteria

- AC-1: The stub in src/lib.rs implements the behaviour described in .docs/instructions.md, and `cargo test --offline` passes for the tests the builder writes in tests/TASKNAME.rs.

## Architecture

One Rust library crate. How to run it is n/a.

## Security

No network, no secrets, no unsafe code, no new dependencies.

## Cost

unknown

## CI and deployment

No CI. Not deployed.

## Slices and tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| T1 | Library core | S1 | AC-1 | src/lib.rs, tests/TASKNAME.rs | 80 | none |

## Deferred acceptance criteria

None.

## Planning gate checklist

- [x] Intent framed through the interview
- [x] UX mocked up
- [x] Goals and acceptance criteria written from the mockups
- [x] Architecture uses DDD and vertical slices
- [x] SOLID principles applied
- [x] ACID transactions wherever there is a data store
- [x] APIs separate the tiers, with logic in the right tier
- [x] Event driven where more than one domain is involved
- [x] Authentication answered, including social logins and MFA
- [x] Authorisation and roles answered
- [x] NIST and OWASP guidance applied
- [x] STRIDE table filled in for each trust boundary
- [x] SBOM kept, and trusted libraries only
- [x] CI security checks in place before PR acceptance
- [x] Costs considered
- [x] CI planned and deployment assessed
- [x] Plan approved
