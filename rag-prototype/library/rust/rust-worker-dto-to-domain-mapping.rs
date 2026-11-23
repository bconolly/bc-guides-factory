// ---
// id: rust-worker-dto-to-domain-mapping
// kind: template
// framework: [serde, serde_json, worker]
// title: Worker request DTO with deny_unknown_fields, mapped to a domain type, and domain errors mapped to HTTP status
// when_to_use: A Cloudflare Worker (worker crate) or any HTTP edge where logic must live in the domain crate. Keep the JSON body shape in a serde DTO with deny_unknown_fields, convert it to the domain type with a fallible mapping (unknown platform name returns None or an error), and map each domain error to a status code and a short fixed message in one pure function that is unit-tested without the Worker runtime.
// deps: {serde: "1", serde_json: "1"}
// ---
use serde::Deserialize;

/// JSON body of `POST /api/posts`. Unknown fields are refused, so a client cannot
/// smuggle in a field the domain never validated (an id, a video it does not own).
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct QueuePostBody {
    pub title: String,
    pub platforms: Vec<String>,
    pub slot_at: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Platform {
    Instagram,
    Youtube,
}

#[derive(Debug, PartialEq, Eq)]
pub struct NewPost {
    pub title: String,
    pub platforms: Vec<Platform>,
    pub slot_at: i64,
}

pub fn platform_from_str(s: &str) -> Option<Platform> {
    match s {
        "instagram" => Some(Platform::Instagram),
        "youtube" => Some(Platform::Youtube),
        _ => None,
    }
}

/// No logic here beyond shape: the domain does the real validation.
/// Returns `None` if any platform name is unknown.
pub fn to_new_post(body: QueuePostBody) -> Option<NewPost> {
    let platforms = body
        .platforms
        .iter()
        .map(|p| platform_from_str(p))
        .collect::<Option<Vec<_>>>()?;
    Some(NewPost { title: body.title, platforms, slot_at: body.slot_at })
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    NotFound,
    SlotTaken,
    Invalid(&'static str),
    Storage,
}

/// One place decides every status and every message the client can see.
/// Messages are fixed text: never include storage errors, keys or URLs.
pub fn status_and_message(e: &AppError) -> (u16, &'static str) {
    match e {
        AppError::NotFound => (404, "not found"),
        AppError::SlotTaken => (409, "that slot is already taken"),
        AppError::Invalid(why) => (400, why),
        AppError::Storage => (500, "storage error"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(json: &str) -> Result<QueuePostBody, serde_json::Error> {
        serde_json::from_str(json)
    }

    #[test]
    fn maps_a_valid_body() {
        let body = parse(r#"{"title":"Reel","platforms":["instagram","youtube"],"slot_at":200}"#).unwrap();
        assert_eq!(
            to_new_post(body),
            Some(NewPost { title: "Reel".into(), platforms: vec![Platform::Instagram, Platform::Youtube], slot_at: 200 })
        );
    }

    #[test]
    fn unknown_field_is_refused() {
        assert!(parse(r#"{"title":"x","platforms":[],"slot_at":1,"id":"abc"}"#).is_err());
    }

    #[test]
    fn unknown_platform_maps_to_none() {
        let body = parse(r#"{"title":"x","platforms":["tiktok"],"slot_at":1}"#).unwrap();
        assert_eq!(to_new_post(body), None);
    }

    #[test]
    fn every_error_has_a_status_and_fixed_message() {
        let cases = [
            (AppError::NotFound, 404, "not found"),
            (AppError::SlotTaken, 409, "that slot is already taken"),
            (AppError::Invalid("title is required"), 400, "title is required"),
            (AppError::Storage, 500, "storage error"),
        ];
        for (err, status, message) in cases {
            assert_eq!(status_and_message(&err), (status, message), "{err:?}");
        }
    }
}
