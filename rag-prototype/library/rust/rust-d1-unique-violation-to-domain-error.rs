// ---
// id: rust-d1-unique-violation-to-domain-error
// kind: snippet
// framework: [worker, d1, sqlite]
// title: Map a D1 (SQLite) UNIQUE-constraint failure to a domain lost-race error, with a tested classifier
// when_to_use: Writing a D1 repository adapter for the worker crate where the database enforces uniqueness (a UNIQUE slot or video key) so racing requests cannot both win. D1 reports the SQLite detail only in the JS error cause, so build one error text and classify it with a pure function that is unit-tested natively. Also shows the conditional UPDATE/DELETE (AND slot_at > now) and checking rows changed.
// deps: {}
// ---
#[derive(Debug, PartialEq, Eq)]
pub struct PortError(pub String);

#[derive(Debug, PartialEq, Eq)]
pub enum InsertError {
    SlotTaken,
    VideoAlreadyQueued,
    Port(PortError),
}

/// Pure: decides from the error text only, so it is testable without the Worker runtime.
/// The schema has `slot_at INTEGER NOT NULL UNIQUE` and `video_key TEXT NOT NULL UNIQUE`.
pub fn classify_insert_error(text: &str) -> InsertError {
    if text.contains("UNIQUE constraint failed: posts.slot_at") {
        InsertError::SlotTaken
    } else if text.contains("UNIQUE constraint failed: posts.video_key") {
        InsertError::VideoAlreadyQueued
    } else {
        // Anything else is an opaque storage failure. Do not echo it to the client.
        InsertError::Port(PortError("insert failed".into()))
    }
}

/// A write is only trusted as applied when D1 reports at least one changed row.
/// `None` means the driver did not report: treat it as unknown, not as success.
pub fn write_applied(changes: Option<usize>) -> bool {
    matches!(changes, Some(n) if n > 0)
}

// The adapter around it (worker 0.9; shown for shape, not compiled in this library):
//
//   let result = self.db
//       .prepare("UPDATE posts SET title = ?1, slot_at = ?2 WHERE id = ?3 AND slot_at > ?4")
//       .bind(&[title.into(), (slot_at as f64).into(), id.into(), (now as f64).into()])?
//       .run()
//       .await
//       .map_err(|e| classify_insert_error(&d1_error_text(&e)))?;
//   // D1 numbers are JS doubles: keep values far below 2^53 so the f64 is exact.
//   // The SQLite detail is in the JS error's `cause`: join `d1.cause()` and the
//   // JS error message into one string before classifying.
//   if !write_applied(meta.and_then(|m| m.changes)) { /* re-read the row to tell NotFound from NotQueued */ }

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classifies_the_two_unique_violations() {
        let cases = [
            ("D1_ERROR: UNIQUE constraint failed: posts.slot_at: SQLITE_CONSTRAINT", InsertError::SlotTaken),
            ("UNIQUE constraint failed: posts.video_key | D1_ERROR", InsertError::VideoAlreadyQueued),
        ];
        for (text, expected) in cases {
            assert_eq!(classify_insert_error(text), expected, "{text}");
        }
    }

    #[test]
    fn other_failures_are_opaque() {
        assert_eq!(
            classify_insert_error("D1_ERROR: network connection lost"),
            InsertError::Port(PortError("insert failed".into()))
        );
    }

    #[test]
    fn unknown_change_count_is_not_success() {
        assert!(write_applied(Some(1)));
        assert!(!write_applied(Some(0)));
        assert!(!write_applied(None));
    }
}
