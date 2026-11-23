---
name: architecture
description: Design the architecture with the architect agent from the intent and UX files, and relay its open questions to the owner.
---
# Architecture

## Purpose
Design the architecture once the UX is agreed. It uses domain-driven design, vertical slices, SOLID, ACID transactions where there is a data store, and APIs between tiers.

## Steps
1. Read `docs/plan/intent.md` and `docs/plan/ux.md`. Stop and say so if either is missing.
2. Call the `architect` agent with both files.
3. Read the `OPEN QUESTIONS:` section at the end of its report. Put each question to the owner, one at a time.
4. Call `architect` again with the answers. Repeat until no question is unanswered. If the owner defers a question, record it as open in `architecture.md`.
5. Check that every cost figure has a source or says "unknown". Reject any invented price or limit.
6. Show the owner a short summary of the slices and tasks and ask for any changes.

## Output file
`docs/plan/architecture.md`, written by the `architect`. STRIDE rows for each trust boundary are appended to `docs/plan/security.md`.

## Done when
Every question is answered or recorded as open by the owner's choice, and the owner has seen the summary.
