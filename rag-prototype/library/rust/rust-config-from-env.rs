// ---
// id: rust-config-from-env
// kind: snippet
// framework: [std]
// title: Typed config from environment variables with defaults, testable without set_var
// when_to_use: Loading service configuration (port, database URL, log level, feature flags) from environment variables into a typed struct with defaults and clear errors. Takes a lookup function so tests pass a HashMap instead of calling std::env::set_var, which is unsafe in edition 2024 and racy across tests.
// deps: {}
// ---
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
