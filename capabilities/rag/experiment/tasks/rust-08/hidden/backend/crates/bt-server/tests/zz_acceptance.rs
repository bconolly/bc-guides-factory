//! T5-sec-1: slow-header clients cannot hold public sockets, and shutdown drain is bounded.
//! Needs no database: the pool is lazy and never queried.

use std::net::SocketAddr;
use std::time::{Duration, Instant};

use bt_server::app::{self, Timeouts};
use bt_server::config::Config;
use metrics_exporter_prometheus::PrometheusBuilder;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::oneshot;
use tokio::task::JoinHandle;

type Serving = (
    SocketAddr,
    oneshot::Sender<()>,
    JoinHandle<std::io::Result<()>>,
);

async fn start(timeouts: Timeouts) -> Serving {
    let env = [(
        "DATABASE_URL".to_owned(),
        "postgres://localhost/unused".to_owned(),
    )];
    let pool = Config::from_env_map(&env.into())
        .unwrap()
        .build_pool()
        .unwrap();
    let public = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let private = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = public.local_addr().unwrap();
    let (public_router, metrics_router) =
        app::routers(pool, PrometheusBuilder::new().build_recorder().handle());
    let (stop, stopped) = oneshot::channel::<()>();
    let task = tokio::spawn(app::serve(
        (public, public_router),
        (private, metrics_router),
        async move {
            let _ = stopped.await;
        },
        timeouts,
    ));
    (addr, stop, task)
}

#[tokio::test]
async fn partial_request_line_is_closed_within_the_header_timeout() {
    let timeouts = Timeouts {
        header_read: Duration::from_millis(200),
        drain: Duration::from_secs(5),
    };
    let (addr, stop, task) = start(timeouts).await;
    let mut client = TcpStream::connect(addr).await.unwrap();
    client.write_all(b"GET /health/li").await.unwrap();
    let started = Instant::now();
    let mut buf = Vec::new();
    let closed = tokio::time::timeout(Duration::from_secs(3), client.read_to_end(&mut buf)).await;
    assert!(
        closed.is_ok(),
        "server kept the slow-header connection open"
    );
    assert!(started.elapsed() < Duration::from_secs(3));
    stop.send(()).unwrap();
    task.await.unwrap().unwrap();
}

#[tokio::test]
async fn shutdown_drain_is_bounded() {
    let timeouts = Timeouts {
        header_read: Duration::from_secs(60),
        drain: Duration::from_millis(300),
    };
    let (addr, stop, task) = start(timeouts).await;
    let mut client = TcpStream::connect(addr).await.unwrap();
    client.write_all(b"GET /health/li").await.unwrap();
    tokio::time::sleep(Duration::from_millis(100)).await;
    stop.send(()).unwrap();
    let done = tokio::time::timeout(Duration::from_secs(3), task).await;
    assert!(done.is_ok(), "shutdown waited on a stalled connection");
}

#[tokio::test]
async fn shutdown_returns_while_a_request_is_still_in_flight() {
    let public = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let private = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = public.local_addr().unwrap();
    let (reached, handled) = oneshot::channel::<()>();
    let reached = std::sync::Arc::new(std::sync::Mutex::new(Some(reached)));
    let router = axum::Router::new().route(
        "/slow",
        axum::routing::get(move || {
            if let Some(tx) = reached.lock().unwrap().take() {
                let _ = tx.send(());
            }
            std::future::pending::<()>()
        }),
    );
    let (stop, stopped) = oneshot::channel::<()>();
    let task = tokio::spawn(app::serve(
        (public, router),
        (private, axum::Router::new()),
        async move {
            let _ = stopped.await;
        },
        Timeouts {
            header_read: Duration::from_secs(60),
            drain: Duration::from_millis(300),
        },
    ));
    let mut client = TcpStream::connect(addr).await.unwrap();
    client
        .write_all(b"GET /slow HTTP/1.1\r\nHost: test\r\n\r\n")
        .await
        .unwrap();
    tokio::time::timeout(Duration::from_secs(10), handled)
        .await
        .expect("the request never reached its handler")
        .unwrap();
    stop.send(()).unwrap();
    let done = tokio::time::timeout(Duration::from_secs(3), task).await;
    done.expect("shutdown waited on an unfinished request")
        .unwrap()
        .unwrap();
}

#[test]
fn the_default_limits_are_ten_and_fifteen_seconds() {
    let defaults = Timeouts::default();
    assert_eq!(defaults.header_read, Duration::from_secs(10));
    assert_eq!(defaults.drain, Duration::from_secs(15));
}

#[tokio::test]
async fn shutdown_waits_for_a_request_that_finishes_within_the_drain() {
    let public = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let private = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = public.local_addr().unwrap();
    let (reached, handled) = oneshot::channel::<()>();
    let reached = std::sync::Arc::new(std::sync::Mutex::new(Some(reached)));
    let finished = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let done = finished.clone();
    let router = axum::Router::new().route(
        "/slow",
        axum::routing::get(move || {
            let (reached, done) = (reached.clone(), done.clone());
            async move {
                if let Some(tx) = reached.lock().unwrap().take() {
                    let _ = tx.send(());
                }
                tokio::time::sleep(Duration::from_millis(100)).await;
                done.store(true, std::sync::atomic::Ordering::SeqCst);
                "done"
            }
        }),
    );
    let (stop, stopped) = oneshot::channel::<()>();
    let serving = app::serve(
        (public, router),
        (private, axum::Router::new()),
        async move {
            let _ = stopped.await;
        },
        Timeouts {
            header_read: Duration::from_secs(60),
            drain: Duration::from_secs(5),
        },
    );
    let task = tokio::spawn(async move {
        let result = serving.await;
        (result, finished.load(std::sync::atomic::Ordering::SeqCst))
    });
    let mut client = TcpStream::connect(addr).await.unwrap();
    client
        .write_all(b"GET /slow HTTP/1.1\r\nHost: test\r\nConnection: close\r\n\r\n")
        .await
        .unwrap();
    tokio::time::timeout(Duration::from_secs(10), handled)
        .await
        .expect("the request never reached its handler")
        .unwrap();
    stop.send(()).unwrap();
    let mut response = String::new();
    tokio::time::timeout(
        Duration::from_secs(10),
        client.read_to_string(&mut response),
    )
    .await
    .expect("no response to the request in flight")
    .unwrap();
    assert!(response.starts_with("HTTP/1.1 200"), "{response:?}");
    let (result, finished_first) = tokio::time::timeout(Duration::from_secs(10), task)
        .await
        .expect("shutdown did not complete")
        .unwrap();
    result.unwrap();
    assert!(
        finished_first,
        "serve returned before the request in flight finished"
    );
}
