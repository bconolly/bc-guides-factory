We're starting the server crate, `backend/crates/bt-server` (package `bt-server`). Its `src/lib.rs` is empty.
First job: settings from environment variables.

Please add a public module `config` (`bt_server::config`) with:

- `Config`, deriving at least `Debug`, with public fields:
  - `database_url: DatabaseUrl`
  - `bind_addr: std::net::SocketAddr`
  - `metrics_addr: std::net::SocketAddr`
  - `rust_log: String`
  - `otlp_endpoint: Option<String>`
- `Config::from_env_map(env: &std::collections::HashMap<String, String>) -> Result<Config, ConfigError>`,
  so it can be tested without touching the process environment.
- `Config::build_pool(&self) -> Result<sqlx::PgPool, ConfigError>`: a lazy pool (it must not connect yet)
  with at most 5 connections and a 2 second acquire timeout.
- `DatabaseUrl`, with `expose(&self) -> &str` returning the URL exactly as given.
- `ConfigError`, a std error deriving at least `Debug` and `PartialEq`, with the variants
  `Missing(&'static str)`, `Invalid(&'static str)` and `SameAddress`. The string is the variable's name.

The variables:

| Variable | Field | Rule |
|---|---|---|
| `DATABASE_URL` | `database_url` | required; absent or empty is `Missing("DATABASE_URL")` |
| `BIND_ADDR` | `bind_addr` | default `0.0.0.0:8080`; unparseable is `Invalid("BIND_ADDR")` |
| `METRICS_ADDR` | `metrics_addr` | default `127.0.0.1:9000`; unparseable is `Invalid("METRICS_ADDR")` |
| `RUST_LOG` | `rust_log` | default `info`; otherwise kept as given |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | `otlp_endpoint` | optional; kept as given |

- If `BIND_ADDR` and `METRICS_ADDR` end up as the same address, that is `SameAddress`, so metrics are never
  exposed publicly.
- `from_env_map` does not check the URL's format; only `build_pool` does. A database URL that cannot be parsed
  makes `build_pool` return `Invalid("DATABASE_URL")`.
- The error messages are `missing required variable <NAME>`, `invalid value for <NAME>` and
  `METRICS_ADDR must differ from BIND_ADDR`. The `Debug` output of `Missing` and `Invalid` includes the name.
- No error may contain a variable's value, and neither the database URL nor its password may ever show up in
  the `Debug` output of `Config`.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
