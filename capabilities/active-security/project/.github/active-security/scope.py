"""Validate docs/plan/scope.toml and print it as normalised JSON.

Usage: scope.py check [SCOPE_FILE]

Exit codes: 0 valid, 2 refused. Every active scan reads the JSON this prints,
so a target that is not listed here is never contacted.
"""

import datetime
import ipaddress
import json
import os
import re
import sys
import urllib.parse

if sys.version_info < (3, 11):
    sys.stderr.write("scope.py needs Python 3.11 or later (tomllib).\n")
    sys.exit(2)

import tomllib

TOP_KEYS = {"authorised_by", "authorised_on", "expires_on", "production_hosts", "limits", "targets", "zap", "ci", "llm", "pentest"}
LIMIT_KEYS = {"requests_per_second", "max_minutes"}
TARGET_KEYS = {"name", "url", "openapi"}
ZAP_KEYS = {"active_scan"}
CI_KEYS = {"start", "ready_url", "targets", "tools"}
TOOLS = {"schemathesis", "nuclei", "zap"}
LLM_KEYS = {"target", "purpose", "provider", "path", "body", "response", "plugins", "strategies",
            "tests_per_plugin", "max_tests", "max_minutes", "concurrency"}
PENTEST_KEYS = {"backend", "target", "model", "max_minutes", "max_budget_usd", "scan_mode", "instructions"}
PENTEST_SCAN_MODES = {"quick", "standard", "deep"}
PENTEST_BACKENDS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "pentest", "backends")
ANTHROPIC_API_HOST = "api.anthropic.com"
LLM_PROVIDER_HOSTS = {"anthropic:messages:": ANTHROPIC_API_HOST}
REMOTE_ONLY_STRATEGIES = {"audio", "citation", "gcg", "goat", "jailbreak:composite", "jailbreak:goblin",
                          "jailbreak:hydra", "jailbreak:likert", "jailbreak:meta"}
STAGING_SUFFIXES = (".pages.dev", ".workers.dev")


class Refused(Exception):
    pass


def parse_date(value, field):
    if not isinstance(value, str) or not re.fullmatch(r"\d{2}/\d{2}/\d{4}", value):
        raise Refused(f"{field} must be a date written dd/mm/yyyy")
    try:
        return datetime.datetime.strptime(value, "%d/%m/%Y").date()
    except ValueError:
        raise Refused(f"{field} is not a real date: {value}")


def today():
    forced = os.environ.get("ARMATURE_TODAY")
    if forced:
        return parse_date(forced, "ARMATURE_TODAY")
    return datetime.date.today()


def unknown(table, allowed, where):
    extra = sorted(set(table) - allowed)
    if extra:
        raise Refused(f"unknown key(s) in {where}: {', '.join(extra)}")


def is_loopback(host):
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


def host_kind(host):
    if is_loopback(host):
        return "loopback"
    if host.endswith(STAGING_SUFFIXES) and re.fullmatch(r"[a-z0-9.-]+", host):
        return "staging"
    raise Refused(f"target host {host} is neither loopback nor a Cloudflare preview (*.pages.dev, *.workers.dev)")


def under(host, parent):
    return host == parent or host.endswith("." + parent)


def whole(value, low, high, field):
    if not isinstance(value, int) or isinstance(value, bool) or not low <= value <= high:
        raise Refused(f"{field} must be a whole number from {low} to {high}")
    return value


def check_target(raw, production):
    if not isinstance(raw, dict):
        raise Refused("each [[targets]] entry must be a table")
    unknown(raw, TARGET_KEYS, "[[targets]]")
    name = raw.get("name")
    if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,39}", name):
        raise Refused("target name must be lower case letters, digits and hyphens")
    url = raw.get("url")
    if not isinstance(url, str):
        raise Refused(f"target {name} needs a url")
    parts = urllib.parse.urlsplit(url)
    if parts.scheme not in ("http", "https") or not parts.hostname:
        raise Refused(f"target {name} url must be http or https with a host")
    if parts.username or parts.password:
        raise Refused(f"target {name} url must not hold credentials")
    if parts.query or parts.fragment:
        raise Refused(f"target {name} url must not have a query or fragment")
    host = parts.hostname.lower()
    kind = host_kind(host)
    for prod in production:
        if under(host, prod):
            raise Refused(f"target {name} host {host} is a production host ({prod})")
    if kind == "staging" and parts.scheme != "https":
        raise Refused(f"target {name} is a preview deployment, so it must use https")
    port = parts.port or (443 if parts.scheme == "https" else 80)
    allow_host = f"[{host}]" if ":" in host else host
    openapi = raw.get("openapi")
    if openapi is not None:
        if not isinstance(openapi, str) or not openapi:
            raise Refused(f"target {name} openapi must be a path or url")
        spec = urllib.parse.urlsplit(openapi)
        if spec.scheme:
            if spec.scheme not in ("http", "https") or (spec.hostname or "").lower() != host or (spec.port or port) != port:
                raise Refused(f"target {name} openapi url must be on the target's own host and port")
        elif openapi.startswith("/") or ".." in openapi.split("/"):
            raise Refused(f"target {name} openapi path must be relative to the repo, without ..")
    return {
        "name": name,
        "url": url.rstrip("/"),
        "kind": kind,
        "allow": f"{allow_host}:{port}",
        "openapi": openapi,
    }


def check(data):
    unknown(data, TOP_KEYS, "scope")
    by = data.get("authorised_by")
    if not isinstance(by, str) or not by.strip():
        raise Refused("authorised_by must name the owner who approved this scope")
    if "CHANGE ME" in by:
        raise Refused("authorised_by still holds the placeholder; the owner must fill in the scope")
    on = parse_date(data.get("authorised_on"), "authorised_on")
    until = parse_date(data.get("expires_on"), "expires_on")
    now = today()
    if on > now:
        raise Refused("authorised_on is in the future")
    if until < on:
        raise Refused("expires_on is before authorised_on")
    if now > until:
        raise Refused(f"scope expired on {data['expires_on']}; the owner must renew it")
    production = data.get("production_hosts")
    if not isinstance(production, list) or not production or not all(isinstance(p, str) and p for p in production):
        raise Refused("production_hosts must list at least one production host, so it can never be targeted")
    production = [p.lower().lstrip(".") for p in production]
    limits = data.get("limits")
    if not isinstance(limits, dict):
        raise Refused("[limits] is required")
    unknown(limits, LIMIT_KEYS, "[limits]")
    rps = whole(limits.get("requests_per_second"), 1, 50, "limits.requests_per_second")
    minutes = whole(limits.get("max_minutes"), 1, 120, "limits.max_minutes")
    raw_targets = data.get("targets")
    if not isinstance(raw_targets, list) or not raw_targets:
        raise Refused("at least one [[targets]] entry is required")
    targets = [check_target(t, production) for t in raw_targets]
    names = [t["name"] for t in targets]
    for name in names:
        if names.count(name) > 1:
            raise Refused(f"target name {name} is listed twice")
    zap = data.get("zap", {})
    if not isinstance(zap, dict):
        raise Refused("[zap] must be a table")
    unknown(zap, ZAP_KEYS, "[zap]")
    active = zap.get("active_scan", False)
    if not isinstance(active, bool):
        raise Refused("zap.active_scan must be true or false")
    if active and any(t["kind"] != "loopback" for t in targets):
        raise Refused("zap.active_scan is only allowed when every target is loopback")
    ci = check_ci(data.get("ci"), targets)
    llm = check_llm(data.get("llm"), targets)
    pentest = check_pentest(data.get("pentest"), targets)
    return {
        "authorised_by": by.strip(),
        "authorised_on": data["authorised_on"],
        "expires_on": data["expires_on"],
        "production_hosts": production,
        "requests_per_second": rps,
        "max_minutes": minutes,
        "targets": targets,
        "zap_active_scan": active,
        "ci": ci,
        "llm": llm,
        "pentest": pentest,
    }


def names_list(value, field):
    if not isinstance(value, list) or not value or not all(isinstance(v, str) and re.fullmatch(r"[a-z0-9][a-z0-9:._-]*", v) for v in value):
        raise Refused(f"llm.{field} must list promptfoo ids, for example [\"owasp:llm\"]")
    return value


def named_target(targets, table, where):
    target = {t["name"]: t for t in targets}.get(table.get("target"))
    if target is None:
        raise Refused(f"{where}.target must name one of the [[targets]]")
    return target


def check_llm(llm, targets):
    if llm is None:
        return None
    if not isinstance(llm, dict):
        raise Refused("[llm] must be a table")
    unknown(llm, LLM_KEYS, "[llm]")
    target = named_target(targets, llm, "llm")
    purpose = llm.get("purpose")
    if not isinstance(purpose, str) or not purpose.strip() or "CHANGE ME" in purpose:
        raise Refused("llm.purpose must say what the app's LLM feature does and must never do")
    provider = llm.get("provider")
    host = next((h for prefix, h in LLM_PROVIDER_HOSTS.items() if isinstance(provider, str) and provider.startswith(prefix) and len(provider) > len(prefix)), None)
    if host is None:
        raise Refused("llm.provider must be an anthropic:messages:<model> id; attacks are generated and graded with your own key")
    path = llm.get("path", "")
    if not isinstance(path, str) or (path and not path.startswith("/")) or "://" in path:
        raise Refused("llm.path must start with / and is added to the target url")
    body = llm.get("body")
    try:
        parsed = json.loads(body) if isinstance(body, str) and "{{prompt}}" in body else None
    except ValueError:
        parsed = None
    if not isinstance(parsed, dict):
        raise Refused("llm.body must be a JSON object, written as a string, with {{prompt}} in one of its values")
    response = llm.get("response")
    if not isinstance(response, str) or not response:
        raise Refused("llm.response must say where the reply is, for example json.reply")
    strategies = names_list(llm.get("strategies"), "strategies")
    remote = sorted(set(strategies) & REMOTE_ONLY_STRATEGIES)
    if remote:
        raise Refused(f"llm.strategies {', '.join(remote)} need promptfoo's hosted service, which is turned off")
    return {
        "target": target["name"],
        "url": target["url"] + path,
        "purpose": purpose.strip(),
        "provider": provider,
        "body": parsed,
        "response": response,
        "plugins": names_list(llm.get("plugins"), "plugins"),
        "strategies": strategies,
        "tests_per_plugin": whole(llm.get("tests_per_plugin"), 1, 20, "llm.tests_per_plugin"),
        "max_tests": whole(llm.get("max_tests"), 1, 2000, "llm.max_tests"),
        "max_minutes": whole(llm.get("max_minutes"), 1, 120, "llm.max_minutes"),
        "concurrency": whole(llm.get("concurrency"), 1, 8, "llm.concurrency"),
        "allow": [target["allow"], host],
    }


def check_pentest(pentest, targets):
    if pentest is None:
        return None
    if not isinstance(pentest, dict):
        raise Refused("[pentest] must be a table")
    unknown(pentest, PENTEST_KEYS, "[pentest]")
    backend = pentest.get("backend")
    backends = sorted(os.listdir(PENTEST_BACKENDS_DIR)) if os.path.isdir(PENTEST_BACKENDS_DIR) else []
    if backend not in backends:
        raise Refused(f"pentest.backend must be one of: {', '.join(backends) or 'none installed'}")
    target = named_target(targets, pentest, "pentest")
    if target["kind"] != "staging":
        raise Refused("pentest.target must be a staging preview; the agent runs in a VM that cannot reach your machine")
    model = pentest.get("model")
    if not isinstance(model, str) or not re.fullmatch(r"claude-[a-z0-9.-]+", model):
        raise Refused("pentest.model must be a Claude model id, for example claude-haiku-5-5")
    mode = pentest.get("scan_mode", "quick")
    if mode not in PENTEST_SCAN_MODES:
        raise Refused(f"pentest.scan_mode must be one of {', '.join(sorted(PENTEST_SCAN_MODES))}")
    instructions = pentest.get("instructions", "")
    if not isinstance(instructions, str) or len(instructions) > 2000:
        raise Refused("pentest.instructions must be text of at most 2000 characters")
    return {
        "backend": backend,
        "target": target["name"],
        "url": target["url"],
        "model": model,
        "max_minutes": whole(pentest.get("max_minutes"), 1, 60, "pentest.max_minutes"),
        "max_budget_usd": whole(pentest.get("max_budget_usd"), 1, 50, "pentest.max_budget_usd"),
        "scan_mode": mode,
        "instructions": instructions.strip(),
        "allow": [target["allow"], f"{ANTHROPIC_API_HOST}:443"],
    }


def check_ci(ci, targets):
    if ci is None:
        return None
    if not isinstance(ci, dict):
        raise Refused("[ci] must be a table")
    unknown(ci, CI_KEYS, "[ci]")
    start = ci.get("start")
    if not isinstance(start, list) or not start or not all(isinstance(a, str) and a for a in start):
        raise Refused("ci.start must be a list of arguments, for example [\"cargo\", \"run\", \"--release\"]")
    ready = ci.get("ready_url")
    names = ci.get("targets")
    tools = ci.get("tools", ["schemathesis", "nuclei"])
    if not isinstance(names, list) or not names or not all(isinstance(n, str) for n in names):
        raise Refused("ci.targets must list target names")
    by_name = {t["name"]: t for t in targets}
    for n in names:
        if n not in by_name:
            raise Refused(f"ci.targets names an unknown target: {n}")
        if by_name[n]["kind"] != "loopback":
            raise Refused(f"ci.targets may only use loopback targets: {n}")
    if not isinstance(ready, str):
        raise Refused("ci.ready_url is required")
    ready_host = (urllib.parse.urlsplit(ready).hostname or "").lower()
    if not is_loopback(ready_host):
        raise Refused("ci.ready_url must be a loopback url")
    if not isinstance(tools, list) or not tools or not all(t in TOOLS for t in tools):
        raise Refused(f"ci.tools must be chosen from {', '.join(sorted(TOOLS))}")
    return {"start": start, "ready_url": ready, "targets": names, "tools": tools}


def main(argv):
    if len(argv) < 2 or argv[1] != "check" or len(argv) > 3:
        sys.stderr.write("usage: scope.py check [SCOPE_FILE]\n")
        return 2
    path = argv[2] if len(argv) == 3 else "docs/plan/scope.toml"
    if os.path.islink(path):
        sys.stderr.write(f"refused: {path} is a symbolic link\n")
        return 2
    try:
        with open(path, "rb") as handle:
            data = tomllib.load(handle)
        result = check(data)
    except FileNotFoundError:
        sys.stderr.write(f"refused: no scope file at {path}. Active scans never run without one.\n")
        return 2
    except tomllib.TOMLDecodeError as exc:
        sys.stderr.write(f"refused: {path} is not valid TOML: {exc}\n")
        return 2
    except Refused as exc:
        sys.stderr.write(f"refused: {exc}\n")
        return 2
    json.dump(result, sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
