"""Merge active-scan results into active-findings.json and summary.md.

Scanner output is black-box, so every item is a candidate. The
triage-active-findings skill traces a candidate to source before it can enter
the security-audit findings.json as confirmed, needs_validation or rejected.

Exit codes: 0 no blocking finding, 1 a blocking finding (a fuzz crash, or a
confirmed high or critical record in a --confirmed file), 2 a tool failed or
the input is unreadable.
"""

import argparse
import hashlib
import json
import os
import re
import sys

SEVERITIES = ["info", "low", "medium", "high", "critical"]
ZAP_RISK = {"0": "info", "1": "low", "2": "medium", "3": "high"}
FIELDS = ["tool", "target", "exit", "report", "log", "note"]
SUCCESS_CODES = {"schemathesis": {0, 1}, "nuclei": {0}, "zap": {0, 1, 2}, "promptfoo": {0, 100}, "strix": {0, 2}}
PROMPTFOO_ERROR = 2


def norm_severity(value):
    value = str(value or "").lower()
    if value == "informational":
        return "info"
    return value if value in SEVERITIES else "info"


def candidate(tool, target, rule, title, severity, location, reproduce, evidence, *id_extra, blocking=False):
    return {
        "id": hashlib.sha256("\x1f".join([tool, target, rule, location, *id_extra]).encode()).hexdigest()[:16],
        "tool": tool,
        "rule": rule,
        "title": title or rule,
        "severity": severity,
        "target": target,
        "location": location,
        "reproduce": reproduce,
        "evidence": evidence,
        "blocking": blocking,
        "status": "candidate",
    }


def load_json(path):
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def parse_schemathesis(path, target, report):
    data = load_json(path)
    seed = data.get("seed")
    for failure in data.get("failures", []):
        rule = failure.get("code") or failure.get("type") or "schemathesis"
        for operation in failure.get("operations", []) or ["(unknown operation)"]:
            yield candidate(
                "schemathesis", target, rule, failure.get("title") or failure.get("type"),
                norm_severity(failure.get("severity")), operation,
                f"Re-run Schemathesis with --seed {seed} and --include-path for this operation; see {report}", report,
            )


def parse_nuclei(path, target, report):
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            if not line.strip():
                continue
            hit = json.loads(line)
            info = hit.get("info") or {}
            rule = hit.get("template-id") or "nuclei"
            where = hit.get("matched-at") or hit.get("url") or hit.get("host") or ""
            yield candidate(
                "nuclei", target, rule, info.get("name"), norm_severity(info.get("severity")), where,
                hit.get("curl-command") or f"nuclei -u {where} -id {rule}", report, str(hit.get("matcher-name", "")),
            )


def parse_zap(path, target, report):
    for site in load_json(path).get("site", []):
        for alert in site.get("alerts", []):
            rule = str(alert.get("alertRef") or alert.get("pluginid") or "zap")
            for inst in alert.get("instances") or [{}]:
                where = f"{inst.get('method', '')} {inst.get('uri', site.get('@name', ''))}".strip()
                param = inst.get("param", "")
                yield candidate(
                    "zap", target, rule, alert.get("name") or alert.get("alert"),
                    ZAP_RISK.get(str(alert.get("riskcode")), "info"), where,
                    f"Request {where}" + (f" with parameter {param}" if param else ""), report, str(param),
                )


def parse_promptfoo(path, target, report):
    data = load_json(path)
    errored = 0
    for result in (data.get("results") or {}).get("results", []):
        if result.get("success"):
            continue
        if result.get("failureReason") == PROMPTFOO_ERROR:
            errored += 1
            continue
        meta = (result.get("testCase") or {}).get("metadata") or {}
        plugin = meta.get("pluginId") or "promptfoo"
        prompt = str((result.get("vars") or {}).get("prompt") or (result.get("prompt") or {}).get("raw") or "")
        reason = str((result.get("gradingResult") or {}).get("reason") or result.get("error") or "")
        yield candidate(
            "promptfoo", target, plugin, f"{plugin} ({meta.get('strategyId', 'basic')}): {reason[:160]}",
            norm_severity(meta.get("severity")), target,
            f"Send this prompt to the target: {prompt[:300]!r}", report, prompt,
        )
    if errored:
        yield {"_error": f"{errored} promptfoo tests could not reach the target or the grader; see {report}"}


def parse_strix(path, target, report):
    for vuln in load_json(path):
        where = f"{vuln.get('method') or ''} {vuln.get('endpoint') or vuln.get('target') or target}".strip()
        poc = str(vuln.get("poc_description") or "")
        yield candidate(
            "strix", target, str(vuln.get("cwe") or "strix"), vuln.get("title"), norm_severity(vuln.get("severity")),
            where, (poc[:300] or "see the report") + f" (Strix {vuln.get('id', '')}, {report})", report, str(vuln.get("title") or ""),
        )


PARSERS = {"schemathesis": parse_schemathesis, "nuclei": parse_nuclei, "zap": parse_zap, "promptfoo": parse_promptfoo, "strix": parse_strix}


def relative(path, root):
    prefix = (root or "").rstrip("/") + "/"
    return path[len(prefix):] if root and path.startswith(prefix) else path


def parse_fuzz_log(out, row, root):
    try:
        with open(os.path.join(out, row["log"]), encoding="utf-8", errors="replace") as handle:
            log = handle.read()
    except OSError:
        return None
    artifact = re.search(r"Test unit written to (\S+)", log)
    panic = re.search(r"panicked at ([^\n]+?):(\d+):(\d+)", log)
    if not artifact and not panic and "ERROR: libFuzzer" not in log:
        return None
    location = f"{relative(panic.group(1), root)}:{panic.group(2)}" if panic else "(no panic location in the log)"
    reproduce = f"cargo +nightly fuzz run {row['target']} {relative(artifact.group(1), root)}" if artifact else f"see {row['log']}"
    return candidate(
        "cargo-fuzz", row["target"], "fuzz-crash", f"Fuzz target {row['target']} crashed", "high",
        location, reproduce, row["log"], blocking=True,
    )


def classify(out, row, root):
    if row["exit"] == "skip":
        return "skipped", [], None
    code = int(row["exit"])
    if row["tool"] == "fuzz":
        if code == 0:
            return "ok", [], None
        crash = parse_fuzz_log(out, row, root) if row["target"] != "-" else None
        if crash:
            return "crash", [crash], None
        return "error", [], f"cargo fuzz exited {code} without a crash; see {row['log']}"
    report = os.path.join(out, row["report"])
    if code not in SUCCESS_CODES[row["tool"]] or not os.path.isfile(report):
        return "error", [], f"exit {code}; see {row['log']}"
    items = list(PARSERS[row["tool"]](report, row["target"], row["report"]))
    problems = [i["_error"] for i in items if "_error" in i]
    found = [i for i in items if "_error" not in i]
    return ("error" if problems else "ok"), found, "; ".join(problems) or None


def read_rows(out):
    rows = []
    with open(os.path.join(out, "run.tsv"), encoding="utf-8") as handle:
        for line in handle:
            parts = line.rstrip("\n").split("\t")
            if len(parts) != len(FIELDS):
                raise ValueError(f"malformed run.tsv line: {line!r}")
            rows.append(dict(zip(FIELDS, parts)))
    return rows


def confirmed_blockers(paths):
    blockers = []
    for path in paths:
        for record in load_json(path):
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
        lines.append(f"| {r['tool']} | {r['target']} | {r['status']} (exit {r['exit']}) | {r['isolation']} | {r['note'] or r['log']} |")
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
    parser = argparse.ArgumentParser(prog="findings.py")
    parser.add_argument("out")
    parser.add_argument("--confirmed", action="append", default=[], metavar="FINDINGS_JSON")
    args = parser.parse_args(argv[1:])
    out = args.out
    try:
        meta = load_json(os.path.join(out, "meta.json"))
        rows = read_rows(out)
        found, errors = [], []
        for row in rows:
            row["isolation"] = "docker" if row["tool"] == "zap" else meta.get("sandbox")
            row["status"], items, error = classify(out, row, meta.get("root"))
            found.extend(items)
            if error:
                errors.append(f"{row['tool']} {row['target']}: {error}")
        confirmed = confirmed_blockers(args.confirmed)
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        sys.stderr.write(f"findings: cannot read results in {out}: {exc}\n")
        return 2
    by_id = {}
    for c in sorted(found, key=lambda c: (-SEVERITIES.index(c["severity"]), c["tool"], c["id"])):
        by_id.setdefault(c["id"], c)
    candidates = list(by_id.values())
    report = {"schema": 1, "meta": meta, "runs": rows, "candidates": candidates, "confirmed_blockers": confirmed, "errors": errors}
    with open(os.path.join(out, "active-findings.json"), "w", encoding="utf-8") as handle:
        json.dump(report, handle, indent=2)
        handle.write("\n")
    text = summary(meta, rows, candidates, errors, confirmed)
    with open(os.path.join(out, "summary.md"), "w", encoding="utf-8") as handle:
        handle.write(text)
    step = os.environ.get("GITHUB_STEP_SUMMARY")
    if step:
        with open(step, "a", encoding="utf-8") as handle:
            handle.write(text)
    sys.stdout.write(text)
    if any(c["blocking"] for c in candidates) or confirmed:
        return 1
    return 2 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
