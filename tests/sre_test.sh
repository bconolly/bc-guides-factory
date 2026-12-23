#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
pass=0; fail=0
. "$ROOT/tests/_lib.sh" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export HOME="$W/home"; mkdir -p "$HOME"
CAPDIR="$ROOT/capabilities/sre"
LIB="$CAPDIR/project/.github/sre"

prop() { PYTHONPATH="$LIB:$W" python3 -B -c "from props import *; $1()"; }
cat > "$W/props.py" <<'PY'
import json, random, sys
import report

SEVERITIES = ("high", "medium", "low")


def word(r):
    return "".join(r.choice("abcXYZ019 .|-_/é") for _ in range(r.randint(1, 12)))


def evidence(r):
    return [{"path": word(r), "line": r.randint(1, 999)} for _ in range(r.randint(0, 3))]


def findings(r):
    made = {}
    for _ in range(r.randint(0, 8)):
        f = report.finding(r.choice(["miss", "repeated-miss", "x"]), word(r), r.choice(SEVERITIES), evidence(r), word(r))
        made[f["id"]] = f
    return list(made.values())


def made(r, found=None):
    return {"schema": 1, "run": "20261224T140500%06dZ" % r.randrange(10**6), "head": r.choice(["unknown", "a" * 40]),
            "compared_with": None, "findings": findings(r) if found is None else found, "gone": [],
            "unread": [{"source": word(r), "why": word(r)} for _ in range(r.randint(0, 2))],
            "not_measured": [{"source": word(r), "why": word(r), "how": word(r)} for _ in range(r.randint(0, 2))]}


def loads_back_equal():
    for seed in range(300):
        r = random.Random(seed)
        one = report.compare(made(r) if r.random() < 0.5 else None, made(r))
        assert report.load_report(json.dumps(one)) == one, seed
        assert report.render(one).startswith("# SRE report 24/12/2026 14:05 UTC, "), seed


def ids_ignore_order():
    for seed in range(300):
        r = random.Random(seed)
        old, new = made(r), made(r)
        shuffled = dict(new, findings=r.sample(new["findings"], len(new["findings"])))
        assert report.render(report.compare(old, new)) == report.render(report.compare(old, shuffled)), seed
        again = [report.finding(f["rule"], f["subject"], f["severity"], f["evidence"], f["detail"]) for f in shuffled["findings"]]
        assert {f["id"] for f in again} == {f["id"] for f in new["findings"]}, seed


def self_compare():
    for seed in range(300):
        r = random.Random(seed)
        one = made(r)
        two = report.compare(one, one)
        assert two["gone"] == [] and all(f["status"] == "still open" for f in two["findings"]), seed
        assert two["compared_with"] == one["run"], seed


def junk(r, depth=0):
    pick = r.randrange(9 if depth < 3 else 6)
    if pick == 0:
        return None
    if pick == 1:
        return r.choice([True, False])
    if pick == 2:
        return r.choice([0, 1, -1, 10**30, 1.5, float("nan")])
    if pick in (3, 4, 5):
        return r.choice(["", "x", "\ud800", "a\nb", "medium", "new", "unknown", "20261224T140500000000Z", word(r)])
    if pick == 6:
        return [junk(r, depth + 1) for _ in range(r.randint(0, 3))]
    keys = ["schema", "run", "head", "compared_with", "findings", "gone", "unread", "not_measured", "id", "rule",
            "subject", "severity", "evidence", "detail", "status", "path", "line", "source", "why", "how"]
    return {r.choice(keys): junk(r, depth + 1) for _ in range(r.randint(0, 4))}


def nodes(value):
    if isinstance(value, (dict, list)):
        for key in (value if isinstance(value, dict) else range(len(value))):
            yield value, key
            yield from nodes(value[key])


def any_json():
    outcomes = set()
    for seed in range(3000):
        r = random.Random(seed)
        if seed % 3 == 0:
            text = json.dumps(junk(r))
        else:
            one = report.compare(None, made(r))
            holder, key = r.choice(list(nodes(one)))
            holder[key] = junk(r)
            text = json.dumps(one)
            if seed % 3 == 2:
                text = text[:r.randrange(len(text))]
        try:
            loaded = report.load_report(text)
        except ValueError:
            outcomes.add("refused")
        else:
            outcomes.add("loaded")
            report.render(report.compare(loaded, loaded))
    assert outcomes == {"loaded", "refused"}
    for text in ("[" * 100000, '{"schema": ' + "9" * 5000 + "}"):
        try:
            report.load_report(text)
        except ValueError:
            continue
        raise AssertionError("loaded")


def compare_statuses():
    a = report.finding("miss", "a", "medium", [], "A")
    b = report.finding("miss", "b", "low", [], "B")
    c = report.finding("miss", "c", "high", [{"path": "docs/x|y.md", "line": 3}], "C")
    r = random.Random(1)
    two = report.compare(made(r, [a, b]), made(r, [b, c]))
    assert {f["id"]: f["status"] for f in two["findings"]} == {b["id"]: "still open", c["id"]: "new"}
    assert two["gone"] == [{"id": a["id"], "severity": "medium"}]
    text = report.render(two)
    assert "New 1, still open 1, gone 1." in text and "docs/x\\|y.md:3" in text
    assert "| %s | medium | gone |" % a["id"] in text and text.index(c["id"]) < text.index(b["id"])
    assert a["id"].startswith("SRE-miss-") and len(a["id"]) == len("SRE-miss-") + 8
PY
check "property: a report loads back equal" prop loads_back_equal
check "property: finding ids do not depend on order" prop ids_ignore_order
check "property: any JSON given as the last report loads or is refused" prop any_json
check "property: a report compared with itself has nothing new or gone" prop self_compare
check "compare marks new, still open and gone" prop compare_statuses

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
