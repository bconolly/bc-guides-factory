

## Vetted snippets (house patterns - prefer these)

### axum JSON handler with AppError that maps to status codes
When to use: Writing an axum route that takes Path/Json extractors and shared State and returns Result<Json<T>, AppError>, where AppError implements IntoResponse so errors become JSON bodies with the right HTTP status (404, 400, 500).
```rust
use std::{collections::HashMap, sync::Arc};

use axum::{
    extract::{Path, State},
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::{get, post},
    Json, Router,
};
use serde::{Deserialize, Serialize};
use tokio::sync::RwLock;

#[derive(Debug, thiserror::Error)]
pub enum AppError {
    #[error("not found: {0}")]
    NotFound(String),
    #[error("invalid input: {0}")]
    BadRequest(String),
    #[error(transparent)]
    Internal(#[from] anyhow::Error),
}

#[derive(Serialize)]
struct ErrorBody {
    error: String,
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, message) = match &self {
            AppError::NotFound(_) => (StatusCode::NOT_FOUND, self.to_string()),
            AppError::BadRequest(_) => (StatusCode::BAD_REQUEST, self.to_string()),
            // Log the detail, never leak it to the client.
            AppError::Internal(e) => {
                eprintln!("internal error: {e:#}");
                (StatusCode::INTERNAL_SERVER_ERROR, "internal error".to_string())
            }
        };
        (status, Json(ErrorBody { error: message })).into_response()
    }
}

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq)]
pub struct User {
    pub id: u64,
    pub name: String,
}

#[derive(Deserialize)]
pub struct CreateUser {
    pub name: String,
}

#[derive(Clone, Default)]
pub struct AppState {
    users: Arc<RwLock<HashMap<u64, User>>>,
}

async fn get_user(
    State(state): State<AppState>,
    Path(id): Path<u64>,
) -> Result<Json<User>, AppError> {
    let users = state.users.read().await;
    let user = users.get(&id).cloned().ok_or_else(|| AppError::NotFound(format!("user {id}")))?;
    Ok(Json(user))
}

async fn create_user(
    State(state): State<AppState>,
    Json(body): Json<CreateUser>,
) -> Result<(StatusCode, Json<User>), AppError> {
    let name = body.name.trim();
    if name.is_empty() {
        return Err(AppError::BadRequest("name must not be empty".into()));
    }
    let mut users = state.users.write().await;
    let id = users.len() as u64 + 1;
    let user = User { id, name: name.to_string() };
    users.insert(id, user.clone());
    Ok((StatusCode::CREATED, Json(user)))
}

pub fn router(state: AppState) -> Router {
    // axum 0.8 path syntax: {id}, not :id
    Router::new()
        .route("/users", post(create_user))
        .route("/users/{id}", get(get_user))
        .with_state(state)
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::body::Body;
    use axum::http::Request;
    use http_body_util::BodyExt;
    use tower::ServiceExt; // for oneshot

    async fn send(app: Router, req: Request<Body>) -> (StatusCode, serde_json::Value) {
        let res = app.oneshot(req).await.unwrap();
        let status = res.status();
        let bytes = res.into_body().collect().await.unwrap().to_bytes();
        (status, serde_json::from_slice(&bytes).unwrap_or(serde_json::Value::Null))
    }

    fn post_json(uri: &str, body: serde_json::Value) -> Request<Body> {
        Request::post(uri)
            .header("content-type", "application/json")
            .body(Body::from(body.to_string()))
            .unwrap()
    }

    #[tokio::test]
    async fn create_then_get() {
        let app = router(AppState::default());
        let (status, body) = send(app.clone(), post_json("/users", serde_json::json!({"name": "Ada"}))).await;
        assert_eq!(status, StatusCode::CREATED);
        assert_eq!(body["id"], 1);

        let (status, body) = send(app, Request::get("/users/1").body(Body::empty()).unwrap()).await;
        assert_eq!(status, StatusCode::OK);
        assert_eq!(body["name"], "Ada");
    }

    #[tokio::test]
    async fn missing_user_is_404_json() {
        let app = router(AppState::default());
        let (status, body) = send(app, Request::get("/users/9").body(Body::empty()).unwrap()).await;
        assert_eq!(status, StatusCode::NOT_FOUND);
        assert_eq!(body["error"], "not found: user 9");
    }

    #[tokio::test]
    async fn blank_name_is_400() {
        let app = router(AppState::default());
        let (status, _) = send(app, post_json("/users", serde_json::json!({"name": "  "}))).await;
        assert_eq!(status, StatusCode::BAD_REQUEST);
    }
}
```

### sqlx Postgres repository with query_as, FromRow and a #[sqlx::test] integration test
When to use: Writing a small data-access layer over Postgres with sqlx - insert with RETURNING, list with a filter, update and check rows_affected - plus an integration test that gets a fresh test database per test via #[sqlx::test]. Uses runtime-checked queries, so it compiles without DATABASE_URL.
```rust
use sqlx::PgPool;

#[derive(Debug, Clone, PartialEq, sqlx::FromRow)]
pub struct Todo {
    pub id: i64,
    pub title: String,
    pub done: bool,
}

pub struct TodoRepo {
    pool: PgPool,
}

impl TodoRepo {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    pub async fn create(&self, title: &str) -> sqlx::Result<Todo> {
        sqlx::query_as::<_, Todo>(
            "INSERT INTO todos (title) VALUES ($1) RETURNING id, title, done",
        )
        .bind(title)
        .fetch_one(&self.pool)
        .await
    }

    pub async fn list_open(&self) -> sqlx::Result<Vec<Todo>> {
        sqlx::query_as::<_, Todo>("SELECT id, title, done FROM todos WHERE NOT done ORDER BY id")
            .fetch_all(&self.pool)
            .await
    }

    /// Returns false if no row had that id.
    pub async fn mark_done(&self, id: i64) -> sqlx::Result<bool> {
        let res = sqlx::query("UPDATE todos SET done = true WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(res.rows_affected() == 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // In a real crate, put this in migrations/0001_todos.sql and use
    // #[sqlx::test] (it runs ./migrations automatically).
    const SCHEMA: &str =
        "CREATE TABLE todos (id BIGSERIAL PRIMARY KEY, title TEXT NOT NULL, done BOOLEAN NOT NULL DEFAULT false)";

    // Needs DATABASE_URL pointing at a Postgres the user can create databases on.
    #[sqlx::test(migrations = false)]
    async fn create_list_and_complete(pool: PgPool) -> sqlx::Result<()> {
        sqlx::query(SCHEMA).execute(&pool).await?;
        let repo = TodoRepo::new(pool);

        let a = repo.create("write tests").await?;
        let b = repo.create("ship").await?;
        assert_eq!(repo.list_open().await?, vec![a.clone(), b.clone()]);

        assert!(repo.mark_done(a.id).await?);
        assert!(!repo.mark_done(999).await?);
        assert_eq!(repo.list_open().await?, vec![b]);
        Ok(())
    }
}
```

### Typed config from environment variables with defaults, testable without set_var
When to use: Loading service configuration (port, database URL, log level, feature flags) from environment variables into a typed struct with defaults and clear errors. Takes a lookup function so tests pass a HashMap instead of calling std::env::set_var, which is unsafe in edition 2024 and racy across tests.
```rust
#[derive(Debug, PartialEq)]
pub struct Config {
    pub port: u16,
    pub database_url: String,
    pub log_level: String,
    pub enable_metrics: bool,
}

impl Config {
    pub fn from_env() -> Result<Self, String> {
        Self::from_lookup(|k| std::env::var(k).ok())
    }

    pub fn from_lookup(get: impl Fn(&str) -> Option<String>) -> Result<Self, String> {
        let port = match get("PORT") {
            Some(v) => v.parse().map_err(|_| format!("PORT must be a number, got {v:?}"))?,
            None => 8080,
        };
        let database_url = get("DATABASE_URL").ok_or("DATABASE_URL is required")?;
        let log_level = get("LOG_LEVEL").unwrap_or_else(|| "info".into());
        let enable_metrics = matches!(get("ENABLE_METRICS").as_deref(), Some("1" | "true" | "yes"));
        Ok(Config { port, database_url, log_level, enable_metrics })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    fn env(pairs: &[(&str, &str)]) -> impl Fn(&str) -> Option<String> {
        let map: HashMap<String, String> =
            pairs.iter().map(|(k, v)| (k.to_string(), v.to_string())).collect();
        move |k| map.get(k).cloned()
    }

    #[test]
    fn defaults_apply() {
        let c = Config::from_lookup(env(&[("DATABASE_URL", "postgres://x")])).unwrap();
        assert_eq!(c.port, 8080);
        assert_eq!(c.log_level, "info");
        assert!(!c.enable_metrics);
    }

    #[test]
    fn overrides_and_flags() {
        let c = Config::from_lookup(env(&[("DATABASE_URL", "pg"), ("PORT", "3000"), ("ENABLE_METRICS", "true")])).unwrap();
        assert_eq!((c.port, c.enable_metrics), (3000, true));
    }

    #[test]
    fn errors_are_specific() {
        assert_eq!(Config::from_lookup(env(&[])).unwrap_err(), "DATABASE_URL is required");
        assert!(Config::from_lookup(env(&[("DATABASE_URL", "pg"), ("PORT", "x")])).unwrap_err().contains("PORT"));
    }
}
```

### Hand-written error enum with Display, std::error::Error and From, no thiserror
When to use: A domain or library crate that keeps zero dependencies, so there is no thiserror or anyhow. Write the error enum by hand with a fixed Display text per variant (safe to show to a user), impl std::error::Error with source(), and From conversions so ? works, then test the messages.
```rust
use std::fmt;

#[derive(Debug, PartialEq, Eq)]
pub enum UploadError {
    Empty,
    TooLarge { size_bytes: u64 },
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    NotFound,
    Upload(UploadError),
}

// Fixed, secret-free messages: the HTTP layer can show these as they are.
impl fmt::Display for UploadError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            UploadError::Empty => write!(f, "the video is empty"),
            UploadError::TooLarge { size_bytes } => write!(f, "the video is too large ({size_bytes} bytes)"),
        }
    }
}

impl fmt::Display for AppError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            AppError::NotFound => write!(f, "no such post"),
            AppError::Upload(e) => write!(f, "upload refused: {e}"),
        }
    }
}

impl std::error::Error for UploadError {}

impl std::error::Error for AppError {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            AppError::Upload(e) => Some(e),
            AppError::NotFound => None,
        }
    }
}

// Lets `?` convert an UploadError inside a function returning AppError.
impl From<UploadError> for AppError {
    fn from(e: UploadError) -> Self {
        AppError::Upload(e)
    }
}

pub fn check_size(size_bytes: u64) -> Result<u64, UploadError> {
    match size_bytes {
        0 => Err(UploadError::Empty),
        n if n > 1_000 => Err(UploadError::TooLarge { size_bytes: n }),
        n => Ok(n),
    }
}

pub fn accept(size_bytes: u64) -> Result<u64, AppError> {
    Ok(check_size(size_bytes)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::error::Error;

    #[test]
    fn messages_are_fixed_text() {
        assert_eq!(AppError::NotFound.to_string(), "no such post");
        assert_eq!(UploadError::Empty.to_string(), "the video is empty");
        assert_eq!(
            AppError::Upload(UploadError::TooLarge { size_bytes: 2_000 }).to_string(),
            "upload refused: the video is too large (2000 bytes)"
        );
    }

    #[test]
    fn question_mark_converts_and_keeps_the_source() {
        let err = accept(0).unwrap_err();
        assert_eq!(err, AppError::Upload(UploadError::Empty));
        assert_eq!(err.source().unwrap().to_string(), "the video is empty");
        assert!(AppError::NotFound.source().is_none());
        assert_eq!(accept(10), Ok(10));
    }
}
```

### serde model with validated newtypes via try_from, deny_unknown_fields and unit tests
When to use: Deserialising request or config JSON where fields must be validated at parse time (email format, numeric range). Uses #[serde(try_from = "String")] newtypes so invalid data never becomes a value, plus deny_unknown_fields and defaults, with unit tests for good and bad input.
```rust
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(try_from = "String", into = "String")]
pub struct Email(String);

impl TryFrom<String> for Email {
    type Error = String;
    fn try_from(s: String) -> Result<Self, Self::Error> {
        let s = s.trim().to_lowercase();
        match s.split_once('@') {
            Some((user, domain)) if !user.is_empty() && domain.contains('.') => Ok(Email(s)),
            _ => Err(format!("invalid email: {s}")),
        }
    }
}

impl From<Email> for String {
    fn from(e: Email) -> String {
        e.0
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(try_from = "u8")]
pub struct Age(u8);

impl TryFrom<u8> for Age {
    type Error = String;
    fn try_from(n: u8) -> Result<Self, Self::Error> {
        if (13..=120).contains(&n) { Ok(Age(n)) } else { Err(format!("age {n} out of range 13..=120")) }
    }
}

#[derive(Debug, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct SignUp {
    pub email: Email,
    pub age: Age,
    #[serde(default)]
    pub wants_newsletter: bool,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_and_normalises_valid_input() {
        let s: SignUp = serde_json::from_str(r#"{"email":" Ada@Example.com ","age":36}"#).unwrap();
        assert_eq!(s.email, Email("ada@example.com".into()));
        assert!(!s.wants_newsletter);
    }

    #[test]
    fn rejects_bad_email_with_message() {
        let err = serde_json::from_str::<SignUp>(r#"{"email":"nope","age":36}"#).unwrap_err();
        assert!(err.to_string().contains("invalid email"));
    }

    #[test]
    fn rejects_out_of_range_age_and_unknown_fields() {
        assert!(serde_json::from_str::<SignUp>(r#"{"email":"a@b.co","age":5}"#).is_err());
        assert!(serde_json::from_str::<SignUp>(r#"{"email":"a@b.co","age":20,"admin":true}"#).is_err());
    }

    #[test]
    fn round_trips_camel_case() {
        let s = SignUp { email: Email("a@b.co".into()), age: Age(20), wants_newsletter: true };
        let json = serde_json::to_string(&s).unwrap();
        assert_eq!(json, r#"{"email":"a@b.co","age":20,"wantsNewsletter":true}"#);
    }
}
```

### Table-driven unit tests in a #[cfg(test)] module, with Result-returning tests
When to use: Writing unit tests for a pure function with many input cases (parsers, formatters, validators). One table of (input, expected) cases looped with a labelled assert, separate tables for error cases, and tests that return Result so ? works.
```rust
use std::time::Duration;

/// Parses "90s", "5m", "1h30m", "2h". Units: h, m, s.
pub fn parse_duration(s: &str) -> Result<Duration, String> {
    if s.is_empty() {
        return Err("empty duration".into());
    }
    let (mut total, mut num) = (0u64, String::new());
    for c in s.chars() {
        if c.is_ascii_digit() {
            num.push(c);
            continue;
        }
        let n: u64 = num.parse().map_err(|_| format!("missing number before '{c}'"))?;
        total += n * match c {
            'h' => 3600,
            'm' => 60,
            's' => 1,
            _ => return Err(format!("unknown unit '{c}'")),
        };
        num.clear();
    }
    if !num.is_empty() {
        return Err(format!("missing unit after {num}"));
    }
    Ok(Duration::from_secs(total))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn valid_inputs() {
        let cases = [("90s", 90), ("5m", 300), ("1h30m", 5400), ("2h", 7200), ("1h1m1s", 3661)];
        for (input, secs) in cases {
            assert_eq!(parse_duration(input), Ok(Duration::from_secs(secs)), "input: {input:?}");
        }
    }

    #[test]
    fn invalid_inputs() {
        let cases = [("", "empty"), ("10", "missing unit"), ("h", "missing number"), ("3d", "unknown unit")];
        for (input, msg) in cases {
            let err = parse_duration(input).unwrap_err();
            assert!(err.contains(msg), "input {input:?}: got {err:?}, want it to contain {msg:?}");
        }
    }

    #[test]
    fn result_returning_test() -> Result<(), String> {
        let d = parse_duration("1m")?;
        assert_eq!(d.as_secs(), 60);
        Ok(())
    }
}
```

### Use case over an async repository port, with lost-race error mapping and a fake repo in tests
When to use: Domain logic that must not know its storage (D1, Postgres, R2). Define async port traits with #[allow(async_fn_in_trait)], write the use case as a generic async fn over them, map the port's error enum (SlotTaken, NotFound, Port) into one AppError, and test it with a hand-written fake repository driven by pollster::block_on. No tokio, no mocking crate.
```rust
/// Opaque storage failure from an adapter. Never put secrets in the text.
#[derive(Debug, PartialEq, Eq)]
pub struct PortError(pub String);

/// Why an insert failed. `SlotTaken` is the lost-race case: another request took
/// the slot between our check and the insert, so the repo must enforce it atomically.
#[derive(Debug, PartialEq, Eq)]
pub enum InsertError {
    SlotTaken,
    Port(PortError),
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    Invalid(&'static str),
    SlotTaken { slot_at: i64 },
    Port(PortError),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Post {
    pub id: String,
    pub title: String,
    pub slot_at: i64,
}

/// Persistence port. Adapters (D1, SQL, in-memory) implement it; the use case never sees them.
#[allow(async_fn_in_trait)]
pub trait PostRepository {
    async fn all(&self) -> Result<Vec<Post>, PortError>;
    /// Must fail with `SlotTaken` if the slot is held, so two requests cannot race.
    async fn insert(&self, post: &Post) -> Result<(), InsertError>;
}

/// Validate, check the queue, insert; translate the repo's lost-race error into the domain's.
pub async fn queue_post(repo: &impl PostRepository, now: i64, post: Post) -> Result<(), AppError> {
    if post.title.trim().is_empty() {
        return Err(AppError::Invalid("title is required"));
    }
    if post.slot_at <= now {
        return Err(AppError::Invalid("slot must be in the future"));
    }
    let existing = repo.all().await.map_err(AppError::Port)?;
    if existing.iter().any(|p| p.slot_at == post.slot_at) {
        return Err(AppError::SlotTaken { slot_at: post.slot_at });
    }
    let slot_at = post.slot_at;
    repo.insert(&post).await.map_err(|e| match e {
        InsertError::SlotTaken => AppError::SlotTaken { slot_at },
        InsertError::Port(p) => AppError::Port(p),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    #[derive(Default)]
    struct FakeRepo {
        posts: Mutex<Vec<Post>>,
        /// Simulates a racing request: `all` shows nothing, `insert` finds the slot taken.
        race_on_insert: bool,
        fail_with: Option<PortError>,
    }

    impl PostRepository for FakeRepo {
        async fn all(&self) -> Result<Vec<Post>, PortError> {
            if let Some(e) = &self.fail_with {
                return Err(PortError(e.0.clone()));
            }
            Ok(if self.race_on_insert { vec![] } else { self.posts.lock().unwrap().clone() })
        }
        async fn insert(&self, post: &Post) -> Result<(), InsertError> {
            let mut posts = self.posts.lock().unwrap();
            if self.race_on_insert || posts.iter().any(|p| p.slot_at == post.slot_at) {
                return Err(InsertError::SlotTaken);
            }
            posts.push(post.clone());
            Ok(())
        }
    }

    fn post(id: &str, slot_at: i64) -> Post {
        Post { id: id.into(), title: "Reel".into(), slot_at }
    }

    #[test]
    fn queues_a_valid_post() {
        let repo = FakeRepo::default();
        assert_eq!(pollster::block_on(queue_post(&repo, 100, post("a", 200))), Ok(()));
        assert_eq!(repo.posts.lock().unwrap().len(), 1);
    }

    #[test]
    fn rejects_invalid_input_before_touching_storage() {
        let repo = FakeRepo { fail_with: Some(PortError("boom".into())), ..Default::default() };
        let mut p = post("a", 200);
        p.title = "  ".into();
        assert_eq!(pollster::block_on(queue_post(&repo, 100, p)), Err(AppError::Invalid("title is required")));
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 50))),
            Err(AppError::Invalid("slot must be in the future"))
        );
    }

    #[test]
    fn taken_slot_is_reported() {
        let repo = FakeRepo::default();
        pollster::block_on(queue_post(&repo, 100, post("a", 200))).unwrap();
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("b", 200))),
            Err(AppError::SlotTaken { slot_at: 200 })
        );
    }

    #[test]
    fn lost_race_at_insert_maps_to_the_same_error() {
        let repo = FakeRepo { race_on_insert: true, ..Default::default() };
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 200))),
            Err(AppError::SlotTaken { slot_at: 200 })
        );
    }

    #[test]
    fn storage_failure_is_passed_through() {
        let repo = FakeRepo { fail_with: Some(PortError("down".into())), ..Default::default() };
        assert_eq!(
            pollster::block_on(queue_post(&repo, 100, post("a", 200))),
            Err(AppError::Port(PortError("down".into())))
        );
    }
}
```

### Refactor a dependency behind a trait and test with a hand-written fake
When to use: Making code that calls an external service (email, HTTP API, clock) unit-testable. Extract a trait, make the service generic over it, and in tests use a small fake that records calls in a Mutex<Vec> and can be told to fail. No mocking crate needed.
```rust
pub trait Mailer {
    fn send(&self, to: &str, subject: &str) -> Result<(), String>;
}

pub struct Signup<M: Mailer> {
    mailer: M,
}

impl<M: Mailer> Signup<M> {
    pub fn new(mailer: M) -> Self {
        Self { mailer }
    }

    /// Registers a user and sends a welcome email. Mail failure is reported, not fatal.
    pub fn register(&self, email: &str) -> Result<bool, String> {
        if !email.contains('@') {
            return Err(format!("bad email {email}"));
        }
        Ok(self.mailer.send(email, "Welcome").is_ok())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    #[derive(Default)]
    struct FakeMailer {
        sent: Mutex<Vec<(String, String)>>,
        fail: bool,
    }

    impl Mailer for FakeMailer {
        fn send(&self, to: &str, subject: &str) -> Result<(), String> {
            self.sent.lock().unwrap().push((to.into(), subject.into()));
            if self.fail { Err("smtp down".into()) } else { Ok(()) }
        }
    }

    #[test]
    fn sends_welcome_email() {
        let svc = Signup::new(FakeMailer::default());
        assert_eq!(svc.register("a@b.co"), Ok(true));
        assert_eq!(*svc.mailer.sent.lock().unwrap(), vec![("a@b.co".into(), "Welcome".into())]);
    }

    #[test]
    fn mail_failure_is_not_fatal() {
        let svc = Signup::new(FakeMailer { fail: true, ..Default::default() });
        assert_eq!(svc.register("a@b.co"), Ok(false));
    }

    #[test]
    fn invalid_email_sends_nothing() {
        let svc = Signup::new(FakeMailer::default());
        assert!(svc.register("nope").is_err());
        assert!(svc.mailer.sent.lock().unwrap().is_empty());
    }
}
```

### tokio background worker with CancellationToken and graceful shutdown
When to use: Spawning a long-running tokio task (poller, ticker, queue consumer) that must stop cleanly on shutdown. Uses tokio::select! on token.cancelled() and an interval, returns a JoinHandle, and is tested deterministically with tokio::time::pause.
```rust
use std::time::Duration;

use tokio::{sync::mpsc, task::JoinHandle, time};
use tokio_util::sync::CancellationToken;

/// Sends a tick number every `period` until cancelled. Returns how many ticks were sent.
pub fn spawn_ticker(
    period: Duration,
    tx: mpsc::Sender<u64>,
    cancel: CancellationToken,
) -> JoinHandle<u64> {
    tokio::spawn(async move {
        let mut interval = time::interval(period);
        interval.set_missed_tick_behavior(time::MissedTickBehavior::Delay);
        let mut n = 0;
        loop {
            tokio::select! {
                // `biased` checks cancellation first, so shutdown wins a tie.
                biased;
                _ = cancel.cancelled() => break,
                _ = interval.tick() => {
                    n += 1;
                    if tx.send(n).await.is_err() {
                        break; // receiver dropped: nothing left to do
                    }
                }
            }
        }
        n
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn stops_on_cancel() {
        let (tx, mut rx) = mpsc::channel(16);
        let cancel = CancellationToken::new();
        let handle = spawn_ticker(Duration::from_secs(1), tx, cancel.clone());

        // First tick fires immediately, then one per second of (paused, auto-advanced) time.
        assert_eq!(rx.recv().await, Some(1));
        assert_eq!(rx.recv().await, Some(2));
        cancel.cancel();

        let sent = time::timeout(Duration::from_secs(5), handle).await.unwrap().unwrap();
        assert!(sent >= 2);
    }

    #[tokio::test(start_paused = true)]
    async fn stops_when_receiver_dropped() {
        let (tx, rx) = mpsc::channel(1);
        drop(rx);
        let handle = spawn_ticker(Duration::from_millis(10), tx, CancellationToken::new());
        assert_eq!(handle.await.unwrap(), 1);
    }
}
```

### Worker request DTO with deny_unknown_fields, mapped to a domain type, and domain errors mapped to HTTP status
When to use: A Cloudflare Worker (worker crate) or any HTTP edge where logic must live in the domain crate. Keep the JSON body shape in a serde DTO with deny_unknown_fields, convert it to the domain type with a fallible mapping (unknown platform name returns None or an error), and map each domain error to a status code and a short fixed message in one pure function that is unit-tested without the Worker runtime.
```rust
use serde::Deserialize;

/// JSON body of `POST /api/posts`. Unknown fields are refused, so a client cannot
/// smuggle in a field the domain never validated (an id, a video it does not own).
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct QueuePostBody {
    pub title: String,
    pub platforms: Vec<String>,
    pub slot_at: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Platform {
    Instagram,
    Youtube,
}

#[derive(Debug, PartialEq, Eq)]
pub struct NewPost {
    pub title: String,
    pub platforms: Vec<Platform>,
    pub slot_at: i64,
}

pub fn platform_from_str(s: &str) -> Option<Platform> {
    match s {
        "instagram" => Some(Platform::Instagram),
        "youtube" => Some(Platform::Youtube),
        _ => None,
    }
}

/// No logic here beyond shape: the domain does the real validation.
/// Returns `None` if any platform name is unknown.
pub fn to_new_post(body: QueuePostBody) -> Option<NewPost> {
    let platforms = body
        .platforms
        .iter()
        .map(|p| platform_from_str(p))
        .collect::<Option<Vec<_>>>()?;
    Some(NewPost { title: body.title, platforms, slot_at: body.slot_at })
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    NotFound,
    SlotTaken,
    Invalid(&'static str),
    Storage,
}

/// One place decides every status and every message the client can see.
/// Messages are fixed text: never include storage errors, keys or URLs.
pub fn status_and_message(e: &AppError) -> (u16, &'static str) {
    match e {
        AppError::NotFound => (404, "not found"),
        AppError::SlotTaken => (409, "that slot is already taken"),
        AppError::Invalid(why) => (400, why),
        AppError::Storage => (500, "storage error"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(json: &str) -> Result<QueuePostBody, serde_json::Error> {
        serde_json::from_str(json)
    }

    #[test]
    fn maps_a_valid_body() {
        let body = parse(r#"{"title":"Reel","platforms":["instagram","youtube"],"slot_at":200}"#).unwrap();
        assert_eq!(
            to_new_post(body),
            Some(NewPost { title: "Reel".into(), platforms: vec![Platform::Instagram, Platform::Youtube], slot_at: 200 })
        );
    }

    #[test]
    fn unknown_field_is_refused() {
        assert!(parse(r#"{"title":"x","platforms":[],"slot_at":1,"id":"abc"}"#).is_err());
    }

    #[test]
    fn unknown_platform_maps_to_none() {
        let body = parse(r#"{"title":"x","platforms":["tiktok"],"slot_at":1}"#).unwrap();
        assert_eq!(to_new_post(body), None);
    }

    #[test]
    fn every_error_has_a_status_and_fixed_message() {
        let cases = [
            (AppError::NotFound, 404, "not found"),
            (AppError::SlotTaken, 409, "that slot is already taken"),
            (AppError::Invalid("title is required"), 400, "title is required"),
            (AppError::Storage, 500, "storage error"),
        ];
        for (err, status, message) in cases {
            assert_eq!(status_and_message(&err), (status, message), "{err:?}");
        }
    }
}
```
