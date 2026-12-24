"""Record entry ids whose tests just passed, with today's date, in library/verified.json."""
import datetime
import json
import sys
from pathlib import Path

LIBRARY = Path(__file__).resolve().parent.parent / "library"
STAMPS = LIBRARY / "verified.json"


def load() -> dict[str, str]:
    return json.loads(STAMPS.read_text()) if STAMPS.exists() else {}


def save(stamps: dict[str, str]) -> None:
    STAMPS.write_text(json.dumps(dict(sorted(stamps.items())), indent=2) + "\n")


if __name__ == "__main__":
    today = datetime.date.today().isoformat()
    save(load() | {entry_id: today for entry_id in sys.argv[1:]})
