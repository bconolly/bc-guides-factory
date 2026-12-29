//! Acceptance tests for the club routes.

use std::sync::Arc;

use async_trait::async_trait;
use axum::Router;
use axum::body::{Body, to_bytes};
use axum::http::{HeaderMap, Request, StatusCode};
use bt_api::auth::Auth;
use bt_api::clubs::{ClubsState, routes};
use bt_domain::testing::{CountingSecrets, FixedClock, InMemoryStore};
use bt_domain::{
    ClaimValue, ClubService, MfaRule, TokenRejected, TokenVerifier, VerifiedToken,
};
use serde_json::{Value, json};
use time::OffsetDateTime;
use tower::ServiceExt;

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

async fn call(
    app: &Router,
    method: &str,
    path: &str,
    token: Option<&str>,
    body: &str,
) -> Reply {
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

#[tokio::test]
async fn create_club_returns_201_with_id_and_name() {
    let Rig { app, .. } = rig();
    let r = call(
        &app,
        "POST",
        "/v1/clubs",
        Some("u1"),
        r#"{"name":" Thames RC "}"#,
    )
    .await;
    assert_eq!(r.status, StatusCode::CREATED, "{}", r.body);
    let v = r.json();
    assert_eq!(v["name"], "Thames RC");
    assert!(uuid::Uuid::parse_str(v["id"].as_str().unwrap()).is_ok());
    let list = call(
        &app,
        "GET",
        &format!("/v1/clubs/{}/members", v["id"].as_str().unwrap()),
        Some("u1"),
        "",
    )
    .await;
    assert_eq!(list.status, StatusCode::OK);
}

#[tokio::test]
async fn create_club_bad_name_or_body_is_400_invalid_name() {
    let Rig { app, .. } = rig();
    for body in [r#"{"name":""}"#, r#"{"name":5}"#, r#"{}"#, "not json", "[]"] {
        let r = call(&app, "POST", "/v1/clubs", Some("u1"), body).await;
        assert_eq!(r.status, StatusCode::BAD_REQUEST, "{body}");
        assert_eq!(r.body, r#"{"error":"invalid_name"}"#, "{body}");
    }
}

#[tokio::test]
async fn every_route_needs_a_bearer_token() {
    let Rig { app, .. } = rig();
    let id = uuid::Uuid::nil();
    for (m, p) in [
        ("POST", "/v1/clubs".to_owned()),
        ("GET", format!("/v1/clubs/{id}/members")),
    ] {
        let r = call(&app, m, &p, None, "{}").await;
        assert_eq!(r.status, StatusCode::UNAUTHORIZED, "{p}");
        assert_eq!(r.headers["www-authenticate"], "Bearer");
        assert_eq!(r.body, "");
    }
}

#[tokio::test]
async fn members_lists_person_role_and_joined_at_only() {
    let Rig { app, clock } = rig();
    let club = new_club(&app, "u1").await;
    clock.advance(time::Duration::hours(1));
    let r = call(
        &app,
        "GET",
        &format!("/v1/clubs/{club}/members"),
        Some("u1"),
        "",
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    let members = r.json()["members"].as_array().unwrap().clone();
    assert_eq!(members.len(), 1);
    let m = members[0].as_object().unwrap();
    let mut keys: Vec<_> = m.keys().map(String::as_str).collect();
    keys.sort();
    assert_eq!(keys, ["joined_at", "person_id", "role"]);
    assert_eq!(m["role"], "club_admin");
    assert_eq!(m["joined_at"], "1970-01-01T00:00:00Z");
}

#[tokio::test]
async fn outsider_unknown_and_non_uuid_club_give_one_404() {
    let Rig { app, .. } = rig();
    let club = new_club(&app, "u1").await;
    let outsider = call(
        &app,
        "GET",
        &format!("/v1/clubs/{club}/members"),
        Some("u2"),
        "",
    )
    .await;
    let unknown = call(
        &app,
        "GET",
        &format!("/v1/clubs/{}/members", uuid::Uuid::from_u128(7)),
        Some("u2"),
        "",
    )
    .await;
    let junk = call(&app, "GET", "/v1/clubs/not-a-uuid/members", Some("u2"), "").await;
    for r in [&outsider, &unknown, &junk] {
        not_found(r);
    }
    assert_eq!(outsider.headers, unknown.headers);
    assert_eq!(outsider.headers, junk.headers);
}
