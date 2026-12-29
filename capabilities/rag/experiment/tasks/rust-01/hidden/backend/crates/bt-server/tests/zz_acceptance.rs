//! Acceptance tests for the server settings.

use std::collections::HashMap;
use std::net::SocketAddr;

use bt_server::config::{Config, ConfigError};
use proptest::prelude::*;

const URL: &str = "postgres://user:s3cretpw@db.internal:5432/blade";

fn env(pairs: &[(&str, &str)]) -> HashMap<String, String> {
    pairs
        .iter()
        .map(|(k, v)| ((*k).into(), (*v).into()))
        .collect()
}

#[tokio::test]
async fn config_error_hides_url() {
    let bad = "not-a-url://user:s3cretpw@host with space";
    let config = Config::from_env_map(&env(&[("DATABASE_URL", bad)])).unwrap();
    let error = config.build_pool().unwrap_err();
    assert_eq!(error, ConfigError::Invalid("DATABASE_URL"));
    for text in [
        error.to_string(),
        format!("{error:?}"),
        format!("{config:?}"),
        format!("{config:#?}"),
    ] {
        assert!(!text.contains("s3cretpw"), "leaked: {text}");
        assert!(!text.contains("host with space"), "leaked: {text}");
    }
    assert!(error.to_string().contains("DATABASE_URL"));
}

#[test]
fn missing_or_empty_database_url_is_named() {
    for map in [env(&[]), env(&[("DATABASE_URL", "")])] {
        let error = Config::from_env_map(&map).unwrap_err();
        assert_eq!(error, ConfigError::Missing("DATABASE_URL"));
        assert_eq!(error.to_string(), "missing required variable DATABASE_URL");
    }
}

#[test]
fn defaults_apply_and_metrics_is_loopback() {
    let config = Config::from_env_map(&env(&[("DATABASE_URL", URL)])).unwrap();
    assert_eq!(config.bind_addr, "0.0.0.0:8080".parse().unwrap());
    assert_eq!(config.metrics_addr, "127.0.0.1:9000".parse().unwrap());
    assert!(config.metrics_addr.ip().is_loopback());
    assert_eq!(config.rust_log, "info");
    assert_eq!(config.otlp_endpoint, None);
}

#[test]
fn metrics_addr_equal_to_bind_addr_is_rejected() {
    let map = env(&[("DATABASE_URL", URL), ("BIND_ADDR", "127.0.0.1:9000")]);
    assert_eq!(
        Config::from_env_map(&map).unwrap_err(),
        ConfigError::SameAddress
    );
    let map = env(&[
        ("DATABASE_URL", URL),
        ("BIND_ADDR", "0.0.0.0:7000"),
        ("METRICS_ADDR", "0.0.0.0:7000"),
    ]);
    assert_eq!(
        Config::from_env_map(&map).unwrap_err(),
        ConfigError::SameAddress
    );
}

/// Addresses an env string can express: IPv6 flowinfo and scope ids have no text form.
fn socket_addr() -> impl Strategy<Value = SocketAddr> {
    (any::<std::net::IpAddr>(), any::<u16>()).prop_map(|(ip, port)| SocketAddr::new(ip, port))
}

proptest! {
    #[test]
    fn valid_env_round_trips(
        bind in socket_addr(),
        metrics in socket_addr(),
        log in "[a-z=,]{1,20}",
        otlp in proptest::option::of("http://[a-z]{1,10}:4318"),
    ) {
        prop_assume!(bind != metrics);
        let mut map = env(&[("DATABASE_URL", URL)]);
        map.insert("BIND_ADDR".into(), bind.to_string());
        map.insert("METRICS_ADDR".into(), metrics.to_string());
        map.insert("RUST_LOG".into(), log.clone());
        if let Some(o) = &otlp {
            map.insert("OTEL_EXPORTER_OTLP_ENDPOINT".into(), o.clone());
        }
        let config = Config::from_env_map(&map).unwrap();
        prop_assert_eq!(config.database_url.expose(), URL);
        prop_assert_eq!(config.bind_addr, bind);
        prop_assert_eq!(config.metrics_addr, metrics);
        prop_assert_eq!(config.rust_log, log);
        prop_assert_eq!(config.otlp_endpoint, otlp);
    }

    #[test]
    fn invalid_address_names_only_that_variable(
        value in "~[a-z0-9]{3,12}",
        which in prop_oneof![Just("BIND_ADDR"), Just("METRICS_ADDR")],
    ) {
        let map = env(&[("DATABASE_URL", URL), (which, &value)]);
        let error = Config::from_env_map(&map).unwrap_err();
        let shown = format!("{error} {error:?}");
        prop_assert!(shown.contains(which));
        prop_assert!(!shown.contains(&value));
        let other = if which == "BIND_ADDR" { "METRICS_ADDR" } else { "BIND_ADDR" };
        prop_assert!(!shown.contains(other));
    }
}
