Next, the HTTP API crate, `backend/crates/bt-api` (package `bt-api`). Its `src/lib.rs` is empty. It needs the
health routes and two protections that apply to every request. The domain's `ReadinessService` already decides
whether the service is ready.

From the crate root:

- `pub struct AppState`, `Clone`, with exactly the public field `readiness: Arc<bt_domain::ReadinessService>`.
- `pub fn router(state: AppState) -> axum::Router`

The routes:

- `GET /health/live`: 200 with `{"status":"ok"}`. It never runs any probe.
- `GET /health/ready`: 200 with `{"status":"ready"}` when the readiness service says ready, otherwise 503 with
  `{"status":"not_ready"}`. The response says nothing about which probe failed or why.

For every request:

- One that takes longer than 10 seconds is answered 503 with an empty body, so clients and load balancers treat
  it like any other unavailable response. A slow probe that the readiness service itself gives up on sooner is
  just "not ready".
- One whose declared `Content-Length` is more than 64 KiB (65,536 bytes) is answered 413. Exactly 64 KiB is
  still accepted.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
