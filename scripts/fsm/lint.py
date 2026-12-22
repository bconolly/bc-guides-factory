"""Lint a state machine table (JSON). Usage: python3 -I lint.py <table.json>

Why this exists: the table is the single source of truth for the engine, the diagram and the
guard test, so a bad table must be refused before anything reads it. The input is only parsed
as data, never evaluated, and every problem is printed so one run shows them all.

Schema (strict: unknown keys, wrong types and duplicate JSON keys are all problems):
  machine   name, lower-case letters, digits and hyphens
  initial   a state name
  states    list of unique state names
  terminal  list of states that may have no outgoing event (and must have none)
  roles     list of unique role names
  events    list of objects with exactly these keys:
    from, to    state names
    event       name, unique per `from` state (two transitions for one state and event are ambiguous)
    roles       non-empty list of role names that may fire it; "owner" must always be present,
                because the owner may fire every transition
    owner_only  boolean; true exactly when roles is ["owner"], so a guard test can compare
                the owner-only set with a baseline commit
    guards      list of plain guard names; the engine implements them, the table never runs code

Checks beyond the schema: every state is reachable from `initial`, every non-terminal state
has an outgoing event, and no terminal state has one.
Exit codes: 0 clean, 1 problems found, 2 usage error.
"""
import json
import re
import sys

NAME = re.compile(r"[a-z][a-z0-9-]{0,39}")
IDENT = re.compile(r"[a-z][a-z0-9_]{0,59}")
MAX_BYTES = 1_000_000
TOP_KEYS = {"machine", "initial", "states", "terminal", "roles", "events"}
EVENT_KEYS = {"from", "event", "to", "roles", "owner_only", "guards"}


def _show(value):
    """Name a value in a problem message. Only a short string is quoted: repr of a deeply nested or huge
    value can itself raise or flood the output, and lint must return problems for any JSON value."""
    if isinstance(value, str) and len(value) <= 40:
        return repr(value)
    return "a %s" % type(value).__name__


def _show_keys(keys):
    """Key names come from the file, so each goes through _show to keep a message short."""
    return [_show(k) for k in sorted(keys)]


def _pairs(pairs):
    seen = {}
    for key, value in pairs:
        if key in seen:
            raise ValueError("duplicate JSON key %s" % _show(key))
        seen[key] = value
    return seen


def read_table(path):
    """Load a table as data: size cap, UTF-8, duplicate keys refused. Raises ValueError on any failure."""
    try:
        with open(path, "rb") as fh:
            raw = fh.read(MAX_BYTES + 1)
        if len(raw) > MAX_BYTES:
            raise ValueError("file larger than %d bytes" % MAX_BYTES)
        return json.loads(raw.decode("utf-8"), object_pairs_hook=_pairs)
    except (OSError, RecursionError) as exc:
        raise ValueError(str(exc))


def _name_list(value, label, pattern, problems):
    if not isinstance(value, list) or not all(isinstance(v, str) and pattern.fullmatch(v) for v in value):
        problems.append("%s must be a list of valid names" % label)
        return []
    if len(set(value)) != len(value):
        problems.append("%s has a repeated name" % label)
    return value


def _check_event(i, ev, states, roles, problems):
    where = "events[%d]" % i
    if not isinstance(ev, dict):
        problems.append("%s must be an object" % where)
        return False
    keys = set(ev)
    if keys != EVENT_KEYS:
        problems.append("%s: missing keys %s, unexpected keys %s"
                        % (where, _show_keys(EVENT_KEYS - keys), _show_keys(keys - EVENT_KEYS)))
        return False
    ok = True
    for key in ("from", "to"):
        if ev[key] not in states:
            problems.append("%s: unknown state %s in %s" % (where, _show(ev[key]), key))
            ok = False
    if not (isinstance(ev["event"], str) and IDENT.fullmatch(ev["event"])):
        problems.append("%s: event must be a valid name" % where)
        ok = False
    ev_roles = ev["roles"]
    if not isinstance(ev_roles, list) or not ev_roles or not all(isinstance(r, str) for r in ev_roles):
        problems.append("%s: roles must be a non-empty list" % where)
        return False
    for role in ev_roles:
        if role not in roles:
            problems.append("%s: unknown role %s" % (where, _show(role)))
            ok = False
    if "owner" not in ev_roles:
        problems.append("%s: roles must include owner" % where)
    if not isinstance(ev["owner_only"], bool):
        problems.append("%s: owner_only must be true or false" % where)
    elif ev["owner_only"] != (ev_roles == ["owner"]):
        problems.append("%s: owner_only must be true exactly when roles is [\"owner\"]" % where)
    guards = ev["guards"]
    if not isinstance(guards, list) or not all(isinstance(g, str) and IDENT.fullmatch(g) for g in guards):
        problems.append("%s: guards must be a list of plain names" % where)
    return ok


def _reachable(initial, edges):
    seen, todo = {initial}, [initial]
    while todo:
        for nxt in edges.get(todo.pop(), ()):
            if nxt not in seen:
                seen.add(nxt)
                todo.append(nxt)
    return seen


def lint(doc):
    """Return the list of problems for a parsed table."""
    problems = []
    if not isinstance(doc, dict):
        return ["table must be a JSON object"]
    keys = set(doc)
    if keys != TOP_KEYS:
        return ["top level: missing keys %s, unexpected keys %s"
                % (_show_keys(TOP_KEYS - keys), _show_keys(keys - TOP_KEYS))]
    if not (isinstance(doc["machine"], str) and NAME.fullmatch(doc["machine"])):
        problems.append("machine must be a valid name")
    states = _name_list(doc["states"], "states", NAME, problems)
    roles = _name_list(doc["roles"], "roles", NAME, problems)
    terminal = _name_list(doc["terminal"], "terminal", NAME, problems)
    for t in terminal:
        if t not in states:
            problems.append("unknown state %s in terminal" % _show(t))
    if not (isinstance(doc["initial"], str) and doc["initial"] in states):
        problems.append("initial must be a state name in states, not %s" % _show(doc["initial"]))
    if not isinstance(doc["events"], list):
        return problems + ["events must be a list"]
    edges, seen_keys, sources = {}, set(), set()
    for i, ev in enumerate(doc["events"]):
        if not _check_event(i, ev, states, roles, problems):
            continue
        key = (ev["from"], ev["event"])
        if key in seen_keys:
            problems.append("ambiguous: two transitions for state %r and event %r" % key)
        seen_keys.add(key)
        sources.add(ev["from"])
        edges.setdefault(ev["from"], set()).add(ev["to"])
    if problems:
        return problems
    for s in sorted(set(states) - _reachable(doc["initial"], edges)):
        problems.append("unreachable state %r" % s)
    for s in states:
        if s not in terminal and s not in sources:
            problems.append("dead end: %r is not terminal and has no outgoing event" % s)
        if s in terminal and s in sources:
            problems.append("terminal state %r has an outgoing event" % s)
    return problems


def main(argv):
    if len(argv) != 2:
        print("usage: lint.py <table.json>", file=sys.stderr)
        return 2
    try:
        doc = read_table(argv[1])
    except ValueError as exc:
        print("error: cannot read table: %s" % exc)
        return 1
    problems = lint(doc)
    for p in problems:
        print("error: %s" % p)
    if problems:
        return 1
    print("ok: %d states, %d events, no unreachable state, no dead end, no ambiguity"
          % (len(doc["states"]), len(doc["events"])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
