# UX and task list (FEAT-rag-experiment)

No screens. The owner sees the task list below, a cost figure before each paid stage, and one result.

## Proposed tasks, for the owner to approve

Each starts from the commit before the finished one. "Library entry" is the one expected to help, written down before any run. Full commit ids go in each `task.env`.

| Id | Finished commit | Work | Library entry |
|---|---|---|---|
| rust-01 | `e409544` | Server settings from environment variables, database address hidden in errors | `rust-config-from-env` |
| rust-02 | `0dc2296` | Sign-in, MFA and invite-link settings, unsafe algorithms refused | `rust-config-from-env` |
| rust-03 | `3fb4604` | Club name, email and role rules | `rust-serde-validated-newtype`, `rust-error-enum-no-dependencies` |
| rust-04 | `20b553c` | Invite token, its lifecycle and the accept decision | `rust-error-enum-no-dependencies`, `rust-table-driven-tests` |
| rust-05 | `0164c22` | Club service over storage ports | `rust-port-trait-async-use-case`, `rust-trait-fake-for-tests` |
| rust-06 | `bd2a0a0` (tests in `1875ebd`) | Postgres storage for people, clubs and members | `rust-sqlx-query-as-repo` |
| rust-07 | `64971f2` | Postgres invites and the accept transaction | `rust-sqlx-query-as-repo` |
| rust-08 | `451e7fa` | Header-read timeout and a bounded shutdown | `rust-tokio-cancellation-token` |
| rust-09 | `3d8d5c3` | Routes to create a club and list its members | `rust-axum-handler-apperror` |
| rust-10 | `ef5f05b` | Invite and accept routes with one identical 404 | `rust-axum-handler-apperror` |
| rust-11 | `2a5d029` | `GET /v1/me/clubs`, from route to database | `rust-axum-handler-apperror`, `rust-sqlx-query-as-repo` |
| rust-12 | `3a8264e` | Health routes, request timeout and body limit | `rust-axum-handler-apperror` |

Spares, if one does not qualify: `52c2e64` (refuse blank club names) and `957508a` (Postgres pool and readiness check).

Checked on 29/12/2026, with no Claude run: the finished code of all 12 tasks and both spares builds, and all its own tests pass on Rust 1.97.0 and Postgres 16. Whether the hidden tests fail at each start is checked later, in T3 to T5.

Pilot: rust-01, rust-06 and rust-09, one each for settings, database and routes.

The tasks are chosen because the library should help with them. So a NO-GO is strong evidence against the library. A GO covers this kind of Rust work only, not React and not work the library has no entry for.

Known mismatches, left in because real projects have them: the library's sqlx entry is for 0.8 and BladeTrack uses 0.9; the axum entry uses `thiserror`, which BladeTrack does not.

## Library check, 29/12/2026

No Claude run. Each task was searched three ways, at most 3 results each, and the expected entry looked for. Arm C's 10 entries were chosen before any search.

| Query | Expected entry found |
|---|---|
| The first paragraph of the prompt, any language | 2 of 12 tasks (rust-05 with one of two, rust-08) |
| The "Work" text above, Rust only | 2 of 12 (rust-01, rust-05 with one of two). 10 returned nothing |
| Technical words such as "sqlx postgres repository query", Rust only | 11 of 12, all but rust-03. These queries were written knowing the library, so this is the best case |

So arm B only gets help if Claude searches in technical terms. The pilot shows whether it searches, and for what.

All 12 tasks qualified on 29/12/2026: the hidden tests fail at each start and pass on the finished code.
