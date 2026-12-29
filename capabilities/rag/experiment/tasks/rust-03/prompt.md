We're starting on clubs in the domain crate, `backend/crates/bt-domain`. Please add a public module `clubs`,
with these types also re-exported from the crate root. All the enums below, and `ClubId`, derive `Clone`,
`Copy`, `Debug`, `PartialEq` and `Eq`.

- `ClubId`, the tenant id, also `Hash`: `ClubId::new(uuid::Uuid)` and `as_uuid(&self) -> Uuid`.
- `ClubName`, deriving `Clone`, `Debug`, `PartialEq`, `Eq`:
  - `ClubName::parse(&str) -> Result<ClubName, ClubNameError>` and `as_str(&self) -> &str`.
  - A name is 1 to 100 characters (characters, not bytes) with no control characters, and is kept exactly as
    given. Nothing else is refused: a name of spaces only is accepted here, trimming is the caller's business.
- `ClubNameError`: `Empty`, `TooLong`, `ControlCharacter`.
- `EmailAddress`, deriving `Clone`, `PartialEq`, `Eq`, and with a `Debug` that never shows the address.
  - `EmailAddress::parse(&str) -> Result<EmailAddress, EmailError>` and `as_str(&self) -> &str`.
  - `EmailAddress::from_verified(&VerifiedEmail) -> Result<EmailAddress, EmailError>`, the same rule applied to
    the address we get at sign-in.
  - It is stored in one normal form, so two spellings of an address compare equal: leading and trailing
    whitespace (any Unicode whitespace) trimmed, then ASCII lower-cased. Nothing else is folded: other
    Unicode case, plus tags and dots in the local part stay distinct.
  - Refused: whitespace or control characters inside, no `@` or more than one, an empty side, a local part over
    64 bytes, or an address over 254 bytes. There are no other rules: non-ASCII characters and a domain without
    a dot are fine.
- `EmailError`: `Invalid`.
- `Role`: `ClubAdmin`, `Coach`; `Role::ALL: [Role; 2]`; `as_str()` gives `club_admin` or `coach`.
- `Action`: `ViewMembers`, `InviteCoach`; `Action::ALL: [Action; 2]`.
- `AuthError`: `NotFound`, `Forbidden`.
- `authorise(role: Option<Role>, action: Action) -> Result<(), AuthError>`, where `None` means the caller has
  no role in the club. Someone with no role gets `NotFound` for every action, so it looks like an unknown club.
  Any member may view members. Only a club admin may invite a coach; a coach gets `Forbidden`.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
