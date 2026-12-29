# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-rag-experiment-T1-code-9 | FEAT-rag-experiment-T1 | tests/test_experiment_run.py: put back the check that the real processes_of finds a live process (owner accepted, test returns in T2) | commissar | planned in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-code-10 | FEAT-rag-experiment-T1 | isolate.py:179 no test shows that probe switches to the agent user | commissar | planned in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-11 | FEAT-rag-experiment-T1 | isolate.py probe reads any failure of a check as no; for test only exit 1 means no | inquisitor | open |
| FEAT-rag-experiment-T1-sec-12 | FEAT-rag-experiment-T1 | isolate.py probe uses the system PATH, so a sudo in /usr/local/bin is reported as absent | inquisitor | open |
| FEAT-rag-experiment-T1-sec-13 | FEAT-rag-experiment-T1 | run.py run_paid removes the run folder before the last kill; killing first is simpler to reason about | inquisitor | open |
| FEAT-rag-experiment-T1-sec-14 | FEAT-rag-experiment-T1 | isolate.py check_agent does not look for cron, at or a user service that could start a process later | inquisitor | open |
| FEAT-rag-experiment-T1-sec-15 | FEAT-rag-experiment-T1 | isolate.py give_to changes hard linked files too; safe only while fs.protected_hardlinks is 1, which is not checked | inquisitor | open |
| FEAT-rag-experiment-T1-sec-16 | FEAT-rag-experiment-T1 | isolate.py sweep: a read-only folder left in /tmp stops the script until someone removes it | inquisitor | open |
| FEAT-rag-experiment-T1-sec-17 | FEAT-rag-experiment-T1 | isolate.py check_agent does not refuse a user with a range in /etc/subuid, whose processes the kill would miss | inquisitor | open |
| FEAT-rag-experiment-T1-sec-18 | FEAT-rag-experiment-T1 | isolate.py check_agent refuses group 0 but not other powerful groups such as docker or disk | inquisitor | open |
| FEAT-rag-experiment-T1-sec-19 | FEAT-rag-experiment-T1 | isolate.py: shared memory, /dev/mqueue and /run/lock can carry something from one run to the next | inquisitor | open |
| FEAT-rag-experiment-T1-sec-20 | FEAT-rag-experiment-T1 | run.py: SIGTERM during the checks before the first paid run is not caught and can leave a folder behind | inquisitor | open |
| FEAT-rag-experiment-T1-sec-21 | FEAT-rag-experiment-T1 | isolate.py claude_environment: code the agent runs can read the Claude sign-in key; use a separate key with a low limit | inquisitor | planned in FEAT-rag-experiment-T6 |
| FEAT-rag-experiment-T1-sec-22 | FEAT-rag-experiment-T1 | isolate.py: only the top folder of CARGO_HOME and RUSTUP_HOME is checked for write access | inquisitor | open |
