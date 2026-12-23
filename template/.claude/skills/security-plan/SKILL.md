---
name: security-plan
description: Plan security up front. Ask the authentication, authorisation and roles questions, then settle every STRIDE row with the owner.
---
# Security plan

## Purpose
Secure by design. Security is planned by asking clear questions and answering them, never bolted on after the code.

## Steps
With `docs/plan/items/`, follow `plan-approval` Item mode: the files named below are the item's, in `<D>`; read the shared ones too, for the app as it is now. Ask only what this feature changes in the shared answers.

1. Read `docs/plan/security.md` and `docs/plan/architecture.md`. Stop and say so if `architecture.md` is missing or the STRIDE table has no rows.
2. Ask the owner, one at a time:
   - Authentication: how do users sign in? Consider social logins and multi-factor authentication.
   - Authorisation: what may each signed-in user do, and what must be refused?
   - Roles: which roles exist and what can each reach?
3. Write the answers under the matching headings in `docs/plan/security.md`.
4. Apply NIST and OWASP Top 10 guidance to the answers and note what applies.
5. Go through the STRIDE rows the architect wrote, one trust boundary at a time. Ask the owner about each.
6. End every row as one of: mitigated, accepted by you, or open. Record the test or evidence for mitigated rows.
7. Note the software bill of materials approach and that only trusted libraries are used.
8. Do not record secrets, credentials or personal data in plan files.

## Output file
`docs/plan/security.md`, with the three answers and a STRIDE table in which every row has a status.

## Done when
Every STRIDE row is mitigated or accepted by you, or is listed as open for the owner to see.
