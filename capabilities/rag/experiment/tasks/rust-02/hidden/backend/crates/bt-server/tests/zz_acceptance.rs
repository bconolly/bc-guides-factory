//! Acceptance tests for the sign-in and invite-link settings.

use std::collections::HashMap;
use std::net::SocketAddr;

use bt_server::config::{AppEnv, Config, ConfigError, env_map_from_os};
use proptest::prelude::*;

/// `amr` values that are no evidence of a second factor.
const SINGLE_FACTOR_AMR: [&str; 20] = [
    "face",
    "fpt",
    "geo",
    "hwk",
    "iris",
    "kba",
    "mca",
    "otp",
    "pin",
    "pwd",
    "rba",
    "retina",
    "sc",
    "sms",
    "swk",
    "tel",
    "user",
    "vbm",
    "wia",
    "email_otp",
];

const URL: &str = "postgres://user:s3cretpw@db.internal:5432/blade?sslmode=verify-full";
const INSECURE: &str = "postgres://user:s3cretpw@db.internal:5432/blade";

const OIDC: [(&str, &str); 4] = [
    ("OIDC_ISSUER", "https://idp.example.test/"),
    ("OIDC_AUDIENCE", "bladetrack"),
    ("OIDC_JWKS_URL", "https://idp.example.test/jwks.json"),
    ("OIDC_ALGORITHMS", "ES256"),
];
const LINK: (&str, &str) = ("INVITE_LINK_BASE", "https://invite.example.test/");

/// The pairs given, over a valid OIDC and invite-link base.
fn env(pairs: &[(&str, &str)]) -> HashMap<String, String> {
    let mut map = raw(&OIDC);
    map.insert(LINK.0.into(), LINK.1.into());
    map.extend(raw(pairs));
    map
}

fn raw(pairs: &[(&str, &str)]) -> HashMap<String, String> {
    pairs
        .iter()
        .map(|(k, v)| ((*k).into(), (*v).into()))
        .collect()
}

fn local(pairs: &[(&str, &str)]) -> HashMap<String, String> {
    let mut all = vec![("DATABASE_URL", INSECURE), ("APP_ENV", "local")];
    all.extend_from_slice(pairs);
    env(&all)
}

fn to_env_map(c: &Config) -> HashMap<String, String> {
    let app_env = match c.app_env {
        AppEnv::Local => "local",
        AppEnv::Ci => "ci",
        AppEnv::Deployed => "deployed",
    };
    let algs: Vec<_> = c.algorithms.iter().map(|a| a.name()).collect();
    let mut map = raw(&[
        ("APP_ENV", app_env),
        ("DATABASE_URL", c.database_url.expose()),
        ("BIND_ADDR", &c.bind_addr.to_string()),
        ("METRICS_ADDR", &c.metrics_addr.to_string()),
        ("RUST_LOG", &c.rust_log),
        ("OIDC_ISSUER", &c.oidc_issuer),
        ("OIDC_AUDIENCE", &c.oidc_audience),
        ("OIDC_JWKS_URL", c.jwks_url.as_str()),
        ("OIDC_ALGORITHMS", &algs.join(",")),
        ("MFA_CLAIM", &c.mfa_claim),
        ("MFA_VALUES", &c.mfa_values.join(",")),
        ("INVITE_LINK_BASE", &c.invite_link_base),
    ]);
    if let Some(o) = &c.otlp_endpoint {
        map.insert("OTEL_EXPORTER_OTLP_ENDPOINT".into(), o.clone());
    }
    map
}

fn invalid(map: &HashMap<String, String>, var: &'static str) {
    let error = Config::from_env_map(map).unwrap_err();
    assert_eq!(error, ConfigError::Invalid(var));
    assert_eq!(error.to_string(), format!("invalid value for {var}"));
}

#[test]
fn deployed_requires_verify_full_and_unset_app_env_is_deployed() {
    for app_env in [None, Some("deployed")] {
        let mut pairs = vec![("DATABASE_URL", INSECURE)];
        if let Some(v) = app_env {
            pairs.push(("APP_ENV", v));
        }
        let error = Config::from_env_map(&env(&pairs)).unwrap_err();
        assert_eq!(error, ConfigError::Invalid("DATABASE_URL"));
        let shown = format!("{error} {error:?}");
        assert!(!shown.contains("s3cretpw") && !shown.contains("db.internal"));
    }
    assert!(Config::from_env_map(&env(&[("DATABASE_URL", URL)])).is_ok());
    for app_env in ["local", "ci"] {
        let map = env(&[("DATABASE_URL", INSECURE), ("APP_ENV", app_env)]);
        assert!(Config::from_env_map(&map).is_ok());
    }
}

#[test]
fn unknown_app_env_is_invalid_and_named() {
    let map = env(&[("DATABASE_URL", URL), ("APP_ENV", "prod-ish")]);
    let error = Config::from_env_map(&map).unwrap_err();
    assert_eq!(error, ConfigError::Invalid("APP_ENV"));
    assert!(!format!("{error}").contains("prod-ish"));
}

#[test]
fn deployed_rejects_duplicate_or_other_sslmode() {
    let base = "postgres://u:s3cretpw@h/db";
    for url in [
        format!("{base}?sslmode=verify-full&sslmode=verify-full"),
        format!("{base}?sslmode=verify-full&sslmode=disable"),
        format!("{base}?sslmode=require"),
        format!("{base}?sslmode=verify-ca"),
        format!("{base}?xsslmode=verify-full"),
        format!("{base}?sslmode=verify-full-not"),
        format!("{base}#sslmode=verify-full"),
        format!("{base}?sslmode=verify-full&ssl-mode=disable"),
        format!("{base}?sslmode=verify-full&ssl%6Dode=disable"),
        format!("{base}?ssl-mode=disable&sslmode=verify-full"),
    ] {
        let map = env(&[("DATABASE_URL", &url)]);
        assert_eq!(
            Config::from_env_map(&map).unwrap_err(),
            ConfigError::Invalid("DATABASE_URL"),
            "{url}"
        );
    }
    let ok = format!("{base}?application_name=x&sslmode=verify-full");
    assert!(Config::from_env_map(&env(&[("DATABASE_URL", &ok)])).is_ok());
}

#[tokio::test]
async fn config_error_hides_url() {
    let bad = "not-a-url://user:s3cretpw@host with space";
    let config =
        Config::from_env_map(&env(&[("DATABASE_URL", bad), ("APP_ENV", "local")])).unwrap();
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

#[test]
fn non_utf8_known_value_is_invalid_and_unknown_is_skipped() {
    use std::ffi::OsString;
    use std::os::unix::ffi::OsStringExt;
    let bad = OsString::from_vec(vec![b'p', 0xff, 0xfe, b's']);
    let ok = |k: &str, v: &str| (OsString::from(k), OsString::from(v));
    let vars = vec![
        ok("DATABASE_URL", URL),
        (OsString::from("BIND_ADDR"), bad.clone()),
    ];
    assert_eq!(
        env_map_from_os(vars),
        Err(ConfigError::Invalid("BIND_ADDR"))
    );
    let vars = vec![
        ok("DATABASE_URL", URL),
        (OsString::from("OTHER"), bad.clone()),
        (bad.clone(), OsString::from("x")),
    ];
    let map = env_map_from_os(vars).unwrap();
    assert_eq!(map.len(), 1);
    assert_eq!(map["DATABASE_URL"], URL);
}

#[test]
fn required_oidc_and_link_variables_are_named_when_missing_or_empty() {
    for var in [
        "OIDC_ISSUER",
        "OIDC_AUDIENCE",
        "OIDC_JWKS_URL",
        "OIDC_ALGORITHMS",
        "INVITE_LINK_BASE",
    ] {
        for value in [None, Some("")] {
            let mut map = env(&[("DATABASE_URL", URL)]);
            match value {
                Some(v) => map.insert(var.into(), v.into()),
                None => map.remove(var),
            };
            let error = Config::from_env_map(&map).unwrap_err();
            assert_eq!(error, ConfigError::Missing(var_static(var)));
        }
    }
}

fn var_static(var: &str) -> &'static str {
    [
        "OIDC_ISSUER",
        "OIDC_AUDIENCE",
        "OIDC_JWKS_URL",
        "OIDC_ALGORITHMS",
        "INVITE_LINK_BASE",
    ]
    .into_iter()
    .find(|k| *k == var)
    .unwrap()
}

