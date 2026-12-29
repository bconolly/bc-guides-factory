# UX: checks that pass when they should not (FEAT-false-pass)

Status: approved by the owner on 29/12/2026. No screens. These are examples; the exact words may differ.

## A change behind a protected link

    FAIL protected-untouched: changed: conf/settings.json

If a project's `CLAUDE.md` is a link to `AGENTS.md`, a change to `AGENTS.md` fails the pull request check and needs the owner's merge, as a change to `CLAUDE.md` does.

## A Rust snippet with no test

    FAIL: library/rust/example.rs

## Acceptance criteria

AC-1 to AC-3 are in `plan.md`.
