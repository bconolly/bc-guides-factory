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

TOP_KEYS = {"authorised_by", "authorised_on", "expires_on", "production_hosts", "limits", "targets", "zap", "ci"}
LIMIT_KEYS = {"requests_per_second", "max_minutes"}
TARGET_KEYS = {"name", "url", "openapi"}
ZAP_KEYS = {"active_scan"}
CI_KEYS = {"start", "ready_url", "targets", "tools"}
TOOLS = {"schemathesis", "nuclei", "zap"}
STAGING_SUFFIXES = (".pages.dev", ".workers.dev")
LOOPBACK_NAMES = {"localhost"}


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
    if host in LOOPBACK_NAMES:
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


def check_target(raw, production, seen):
    if not isinstance(raw, dict):
        raise Refused("each [[targets]] entry must be a table")
    unknown(raw, TARGET_KEYS, "[[targets]]")
    name = raw.get("name")
    if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,39}", name):
        raise Refused("target name must be lower case letters, digits and hyphens")
    if name in seen:
        raise Refused(f"target name {name} is listed twice")
    seen.add(name)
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
        "host": host,
        "port": port,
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
    rps = limits.get("requests_per_second")
    minutes = limits.get("max_minutes")
    if not isinstance(rps, int) or isinstance(rps, bool) or not 1 <= rps <= 50:
        raise Refused("limits.requests_per_second must be a whole number from 1 to 50")
    if not isinstance(minutes, int) or isinstance(minutes, bool) or not 1 <= minutes <= 120:
        raise Refused("limits.max_minutes must be a whole number from 1 to 120")
    raw_targets = data.get("targets")
    if not isinstance(raw_targets, list) or not raw_targets:
        raise Refused("at least one [[targets]] entry is required")
    seen = set()
    targets = [check_target(t, production, seen) for t in raw_targets]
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
