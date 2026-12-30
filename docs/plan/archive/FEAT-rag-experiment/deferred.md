# Deferred findings

Minor review findings that are not fixed in their task go here, one row each. Finding ids are `<task id>-code-<n>` and `<task id>-sec-<n>`, numbered in order of appearance. A proven flaky test gets `<task id>-flaky-<n>`. Write a one-line summary with file:line. Never put secrets, tokens or presigned URLs here. Show the owner the open rows before the justicar runs.

Status is one of: `open`, `planned in <task id>`, `fixed in <task id>`, `dropped by owner, msg: "<owner's words>"`. Only the owner drops a finding. `fixed in <task id>` records that a later task fixed it. The task must be `done` in `progress.md` and not the row's own task. A `-flaky-` row is never `fixed in`.

| id | task | finding | reviewer | status |
|----|------|---------|----------|--------|
| FEAT-rag-experiment-T1-code-9 | FEAT-rag-experiment-T1 | tests/test_experiment_run.py: put back the check that the real processes_of finds a live process (owner accepted, test returns in T2) | commissar | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-code-10 | FEAT-rag-experiment-T1 | isolate.py:179 no test shows that probe switches to the agent user | commissar | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-13 | FEAT-rag-experiment-T1 | run.py run_paid removes the run folder before the last kill; killing first is simpler to reason about | inquisitor | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T1-sec-20 | FEAT-rag-experiment-T1 | run.py: SIGTERM during the checks before the first paid run is not caught and can leave a folder behind | inquisitor | fixed in FEAT-rag-experiment-T2 |
| FEAT-rag-experiment-T2-code-6 | FEAT-rag-experiment-T2 | tasks/_template/hidden_tests.sh:7 shows the old flat hidden folder and a cp whose failure is hidden; hidden/ now mirrors tree paths | commissar | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-4 | FEAT-rag-experiment-T2 | a missing test target also counts as failed at the start; read each qualify-start output before a task is marked ready | inquisitor | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-5 | FEAT-rag-experiment-T2 | code the agent wrote runs during grading, so code that exits with 0 could pass; state it in security.md | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T2-sec-8 | FEAT-rag-experiment-T2 | tasks/_template/hidden/README.md would overwrite the README of a graded tree if copied into a task | inquisitor | fixed in FEAT-rag-experiment-T3 |
| FEAT-rag-experiment-T2-sec-9 | FEAT-rag-experiment-T2 | analyse.py: a run with no cost counts as 0 and can flatter arm B; read the warning before trusting a GO | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T3-code-3 | FEAT-rag-experiment-T3 | the free library search for each prompt is not recorded yet; needed for all 12 tasks before the pilot | commissar | fixed in FEAT-rag-experiment-T5 |
| FEAT-rag-experiment-T3-code-4 | FEAT-rag-experiment-T3 | run.py:584 the database check proves DATABASE_URL answers, not that it is the server that is reset (port 5440) | commissar | fixed in FEAT-rag-experiment-T4 |
| FEAT-rag-experiment-T3-sec-3 | FEAT-rag-experiment-T3 | the start tree names the source project in CLAUDE.md, the same in every arm; say so in security.md | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T3-sec-4 | FEAT-rag-experiment-T3 | README does not say DATABASE_URL must be exported and listed in ARMATURE_PASS_ENV | inquisitor | fixed in FEAT-rag-experiment-T9 |
| FEAT-rag-experiment-T5-sec-4 | FEAT-rag-experiment-T5 | security.md still says open for two rows whose mitigation and tests exist (finished work to the agent, agent to the grade) | inquisitor | fixed in FEAT-rag-experiment-T9 |
