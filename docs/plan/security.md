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
| Unhobbling: factory history to replay scratch project (`replay.sh`) | Information disclosure (eval integrity) | The scratch project is built from `git archive <task base>` into a fresh repository, so no later commit, reference test or solution is in its object store. Reference tests stay in the instrument checkout outside the scratch tree and are copied in only for grading, after the run, in a copy | T1.5: no object reachable only from later commits exists in the scratch repository | open (planned) |
| Unhobbling: builder code to grading (`replay.sh`) | Tampering, Elevation of privilege | Grading runs builder code only through `capabilities/_lib/sandbox.sh` (offline, writes only to the grading copy). The grade is the reference check's exit status, never text printed by builder code. Refuses to grade if the sandbox cannot run | T1.6: a forged `test result: ok` with a failing reference check is graded fail; sandbox missing refuses | open (planned) |
| Unhobbling: run diff to fixed auditor (`audit.sh`, `claude -p`) | Tampering, Elevation of privilege (prompt injection) | The auditor gets only Read, Grep and Glob, no Bash, Edit, Write or network tools, and the environment allowlist from `claude-run.sh`. Only lines starting `CR-`, `SR-` or `SIMPLIFY |` are counted, and `measures.tsv` keeps only plain characters. Diff text is data | T1.7: injected text in a diff is neither run nor copied | open (planned) |
| Unhobbling: owner to paid runs (`replay.sh`, `run.sh`) | Denial of service (spend) | Refuses without `--approved-by-owner`. One run per call, `run.sh` ceiling US$5 per run (`run.sh:22`, can overshoot), the owner sets the total. Nothing schedules a run | T1.6: refusal without the flag; existing `tests/autonomous_test.sh` budget checks | open (planned) |
| Unhobbling: environment to `claude` (`claude-run.sh`, moved from `run.sh`) | Information disclosure | The allowlist moves unchanged; tokens such as `GH_TOKEN` stay out. The prompt, arguments and environment the fake `claude` receives are byte-equal before and after the move | T1.4 | open (planned) |
| Unhobbling: unreviewed non-boundary task code until slice review (Q1 option a) | Tampering, Elevation of privilege | Merge needs the `<slice id>-review` row `done` with both PASS or an owner acceptance, and the head check. Any task touching a path from `boundary.sh` (`.claude/`, `.github/`, `CLAUDE.md`, `.mcp.json`, `APPROVED`, dependency manifests, symlink or type change) or a `Review: task` row is reviewed by both before `done`. `progress-rules.awk` refuses `checks: pass` on a boundary diff. `check.sh` refuses DONE without a done review row | T2.2, T2.3 | open (planned), rests on Q1 |
| Unhobbling: progress record (`progress.md`) with plain-task rows | Repudiation | Each row keeps `base:` and `head:` commits; owner approvals keep their `msg: "` quote; verdicts sit on the review row that covers the slice range. Bash edits are still not seen by the hook (existing limit) | T2.3 | open (planned), rests on Q6 |
| Unhobbling: writer to duplicate allowlist (`.github/duplicate-allowlist.txt`) | Tampering | An exception can be added only in a boundary path, so it triggers per-task security review and owner acceptance (security-reviewer step 5) | T2.2, T2.4 | open (planned), rests on Q5 |
| Unhobbling: harness text changes to deny rules and sandbox | Elevation of privilege | `tests/harness_guard_test.sh` fails if template or unattended deny or ask lists shrink, the sandbox is turned off or `failIfUnavailable` changes, or `allowedDomains` grows, against the Baseline commit | T1.2 | open (planned) |
| Unhobbling: unattended agent to stop line (`TASK-PROBLEM`, `ENV-PROBLEM`) | Tampering, Information disclosure | A problem report is a STOP (exit 3), never DONE. `report.md` passes it through the existing `clean()` filter (`run.sh:50`). The no secrets, tokens or presigned URLs rule applies to the sentence | T3.5 | open (planned) |
| Unhobbling: root copy update | Tampering, Elevation of privilege | Only the owner runs `install.sh --upgrade .` in their own terminal. The session never edits root `.claude/` or `CLAUDE.md` (deny rules unchanged). Existing upgrade protections apply (committed base, backup, kept edits) | T4.4; existing installer tests | open (planned), rests on Q3 |

The owner went through every slice 8 row on 10/12/2026. The unhobbling rows were added on 11/12/2026 and are not yet reviewed by the owner. "open (planned)" means the mitigation and its test are agreed but not built yet. Each one becomes mitigated only when its named test passes.

## Standards that apply (OWASP Top 10 2021, NIST SSDF SP 800-218)

- A01 Broken access control: the installer must never write through a symbolic link or remove an owner's changed file (rows 2 and 3, and the Authorisation answer).
- A03 Injection: the recorded Stack value comes from a file and is printed and compared. It is cleaned before printing and matched as a whole word, never run (row 6).
- A05 Security misconfiguration and A08 Software and data integrity failures: the new Windows workflow uses `pull_request`, read-only permissions and a pinned action SHA (row 5). A planted Stack line is an integrity risk the owner accepted (row 2).
- NIST SSDF: every change is test-first and reviewed by the code and security reviewers (PW.7, PW.8), and the backup and commit record what changed (PS.3).

## Software bill of materials and libraries

Slice 8 adds no dependency. The installers use only bash, coreutils, git, jq where it is already used, and built-in PowerShell. Any new dependency would need the check in `CLAUDE.md` ("Never add a dependency without checking it exists, is maintained and is the intended package"). Projects get an SBOM from the template CI (`template/.github/workflows/ci.yml`, `cargo cyclonedx` and `npm sbom`). The factory itself publishes no SBOM, because it ships no built artefact.

Status is one of: mitigated, accepted by you, or open. The security reviewer checks that every row has a mitigation, a test or a risk you have signed off.
