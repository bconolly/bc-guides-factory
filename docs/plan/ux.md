# UX: state machine engine (command line)

No screens. The users are the owner and agents in the owner's session. Mockups are terminal output, written before the criteria.

## Mockups

A legal transition prints the new state and the row it wrote:

    $ fsm.sh transition task S1-T1 built --role developer --note "head: 5b0306c"
    task S1-T1: building -> built (history #14)

An illegal event, an unknown name or the wrong role changes nothing and exits non-zero:

    $ fsm.sh transition task S1-T1 done --role developer
    refused: event "done" is not allowed from "building" for role "developer"

The compact state agents read, one line per open task:

    $ fsm.sh state task
    S1-T1 reviewing turn 1

The table linter:

    $ fsm.sh lint docs/machines/task.json
    ok: 5 states, 7 events, no unreachable state, no dead end, no ambiguity

    $ fsm.sh verify
    FAIL: history #9 does not match its hash chain

## Acceptance criteria

- AC-1: `fsm.sh transition <machine> <id> <event> --role <role>` moves an item along the table in `docs/machines/<machine>.json` and prints the old and new state. An event that is not allowed from the current state, an unknown machine, id or event, or a role the table does not allow for that event exits non-zero and leaves the state and history unchanged.
- AC-2: `docs/machines/task.json` defines the task states `building`, `built`, `reviewing`, `reviewed` and `done`, with the events, roles and owner-only moves from `docs/plan/security.md`. `fsm.sh lint` exits non-zero on an unreachable state, a dead end that is not terminal, two transitions for one state and event, or an unknown role or state name.
- AC-3: A transition writes the new state and its history row in one transaction, and each history row holds the hash of the row before it. `fsm.sh verify` exits non-zero when a row is edited, removed or reordered.
- AC-4: `fsm.sh export` writes the history as JSONL. `fsm.sh rebuild` recreates a database from that export with the same state for every item, and `verify` replays the export and compares it with the database.
- AC-5: `fsm.sh progress` generates `docs/plan/progress.md` rows in the existing format (id, state, turn, cell). The hooks `progress-check.sh` and `review-check.sh` and the tests that read the file accept a generated file unchanged.
- AC-6: `fsm.sh state <machine>` prints one short line per item that is not terminal, so an agent reads state without reading `progress.md` or the plan.
- AC-7: Hostile input is refused with no change to state or history: shell or SQL metacharacters in the machine, id, event or role; control characters or a token-shaped string in a note; a note that is too long.
- AC-8: A one-off `fsm.sh import-progress` reads the existing `docs/plan/progress.md` and records each row as an imported transition, keeping the row's original cell text as its note. The generated file then reproduces every row's id, state and turn.
- AC-9: If Python or the database is missing, unreadable or fails `verify`, `fsm.sh` exits non-zero with a clear message and writes nothing.
- AC-10: Slice S2: the plan-approval and slice machines, and `.claude/` hooks calling the engine and failing closed. Split into AC-10.1 to AC-10.7 below so the judge can score each part.
- AC-10.1: `docs/machines/plan-approval.json` has the states `draft`, `approved` and `stale`. `approve` (from draft or stale) and `withdraw` are owner-only, and need an owner quote and a 40-hex `plan_hash`. `plan_changed` (approved to stale) is refused while the hash is unchanged. Lint passes, and illegal moves change nothing.
- AC-10.2: `docs/machines/slice.json` has the states `building`, `judged-pass`, `judged-fail` and `accepted`. The judge records pass or fail. Acceptance is owner-only and needs a quote. Fix rounds are capped at 4, and round 4 needs an owner quote. Generated slice rows pass `progress-check.sh`.
- AC-10.3: in a project that has `docs/machines/task.json` or `docs/plan/fsm-history.jsonl`, `review-check.sh`, `progress-check.sh` and `plan-gate.sh` read state through `fsm.sh`. In these cases the Stop hooks block, and plan-gate denies every edit outside `docs/plan/`, each with a clear message: python3 or `fsm.sh` is missing, the database is missing or corrupt, `verify` fails, or `progress.md` differs from the generated view. In a project with neither file, every existing hook check passes unchanged.
- AC-10.4: a reviewer head and the `reviewers_done` head must equal `git rev-parse HEAD`. `both_pass` is refused when any file outside the allowed list changed between the head and HEAD.
- AC-10.5: the harness guard fails when an owner-only transition is removed from a table, or opened to another role, compared with the table's first committed version, unless a reasoned row covers it. Each task that changes a file in `docs/machines/` needs its own row.
- AC-10.6: every `add` and `transition` rewrites the export and `progress.md` after its commit. The real `progress.md` (task and slice rows, in file order) is imported, `verify` passes, and the export is committed.
- AC-10.7: the secret patterns live in one data file that the engine, `install.sh` and `install.ps1` all read. If the file is missing or unreadable, each reader fails closed.
- AC-11: Later slice S3: Mermaid diagrams generated from the tables, and a CI check that fails when a committed diagram drifts from its table.
- AC-12: Later slice S4: a `state-machines` skill and a `tdd` addition for installed projects, with the exhaustive transition test pattern for Rust `proptest` and TypeScript `fast-check`.
- AC-13: Later slice S5: `docs/eval-tasks.md` is re-run after the agent and skill edits, and the result is recorded in `docs/evals.md`.
