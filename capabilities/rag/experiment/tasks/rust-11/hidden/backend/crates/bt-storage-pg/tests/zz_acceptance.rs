//! Acceptance test for reading a person's clubs from Postgres.

use bt_domain::{AuditEntry, ClubId, ClubName, ClubStore, PersonDirectory, PersonId, Role};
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

#[sqlx::test]
async fn clubs_of_returns_only_that_persons_clubs_with_their_roles(pool: PgPool) {
    let store = PgStore::new(pool);
    let (a, b, none) = (
        person(&store, "a").await,
        person(&store, "b").await,
        person(&store, "none").await,
    );
    let mine = create_club(&store, "Mosman Rowing", a).await;
    let theirs = create_club(&store, "Thames RC", b).await;
    let mut tx = store.begin().await.unwrap();
    tx.insert_membership(theirs, a, Role::Coach, OffsetDateTime::now_utc())
        .await
        .unwrap();
    tx.commit().await.unwrap();
    let mut got = store.clubs_of(a).await.unwrap();
    got.sort_by_key(|(c, _, _)| c.as_uuid());
    let mut want = vec![
        (
            mine,
            ClubName::parse("Mosman Rowing").unwrap(),
            Role::ClubAdmin,
        ),
        (theirs, ClubName::parse("Thames RC").unwrap(), Role::Coach),
    ];
    want.sort_by_key(|(c, _, _)| c.as_uuid());
    assert_eq!(got, want);
    assert_eq!(
        store.clubs_of(b).await.unwrap(),
        [(
            theirs,
            ClubName::parse("Thames RC").unwrap(),
            Role::ClubAdmin
        )]
    );
    assert_eq!(store.clubs_of(none).await, Ok(vec![]));
}
