//! Acceptance test for listing my clubs, end to end on the real server and Postgres.

mod zz_common;

use std::io::Write;
use std::sync::{Mutex, OnceLock};

use bt_test_issuer::TokenSpec;
use metrics_exporter_prometheus::PrometheusBuilder;
use opentelemetry_sdk::trace::{InMemorySpanExporter, SdkTracerProvider};
use serde_json::{Value, json};
use tracing_subscriber::fmt::MakeWriter;
use tracing_subscriber::layer::SubscriberExt;

static LOG: Mutex<Vec<u8>> = Mutex::new(Vec::new());

static SPANS: OnceLock<(InMemorySpanExporter, SdkTracerProvider)> = OnceLock::new();

#[derive(Clone)]
struct Capture;

impl Write for Capture {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        LOG.lock().unwrap().extend_from_slice(buf);
        Ok(buf.len())
    }
    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

impl<'a> MakeWriter<'a> for Capture {
    type Writer = Capture;
    fn make_writer(&'a self) -> Capture {
        Capture
    }
}

/// One global subscriber for this file at TRACE: JSON logs with span lists and span events, and
/// the production OTel layer feeding an in-memory exporter. Tests tell their data apart by seed.
fn capture() -> &'static (InMemorySpanExporter, SdkTracerProvider) {
    SPANS.get_or_init(|| {
        let exporter = InMemorySpanExporter::default();
        let provider = SdkTracerProvider::builder()
            .with_simple_exporter(exporter.clone())
            .build();
        let fmt = tracing_subscriber::fmt::layer()
            .json()
            .with_span_list(true)
            .with_span_events(tracing_subscriber::fmt::format::FmtSpan::FULL)
            .with_writer(Capture);
        let subscriber = tracing_subscriber::registry()
            .with(tracing_subscriber::filter::LevelFilter::TRACE)
            .with(fmt)
            .with(bt_server::telemetry::otel_layer(&provider));
        tracing::subscriber::set_global_default(subscriber).unwrap();
        (exporter, provider)
    })
}

async fn start(specs: &[TokenSpec]) -> Option<(zz_common::Running, Vec<String>)> {
    capture();
    let url = zz_common::database_url()?;
    let metrics = PrometheusBuilder::new().build_recorder().handle();
    Some(zz_common::start_with(&url, metrics, &[], specs).await)
}

fn json_of(body: &str) -> Value {
    serde_json::from_str(body).unwrap_or_else(|_| panic!("not JSON: {body:?}"))
}

/// AC-29 and security.md "iPhone app to API, Information disclosure": two people in different
/// clubs each see only their own; a person in no club gets an empty list; the request log line
/// carries `user_id` and no `club_id`.
#[tokio::test(flavor = "multi_thread")]
async fn me_clubs_shows_each_person_only_their_own_clubs() {
    let specs: Vec<_> = (0..3)
        .map(|i| {
            TokenSpec::new(&zz_common::unique("mine-"))
                .email(&format!("{}{i}@club.test", zz_common::unique("m")))
        })
        .collect();
    let Some((app, t)) = start(&specs).await else {
        return;
    };
    let mine = |token: &str| {
        let token = token.to_owned();
        let public = app.public;
        async move {
            let (code, _, b) =
                zz_common::call(public, "GET", "/v1/me/clubs", Some(&token), None).await;
            (code, b)
        }
    };
    let tag = zz_common::unique("");
    let mut ids = Vec::new();
    for (token, name) in [
        (&t[0], format!("Zed {tag}")),
        (&t[0], format!("Alpha {tag}")),
        (&t[1], format!("Other {tag}")),
    ] {
        let body = json!({"name": name}).to_string();
        let (code, _, b) =
            zz_common::call(app.public, "POST", "/v1/clubs", Some(token), Some(&body)).await;
        assert_eq!(code, 201, "{b}");
        ids.push((json_of(&b)["id"].as_str().unwrap().to_owned(), name));
    }
    let (code, body) = mine(&t[0]).await;
    assert_eq!(code, 200, "{body}");
    assert_eq!(
        json_of(&body),
        json!({"clubs": [
            {"id": ids[1].0, "name": ids[1].1, "role": "club_admin"},
            {"id": ids[0].0, "name": ids[0].1, "role": "club_admin"},
        ]})
    );
    let (code, body) = mine(&t[1]).await;
    assert_eq!(code, 200);
    assert_eq!(
        json_of(&body),
        json!({"clubs": [{"id": ids[2].0, "name": ids[2].1, "role": "club_admin"}]})
    );
    let (code, body) = mine(&t[2]).await;
    assert_eq!((code, body.as_str()), (200, r#"{"clubs":[]}"#));
    let (code, _, body) = zz_common::call(app.public, "GET", "/v1/me/clubs", None, None).await;
    assert_eq!((code, body.as_str()), (401, ""));
    app.stop().await;

    let log = String::from_utf8(LOG.lock().unwrap().clone()).unwrap();
    let lines: Vec<Value> = log
        .lines()
        .filter_map(|l| serde_json::from_str::<Value>(l).ok())
        .filter(|v| v["fields"]["message"] == "request" && v["fields"]["route"] == "/v1/me/clubs")
        .filter(|v| v["fields"]["status"] == 200)
        .collect();
    assert!(
        lines.len() >= 3,
        "expected the 200 request lines: {lines:?}"
    );
    for v in &lines {
        assert!(v["fields"]["user_id"].is_string(), "{v}");
        assert!(v["fields"].get("club_id").is_none_or(Value::is_null), "{v}");
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn me_clubs_are_in_byte_order_of_name_and_then_by_id() {
    let spec = TokenSpec::new(&zz_common::unique("order-"))
        .email(&format!("{}@club.test", zz_common::unique("o")));
    let Some((app, t)) = start(&[spec]).await else {
        return;
    };
    let tag = zz_common::unique("");
    let names = [
        "alpha", "Zed", "Twin", "Twin", "Twin", "Twin", "Twin", "Twin",
    ];
    let mut want = Vec::new();
    for name in names {
        let name = format!("{name} {tag}");
        let body = json!({"name": name}).to_string();
        let (code, _, b) =
            zz_common::call(app.public, "POST", "/v1/clubs", Some(&t[0]), Some(&body)).await;
        assert_eq!(code, 201, "{b}");
        want.push((name, json_of(&b)["id"].as_str().unwrap().to_owned()));
    }
    want.sort();
    let (code, _, body) =
        zz_common::call(app.public, "GET", "/v1/me/clubs", Some(&t[0]), None).await;
    assert_eq!(code, 200, "{body}");
    let got: Vec<_> = json_of(&body)["clubs"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| {
            (
                c["name"].as_str().unwrap().to_owned(),
                c["id"].as_str().unwrap().to_owned(),
            )
        })
        .collect();
    assert_eq!(got, want);
    app.stop().await;
}
