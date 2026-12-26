# The 41 older rows, sorted

Checked on 25/12/2026 against the current checkout (main at `327cbc32` plus the FEAT-dry plan). "Fixed" means the named task is `done` in `docs/plan/archive/root-20261225/progress.md` and the current code shows the fix. On 26/12/2026 the 23 fixed rows were marked in `docs/plan/deferred.md` and the S2 and S3 rows were named in `docs/plan/backlog.md`. The owner closed the unknown row the same day.

| Verdict | Rows |
|---|---|
| fixed | 23 |
| still true | 17 (6 for FEAT-tidy, 6 for S2, 5 for S3) |
| no longer applies | 0 |
| unknown | 1 |
| **Total** | **41** |

| Id | What it says | Verdict | Evidence | Recommendation |
|---|---|---|---|---|
| T1-sec-2 | Windows runner label moves | fixed, S8.1-T6 | `.github/workflows/installer-windows-pr.yml:12` and `.github/workflows/test.yml:104` say `windows-2025` | Close as fixed in S8.1-T6 |
| T3-code-2 | install.sh finds the Project section twice | fixed, S8.1-T3 | One helper, `install.sh:53`, called at `:60` and `:87` | Close as fixed in S8.1-T3 |
| T3-sec-1 | `Ask` strips too few characters | fixed, S8.1-T4 | `install.ps1:892` ends with `StripCtlNl`; property at `tests/install.tests.ps1:1171` | Close as fixed in S8.1-T4 |
| T3-sec-3 | A Stack line of control characters becomes an empty stack | fixed, S8.1-T4 | `install.ps1:264-270` strips first, then falls back to detection; tests at `tests/install.tests.ps1:506-515` | Close as fixed in S8.1-T4 |
| T3-sec-4 | STRIDE row cites a test by line number | fixed, S8.1-T4 | `docs/plan/security.md:44` names the tests; the `install_test.sh:816` text is gone | Close as fixed in S8.1-T4 |
| T4-code-2 | Name extraction stops at a quote | fixed, S8.1-T2 | `tests/install_parity_test.sh:11` `names()` handles quotes, with checks for an apostrophe, a double quote and a doubled quote | Close as fixed in S8.1-T2 |
| T5-sec-6 | "Not a repo" and "git refused" look the same | fixed, S8.1-T3 | `install.sh:115` `git_refused` looks for a `.git` above; `install.sh:322-327` refuses; check at `tests/install_test.sh:639-641` | Close as fixed in S8.1-T3 |
| T1.3-sec-5 | lock-files.txt is a skip list with no guard | fixed, S8.1-T5 | `tests/harness_guard_test.sh:8` and the checks at `:465-469` and `:744-746`: a change needs a row | Close as fixed in S8.1-T5. The blocking duplicate check (T2.2, T2.4) has no row in the progress record, so that half of the row's condition never arose |
| T8-code-1 | Removal properties use a fixed seed that cannot be set | fixed, S8.1-T2 (PowerShell) and S1-fix6 (Bash) | `tests/install.tests.ps1:7`, `tests/_seed.sh:1`, `tests/install_test.sh:1114`: the seed can be set and is printed | Close as fixed in S8.1-T2. CI still uses the default seed; row S50-T1-code-2 carries that |
| S1-fix7-code-6 | Root check-commit-size.sh has its own lock list | fixed, S8.2-T3 | `.github/scripts/check-commit-size.sh:5` runs the template's script | Close as fixed in S8.2-T3 |
| T11-sec-1 | A failed mktemp can reach `rm -rf` with an empty path | fixed, S8.1-T2 | `tests/install_test.sh:12` stops the run; check at `:34` | Close as fixed in S8.1-T2 |
| T12-code-1 | README check passes without ci.yml in the skip list | fixed, S8.1-T5 | `tests/install_test.sh:1171-1180` matches the full phrase | Close as fixed in S8.1-T5 |
| T12-code-2 | Docs are wrong on which answers remove files | fixed, S8.1-T5 | `docs/installer.md:21` | Close as fixed in S8.1-T5 |
| T12-code-3 | "Edit ci.yml" is said for every stack | fixed, S8.1-T5 | `docs/installer.md:7`, `README.md:57` | Close as fixed in S8.1-T5 |
| T12-sec-1 | PowerShell removal checks never run in CI | fixed, S8.1-T6 | `.github/workflows/test.yml:90-99`, the `pwsh` job on Ubuntu. Run 51862513341: that job ended "336 passed, 0 failed" | Close as fixed in S8.1-T6 |
| T12-sec-2 | No test of a non-interactive PowerShell host | fixed, S8.1-T4 | `tests/install.tests.ps1:515-521` runs a `-NonInteractive` host | Close as fixed in S8.1-T4. The check takes the redirected-input path, not the one where Read-Host throws; its own name says so |
| S8.1-T1-code-1 | Spike does not name the pwsh version | fixed, S8.1-T6 | `docs/spikes/s8.1-runners.md:52` names 7.4.6 and 7.6.10. The Linux job passes (run 51862513341); the log lines I read do not show its version | Close as fixed in S8.1-T6 |
| S8.1-T1-sec-1 | No time limit on the pwsh and Windows jobs | fixed, S8.1-T6 | `.github/workflows/test.yml:92,105`, `.github/workflows/installer-windows-pr.yml:13` | Close as fixed in S8.1-T6 |
| S8.1-T1-sec-2 | PowerShell telemetry is on in CI | fixed, S8.1-T6 | `.github/workflows/test.yml:94,111`, `.github/workflows/installer-windows-pr.yml:19` | Close as fixed in S8.1-T6 |
| S8.1-T1-sec-3 | Use the runner's own pwsh | fixed, S8.1-T6 | `.github/workflows/test.yml:90-99` has no download step | Close as fixed in S8.1-T6 |
| S8.1-T1-sec-4 | windows-2025 is a label, not a fixed image | fixed, S8.1-T6 | `docs/spikes/s8.1-runners.md:57` says so | Close as fixed in S8.1-T6 |
| S8.1-T3-code-1 | A "kept" check that cannot fail | fixed, S8.1-T4 | `tests/install_test.sh:642-644` uses a Go stack and a broken parent `.git/HEAD`; twin at `tests/install.tests.ps1:888-889` | Close as fixed in S8.1-T4 |
| S1-T2-sec-10 | A direct database edit can reset the turn count | fixed, S1-T3 | `scripts/fsm/fsm.py:315` checks the chain before a write. I deleted history rows in a scratch database: the next `add` was refused, exit 1 | Close as fixed in S1-T3 |
| S1-T1-sec-4 | A list or object as `initial` gives a traceback | unknown | `scripts/fsm/lint.py:131` gives a clean error, exit 1, for a list, an object, null, a number and true (run). The first committed version (`e39789af`) does the same, so no task fixed it. Missing: the input the reviewer used | Closed by the owner on 26/12/2026 as not reproduced: "Yes, close it (Recommended)" |
| T1.10-sec-3 | A check that needs /tmp may fail to grade on a Mac | still true | `capabilities/_lib/grade-env.sh:4`, `capabilities/_lib/sandbox.sh:72`. `TMPDIR` points elsewhere, so only a check that names /tmp is hit. Not tried on a Mac; `capabilities/benchmark/RUN-GUIDE.md:12` says Mac grading is untested | FEAT-tidy-T7, one sentence in the guide |
| T1.10-sec-4 | The private /tmp has no size limit | still true | No limit in `grade-env.sh` or `sandbox.sh`. srt 0.0.83 and 0.0.84 pass no size to the mount (searched both packages) | FEAT-tidy-T7. Leave with a reason: srt would have to add it |
| S1-fix1-sec-3 | setup-ci.sh loosens a kernel setting for the whole runner | still true | `capabilities/active-security/project/.github/active-security/setup-ci.sh:15-17`; no guide mentions it | FEAT-tidy-T7, a warning for self-hosted runners |
| S1-fix2-sec-2 | srt does not start on Ubuntu 26.04 | still true in part | The cause is documented (`RUN-GUIDE.md:11`, `sandbox.sh:50`). Still pinned at 0.0.83 (`setup-ci.sh:4`), no canary. npm shows 0.0.84; I did not test it on 26.04 | FEAT-tidy-T7, note how to recheck |
| S1-fix4-code-2 | A proxy name in ARMATURE_PASS_ENV blocks replay | still true in part | `run-pilot.sh:85` now refuses early. `replay.sh:222` still stops the whole replay (`pass-env.sh:3-8`; ran the function with HTTPS_PROXY: refused) | FEAT-tidy-T7 |
| S1-fix7-code-5 | Nothing says `timeout` makes its own process group | still true | `capabilities/benchmark/replay.sh:343`; no match in `RUN-GUIDE.md` | FEAT-tidy-T7, in the guide |
| S1-T2-code-6 | Three lists of secret shapes | still true | `scripts/fsm/fsm.py:77`, `install.sh:822`, `install.ps1:987` | Stay with S2 |
| S1-T2-sec-3 | Same, from the security side | still true | As above | Stay with S2 |
| S1-T2-sec-9 | Recorded heads are never compared with the real HEAD | still true | No `rev-parse HEAD` comparison in `scripts/fsm/fsm.py` | Stay with S2 |
| S1-T5-code-7 | Import at turn 0 counts one ahead | still true | Ran it: a `built` row imported at turn 0 is asked for the owner's quote when it shows turn 2; at turn 1, when it shows turn 3. Counted in `fsm.py:373` | Stay with S2. It fails safe |
| S1-T5-sec-2 | Refusals print up to 60 characters of the file | still true | `scripts/fsm/fsm.py:855` and `:863` | Stay with S2 |
| S1-T5-sec-3 | The done-row rule has a second copy | still true | `scripts/fsm/fsm.py:840-845`. `tests/fsm_test.sh:551,561,578` run the real hook on accepted rows; the refused rows at `:614-616` test only the import | Stay with S2 |
| S1-T2-sec-5 | open_db can follow a swapped link | still true in part | Fixed: no-follow open, FIFO, regular file and mode 0600 (`fsm.py:237-264`). Left: SQLite opens by path after the check (`:282`), and parent folders are not checked | Stay with S3. Shorten the row to what is left |
| S1-T3-sec-2 | Replay does not re-run the guards | still true | `scripts/fsm/fsm.py:454-485` | Stay with S3 |
| S1-T3-sec-9 | trusted_schema is off only on the read-only connection | still true | `scripts/fsm/fsm.py:282-284` and `:696` | Stay with S3 |
| S1-T3-sec-10 | Rebuild accepts an empty export | still true | Ran it: a zero-byte export rebuilds to 0 rows, exit 0 | Stay with S3 |
| S1-T5-sec-4 | Replay accepts an imported done row with no proof | still true | `scripts/fsm/fsm.py:435-451`. Ran it: a forged done row with no verdicts was accepted | Stay with S3 |

## Where they go

- **FEAT-tidy, 6 rows:** T1.10-sec-3, T1.10-sec-4, S1-fix1-sec-3, S1-fix2-sec-2, S1-fix4-code-2, S1-fix7-code-5.
- **S2, 6 rows:** S1-T2-code-6, S1-T2-sec-3, S1-T2-sec-9, S1-T5-code-7, S1-T5-sec-2, S1-T5-sec-3.
- **S3, 5 rows:** S1-T2-sec-5, S1-T3-sec-2, S1-T3-sec-9, S1-T3-sec-10, S1-T5-sec-4.

Neither slice has task rows, so the ids are on its line in `docs/plan/backlog.md`.
