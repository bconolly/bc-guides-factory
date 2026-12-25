"""Print the `id:` from a library file's // --- header."""
import re
import sys
from pathlib import Path


def header_id(path: str | Path) -> str:
    m = re.search(r"^// id:\s*(\S+)", Path(path).read_text(), re.M)
    return m.group(1) if m else ""


if __name__ == "__main__":
    print(header_id(sys.argv[1]))
