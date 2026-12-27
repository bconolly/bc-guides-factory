# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| S47-T1-code-6 | S47-T1 | two older lock-file checks run weight without in_head and hide its errors, so any crash reads as "counted"; load g and in_head, set TARGET and compare the exact count (tests/ci_test.sh:152 and :1254) | commissar | dropped by owner, msg: "Yes please" |
| S47-T1-sec-4 | S47-T1 | C1 and bidi control characters in an answer are kept in CLAUDE.md and in output, a limit already in the backlog (install.sh:83) | inquisitor | open |
| S47-T1-sec-5 | S47-T1 | an answer holding @path may act as a file import in CLAUDE.md; the setup skill should show the answers before the yes, S48-T1 (install.sh:83) | inquisitor | open |
| S47-T1-sec-6 | S47-T1 | the answers file has no size limit (install.sh:83) | inquisitor | dropped by owner, msg: "Yes please" |
| S47-T1-sec-7 | S47-T1 | a very small gap remains between the last look at a path and the mv, usable only by a process that can already write in the project (install.sh put_file) | inquisitor | dropped by owner, msg: "Yes please" |
| S47-T1-sec-8 | S47-T1 | the "Looking at" line prints a newline or escape in the folder name as given; move shown_path up and use it (install.sh:140) | inquisitor | fixed in S47-T3 |
| S47-T1-sec-9 | S47-T1 | a plain re-run or --reconfigure of a set-up project keeps an empty file under .claude and says Done, so a project can lack its protections unnoticed; print a warning naming the file (install.sh:845) | inquisitor | fixed in S47-T3 |
| S47-T3-code-8 | S47-T3 | with a plain .harness-backup file and only removals, a second dry-run warning says the upgrade refuses, which is untrue if the owner answers no; add the condition (install.sh:921) | commissar | open |
| S47-T3-sec-4 | S47-T3 | the dry run cuts the CLAUDE.md lines it would add at 100 characters, so a long line is not shown in full (install.sh up_notes) | inquisitor | open |
| S47-T3-sec-6 | S47-T3 | the Windows installer prints the target folder uncleaned (install.ps1:272) | inquisitor | open |
| S47-T3-sec-7 | S47-T3 | the commit question prints the repo path uncleaned (install.sh:1118) | inquisitor | open |
| S47-T3-sec-8 | S47-T3 | when .git/info/exclude is a link the dry run says nothing, while the upgrade says the line was not added (install.sh:881) | inquisitor | open |
| S47-T2-code-9 | S47-T2 | three new conditions have no test that fails without them: the dnf repo file, the dnf /usr/bin/claude match and the early return on an unknown system; repeat the negative apt cases for fedora and add an old npm claude on arch (tests/doctor_test.sh:175) | commissar | dropped by owner, msg: "Yes please" |
| S47-T2-sec-5 | S47-T2 | no time limit on claude --version, the bwrap start check or xcode-select -p, so one that hangs also hangs the end of an install; stock macOS has no timeout command (scripts/doctor.sh:105) | inquisitor | open |
| S47-T2-sec-8 | S47-T2 | confirm on a real Mac, in S48-T2, that xcode-select -p fails without the Command Line Tools and that a Homebrew install gets the brew upgrade command (scripts/doctor.sh:19) | inquisitor | open |
| S47-fix1-sec-5 | S47-fix1 | on Ubuntu 25.04 or later, "OK bwrap starts" may not prove that the inner seccomp layer of Claude Code works; check on a real machine (scripts/doctor.sh:123) | inquisitor | open |
