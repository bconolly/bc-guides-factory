# Plan

## Intent

A random test in `tests/active_security_test.sh` sometimes fails when nothing is wrong. The property "a file an uninstall reported as kept is never replaced or removed without --force" fails on `main` (30331a5 and d67858a hold the same test) with `PROP_SEED=200`, case 14.

- Expected: the property fails only when the installer loses a file it promised to keep.
- Actual: it also fails when the record that holds the "kept" marks was destroyed and the file was then put back to published content. `capabilities/active-security/README.md` says the marks are lost with the record, so the installer may remove such a file.
- No edited file was lost. With the owner's edit still in the file, the same steps keep it.
- The README says installing over an unusable record marks every file already there as the owner's. That holds only for files the running factory version ships.

## UX and acceptance criteria

- AC-1: the regression test "a file an uninstall reported as kept is never replaced or removed without --force" passes with `PROP_SEED=200`, it fails for the reported bug before the fix, and the full suite passes.
- AC-2: the test still catches a real loss. Losing the record ends the protection only of a file whose content is published (the factory's own copy or a hash in `released.sha256`). A file with the owner's edit still in it must survive in every case, record or no record, until `--force` or the owner deletes it.
- AC-3: two fixed tests pin the documented behaviour after a destroyed record and a run from a factory version without the file: a file still holding the owner's edit is kept, and one put back to published content may be removed. A fixed test also covers the README clause: installing over an unusable record marks only the files that factory version ships.
- AC-4: the README says "every file already there that this factory version ships". `install.sh` is unchanged.

## Architecture

Test and documentation only. The model in the property learns that damaging the record can destroy marks. No installer code changes, and no new helper outside the test file.

## Security

- Risk: a looser test could hide a real loss of an owner's file. Controls: AC-2 limits the exception to published content, and the builder proves it with deliberate faults in a throwaway copy of the installer (one that removes an edited file after a lost record, one that ignores a kept mark in a good record). Each must make a test fail.
- Everything runs in temporary folders with fake content. No network, no secrets, no new dependency.

## Cost

No running cost. No new service.

## CI and deployment

The existing `Installer tests` workflow runs the suite. Nothing is deployed.

## Slices and tasks

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| FIX-1 | Kept-file test stops expecting protection after its record is destroyed | BUG-1 | AC-1, AC-2, AC-3, AC-4 | tests/active_security_test.sh, capabilities/active-security/README.md | 60 | the existing kept-file property, with seeds 200, 1, 2 and 3 and a new random one; fails before the fix with seed 200 |

## Deferred acceptance criteria

## Planning gate checklist

- [x] Intent framed through the interview: the bug report above, from CI run 52004745627 and a replay on main
- [x] UX mocked up: not applicable, no screen
- [x] Goals and acceptance criteria written from the mockups: AC-1 to AC-4 above
- [x] Architecture uses DDD and vertical slices: not applicable, test and README only
- [x] SOLID principles applied: not applicable, test and README only
- [x] ACID transactions wherever there is a data store: not applicable, no data store
- [x] APIs separate the tiers, with logic in the right tier: not applicable, no API
- [x] Event driven where more than one domain is involved: not applicable, one domain
- [x] Authentication answered, including social logins and MFA: not applicable, no login
- [x] Authorisation and roles answered: not applicable, no roles
- [x] NIST and OWASP guidance applied: the shared docs/plan/security.md applies; no change to it
- [x] STRIDE table filled in for each trust boundary: no trust boundary changes; the test risk is under Security
- [x] SBOM kept, and trusted libraries only: no new dependency
- [x] CI security checks in place before PR acceptance: the existing checks run on the pull request
- [x] Costs considered: none, see Cost
- [x] CI planned and deployment assessed: existing workflow, nothing deployed
- [x] Plan approved
