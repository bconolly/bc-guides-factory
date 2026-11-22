"""Record entry ids whose tests just passed, with today's date, in library/verified.json."""
import datetime
import json
import sys
from pathlib import Path

path = Path(__file__).resolve().parent.parent / "library" / "verified.json"
data = json.loads(path.read_text()) if path.exists() else {}
today = datetime.date.today().isoformat()
for entry_id in sys.argv[1:]:
    data[entry_id] = today
path.write_text(json.dumps(dict(sorted(data.items())), indent=2) + "\n")
