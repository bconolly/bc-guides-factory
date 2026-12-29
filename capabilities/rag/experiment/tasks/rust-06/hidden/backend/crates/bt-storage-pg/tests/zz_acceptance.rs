//! Storage tests on a real Postgres (`#[sqlx::test]`: a fresh database per test, migrations
//! applied). DATABASE_URL selects the server.

use bt_domain::{
    AuditEntry, ClubId, ClubName, ClubStore, PersonDirectory, PersonId, Role, StoreError,
};
use bt_storage_pg::PgStore;
use sqlx::PgPool;
use time::OffsetDateTime;
use uuid::Uuid;

async fn person(store: &PgStore, subject: &str) -> PersonId {
    store.resolve("https://idp.test", subject).await.unwrap()
}

async fn create_club(store: &PgStore, name: &str, admin: PersonId) -> ClubId {
    let club = ClubId::new(Uuid::new_v4());
    let now = OffsetDateTime::now_utc();
    let mut tx = store.begin().await.unwrap();
    tx.insert_club(club, admin, &ClubName::parse(name).unwrap(), now)
        .await
        .unwrap();
    tx.insert_membership(club, admin, Role::ClubAdmin, now)
        .await
        .unwrap();
    tx.append_audit(&AuditEntry::club_created(club, admin, now))
        .await
        .unwrap();
    tx.commit().await.unwrap();
    club
}

async fn count(pool: &PgPool, table: &str) -> i64 {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!("SELECT count(*) FROM {table}")))
        .fetch_one(pool)
        .await
        .unwrap()
}

#[sqlx::test]
async fn create_club_writes_club_admin_and_one_audit_row(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let admin = person(&store, "a").await;
    let club = create_club(&store, "Mosman Rowing", admin).await;
    assert_eq!(count(&pool, "clubs").await, 1);
    assert_eq!(store.role_of(club, admin).await, Ok(Some(Role::ClubAdmin)));
    let rows: Vec<(String, Option<String>, Uuid)> =
        sqlx::query_as("SELECT action, role, actor_person_id FROM audit_log")
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(
        rows,
        [(
            "club_created".to_owned(),
            Some("club_admin".to_owned()),
            admin.as_uuid()
        )]
    );
}

#[sqlx::test]
async fn failure_after_the_audit_insert_leaves_no_rows(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let admin = person(&store, "a").await;
    let club = ClubId::new(Uuid::new_v4());
    let now = OffsetDateTime::now_utc();
    let mut tx = store.begin().await.unwrap();
    tx.insert_club(club, admin, &ClubName::parse("X").unwrap(), now)
        .await
        .unwrap();
    tx.insert_membership(club, admin, Role::ClubAdmin, now)
        .await
        .unwrap();
    tx.append_audit(&AuditEntry::club_created(club, admin, now))
        .await
        .unwrap();
    assert_eq!(
        tx.insert_membership(club, admin, Role::Coach, now).await,
        Err(StoreError::Conflict)
    );
    drop(tx);
    for table in ["clubs", "memberships", "audit_log"] {
        assert_eq!(count(&pool, table).await, 0, "{table}");
    }
}

#[sqlx::test]
async fn audit_log_rejects_update_and_delete(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let admin = person(&store, "a").await;
    create_club(&store, "X", admin).await;
    assert!(
        sqlx::query("UPDATE audit_log SET role = 'coach'")
            .execute(&pool)
            .await
            .is_err()
    );
    assert!(
        sqlx::query("DELETE FROM audit_log")
            .execute(&pool)
            .await
            .is_err()
    );
    assert_eq!(count(&pool, "audit_log").await, 1);
}

#[sqlx::test]
async fn quote_laden_name_round_trips(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let admin = person(&store, "a").await;
    let name = r#"O'Brien "Rowing"; DROP TABLE clubs; -- \ $1 %"#;
    create_club(&store, name, admin).await;
    let stored: String = sqlx::query_scalar("SELECT name FROM clubs")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(stored, name);
}

#[sqlx::test]
async fn members_never_cross_clubs(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let (p1, p2) = (person(&store, "a").await, person(&store, "b").await);
    let a = create_club(&store, "A", p1).await;
    let b = create_club(&store, "B", p2).await;
    let of_a = store.members_for(a, p1).await.unwrap().unwrap();
    assert_eq!(
        of_a.iter()
            .map(|m| (m.person_id, m.role))
            .collect::<Vec<_>>(),
        [(p1, Role::ClubAdmin)]
    );
    assert_eq!(store.members_for(a, p2).await, Ok(None));
    assert_eq!(store.members_for(b, p1).await, Ok(None));
    let unknown = ClubId::new(Uuid::new_v4());
    assert_eq!(store.members_for(unknown, p1).await, Ok(None));
    assert_eq!(store.role_of(a, p2).await, Ok(None));
}

#[sqlx::test]
async fn same_email_other_issuer_is_new_person(pool: PgPool) {
    let store = PgStore::new(pool.clone());
    let email = "coach@example.test";
    let first = store.resolve("https://idp-one.test", email).await.unwrap();
    let again = store.resolve("https://idp-one.test", email).await.unwrap();
    let other = store.resolve("https://idp-two.test", email).await.unwrap();
    assert_eq!(first, again);
    assert_ne!(first, other);
    assert_eq!(count(&pool, "people").await, 2);
}
