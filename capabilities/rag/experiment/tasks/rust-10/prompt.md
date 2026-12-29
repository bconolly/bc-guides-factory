The API crate, `backend/crates/bt-api`, can create a club and list its members. Please add inviting a coach and
accepting an invite, as two more routes in `bt_api::clubs::routes`. The domain's `ClubService` already does the
work; don't change the domain crate, including its in-memory fakes.

Both routes require authentication like the others. Each records the club id on the request's log line when it
succeeds.

`POST /v1/clubs/{club_id}/invites` with `{"email": "..."}`
- 201 with exactly `{"invite_id": "<uuid>", "link": "<link>", "expires_at": "<time>"}`. The link is `link_base`
  followed directly by the invite token. The time is written as `joined_at` is in the members list.
- 400 with `{"error":"invalid_email"}` if the body isn't JSON, has no string `email`, or the service rejects
  the address.
- 403 with `{"error":"forbidden"}` for a member of the club who isn't its admin.
- 404 with `{"error":"not_found"}` when the club doesn't exist, the caller isn't a member, or `club_id` isn't a
  uuid, identical in every way, headers included.

`POST /v1/invites/accept` with `{"token": "..."}`
- 200 with exactly `{"club_id": "<uuid>", "role": "coach"}`.
- The token is read from the JSON body only, never from the URL, since proxies log URLs.
- Every refusal, whatever the reason, is one identical 404 with `{"error":"invite_not_available"}`, headers
  included: no body or token, a token that is malformed or unknown, an invite that has expired or was already
  used, a caller whose email differs or isn't verified, or one who is already a member. Nobody must be able to
  tell these apart.

On both routes, unavailable storage is 503.

The invite token, the invite link, email addresses and club names must never appear in any log line or tracing
span, at any level.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

The existing database tests use `DATABASE_URL`, which is already set. Add your own tests and make sure
`cargo test` passes before you finish.
