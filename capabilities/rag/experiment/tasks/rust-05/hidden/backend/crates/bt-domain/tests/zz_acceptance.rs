//! Acceptance tests for the club service.

use std::sync::Arc;

use bt_domain::testing::{CountingSecrets, Fault, FixedClock, InMemoryStore};
use bt_domain::{
    AuditAction, ClubService, ClubStore, InviteRefusal, InviteToken, PersonId, Principal, Role,
    ServiceError, VerifiedEmail,
};
use serde_json::json;
use time::{Duration, OffsetDateTime};
use uuid::Uuid;

fn person(n: u128, email: Option<&str>) -> Principal {
    let v = email.and_then(|e| VerifiedEmail::from_claims(Some(e), &json!(true).into()));
    Principal::new(PersonId::new(Uuid::from_u128(n)), v)
}

fn rig() -> (ClubService, InMemoryStore, Arc<FixedClock>) {
    let store = InMemoryStore::new();
    let clock = Arc::new(FixedClock::new(OffsetDateTime::UNIX_EPOCH));
    let svc = ClubService::new(
        Arc::new(store.clone()),
        clock.clone(),
        Arc::new(CountingSecrets::default()),
    );
    (svc, store, clock)
}

#[tokio::test]
async fn create_club_makes_caller_admin_with_one_audit_entry() {
    let (svc, store, _) = rig();
    let a = person(1, None);
    let c = svc.create_club(&a, "Thames RC").await.unwrap();
    assert_eq!(
        store.role_of(c.club_id, a.person_id).await,
        Ok(Some(Role::ClubAdmin))
    );
    let log = store.audit_log().await;
    assert_eq!(log.len(), 1);
    assert_eq!(
        (log[0].action, log[0].actor, log[0].club_id),
        (AuditAction::ClubCreated, a.person_id, c.club_id)
    );
    assert_eq!(
        svc.create_club(&a, "").await,
        Err(ServiceError::InvalidName)
    );
    assert_eq!(store.commit_sizes().await, [1]);
}

#[tokio::test]
async fn invite_returns_the_token_once_and_stores_only_its_hash() {
    let (svc, store, _) = rig();
    let (a, coach) = (person(1, None), person(2, Some("c@x.test")));
    let club = svc.create_club(&a, "Thames RC").await.unwrap().club_id;
    assert_eq!(
        svc.invite_coach(&coach, club, "c@x.test").await,
        Err(ServiceError::NotFound)
    );
    let inv = svc.invite_coach(&a, club, " C@X.test ").await.unwrap();
    let token = InviteToken::from_bytes([1; 32]);
    assert_eq!(inv.token.len(), 43);
    assert_eq!(
        inv.token,
        token.encode(),
        "token comes from the SecretSource"
    );
    assert_eq!(store.invite_hashes().await, [*token.hash().as_bytes()]);
    assert_eq!(
        inv.expires_at,
        OffsetDateTime::UNIX_EPOCH + Duration::hours(72)
    );
    assert_eq!(
        svc.invite_coach(&a, club, "junk").await,
        Err(ServiceError::InvalidEmail)
    );
    let acc = svc.accept_invite(&coach, &inv.token).await.unwrap();
    assert_eq!((acc.club_id, acc.role), (club, Role::Coach));
    assert_eq!(
        svc.invite_coach(&coach, club, "d@x.test").await,
        Err(ServiceError::Forbidden)
    );
    let members = svc.list_members(&coach, club).await.unwrap();
    assert_eq!(members.len(), 2);
    assert_eq!(
        svc.list_members(&person(9, None), club).await,
        Err(ServiceError::NotFound)
    );
    assert_eq!(
        svc.accept_invite(&coach, &inv.token).await,
        Err(ServiceError::InviteRefused(InviteRefusal::AlreadyAccepted))
    );
    assert_eq!(
        svc.accept_invite(&coach, "nope").await,
        Err(ServiceError::InviteNotFound)
    );
    assert_eq!(store.commit_sizes().await, [1, 1, 1]);
}

#[tokio::test]
async fn a_failed_write_commits_nothing() {
    let (svc, store, _) = rig();
    let a = person(1, None);
    for at in [Fault::AppendAudit, Fault::Commit] {
        store.arm(at);
        assert_eq!(
            svc.create_club(&a, "Thames RC").await,
            Err(ServiceError::Unavailable)
        );
        assert!(store.audit_log().await.is_empty());
        assert!(store.commit_sizes().await.is_empty());
    }
    assert!(svc.create_club(&a, "Thames RC").await.is_ok());
}
