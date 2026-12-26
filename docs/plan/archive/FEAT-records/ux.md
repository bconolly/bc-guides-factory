# UX and acceptance criteria

Item `FEAT-records`. No screens.

- AC-1: `build-slice` says to call `techmarine` and the two reviewers in the foreground where the session allows it, so the turn does not end while the record is uncommitted.
- AC-2: Before every review turn, `build-slice` checks whether `progress.md` or `deferred.md` changed in the reviewed range. If so, it first stops for the owner if the change holds a row or quote the main session did not write. Then it takes them out of the range in one commit that holds nothing else, and keeps their current content uncommitted in the working tree. They are committed when the task is `done`.
- AC-3: A scripted test in a throwaway repository runs the command from the skill. Afterwards the reviewed range names neither file, both files on disk are byte for byte the same, and the task's other changes are still in the range. It covers a file that did not exist at the base.
- AC-4: The commissar's rule on these files is word for word the same.
