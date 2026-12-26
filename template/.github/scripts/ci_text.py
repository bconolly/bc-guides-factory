"""Makes any text safe to print as one line of a CI log.

A package or file name comes from the pull request, and GitHub runs `::command` and `##[command]`
lines that a step prints. The rules are those of `shown` in check-hidden-unicode.sh. UNSEEN holds
the default ignorable and bidi code points (Python has no such property), U+2028 and U+2029.
"""

import re
import sys
import unicodedata

UNSEEN = (
    (0x00AD, 0x00AD), (0x034F, 0x034F), (0x061C, 0x061C), (0x115F, 0x1160), (0x17B4, 0x17B5),
    (0x180B, 0x180F), (0x200B, 0x200F), (0x2028, 0x202E), (0x2060, 0x206F), (0x3164, 0x3164),
    (0xFE00, 0xFE0F), (0xFEFF, 0xFEFF), (0xFFA0, 0xFFA0), (0xFFF0, 0xFFF8), (0x1BCA0, 0x1BCA3),
    (0x1D173, 0x1D17A), (0xE0000, 0xE0FFF),
)


def _visible(char):
    code = ord(char)
    if 0xDC80 <= code <= 0xDCFF:
        hidden = code <= 0xDC9F
        raw = bytes([code - 0xDC00])
    else:
        hidden = unicodedata.category(char) in ("Cc", "Cs") or any(low <= code <= high for low, high in UNSEEN)
        raw = char.encode("utf-8", "surrogatepass")
    return "".join(f"\\x{byte:02X}" for byte in raw) if hidden else char


def shown(text):
    """One line of `text` with nothing hidden in it and no workflow command."""
    line = "".join(map(_visible, text))
    line = re.sub(r":(?=:|\Z)", r"\\x3A", line)
    return line.replace("##[", "#\\x23[")


def say(text, stream=None):
    """Print `text` through `shown`, whatever the locale. Stray bytes from a file name stay as they are."""
    stream = stream or sys.stdout
    stream.buffer.write(shown(text).encode("utf-8", "surrogateescape") + b"\n")
    stream.flush()
