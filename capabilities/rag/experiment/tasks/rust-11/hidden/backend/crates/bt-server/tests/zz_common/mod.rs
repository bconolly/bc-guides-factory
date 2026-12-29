//! Shared helpers for the end-to-end tests. DATABASE_URL selects the real Postgres.
//! Unset: fail when CI is set, otherwise skip with a note.

#![allow(dead_code)]

use std::collections::HashMap;
use std::net::SocketAddr;

use bt_server::{app, config::Config};
use bt_test_issuer::{TestIssuer, TokenSpec};
use metrics_exporter_prometheus::PrometheusHandle;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::oneshot;
use tokio::task::JoinHandle;

pub const ISSUER: &str = "https://issuer.test.invalid";
pub const AUDIENCE: &str = "bladetrack-test";

pub fn database_url() -> Option<String> {
    match std::env::var("DATABASE_URL") {
        Ok(url) => Some(url),
        Err(_) if std::env::var_os("CI").is_some() => {
            panic!("DATABASE_URL must be set in CI: these tests need a real Postgres")
        }
        Err(_) => {
            eprintln!("SKIPPED: DATABASE_URL is not set (set it to run the Postgres tests)");
            None
        }
    }
}

/// A valid `APP_ENV=ci` environment. The JWKS URL points nowhere until `start_with` sets it.
pub fn test_env(database_url: &str) -> HashMap<String, String> {
    HashMap::from([
        ("DATABASE_URL".to_owned(), database_url.to_owned()),
        ("APP_ENV".to_owned(), "ci".to_owned()),
        ("OIDC_ISSUER".to_owned(), ISSUER.to_owned()),
        ("OIDC_AUDIENCE".to_owned(), AUDIENCE.to_owned()),
        (
            "OIDC_JWKS_URL".to_owned(),
            "http://127.0.0.1:1/jwks.json".to_owned(),
        ),
        ("OIDC_ALGORITHMS".to_owned(), "ES256".to_owned()),
        ("OIDC_TOKEN_TYPE_CLAIM".to_owned(), "typ".to_owned()),
        ("OIDC_TOKEN_TYPE_VALUE".to_owned(), "Bearer".to_owned()),
        (
            "INVITE_LINK_BASE".to_owned(),
            "https://invite.invalid/".to_owned(),
        ),
    ])
}

pub struct Running {
    pub public: SocketAddr,
    pub metrics: SocketAddr,
    stop: oneshot::Sender<()>,
    task: JoinHandle<std::io::Result<()>>,
    _issuer: bt_test_issuer::Running,
}

impl Running {
    /// Signals shutdown and waits for both listeners to drain.
    pub async fn stop(self) {
        self.stop.send(()).unwrap();
        self.task.await.unwrap().unwrap();
    }
}

/// Starts the real routers on ephemeral loopback ports against the real database, with an
/// in-process test issuer serving the JWKS. A token is minted (before the issuer starts, as it
/// takes the keys with it) for each spec, in order. `overrides` replace variables of `test_env`.
pub async fn start_with(
    database_url: &str,
    metrics: PrometheusHandle,
    overrides: &[(&str, &str)],
    specs: &[TokenSpec],
) -> (Running, Vec<String>) {
    let issuer = TestIssuer::new(ISSUER, AUDIENCE);
    let tokens = specs.iter().map(|s| issuer.mint(s)).collect();
    let issuer = issuer.serve("127.0.0.1:0").await.unwrap();
    let jwks = format!("http://{}/jwks.json", issuer.addr());
    let mut env = test_env(database_url);
    env.insert("OIDC_JWKS_URL".into(), jwks);
    env.extend(overrides.iter().map(|(k, v)| ((*k).into(), (*v).into())));
    let config = Config::from_env_map(&env).unwrap();
    let pool = config.build_pool().unwrap();
    bt_storage_pg::migrate(&pool).await.unwrap();
    let public = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let private = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addrs = (public.local_addr().unwrap(), private.local_addr().unwrap());
    let (public_router, metrics_router) = app::routers(&config, pool, metrics).unwrap();
    let (stop, stopped) = oneshot::channel::<()>();
    let task = tokio::spawn(app::serve(
        (public, public_router),
        (private, metrics_router),
        async move {
            let _ = stopped.await;
        },
        app::Timeouts::default(),
    ));
    let running = Running {
        public: addrs.0,
        metrics: addrs.1,
        stop,
        task,
        _issuer: issuer,
    };
    (running, tokens)
}

pub async fn start(database_url: &str, metrics: PrometheusHandle) -> Running {
    start_with(database_url, metrics, &[], &[]).await.0
}

/// One HTTP/1.1 request with `Connection: close`. The response is read to the end, so send
/// no body (declare `content-length` in `extra` instead) when the server refuses it early.
pub async fn send(
    addr: SocketAddr,
    method: &str,
    path: &str,
    extra: &[(&str, &str)],
) -> (String, String, String) {
    let mut stream = TcpStream::connect(addr).await.unwrap();
    let mut request = format!("{method} {path} HTTP/1.1\r\nHost: test\r\nConnection: close\r\n");
    for (k, v) in extra {
        request.push_str(&format!("{k}: {v}\r\n"));
    }
    request.push_str("\r\n");
    stream.write_all(request.as_bytes()).await.unwrap();
    let mut raw = String::new();
    stream.read_to_string(&mut raw).await.unwrap();
    let (head, body) = raw.split_once("\r\n\r\n").unwrap();
    let (status, headers) = head.split_once("\r\n").unwrap_or((head, ""));
    (status.to_owned(), headers.to_lowercase(), body.to_owned())
}

/// A minimal HTTP/1.1 GET. Returns the status line, the lowercased header block and the body.
pub async fn get(addr: SocketAddr, path: &str) -> (String, String, String) {
    let mut stream = TcpStream::connect(addr).await.unwrap();
    let request = format!("GET {path} HTTP/1.1\r\nHost: test\r\nConnection: close\r\n\r\n");
    stream.write_all(request.as_bytes()).await.unwrap();
    let mut raw = String::new();
    stream.read_to_string(&mut raw).await.unwrap();
    let (head, body) = raw.split_once("\r\n\r\n").unwrap();
    let (status, headers) = head.split_once("\r\n").unwrap_or((head, ""));
    (status.to_owned(), headers.to_lowercase(), body.to_owned())
}

/// A string unique to this run and call, for seeding names, subjects and emails into a database
/// that other tests and earlier runs share.
pub fn unique(prefix: &str) -> String {
    use std::sync::atomic::{AtomicU32, Ordering};
    static N: AtomicU32 = AtomicU32::new(0);
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    format!("{prefix}{nanos:x}x{}", N.fetch_add(1, Ordering::Relaxed))
}

/// One request with an optional JSON body and a bearer token. Returns status code, the
/// lowercased header block and the body.
pub async fn call(
    addr: SocketAddr,
    method: &str,
    path: &str,
    token: Option<&str>,
    body: Option<&str>,
) -> (u16, String, String) {
    let bearer = token.map(|t| format!("Bearer {t}"));
    let len = body.map(|b| b.len().to_string());
    let mut extra: Vec<(&str, &str)> = Vec::new();
    if let Some(b) = &bearer {
        extra.push(("authorization", b));
    }
    if let Some(l) = &len {
        extra.push(("content-type", "application/json"));
        extra.push(("content-length", l));
    }
    let mut stream = TcpStream::connect(addr).await.unwrap();
    let mut request = format!("{method} {path} HTTP/1.1\r\nHost: test\r\nConnection: close\r\n");
    for (k, v) in &extra {
        request.push_str(&format!("{k}: {v}\r\n"));
    }
    request.push_str("\r\n");
    request.push_str(body.unwrap_or(""));
    stream.write_all(request.as_bytes()).await.unwrap();
    let mut raw = String::new();
    stream.read_to_string(&mut raw).await.unwrap();
    let (head, body) = raw.split_once("\r\n\r\n").unwrap();
    let (status, headers) = head.split_once("\r\n").unwrap_or((head, ""));
    let code = status.split(' ').nth(1).unwrap().parse().unwrap();
    (code, headers.to_lowercase(), body.to_owned())
}
