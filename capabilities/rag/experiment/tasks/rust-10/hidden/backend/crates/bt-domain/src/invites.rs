//! Invites: token, hash and the lifecycle (AC-11, AC-12).

use std::fmt;

use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use sha2::{Digest, Sha256};
use time::{Duration, OffsetDateTime};
use uuid::Uuid;

use crate::clubs::{ClubId, EmailAddress, Role};
use crate::identity::VerifiedEmail;

/// Default invite lifetime (decision D-5; `INVITE_TTL_HOURS` may override it, 1 to 720).
pub const DEFAULT_INVITE_TTL: Duration = Duration::hours(72);

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct InviteId(Uuid);

impl InviteId {
    pub fn new(id: Uuid) -> Self {
        Self(id)
    }

    pub fn as_uuid(&self) -> Uuid {
        self.0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InviteTokenError {
    Malformed,
}

/// 32 random bytes, sent once in the invite link. `Debug` never shows them.
#[derive(Clone, PartialEq, Eq)]
pub struct InviteToken([u8; 32]);

impl InviteToken {
    pub fn from_bytes(bytes: [u8; 32]) -> Self {
        Self(bytes)
    }

    /// Base64url without padding: 43 characters.
    pub fn encode(&self) -> String {
        URL_SAFE_NO_PAD.encode(self.0)
    }

    /// Strict inverse of `encode`: exactly 43 characters, canonical encoding.
    pub fn decode(s: &str) -> Result<Self, InviteTokenError> {
        if s.len() != 43 {
            return Err(InviteTokenError::Malformed);
        }
        let mut out = [0u8; 32];
        match URL_SAFE_NO_PAD.decode_slice(s, &mut out) {
            Ok(32) => Ok(Self(out)),
            _ => Err(InviteTokenError::Malformed),
        }
    }

    /// The only form stored: SHA-256 of the 32 bytes.
    pub fn hash(&self) -> InviteTokenHash {
        InviteTokenHash(Sha256::digest(self.0).into())
    }
}

impl fmt::Debug for InviteToken {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("InviteToken(<redacted>)")
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct InviteTokenHash([u8; 32]);

impl InviteTokenHash {
    pub fn from_bytes(bytes: [u8; 32]) -> Self {
        Self(bytes)
    }

    pub fn as_bytes(&self) -> &[u8; 32] {
        &self.0
    }
}

/// Stored status. `Expired` is never stored (see `InviteState`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InviteStatus {
    Pending,
    Accepted,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InviteState {
    Pending,
    Accepted,
    Expired,
}

/// An offer of the coach role. `email` is cleared once accepted.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Invite {
    pub club_id: ClubId,
    pub email: Option<EmailAddress>,
    pub status: InviteStatus,
    pub expires_at: OffsetDateTime,
}

impl Invite {
    /// A new pending invite; `None` when `now + ttl` is out of range.
    pub fn issue(
        club_id: ClubId,
        email: EmailAddress,
        now: OffsetDateTime,
        ttl: Duration,
    ) -> Option<Self> {
        Some(Self {
            club_id,
            email: Some(email),
            status: InviteStatus::Pending,
            expires_at: now.checked_add(ttl)?,
        })
    }

    /// Expiry is derived: pending and `now >= expires_at`. Accepted and expired are terminal.
    pub fn state(&self, now: OffsetDateTime) -> InviteState {
        match self.status {
            InviteStatus::Accepted => InviteState::Accepted,
            InviteStatus::Pending if now >= self.expires_at => InviteState::Expired,
            InviteStatus::Pending => InviteState::Pending,
        }
    }
}

/// Why an accept was refused. Internal (metrics, tests): the API gives one 404 for all.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InviteRefusal {
    AlreadyAccepted,
    Expired,
    EmailNotVerified,
    EmailMismatch,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Accepted {
    pub club_id: ClubId,
    pub role: Role,
}

/// Pure accept decision: succeeds only when pending, before expiry, with a verified
/// caller email equal to the invite email after `EmailAddress` normalisation.
pub fn decide_accept(
    invite: &Invite,
    now: OffsetDateTime,
    caller: Option<&VerifiedEmail>,
) -> Result<Accepted, InviteRefusal> {
    match invite.state(now) {
        InviteState::Accepted => return Err(InviteRefusal::AlreadyAccepted),
        InviteState::Expired => return Err(InviteRefusal::Expired),
        InviteState::Pending => {}
    }
    let caller = caller.ok_or(InviteRefusal::EmailNotVerified)?;
    let caller = EmailAddress::from_verified(caller).map_err(|_| InviteRefusal::EmailMismatch)?;
    if invite.email.as_ref() == Some(&caller) {
        Ok(Accepted {
            club_id: invite.club_id,
            role: Role::Coach,
        })
    } else {
        Err(InviteRefusal::EmailMismatch)
    }
}
