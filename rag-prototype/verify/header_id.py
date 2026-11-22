"""Print the `id:` from a library file's // --- header."""
import re
import sys
from pathlib import Path

m = re.search(r"^// id:\s*(\S+)", Path(sys.argv[1]).read_text(), re.M)
print(m.group(1) if m else "")
