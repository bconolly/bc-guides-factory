// ---
// id: rust-table-driven-tests
// kind: test_pattern
// framework: [std]
// title: "Table-driven unit tests in a #[cfg(test)] module, with Result-returning tests"
// when_to_use: Writing unit tests for a pure function with many input cases (parsers, formatters, validators). One table of (input, expected) cases looped with a labelled assert, separate tables for error cases, and tests that return Result so ? works.
// deps: {}
// ---
use std::time::Duration;

/// Parses "90s", "5m", "1h30m", "2h". Units: h, m, s.
pub fn parse_duration(s: &str) -> Result<Duration, String> {
    if s.is_empty() {
        return Err("empty duration".into());
    }
    let (mut total, mut num) = (0u64, String::new());
    for c in s.chars() {
        if c.is_ascii_digit() {
            num.push(c);
            continue;
        }
        let n: u64 = num.parse().map_err(|_| format!("missing number before '{c}'"))?;
        total += n * match c {
            'h' => 3600,
            'm' => 60,
            's' => 1,
            _ => return Err(format!("unknown unit '{c}'")),
        };
        num.clear();
    }
    if !num.is_empty() {
        return Err(format!("missing unit after {num}"));
    }
    Ok(Duration::from_secs(total))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn valid_inputs() {
        let cases = [("90s", 90), ("5m", 300), ("1h30m", 5400), ("2h", 7200), ("1h1m1s", 3661)];
        for (input, secs) in cases {
            assert_eq!(parse_duration(input), Ok(Duration::from_secs(secs)), "input: {input:?}");
        }
    }

    #[test]
    fn invalid_inputs() {
        let cases = [("", "empty"), ("10", "missing unit"), ("h", "missing number"), ("3d", "unknown unit")];
        for (input, msg) in cases {
            let err = parse_duration(input).unwrap_err();
            assert!(err.contains(msg), "input {input:?}: got {err:?}, want it to contain {msg:?}");
        }
    }

    #[test]
    fn result_returning_test() -> Result<(), String> {
        let d = parse_duration("1m")?;
        assert_eq!(d.as_secs(), 60);
        Ok(())
    }
}
