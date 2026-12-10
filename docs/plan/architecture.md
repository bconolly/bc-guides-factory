# Architecture: slice 8, stack first and Rust-only files

Written on 10/12/2026 from `docs/plan/intent.md` and `docs/plan/ux.md` (AC-1 to AC-8). Line numbers refer to the files as read on that date. `docs/plan/existing-code.md` is used as data only.

## Summary

Both installers decide the stack before they copy anything. One shared rule (a predicate in each installer) says whether a stack is Rust, and one shared list says which files are Rust-only. On `--upgrade` (`-Upgrade`) in a non-Rust project, each Rust-only file that is unchanged is offered for removal, one question per file, and is removed only on an explicit yes, after a backup. A Rust-only file the owner changed is kept and named in the report. The README and `docs/installer.md` are corrected.

## Domains and their language

One domain: installing and upgrading the harness in a target project. No events (one domain).

| Term | Meaning |
|---|---|
| Stack | The owner's answer to the Stack question, recorded as the `- Stack:` line in the `## Project` section of `CLAUDE.md` (outside code fences). |
| Recorded stack | The `- Stack:` line read from a set-up project. An owner-confirmed answer. |
| Rust stack | A stack in which `rust` appears as a whole word, ignoring case (`Rust + TypeScript (Workers)` and `rust/Workers` are Rust, `Trustless Go` is not). This is the word match `stack_rust` already uses (`install.sh:189`, `install.ps1:465`). |
| Rust-only files | Exactly `rust-toolchain.toml`, `deny.toml`, `.github/workflows/ci.yml`, in that order. The set does not change (out of scope). |
| Unchanged Rust-only file | A plain file (not a link, no parent folder is a link) whose sha256 equals the current template's, or equals the hash the base manifest recorded for it. Only `ci.yml` is in the manifest (it is in the replace set, `install.sh:196`), so for the other two only the template hash counts. |
| Changed Rust-only file | Any other plain file at one of those paths. Kept and reported. |
| Removal offer | A question per unchanged Rust-only file during an upgrade of a non-Rust project. Only `y` or `yes` (any case, surrounding spaces trimmed) means yes. |

## Tiers and the APIs between them

There is no server, client or network. The tiers are layers inside each script.

1. Input: command-line flags, stdin answers (bash `read`), answer parameters (PowerShell `-Stack`, `-CommitAnswer`, and the new `-RemoveAnswer`).
2. Discovery (read-only): `setup_done`, file detection, the recorded stack.
3. Decision logic (pure functions over strings and hashes): `resolve_stack`, `is_rust_stack`, `is_rust_only`, `rust_only_class`.
4. Plan, check, backup, apply: the existing upgrade pipeline (`upgrade_run`, `install.sh:580-592`; `Invoke-Upgrade`, `install.ps1:732-755`), extended with one step for the removal offer.
5. Commit: the existing commit step (`install.sh:674-796`; `install.ps1:840-` ), extended to stage removals.

### New and changed functions (bash name / PowerShell name)

| Function | Contract |
|---|---|
| `is_rust_stack` / `Test-RustStack` | `is_rust_stack "<stack>"` succeeds when `rust` is a whole word, ignoring case. Pure. Replaces `[ "$stack" != "Rust" ]` (`install.sh:599`) and `$stack -ne 'Rust'` (`install.ps1:762`), which disagree today (bash is case-sensitive equality, PowerShell is case-insensitive equality, neither is the word match the upgrade uses). |
| `is_rust_only` / `Test-RustOnly` | Succeeds for the three paths only, compared byte for byte. Pure. Replaces the inline lists at `install.sh:203`, `install.sh:600`, `install.ps1:486`, `install.ps1:762`. |
| `recorded_stack` / `Get-RecordedStack` | Prints the first `- Stack:` value in the Project section, outside code fences, control characters removed. Extracted unchanged from `install.sh:87-95` and `install.ps1:204-217`. |
| `resolve_stack` / `Resolve-Stack` | Order: on `--upgrade`, or on a set-up project without `--reconfigure`, the recorded stack wins; else the detected default goes into the Stack question. Sets `stack` and `stack_src` before the copy loop. |
| `ask_questions` / `Read-Answers` | The six questions, moved as a block from after the copy (`install.sh:625-633`, `install.ps1:786-801`) to before it. Recording the answers in `CLAUDE.md` stays after the copy, because the copy may create `CLAUDE.md` and sets `harness`. The stdin order the tests pipe is unchanged, because the copy reads no stdin. |
| `stack_rust` / `Test-StackRust` | Changed (subject to OPEN QUESTION Q1): when a recorded stack exists, `is_rust_stack` on it decides alone. The manifest and `cargo` fallbacks (`install.sh:190-191`, `install.ps1:466-468`) apply only when there is no recorded stack. Without this, every non-Rust project installed by the faulty installer counts as Rust, because its manifest records `ci.yml`, and AC-4 can never happen. This factory is one: its manifest lists `ci.yml` (`.claude/harness-base/manifest.sha256:52`). |
| `rust_only_class` / `Get-RustOnlyClass` | For a path, prints `missing`, `link`, `unchanged` or `changed`. Pure given the file, the template and the manifest. |
| `up_rust_only` / `Get-UpRustOnly` | Runs inside the upgrade plan for a non-Rust stack only, and only when the stack came from a recorded Stack line (Q2). Walks the three paths in the fixed order and fills `rm_offer` (unchanged) and `rust_kept` (changed or link). `up_plan` keeps skipping these paths for the copy and replace logic, as today. |
| `up_offer` / `Read-RemoveAnswers` | After `up_dirty` and before `up_backup`. One question per `rm_offer` path, in the fixed order. Fills `rm_yes`. Bash: `read -r -p ... || true`; at EOF or on any answer other than yes the file is kept. PowerShell: `-RemoveAnswer` when bound (one answer for every offer, a test hook like `-CommitAnswer`), else `Read-Host` inside `try`, where a failure means no. |
| `up_remove` / `Remove-UpRustOnly` | Inside the applying window, after the backup. For each `rm_yes` path, checks again that it is a plain file, not a link, with no parent link, and still has the hash that was checked. Then it removes it (`rm -f --`, `Remove-Item -LiteralPath`) and adds it to `removed`. A path that fails the check is kept and reported. Never follows a link. |
| `up_report` / `Write-UpReport` | Adds `N removed (Rust only, unchanged)` to the summary, lists each removed path with its backup copy, lists each kept changed path as `kept <path> (Rust only, but you changed it)`, and each declined path as `kept <path> (you answered no)`. The "nothing changed" branch (`install.sh:590-591`, `install.ps1:749-754`) also prints kept and declined paths. |

### Stdin and non-terminal safety

- A plain install reads the six answers, then the commit answer, the same order as today.
- An upgrade reads one line per removal offer, then the commit answer. The existing test helper `up` (`tests/install_test.sh:322`) feeds `</dev/null`, so every offer gets EOF and every file is kept. Existing upgrade tests keep passing unchanged.
- No answer, EOF, a closed stdin or a non-interactive PowerShell host all mean keep. This is what AC-4 says ("Any other answer, or no answer, keeps the file").
- The question text names the file and, for `ci.yml`, says it holds the CI checks, so a yes is informed.

## Ports (traits) for platform, storage and scheduler

Bash and PowerShell have no traits, and this slice adds no new external dependency. The existing seams stay the ports:

- Answer source: stdin (bash) and the answer parameters (PowerShell). Tests drive them with pipes and parameters.
- Version control: `g()` (`install.sh:102`) and `Invoke-Git` (`install.ps1:46`).
- Filesystem writes: `put_file` and `stage_tmp` (temp file plus `mv -f`), `Put-Bytes` and `Move-IntoPlace`. A removal is a new write kind and goes through `up_remove` only.
- Scheduler: none.

## Data stores and transaction boundaries

No database. The stores are files in the target project:

- `CLAUDE.md` `## Project` section: the recorded stack. Read only in this slice, except for the existing answer recording.
- `.claude/harness-base/manifest.sha256`: read to judge `ci.yml`. After a removal, `write_base` keeps the old `ci.yml` line, because the file is gone and `mf_hash` returns the old line (`install.sh:170`). That records "removed by the owner", so if the stack later becomes Rust, an upgrade leaves it out and does not bring it back. No format change.
- `.harness-backup/<timestamp>/`: holds every removed file, so a removal can be undone by hand. `up_backup` (`install.sh:462-479`) also runs when `rm_yes` is not empty.

Transaction boundary, the same as today's upgrade: everything up to and including the questions writes nothing ("Nothing was changed" on any refusal). Backups are written before the first change. The writes (replace, add, remove, CLAUDE.md, base) run inside `applying=1`, so `up_exit` reports where the backup is if the run stops part way. A removal candidate that has uncommitted changes in git is not offered: it is reported as kept and does not block the rest of the upgrade (Q5).

Commit: a removed path that git tracks is committed with the other upgrade changes. `git add -- ':(literal)path'` stages a deletion, and `weight` already counts deleted lines through `diff --numstat HEAD`. The check after the commit (`install.sh:783`, `install.ps1:967`) is inverted for removed paths: they must be absent from `HEAD`. A removed path git does not track is removed and not committed. Q4 asks whether removals are committed at all.

## Lifecycle state

Skipped. A removal offer is a single question with two outcomes inside one run. Nothing persists between runs apart from the manifest line, so a state enum would add nothing.

## Keeping bash and PowerShell in step

1. Same names: each bash function has a PowerShell twin in the table above. A PowerShell task copies the bash design from the task before it.
2. Same tests: every new check uses the same name in both suites, with the prefix `rust-only:`. New suite `tests/install_parity_test.sh` (T3) compares the set of `rust-only:` check names in `tests/install_test.sh` and `tests/install.tests.ps1`, and fails on any difference. It is pure grep, so it runs in the Linux CI on every pull request, even though the PowerShell suite runs only on pushes to main (`.github/workflows/test.yml:48-63`).
3. Same output text: the user-facing lines (`skipped <path> (Rust only)`, `removed`, `kept ... (Rust only, but you changed it)`, the summary) are byte-equal, and the tests match them with the same patterns.
4. Pairing: each bash task is followed directly by its PowerShell task, before the next bash task starts.
5. Known gap: the PowerShell suite cannot run on the Linux developer machine unless `pwsh` is installed there (unknown). Q7 asks whether to run the Windows job on pull requests that touch the installer.

## How to run it

- App: n/a. These are command-line installers with no app or demo deliverable, so the walking skeleton rule is exempt.
- Drive by hand: `printf 'demo\nx\nBash, Python, jq\n\n\n\n' | bash install.sh --no-commit <scratch-copy>` and check that none of the three files exists.
- Proof: test output from `bash tests/run-all.sh` (bash suites, including `rust-only:` checks and the AC-8 factory-copy check) and `pwsh -File tests/install.tests.ps1` (Windows CI log on main, or local if `pwsh` exists). Each task report quotes the pass and fail counts.

## Slices in build order

One slice, S8. The owner approves the plan before T1.

Each task: red test first, then code, then `bash scripts/comment-ratchet.sh && bash template/.github/scripts/check-hidden-unicode.sh` and the task's suite. New code files carry no comment lines. Edits to existing comment lines in `install.sh` and `install.ps1` must not raise their count against `scripts/comment-baseline.txt`. The full `bash tests/run-all.sh` runs at the end of the slice.

| Task | What | Files | Est. lines | AC | Properties |
|---|---|---|---|---|---|
| T1 | bash: add `is_rust_stack`, `is_rust_only`, `recorded_stack`, `resolve_stack`, and move `ask_questions` before the copy loop. A set-up project without `--reconfigure` uses the recorded stack for the copy. Tests: piped "Bash, Python, jq" into an empty folder writes none of the three files; piped Rust writes all three; "Rust + TypeScript" writes all three; the question header comes before "Copied N files" in the output; a set-up project with `- Stack: Go` and the three files missing does not get them on a plain re-run; `--reconfigure` answering Go does not copy them. | `install.sh`, `tests/install_test.sh` | ~150 | AC-1, AC-3, AC-6 | `is_rust_stack` agrees with the whole-word, case-blind rule on generated inputs (a seeded loop builds strings from `rust` in random case with random word and non-word neighbours, about 200 cases, since bash has no proptest). `is_rust_only` is true for exactly three strings. The copy never writes a Rust-only path when `is_rust_stack` is false. |
| T2 | PowerShell twin of T1: `Test-RustStack`, `Test-RustOnly`, `Get-RecordedStack`, `Resolve-Stack`, `Read-Answers` before the copy. Same tests, same names. | `install.ps1`, `tests/install.tests.ps1` | ~150 | AC-2, AC-3, AC-6 | The same properties as T1 (a seeded generated loop in the PowerShell suite). |
| T3 | Parity check: `tests/install_parity_test.sh` compares the `rust-only:` check names in both suites, and `install_parity` is added to the explicit list in `tests/run-all.sh:4-6`. Red first: add one name to one suite only. | `tests/install_parity_test.sh`, `tests/run-all.sh` | ~40 | AC-6 | The name sets are equal. Order does not matter. |
| T4 | bash: `stack_rust` per Q1, `rust_only_class`, `up_rust_only`. Report changed Rust-only files by name (AC-5). No removal yet: unchanged ones are reported as `skipped <path> (Rust only)` as today. Rewrite the two checks that pin the old fallbacks (`tests/install_test.sh:683-686`) so they run with no Stack line. Tests: Go stack with a base whose manifest records `ci.yml` treats the project as non-Rust; a changed `deny.toml` is reported as `kept deny.toml (Rust only, but you changed it)` and is untouched; a link at `ci.yml` is kept and reported; no Stack line means no classification (Q2). | `install.sh`, `tests/install_test.sh` | ~160 | AC-5, AC-6 | `rust_only_class` is `unchanged` only when the hash equals the template's or the manifest's. Any one-byte change makes it `changed`. It never reads through a link. |
| T5 | PowerShell twin of T4, including the matching rewrite of `tests/install.tests.ps1:434-437`. | `install.ps1`, `tests/install.tests.ps1` | ~160 | AC-5, AC-6 | Same as T4. |
| T6 | bash: `up_offer`, `up_remove`, backup of removed files, a candidate with uncommitted git changes is not offered (Q5), report lines. Tests (with `--no-commit`): "y" removes an unchanged `rust-toolchain.toml` and its copy is in the backup; "Y", "yes" and " YES " remove; "n", "maybe", an empty line and EOF keep; three candidates get three questions in the fixed order (answers "y\nn\ny" remove the first and third); a file swapped for a link between the question and the removal is kept; a Rust stack gets no offer; the existing `up` helper (`</dev/null`) removes nothing. | `install.sh`, `tests/install_test.sh` | ~200 | AC-4, AC-6 | Never removes without a yes. Never removes a `changed` or `link` file. Every removed file has a byte-equal copy in the backup. A removal happens only after the backup exists. |
| T7 | PowerShell twin of T6, with the new `-RemoveAnswer` parameter. | `install.ps1`, `tests/install.tests.ps1` | ~200 | AC-4, AC-6 | Same as T6. |
| T8 | bash: the commit step stages and commits tracked removed paths, the check after the commit expects them gone from `HEAD`, and untracked removed paths are left out of the commit. Tests in a git repo: after "y" and the commit answer, `HEAD` lacks the file and the commit holds only the expected paths; the removal of an untracked file does not break the commit. | `install.sh`, `tests/install_test.sh` | ~120 | AC-4, AC-6 | The commit holds exactly the written paths plus the tracked removed paths. Nothing else is staged. |
| T9 | PowerShell twin of T8. | `install.ps1`, `tests/install.tests.ps1` | ~120 | AC-4, AC-6 | Same as T8. |
| T10 | AC-8 proof in the bash suite: copy the factory with `git -C "$ROOT" archive HEAD`. (a) Remove the installed harness (`CLAUDE.md`, `.claude/`, `.github/scripts/`), install with piped "Bash, Python, jq", and none of the three files appears. (b) Keep the copy as it is (set up, `- Stack: Bash, Python, jq`), do a plain re-run, and none appears (Q6). | `tests/install_test.sh` | ~50 | AC-8, AC-3 | n/a: an end-to-end check with no new pure logic. |
| T11 | Docs: `README.md:47` and `docs/installer.md:7,17` name all three files, say the stack is asked before the copy, and describe the upgrade offer (per file, yes only, backup, changed files kept and named). Update the header comments of `install.sh:26` and `install.ps1:20` in place, without adding comment lines. A check in `tests/install_test.sh` that the README line names `deny.toml`. | `README.md`, `docs/installer.md`, `install.sh`, `install.ps1`, `tests/install_test.sh` | ~40 | AC-7 | n/a: documentation. |

Checked at the end of S8: AC-1 (T1), AC-2 (T2), AC-3 (T1, T2, T10), AC-4 (T6 to T9), AC-5 (T4, T5), AC-6 (T1 to T9), AC-7 (T11), AC-8 (T10). Slice proof: the `bash tests/run-all.sh` summary, plus the Windows run of `tests/install.tests.ps1` (see Q7 for when it runs).

Dependencies: T4 and T5 rest on Q1 and Q2. T6 and T7 rest on Q3 and Q5. T8 and T9 rest on Q4. T10 rests on Q6. The owner answers these before T4 starts. T1 to T3 rest on no open question.

## CI and deploy

- CI: unchanged by default. `.github/workflows/test.yml` runs the bash suites (now including `install_parity_test.sh`, which T3 adds to the explicit list in `tests/run-all.sh`) on every pull request, and the PowerShell suite on Windows on pushes to main. Q7 proposes adding a pull-request trigger, filtered to installer paths.
- Deploy: none. The installers are used from a checkout of this repo.

## Cost estimate

| Item | Figure | Source |
|---|---|---|
| New paid services | none | This design adds no service or dependency. |
| GitHub Actions minutes for the existing jobs | unknown | Not checked. No price or limit is stated here. |
| Extra minutes if Q7 adds a Windows job on pull requests | unknown | Not checked. |
| Model tokens to build the slice | unknown | Not measured. |

## OPEN QUESTIONS

Each one is also on `docs/plan/decisions/architecture.html`, with the case for and against.

- Q1 (blocks T4, T5): when a `- Stack:` line is recorded, should it decide alone, so that the "manifest records ci.yml" and "ci.yml runs cargo" fallbacks apply only when there is no Stack line? Suggested: yes. Without it, AC-4 cannot happen for any project the faulty installer gave `ci.yml`, this factory included. The cost: four existing checks change (`tests/install_test.sh:683-686`, `tests/install.tests.ps1:434-437`), and a project whose Stack line leaves out Rust but really uses the Rust `ci.yml` gets it offered for removal. It is removed only on a yes.
- Q2 (blocks T4, T5): `--upgrade` with no recorded Stack line. (a) Detect as today, and make no removal offer, because no confirmed answer exists. Suggested. (b) Ask the Stack question during the upgrade. (c) Detect and offer.
- Q3 (blocks T6, T7): one question per file (suggested, as AC-4 says "each"), or one question for the whole list.
- Q4 (blocks T8, T9): commit tracked removals with the other upgrade changes (suggested), or leave them as deletions the owner commits by hand.
- Q5 (blocks T6, T7): a removal candidate with uncommitted git changes. Leave it out of the offer and report it as kept (suggested), or refuse the whole upgrade as for replaced files.
- Q6 (blocks T10): AC-8, "a fresh install into a copy of this factory". The copy is already set up, so the questions would be skipped. Check both a copy with the installed harness removed (questions asked) and the set-up copy (recorded stack used). Suggested: both.
- Q7 (CI, not blocking): run the Windows PowerShell job on pull requests that change `install.ps1` or `tests/install.tests.ps1`? Suggested: yes, so T2, T5, T7 and T9 are proven before merge. The minutes it costs are unknown.

Decided, not open: no answer, EOF or a non-interactive host keeps the file (AC-4 says so). The no-manifest default stack stays Rust, because better detection is out of scope (`docs/plan/intent.md`). So a piped install that accepts every default in an unrecognised project still gets the three files, as the owner's own answer decides.
