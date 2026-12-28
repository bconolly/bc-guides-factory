# Plan

Status: S34-T1 to S34-T4 were dropped by the owner on 29/12/2026 ("If not, happy for it to go"). S34-T5, the upgrade of this repo's own `.claude/`, is still needed by `FEAT-deferred`.

## Intent

Item `FEAT-headers`. Its unfinished tasks and their criteria, ids and wording unchanged, from `docs/plan/archive/root-20261225/plan.md`.

Sixth intent: make every safeguard work or say plainly that it does not, keep one installer instead of two, and start every file with a short YAML header (S31 to S34). From the review of 23/12/2026; the owner accepted D-1 to D-3 the same day. Details: `docs/plan/safeguards-proposal.md`.

## UX and acceptance criteria

- AC-109: Every tracked file that is not exempt starts with a valid header. A CI check names each file that does not. An unreadable file or malformed header fails.
- AC-110: The comment ratchet ignores only a valid header of up to 6 lines. Any other new comment line still counts.

## Architecture

S31 to S34: section "Honest safeguards and headers (S31 to S34) architecture" of `docs/plan/architecture.md`. `install.ps1` only starts `install.sh` in WSL2. The general security checks move to their own workflow. Capability upgrades compare file hashes. One script checks headers.

## Security

S31 to S34: four rows in section "Honest safeguards and headers (S31 to S34)" of `docs/plan/security.md`, one mitigated and three open (planned). No new secret, permission or dependency.

## Cost

- S31 to S34: no new service or licence. Agent tokens: unknown.

## CI and deployment

S31 to S34: S31-T2 edits both installer workflows, S32-T2 adds `security.yml` to the template, and S34-T4 adds the header check to CI. Not deployed.

## Slices and tasks

Carried from the root `docs/plan/deferred.md`, and closed there, not in this folder: NM-1-sec-6 (S34-T5). Before each task, also check that file's `open` rows that name one of the task's files.

Order: S33 first, then S31, S32, S35 and S34. S31-T1 needs the owner's Windows computer, and S32-T1 and S32-T2 wait for S31, so S33, S32-T3 and S35 may be built before them. S34 comes last, so headers do not collide with other edits. It does not wait for #169, which is parked (owner, 24/12/2026). Each task that changes a gate test adds its row to `docs/harness-changes.md`.

| Task id | Name | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|---|
| S34-T1 | Header check and ratchet | S34 Header on every file | AC-109, AC-110 | `scripts/check-headers.py`, `scripts/comment-ratchet.sh`, `tests/headers_test.sh`, `tests/comment_ratchet_test.sh`, `tests/run-all.sh`. Reports only, until S34-T4 | 280 | generated headers round-trip; a comment outside a valid header is always counted |
| S34-T2 | Headers: template | S34 Header on every file | AC-109 | `template/` | 41 files | n/a: checked by S34-T1 |
| S34-T3 | Headers: capabilities, plugins, scripts, tests | S34 Header on every file | AC-109 | those folders, `assets/` and the root files | 187 files | as above |
| S34-T4 | Headers: docs, then enforce | S34 Header on every file | AC-109 | `docs/`, `patterns/`, `.github/`, and the check turned on in CI (`test.yml`, with the matching change in `tests/ci_test.sh` that D-S22-6 needs) | 66 files | as above |
| S34-T5 | Upgrade this repo **[owner]** | S34 Header on every file | AC-109 | root `.claude/` through `install.sh --upgrade` | n/a | n/a |

## Deferred acceptance criteria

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
