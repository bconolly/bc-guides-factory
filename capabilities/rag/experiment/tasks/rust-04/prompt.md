Next in the domain crate, `backend/crates/bt-domain`: coach invites, on top of the `clubs` module that is
already there. Pure logic only, no storage. Please add a public module `invites`, with these also re-exported
from the crate root. All the enums below, `InviteId`, `InviteTokenHash` and `Accepted` derive `Clone`, `Copy`,
`Debug`, `PartialEq` and `Eq`.

- `DEFAULT_INVITE_TTL: time::Duration`, 72 hours.
- `InviteId`, also `Hash`: `InviteId::new(uuid::Uuid)` and `as_uuid(&self) -> Uuid`.
- `InviteToken`, 32 secret bytes sent in the invite link, deriving `Clone`, `PartialEq`, `Eq`. Its `Debug`
  output is exactly `InviteToken(<redacted>)`.
  - `InviteToken::from_bytes([u8; 32])`.
  - `encode(&self) -> String`: base64url without padding, so 43 characters.
  - `InviteToken::decode(&str) -> Result<InviteToken, InviteTokenError>`: the strict inverse of `encode`.
    Anything that `encode` could not have produced is `Malformed`.
  - `hash(&self) -> InviteTokenHash`: SHA-256 of the 32 bytes. This is the only form that will be stored.
- `InviteTokenError`: `Malformed`.
- `InviteTokenHash`, also `Hash`: `InviteTokenHash::from_bytes([u8; 32])` and `as_bytes(&self) -> &[u8; 32]`.
- `InviteStatus` (what is stored): `Pending`, `Accepted`.
- `InviteState` (what an invite is at a given time): `Pending`, `Accepted`, `Expired`.
- `Invite`, deriving `Clone`, `Debug`, `PartialEq`, `Eq`, with exactly these public fields: `club_id: ClubId`,
  `email: Option<EmailAddress>` (cleared once accepted), `status: InviteStatus`,
  `expires_at: time::OffsetDateTime`.
  - `Invite::issue(club_id, email: EmailAddress, now: OffsetDateTime, ttl: time::Duration) -> Option<Invite>`:
    a pending invite expiring at `now + ttl`. Any `ttl` is taken, zero or negative too (such an invite is just
    already expired); `None` only when `now + ttl` is out of range.
  - `state(&self, now: OffsetDateTime) -> InviteState`: a pending invite is expired from `expires_at` on.
    Accepted and expired are final.
- `InviteRefusal`: `AlreadyAccepted`, `Expired`, `EmailNotVerified`, `EmailMismatch`.
- `Accepted`, with public fields `club_id: ClubId` and `role: Role`.
- `decide_accept(invite: &Invite, now: OffsetDateTime, caller: Option<&VerifiedEmail>) ->
  Result<Accepted, InviteRefusal>`. The invite's state is looked at first (`AlreadyAccepted`, `Expired`). Then a
  caller with no verified email gets `EmailNotVerified`. The caller's address must equal the invited one in
  `EmailAddress` normal form, otherwise (including an address that does not parse) `EmailMismatch`. Success
  gives the invite's club and the coach role.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
