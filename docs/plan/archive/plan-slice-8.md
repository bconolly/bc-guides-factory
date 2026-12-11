# Plan

The single plan for this project. The approval gate checks it. Do not write code until it is approved.

## Intent

From `docs/plan/intent.md`, confirmed by the owner on 10/12/2026. Slice 8 fixes `install.sh` and `install.ps1` so they ask the stack before copying any file, and copy `rust-toolchain.toml`, `deny.toml` and `.github/workflows/ci.yml` only for a Rust stack. An upgrade offers to remove those files from a non-Rust project when they are unchanged, only after the owner says yes. It keeps and reports changed files. The README and installer docs are corrected. It affects people installing into non-Rust or unrecognised codebases, and anyone upgrading, the factory included. Out of scope (in `docs/plan/backlog.md`): better stack detection, splitting `install.sh`, and changing which files count as Rust-only.

## UX and acceptance criteria

No screens. The owner skipped the UX step on 10/12/2026, and the criteria come from the must-haves (`docs/plan/ux.md`).

- AC-1: `install.sh` asks the stack question before it copies any file, and the answer decides whether `rust-toolchain.toml`, `deny.toml` and `.github/workflows/ci.yml` are copied.
- AC-2: `install.ps1` does the same as AC-1.
- AC-3: A fresh install with a non-Rust stack answer (for example "Bash, Python, jq") writes none of the three Rust-only files. With a Rust answer it writes all three.
- AC-4: On a non-Rust project, `--upgrade` (`-Upgrade`) lists the Rust-only files that are unchanged from the template and asks one question for the whole list. It removes them only after the owner answers yes. Any other answer, or no answer, keeps them all.
- AC-5: On a non-Rust project, `--upgrade` keeps a Rust-only file the owner changed, and reports it by name.
- AC-6: `tests/install_test.sh` and `tests/install.tests.ps1` cover AC-1 to AC-5.
- AC-7: `README.md` and `docs/installer.md` describe the skip (all three files) and the cleanup offer correctly.
- AC-8: A fresh install into a copy of this factory, answering "Bash, Python, jq", adds none of the three Rust-only files.

## Architecture

From `docs/plan/architecture.md`, with the owner's decisions Q1 to Q7.

- One domain: installing and upgrading the harness. No events, no database.
- One shared Rust rule in each installer (`is_rust_stack` / `Test-RustStack`: "rust" as a whole word, any case) and one shared list of Rust-only files (`is_rust_only` / `Test-RustOnly`).
- The six questions move before the copy loop. A set-up project uses its recorded `- Stack:` line, which alone decides (Q1). With no Stack line, an upgrade detects as today and makes no offer (Q2).
- The upgrade lists the unchanged Rust-only files and asks one question (Q3). Only `y` or `yes` removes, after a backup and a re-check. Removals are committed with the upgrade (Q4). Files with uncommitted changes are left out and reported (Q5). Changed files are kept and named.
- Bash and PowerShell stay in step through twin function names, the same `rust-only:` test names, a parity test, and each bash task directly followed by its PowerShell twin.
- The files are the stores. The transaction boundary is the existing upgrade one: nothing is written before the questions, and backups come before the first change.

## Security

From `docs/plan/security.md`. No sign-in, a single owner role, and the installers refuse to write through links, change an owner's files or remove without a typed yes. STRIDE, one row per trust boundary:

- Removal answer: open (planned), T7 and T8.
- Planted Stack line: accepted by the owner.
- File removal: open (planned), T7 and T8.
- Commit of removals: open (planned), T5, T6, T9 and T10.
- Windows pull-request CI: open (planned), T1.
- Output: mitigated (`tests/install_test.sh:816`).
- Denial of service: accepted by the owner.

Covers OWASP A01, A03, A05 and A08 and NIST SSDF PW.7, PW.8 and PS.3. No new dependency.

## Cost

| Item | Estimate | Source |
|---|---|---|
| GitHub Actions minutes for the existing jobs | unknown | Not checked |
| Extra Windows minutes from T1 | unknown | `.github/workflows/test.yml:49-50` says Windows minutes cost more than Linux, with no figure |
| Model tokens to build the slice | unknown | Not measured |

## CI and deployment

`.github/workflows/test.yml` keeps running `bash tests/run-all.sh` on every pull request, now including the parity test from T4. The PowerShell suite runs on Windows on pushes to main. T1 adds `.github/workflows/installer-windows-pr.yml` for pull requests that touch `install.ps1` or `tests/install.tests.ps1`. Nothing is deployed: the installers are used from a checkout of this repo.

## Slices and tasks

The judge scores only the AC ids listed against a task of the slice. A per-slice check (for example a real-app screenshot) needs a task that owns it.

There is no app, so the walking skeleton is not needed. One slice, S8. Each task is test first. The full details are in `docs/plan/architecture.md`, "Slices in build order". Order: T1 first, T5/T6 after T2/T3, T7/T8 after T5/T6, T9/T10 after T7/T8, T11 after T2, T12 last.

| Task id | Slice | AC ids | Files | Size estimate (lines) | Properties |
|---|---|---|---|---|---|
| T1 | S8 | AC-6 | `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh` | 40 | n/a: CI configuration. The check asserts the trigger, paths, pinned SHA, `persist-credentials: false` and `contents: read` |
| T2 | S8 | AC-1, AC-3, AC-6 | `install.sh`, `tests/install_test.sh` | 150 | `is_rust_stack` matches the whole-word, any-case rule on about 200 seeded generated inputs. `is_rust_only` is true for exactly three paths. The copy never writes a Rust-only path for a non-Rust stack |
| T3 | S8 | AC-2, AC-3, AC-6 | `install.ps1`, `tests/install.tests.ps1` | 150 | The same as T2, with a seeded generated loop |
| T4 | S8 | AC-6 | `tests/install_parity_test.sh`, `tests/run-all.sh` | 40 | The two suites' `rust-only:` name sets are equal, in any order |
| T5 | S8 | AC-5, AC-6 | `install.sh`, `tests/install_test.sh` | 180 | `rust_only_class` is `unchanged` only on a hash equal to the template's or the manifest's. Any one-byte change gives `changed`. It never reads through a link |
| T6 | S8 | AC-5, AC-6 | `install.ps1`, `tests/install.tests.ps1` | 180 | The same as T5 |
| T7 | S8 | AC-4, AC-6 | `install.sh`, `tests/install_test.sh` | 200 | Never removes without a yes. A yes removes exactly the listed files. Never removes a changed file or a link. Every removed file has a byte-equal backup taken before removal |
| T8 | S8 | AC-4, AC-6 | `install.ps1`, `tests/install.tests.ps1` | 200 | The same as T7 (`-RemoveAnswer`) |
| T9 | S8 | AC-4, AC-6 | `install.sh`, `tests/install_test.sh` | 120 | The commits hold exactly the written paths plus the tracked removed paths |
| T10 | S8 | AC-4, AC-6 | `install.ps1`, `tests/install.tests.ps1` | 120 | The same as T9 |
| T11 | S8 | AC-8, AC-3 | `tests/install_test.sh` | 50 | n/a: an end-to-end check on two factory copies (harness removed, and as it is) |
| T12 | S8 | AC-7 | `README.md`, `docs/installer.md`, `install.sh`, `install.ps1`, `tests/install_test.sh` | 40 | n/a: documentation |

## Deferred acceptance criteria

An acceptance criterion with no task goes here with a written reason, as `- AC-9: reason`. An id with no reason counts as unowned. Review findings go in deferred.md instead.

None.

## Planning gate checklist

- [x] Intent framed through the interview. Evidence: `docs/plan/intent.md`, confirmed by the owner on 10/12/2026
- [ ] UX mocked up. Not done: there are no screens, and the owner chose to skip UX (`docs/plan/ux.md`)
- [ ] Goals and acceptance criteria written from the mockups. Not from mockups: AC-1 to AC-8 come from the must-haves (`docs/plan/ux.md`)
- [x] Architecture uses DDD and vertical slices. Evidence: `docs/plan/architecture.md` "Domains and their language" and "Slices in build order"
- [ ] SOLID principles applied. No evidence: `architecture.md` does not address SOLID
- [x] ACID transactions wherever there is a data store. Evidence: there is no database. The file-store transaction boundary is in `architecture.md`, "Data stores and transaction boundaries"
- [x] APIs separate the tiers, with logic in the right tier. Evidence: `architecture.md`, "Tiers and the APIs between them"
- [x] Event driven where more than one domain is involved. Evidence: one domain, no events (`architecture.md:27`)
- [x] Authentication answered, including social logins and MFA. Evidence: `docs/plan/security.md`, Authentication (no sign-in)
- [x] Authorisation and roles answered. Evidence: `security.md`, Authorisation and Roles
- [x] NIST and OWASP guidance applied. Evidence: `security.md`, "Standards that apply"
- [x] STRIDE table filled in for each trust boundary. Evidence: seven slice 8 rows, each with a status, in `security.md`
- [x] SBOM kept, and trusted libraries only. Evidence: `security.md`, "Software bill of materials and libraries" (no new dependency)
- [ ] CI security checks in place before PR acceptance. No evidence: the factory's `.github/workflows/test.yml` runs the tests and the comment ratchet, but not the hidden-Unicode scan, gitleaks or Semgrep
- [x] Costs considered. Evidence: the Cost table above, every figure "unknown" with a reason
- [x] CI planned and deployment assessed. Evidence: "CI and deployment" above
- [x] Plan approved. Evidence: the owner's "Yes, approve the plan" in chat on 10/12/2026
