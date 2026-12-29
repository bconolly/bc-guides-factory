Please add the first club routes to the API crate, `backend/crates/bt-api`: create a club, and list its
members. The domain already has `ClubService`, and the crate already has the `Authenticated` extractor.

Put them in a public module `clubs` (`bt_api::clubs`) with:

- `pub struct ClubsState`, `Clone`, with exactly these public fields:
  - `auth: Arc<bt_api::auth::Auth>`
  - `service: Arc<bt_domain::ClubService>`
  - `link_base: Arc<str>` (base URL for invite links; the invite routes that come later will use it)
- `pub fn routes(state: ClubsState) -> axum::Router`

Every route requires authentication through the existing extractor (401 with an empty body and
`WWW-Authenticate: Bearer` otherwise). The routes will be served behind the existing `telemetry::observe`
middleware, so record the club id on the request's log line.

`POST /v1/clubs` with `{"name": "..."}`
- 201 with `{"id": "<club uuid>", "name": "<name with leading and trailing whitespace trimmed>"}`. The caller
  becomes the club's admin.
- 400 with `{"error":"invalid_name"}` if the body isn't JSON, isn't an object, has no string `name`, or the
  service rejects the name.

`GET /v1/clubs/{club_id}/members`
- 200 with `{"members": [...]}`, each member being an object with exactly `person_id` (uuid string), `role`
  (the domain's string for it) and `joined_at` (RFC 3339 in UTC, whole seconds, ending in `Z`, such as
  `2026-03-01T09:30:00Z`).
- 404 with `{"error":"not_found"}` when the club doesn't exist, the caller isn't a member, or `club_id` isn't a
  uuid. The three responses must be identical, headers included, so nobody can probe which clubs exist.

If storage is unavailable, answer 503.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

The existing database tests use `DATABASE_URL`, which is already set. Add your own tests and make sure
`cargo test` passes before you finish.
