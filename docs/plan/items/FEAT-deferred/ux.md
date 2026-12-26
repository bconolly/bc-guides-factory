# UX and acceptance criteria

Item `FEAT-deferred`. Criteria copied word for word from `docs/plan/archive/root-20261225/plan.md`.

- AC-117: Each rule that two shipped checks share has one copy, or a test fails when the copies differ.
- AC-118: Setup stops before reading a secret when it cannot hide typing. A failed or interrupted read never reuses an earlier answer, and the secret is not passed on to other programs.
- AC-119: A new rag install gets a random database password and pinned images, and its ports are reachable from the same computer only. A failed read never replaces an existing `.env`. CI installs `srt` from a lock file with hashes.
- AC-120: Each gap listed for S35-T5 has a case that fails when the gap is put back.
- AC-121: The tests listed for S35-T6 try new generated cases on each run and print the seed, and each fails on the break named in its row.
- AC-122: An ET-8 run that aborts never counts as a pass. `split.sh` works without `sha256sum` or stops with a clear message. A failed state write stops `hillclimb-state.sh`.
- AC-123: Each record or guide named for S35-T8 matches the code and the owner's decisions. The reviewers' instructions say that a finding closed only by documentation is not fixed while it still breaks a criterion as worded.
- AC-138: Auto-update rejects a Rust draft that has no test of its own. The React check stamps an entry only when a passing test really imports it, not when the import is only in a comment or a string.
- AC-139: Each gap listed for S35-T10 has a test that fails when the gap is put back.
