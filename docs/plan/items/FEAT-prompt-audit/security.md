# Security plan: fix the prompt audit findings (FEAT-prompt-audit)

Status: approved by the owner on 30/12/2026. No sign-in, role, secret, permission, hook, network call or dependency is added. Who may approve does not change.

## STRIDE table

| Boundary | Threat | Mitigation | Test or evidence | Status |
|---|---|---|---|---|
| `SKILL.md` to its companion file | Elevation of privilege: a session does not read the companion, so it skips an owner confirmation, a stop or the item marker rules | The condition that leads to the companion stays in `SKILL.md`; the pointer comes before the first step that needs it; the plan gate and Stop hooks do not change | T6, T7: AC-5, AC-6 | open (planned) |
| Moved commands to the shell | Tampering: a link check, id check or refusal is lost or changed in the move | The move is word for word and compared by byte with the base; the tests run the documented commands from the companion, linked folders and used ids included | T6, T7: AC-4, AC-6 | open (planned) |
| Changed tests to the gate | Tampering: a check for forbidden text passes because the text is now in the companion | Such checks read both files; no check on the protected gate list changes; both reviewers compare the old and new checks | T6, T7: AC-6 | open (planned) |
| Template to the root copy | Tampering: the harness this repo runs differs from the one reviewed | The owner copies the file; `cmp` proves it on this Mac, and a test in the Linux CI compares every skill and agent file by byte; reviewers run only after the copy | T2, T3, T6, T7: AC-7 | open (planned) |
| Reviewer description to the caller | Elevation of privilege: "once at the end of a slice" is read as leave to review less | The words name the approved plan's mark; the steps in `review-checks.md` and `review-scope.sh` do not change, and no mark still means per task | T3: AC-3, AC-6 | open (planned) |
| Owner's patch to the root `CLAUDE.md` | Tampering: a Never rule, or the line the installer looks for, is removed with the Rust rules | The patch names each line; its check looks for the installer's line and the test and lint commands; reviewers see the diff | T1: AC-1 | open (planned) |
