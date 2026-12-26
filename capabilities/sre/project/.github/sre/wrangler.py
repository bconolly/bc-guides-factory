"""Reads what a Wrangler file says about a Worker's logs and traces.

The file is untrusted and can hold secrets. Only observability settings leave this module, and a failure is
told in fixed words, so that no other text in the file reaches a report, an error or the terminal.
"""
import json
import re

import records

_STRING = r'"(?:\\.|[^"\\\n]++)*+"?'
_COMMENT = re.compile(r"(%s)|//[^\r\n]*+|/\*(?:[^*]++|\*(?!/))*+(\*/)?" % _STRING)
_COMMA = re.compile(r"(%s|[\[{,]\s*+,)|,(?=\s*+[\]}])" % _STRING)


def plain_json(text):
    """JSON with comments and trailing commas as plain JSON, with every string as it was. A comment left open
    becomes a stray slash, and a comma with no value before it stays, so that the parser refuses both.
    """
    bare = _COMMENT.sub(lambda m: m[1] or (" " if m[2] or m[0].startswith("//") else "/"), text)
    return _COMMA.sub(lambda m: m[1] or "", bare)


def _not_json(_constant):
    raise ValueError


def _parsed(text, kind):
    """Wrangler reads a .json file with comments too, and passes over one byte order mark. No number but a rate
    is used, so a long integer is read as a float, which cannot fail.
    """
    text = text.removeprefix("\ufeff")
    if kind == "toml":
        return records.toml_of(text, records.MAX_CONFIG)
    with records.parsing(text, records.MAX_CONFIG, "JSON"):
        return json.loads(plain_json(text), parse_int=float, parse_constant=_not_json)


def _table(holder, key):
    value = holder.get(key, {})
    records.require(isinstance(value, dict), "%s is not a table" % key)
    return value


def _flag(holder, key, default=None):
    if key not in holder:
        return default
    records.require(isinstance(holder[key], bool), "%s is not true or false" % key)
    return holder[key]


def _rate(holder, default):
    if "head_sampling_rate" not in holder:
        return default
    rate = holder["head_sampling_rate"]
    records.require(type(rate) in (int, float) and 0 <= rate <= 1, "head_sampling_rate is not a number from 0 to 1")
    return float(rate)


def logging(text, kind, env):
    """{logs: on, off or None when the file does not say, kept, rate, traces, persist, own} for `env`, or the top
    level when it is None. `own` says that the environment has its own observability, which replaces the
    top-level one whole.
    """
    data = _parsed(text, kind)
    records.require(isinstance(data, dict), "not a JSON object")
    section = data
    if env is not None:
        envs = data.get("env")
        records.require(isinstance(envs, dict) and isinstance(envs.get(env), dict), "the environment is not in the file")
        section = envs[env]
    own_block = env is not None and "observability" in section
    observability = _table(section if "observability" in section else data, "observability")
    logs, traces = _table(observability, "logs"), _table(observability, "traces")
    enabled, own = _flag(observability, "enabled"), _flag(logs, "enabled")
    on = enabled if own is None else own
    rate = _rate(logs, _rate(observability, 1.0))
    persist = _flag(logs, "persist", True)
    return {"logs": on, "kept": on is True and persist and rate > 0, "rate": rate,
            "traces": _flag(traces, "enabled", False), "persist": persist, "own": own_block}
