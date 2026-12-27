# Plan

## Intent

Item `FEAT-install-speed`, slice S54. The install tests that #222 added took the slowest shared CI test job from 387 to 466 seconds up to 874 to 1,111 seconds. The goal is to bring it back under 480 seconds without removing or weakening a check. The owner asked for this plan on 26/12/2026.

## UX and acceptance criteria

No screen changes.

- AC-1: The install tests run the same checks as before. A project that a test only needs as a starting point is a copy of one real install, and a check proves that the copy equals a fresh install, file by file, with modes and links.
- AC-2: Every check runs in exactly one CI test job, whether the install suite runs whole or in three parts.
- AC-3: Every shared CI test job of the final pull request run finishes in under 480 seconds.
- AC-4: When a suite fails, `tests/run-all.sh` prints each of its `FAIL` lines, as well as its last 20 lines.

## Architecture

No change to the installer. The measurements and the design are in `architecture.md` beside this file.

## Security

No new trust boundary, secret, permission or dependency. The workflow change is the number of test jobs. The risk is that a check silently stops running, so AC-1 and AC-2 each have a check for that. Both reviews run.

- **Shared files:** #221 (FEAT-overlap) adds the suite `overlap` to `tests/run-all.sh`, and #169 changes `tests/install_test.sh`. Whoever merges second takes main in. If #221 is on main in time, `overlap` gets a weight here.
- **Not included:** no change to `install.sh`. A profile showed over a third of an install goes on testing whether each folder can be written, which could be faster, but that check is new and part of FEAT-easy-install. The Windows jobs, which run only on main, are not changed.

## Cost

Three more CI jobs for each run. This repository is public; GitHub's own terms decide whether its minutes are charged.

## CI and deployment

`.github/workflows/test.yml` runs eight shared test jobs in place of five. The owner approves this change with the plan. Nothing is deployed.

## Slices and tasks

A changed gate file gets its reasoned row in `docs/harness-changes/FEAT-install-speed.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S54-T1 | Install once, then copy | S54 Faster install tests | AC-1 | `tests/install_test.sh` | 60 | n/a: one fixed starting project, compared whole with a fresh install |
| S54-T2 | Three install parts and eight jobs **[owner approves the workflow change]** | S54 Faster install tests | AC-2, AC-3, AC-4 | `tests/run-all.sh`, `tests/_lib.sh`, `tests/install_test.sh` (part markers), `tests/ci_test.sh`, `.github/workflows/test.yml` (five jobs become eight). New weights come from GitHub's own times | 160 | for generated suite lists and 1 to 8 jobs, every suite and every part runs in exactly one job |

## Deferred acceptance criteria

None.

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
- [x] Plan approved: by card "Approve the plan (Recommended)" and "Same terms, and you merge it (Recommended)", 26/12/2026, and "Eight jobs (Recommended)", 27/12/2026
