//! Acceptance tests for the health routes, the request timeout and the body limit.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use async_trait::async_trait;
use std::sync::Arc;

use axum::body::{Body, to_bytes};
use axum::http::{Request, StatusCode};
use bt_domain::{DependencyProbe, ProbeOutcome};
use tower::ServiceExt;

use bt_api::{AppState, router};
use bt_domain::ReadinessService;

struct Fake {
    outcome: ProbeOutcome,
    delay: Duration,
    calls: Arc<AtomicUsize>,
}

#[async_trait]
impl DependencyProbe for Fake {
    fn name(&self) -> &'static str {
        "secret_probe_name"
    }
    async fn check(&self) -> ProbeOutcome {
        self.calls.fetch_add(1, Ordering::SeqCst);
        tokio::time::sleep(self.delay).await;
        self.outcome
    }
}

fn app(outcome: ProbeOutcome, delay: Duration) -> (axum::Router, Arc<AtomicUsize>) {
    let calls = Arc::new(AtomicUsize::new(0));
    let probe = Fake {
        outcome,
        delay,
        calls: calls.clone(),
    };
    let readiness = ReadinessService::new(vec![Arc::new(probe)]);
    let state = AppState {
        readiness: Arc::new(readiness),
    };
    (router(state), calls)
}

async fn get(app: axum::Router, path: &str) -> (StatusCode, String) {
    let req = Request::get(path).body(Body::empty()).unwrap();
    let res = app.oneshot(req).await.unwrap();
    let status = res.status();
    let bytes = to_bytes(res.into_body(), 1024).await.unwrap();
    (status, String::from_utf8(bytes.to_vec()).unwrap())
}

#[tokio::test]
async fn live_returns_ok_without_calling_probe() {
    let (app, calls) = app(ProbeOutcome::Down, Duration::ZERO);
    let (status, body) = get(app, "/health/live").await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body, r#"{"status":"ok"}"#);
    assert_eq!(calls.load(Ordering::SeqCst), 0);
}

#[tokio::test]
async fn ready_200_when_probe_up() {
    let (app, calls) = app(ProbeOutcome::Up, Duration::ZERO);
    let (status, body) = get(app, "/health/ready").await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body, r#"{"status":"ready"}"#);
    assert_eq!(calls.load(Ordering::SeqCst), 1);
}

#[tokio::test]
async fn ready_503_has_no_detail() {
    let (app, _) = app(ProbeOutcome::Down, Duration::ZERO);
    let (status, body) = get(app, "/health/ready").await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(body, r#"{"status":"not_ready"}"#);
}

#[tokio::test(start_paused = true)]
async fn ready_times_out_slow_probe() {
    let (app, _) = app(ProbeOutcome::Up, Duration::from_secs(3600));
    let (status, body) = get(app, "/health/ready").await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(body, r#"{"status":"not_ready"}"#);
}

#[tokio::test]
async fn oversized_body_is_rejected() {
    let (app, _) = app(ProbeOutcome::Up, Duration::ZERO);
    let req = Request::get("/health/live")
        .header("content-length", 65 * 1024)
        .body(Body::from(vec![0u8; 65 * 1024]))
        .unwrap();
    let res = app.oneshot(req).await.unwrap();
    assert_eq!(res.status(), StatusCode::PAYLOAD_TOO_LARGE);
}

async fn get_ready_with_probe_taking(delay: Duration) -> (StatusCode, String) {
    let probe = Fake {
        outcome: ProbeOutcome::Up,
        delay,
        calls: Arc::new(AtomicUsize::new(0)),
    };
    let readiness =
        ReadinessService::new(vec![Arc::new(probe)]).with_timeout(Duration::from_secs(3600));
    let app = router(AppState {
        readiness: Arc::new(readiness),
    });
    get(app, "/health/ready").await
}

#[tokio::test(start_paused = true)]
async fn a_request_over_the_time_limit_gets_an_empty_503() {
    for seconds in [11, 3600] {
        let (status, body) = get_ready_with_probe_taking(Duration::from_secs(seconds)).await;
        assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE, "{seconds}s");
        assert_eq!(body, "", "{seconds}s");
    }
}

#[tokio::test(start_paused = true)]
async fn a_request_under_the_time_limit_is_answered() {
    let (status, body) = get_ready_with_probe_taking(Duration::from_secs(9)).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(body, r#"{"status":"ready"}"#);
}

#[tokio::test]
async fn a_body_of_exactly_the_limit_is_accepted() {
    let (app, _) = app(ProbeOutcome::Up, Duration::ZERO);
    let req = Request::get("/health/live")
        .header("content-length", 64 * 1024)
        .body(Body::from(vec![0u8; 64 * 1024]))
        .unwrap();
    let res = app.oneshot(req).await.unwrap();
    assert_eq!(res.status(), StatusCode::OK);
}
