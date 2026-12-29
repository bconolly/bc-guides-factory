The domain crate, `backend/crates/bt-domain`, has the club and invite rules, the storage, clock and secret ports,
the audit entry type, and in-memory fakes of the ports (`bt_domain::testing`, feature `test-support`). What's
missing is the service that puts them together. Please add it as a public module `service`, with its types also
re-exported from the crate root. Use the ports and fakes as they are, without changing them.

- `ClubService::new(store: Arc<dyn ClubStore>, clock: Arc<dyn Clock>, secrets: Arc<dyn SecretSource>)`.
- `ServiceError`, deriving `Clone`, `Copy`, `Debug`, `PartialEq`, `Eq`: `InvalidName`, `InvalidEmail`,
  `NotFound`, `Forbidden`, `InviteNotFound`, `InviteRefused(InviteRefusal)`, `AlreadyMember`, `Unavailable`.
- `CreatedClub`, deriving `Clone`, `Copy`, `Debug`, `PartialEq`, `Eq`, with the public field `club_id: ClubId`.
- `IssuedInvite`, deriving `Clone`, `PartialEq`, `Eq`, with public fields `invite_id: InviteId`,
  `token: String` and `expires_at: time::OffsetDateTime`. This is the only time the token is ever seen, so it
  has a `Debug` that does not show it.

The service's async methods, where `caller` is a `&Principal`:

- `create_club(caller, name: &str) -> Result<CreatedClub, ServiceError>`: the name follows `ClubName::parse`,
  as given (`InvalidName`). The caller becomes the club's admin.
- `invite_coach(caller, club: ClubId, email: &str) -> Result<IssuedInvite, ServiceError>`: whether the caller
  may do this (`authorise`: `NotFound` or `Forbidden`) is decided before the email is looked at
  (`InvalidEmail`). The invite lasts `DEFAULT_INVITE_TTL` from the clock's now. The token is made from the
  `SecretSource`'s bytes and returned encoded; only its hash is stored. The source is asked once for each invite
  issued, and not at all for a refused request.
- `accept_invite(caller, token: &str) -> Result<Accepted, ServiceError>`: a token that doesn't decode or isn't
  known is `InviteNotFound`. Whether it may be accepted is `decide_accept`'s answer (`InviteRefused`), and that
  is decided first: only an invite it accepts can then give `AlreadyMember`, to someone who already has a role in
  the club. So accepting the same invite again is refused as already accepted. On success the caller joins with
  the invited role and the invite is marked accepted.
- `list_members(caller, club: ClubId) -> Result<Vec<Member>, ServiceError>`: any member of the club may;
  anyone else, or an unknown club, is `NotFound`.

Any other storage failure is `Unavailable`. Each change (create, invite, accept) is one unit of work holding
exactly one audit entry, so a failure anywhere leaves nothing behind. A refused request commits nothing.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
