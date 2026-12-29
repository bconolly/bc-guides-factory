//! Acceptance tests for the invite and accept routes.

use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use axum::Router;
use axum::body::{Body, to_bytes};
use axum::http::{HeaderMap, Request, StatusCode};
use bt_domain::testing::{CountingSecrets, FixedClock, InMemoryStore};
use bt_domain::{ClaimValue, ClubService, MfaRule, TokenRejected, TokenVerifier, VerifiedToken};
use serde_json::{Value, json};
use time::OffsetDateTime;
use tower::ServiceExt;

use bt_api::auth::Auth;
use bt_api::clubs::{ClubsState, routes};

/// Token `u1` is person 1 with verified email `u1@club.test`, and so on.
struct Fake;

#[async_trait]
impl TokenVerifier for Fake {
    async fn verify(&self, t: &str) -> Result<VerifiedToken, TokenRejected> {
        Ok(VerifiedToken {
            issuer: "https://issuer.test/".into(),
            subject: t.into(),
            email: Some(format!("{t}@club.test")),
            email_verified: ClaimValue::from(json!(!t.starts_with("unverified"))),
            mfa_evidence: ClaimValue::from(json!(["mfa"])),
        })
    }
}

struct Rig {
    app: Router,
    clock: Arc<FixedClock>,
}

fn rig() -> Rig {
    init_test_tracing();
    let store = InMemoryStore::new();
    let clock = Arc::new(FixedClock::new(OffsetDateTime::UNIX_EPOCH));
    let service = ClubService::new(
        Arc::new(store.clone()),
        clock.clone(),
        Arc::new(CountingSecrets::default()),
    );
    let mfa = MfaRule::new("amr", vec!["mfa".into()]).unwrap();
    let auth = Auth::new(Arc::new(Fake), Arc::new(store), mfa);
    let app = routes(ClubsState {
        auth: Arc::new(auth),
        service: Arc::new(service),
        link_base: "https://app.test/invite/".into(),
    })
    .layer(axum::middleware::from_fn(bt_api::telemetry::observe));
    Rig { app, clock }
}

struct Reply {
    status: StatusCode,
    headers: HeaderMap,
    body: String,
}

impl Reply {
    fn json(&self) -> Value {
        serde_json::from_str(&self.body).unwrap_or_else(|_| panic!("not json: {}", self.body))
    }
}

async fn call(app: &Router, method: &str, path: &str, token: Option<&str>, body: &str) -> Reply {
    let mut req = Request::builder().method(method).uri(path);
    if let Some(t) = token {
        req = req.header("authorization", format!("Bearer {t}"));
    }
    let req = req
        .header("content-type", "application/json")
        .body(Body::from(body.to_owned()))
        .unwrap();
    let res = app.clone().oneshot(req).await.unwrap();
    let (status, headers) = (res.status(), res.headers().clone());
    let bytes = to_bytes(res.into_body(), 64 * 1024).await.unwrap();
    Reply {
        status,
        headers,
        body: String::from_utf8(bytes.to_vec()).unwrap(),
    }
}

async fn new_club(app: &Router, token: &str) -> String {
    let r = call(
        app,
        "POST",
        "/v1/clubs",
        Some(token),
        r#"{"name":"Thames RC"}"#,
    )
    .await;
    r.json()["id"].as_str().unwrap().to_owned()
}

fn not_found(r: &Reply) {
    assert_eq!(r.status, StatusCode::NOT_FOUND, "{}", r.body);
    assert_eq!(r.body, r#"{"error":"not_found"}"#);
}

async fn invite(app: &Router, club: &str, by: &str, email: &str) -> Reply {
    let body = json!({ "email": email }).to_string();
    call(
        app,
        "POST",
        &format!("/v1/clubs/{club}/invites"),
        Some(by),
        &body,
    )
    .await
}

fn token_of(r: &Reply) -> String {
    let link = r.json()["link"].as_str().unwrap().to_owned();
    link.strip_prefix("https://app.test/invite/")
        .unwrap()
        .to_owned()
}

async fn accept(app: &Router, by: &str, token: &str) -> Reply {
    let body = json!({ "token": token }).to_string();
    call(app, "POST", "/v1/invites/accept", Some(by), &body).await
}

#[tokio::test]
async fn invite_returns_201_with_id_link_and_expiry() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    let r = invite(&app, &club, "u1", "u2@club.test").await;
    assert_eq!(r.status, StatusCode::CREATED, "{}", r.body);
    let v = r.json();
    assert!(uuid::Uuid::parse_str(v["invite_id"].as_str().unwrap()).is_ok());
    assert_eq!(token_of(&r).len(), 43);
    assert_eq!(v["expires_at"], "1970-01-04T00:00:00Z");
    assert_eq!(v.as_object().unwrap().len(), 3);
}

#[tokio::test]
async fn invite_by_a_coach_is_403_and_by_an_outsider_is_404() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    let t = token_of(&invite(&app, &club, "u1", "u2@club.test").await);
    assert_eq!(accept(&app, "u2", &t).await.status, StatusCode::OK);
    let coach = invite(&app, &club, "u2", "u3@club.test").await;
    assert_eq!(coach.status, StatusCode::FORBIDDEN);
    assert_eq!(coach.body, r#"{"error":"forbidden"}"#);
    let outsider = invite(&app, &club, "u3", "u4@club.test").await;
    let unknown = invite(
        &app,
        &uuid::Uuid::from_u128(7).to_string(),
        "u3",
        "u4@club.test",
    )
    .await;
    let junk = invite(&app, "not-a-uuid", "u3", "u4@club.test").await;
    for r in [&outsider, &unknown, &junk] {
        not_found(r);
    }
    assert_eq!(outsider.headers, junk.headers);
}

#[tokio::test]
async fn invite_with_a_bad_email_is_400_invalid_email() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    for body in [r#"{"email":"junk"}"#, r#"{"email":7}"#, "{}", "nope"] {
        let path = format!("/v1/clubs/{club}/invites");
        let r = call(&app, "POST", &path, Some("u1"), body).await;
        assert_eq!(r.status, StatusCode::BAD_REQUEST, "{body}");
        assert_eq!(r.body, r#"{"error":"invalid_email"}"#, "{body}");
    }
}

#[tokio::test]
async fn accept_makes_the_caller_a_coach() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    let t = token_of(&invite(&app, &club, "u1", "u2@club.test").await);
    let r = accept(&app, "u2", &t).await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    assert_eq!(r.json(), json!({"club_id": club, "role": "coach"}));
    let list = call(
        &app,
        "GET",
        &format!("/v1/clubs/{club}/members"),
        Some("u2"),
        "",
    )
    .await;
    assert_eq!(list.json()["members"].as_array().unwrap().len(), 2);
}

#[tokio::test]
async fn the_token_is_not_accepted_in_the_url() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    let t = token_of(&invite(&app, &club, "u1", "u2@club.test").await);
    for path in [
        format!("/v1/invites/accept/{t}"),
        format!("/v1/invites/accept?token={t}"),
    ] {
        let r = call(&app, "POST", &path, Some("u2"), "{}").await;
        assert_ne!(r.status, StatusCode::OK, "{path}");
        assert!(!r.body.contains("coach"));
    }
    assert_eq!(
        accept(&app, "u2", &t).await.status,
        StatusCode::OK,
        "token still unused"
    );
}

/// STRIDE row 80: every refusal is the same status, headers and body.
#[tokio::test]
async fn every_invite_refusal_gives_one_identical_404() {
    let Rig { app, clock } = rig();
    let club = new_club(&app, "u1").await;
    let used = token_of(&invite(&app, &club, "u1", "u2@club.test").await);
    let for_u3 = token_of(&invite(&app, &club, "u1", "u3@club.test").await);
    let for_unverified = token_of(&invite(&app, &club, "u1", "unverified4@club.test").await);
    let for_admin = token_of(&invite(&app, &club, "u1", "u1@club.test").await);
    let expiring = token_of(&invite(&app, &club, "u1", "u5@club.test").await);
    assert_eq!(accept(&app, "u2", &used).await.status, StatusCode::OK);
    let refusals = [
        ("unknown token", accept(&app, "u2", &"A".repeat(43)).await),
        ("malformed token", accept(&app, "u2", "nope").await),
        (
            "missing token",
            call(&app, "POST", "/v1/invites/accept", Some("u2"), "{}").await,
        ),
        ("already accepted", accept(&app, "u2", &used).await),
        ("email mismatch", accept(&app, "u2", &for_u3).await),
        (
            "unverified email",
            accept(&app, "unverified4", &for_unverified).await,
        ),
        ("already a member", accept(&app, "u1", &for_admin).await),
        ("expired", {
            clock.advance(time::Duration::hours(73));
            accept(&app, "u5", &expiring).await
        }),
    ];
    for (why, r) in &refusals {
        assert_eq!(r.status, StatusCode::NOT_FOUND, "{why}");
        assert_eq!(r.body, r#"{"error":"invite_not_available"}"#, "{why}");
        assert_eq!(r.headers, refusals[0].1.headers, "{why}");
    }
}

#[derive(Clone, Default)]
struct Buf(Arc<Mutex<Vec<u8>>>);

impl std::io::Write for Buf {
    fn write(&mut self, b: &[u8]) -> std::io::Result<usize> {
        self.0.lock().unwrap().extend_from_slice(b);
        Ok(b.len())
    }
    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

impl<'a> tracing_subscriber::fmt::MakeWriter<'a> for Buf {
    type Writer = Buf;
    fn make_writer(&'a self) -> Buf {
        self.clone()
    }
}

#[tokio::test]
async fn invite_token_email_and_link_never_reach_logs_or_spans() {
    let Rig { app, .. } = rig();
    let buf = Buf::default();
    let sub = tracing_subscriber::fmt()
        .json()
        .with_max_level(tracing::Level::TRACE)
        .with_span_list(true)
        .with_span_events(tracing_subscriber::fmt::format::FmtSpan::FULL)
        .with_writer(buf.clone())
        .finish();
    let _guard = tracing::subscriber::set_default(sub);
    let club = new_club(&app, "u1").await;
    let r = invite(&app, &club, "u1", "u2@club.test").await;
    let t = token_of(&r);
    accept(&app, "u2", &t).await;
    accept(&app, "u3", &t).await;
    call(
        &app,
        "GET",
        &format!("/v1/clubs/{club}/members"),
        Some("u1"),
        "",
    )
    .await;
    let logs = String::from_utf8(buf.0.lock().unwrap().clone()).unwrap();
    assert!(logs.contains("\"club_id\""), "logs were captured: {logs}");
    for secret in [t.as_str(), "club.test", "https://app.test", "Thames"] {
        assert!(!logs.contains(secret), "{secret} leaked: {logs}");
    }
}

/// A global TRACE subscriber, so that no other test thread makes tracing cache a callsite as never enabled.
fn init_test_tracing() {
    static ONCE: std::sync::Once = std::sync::Once::new();
    ONCE.call_once(|| {
        let sub = tracing_subscriber::fmt()
            .with_max_level(tracing::Level::TRACE)
            .with_writer(std::io::sink)
            .finish();
        let _ = tracing::subscriber::set_global_default(sub);
    });
}

#[tokio::test]
async fn the_invite_routes_need_a_bearer_token() {
    let Rig { app, .. } = rig();
    let id = uuid::Uuid::nil();
    for path in [
        format!("/v1/clubs/{id}/invites"),
        "/v1/invites/accept".to_owned(),
    ] {
        let r = call(&app, "POST", &path, None, "{}").await;
        assert_eq!(r.status, StatusCode::UNAUTHORIZED, "{path}");
        assert_eq!(r.headers["www-authenticate"], "Bearer");
        assert_eq!(r.body, "");
    }
}
