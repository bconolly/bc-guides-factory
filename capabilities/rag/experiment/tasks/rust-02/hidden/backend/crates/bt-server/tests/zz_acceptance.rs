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

#[test]
fn jwks_http_only_for_loopback_in_local_and_ci() {
    let http = |host: &str| format!("http://{host}:8081/jwks.json");
    for host in ["127.0.0.1", "127.9.9.9", "[::1]", "localhost", "LOCALHOST"] {
        for app_env in ["local", "ci"] {
            let map = local(&[("APP_ENV", app_env), ("OIDC_JWKS_URL", &http(host))]);
            assert!(Config::from_env_map(&map).is_ok(), "{app_env} {host}");
        }
        let map = env(&[("DATABASE_URL", URL), ("OIDC_JWKS_URL", &http(host))]);
        invalid(&map, "OIDC_JWKS_URL");
    }
    for host in [
        "idp.example.test",
        "10.0.0.1",
        "0.0.0.0",
        "127.0.0.1.evil.test",
    ] {
        invalid(&local(&[("OIDC_JWKS_URL", &http(host))]), "OIDC_JWKS_URL");
    }
    for bad in ["ftp://127.0.0.1/jwks", "not a url", "file:///etc/passwd"] {
        invalid(&local(&[("OIDC_JWKS_URL", bad)]), "OIDC_JWKS_URL");
    }
}

#[test]
fn single_factor_or_malformed_mfa_values_are_refused() {
    for bad in [
        "pwd",
        "otp",
        "mfa,pwd",
        "sms",
        "TEL",
        "kba",
        "hwk",
        "pin",
        "email_otp",
        "mfa,",
        ",mfa",
        "mfa,,otp2",
        "mfa, otp2",
        " mfa",
        "mfa ",
        "m fa",
        "mfa\t",
        "",
    ] {
        let mut map = env(&[("DATABASE_URL", URL), ("MFA_VALUES", bad)]);
        if bad.is_empty() {
            // An empty value is the same as unset: the default applies.
            assert!(Config::from_env_map(&map).is_ok());
            map.insert("MFA_VALUES".into(), ",".into());
        }
        invalid(&map, "MFA_VALUES");
    }
    let map = env(&[("DATABASE_URL", URL), ("MFA_VALUES", "mfa,strong")]);
    assert!(Config::from_env_map(&map).is_ok());
}

#[test]
fn mfa_and_link_defaults_and_overrides() {
    let config = Config::from_env_map(&env(&[("DATABASE_URL", URL)])).unwrap();
    assert_eq!(config.mfa_claim, "amr");
    assert_eq!(config.mfa_values, ["mfa"]);
    let map = env(&[
        ("DATABASE_URL", URL),
        ("MFA_CLAIM", "acr"),
        ("MFA_VALUES", "2,3"),
    ]);
    let config = Config::from_env_map(&map).unwrap();
    assert_eq!(
        (config.mfa_claim.as_str(), config.mfa_values.len()),
        ("acr", 2)
    );
    invalid(
        &env(&[("DATABASE_URL", URL), ("MFA_CLAIM", "a b")]),
        "MFA_CLAIM",
    );
}

#[test]
fn invite_link_base_must_be_an_absolute_slash_terminated_url() {
    for bad in [
        "https://x.test",
        "/relative/",
        "invite/",
        "https://x.test/?a=b/",
        "https://x.test/#f/",
        "https://u:p@x.test/",
        "http://x.test/",
        "mailto:a@b.test/",
    ] {
        invalid(
            &env(&[("DATABASE_URL", URL), ("INVITE_LINK_BASE", bad)]),
            "INVITE_LINK_BASE",
        );
    }
    let map = local(&[("INVITE_LINK_BASE", "http://127.0.0.1:3000/join/")]);
    assert!(Config::from_env_map(&map).is_ok());
}

/// Addresses an env string can express: IPv6 flowinfo and scope ids have no text form.
fn socket_addr() -> impl Strategy<Value = SocketAddr> {
    (any::<std::net::IpAddr>(), any::<u16>()).prop_map(|(ip, port)| SocketAddr::new(ip, port))
}

/// Unparseable values, including near-valid shapes. Each contains a `~` or is otherwise not a
/// socket address, and none can appear in the fixed error text.
fn invalid_addr() -> impl Strategy<Value = String> {
    prop_oneof![
        "~[a-z0-9]{3,12}",
        "[1-9][0-9]{0,2}\\.[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}", // IPv4, no port
        "[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}:[0-9]{1,3}~[0-9]",
        (65536u32..=999_999).prop_map(|port| format!("127.0.0.1:{port}")), // port too big
        "[a-z]{3,10}:[0-9]{1,5}",                                          // hostname
    ]
}

proptest! {
    /// Deployed accepts iff the query has `sslmode=verify-full` exactly once; local and ci
    /// accept any; the error never shows the URL.
    #[test]
    fn deployed_accepts_iff_verify_full_exactly_once(
        params in proptest::collection::vec(
            prop_oneof![
                Just("sslmode=verify-full"),
                Just("sslmode=require"),
                Just("sslmode=disable"),
                Just("ssl-mode=verify-full"),
                Just("ssl-mode=disable"),
                Just("ssl%6Dode=disable"),
                Just("ssl%2Dmode=verify-full"),
                Just("application_name=zq"),
                Just("connect_timeout=5"),
            ],
            0..5,
        ),
    ) {
        let url = if params.is_empty() {
            "postgres://u:s3cretpw@h/db".to_owned()
        } else {
            format!("postgres://u:s3cretpw@h/db?{}", params.join("&"))
        };
        let is_mode = |p: &&&str| {
            ["sslmode=", "ssl-mode=", "ssl%6Dode=", "ssl%2Dmode="]
                .iter()
                .any(|k| p.starts_with(k))
        };
        let any_mode = params.iter().filter(is_mode).count();
        let full = params
            .iter()
            .filter(is_mode)
            .filter(|p| p.ends_with("=verify-full"))
            .count();
        let expect_ok = full == 1 && any_mode == 1;
        let result = Config::from_env_map(&env(&[("DATABASE_URL", &url)]));
        prop_assert_eq!(result.is_ok(), expect_ok);
        if let Err(error) = result {
            let shown = format!("{error} {error:?}");
            prop_assert!(!shown.contains("s3cretpw") && !shown.contains("zq"));
        }
        for app_env in ["local", "ci"] {
            let map = env(&[("DATABASE_URL", &url), ("APP_ENV", app_env)]);
            prop_assert!(Config::from_env_map(&map).is_ok());
        }
    }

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

    /// Whatever else is in the list, `none` and `HS*` (any case) are never accepted, and an
    /// accepted list is exactly the RS256 and ES256 entries given.
    #[test]
    fn algorithms_never_accept_none_or_hs(
        items in proptest::collection::vec(
            prop_oneof![
                Just("RS256"), Just("ES256"), Just("none"), Just("None"), Just("NONE"),
                Just("HS256"), Just("HS384"), Just("HS512"), Just("hs256"), Just("Hs512"),
                Just("PS256"), Just("EdDSA"), Just("ES384"), Just("RS256 "), Just(""),
            ],
            0..6,
        ),
    ) {
        let list = items.join(",");
        let map = env(&[("DATABASE_URL", URL), ("OIDC_ALGORITHMS", &list)]);
        let result = Config::from_env_map(&map);
        let clean = !items.is_empty()
            && items.iter().all(|i| matches!(*i, "RS256" | "ES256"))
            && items.iter().collect::<std::collections::HashSet<_>>().len() == items.len();
        prop_assert_eq!(result.is_ok(), clean, "{}", list);
        match result {
            Ok(config) => prop_assert_eq!(config.algorithms.len(), items.len()),
            // An empty list is the same as unset.
            Err(error) if list.is_empty() => {
                prop_assert_eq!(error, ConfigError::Missing("OIDC_ALGORITHMS"));
            }
            Err(error) => prop_assert_eq!(error, ConfigError::Invalid("OIDC_ALGORITHMS")),
        }
    }

    /// A valid config written back to an env map parses to the same config, twice over.
    #[test]
    fn config_round_trips_through_its_env_map(
        algs in proptest::sample::subsequence(vec!["RS256", "ES256"], 1..=2),
        claim in "[a-z]{1,8}",
        values in proptest::collection::hash_set("[a-z0-9]{3,8}", 1..4),
        loopback in prop_oneof![Just("127.0.0.1"), Just("[::1]"), Just("localhost")],
        app_env in prop_oneof![Just("local"), Just("ci")],
    ) {
        prop_assume!(values.iter().all(|v| !SINGLE_FACTOR_AMR.contains(&v.as_str())));
        let values = values.into_iter().collect::<Vec<_>>().join(",");
        let jwks = format!("http://{loopback}:8081/jwks.json");
        let map = env(&[
            ("DATABASE_URL", INSECURE),
            ("APP_ENV", app_env),
            ("OIDC_JWKS_URL", &jwks),
            ("OIDC_ALGORITHMS", &algs.join(",")),
            ("MFA_CLAIM", &claim),
            ("MFA_VALUES", &values),
        ]);
        let config = Config::from_env_map(&map).unwrap();
        let again = Config::from_env_map(&to_env_map(&config)).unwrap();
        prop_assert_eq!(&again, &config);
        prop_assert_eq!(to_env_map(&again), to_env_map(&config));
        let oidc = config.oidc_config();
        prop_assert_eq!(oidc.algorithms.len(), algs.len());
        prop_assert_eq!(oidc.mfa_claim, claim);
        prop_assert!(config.mfa_rule().is_ok());
    }

    #[test]
    fn invalid_address_names_only_that_variable(
        value in invalid_addr(),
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
