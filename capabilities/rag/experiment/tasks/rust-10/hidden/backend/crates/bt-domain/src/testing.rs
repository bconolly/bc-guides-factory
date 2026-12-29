//! In-memory adapters for tests in this and other crates (feature `test-support`).

use std::collections::HashMap;
use std::sync::{Arc, Mutex as StdMutex};

use async_trait::async_trait;
use time::{Duration, OffsetDateTime};
use tokio::sync::{Mutex, OwnedMutexGuard};
use uuid::Uuid;

use crate::audit::AuditEntry;
use crate::clubs::{ClubId, ClubName, Role};
use crate::identity::PersonId;
use crate::invites::{Invite, InviteId, InviteStatus, InviteTokenHash};
use crate::ports::*;

/// A clock that only moves when told.
pub struct FixedClock(StdMutex<OffsetDateTime>);

impl FixedClock {
    pub fn new(at: OffsetDateTime) -> Self {
        Self(StdMutex::new(at))
    }
    pub fn advance(&self, by: Duration) {
        *self.0.lock().unwrap() += by;
    }
}

impl Clock for FixedClock {
    fn now(&self) -> OffsetDateTime {
        *self.0.lock().unwrap()
    }
}

/// Distinct, predictable secrets: the n-th call gives 32 bytes of `n` (n starts at 1).
#[derive(Default)]
pub struct CountingSecrets(StdMutex<u8>);

impl SecretSource for CountingSecrets {
    fn invite_secret(&self) -> [u8; 32] {
        let mut n = self.0.lock().unwrap();
        *n = n.wrapping_add(1);
        [*n; 32]
    }
}

/// Where an armed fault fires.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Fault {
    AppendAudit,
    Commit,
}

/// Who issued and who accepted an invite, and when.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InviteMeta {
    pub created_by: PersonId,
    pub created_at: OffsetDateTime,
    pub accepted_by: Option<PersonId>,
    pub accepted_at: Option<OffsetDateTime>,
}

#[derive(Clone, Default)]
struct State {
    people: HashMap<(String, String), PersonId>,
    clubs: HashMap<ClubId, ClubName>,
    members: HashMap<(ClubId, PersonId), Member>,
    invites: HashMap<[u8; 32], StoredInvite>,
    invite_meta: HashMap<InviteId, InviteMeta>,
    audit: Vec<AuditEntry>,
    /// Audit entries written by each committed unit of work.
    commit_sizes: Vec<usize>,
}

/// In-memory `ClubStore` and `PersonDirectory`. A unit of work holds the lock and works on a
/// copy, so a dropped or failed one changes nothing.
#[derive(Clone, Default)]
pub struct InMemoryStore {
    state: Arc<Mutex<State>>,
    fault: Arc<StdMutex<Option<Fault>>>,
}

impl InMemoryStore {
    pub fn new() -> Self {
        Self::default()
    }
    /// The next write that reaches `at` fails with `Unavailable` (and disarms it).
    pub fn arm(&self, at: Fault) {
        *self.fault.lock().unwrap() = Some(at);
    }
    pub async fn audit_log(&self) -> Vec<AuditEntry> {
        self.state.lock().await.audit.clone()
    }
    pub async fn commit_sizes(&self) -> Vec<usize> {
        self.state.lock().await.commit_sizes.clone()
    }
    pub async fn invite_meta(&self, id: InviteId) -> Option<InviteMeta> {
        self.state.lock().await.invite_meta.get(&id).copied()
    }
    pub async fn invite_hashes(&self) -> Vec<[u8; 32]> {
        self.state.lock().await.invites.keys().copied().collect()
    }
}

#[async_trait]
impl PersonDirectory for InMemoryStore {
    async fn resolve(&self, issuer: &str, subject: &str) -> Result<PersonId, StoreError> {
        let mut s = self.state.lock().await;
        let key = (issuer.to_owned(), subject.to_owned());
        Ok(*s
            .people
            .entry(key)
            .or_insert_with(|| PersonId::new(Uuid::new_v4())))
    }
}

#[async_trait]
impl ClubStore for InMemoryStore {
    async fn begin(&self) -> Result<Box<dyn ClubUnitOfWork>, StoreError> {
        let guard = self.state.clone().lock_owned().await;
        Ok(Box::new(Tx {
            work: guard.clone(),
            audit_before: guard.audit.len(),
            guard,
            fault: self.fault.clone(),
        }))
    }
    async fn members_for(
        &self,
        club_id: ClubId,
        caller: PersonId,
    ) -> Result<Option<Vec<Member>>, StoreError> {
        let s = self.state.lock().await;
        if !s.members.contains_key(&(club_id, caller)) {
            return Ok(None);
        }
        Ok(Some(
            s.members
                .iter()
                .filter(|((c, _), _)| *c == club_id)
                .map(|(_, m)| *m)
                .collect(),
        ))
    }
    async fn role_of(&self, club_id: ClubId, person: PersonId) -> Result<Option<Role>, StoreError> {
        let s = self.state.lock().await;
        Ok(s.members.get(&(club_id, person)).map(|m| m.role))
    }
}

struct Tx {
    guard: OwnedMutexGuard<State>,
    work: State,
    fault: Arc<StdMutex<Option<Fault>>>,
    audit_before: usize,
}

impl Tx {
    fn fire(&self, at: Fault) -> Result<(), StoreError> {
        let mut f = self.fault.lock().unwrap();
        if *f == Some(at) {
            *f = None;
            return Err(StoreError::Unavailable);
        }
        Ok(())
    }
}

#[async_trait]
impl ClubUnitOfWork for Tx {
    async fn role_of_for_share(
        &mut self,
        club_id: ClubId,
        person: PersonId,
    ) -> Result<Option<Role>, StoreError> {
        Ok(self.work.members.get(&(club_id, person)).map(|m| m.role))
    }
    async fn insert_club(
        &mut self,
        club_id: ClubId,
        _created_by: PersonId,
        name: &ClubName,
        _at: OffsetDateTime,
    ) -> Result<(), StoreError> {
        self.work.clubs.insert(club_id, name.clone());
        Ok(())
    }
    async fn insert_membership(
        &mut self,
        club_id: ClubId,
        person: PersonId,
        role: Role,
        at: OffsetDateTime,
    ) -> Result<(), StoreError> {
        let m = Member {
            person_id: person,
            role,
            joined_at: at,
        };
        match self.work.members.insert((club_id, person), m) {
            None => Ok(()),
            Some(_) => Err(StoreError::Conflict),
        }
    }
    async fn insert_invite(
        &mut self,
        id: InviteId,
        hash: &InviteTokenHash,
        invite: &Invite,
        created_by: PersonId,
        at: OffsetDateTime,
    ) -> Result<(), StoreError> {
        self.work.invite_meta.insert(
            id,
            InviteMeta {
                created_by,
                created_at: at,
                accepted_by: None,
                accepted_at: None,
            },
        );
        let stored = StoredInvite {
            id,
            invite: invite.clone(),
        };
        self.work.invites.insert(*hash.as_bytes(), stored);
        Ok(())
    }
    async fn invite_for_update(
        &mut self,
        hash: &InviteTokenHash,
    ) -> Result<Option<StoredInvite>, StoreError> {
        Ok(self.work.invites.get(hash.as_bytes()).cloned())
    }
    async fn mark_invite_accepted(
        &mut self,
        id: InviteId,
        by: PersonId,
        at: OffsetDateTime,
    ) -> Result<(), StoreError> {
        let pending = self
            .work
            .invites
            .values_mut()
            .find(|s| s.id == id && s.invite.status == InviteStatus::Pending)
            .ok_or(StoreError::Unavailable)?;
        pending.invite.status = InviteStatus::Accepted;
        pending.invite.email = None;
        if let Some(m) = self.work.invite_meta.get_mut(&id) {
            m.accepted_by = Some(by);
            m.accepted_at = Some(at);
        }
        Ok(())
    }
    async fn append_audit(&mut self, entry: &AuditEntry) -> Result<(), StoreError> {
        self.fire(Fault::AppendAudit)?;
        self.work.audit.push(*entry);
        Ok(())
    }
    async fn commit(mut self: Box<Self>) -> Result<(), StoreError> {
        self.fire(Fault::Commit)?;
        let n = self.work.audit.len() - self.audit_before;
        self.work.commit_sizes.push(n);
        *self.guard = std::mem::take(&mut self.work);
        Ok(())
    }
}
