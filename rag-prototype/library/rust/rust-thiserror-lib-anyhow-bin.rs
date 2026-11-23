// ---
// id: rust-thiserror-lib-anyhow-bin
// kind: convention
// framework: [thiserror, anyhow]
// title: Error handling convention - thiserror enums in libraries, anyhow with context in binaries
// when_to_use: 'Deciding how to define and propagate errors in a Rust crate. Library code returns a typed error enum built with thiserror and #[from]; application or main code uses anyhow::Result and .context() to add human-readable context.'
// deps: {thiserror: "2", anyhow: "1"}
// ---
// Convention:
// - Library modules: one `Error` enum per module or crate, `#[derive(thiserror::Error)]`,
//   `#[from]` for wrapped sources, messages in lower case without trailing full stops.
// - Never return `anyhow::Error` from a library API; callers cannot match on it.
// - Binaries / main / CLI handlers: `anyhow::Result<T>` and `.with_context(|| ...)` at
//   each I/O boundary so the final report reads like a stack of reasons.
// - Print with `{:#}` (anyhow) to show the whole chain on one line.
use std::{fs, num::ParseIntError, path::Path};

use anyhow::Context;

#[derive(Debug, thiserror::Error)]
pub enum ConfigError {
    #[error("could not read config file")]
    Io(#[from] std::io::Error),
    #[error("port is not a number")]
    BadPort(#[from] ParseIntError),
    #[error("missing key `{0}`")]
    Missing(&'static str),
}

/// Library-style function: typed error.
pub fn parse_port(text: &str) -> Result<u16, ConfigError> {
    let line = text
        .lines()
        .find_map(|l| l.strip_prefix("port="))
        .ok_or(ConfigError::Missing("port"))?;
    Ok(line.trim().parse::<u16>()?)
}

pub fn read_port(path: &Path) -> Result<u16, ConfigError> {
    parse_port(&fs::read_to_string(path)?)
}

/// Application-style function: anyhow with context.
pub fn load_port_for_app(path: &Path) -> anyhow::Result<u16> {
    read_port(path).with_context(|| format!("loading port from {}", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn typed_errors_can_be_matched() {
        assert!(matches!(parse_port("host=x"), Err(ConfigError::Missing("port"))));
        assert!(matches!(parse_port("port=abc"), Err(ConfigError::BadPort(_))));
        assert_eq!(parse_port("port= 8080\n").unwrap(), 8080);
    }

    #[test]
    fn anyhow_chain_includes_context_and_source() {
        let err = load_port_for_app(Path::new("/definitely/missing.conf")).unwrap_err();
        let chain = format!("{err:#}");
        assert!(chain.starts_with("loading port from /definitely/missing.conf: could not read config file"));
    }
}
