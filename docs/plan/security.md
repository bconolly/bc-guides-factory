# Security plan

## Authentication

No sign-in. The installers are local command-line tools, run by the owner under their own account. They make no network calls and handle no accounts or tokens. Owner confirmed 10/12/2026.

## Authorisation

The installers can do whatever the owner's account can do in the target folder. They must refuse: writing through a symbolic link, editing or removing an owner's changed file, and removing anything without the owner's typed yes. Owner confirmed 10/12/2026.

## Roles

One role: the owner who runs the installer. There are no other users or service accounts. CI only runs the tests and never runs the installer against a real project. Owner confirmed 10/12/2026.

## STRIDE table

Fill this in at the architecture step, before the approval gate. Use one row per trust boundary and threat. A trust boundary is any point where data or a request crosses between parts of the system with different levels of trust, such as browser to server or server to database.

| Threat | Property broken | Question to ask |
|---|---|---|
| Spoofing | Authentication | Can someone pretend to be the owner, a service or a callback? |
| Tampering | Integrity | Can data, a request or a stored file be changed without detection? |
| Repudiation | Non-repudiation | Can an action happen with no record of who did it? |
| Information disclosure | Confidentiality | Can secrets, tokens or user data leak through logs, errors or responses? |
| Denial of service | Availability | Can someone exhaust quota, storage or the scheduler? |
| Elevation of privilege | Authorisation | Can a lower-trust caller reach a higher-trust action? |

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| (example) Browser to Worker | Spoofing | Access token checked on every request | `auth_rejects_missing_token` | mitigated |
| Slice 8: stdin or answer parameters to installer (removal offer) | Spoofing | Only `y` or `yes` (case and surrounding spaces ignored) removes. EOF, an empty line, any other text or a non-interactive PowerShell host keeps every file. Every file is listed by path before the one question for the list. Exactly one stdin line is read for the offer | `rust-only:` checks in T7 and T8 (keep on n, empty, EOF; remove on y, yes) | open (planned) |
| Slice 8: target repo content (CLAUDE.md Stack line, manifest) to installer | Tampering, Elevation of privilege | A planted `- Stack:` line (for example in a pull request) could make an upgrade offer to remove `ci.yml`, the CI checks. Mitigated by the explicit yes to the listed files, a question that says `ci.yml` holds the CI checks, a backup, and a commit the owner sees. The base must already be committed for an upgrade (`install.sh:237-247`). A changed file is never offered | T7 and T8 checks; existing base-trust checks | accepted by you (10/12/2026): the residual risk that the owner answers yes to a planted stack |
| Slice 8: installer to target filesystem (file removal) | Tampering | Just before removal: plain file, not a link, no parent link, hash still the one that was checked. Removal never follows a link. Backup written before any removal | T7 and T8: a file swapped for a link is kept; every removed file is in the backup | open (planned) |
| Slice 8: installer to git (commit of removals) | Repudiation, Tampering | Removals committed only with explicit `:(literal)` paths, hooks run, never `--no-verify`. The check after the commit expects removed paths to be gone from HEAD and the commit to hold only the expected paths. A candidate with uncommitted changes is never offered. Output lists each removed path and its backup copy | T5, T6, T9 and T10 checks | open (planned) |
| Slice 8: pull request (possibly from a fork) to the Windows CI job | Elevation of privilege, Information disclosure | New workflow uses `pull_request`, never `pull_request_target`, so fork runs get no secrets and a read-only token. `permissions: contents: read`, pinned `actions/checkout` SHA, `persist-credentials: false`. No secrets are referenced | T1 check in `tests/ci_test.sh` | open (planned) |
| Slice 8: installer output to terminal | Information disclosure | Output names only the three fixed template paths and the backup folder. The recorded stack goes through `clean` / `Show` before it is printed. No secrets are handled | `tests/install_test.sh:816` "stack: a control character in the recorded Stack line is not printed", and the other control-character checks at lines 748-759 | mitigated |
| Slice 8: installer run | Denial of service | Three fixed paths, so at most three questions. Nothing is unbounded | n/a | accepted by you (10/12/2026) |

The owner went through every slice 8 row on 10/12/2026. "open (planned)" means the mitigation and its test are agreed but not built yet. Each one becomes mitigated only when its named test passes.

## Standards that apply (OWASP Top 10 2021, NIST SSDF SP 800-218)

- A01 Broken access control: the installer must never write through a symbolic link or remove an owner's changed file (rows 2 and 3, and the Authorisation answer).
- A03 Injection: the recorded Stack value comes from a file and is printed and compared. It is cleaned before printing and matched as a whole word, never run (row 6).
- A05 Security misconfiguration and A08 Software and data integrity failures: the new Windows workflow uses `pull_request`, read-only permissions and a pinned action SHA (row 5). A planted Stack line is an integrity risk the owner accepted (row 2).
- NIST SSDF: every change is test-first and reviewed by the code and security reviewers (PW.7, PW.8), and the backup and commit record what changed (PS.3).

## Software bill of materials and libraries

Slice 8 adds no dependency. The installers use only bash, coreutils, git, jq where it is already used, and built-in PowerShell. Any new dependency would need the check in `CLAUDE.md` ("Never add a dependency without checking it exists, is maintained and is the intended package"). Projects get an SBOM from the template CI (`template/.github/workflows/ci.yml`, `cargo cyclonedx` and `npm sbom`). The factory itself publishes no SBOM, because it ships no built artefact.

Status is one of: mitigated, accepted by you, or open. The security reviewer checks that every row has a mitigation, a test or a risk you have signed off.
