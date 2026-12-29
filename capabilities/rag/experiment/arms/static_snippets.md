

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

### serde model with validated newtypes via try_from, deny_unknown_fields and unit tests
When to use: Deserialising request or config JSON where fields must be validated at parse time (email format, numeric range). Uses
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

### shadcn Form with zod schema, field errors and server error mapping
When to use: Building a form with shadcn/ui Form components, react-hook-form and a zod schema via zodResolver - inline field validation messages, a disabled submit button while submitting, and mapping server-side validation errors back onto fields with setError (plus a root error for non-field failures).
```tsx
import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { z } from "zod";

import { Button } from "@/components/ui/button";
import { Form, FormControl, FormField, FormItem, FormLabel, FormMessage } from "@/components/ui/form";
import { Input } from "@/components/ui/input";

export const profileSchema = z.object({
  name: z.string().trim().min(2, "Name must be at least 2 characters"),
  email: z.email("Enter a valid email"),
});
export type ProfileValues = z.infer<typeof profileSchema>;

/** What the server returns on failure: per-field messages and/or a general message. */
export type SubmitResult = { ok: true } | { ok: false; fieldErrors?: Partial<Record<keyof ProfileValues, string>>; message?: string };

export function ProfileForm({
  defaultValues = { name: "", email: "" },
  onSubmit,
}: {
  defaultValues?: ProfileValues;
  onSubmit: (values: ProfileValues) => Promise<SubmitResult>;
}) {
  const form = useForm<ProfileValues>({ resolver: zodResolver(profileSchema), defaultValues });

  async function submit(values: ProfileValues) {
    const result = await onSubmit(values);
    if (result.ok) return;
    for (const [field, message] of Object.entries(result.fieldErrors ?? {})) {
      form.setError(field as keyof ProfileValues, { type: "server", message });
    }
    if (result.message) form.setError("root.server", { type: "server", message: result.message });
  }

  const rootError = form.formState.errors.root?.server?.message;

  return (
    <Form {...form}>
      <form onSubmit={form.handleSubmit(submit)} noValidate className="space-y-6">
        <FormField
          control={form.control}
          name="name"
          render={({ field }) => (
            <FormItem>
              <FormLabel>Name</FormLabel>
              <FormControl>
                <Input autoComplete="name" {...field} />
              </FormControl>
              <FormMessage />
            </FormItem>
          )}
        />
        <FormField
          control={form.control}
          name="email"
          render={({ field }) => (
            <FormItem>
              <FormLabel>Email</FormLabel>
              <FormControl>
                <Input type="email" autoComplete="email" {...field} />
              </FormControl>
              <FormMessage />
            </FormItem>
          )}
        />
        {rootError && <p role="alert">{rootError}</p>}
        <Button type="submit" disabled={form.formState.isSubmitting}>
          {form.formState.isSubmitting ? "Saving…" : "Save"}
        </Button>
      </form>
    </Form>
  );
}
```

### shadcn DataTable with TanStack Table sorting and pagination
When to use: Rendering tabular data with the shadcn Table components and @tanstack/react-table v8 - a generic DataTable<TData> taking columns and data, clickable sortable headers with aria-sort, client-side pagination with Previous/Next buttons, and an empty state.
```tsx
import * as React from "react";
import {
  flexRender,
  getCoreRowModel,
  getPaginationRowModel,
  getSortedRowModel,
  useReactTable,
  type ColumnDef,
  type SortingState,
} from "@tanstack/react-table";

import { Button } from "@/components/ui/button";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";

export function DataTable<TData, TValue>({
  columns,
  data,
  pageSize = 10,
}: {
  columns: ColumnDef<TData, TValue>[];
  data: TData[];
  pageSize?: number;
}) {
  const [sorting, setSorting] = React.useState<SortingState>([]);
  const table = useReactTable({
    data,
    columns,
    state: { sorting },
    onSortingChange: setSorting,
    getCoreRowModel: getCoreRowModel(),
    getSortedRowModel: getSortedRowModel(),
    getPaginationRowModel: getPaginationRowModel(),
    initialState: { pagination: { pageSize } },
  });

  return (
    <div className="space-y-4">
      <Table>
        <TableHeader>
          {table.getHeaderGroups().map((group) => (
            <TableRow key={group.id}>
              {group.headers.map((header) => {
                const sorted = header.column.getIsSorted();
                return (
                  <TableHead
                    key={header.id}
                    aria-sort={sorted === "asc" ? "ascending" : sorted === "desc" ? "descending" : undefined}
                  >
                    {header.isPlaceholder ? null : header.column.getCanSort() ? (
                      <Button variant="ghost" onClick={header.column.getToggleSortingHandler()}>
                        {flexRender(header.column.columnDef.header, header.getContext())}
                      </Button>
                    ) : (
                      flexRender(header.column.columnDef.header, header.getContext())
                    )}
                  </TableHead>
                );
              })}
            </TableRow>
          ))}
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
