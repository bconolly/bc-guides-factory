# Common mistakes

A supporting file for the `tdd` skill, not a skill. Three mistakes that are easy to repeat.

## Limits on size, count and time
When: anything comes from outside: a body, file, line, list, archive, stream or wait.
Do: cap its size, count and time. While reading, not after. One name per limit. Test at the limit and one over.
`take` caps size only. A per-read timeout restarts on each byte, so also set a deadline for the whole read.
```rust
use std::io::{self, Read};
fn read_capped(source: impl Read, max: u64) -> io::Result<Vec<u8>> {
    let mut data = Vec::new();
    source.take(max.saturating_add(1)).read_to_end(&mut data)?;
    if data.len() as u64 > max {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "over the limit"));
    }
    Ok(data)
}
```

## Invisible and look-alike characters
When: outside text is shown, compared or used as a name.
Do: for ids and names, allow a set (an allowlist), refuse the rest, and refuse a leading `-`, which a command reads as an option. For free text, refuse or escape control, bidirectional, zero-width and other format characters.
`char::is_control` covers only general category Cc, so not bidirectional or zero-width characters. The list below is not every format character. Look-alike letters are ordinary letters, so a denylist cannot catch look-alikes. `hidden` also flags characters ordinary text uses; allow those the text needs: newline, tab, U+200C, U+200D, U+FE00 to U+FE0F (emoji, some scripts).
```rust
fn valid_name(name: &str, max: usize) -> bool {
    let allowed = |b: u8| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-';
    !name.starts_with('-') && (1..=max).contains(&name.len()) && name.bytes().all(allowed)
}
fn hidden(c: char) -> bool {
    c.is_control() || matches!(c, '\u{ad}' | '\u{61c}' | '\u{180e}' | '\u{200b}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2060}'..='\u{2064}' | '\u{2066}'..='\u{2069}' | '\u{fe00}'..='\u{fe0f}' | '\u{feff}' | '\u{e0000}'..='\u{e007f}' | '\u{e0100}'..='\u{e01ef}')
}
```

## Files: open once, then check the handle
When: you read a file whose path or folder someone else can change.
Do: do not check the path and then open it. Open once, refuse a link in the open itself, check type and size on the open handle, and read from it with `read_capped` above.
Unix only. `O_NOFOLLOW` covers only the last path component, so links in parent folders are still followed: open each folder in turn without following links (`openat`), or on Linux use `openat2` with `RESOLVE_NO_SYMLINKS`. Without `O_NONBLOCK`, opening a FIFO can block. The flags come from the `libc` crate, so the rule to check a new dependency applies.
```rust
use std::os::unix::fs::OpenOptionsExt;
fn read_file(path: &std::path::Path, max: u64) -> io::Result<Vec<u8>> {
    let flags = libc::O_NOFOLLOW | libc::O_NONBLOCK;
    let file = std::fs::OpenOptions::new().read(true).custom_flags(flags).open(path)?;
    let meta = file.metadata()?;
    if !meta.is_file() || meta.len() > max {
        return Err(io::Error::new(io::ErrorKind::InvalidInput, "not a small regular file"));
    }
    read_capped(file, max) // the file can grow after the size check
}
```
