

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
        </TableHeader>
        <TableBody>
          {table.getRowModel().rows.length ? (
            table.getRowModel().rows.map((row) => (
              <TableRow key={row.id}>
                {row.getVisibleCells().map((cell) => (
                  <TableCell key={cell.id}>{flexRender(cell.column.columnDef.cell, cell.getContext())}</TableCell>
                ))}
              </TableRow>
            ))
          ) : (
            <TableRow>
              <TableCell colSpan={columns.length}>No results.</TableCell>
            </TableRow>
          )}
        </TableBody>
      </Table>
      <div className="flex items-center justify-end gap-2">
        <span>
          Page {table.getState().pagination.pageIndex + 1} of {Math.max(table.getPageCount(), 1)}
        </span>
        <Button variant="outline" size="sm" onClick={() => table.previousPage()} disabled={!table.getCanPreviousPage()}>
          Previous
        </Button>
        <Button variant="outline" size="sm" onClick={() => table.nextPage()} disabled={!table.getCanNextPage()}>
          Next
        </Button>
      </div>
    </div>
  );
}
```

### shadcn Dialog edit flow with a TanStack Query optimistic update and rollback
When to use: Editing an item in a shadcn Dialog and updating the cached list immediately (optimistic update) with useMutation - onMutate cancels queries and snapshots the cache, onError rolls back and shows an error, onSettled invalidates; the dialog closes on submit.
```tsx
import * as React from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

export type Item = { id: number; name: string };
export const itemsKey = ["items"] as const;

export function useRenameItem(rename: (id: number, name: string) => Promise<Item>) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, name }: { id: number; name: string }) => rename(id, name),
    onMutate: async ({ id, name }) => {
      await qc.cancelQueries({ queryKey: itemsKey }); // stop in-flight refetches overwriting us
      const previous = qc.getQueryData<Item[]>(itemsKey);
      qc.setQueryData<Item[]>(itemsKey, (old) => old?.map((it) => (it.id === id ? { ...it, name } : it)));
      return { previous };
    },
    onError: (_err, _vars, context) => {
      if (context?.previous) qc.setQueryData(itemsKey, context.previous);
    },
    onSettled: () => qc.invalidateQueries({ queryKey: itemsKey }),
  });
}

export function RenameDialog({
  item,
  rename,
}: {
  item: Item;
  rename: (id: number, name: string) => Promise<Item>;
}) {
  const [open, setOpen] = React.useState(false);
  const [name, setName] = React.useState(item.name);
  const mutation = useRenameItem(rename);
  const inputId = React.useId();

  function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    mutation.mutate({ id: item.id, name: name.trim() });
    setOpen(false);
  }

  return (
    <>
      <Dialog open={open} onOpenChange={(o) => { setOpen(o); if (o) setName(item.name); }}>
        <DialogTrigger asChild>
          <Button variant="outline">Rename</Button>
        </DialogTrigger>
        <DialogContent>
          <form onSubmit={onSubmit}>
            <DialogHeader>
              <DialogTitle>Rename item</DialogTitle>
              <DialogDescription>Changes show immediately and roll back if saving fails.</DialogDescription>
            </DialogHeader>
            <Label htmlFor={inputId}>Name</Label>
            <Input id={inputId} value={name} onChange={(e) => setName(e.target.value)} />
            <DialogFooter>
              <Button type="submit" disabled={!name.trim()}>Save</Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
      {mutation.isError && <p role="alert">Rename failed. Your change was undone.</p>}
    </>
  );
}
```

### Testing TanStack Query components with a fresh QueryClient wrapper and mocked fetchers
When to use: Testing React components or hooks that use useQuery/useMutation - create a new QueryClient per test with retries off, wrap render in QueryClientProvider, mock the fetch layer with vi.fn, and await findBy* for loading, success and error states.
```tsx
import * as React from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { TodoBrowser, type TodoApi } from "./react-query-list-detail";

/** New client per test: no shared cache, no retries (so errors surface at once). */
export function renderWithClient(ui: React.ReactElement) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false, gcTime: Infinity } } });
  return { client, ...render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>) };
}

const todos = [
  { id: 1, title: "Write tests", done: false },
  { id: 2, title: "Ship", done: true },
];

describe("TodoBrowser", () => {
  it("loads the list, then the detail of the clicked item", async () => {
    const api: TodoApi = {
      list: vi.fn().mockResolvedValue(todos),
      get: vi.fn().mockImplementation(async (id: number) => todos.find((t) => t.id === id)!),
    };
    const user = userEvent.setup();
    renderWithClient(<TodoBrowser api={api} />);

    expect(screen.getByText("Loading…")).toBeInTheDocument();
    await user.click(await screen.findByRole("button", { name: "Ship" }));

    expect(await screen.findByText("Ship: done")).toBeInTheDocument();
    expect(api.get).toHaveBeenCalledWith(2);
    expect(api.get).toHaveBeenCalledTimes(1); // detail query was disabled until selection
  });

  it("shows the error state", async () => {
    const api: TodoApi = { list: vi.fn().mockRejectedValue(new Error("500")), get: vi.fn() };
    renderWithClient(<TodoBrowser api={api} />);
    expect(await screen.findByRole("alert")).toHaveTextContent("Could not load todos: 500");
  });

  it("shows the empty state", async () => {
    renderWithClient(<TodoBrowser api={{ list: vi.fn().mockResolvedValue([]), get: vi.fn() }} />);
    expect(await screen.findByText("No todos yet.")).toBeInTheDocument();
  });
});
```

### Vitest + React Testing Library setup file with jest-dom matchers and cleanup
When to use: Setting up or fixing the test environment for a React/shadcn project - the vitest setup file that registers jest-dom matchers like toBeInTheDocument, cleans up the DOM after each test, and polyfills APIs jsdom lacks that Radix/shadcn components call.
```tsx
// vitest.config.ts (for reference):
//   test: { environment: "jsdom", setupFiles: ["./src/test/setup.ts"] },
//   resolve: { alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) } }
// Conventions:
// - Query by role and accessible name first (getByRole("button", { name: /save/i })),
//   by label for inputs, by text last. Avoid test ids unless nothing else is stable.
// - Use userEvent.setup() rather than fireEvent for user interactions.
// - Await findBy* for anything that appears after a promise resolves.
import "@testing-library/jest-dom/vitest";
import { cleanup } from "@testing-library/react";
import { afterEach } from "vitest";

afterEach(() => {
  cleanup();
});

// jsdom does not implement these; Radix (Dialog, Select, Popover) touches them.
if (!window.matchMedia) {
  window.matchMedia = (query: string) =>
    ({
      matches: false,
      media: query,
      onchange: null,
      addEventListener: () => {},
      removeEventListener: () => {},
      addListener: () => {},
      removeListener: () => {},
      dispatchEvent: () => false,
    }) as MediaQueryList;
}
if (!("ResizeObserver" in window)) {
  (window as unknown as { ResizeObserver: unknown }).ResizeObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  };
}
Element.prototype.scrollIntoView ??= function () {};
Element.prototype.hasPointerCapture ??= () => false;
```
