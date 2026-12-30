# Intent: stop the mistakes that keep repeating (FEAT-repeat-mistakes)

The owner's goals for the snippet library are quality and token use. The pilot showed that searching it uses more tokens. A review of about 1,400 past findings showed that none of the mistakes that repeat most is in it. The owner said "Yes" on 30/12/2026 to a plan for a `security.md` check and four short notes.

## What the evidence says

| Mistake, in the owner's two Rust projects | Tasks |
|---|---|
| Random test inputs that rarely reach the cases that matter | 17 |
| No limit on size, count or time | 17 |
| Invisible or look-alike characters accepted | 13 |
| A file checked, then opened by path | 8 |

The counts are by hand and approximate. The rule "generators must cover the real domain" is already in `property-tests.md`, and the first mistake still turned up.

## The `security.md` check is replaced by a one-line rule

A trial on the owner's three projects on 30/12/2026 found no wrong test name in any current `security.md`. The 15 tasks counted before were mostly the same few rows, reported again by later reviews. Those rows named a test before it was written, and the file is locked once the owner approves it, so the name could not be corrected. The cure is not to name a test before it exists.

## In scope

- One line for the `magos`: a planned STRIDE row names its task and AC ids, never a test name.
- Four short notes that the `techmarine` reads when they apply.

## Out of scope

- A script that checks test names.
- Any change to the snippet library, its server or its search. Whether to keep it is a later choice, once the notes have been used.
- Paid test runs.
- Notes on Bash or repeated code: the existing DRY rule covers that.

## Success

AC-1 to AC-5. Whether the notes work is judged later at no extra cost, by counting these four kinds of finding in the next projects' reviews.
