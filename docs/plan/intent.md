# Intent: state machines for the workflow and the template

## Goal
Model the workflow's lifecycles as explicit state machines, so illegal transitions are impossible, quality is provable, and agents read a compact state instead of prose.

## Scope
- The workflow itself: task lifecycle, plan approval, slice judging, later the unattended run.
- Template guidance for projects Armature installs: a skill and a `tdd` addition that have the developer write the transition table first.

## Success
- Illegal transitions are rejected by one engine and by tests.
- Property tests (random walks) show the invariants hold.
- Diagrams are generated from the tables and CI fails on drift.
- Every transition is recorded (who, when, evidence).
- Agents read a compact state file, not progress prose.

## Decisions (owner, 20/12/2026)
- Tables live under `docs/machines/` (agents can edit them after plan approval).
- Store: hybrid. SQLite is the working store (atomic transitions); a JSONL export is committed for reviewable history.
- First slice: S1 task lifecycle.
