The domain crate has the storage ports for people and clubs (`PersonDirectory`, `ClubStore` and
`ClubUnitOfWork` in `bt_domain`), but nothing stores them yet. Please implement them for Postgres in
`backend/crates/bt-storage-pg`.

What I need:

- A public `bt_storage_pg::PgStore`, built with `PgStore::new(pool: sqlx::PgPool)`, implementing
  `PersonDirectory` and `ClubStore`. `begin()` returns a unit of work backed by one database transaction;
  dropping it without `commit` must leave nothing behind.
- sqlx migrations in `backend/crates/bt-storage-pg/migrations/` that create these tables:
  - `people`: `id uuid`, `issuer text`, `subject text`, `created_at timestamptz` (with a default). One person per
    (`issuer`, `subject`). No name or email is stored.
  - `clubs`: `id uuid`, `name text`, `created_by uuid`, `created_at timestamptz`.
  - `memberships`: `club_id uuid`, `person_id uuid`, `role text`, `created_at timestamptz`. One role per
    person per club.
  - `audit_log`: its own generated `id`, then `club_id uuid`, `actor_person_id uuid`, `action text`,
    `target_person_id uuid` (nullable), `invite_id uuid` (nullable), `role text` (nullable),
    `occurred_at timestamptz`. It is append only: the database itself must reject any update or delete.
- Roles and actions are stored as the strings the domain types give (`as_str()`).
- `resolve` returns the same person every time for the same issuer and subject.
- A uniqueness violation (for example adding a second membership for someone already in the club) is
  `StoreError::Conflict`; other database failures are `StoreError::Unavailable`.
- `members_for` returns `Ok(None)` when the caller isn't a member of that club, including when the club
  doesn't exist. It must never return another club's members.
- Names and other input go in as bound parameters.

Invites come later and have no table yet, so the three invite methods on the unit of work can just return
`StoreError::Unavailable` for now.

`DATABASE_URL` points to a Postgres server where you may create databases, so tests can each use a fresh one.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
