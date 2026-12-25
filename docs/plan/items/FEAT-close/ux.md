# UX and acceptance criteria

Item `FEAT-close`. Criteria copied word for word from `docs/plan/archive/root-20261225/plan.md`.

From `docs/plan/second-feature-proposal.md`. AC-14's last sentence also changed, to allow a branch named in a marker.

- AC-55: `close-check.sh <id>` exits 0 only when every task row is `done`, no deferred row is `open` or `planned`, the item folder is archived whole, no live folder remains and the root marker matches the shared files. Otherwise it exits 1 and names each reason.
- AC-56: `close-feature` writes the root marker only after the owner's own yes to the shared-file diff.
- AC-57: A scripted test takes a throwaway project through feature one, close, feature two and close. The gate and hooks give the expected answer at each step, and feature two starts from the updated shared files.
- AC-58: One real run of a second feature in a test project is recorded in `docs/evals.md`, with its cost.
