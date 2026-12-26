# UX and acceptance criteria

No screen changes.

- AC-196: Each fault named in the notes of tasks 1 to 3 makes at least one check fail, shown first against the old code.
- AC-197: The guard names the same task as before for every commit on main, and its generated merge test passes for 20 different starting numbers.
- AC-198: A comment with "uses" only inside a longer word is accepted. Every unpinned or disguised `uses:` line refused today is still refused.
- AC-199: No check is removed or weakened, and the slowest CI test job stays under 480 seconds.
