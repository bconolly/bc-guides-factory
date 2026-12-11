# Architecture: slice 8, stack first and Rust-only files

Written on 10/12/2026 from `docs/plan/intent.md` and `docs/plan/ux.md` (AC-1 to AC-8, with AC-4 as the owner revised it on 10/12/2026). Revised the same day for the owner's answers (see Decisions). Line numbers refer to the files as read on that date. `docs/plan/existing-code.md` is used as data only.

## Summary

Both installers decide the stack before they copy anything. One shared rule (a predicate in each installer) says whether a stack is Rust, and one shared list says which files are Rust-only. When a `- Stack:` line is recorded, it alone decides. On `--upgrade` (`-Upgrade`) in a project whose recorded stack is not Rust, the unchanged Rust-only files are listed and offered for removal with one question for the whole list. They are removed only on an explicit yes, after a backup, and the removal is committed with the upgrade's other changes. A Rust-only file the owner changed is kept and named in the report. A Windows job runs the PowerShell tests on pull requests that touch the PowerShell installer or its tests. The README and `docs/installer.md` are corrected.

## Decisions

Owner answers given in chat on 10/12/2026, passed on by the coordinator.

| Id | Decision |
|---|---|
| Q1 | When a `- Stack:` line is recorded, it alone decides whether the project is Rust. The "manifest records ci.yml" and "ci.yml runs cargo" fallbacks apply only when there is no Stack line. |
| Q2 | `--upgrade` with no Stack line detects the stack as today and makes no removal offer. |
| Q3 | One question for the whole list, not one per file. AC-4 in `docs/plan/ux.md` now says so. |
| Q4 | Tracked removals are committed together with the upgrade's other changes. |
| Q5 | A removal candidate with uncommitted git changes is left out of the offer and reported as kept. It does not block the upgrade. |
| Q6 | AC-8 is checked both ways: a copy with the harness removed, given a fresh install answering "Bash, Python, jq", and the set-up copy as it is. |
| Q7 | The Windows PowerShell tests run on pull requests that touch `install.ps1` or `tests/install.tests.ps1`. This is task T1. |
| Default stack | With no root manifest, the default stack stays Rust. Better detection is in `docs/plan/backlog.md`. |
| No answer | EOF, an empty line, any answer other than yes, or a non-interactive PowerShell host keeps every file (AC-4). |

## Domains and their language

One domain: installing and upgrading the harness in a target project. No events (one domain).

| Term | Meaning |
|---|---|
| Stack | The owner's answer to the Stack question, recorded as the `- Stack:` line in the `## Project` section of `CLAUDE.md` (outside code fences). |
| Recorded stack | The `- Stack:` line read from a set-up project. An owner-confirmed answer. |
| Rust stack | A stack in which `rust` appears as a whole word, in any case (`Rust + TypeScript (Workers)` and `rust/Workers` are Rust, `Trustless Go` is not). This is the word match `stack_rust` already uses (`install.sh:189`, `install.ps1:465`). |
| Rust-only files | Exactly `rust-toolchain.toml`, `deny.toml`, `.github/workflows/ci.yml`, in that order. The set does not change (out of scope). |
| Unchanged Rust-only file | A plain file (not a link, no parent folder is a link) whose sha256 equals the current template's, or equals the hash the base manifest recorded for it. Only `ci.yml` is in the manifest (it is in the replace set, `install.sh:196`), so for the other two only the template hash counts. |
| Changed Rust-only file | Any other plain file, or a link, at one of those paths. Kept and reported by name. |
| Removal offer | During an upgrade of a project whose recorded stack is not Rust: the list of unchanged Rust-only files, then one question. Only `y` or `yes` (any case, surrounding spaces trimmed) means yes, and a yes covers the whole list. |

## Tiers and the APIs between them

There is no server, client or network. The tiers are layers inside each script.

1. Input: command-line flags, stdin answers (bash `read`), answer parameters (PowerShell `-Stack`, `-CommitAnswer`, and the new `-RemoveAnswer`).
2. Discovery (read-only): `setup_done`, file detection, the recorded stack.
3. Decision logic (pure functions over strings and hashes): `resolve_stack`, `is_rust_stack`, `is_rust_only`, `rust_only_class`.
4. Plan, check, ask, backup, apply: the existing upgrade pipeline (`upgrade_run`, `install.sh:580-592`; `Invoke-Upgrade`, `install.ps1:732-755`), with one added step for the removal offer.
5. Commit: the existing commit step (`install.sh:674-796`; `install.ps1:840` onwards), extended to stage removals.

### New and changed functions (bash name / PowerShell name)

| Function | Contract |
|---|---|
| `is_rust_stack` / `Test-RustStack` | `is_rust_stack "$s"` succeeds when `rust` is a whole word in `$s`, in any case. Pure. Replaces `[ "$stack" != "Rust" ]` (`install.sh:599`) and `$stack -ne 'Rust'` (`install.ps1:762`). Today these disagree: bash uses case-sensitive equality, PowerShell case-insensitive equality, and neither uses the word match the upgrade uses. |
| `is_rust_only` / `Test-RustOnly` | Succeeds for the three paths only, compared byte for byte. Pure. Replaces the inline lists at `install.sh:203`, `install.sh:600`, `install.ps1:486` and `install.ps1:762`. |
| `recorded_stack` / `Get-RecordedStack` | Prints the first `- Stack:` value in the Project section, outside code fences, with control characters removed. Extracted unchanged from `install.sh:87-95` and `install.ps1:204-217`. |
| `resolve_stack` / `Resolve-Stack` | On `--upgrade`, or on a set-up project without `--reconfigure`, the recorded stack wins. Otherwise the detected default goes into the Stack question. Sets `stack` and `stack_src` before the copy loop. |
| `ask_questions` / `Read-Answers` | The six questions move as a block from after the copy (`install.sh:625-633`, `install.ps1:786-801`) to before it. Writing the answers into `CLAUDE.md` stays after the copy, because the copy may create `CLAUDE.md` and sets `harness`. The order of piped stdin answers is unchanged, because the copy reads nothing from stdin. |
| `stack_rust` / `Test-StackRust` | Changed (Q1): when a recorded stack exists, `is_rust_stack` on it decides alone. The manifest and `cargo` fallbacks (`install.sh:190-191`, `install.ps1:466-468`) apply only when there is no recorded stack. |
| `rust_only_class` / `Get-RustOnlyClass` | For a path, prints `missing`, `link`, `unchanged` or `changed`. Pure, given the file, the template and the manifest. |
| `up_rust_only` / `Get-UpRustOnly` | Runs inside the upgrade plan only when the stack came from a recorded Stack line (Q2) and is not Rust. Walks the three paths in the fixed order and fills `rm_offer` (unchanged) and `rust_kept` (changed or link). A candidate with uncommitted git changes (`g status --porcelain` shows anything other than `??`) moves from `rm_offer` to `rust_kept` with that reason (Q5). `up_plan` keeps skipping these paths for its copy and replace logic, as today. |
| `up_offer` / `Read-RemoveAnswer` | Runs after `up_dirty` and before `up_backup`, and only when `rm_offer` is not empty. Prints the list, then one question (Q3), for example `Remove these 2 Rust-only files? They are unchanged from the template and this is not a Rust project (Stack: Bash, Python, jq). Copies go to the backup. [y/N]: `. When `ci.yml` is in the list, the line before the question says it holds the CI checks. On yes, `rm_yes` is all of `rm_offer`; otherwise it is empty. Bash: `read -r -p ... || true`, where EOF means no. PowerShell: `-RemoveAnswer` when bound (a test hook like `-CommitAnswer`), else `Read-Host` inside `try`, where a failure means no. |
| `up_remove` / `Remove-UpRustOnly` | Runs inside the applying window, after the backup. For each `rm_yes` path it checks again that the file is plain, not a link, has no parent link, and still has the hash that was checked. Then it removes the file (`rm -f --`, `Remove-Item -LiteralPath`) and adds it to `removed`. A path that fails the check is kept and reported. It never follows a link. |
| `up_report` / `Write-UpReport` | Adds `N removed (Rust only, unchanged)` to the summary and lists each removed path with its backup copy. Each kept changed path is listed as `kept <path> (Rust only, but you changed it)` or `kept <path> (Rust only, uncommitted changes)`, and each declined path as `kept <path> (you answered no)`. The "nothing changed" branch (`install.sh:590-591`, `install.ps1:749-754`) also prints kept and declined paths. |
| Commit step | Adds `removed` paths that git tracks to the commit list (Q4), with `is_upgraded` / `Test-Upgraded` true for them. After the commit, the existing check (`install.sh:783`, `install.ps1:967`) expects them to be absent from `HEAD`. Untracked removed paths stay out of the commit. |

### Stdin and non-terminal safety

- A plain install reads the six answers, then the commit answer, in the same order as today.
- An upgrade reads at most one removal line, then the commit answer. The existing test helper `up` (`tests/install_test.sh:322`) feeds `</dev/null`, so the offer gets EOF and every file is kept. Existing upgrade tests keep passing unchanged.
- No answer, EOF, a closed stdin or a non-interactive PowerShell host all mean keep (AC-4).
- The offer lists every file by path before the one question, so a yes is informed.

## Ports (traits) for platform, storage and scheduler

Bash and PowerShell have no traits, and this slice adds no external dependency. The existing seams stay the ports:

- Answer source: stdin (bash) and the answer parameters (PowerShell). Tests drive them with pipes and parameters.
- Version control: `g()` (`install.sh:102`) and `Invoke-Git` (`install.ps1:46`).
- Filesystem writes: `put_file` and `stage_tmp` (a temp file, then `mv -f`), `Put-Bytes` and `Move-IntoPlace`. Removal is a new kind of write and goes through `up_remove` only.
- Scheduler: none.

## Data stores and transaction boundaries

There is no database. The stores are files in the target project:

- `CLAUDE.md`, `## Project` section: holds the recorded stack. This slice only reads it, apart from the existing answer recording.
- `.claude/harness-base/manifest.sha256`: read to judge `ci.yml`. After a removal, `write_base` keeps the old `ci.yml` line, because the file is gone and `mf_hash` returns the old line (`install.sh:170`). That line records "removed by the owner", so if the stack later becomes Rust, an upgrade leaves `ci.yml` out and does not bring it back. The format does not change.
- `.harness-backup/<timestamp>/`: holds every removed file, so a removal can be undone by hand. `up_backup` (`install.sh:462-479`) also runs when `rm_yes` is not empty.

Transaction boundary, the same as today's upgrade: nothing is written up to and including the questions ("Nothing was changed" on any refusal). Backups are written before the first change. The writes (replace, add, remove, CLAUDE.md, base) run inside `applying=1`, so `up_exit` says where the backup is if the run stops part way.

Commit (Q4): a removed path that git tracks is committed with the upgrade's other changes, in the same packed commits. `git add -- ':(literal)path'` stages the deletion, and `weight` already counts deleted lines through `diff --numstat HEAD`. A removed path that git does not track is removed and not committed.

## Lifecycle state

Skipped. The removal offer is a single question with two outcomes inside one run. Nothing persists between runs apart from the manifest line, so a state enum would add nothing.

## Keeping bash and PowerShell in step

1. Same names: each bash function has a PowerShell twin in the table above. A PowerShell task copies the bash design from the task before it.
2. Same tests: every new check uses the same name in both suites, with the prefix `rust-only:`. A new suite, `tests/install_parity_test.sh` (T4), compares the sets of `rust-only:` check names in `tests/install_test.sh` and `tests/install.tests.ps1`, and fails on any difference. It is pure grep and runs in the Linux CI on every pull request.
3. Same output text: the user-facing lines (`skipped <path> (Rust only)`, the offer list and question, `removed`, the `kept` lines, the summary) are byte-equal, and the tests match them with the same patterns.
4. Pairing: each bash task is followed directly by its PowerShell twin, before the next bash task starts.
5. Proof before merge: T1 runs the PowerShell suite on Windows for every pull request that touches `install.ps1` or `tests/install.tests.ps1`, so T3, T6, T8 and T10 are proven on their own pull requests.

## How to run it

- App: n/a. These are command-line installers, with no app or demo deliverable, so the walking skeleton rule does not apply.
- Drive by hand: `printf 'demo\nx\nBash, Python, jq\n\n\n\n' | bash install.sh --no-commit <scratch-copy>`, then check that none of the three files exists.
- Proof: test output from `bash tests/run-all.sh` (the bash suites, including the `rust-only:` checks, the parity suite and the AC-8 factory-copy checks), and the log of the Windows pull-request job for `tests/install.tests.ps1` (T1). Each task report quotes the pass and fail counts.

## Slices in build order

One slice, S8. The owner approves the plan before T1. No open question is left.

Each task: red test first, then code, then `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` and the task's suite. New code files carry no comment lines. Edits to existing comment lines in `install.sh` and `install.ps1` must not raise their count against `scripts/comment-baseline.txt`. The full `bash tests/run-all.sh` runs at the end of the slice.

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T1 | Windows tests on pull requests (Q7). New workflow `.github/workflows/installer-windows-pr.yml`: `on: pull_request` with `paths: [install.ps1, tests/install.tests.ps1]`, `permissions: contents: read`, the same pinned `actions/checkout` SHA with `persist-credentials: false`, the same concurrency group pattern, and the two steps of the existing `windows` job (`pwsh -File tests/install.tests.ps1`, `powershell -File tests/install.tests.ps1`). It uses `pull_request`, not `pull_request_target`, so fork runs get no secrets. The existing `windows` job is not changed. No comment lines. Red/green: a check in `tests/ci_test.sh` asserts the trigger, both paths, the pinned SHA, `persist-credentials: false` and `contents: read`. It fails before the file exists. | `.github/workflows/installer-windows-pr.yml`, `tests/ci_test.sh` | ~40 | AC-6 (proof that the PowerShell coverage runs before merge) | n/a: CI configuration with no pure logic. The check asserts the fixed fields. |
| T2 | bash: add `is_rust_stack`, `is_rust_only`, `recorded_stack` and `resolve_stack`, and move `ask_questions` before the copy loop. A set-up project without `--reconfigure` uses the recorded stack for the copy. Tests: piped "Bash, Python, jq" into an empty folder writes none of the three files; piped Rust writes all three; "Rust + TypeScript" writes all three; the question header comes before "Copied N files" in the output; a set-up project with `- Stack: Go` and the three files missing does not get them on a plain re-run; `--reconfigure` answering Go does not copy them. | `install.sh`, `tests/install_test.sh` | ~150 | AC-1, AC-3, AC-6 | `is_rust_stack` agrees with the whole-word, any-case rule on generated inputs. Bash has no proptest, so a seeded loop of about 200 cases builds strings from `rust` in random case, with random word and non-word neighbours. `is_rust_only` is true for exactly three strings. The copy never writes a Rust-only path when `is_rust_stack` is false. |
| T3 | PowerShell twin of T2: `Test-RustStack`, `Test-RustOnly`, `Get-RecordedStack` and `Resolve-Stack`, with `Read-Answers` before the copy. Same tests, same names. | `install.ps1`, `tests/install.tests.ps1` | ~150 | AC-2, AC-3, AC-6 | The same properties as T2, with a seeded generated loop in the PowerShell suite. |
| T4 | Parity check: `tests/install_parity_test.sh` compares the `rust-only:` check names in both suites, and `install_parity` is added to the explicit list in `tests/run-all.sh:4-6`. Red first: add a name to one suite only. | `tests/install_parity_test.sh`, `tests/run-all.sh` | ~40 | AC-6 | The two name sets are equal. Order does not matter. |
| T5 | bash: `stack_rust` per Q1, `rust_only_class`, and `up_rust_only` including the Q5 rule. Changed files are reported by name (AC-5). No removal yet: unchanged files are reported as `skipped <path> (Rust only)`, as today. Rewrite the two checks that pin the old fallbacks (`tests/install_test.sh:683-686`) so they run with no Stack line. Tests: a Go stack with a base whose manifest records `ci.yml` is treated as non-Rust; a changed `deny.toml` is reported as `kept deny.toml (Rust only, but you changed it)` and left untouched; a link at `ci.yml` is kept and reported; an unchanged file with uncommitted git changes is reported as `kept ... (Rust only, uncommitted changes)` and the upgrade still finishes; with no Stack line there is no classification and no offer (Q2). | `install.sh`, `tests/install_test.sh` | ~180 | AC-5, AC-6 | `rust_only_class` is `unchanged` only when the hash equals the template's or the manifest's. Any one-byte change makes it `changed`. It never reads through a link. |
| T6 | PowerShell twin of T5, including the matching rewrite of `tests/install.tests.ps1:434-437`. | `install.ps1`, `tests/install.tests.ps1` | ~180 | AC-5, AC-6 | Same as T5. |
| T7 | bash: `up_offer` (one question for the list), `up_remove`, backup of removed files, report lines. Tests (with `--no-commit`): with two unchanged files, the output lists both paths before a single question; "y" removes both and their copies are in the backup; "Y", "yes" and " YES " remove all; "n", "maybe", an empty line and EOF keep all and report each as `kept ... (you answered no)`; a file swapped for a link between the question and the removal is kept while the others are removed; with one unchanged and one changed file, only the unchanged one is listed and removed; a Rust stack gets no offer; the existing `up` helper (`</dev/null`) removes nothing; exactly one stdin line is read for the offer (the next line reaches the commit question). | `install.sh`, `tests/install_test.sh` | ~200 | AC-4, AC-6 | Never removes without a yes. A yes removes exactly the listed files and nothing else. Never removes a `changed` or `link` file. Every removed file has a byte-equal copy in the backup. A removal happens only after the backup exists. |
| T8 | PowerShell twin of T7, with the new `-RemoveAnswer` parameter (one answer for the one question). | `install.ps1`, `tests/install.tests.ps1` | ~200 | AC-4, AC-6 | Same as T7. |
| T9 | bash: the commit step stages and commits tracked removed paths with the other upgrade changes (Q4). The check after the commit expects them gone from `HEAD`, and untracked removed paths stay out of the commit. Tests in a git repo: answers "y" then "y", after which `HEAD` lacks the files and the commits hold only the expected paths; removing an untracked file does not break the commit; with `--no-commit`, the removal happens and nothing is staged. | `install.sh`, `tests/install_test.sh` | ~120 | AC-4, AC-6 | The commits hold exactly the written paths plus the tracked removed paths. Nothing else is staged. |
| T10 | PowerShell twin of T9. | `install.ps1`, `tests/install.tests.ps1` | ~120 | AC-4, AC-6 | Same as T9. |
| T11 | AC-8 proof in the bash suite (Q6): copy the factory with `git -C "$ROOT" archive HEAD`. (a) Remove the installed harness (`CLAUDE.md`, `.claude/`, `.github/scripts/`), run a fresh install with piped answers including "Bash, Python, jq", and none of the three files appears. (b) Keep the copy as it is (set up, `- Stack: Bash, Python, jq`), do a plain re-run, and none appears. | `tests/install_test.sh` | ~50 | AC-8, AC-3 | n/a: an end-to-end check with no new pure logic. |
| T12 | Docs: `README.md:47` and `docs/installer.md:7,17` name all three files, say the stack is asked before the copy, and describe the upgrade offer (one question for the listed unchanged files, yes only, backup, committed with the upgrade, changed or uncommitted files kept and named, no offer without a Stack line). Update the header comments at `install.sh:26` and `install.ps1:20` in place, without adding comment lines. Mention the pull-request Windows job in the README "Tests:" line (`README.md:58`). Add a check in `tests/install_test.sh` that the README line names `deny.toml`. | `README.md`, `docs/installer.md`, `install.sh`, `install.ps1`, `tests/install_test.sh` | ~40 | AC-7 | n/a: documentation. |

Checked at the end of S8: AC-1 (T2), AC-2 (T3), AC-3 (T2, T3, T11), AC-4 (T7 to T10), AC-5 (T5, T6), AC-6 (T1 to T10), AC-7 (T12), AC-8 (T11). Slice proof: the `bash tests/run-all.sh` summary, plus the Windows pull-request job log for `tests/install.tests.ps1` from T1.

Dependencies: T1 goes first, so every later PowerShell task is proven on its own pull request. T5 and T6 need T2 and T3. T7 and T8 need T5 and T6. T9 and T10 need T7 and T8. T11 needs T2. T12 goes last.

## CI and deploy

- CI: `.github/workflows/test.yml` keeps running the bash suites on every pull request (now including `install_parity_test.sh`, added to `tests/run-all.sh` in T4), and the PowerShell suite on Windows on pushes to main. T1 adds `.github/workflows/installer-windows-pr.yml`, which runs the PowerShell suite on Windows for pull requests that touch `install.ps1` or `tests/install.tests.ps1`. A pull request that changes only `template/` or `install.sh` does not trigger it. Those are covered after merge, as today.
- Deploy: none. The installers are used from a checkout of this repo.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| New paid services | none | The design adds no service or dependency. |
| GitHub Actions minutes for the existing jobs | unknown | Not checked. No price or limit is stated here. |
| Extra Windows minutes from T1 | unknown | Not checked. The comment at `.github/workflows/test.yml:49-50` says Windows minutes cost more than Linux, but gives no figure. |
| Model tokens to build the slice | unknown | Not measured. |

## OPEN QUESTIONS

none
