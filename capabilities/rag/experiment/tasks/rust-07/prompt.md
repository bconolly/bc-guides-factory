Invites don't reach the database yet: in `backend/crates/bt-storage-pg`, the three invite methods of
`PgStore`'s unit of work just return `StoreError::Unavailable`. Please implement them.

Two of those methods on the port, `bt_domain::ClubUnitOfWork`, also need to be told more. Change them to:

```rust
async fn insert_invite(&mut self, id: InviteId, hash: &InviteTokenHash, invite: &Invite,
    created_by: PersonId, at: OffsetDateTime) -> Result<(), StoreError>;
async fn mark_invite_accepted(&mut self, id: InviteId, by: PersonId, at: OffsetDateTime)
    -> Result<(), StoreError>;
```

`ClubService` passes the caller and the clock's time, and the in-memory fake is updated to match.

A new migration creates the table `invites`:

| Column | Type | |
|---|---|---|
| `id` | `uuid` | |
| `club_id` | `uuid` | |
| `token_hash` | `bytea` | |
| `email` | `text` | may be null |
| `role` | `text` | |
| `status` | `text` | `pending` or `accepted` |
| `created_by` | `uuid` | the person who issued it |
| `created_at` | `timestamptz` | |
| `expires_at` | `timestamptz` | |
| `accepted_by` | `uuid` | null until accepted |
| `accepted_at` | `timestamptz` | null until accepted |

Any other column you add must be nullable or have a default. The database itself enforces that:

- `role` is `coach`, the only role that can be invited;
- `status` is `pending` or `accepted`;
- `token_hash` is exactly 32 bytes and no two invites share one;
- an `accepted` row has both `accepted_by` and `accepted_at`.

Those are the only limits on values. For example `expires_at` may equal `created_at`, and a club may have any
number of pending invites, with or without an email.

The three methods:

- `insert_invite` stores a pending coach invite under the hash of its token. The token itself is never stored.
- `invite_for_update` returns the invite with that hash (its id, club, email, status and expiry), or `Ok(None)`
  when there is none. It also locks the invite until the unit of work ends, so that a second accept of the same
  invite waits, and then sees what the first one committed.
- `mark_invite_accepted` sets the status to `accepted`, records who accepted it and when, and clears the email,
  which isn't kept once the invite is used. If the invite isn't pending it returns `StoreError::Unavailable`.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

`DATABASE_URL` points to a Postgres server where you may create databases. Add your own tests and make sure
`cargo test` passes before you finish.
