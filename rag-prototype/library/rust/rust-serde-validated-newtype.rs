// ---
// id: rust-serde-validated-newtype
// kind: snippet
// framework: [serde, serde_json]
// title: serde model with validated newtypes via try_from, deny_unknown_fields and unit tests
// when_to_use: 'Deserialising request or config JSON where fields must be validated at parse time (email format, numeric range). Uses #[serde(try_from = "String")] newtypes so invalid data never becomes a value, plus deny_unknown_fields and defaults, with unit tests for good and bad input.'
// deps: {serde: "1 (derive)", serde_json: "1"}
// ---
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
