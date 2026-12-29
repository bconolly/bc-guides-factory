//! `ClubService`: create a club, invite a coach, accept an invite, list members (AC-10 to AC-14).
//! Every change is one unit of work holding exactly one audit entry.

use std::fmt;
use std::sync::Arc;

use time::OffsetDateTime;
use uuid::Uuid;

use crate::audit::AuditEntry;
use crate::clubs::{Action, AuthError, ClubId, ClubName, EmailAddress, Role, authorise};
use crate::identity::Principal;
use crate::invites::{
    Accepted, DEFAULT_INVITE_TTL, Invite, InviteId, InviteRefusal, InviteToken, decide_accept,
};
use crate::ports::{Clock, ClubStore, Member, SecretSource, StoreError};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ServiceError {
    InvalidName,
    InvalidEmail,
    /// No role in the club, or no such club (AC-13).
    NotFound,
    /// A club member without the admin role (AC-11).
    Forbidden,
    /// Unknown or malformed invite token.
    InviteNotFound,
    /// Known invite refused; the API shows the same 404 as for unknown (internal detail).
    InviteRefused(InviteRefusal),
    AlreadyMember,
    Unavailable,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CreatedClub {
    pub club_id: ClubId,
}

/// The one time the raw token is seen. `Debug` redacts it.
#[derive(Clone, PartialEq, Eq)]
pub struct IssuedInvite {
    pub invite_id: InviteId,
    pub token: String,
    pub expires_at: OffsetDateTime,
}

impl fmt::Debug for IssuedInvite {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("IssuedInvite(<redacted>)")
    }
}

pub struct ClubService {
    store: Arc<dyn ClubStore>,
    clock: Arc<dyn Clock>,
    secrets: Arc<dyn SecretSource>,
}

impl ClubService {
    pub fn new(
        store: Arc<dyn ClubStore>,
        clock: Arc<dyn Clock>,
        secrets: Arc<dyn SecretSource>,
    ) -> Self {
        Self {
            store,
            clock,
            secrets,
        }
    }

    pub async fn create_club(
        &self,
        caller: &Principal,
        name: &str,
    ) -> Result<CreatedClub, ServiceError> {
        let name = ClubName::parse(name).map_err(|_| ServiceError::InvalidName)?;
        let (club_id, now) = (ClubId::new(Uuid::new_v4()), self.clock.now());
        let mut tx = self.store.begin().await?;
        tx.insert_club(club_id, caller.person_id, &name, now)
            .await?;
        tx.insert_membership(club_id, caller.person_id, Role::ClubAdmin, now)
            .await?;
        tx.append_audit(&AuditEntry::club_created(club_id, caller.person_id, now))
            .await?;
        tx.commit().await?;
        Ok(CreatedClub { club_id })
    }

    pub async fn invite_coach(
        &self,
        caller: &Principal,
        club: ClubId,
        email: &str,
    ) -> Result<IssuedInvite, ServiceError> {
        let now = self.clock.now();
        let mut tx = self.store.begin().await?;
        let role = tx.role_of_for_share(club, caller.person_id).await?;
        authorise(role, Action::InviteCoach).map_err(auth_error)?;
        let email = EmailAddress::parse(email).map_err(|_| ServiceError::InvalidEmail)?;
        let invite =
            Invite::issue(club, email, now, DEFAULT_INVITE_TTL).ok_or(ServiceError::Unavailable)?;
        let token = InviteToken::from_bytes(self.secrets.invite_secret());
        let id = InviteId::new(Uuid::new_v4());
        tx.insert_invite(id, &token.hash(), &invite, caller.person_id, now)
            .await?;
        tx.append_audit(&AuditEntry::invite_created(club, caller.person_id, id, now))
            .await?;
        tx.commit().await?;
        Ok(IssuedInvite {
            invite_id: id,
            token: token.encode(),
            expires_at: invite.expires_at,
        })
    }

    pub async fn accept_invite(
        &self,
        caller: &Principal,
        token: &str,
    ) -> Result<Accepted, ServiceError> {
        let hash = InviteToken::decode(token)
            .map_err(|_| ServiceError::InviteNotFound)?
            .hash();
        let now = self.clock.now();
        let mut tx = self.store.begin().await?;
        let stored = tx
            .invite_for_update(&hash)
            .await?
            .ok_or(ServiceError::InviteNotFound)?;
        let accepted = decide_accept(&stored.invite, now, caller.verified_email.as_ref())
            .map_err(ServiceError::InviteRefused)?;
        match tx
            .insert_membership(accepted.club_id, caller.person_id, accepted.role, now)
            .await
        {
            Err(StoreError::Conflict) => return Err(ServiceError::AlreadyMember),
            other => other?,
        }
        tx.mark_invite_accepted(stored.id, caller.person_id, now)
            .await?;
        let entry = AuditEntry::invite_accepted(accepted.club_id, caller.person_id, stored.id, now);
        tx.append_audit(&entry).await?;
        tx.commit().await?;
        Ok(accepted)
    }

    pub async fn list_members(
        &self,
        caller: &Principal,
        club: ClubId,
    ) -> Result<Vec<Member>, ServiceError> {
        let members = self.store.members_for(club, caller.person_id).await?;
        let role = members
            .as_ref()
            .and_then(|m| m.iter().find(|m| m.person_id == caller.person_id))
            .map(|m| m.role);
        authorise(role, Action::ViewMembers).map_err(auth_error)?;
        Ok(members.unwrap_or_default())
    }
}

fn auth_error(e: AuthError) -> ServiceError {
    match e {
        AuthError::NotFound => ServiceError::NotFound,
        AuthError::Forbidden => ServiceError::Forbidden,
    }
}

impl From<StoreError> for ServiceError {
    fn from(_: StoreError) -> Self {
        Self::Unavailable
    }
}
