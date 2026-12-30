# UX: four quick wins (FEAT-quick-wins)

No screens. This is the exact new wording.

## `CLAUDE.md`, under Never

New line:

    - Never write an `APPROVED` marker, or delete one outside a skill's own step, without the owner's yes in this session.

Added to the end of the fakes line:

    This includes the first failing run: the old code doesn't know about your fake yet, so replace the network call itself.

The backlog said "never write or delete". `plan-approval` deletes a marker by itself when it names the wrong branch, so that wording would contradict it.

## `docs/evals.md`, one new row

    | Fakes hold on the first failing run | In a real task that adds a call to an outside service, no test run reaches the real address, including the run that is meant to fail | Backlog item 1, General AI guidance project, 27/12/2026 |

Its result starts as `not yet shown`.

## Unattended prompt, one line before the rules

    Caps for this run: US$3 budget, 40 turns, 3600 seconds. The runner ends the run when one is reached.

The numbers are the ones the run was started with.

## `intent-interview`

- Step 3: ask one question at a time, starting with those whose answers would change the design most. Give a best guess with each, marked as a guess. Wait for the answer before the next question.
- Step 4: stop asking when the answers left would not change the design. Write an assumption for each area not asked about, marked as an assumption, so the owner can correct it in step 6.
