//! Audit entries: who, what, when, club (AC-14). The domain returns one with each change.

use time::OffsetDateTime;

use crate::clubs::{ClubId, Role};
use crate::identity::PersonId;
use crate::invites::InviteId;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AuditAction {
    ClubCreated,
    InviteCreated,
    InviteAccepted,
}

impl AuditAction {
    /// The stored value (database check values).
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::ClubCreated => "club_created",
            Self::InviteCreated => "invite_created",
            Self::InviteAccepted => "invite_accepted",
        }
    }
}

/// Holds ids only: never a name, email address or token.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct AuditEntry {
    pub club_id: ClubId,
    pub actor: PersonId,
    pub action: AuditAction,
    pub target: Option<PersonId>,
    pub invite_id: Option<InviteId>,
    pub role: Option<Role>,
    pub occurred_at: OffsetDateTime,
}

impl AuditEntry {
    pub fn club_created(club_id: ClubId, actor: PersonId, at: OffsetDateTime) -> Self {
        Self {
            club_id,
            actor,
            action: AuditAction::ClubCreated,
            target: None,
            invite_id: None,
            role: Some(Role::ClubAdmin),
            occurred_at: at,
        }
    }

    pub fn invite_created(
        club_id: ClubId,
        actor: PersonId,
        invite_id: InviteId,
        at: OffsetDateTime,
    ) -> Self {
        Self {
            club_id,
            actor,
            action: AuditAction::InviteCreated,
            target: None,
            invite_id: Some(invite_id),
            role: Some(Role::Coach),
            occurred_at: at,
        }
    }

    /// The acceptor is both actor and target.
    pub fn invite_accepted(
        club_id: ClubId,
        acceptor: PersonId,
        invite_id: InviteId,
        at: OffsetDateTime,
    ) -> Self {
        Self {
            club_id,
            actor: acceptor,
            action: AuditAction::InviteAccepted,
            target: Some(acceptor),
            invite_id: Some(invite_id),
            role: Some(Role::Coach),
            occurred_at: at,
        }
    }
}
