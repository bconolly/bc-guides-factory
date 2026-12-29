//! Acceptance tests for listing my clubs: the route and the service.

use std::sync::Arc;

use async_trait::async_trait;
use axum::Router;
use axum::body::{Body, to_bytes};
use axum::http::{HeaderMap, Request, StatusCode};
use bt_api::auth::Auth;
use bt_api::clubs::{ClubsState, routes};
use bt_domain::testing::{CountingSecrets, FixedClock, InMemoryStore};
use bt_domain::{ClaimValue, ClubService, MfaRule, TokenRejected, TokenVerifier, VerifiedToken};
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
}

fn rig() -> Rig {
    let store = InMemoryStore::new();
    let clock = Arc::new(FixedClock::new(OffsetDateTime::UNIX_EPOCH));
    let service = ClubService::new(
        Arc::new(store.clone()),
        clock,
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
    Rig { app }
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

#[tokio::test]
async fn every_route_needs_a_bearer_token() {
    let Rig { app, .. } = rig();
    let id = uuid::Uuid::nil();
    for (m, p) in [
        ("POST", "/v1/clubs".to_owned()),
        ("POST", format!("/v1/clubs/{id}/invites")),
        ("POST", "/v1/invites/accept".to_owned()),
        ("GET", format!("/v1/clubs/{id}/members")),
        ("GET", "/v1/me/clubs".to_owned()),
    ] {
        let r = call(&app, m, &p, None, "{}").await;
        assert_eq!(r.status, StatusCode::UNAUTHORIZED, "{p}");
        assert_eq!(r.headers["www-authenticate"], "Bearer");
        assert_eq!(r.body, "");
    }
}

#[tokio::test]
async fn me_clubs_lists_own_clubs_by_name_and_is_empty_for_none() {
    let Rig { app, .. } = rig();
    for (token, name) in [("u1", "Zed RC"), ("u1", "Alpha RC"), ("u2", "Other RC")] {
        let body = json!({ "name": name }).to_string();
        call(&app, "POST", "/v1/clubs", Some(token), &body).await;
    }
    let r = call(&app, "GET", "/v1/me/clubs", Some("u1"), "").await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    let clubs = r.json()["clubs"].as_array().unwrap().clone();
    let names: Vec<_> = clubs.iter().map(|c| c["name"].as_str().unwrap()).collect();
    assert_eq!(names, ["Alpha RC", "Zed RC"]);
    for c in &clubs {
        let mut keys: Vec<_> = c.as_object().unwrap().keys().map(String::as_str).collect();
        keys.sort();
        assert_eq!(keys, ["id", "name", "role"]);
        assert_eq!(c["role"], "club_admin");
        assert!(uuid::Uuid::parse_str(c["id"].as_str().unwrap()).is_ok());
    }
    let none = call(&app, "GET", "/v1/me/clubs", Some("u3"), "").await;
    assert_eq!(
        (none.status, none.body.as_str()),
        (StatusCode::OK, r#"{"clubs":[]}"#)
    );
}

mod service {
    use std::sync::Arc;

    use bt_domain::testing::{CountingSecrets, FixedClock, InMemoryStore};
    use bt_domain::{ClubService, PersonId, Principal, Role};
    use time::OffsetDateTime;
    use uuid::Uuid;

    fn person(n: u128) -> Principal {
        Principal::new(PersonId::new(Uuid::from_u128(n)), None)
    }

    fn rig() -> ClubService {
        ClubService::new(
            Arc::new(InMemoryStore::new()),
            Arc::new(FixedClock::new(OffsetDateTime::UNIX_EPOCH)),
            Arc::new(CountingSecrets::default()),
        )
    }

    #[tokio::test]
    async fn my_clubs_lists_only_the_callers_clubs_sorted_by_name() {
        let svc = rig();
        let (a, b, none) = (person(1), person(2), person(3));
        let zed = svc.create_club(&a, "Zed RC").await.unwrap();
        let alpha = svc.create_club(&a, "alpha RC").await.unwrap();
        let other = svc.create_club(&b, "Mid RC").await.unwrap();
        let got = svc.my_clubs(&a).await.unwrap();
        assert_eq!(
            got,
            [
                (zed.club_id, zed.name.clone(), Role::ClubAdmin),
                (alpha.club_id, alpha.name.clone(), Role::ClubAdmin),
            ]
        );
        assert_eq!(
            svc.my_clubs(&b).await.unwrap(),
            [(other.club_id, other.name, Role::ClubAdmin)]
        );
        assert_eq!(svc.my_clubs(&none).await, Ok(vec![]));
    }

    #[tokio::test]
    async fn my_clubs_with_the_same_name_are_ordered_by_id() {
        let svc = rig();
        let a = person(1);
        let mut ids = Vec::new();
        for _ in 0..8 {
            ids.push(svc.create_club(&a, "Twin RC").await.unwrap().club_id);
        }
        ids.sort_by_key(|c| c.as_uuid());
        let got: Vec<_> = svc
            .my_clubs(&a)
            .await
            .unwrap()
            .iter()
            .map(|c| c.0)
            .collect();
        assert_eq!(got, ids);
    }
}
