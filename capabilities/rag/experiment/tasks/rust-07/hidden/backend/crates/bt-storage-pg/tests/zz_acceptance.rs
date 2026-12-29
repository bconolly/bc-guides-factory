//! Invite storage on a real Postgres (`#[sqlx::test]`). DATABASE_URL selects the server.

use bt_domain::{
    AuditEntry, ClubId, ClubName, ClubStore, EmailAddress, Invite, InviteId, InviteStatus,
    InviteToken, InviteTokenHash, PersonDirectory, PersonId, Role, StoreError,
};
use bt_storage_pg::PgStore;
use sqlx::PgPool;
use time::{Duration, OffsetDateTime};
use uuid::Uuid;

const EMAIL: &str = "coach@example.test";

/// Whole microseconds, which is what `timestamptz` keeps, so stored times compare exactly.
fn now() -> OffsetDateTime {
    let at = OffsetDateTime::now_utc();
    at.replace_nanosecond(at.nanosecond() / 1_000 * 1_000)
        .unwrap()
}

async fn person(store: &PgStore, subject: &str) -> PersonId {
    store.resolve("https://idp.test", subject).await.unwrap()
}

async fn count(pool: &PgPool, table: &str) -> i64 {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!("SELECT count(*) FROM {table}")))
        .fetch_one(pool)
        .await
        .unwrap()
}

/// A club with its admin, and one pending invite issued by the admin.
struct Fixture {
    club: ClubId,
    admin: PersonId,
    id: InviteId,
    token: InviteToken,
    expires_at: OffsetDateTime,
}

async fn fixture(store: &PgStore) -> Fixture {
    let admin = person(store, "admin").await;
    let club = ClubId::new(Uuid::new_v4());
    let at = now();
    let mut tx = store.begin().await.unwrap();
    tx.insert_club(club, admin, &ClubName::parse("Mosman").unwrap(), at)
        .await
        .unwrap();
    tx.insert_membership(club, admin, Role::ClubAdmin, at)
        .await
        .unwrap();
    tx.append_audit(&AuditEntry::club_created(club, admin, at))
        .await
        .unwrap();
    let token = InviteToken::from_bytes([7; 32]);
    let id = InviteId::new(Uuid::new_v4());
    let invite = Invite::issue(
        club,
        EmailAddress::parse(EMAIL).unwrap(),
        at,
        Duration::hours(72),
    )
    .unwrap();
    let expires_at = invite.expires_at;
    tx.insert_invite(id, &token.hash(), &invite, admin, at)
        .await
        .unwrap();
    tx.append_audit(&AuditEntry::invite_created(club, admin, id, at))
        .await
        .unwrap();
    tx.commit().await.unwrap();
    Fixture {
        club,
        admin,
        id,
        token,
        expires_at,
    }
}

/// The service's accept sequence, one unit of work.
async fn accept(store: &PgStore, f: &Fixture, who: PersonId) -> Result<(), StoreError> {
    accept_at(store, f, who, now()).await
}

async fn accept_at(
    store: &PgStore,
    f: &Fixture,
    who: PersonId,
    at: OffsetDateTime,
) -> Result<(), StoreError> {
    let mut tx = store.begin().await?;
    let stored = tx
        .invite_for_update(&f.token.hash())
        .await?
        .ok_or(StoreError::Unavailable)?;
    if stored.invite.status != InviteStatus::Pending {
        return Err(StoreError::Conflict);
    }
    tx.insert_membership(f.club, who, Role::Coach, at).await?;
    tx.mark_invite_accepted(stored.id, who, at).await?;
    tx.append_audit(&AuditEntry::invite_accepted(f.club, who, stored.id, at))
        .await?;
    tx.commit().await
}

#[sqlx::test]
async fn only_hash_is_stored(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    let stored: Vec<u8> = sqlx::query_scalar("SELECT token_hash FROM invites")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(stored, f.token.hash().as_bytes());
    let raw_hits: i64 = sqlx::query_scalar("SELECT count(*) FROM invites WHERE token_hash = $1")
        .bind([7u8; 32].as_slice())
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(raw_hits, 0);
    let as_text: String = sqlx::query_scalar("SELECT i::text FROM invites i")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert!(!as_text.contains(&f.token.encode()));
}

#[sqlx::test]
async fn invite_round_trips_and_unknown_hash_is_none(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    let mut tx = store.begin().await.unwrap();
    let got = tx
        .invite_for_update(&f.token.hash())
        .await
        .unwrap()
        .unwrap();
    assert_eq!(got.id, f.id);
    assert_eq!(got.invite.club_id, f.club);
    assert_eq!(got.invite.expires_at, f.expires_at);
    assert_eq!(got.invite.status, InviteStatus::Pending);
    assert_eq!(got.invite.email, Some(EmailAddress::parse(EMAIL).unwrap()));
    let unknown = InviteTokenHash::from_bytes([9; 32]);
    assert_eq!(tx.invite_for_update(&unknown).await, Ok(None));
}

#[sqlx::test]
async fn accept_clears_the_email_and_records_who_and_when(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    let coach = person(&store, "coach").await;
    let at = now() - Duration::hours(1);
    accept_at(&store, &f, coach, at).await.unwrap();
    let accepted_at: OffsetDateTime = sqlx::query_scalar("SELECT accepted_at FROM invites")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(accepted_at, at);
    let row: (String, Option<String>, Option<Uuid>, bool) =
        sqlx::query_as("SELECT status, email, accepted_by, accepted_at IS NOT NULL FROM invites")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(
        row,
        ("accepted".to_owned(), None, Some(coach.as_uuid()), true)
    );
    assert_eq!(store.role_of(f.club, coach).await, Ok(Some(Role::Coach)));
    assert_eq!(count(&pool, "audit_log").await, 3);
    let mut tx = store.begin().await.unwrap();
    assert_eq!(
        tx.mark_invite_accepted(f.id, coach, now()).await,
        Err(StoreError::Unavailable)
    );
}

#[sqlx::test]
async fn already_member_rolls_back_with_no_audit_row(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    assert_eq!(accept(&store, &f, f.admin).await, Err(StoreError::Conflict));
    let row: (String, Option<String>) = sqlx::query_as("SELECT status, email FROM invites")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(row, ("pending".to_owned(), Some(EMAIL.to_owned())));
    assert_eq!(count(&pool, "memberships").await, 1);
    assert_eq!(count(&pool, "audit_log").await, 2);
}

#[sqlx::test]
async fn concurrent_accepts_make_one_membership(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    let (a, b) = (person(&store, "a").await, person(&store, "b").await);
    let (ra, rb) = tokio::join!(accept(&store, &f, a), accept(&store, &f, b));
    assert_eq!([ra.is_ok(), rb.is_ok()].iter().filter(|ok| **ok).count(), 1);
    assert_eq!(ra.and(rb), Err(StoreError::Conflict));
    assert_eq!(count(&pool, "memberships").await, 2, "admin plus one coach");
    let accepted: i64 =
        sqlx::query_scalar("SELECT count(*) FROM audit_log WHERE action = 'invite_accepted'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(accepted, 1);
}

#[sqlx::test]
async fn invites_role_is_fixed_to_coach_and_other_checks_hold(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let f = fixture(&store).await;
    let insert = |role: &'static str, hash: Vec<u8>, status: &'static str| {
        let pool = pool.clone();
        async move {
            sqlx::query(
                "INSERT INTO invites (id, club_id, token_hash, role, status, created_by, \
                 created_at, expires_at) VALUES ($1, $2, $3, $4, $5, $6, now(), now())",
            )
            .bind(Uuid::new_v4())
            .bind(f.club.as_uuid())
            .bind(hash)
            .bind(role)
            .bind(status)
            .bind(f.admin.as_uuid())
            .execute(&pool)
            .await
        }
    };
    assert!(insert("coach", vec![1; 32], "pending").await.is_ok());
    assert!(insert("club_admin", vec![2; 32], "pending").await.is_err());
    assert!(
        insert("coach", vec![3; 31], "pending").await.is_err(),
        "hash length"
    );
    assert!(
        insert("coach", vec![1; 32], "pending").await.is_err(),
        "hash unique"
    );
    assert!(
        insert("coach", vec![4; 32], "bogus").await.is_err(),
        "status"
    );
    assert!(insert("coach", vec![5; 32], "accepted").await.is_err());
}

#[sqlx::test]
async fn audit_log_rejects_truncate(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    fixture(&store).await;
    assert!(
        sqlx::query("TRUNCATE audit_log")
            .execute(&pool)
            .await
            .is_err()
    );
    assert_eq!(count(&pool, "audit_log").await, 2);
}

#[sqlx::test]
async fn a_second_reader_of_an_invite_waits_for_the_first_to_finish(pool: PgPool) {
    let store = PgStore::new(pool);
    let f = fixture(&store).await;
    let coach = person(&store, "coach").await;
    let hash = f.token.hash();
    let mut first = store.begin().await.unwrap();
    let mut second = store.begin().await.unwrap();
    first.invite_for_update(&hash).await.unwrap().unwrap();
    let mut read = std::pin::pin!(second.invite_for_update(&hash));
    let early = tokio::time::timeout(std::time::Duration::from_millis(500), &mut read).await;
    assert!(early.is_err(), "the second reader did not wait");
    first
        .mark_invite_accepted(f.id, coach, now())
        .await
        .unwrap();
    first.commit().await.unwrap();
    let got = read.await.unwrap().unwrap();
    assert_eq!(got.invite.status, InviteStatus::Accepted);
    assert_eq!(got.invite.email, None);
}
