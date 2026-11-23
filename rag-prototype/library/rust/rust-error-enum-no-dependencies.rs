// ---
// id: rust-error-enum-no-dependencies
// kind: snippet
// framework: [std]
// title: Hand-written error enum with Display, std::error::Error and From, no thiserror
// when_to_use: A domain or library crate that keeps zero dependencies, so there is no thiserror or anyhow. Write the error enum by hand with a fixed Display text per variant (safe to show to a user), impl std::error::Error with source(), and From conversions so ? works, then test the messages.
// deps: {}
// ---
use std::fmt;

#[derive(Debug, PartialEq, Eq)]
pub enum UploadError {
    Empty,
    TooLarge { size_bytes: u64 },
}

#[derive(Debug, PartialEq, Eq)]
pub enum AppError {
    NotFound,
    Upload(UploadError),
}

// Fixed, secret-free messages: the HTTP layer can show these as they are.
impl fmt::Display for UploadError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            UploadError::Empty => write!(f, "the video is empty"),
            UploadError::TooLarge { size_bytes } => write!(f, "the video is too large ({size_bytes} bytes)"),
        }
    }
}

impl fmt::Display for AppError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            AppError::NotFound => write!(f, "no such post"),
            AppError::Upload(e) => write!(f, "upload refused: {e}"),
        }
    }
}

impl std::error::Error for UploadError {}

impl std::error::Error for AppError {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            AppError::Upload(e) => Some(e),
            AppError::NotFound => None,
        }
    }
}

// Lets `?` convert an UploadError inside a function returning AppError.
impl From<UploadError> for AppError {
    fn from(e: UploadError) -> Self {
        AppError::Upload(e)
    }
}

pub fn check_size(size_bytes: u64) -> Result<u64, UploadError> {
    match size_bytes {
        0 => Err(UploadError::Empty),
        n if n > 1_000 => Err(UploadError::TooLarge { size_bytes: n }),
        n => Ok(n),
    }
}

pub fn accept(size_bytes: u64) -> Result<u64, AppError> {
    Ok(check_size(size_bytes)?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::error::Error;

    #[test]
    fn messages_are_fixed_text() {
        assert_eq!(AppError::NotFound.to_string(), "no such post");
        assert_eq!(UploadError::Empty.to_string(), "the video is empty");
        assert_eq!(
            AppError::Upload(UploadError::TooLarge { size_bytes: 2_000 }).to_string(),
            "upload refused: the video is too large (2000 bytes)"
        );
    }

    #[test]
    fn question_mark_converts_and_keeps_the_source() {
        let err = accept(0).unwrap_err();
        assert_eq!(err, AppError::Upload(UploadError::Empty));
        assert_eq!(err.source().unwrap().to_string(), "the video is empty");
        assert!(AppError::NotFound.source().is_none());
        assert_eq!(accept(10), Ok(10));
    }
}
