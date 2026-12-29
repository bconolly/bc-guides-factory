The server crate, `backend/crates/bt-server`, reads its settings in `bt_server::config`. Please add the settings
for sign-in (OIDC and MFA) and for invite links.

New public fields on `Config` (which keeps the derives it has):

- `oidc_issuer: String`
- `oidc_audience: String`
- `jwks_url: bt_auth_oidc::Url`
- `algorithms: Vec<bt_auth_oidc::AllowedAlg>`
- `mfa_claim: String`
- `mfa_values: Vec<String>`
- `invite_link_base: String`, the base that an invite token is appended to

and two new methods:

- `Config::oidc_config(&self) -> bt_auth_oidc::OidcConfig`, the settings `OidcVerifier::new` takes, with `env`
  matching the config's `app_env`.
- `Config::mfa_rule(&self) -> Result<bt_domain::MfaRule, ConfigError>`, the rule for `mfa_claim` and
  `mfa_values`. It always succeeds for a `Config` made by `from_env_map`.

The variables:

| Variable | Field | Rule |
|---|---|---|
| `OIDC_ISSUER` | `oidc_issuer` | required; kept as given |
| `OIDC_AUDIENCE` | `oidc_audience` | required; kept as given |
| `OIDC_JWKS_URL` | `jwks_url` | required; a URL that `bt_auth_oidc::url_allowed` accepts for this `APP_ENV` |
| `OIDC_ALGORITHMS` | `algorithms` | required; see below |
| `MFA_CLAIM` | `mfa_claim` | default `amr` |
| `MFA_VALUES` | `mfa_values` | default `mfa`; see below |
| `INVITE_LINK_BASE` | `invite_link_base` | required; kept as given; see below |

For all of these an empty value counts as unset. An absent required variable is `ConfigError::Missing(<NAME>)`
and an unacceptable value is `ConfigError::Invalid(<NAME>)`, with the same messages as the existing ones.

- `OIDC_ALGORITHMS` is a comma separated list of `RS256` and `ES256`, spelled exactly like that, at least one,
  none repeated. No spaces or empty items. Anything else in the list (`none`, `HS256`, other algorithms, other
  casing) makes the whole value invalid. The order is kept.
- `MFA_CLAIM` must not contain whitespace or control characters.
- `MFA_VALUES` is a comma separated list. No item may be empty or contain whitespace or control characters,
  and none may be a value that only proves a single factor, compared without regard to ASCII case: `face`,
  `fpt`, `geo`, `hwk`, `iris`, `kba`, `mca`, `otp`, `pin`, `pwd`, `rba`, `retina`, `sc`, `sms`, `swk`, `tel`,
  `user`, `vbm`, `wia` (the RFC 8176 values) and `email_otp`. Every other word is accepted.
- `INVITE_LINK_BASE` must be an absolute URL, as written ending in `/`, with no query, fragment, user name or
  password, and with a scheme and host that `bt_auth_oidc::url_allowed` accepts for this `APP_ENV`.

`env_map_from_os` must treat the new variables like the ones it already knows.

`Cargo.toml` and `Cargo.lock` already list the crates this needs; don't change them.

Add your own tests and make sure `cargo test` passes before you finish.
