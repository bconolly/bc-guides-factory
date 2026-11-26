// ---
// id: rust-sqlite3-cli-sql-test-skip-unless-ci
// kind: test_pattern
// framework: [std]
// title: Test SQL constants against real SQLite through the sqlite3 command, skipped locally but required on CI
// when_to_use: Proving that the SQL strings a D1/SQLite adapter uses actually work (a compare-and-set UPDATE changes 0 rows when stale, INSERT ... ON CONFLICT DO NOTHING, column types after binding doubles) without a database crate or the Worker runtime. Pipe schema plus statements into `sqlite3 :memory: -bail`, bind with .parameter set, read changes(). Skip with a note when sqlite3 is missing, but panic when CI is set so CI cannot pass silently, and treat only io::ErrorKind::NotFound as missing.
// deps: {}
// ---
use std::io::Write;
use std::process::{Command, Stdio};

/// In a real crate this is `include_str!("../migrations/0001_init.sql")`, one per migration.
pub const SCHEMA: &str = "CREATE TABLE settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    enabled INTEGER NOT NULL CHECK (enabled IN (0, 1)),
    updated_at INTEGER NOT NULL
);";

/// The statements under test: the same constants the adapter binds at runtime.
pub const INSERT_SQL: &str =
    "INSERT INTO settings (id, enabled, updated_at) VALUES (1, ?1, ?2) ON CONFLICT (id) DO NOTHING";
pub const UPDATE_SQL: &str =
    "UPDATE settings SET enabled = ?1, updated_at = ?2 WHERE id = 1 AND updated_at = ?3";

/// Only "not found" means sqlite3 is not installed; any other spawn error is a real fault.
pub fn is_missing(e: &std::io::Error) -> bool {
    e.kind() == std::io::ErrorKind::NotFound
}

/// What to do when sqlite3 cannot be found: skip off CI, fail on CI.
pub fn on_missing_sqlite(ci: bool) -> Option<String> {
    assert!(!ci, "sqlite3 is required when CI is set, but it was not found");
    eprintln!("sqlite3 not found: skipping the SQL test");
    None
}

/// Runs the script in a fresh in-memory database and returns what it printed.
/// `None` means sqlite3 is not available here (and CI is not set).
pub fn sqlite(script: &str) -> Option<String> {
    let child = Command::new("sqlite3")
        .args([":memory:", "-bail"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn();
    let mut child = match child {
        Ok(c) => c,
        Err(e) if is_missing(&e) => return on_missing_sqlite(std::env::var_os("CI").is_some()),
        Err(e) => panic!("sqlite3 could not be started: {e}"),
    };
    // Take stdin and drop it after writing, so sqlite3 sees EOF and exits.
    child.stdin.take().expect("piped stdin").write_all(script.as_bytes()).expect("write script");
    let out = child.wait_with_output().expect("wait for sqlite3");
    let text = String::from_utf8_lossy(&out.stdout).into_owned();
    assert!(out.status.success(), "sqlite3 failed: {} {text}", String::from_utf8_lossy(&out.stderr));
    Some(text)
}

/// Binds ?1..?n with sqlite3's .parameter command. Pass values already quoted as SQL
/// literals ("1.0", "'text'"); these are test fixtures, never user input.
pub fn binds(values: &[&str]) -> String {
    values
        .iter()
        .enumerate()
        .map(|(i, v)| format!(".parameter set ?{} {v}\n", i + 1))
        .collect()
}

pub fn script(steps: &[String]) -> String {
    let mut s = String::from(SCHEMA);
    s.push('\n');
    s.push_str(&steps.concat());
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    const ROW: &str = "SELECT enabled, updated_at, typeof(updated_at) FROM settings;\n";
    const CHANGES: &str = "SELECT changes();\n";

    #[test]
    fn insert_if_absent_changes_one_row_then_zero() {
        let first = format!("{}{INSERT_SQL};\n{CHANGES}", binds(&["1.0", "100.0"]));
        let second = format!("{}{INSERT_SQL};\n{CHANGES}", binds(&["0.0", "200.0"]));
        let Some(out) = sqlite(&script(&[first, second, ROW.to_string()])) else {
            return;
        };
        // Whole doubles (how a JS runtime binds numbers) are stored as integers.
        assert_eq!(out, "1\n0\n1|100|integer\n");
    }

    #[test]
    fn a_stale_version_changes_nothing_and_the_current_one_changes_one_row() {
        let insert = format!("{}{INSERT_SQL};\n", binds(&["1.0", "100.0"]));
        let stale = format!("{}{UPDATE_SQL};\n{CHANGES}", binds(&["0.0", "300.0", "99.0"]));
        let current = format!("{}{UPDATE_SQL};\n{CHANGES}", binds(&["0.0", "300.0", "100.0"]));
        let Some(out) = sqlite(&script(&[insert, stale, ROW.to_string(), current, ROW.to_string()])) else {
            return;
        };
        assert_eq!(out, "0\n1|100|integer\n1\n0|300|integer\n");
    }

    #[test]
    fn a_check_constraint_failure_fails_the_script() {
        let bad = format!("{}{INSERT_SQL};\n", binds(&["2", "100"]));
        let result = std::panic::catch_unwind(|| sqlite(&script(&[bad])));
        // Skipped (Ok(None)) without sqlite3; otherwise -bail makes the run fail.
        assert!(!matches!(result, Ok(Some(_))));
    }

    #[test]
    #[should_panic(expected = "sqlite3 is required when CI is set")]
    fn a_missing_sqlite3_fails_the_run_on_ci() {
        on_missing_sqlite(true);
    }

    #[test]
    fn a_missing_sqlite3_is_skipped_off_ci() {
        assert_eq!(on_missing_sqlite(false), None);
    }

    #[test]
    fn only_not_found_means_sqlite3_is_missing() {
        use std::io::{Error, ErrorKind};
        assert!(is_missing(&Error::from(ErrorKind::NotFound)));
        assert!(!is_missing(&Error::from(ErrorKind::PermissionDenied)));
        assert!(!is_missing(&Error::from(ErrorKind::Other)));
    }
}
