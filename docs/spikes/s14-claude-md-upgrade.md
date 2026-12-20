# S14-T1 spike: what `--upgrade` does with a CLAUDE.md line the new template drops

Question (decision D-5): when the slimmed template drops a line, does the upgrade tell the owner the line is still there?

## Merge rules quoted from `install.sh`
Lines 21-24: "A line the template reworded is replaced in place only when it is a byte-equal copy of the base line and the template line takes its place in the same stretch of the section; otherwise your line stays, the new one is added and a note says the template no longer has the old one. Nothing else of yours is edited or removed."
Lines 350-356: "never removing or editing an owner line, except one unchanged copy of a base line that the new template rewords".

## Run (fake data only, in a `mktemp -d` folder, nothing pushed)
1. New git project with one fake README. `install.sh --commit .` from this repo (10 commits, Stack: Rust).
2. Copy of this repo with one line removed from `template/CLAUDE.md`: `- Show proof at each step: test summaries, and screenshots for UI.`
3. In the project, `install.sh --upgrade --no-commit .` using that copy (run with `CLAUDECODE` unset, as the script requires).

Output of `install.sh --upgrade` (exit code 0):
```
Looking at /tmp/tmp.9KtOqRlw8K/proj
  Stack: Rust (from the Project section of CLAUDE.md)
  Also found: git CI
  note: the template no longer has: - Show proof at each step: test summaries, and screenshots for UI. (you still have it)
  wrote .claude/harness-base/CLAUDE.md
Upgrade: 0 replaced, 0 added, 77 unchanged.
```
The sandbox warning and the closing "Done." lines are omitted here.

## Result for the dropped line
- Kept: `grep -c "Show proof at each step" CLAUDE.md` gives 1 after the upgrade.
- Noted: the line above, printed once.
- Only `.claude/harness-base/CLAUDE.md` changed (the new base); `CLAUDE.md` was untouched.

## PowerShell
`pwsh` is not installed in this environment, so `install.ps1 -Upgrade` was not run. It was not paired. Its source builds the same note text (`install.ps1:390-391`: "the template no longer has: $x (you still have it)"), but that is a reading of the code, not a run. A run on a machine with `pwsh` is still needed before S14-T4's paired check.

## Conclusion
`install.sh --upgrade` prints a note for a dropped line and keeps the line, so D-5 ("you delete them by hand") holds for bash. Not confirmed for PowerShell by a run.
