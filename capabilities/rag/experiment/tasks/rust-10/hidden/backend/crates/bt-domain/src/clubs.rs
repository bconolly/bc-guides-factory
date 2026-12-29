//! Clubs: the tenant, its names, email addresses, roles and authorisation (AC-10, AC-11, AC-13).

use std::fmt;

use uuid::Uuid;

use crate::identity::VerifiedEmail;

/// The tenant id; every club record carries one.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct ClubId(Uuid);

impl ClubId {
    pub fn new(id: Uuid) -> Self {
        Self(id)
    }

    pub fn as_uuid(&self) -> Uuid {
        self.0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ClubNameError {
    Empty,
    TooLong,
    ControlCharacter,
}

/// A club name: 1 to 100 characters (not bytes), no control characters. Kept as given.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ClubName(String);

impl ClubName {
    pub const MAX_CHARS: usize = 100;

    pub fn parse(raw: &str) -> Result<Self, ClubNameError> {
        let mut count = 0usize;
        for c in raw.chars() {
            if c.is_control() {
                return Err(ClubNameError::ControlCharacter);
            }
            count += 1;
            if count > Self::MAX_CHARS {
                return Err(ClubNameError::TooLong);
            }
        }
        if count == 0 {
            return Err(ClubNameError::Empty);
        }
        Ok(Self(raw.to_owned()))
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum EmailError {
    Invalid,
}

/// An email address in its one normal form, so two spellings of an address compare equal.
///
/// Matching rule (closes T9-sec-3): trim leading and trailing Unicode whitespace, then
/// ASCII lower-case the whole address. Nothing else is folded: other Unicode case
/// (for example the Kelvin sign), plus tags (`a+b`) and dots in the local part stay
/// distinct, so a near-identical address never matches. Whitespace or control
/// characters inside, a missing or second `@`, an empty side, a local part over 64
/// bytes or an address over 254 bytes are refused. `Debug` never shows the address.
#[derive(Clone, PartialEq, Eq)]
pub struct EmailAddress(String);

impl EmailAddress {
    pub fn parse(raw: &str) -> Result<Self, EmailError> {
        let s = raw.trim().to_ascii_lowercase();
        let (local, domain) = s.split_once('@').ok_or(EmailError::Invalid)?;
        let ok = !local.is_empty()
            && !domain.is_empty()
            && local.len() <= 64
            && s.len() <= 254
            && !domain.contains('@')
            && !s.chars().any(|c| c.is_whitespace() || c.is_control());
        if ok {
            Ok(Self(s))
        } else {
            Err(EmailError::Invalid)
        }
    }

    /// The caller's verified address in the same normal form as an invite address.
    pub fn from_verified(email: &VerifiedEmail) -> Result<Self, EmailError> {
        Self::parse(email.as_str())
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for EmailAddress {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("EmailAddress(<redacted>)")
    }
}

/// A person's single role in one club.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role {
    ClubAdmin,
    Coach,
}

impl Role {
    pub const ALL: [Role; 2] = [Role::ClubAdmin, Role::Coach];

    /// The stored value (database check values).
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::ClubAdmin => "club_admin",
            Self::Coach => "coach",
        }
    }
}

/// A club-scoped action to authorise.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Action {
    ViewMembers,
    InviteCoach,
}

impl Action {
    pub const ALL: [Action; 2] = [Action::ViewMembers, Action::InviteCoach];
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AuthError {
    /// No role in the club: same answer as an unknown club (AC-13).
    NotFound,
    /// A member without the needed role (AC-11).
    Forbidden,
}

/// Decide a club-scoped action from the caller's role in that club (`None` = not a member).
pub fn authorise(role: Option<Role>, action: Action) -> Result<(), AuthError> {
    match (role, action) {
        (None, _) => Err(AuthError::NotFound),
        (Some(_), Action::ViewMembers) | (Some(Role::ClubAdmin), Action::InviteCoach) => Ok(()),
        (Some(Role::Coach), Action::InviteCoach) => Err(AuthError::Forbidden),
    }
}
