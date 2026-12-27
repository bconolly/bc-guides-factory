# UX: unattended runs on a stock Mac

No screens.

- AC-1: With no `setsid` and with `perl`, a run starts, and the time cap and SIGTERM stop claude and its children.
- AC-2: With neither, the run exits 2 before claude starts and the report says why.
- AC-3: With `setsid`, behaviour is unchanged.
- AC-4: The benchmark tools still refuse without `setsid`, before any claude call.
- AC-5: The three autonomous tests pass on a macOS CI job.
