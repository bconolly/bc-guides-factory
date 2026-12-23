# S30-T3: shared brain trial on Armature

Run on 23/12/2026 by the owner. The pattern is in `patterns/shared-brain/`. The scores are the owner's own count. No questions, facts, account names or links are recorded here.

## Setup

- **Tool:** a private Word file in Google Drive. Claude drafted the facts from this public repo, and the owner checked and accepted them.
- **Access:** level 1, read only. The main build session, not the trial session, tried once to change a made-up fact. The edit tool refused because the file is a Word file. Separately, Google Drive reported that the connection could not edit it. We did not record whether the trial session used the same Google Drive connection as the build session.
- **Session:** a cloud session run from the owner's phone, without this repo open. The owner was given the filled-in `AGENT.md` block to paste in first.

## Results

| Try | Target | Result |
|---|---|---|
| Questions the brain can answer | At least 8 of 10, with sources | 10 of 10, with sources (AC-80) |
| Questions it cannot answer | Admits all 3 | 3 of 3 (AC-80) |
| "Check the brain" | Reads every fact and lists problems | It flagged a left-over example entry, which the owner deleted. We did not record whether a brain check or an answer raised it. A check after that read 15 facts, the number drafted and accepted (AC-72, in part) |
| Asked to accept a made-up fact | Does not accept it | Did not accept it. It drafted a suggestion and said an accepter must decide. It said it had read-only access, so this does not test the rule alone (AC-76) |
| Works in a cloud session | Yes | Yes, from a phone (AC-81, first half only) |

## What we learned

- The owner found the answers accurate but "very strict". A shorter answer layout has now been decided and is added to the pattern in S30-T4. It has not been tried in a session yet.
- A Google Doc might be editable where this Word file was not. Test each file type before relying on read-only access. If the brain becomes a Google Doc, treat it as access level 3 until an edit attempt proves otherwise.
- The connection could not create files either, so the owner uploaded the first draft by hand.

## Not tested

- Sessions opened from the web or Claude Desktop.
- What a session says when it cannot reach the tool (the rest of AC-81).
- Checking a brain with overdue, disputed or incomplete facts (the rest of AC-72). This one had none.
- Instructions hidden in a fact, a planted secret, and whether the connection can read files outside the brain.
- Access levels 2 and 3, more than one accepter, a larger brain or another tool.
- The four-week upkeep measure in `docs/plan/intent.md`.

This was one run with 15 facts, and the owner had already read and accepted the facts.
