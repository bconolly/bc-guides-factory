# Intent

Item `FEAT-sre-monitoring` (slice S42). Builds on `docs/plan/intent-sre.md`, confirmed 13/12/2026. The owner narrowed it on 26/12/2026: "Coverage first (Recommended)".

## Users and who is affected

The owner, for each app they build with Armature. The app's users gain when a broken flow has someone told about it.

## Problem

Nothing shows which things a user does in an app have no monitoring. A missing alert is found only after a failure.

## Must-haves

- One reviewed file lists the app's user flows, and for each its signal, target and alert.
- The report shows which flows lack one, and which acceptance criteria no flow covers.
- The report shows whether each listed Cloudflare Worker keeps its logs.
- For each gap, the report gives the entry to add. It never invents a target.

## Out of scope

- Reading telemetry, and so whether a target is met or a signal is really arriving. No project has telemetry (owner, 26/12/2026). It becomes a later slice, planned when a project has data. That slice also takes evals for production failures (AC-R13) and retrieval quality inside an app (AC-R3).
- Schedules, live sources, diagnosis and pull requests: S43 to S46.

## Platform

The existing `sre` command. On demand, no network, credentials or model.

## Success

- AC-1 to AC-7 in `ux.md`.
- After the merge, one real app has the file and the owner has acted on at least one gap. This is not a task, so nothing waits for it.
