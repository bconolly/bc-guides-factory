# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-rag-experiment-T1-code-9 | FEAT-rag-experiment-T1 | tests/test_experiment_run.py: put back the check that the real processes_of finds a live process (owner accepted, test returns in T2) | commissar | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-code-10 | FEAT-rag-experiment-T1 | isolate.py:179 no test shows that probe switches to the agent user | commissar | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-11 | FEAT-rag-experiment-T1 | isolate.py probe reads any failure of a check as no; for test only exit 1 means no | inquisitor | open |
| FEAT-rag-experiment-T1-sec-12 | FEAT-rag-experiment-T1 | isolate.py probe uses the system PATH, so a sudo in /usr/local/bin is reported as absent | inquisitor | open |
| FEAT-rag-experiment-T1-sec-13 | FEAT-rag-experiment-T1 | run.py run_paid removes the run folder before the last kill; killing first is simpler to reason about | inquisitor | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-14 | FEAT-rag-experiment-T1 | isolate.py check_agent does not look for cron, at or a user service that could start a process later | inquisitor | open |
| FEAT-rag-experiment-T1-sec-15 | FEAT-rag-experiment-T1 | isolate.py give_to changes hard linked files too; safe only while fs.protected_hardlinks is 1, which is not checked | inquisitor | open |
| FEAT-rag-experiment-T1-sec-16 | FEAT-rag-experiment-T1 | isolate.py sweep: a read-only folder left in /tmp stops the script until someone removes it | inquisitor | open |
| FEAT-rag-experiment-T1-sec-17 | FEAT-rag-experiment-T1 | isolate.py check_agent does not refuse a user with a range in /etc/subuid, whose processes the kill would miss | inquisitor | open |
| FEAT-rag-experiment-T1-sec-18 | FEAT-rag-experiment-T1 | isolate.py check_agent refuses group 0 but not other powerful groups such as docker or disk | inquisitor | open |
| FEAT-rag-experiment-T1-sec-19 | FEAT-rag-experiment-T1 | isolate.py: shared memory, /dev/mqueue and /run/lock can carry something from one run to the next | inquisitor | open |
| FEAT-rag-experiment-T1-sec-20 | FEAT-rag-experiment-T1 | run.py: SIGTERM during the checks before the first paid run is not caught and can leave a folder behind | inquisitor | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-21 | FEAT-rag-experiment-T1 | isolate.py claude_environment: code the agent runs can read the Claude sign-in key; use a separate key with a low limit | inquisitor | open |
| FEAT-rag-experiment-T1-sec-22 | FEAT-rag-experiment-T1 | isolate.py: only the top folder of CARGO_HOME and RUSTUP_HOME is checked for write access | inquisitor | open |
| FEAT-rag-experiment-T2-code-6 | FEAT-rag-experiment-T2 | tasks/_template/hidden_tests.sh:7 shows the old flat hidden folder and a cp whose failure is hidden; hidden/ now mirrors tree paths | commissar | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-2 | FEAT-rag-experiment-T2 | run.py: a hard kill during --qualify can leave a folder with the finished code in the work root | inquisitor | open |
| FEAT-rag-experiment-T2-sec-3 | FEAT-rag-experiment-T2 | run.py: nothing stops --qualify and a paid run from using the same agent user at once | inquisitor | open |
| FEAT-rag-experiment-T2-sec-4 | FEAT-rag-experiment-T2 | a missing test target also counts as failed at the start; read each qualify-start output before a task is marked ready | inquisitor | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-5 | FEAT-rag-experiment-T2 | code the agent wrote runs during grading, so code that exits with 0 could pass; state it in security.md | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T2-sec-6 | FEAT-rag-experiment-T2 | .config/nextest.toml is not reset before grading; matters only if a task script uses cargo nextest | inquisitor | open |
| FEAT-rag-experiment-T2-sec-8 | FEAT-rag-experiment-T2 | tasks/_template/hidden/README.md would overwrite the README of a graded tree if copied into a task | inquisitor | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-9 | FEAT-rag-experiment-T2 | analyse.py: a run with no cost counts as 0 and can flatter arm B; read the warning before trusting a GO | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T2-sec-10 | FEAT-rag-experiment-T2 | run.py lint_ok reads the first matching line, which the agent's code may print; it is reported only | inquisitor | open |
| FEAT-rag-experiment-T3-code-3 | FEAT-rag-experiment-T3 | the free library search for each prompt is not recorded yet; needed for all 12 tasks before the pilot | commissar | fixed in FEAT-rag-experiment-T5 |
| FEAT-rag-experiment-T3-code-4 | FEAT-rag-experiment-T3 | run.py:584 the database check proves DATABASE_URL answers, not that it is the server that is reset (port 5440) | commissar | fixed in FEAT-rag-experiment-T4 |
| FEAT-rag-experiment-T3-sec-3 | FEAT-rag-experiment-T3 | the start tree names the source project in CLAUDE.md, the same in every arm; say so in security.md | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T3-sec-4 | FEAT-rag-experiment-T3 | README does not say DATABASE_URL must be exported and listed in ARMATURE_PASS_ENV | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T3-sec-6 | FEAT-rag-experiment-T3 | arms/snippets-mcp.json: the library database uses a known login and is not reset, so code in one run could change what arm B reads | inquisitor | open |
| FEAT-rag-experiment-T3-sec-8 | FEAT-rag-experiment-T3 | run.py local_origins looks only at origin; other copies of the source rely on the note in repos.env | inquisitor | open |
| FEAT-rag-experiment-T3-sec-9 | FEAT-rag-experiment-T3 | reset-task-db.sh run by hand takes PATH and PG variables from the caller | inquisitor | open |
| FEAT-rag-experiment-T4-sec-1 | FEAT-rag-experiment-T4 | rust-05: audit.rs, clubs.rs, invites.rs and identity.rs are graded as the run left them, because a correct solution may add to them | inquisitor | open |
| FEAT-rag-experiment-T4-sec-3 | FEAT-rag-experiment-T4 | start trees of later tasks hold the finished code of earlier ones, so a leak between runs could carry an answer | inquisitor | open |
| FEAT-rag-experiment-T5-sec-2 | FEAT-rag-experiment-T5 | rust-11 and rust-12: testing.rs and readiness.rs are graded as the run left them, because a correct solution may change them | inquisitor | open |
| FEAT-rag-experiment-T5-sec-4 | FEAT-rag-experiment-T5 | security.md still says open for two rows whose mitigation and tests exist (finished work to the agent, agent to the grade) | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T7-code-2 | FEAT-rag-experiment-T7 | run.py pending() ignores the model, so a run on another model would skip or mix with the recorded runs; refuse it | commissar | open |
| FEAT-rag-experiment-T7-sec-1 | FEAT-rag-experiment-T7 | run.py run_one saves only the last turn's tokens when a background task wakes Claude again; read modelUsage | inquisitor | open |
| FEAT-rag-experiment-T7-sec-2 | FEAT-rag-experiment-T7 | analyse.py counts empty turns as 0, so arm B's median turns come out too low | inquisitor | open |
| FEAT-rag-experiment-T9-code-1 | FEAT-rag-experiment-T9 | README.md:226: plan prints the runs left for full only (99); the default pilot is already recorded and has 0 left | commissar | open |
| FEAT-rag-experiment-T9-code-2 | FEAT-rag-experiment-T9 | README.md:224: the wipe is always the ragtasks cluster on port 5440, before the checks, each run and each grading, not whatever DATABASE_URL points to | commissar | open |
| FEAT-rag-experiment-T9-sec-1 | FEAT-rag-experiment-T9 | run.py: --qualify does not check that DATABASE_URL points to port 5440, so hidden tests could run against another database | inquisitor | open |
| FEAT-rag-experiment-T9-sec-2 | FEAT-rag-experiment-T9 | README.md: analyse.py also warns about empty token fields, not about the cost only; it never warns about turns | inquisitor | open |
| FEAT-rag-experiment-T9-sec-3 | FEAT-rag-experiment-T9 | plan.md still says the five STRIDE rows are open; security.md has the current status | inquisitor | open |
