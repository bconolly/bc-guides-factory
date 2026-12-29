//! Ports the domain needs from the platform and storage. Adapters live in other crates.

use async_trait::async_trait;
use time::OffsetDateTime;

use crate::audit::AuditEntry;
use crate::clubs::{ClubId, ClubName, Role};
use crate::identity::PersonId;
use crate::invites::{Invite, InviteId, InviteTokenHash};

/// Port: the current time.
pub trait Clock: Send + Sync {
    fn now(&self) -> OffsetDateTime;
}

/// Port: secret randomness. Only this port may feed `InviteToken::from_bytes` (T10-sec-2).
pub trait SecretSource: Send + Sync {
    fn invite_secret(&self) -> [u8; 32];
}

/// Storage failure. No free text, so nothing sensitive can reach a log through it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StoreError {
    Unavailable,
    /// A uniqueness rule failed (the person already has a role in the club).
    Conflict,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Member {
    pub person_id: PersonId,
    pub role: Role,
    pub joined_at: OffsetDateTime,
}

/// An invite as stored: its id (for audit) and the invite itself. The store keeps the hash only.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StoredInvite {
    pub id: InviteId,
    pub invite: Invite,
}

/// Port: map an identity provider subject to a person, creating one on first sight.
#[async_trait]
pub trait PersonDirectory: Send + Sync {
    async fn resolve(&self, issuer: &str, subject: &str) -> Result<PersonId, StoreError>;
}

/// Port: club storage. Reads here; every change goes through a unit of work.
#[async_trait]
pub trait ClubStore: Send + Sync {
    async fn begin(&self) -> Result<Box<dyn ClubUnitOfWork>, StoreError>;
    async fn members(&self, club_id: ClubId) -> Result<Vec<Member>, StoreError>;
    async fn role_of(&self, club_id: ClubId, person: PersonId) -> Result<Option<Role>, StoreError>;
}

/// Port: one transaction. Dropping it without `commit` rolls everything back.
#[async_trait]
pub trait ClubUnitOfWork: Send {
    async fn role_of_for_share(
        &mut self,
        club_id: ClubId,
        person: PersonId,
    ) -> Result<Option<Role>, StoreError>;
    async fn insert_club(&mut self, club_id: ClubId, name: &ClubName) -> Result<(), StoreError>;
    async fn insert_membership(
        &mut self,
        club_id: ClubId,
        person: PersonId,
        role: Role,
        at: OffsetDateTime,
    ) -> Result<(), StoreError>;
    async fn insert_invite(
        &mut self,
        id: InviteId,
        hash: &InviteTokenHash,
        invite: &Invite,
    ) -> Result<(), StoreError>;
    async fn invite_for_update(
        &mut self,
        hash: &InviteTokenHash,
    ) -> Result<Option<StoredInvite>, StoreError>;
    async fn mark_invite_accepted(&mut self, id: InviteId) -> Result<(), StoreError>;
    async fn append_audit(&mut self, entry: &AuditEntry) -> Result<(), StoreError>;
    async fn commit(self: Box<Self>) -> Result<(), StoreError>;
}
