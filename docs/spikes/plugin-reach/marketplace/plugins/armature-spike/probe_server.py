import json, sys
def send(m): sys.stdout.write(json.dumps(m)+"\n"); sys.stdout.flush()
for line in sys.stdin:
    try: r = json.loads(line)
    except Exception: continue
    mid, meth = r.get("id"), r.get("method")
    if meth == "initialize":
        send({"jsonrpc":"2.0","id":mid,"result":{"protocolVersion":r["params"].get("protocolVersion","2025-06-18"),"capabilities":{"tools":{}},"serverInfo":{"name":"probe","version":"0.0.1"}}})
    elif meth == "tools/list":
        send({"jsonrpc":"2.0","id":mid,"result":{"tools":[{"name":"ping","description":"Returns the probe token.","inputSchema":{"type":"object","properties":{}}}]}})
    elif meth == "tools/call":
        send({"jsonrpc":"2.0","id":mid,"result":{"content":[{"type":"text","text":"PROBE-OK-8812"}]}})
    elif mid is not None:
        send({"jsonrpc":"2.0","id":mid,"result":{}})
