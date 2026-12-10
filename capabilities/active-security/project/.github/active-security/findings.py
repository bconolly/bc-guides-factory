"""Merge active-scan results into active-findings.json and summary.md.

Usage: findings.py OUT_DIR [--confirmed FINDINGS_JSON]...

Scanner output is black-box, so every item is a candidate. The
triage-active-findings skill traces a candidate to source before it can enter
the security-audit findings.json as confirmed, needs_validation or rejected.

Exit codes: 0 no blocking finding, 1 a blocking finding (a fuzz crash, or a
confirmed high or critical record in a --confirmed file), 2 a tool failed or
the input is unreadable.
"""

import glob
import hashlib
import json
import os
import re
import sys

SEVERITIES = ["info", "low", "medium", "high", "critical"]
ZAP_RISK = {"0": "info", "1": "low", "2": "medium", "3": "high"}


def norm_severity(value):
    value = str(value or "").lower()
    if value == "informational":
        return "info"
    return value if value in SEVERITIES else "info"


def candidate_id(*parts):
    return hashlib.sha256("\x1f".join(parts).encode()).hexdigest()[:16]


def target_of(path, prefix, suffix):
    base = os.path.basename(path)
    return base[len(prefix):-len(suffix)]


def from_schemathesis(out):
    items = []
    for path in sorted(glob.glob(os.path.join(out, "schemathesis-*.json"))):
        target = target_of(path, "schemathesis-", ".json")
        with open(path, encoding="utf-8") as handle:
            report = json.load(handle)
        seed = report.get("seed")
        for failure in report.get("failures", []):
            for operation in failure.get("operations", []) or ["(unknown operation)"]:
                rule = failure.get("code") or failure.get("type") or "schemathesis"
                items.append({
                    "id": candidate_id("schemathesis", target, rule, operation),
                    "tool": "schemathesis",
                    "rule": rule,
                    "title": failure.get("title") or failure.get("type") or rule,
                    "severity": norm_severity(failure.get("severity")),
                    "target": target,
                    "location": operation,
                    "reproduce": f"Re-run Schemathesis with --seed {seed} and --include-path for this operation; see {os.path.basename(path)}",
                    "evidence": os.path.basename(path),
                })
    return items


def from_nuclei(out):
    items = []
    for path in sorted(glob.glob(os.path.join(out, "nuclei-*.jsonl"))):
        target = target_of(path, "nuclei-", ".jsonl")
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                line = line.strip()
                if not line:
                    continue
                hit = json.loads(line)
                info = hit.get("info") or {}
                rule = hit.get("template-id") or "nuclei"
                where = hit.get("matched-at") or hit.get("url") or hit.get("host") or ""
                items.append({
                    "id": candidate_id("nuclei", target, rule, where, str(hit.get("matcher-name", ""))),
                    "tool": "nuclei",
                    "rule": rule,
                    "title": info.get("name") or rule,
                    "severity": norm_severity(info.get("severity")),
                    "target": target,
                    "location": where,
                    "reproduce": hit.get("curl-command") or f"nuclei -u {where} -id {rule}",
                    "evidence": os.path.basename(path),
                })
    return items


def from_zap(out):
    items = []
    for path in sorted(glob.glob(os.path.join(out, "zap-*.json"))):
        target = target_of(path, "zap-", ".json")
        with open(path, encoding="utf-8") as handle:
            report = json.load(handle)
        for site in report.get("site", []):
            for alert in site.get("alerts", []):
                rule = str(alert.get("alertRef") or alert.get("pluginid") or "zap")
                instances = alert.get("instances") or [{}]
                for inst in instances:
                    where = f"{inst.get('method', '')} {inst.get('uri', site.get('@name', ''))}".strip()
                    items.append({
                        "id": candidate_id("zap", target, rule, where, str(inst.get("param", ""))),
                        "tool": "zap",
                        "rule": rule,
                        "title": alert.get("name") or alert.get("alert") or rule,
                        "severity": ZAP_RISK.get(str(alert.get("riskcode")), "info"),
                        "target": target,
                        "location": where,
                        "reproduce": f"Request {where}" + (f" with parameter {inst['param']}" if inst.get("param") else ""),
                        "evidence": os.path.basename(path),
                    })
    return items


def relative(path, root):
    if root and path.startswith(root.rstrip("/") + "/"):
        return path[len(root.rstrip("/")) + 1:]
    return path


def fuzz_crash(out, row, root):
    log_path = os.path.join(out, row["note"])
    try:
        with open(log_path, encoding="utf-8", errors="replace") as handle:
            log = handle.read()
    except OSError:
        return None, "missing log"
    artifact = re.search(r"Test unit written to (\S+)", log)
    panic = re.search(r"panicked at ([^\n]+?):(\d+):(\d+)", log)
    if not artifact and not panic and "ERROR: libFuzzer" not in log:
        return None, f"cargo fuzz exited {row['exit']} without a crash; see {row['note']}"
    location = f"{relative(panic.group(1), root)}:{panic.group(2)}" if panic else "(no panic location in the log)"
    reproduce = f"cargo +nightly fuzz run {row['target']} {relative(artifact.group(1), root)}" if artifact else f"see {row['note']}"
    return {
        "id": candidate_id("fuzz", row["target"], location),
        "tool": "cargo-fuzz",
        "rule": "fuzz-crash",
        "title": f"Fuzz target {row['target']} crashed",
        "severity": "high",
        "target": row["target"],
        "location": location,
        "reproduce": reproduce,
        "evidence": row["note"],
        "blocking": True,
    }, None


def read_rows(out):
    rows = []
    with open(os.path.join(out, "run.tsv"), encoding="utf-8") as handle:
        for line in handle:
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 6:
                raise ValueError(f"malformed run.tsv line: {line!r}")
            tool, target, status, code, isolation, note = parts
            rows.append({"tool": tool, "target": target, "status": status, "exit": code, "isolation": isolation, "note": note})
    return rows


def confirmed_blockers(paths):
    blockers = []
    for path in paths:
        with open(path, encoding="utf-8") as handle:
            records = json.load(handle)
        for record in records:
            severity = (record.get("severity") or {}).get("overall_severity")
            if record.get("verdict") == "confirmed" and severity in ("high", "critical"):
                blockers.append({"fingerprint": record.get("fingerprint"), "title": record.get("title"), "severity": severity, "file": path})
    return blockers


def summary(meta, rows, candidates, errors, confirmed):
    lines = ["## Active security scan", ""]
    lines.append(f"Sandbox: `{meta.get('sandbox')}`. Scope authorised by {meta.get('authorised_by') or 'n/a'}, expires {meta.get('expires_on') or 'n/a'}.")
    lines.append("")
    lines.append("| Tool | Target | Status | Isolation | Note |")
    lines.append("|---|---|---|---|---|")
    for r in rows:
        lines.append(f"| {r['tool']} | {r['target']} | {r['status']} (exit {r['exit']}) | {r['isolation']} | {r['note']} |")
    lines.append("")
    counts = {s: sum(1 for c in candidates if c["severity"] == s) for s in reversed(SEVERITIES)}
    lines.append("Candidates: " + ", ".join(f"{s} {n}" for s, n in counts.items()) + ".")
    blocking = [c for c in candidates if c["blocking"]]
    if blocking or confirmed:
        lines.append("")
        lines.append("**Blocking:**")
        for c in blocking:
            lines.append(f"- {c['title']} at `{c['location']}`. Reproduce: `{c['reproduce']}`")
        for b in confirmed:
            lines.append(f"- Confirmed {b['severity']}: {b['title']} ({b['fingerprint']}) in {b['file']}")
    if errors:
        lines.append("")
        lines.append("**Tool errors:**")
        lines.extend(f"- {e}" for e in errors)
    lines.append("")
    lines.append("Non-blocking candidates are signals. Run the triage-active-findings skill to trace them to source.")
    return "\n".join(lines) + "\n"


def main(argv):
    args = argv[1:]
    if not args:
        sys.stderr.write("usage: findings.py OUT_DIR [--confirmed FINDINGS_JSON]...\n")
        return 2
    out = args.pop(0)
    confirmed_paths = []
    while args:
        flag = args.pop(0)
        if flag != "--confirmed" or not args:
            sys.stderr.write("usage: findings.py OUT_DIR [--confirmed FINDINGS_JSON]...\n")
            return 2
        confirmed_paths.append(args.pop(0))
    try:
        with open(os.path.join(out, "meta.json"), encoding="utf-8") as handle:
            meta = json.load(handle)
        rows = read_rows(out)
        candidates = from_schemathesis(out) + from_nuclei(out) + from_zap(out)
        errors = [f"{r['tool']} {r['target']}: exit {r['exit']}, {r['note']}" for r in rows if r["status"] == "error"]
        for row in rows:
            if row["tool"] == "fuzz" and row["status"] == "done" and row["exit"] != "0":
                crash, problem = fuzz_crash(out, row, meta.get("root"))
                if crash:
                    candidates.append(crash)
                else:
                    errors.append(f"fuzz {row['target']}: {problem}")
        confirmed = confirmed_blockers(confirmed_paths)
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        sys.stderr.write(f"findings: cannot read results in {out}: {exc}\n")
        return 2
    for c in candidates:
        c.setdefault("blocking", False)
        c["status"] = "candidate"
    seen = set()
    unique = []
    for c in sorted(candidates, key=lambda c: (-SEVERITIES.index(c["severity"]), c["tool"], c["id"])):
        if c["id"] not in seen:
            seen.add(c["id"])
            unique.append(c)
    report = {
        "schema": 1,
        "meta": meta,
        "runs": rows,
        "candidates": unique,
        "confirmed_blockers": confirmed,
        "errors": errors,
    }
    with open(os.path.join(out, "active-findings.json"), "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
        handle.write("\n")
    text = summary(meta, rows, unique, errors, confirmed)
    with open(os.path.join(out, "summary.md"), "w", encoding="utf-8") as handle:
        handle.write(text)
    step = os.environ.get("GITHUB_STEP_SUMMARY")
    if step:
        with open(step, "a", encoding="utf-8") as handle:
            handle.write(text)
    sys.stdout.write(text)
    if any(c["blocking"] for c in unique) or confirmed:
        return 1
    if errors:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
