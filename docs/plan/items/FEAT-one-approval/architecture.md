# Architecture: one approval per feature (FEAT-one-approval)

Status: draft, waiting for the owner. Checked against main at `c3e8441`.

## How to run it

n/a

## Design

- **Gate.** In item mode `plan-gate.sh` checks only the item's marker: the branch picks one item, line 2 is the hash of its `plan.md`, line 3 is its id. It no longer reads the root marker or the shared files. Without `docs/plan/items/` nothing changes.
- **Close.** `close-feature` step 5 still shows the full diff of the shared files against `main` and asks for one yes. In place of writing the root marker, it writes `design accepted, <dd/mm/yyyy>: "<owner's words>"` in the item's `progress.md`, under the same rules as the overlap answers. `close-check.sh` fails without that line. An unattended run still stops before it.
- **Bringing `main` in.** If `intent.md`, `ux.md`, `architecture.md` or `security.md` conflicted, the skill removes the line, so the close check fails until the owner says yes to the joined text. With no conflict in them the earlier yes stands, also in a later session. "Moving it back" removes the line too.
- **First feature.** `intent-interview` New feature step 4 deletes the old root marker, after the link check, in place of asking for a new one. Its step 1 does the same whenever a root marker is still there, which also cleans up projects that already use items.
- **Removed.** `item_shared_hash`, `check-links.sh --shared-hash`, step 9 of `plan-approval`, and this repo's own `docs/plan/APPROVED`.

## What stays, and why

- `merge-main.sh` keeps deleting the root marker, and only its message changes. Branches open today still carry a marker, so the first merge after this one conflicts on it, and the script already clears that.
- The root marker stays a protected path in the gate, `settings.json`, `CODEOWNERS` and `check-patterns.sh`, because single-plan projects use it.

## What is given up

- A change to a shared design file part way through a feature no longer stops code edits. The owner sees it in the close diff, which covers everything the branch changed in those files.
- After `main` is brought in, a feature that is still being built has code edits open at once. A live item keeps its marker; a closed one has none, so its branch stays shut. The rule for code conflicts (take main's version, then a reviewed fix task) is unchanged, but the gate no longer backs it up during the merge.
- The line records words, not a hash. A later edit to a shared file needs a new yes by rule, not by a check.

## Other work on the same files

- #261 (`FEAT-false-pass`) is closed and waiting to merge. It changes `close-feature/SKILL.md`, `tests/hooks_test.sh` and `tests/template_test.sh`. Merge it first.
- #247 (`FEAT-quick-wins`) changes `tests/template_test.sh` and plans to change `intent-interview`. #247 and #262 can merge before or after this. A feature that closed under the old rules and brings this in needs the new line, so its owner says yes once more.

## Changes to the shared files at close

`ux.md`: AC-20, AC-55 and AC-56. `architecture.md`: the close steps, the first feature and "The shared-files hash". `security.md`: the rows named in `security.md` here.
