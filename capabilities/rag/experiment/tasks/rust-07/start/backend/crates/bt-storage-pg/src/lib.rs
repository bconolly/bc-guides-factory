//! Postgres adapter: a bounded connection pool, the readiness probe and the club stores.

mod store;

use std::time::Duration;

use bt_domain::{DependencyProbe, ProbeOutcome};
use sqlx::postgres::{PgConnectOptions, PgPoolOptions, PgSslMode};
use sqlx::{ConnectOptions, PgPool};

/// The database URL could not be parsed. Carries no detail, so the URL cannot leak.
#[derive(Debug, PartialEq, Eq)]
pub struct InvalidDatabaseUrl;

impl std::fmt::Display for InvalidDatabaseUrl {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("invalid database url")
    }
}

impl std::error::Error for InvalidDatabaseUrl {}

pub use store::PgStore;

/// Apply the embedded migrations (sqlx holds an advisory lock for the run).
pub async fn migrate(pool: &PgPool) -> Result<(), sqlx::migrate::MigrateError> {
    sqlx::migrate!("./migrations").run(pool).await
}

/// A bounded pool that connects lazily. `acquire_timeout` caps how long a caller waits for a
/// connection, so an unreachable database fails fast instead of hanging a request.
pub fn connect_pool(
    url: &str,
    max_connections: u32,
    acquire_timeout: Duration,
) -> Result<PgPool, InvalidDatabaseUrl> {
    let options = url
        .parse::<PgConnectOptions>()
        .map_err(|_| InvalidDatabaseUrl)?
        .disable_statement_logging();
    Ok(PgPoolOptions::new()
        .max_connections(max_connections)
        .acquire_timeout(acquire_timeout)
        .connect_lazy_with(options))
}

/// True when sqlx would connect with `verify-full`, and the URL sets the mode exactly once.
/// Decided on what sqlx will use (percent-decoded keys, the `ssl-mode` alias, last value wins),
/// not on the raw text. An unparseable URL is false.
pub fn requires_verify_full(url: &str) -> bool {
    let Ok(options) = url.parse::<PgConnectOptions>() else {
        return false;
    };
    let without_fragment = url.split('#').next().unwrap_or_default();
    let mode_keys = without_fragment
        .split_once('?')
        .map_or("", |(_, query)| query)
        .split('&')
        .filter(|pair| {
            let key = decode_key(pair.split('=').next().unwrap_or_default());
            key == "sslmode" || key == "ssl-mode"
        })
        .count();
    mode_keys == 1 && matches!(options.get_ssl_mode(), PgSslMode::VerifyFull)
}

fn decode_key(raw: &str) -> String {
    let bytes = raw.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let hex = bytes
            .get(i + 1..i + 3)
            .and_then(|h| std::str::from_utf8(h).ok())
            .and_then(|h| u8::from_str_radix(h, 16).ok());
        match (bytes[i], hex) {
            (b'%', Some(b)) => {
                out.push(b);
                i += 3;
            }
            (b, _) => {
                out.push(b);
                i += 1;
            }
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub struct PostgresProbe {
    pool: PgPool,
}

impl PostgresProbe {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait::async_trait]
impl DependencyProbe for PostgresProbe {
    fn name(&self) -> &'static str {
        "postgres"
    }

    #[tracing::instrument(skip_all, name = "db.readiness_check")]
    async fn check(&self) -> ProbeOutcome {
        match sqlx::query("SELECT 1").execute(&self.pool).await {
            Ok(_) => ProbeOutcome::Up,
            Err(error) => {
                tracing::warn!(
                    dependency = "postgres",
                    error_kind = error_kind(&error),
                    "probe failed"
                );
                ProbeOutcome::Down
            }
        }
    }
}

pub(crate) fn error_kind(error: &sqlx::Error) -> &'static str {
    match error {
        sqlx::Error::PoolTimedOut => "pool_timed_out",
        sqlx::Error::PoolClosed => "pool_closed",
        sqlx::Error::Io(_) => "io",
        sqlx::Error::Tls(_) => "tls",
        sqlx::Error::Database(_) => "database",
        _ => "other",
    }
}

#[cfg(test)]
mod tests {
    use super::requires_verify_full;

    use super::error_kind;

    #[test]
    fn pool_timeout_maps_to_pool_timed_out() {
        assert_eq!(error_kind(&sqlx::Error::PoolTimedOut), "pool_timed_out");
    }

    #[test]
    fn pool_closed_and_unknown_errors_map_to_their_kinds() {
        assert_eq!(error_kind(&sqlx::Error::PoolClosed), "pool_closed");
        assert_eq!(error_kind(&sqlx::Error::RowNotFound), "other");
    }

    #[test]
    fn verify_full_decision_follows_sqlx() {
        let base = "postgres://u:p@h/db";
        for (query, want) in [
            ("sslmode=verify-full", true),
            ("ssl-mode=verify-full", true),
            ("ssl%6Dode=verify-full", true),
            ("sslmode=verify-full&ssl-mode=disable", false),
            ("sslmode=verify-full&ssl%6Dode=disable", false),
            ("sslmode=verify-full&sslmode=verify-full", false),
            ("sslmode=require", false),
            ("application_name=x", false),
        ] {
            assert_eq!(
                requires_verify_full(&format!("{base}?{query}")),
                want,
                "{query}"
            );
        }
        assert!(!requires_verify_full("not a url"));
    }
}
