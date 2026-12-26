# Architecture

Item `FEAT-records`. Shared source: `docs/plan/architecture.md`.

Only the build steps change. The commissar reads `git diff <base>...HEAD`, so what matters is the difference between the base and the head, not which commits lie between.

1. **Avoid it.** Call the agents in the foreground. The turn stays open and no stop hook fires. This worked on S30-fix1.
2. **Repair it.** A turn can still end part way, for example to ask the owner something. So before each review turn, and before the row is set to `reviewing`:
   - Run `git diff --name-only <base>...HEAD -- <the two record files>`. If it prints nothing, go on.
   - Otherwise show `git diff <base>...HEAD` for those files. If it adds, changes or removes a row or an owner quote and the main session did not make that change itself, stop and ask the owner.
   - Stop if anything is staged. Then run `git reset -q <base> --` with the printed names, and commit the index with no path arguments. The working tree is not touched, so the current rows stay on disk.
   - Run the first command again. It must print nothing.
3. **Save it.** The existing commit at `done` stores the records, as today.

`git reset <base> -- <names>` changes only the index: a file that did not exist at the base leaves the index and stays on disk. The plan first named `git restore --staged`, which the shipped settings deny; the owner accepted the change on 26/12/2026 ("Yes, use git reset (Recommended)").

A review turn that ends early because the stop hook fires commits the records again. Step 2 then runs again before the next review turn.

## Cost

No service or licence. Agent tokens: unknown.

## CI and deployment

The new test goes in `tests/hooks_test.sh`, which already covers the build scripts and runs in CI. No workflow changes. Not deployed.

## How to run it

n/a
