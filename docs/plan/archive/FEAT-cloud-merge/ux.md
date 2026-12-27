# UX and acceptance criteria

Item `FEAT-cloud-merge`.

No screens. The owner types nothing new: `close-feature` runs the script. What it prints, as examples (commit ids shortened here, printed whole):

Conflicts to resolve (exit 1). With none, the count is 0 and the exit is 0:

    MERGE: main 3f2a9c1 is open in this branch, not committed. Conflicts: 2
    MERGE: this branch was at 91be04d before it
    MERGE: docs/plan/APPROVED is removed, so code edits stay refused until the owner approves

Refused, nothing changed (exit 2):

    REFUSED: there are uncommitted or untracked files. Commit or move them first

Refused, and only the owner's own terminal can do it (exit 2):

    REFUSED: main could not be fetched
    OWNER TERMINAL: this step needs the owner's own terminal

Nothing to do (exit 3):

    MERGE: this branch already holds main 3f2a9c1

Stopped part-way (exit 4):

    FAILED: git did not finish the merge. A merge is open. docs/plan/APPROVED is still there

Backed out (exit 0):

    BACKED OUT: this branch is at 91be04d again, with docs/plan/APPROVED as committed on this branch

- AC-1: On an item branch with a clean copy, the script fetches `main` and leaves an uncommitted merge of exactly that commit. It makes no commit and no push.
- AC-2: Each refusal in `architecture.md` exits 2, gives one reason and leaves the branch, index and working files as they were.
- AC-3: No argument, git location variable, git setting named in `architecture.md` or old local copy of `main` changes which commit is merged or how. A failed fetch never falls back.
- AC-4: The branch is matched only through `item-dir.sh`, for a live item and for an archived one. No match, two matches or a linked folder is refused.
- AC-5: After exit 0 or 1, `docs/plan/APPROVED` is in neither the working copy nor the index, and the plan gate refuses a code edit.
- AC-6: Exit codes are as in `architecture.md`. A git failure is never reported as 0, 1 or 3.
- AC-7: No git hook of the project runs. The output holds no remote address, file name or text taken from `main`.
- AC-8: `--back-out` restores the branch, index, working files and `docs/plan/APPROVED` as they were before the merge. It refuses any open merge that is not of `origin`'s `main`.
- AC-9: `close-feature` pre-approves only the exact merge command, handles every exit code, and stops if Claude Code refuses the command. It asks the owner before backing out. The local terminal route is used only when the script prints `OWNER TERMINAL`.
- AC-10: The guides say how to close in a cloud session, name the `git pull` gap, and say what still needs the owner's terminal.
- AC-11: An unattended run cannot run the script, even while the skill is loaded. No deny rule is removed or narrowed.
- AC-12: In the scripted test, two features close together through the script, after one back out, and the gate and close check answer as expected at each step.
- AC-13: One real close in a cloud session, with `main` moved, is recorded in `docs/evals.md`. Follow-up after merge.
