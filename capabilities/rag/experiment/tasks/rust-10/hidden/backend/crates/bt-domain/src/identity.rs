//! Identity: who is calling. Pure types and the MFA rule (AC-8, AC-9, AC-15).

use std::fmt;

use serde_json::Value;
use uuid::Uuid;

/// Our own id for a person, keyed by (issuer, subject).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct PersonId(Uuid);

impl PersonId {
    pub fn new(id: Uuid) -> Self {
        Self(id)
    }

    pub fn as_uuid(&self) -> Uuid {
        self.0
    }
}

/// A claim value as it arrived in the token. Any JSON; `missing()` is the absent claim.
#[derive(Clone, PartialEq)]
pub struct ClaimValue(Value);

impl ClaimValue {
    pub fn missing() -> Self {
        Self(Value::Null)
    }
}

impl From<Value> for ClaimValue {
    fn from(v: Value) -> Self {
        Self(v)
    }
}

impl fmt::Debug for ClaimValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("ClaimValue(<redacted>)")
    }
}

/// The `email` claim, present only when `email_verified` is boolean `true`
/// (OpenID Connect Core 1.0, section 5.1). `Debug` never shows the address.
#[derive(Clone, PartialEq, Eq)]
pub struct VerifiedEmail(String);

impl VerifiedEmail {
    pub fn from_claims(email: Option<&str>, email_verified: &ClaimValue) -> Option<Self> {
        match (email, &email_verified.0) {
            (Some(e), Value::Bool(true)) if !e.is_empty() => Some(Self(e.to_owned())),
            _ => None,
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for VerifiedEmail {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("VerifiedEmail(<redacted>)")
    }
}

/// The caller after the token and the MFA rule passed.
#[derive(Clone, PartialEq, Eq)]
pub struct Principal {
    pub person_id: PersonId,
    pub verified_email: Option<VerifiedEmail>,
}

impl Principal {
    pub fn new(person_id: PersonId, verified_email: Option<VerifiedEmail>) -> Self {
        Self {
            person_id,
            verified_email,
        }
    }
}

impl fmt::Debug for Principal {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Principal(<redacted>)")
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MfaRuleError {
    EmptyClaim,
    NoValues,
}

/// The configurable MFA rule (AC-9): the named claim must be a string equal to,
/// or an array of strings containing, one accepted value.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MfaRule {
    claim: String,
    accepted: Vec<String>,
}

impl MfaRule {
    pub fn new(claim: &str, accepted: Vec<String>) -> Result<Self, MfaRuleError> {
        if claim.is_empty() {
            return Err(MfaRuleError::EmptyClaim);
        }
        if accepted.is_empty() || accepted.iter().any(String::is_empty) {
            return Err(MfaRuleError::NoValues);
        }
        Ok(Self {
            claim: claim.to_owned(),
            accepted,
        })
    }

    pub fn claim(&self) -> &str {
        &self.claim
    }

    pub fn is_satisfied(&self, evidence: &ClaimValue) -> bool {
        let ok = |s: &str| self.accepted.iter().any(|a| a == s);
        match &evidence.0 {
            Value::String(s) => ok(s),
            Value::Array(a) => {
                a.iter().all(Value::is_string) && a.iter().any(|v| v.as_str().is_some_and(ok))
            }
            _ => false,
        }
    }
}

/// Why a token was refused. Fixed labels only, so no token text reaches a log.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TokenRejected {
    Missing,
    Malformed,
    BadSignature,
    UnknownKey,
    WrongIssuer,
    WrongAudience,
    Expired,
    NotYetValid,
    AlgorithmNotAllowed,
    KeysUnavailable,
}

impl TokenRejected {
    pub const ALL: [TokenRejected; 10] = [
        Self::Missing,
        Self::Malformed,
        Self::BadSignature,
        Self::UnknownKey,
        Self::WrongIssuer,
        Self::WrongAudience,
        Self::Expired,
        Self::NotYetValid,
        Self::AlgorithmNotAllowed,
        Self::KeysUnavailable,
    ];

    /// Metric label for `auth_rejections_total{reason}`.
    pub fn label(&self) -> &'static str {
        match self {
            Self::Missing => "missing",
            Self::Malformed => "malformed",
            Self::BadSignature => "bad_signature",
            Self::UnknownKey => "unknown_key",
            Self::WrongIssuer => "wrong_issuer",
            Self::WrongAudience => "wrong_audience",
            Self::Expired => "expired",
            Self::NotYetValid => "not_yet_valid",
            Self::AlgorithmNotAllowed => "algorithm_not_allowed",
            Self::KeysUnavailable => "keys_unavailable",
        }
    }
}

/// A token whose signature, issuer, audience and expiry passed.
#[derive(Clone)]
pub struct VerifiedToken {
    pub issuer: String,
    pub subject: String,
    pub email: Option<String>,
    pub email_verified: ClaimValue,
    pub mfa_evidence: ClaimValue,
}

impl fmt::Debug for VerifiedToken {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("VerifiedToken(<redacted>)")
    }
}

/// Port: verify a bearer token (adapter: bt-auth-oidc).
#[async_trait::async_trait]
pub trait TokenVerifier: Send + Sync {
    async fn verify(&self, token: &str) -> Result<VerifiedToken, TokenRejected>;
}
