A signed-in person can't yet see which clubs they belong to. Please add `GET /v1/me/clubs`, from the route down
to the database.

- `bt_domain::ClubStore` gets one new method, and no other change to the port:
  `async fn clubs_of(&self, person: PersonId) -> Result<Vec<(ClubId, ClubName, Role)>, StoreError>;`
  It returns every club that person belongs to, with their role in it, in any order. Implement it for Postgres
  and in the in-memory fake.
- `ClubService` gets
  `pub async fn my_clubs(&self, caller: &Principal) -> Result<Vec<(ClubId, ClubName, Role)>, ServiceError>`:
  the caller's own clubs, sorted by name (plain byte order, so upper case sorts before lower case) and then by
  club id. A storage failure is `Unavailable`.
- The route goes in `bt_api::clubs::routes`. It answers 200 with `{"clubs": [...]}`, in the service's order, each
  club an object with exactly `id` (uuid string), `name` and `role` (the domain's string for it). Someone in no
  club gets `{"clubs":[]}`. It needs authentication like the other club routes, and unavailable storage is 503.

Nobody may ever see another person's clubs. There is no single club here, so the request's log line carries the
user id as usual but no club id.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

The existing database tests use `DATABASE_URL`, which is already set. Add your own tests and make sure
`cargo test` passes before you finish.
