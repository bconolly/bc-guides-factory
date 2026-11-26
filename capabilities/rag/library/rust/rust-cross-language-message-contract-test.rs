// ---
// id: rust-cross-language-message-contract-test
// kind: test_pattern
// framework: [std]
// title: Keep a server error text and the web client's matching constant in sync with an include_str! test
// when_to_use: The frontend recognises a specific server response by its exact text (a 409 conflict message, a fixed error line) and the two live in different languages, so a rename on either side silently breaks the UI. Put the text in one Rust const used by the status mapper, and add a Rust unit test that include_str!s the TypeScript file and asserts it declares `export const NAME = "<same text>"`. Comment both sides to point at each other. No codegen, no shared JSON file.
// deps: {}
// ---

/// The 409 text. The web client matches it exactly (`SAVE_CONFLICT_MESSAGE` in
/// `web/src/lib/api.ts`); a test here reads that file and checks the two agree.
pub const CONFLICT_MESSAGE: &str = "settings changed since you loaded them";

#[derive(Debug, PartialEq, Eq)]
pub enum SaveError {
    Invalid,
    Conflict,
    Storage,
}

/// The only place status and client-visible text are chosen.
pub fn status_and_message(e: &SaveError) -> (u16, &'static str) {
    match e {
        SaveError::Invalid => (400, "bad request"),
        SaveError::Conflict => (409, CONFLICT_MESSAGE),
        SaveError::Storage => (500, "internal error"),
    }
}

/// True when `source` (a TypeScript file's text) declares `NAME = "value"`, in double quotes.
/// Kept strict on purpose: a reformat on the TS side should fail the test, not pass by accident.
pub fn declares_string_const(source: &str, name: &str, value: &str) -> bool {
    source.contains(&format!("{name} = \"{value}\""))
}

#[cfg(test)]
mod tests {
    use super::*;

    // In the real crate the test reads the client file itself, so either side changing fails it:
    //
    //     #[test]
    //     fn the_conflict_text_is_the_one_the_web_client_looks_for() {
    //         let api = include_str!("../../../web/src/lib/api.ts");
    //         assert!(declares_string_const(api, "SAVE_CONFLICT_MESSAGE", CONFLICT_MESSAGE));
    //         assert_eq!(status_and_message(&SaveError::Conflict), (409, CONFLICT_MESSAGE));
    //     }
    //
    // include_str! is resolved at compile time relative to this file, so a moved or deleted
    // client file is a build error, not a skipped test. Below, an inline string stands in for it.

    const CLIENT_TS: &str = r#"
/**
 * The server's fixed 409 text. Must equal CONFLICT_MESSAGE in the Rust crate;
 * a Rust test reads this file and fails if the two differ.
 */
export const SAVE_CONFLICT_MESSAGE = "settings changed since you loaded them";
export const isSaveConflict = (e: unknown) => e instanceof ApiError && e.status === 409 && e.message === SAVE_CONFLICT_MESSAGE;
"#;

    #[test]
    fn the_conflict_text_is_the_one_the_client_looks_for() {
        assert!(declares_string_const(CLIENT_TS, "SAVE_CONFLICT_MESSAGE", CONFLICT_MESSAGE));
        assert_eq!(status_and_message(&SaveError::Conflict), (409, CONFLICT_MESSAGE));
    }

    #[test]
    fn a_changed_text_on_either_side_is_caught() {
        assert!(!declares_string_const(CLIENT_TS, "SAVE_CONFLICT_MESSAGE", "settings changed"));
        let renamed = CLIENT_TS.replace("SAVE_CONFLICT_MESSAGE =", "CONFLICT =");
        assert!(!declares_string_const(&renamed, "SAVE_CONFLICT_MESSAGE", CONFLICT_MESSAGE));
    }

    #[test]
    fn other_errors_keep_their_fixed_text() {
        assert_eq!(status_and_message(&SaveError::Invalid), (400, "bad request"));
        assert_eq!(status_and_message(&SaveError::Storage), (500, "internal error"));
    }
}
