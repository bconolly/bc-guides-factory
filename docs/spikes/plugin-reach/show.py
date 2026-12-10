import json,sys
for l in open(sys.argv[1]):
    try: e=json.loads(l)
    except: continue
    p=e.get("parent_tool_use_id")
    tag="SUB " if p else "MAIN"
    if e.get("type")=="assistant":
        for c in e["message"]["content"]:
            if c["type"]=="tool_use": print(tag,"TOOL_USE",c["name"])
            if c["type"]=="text" and p: print(tag,"TEXT",c["text"][:400])
    if e.get("type")=="user" and p:
        for c in e["message"].get("content",[]) if isinstance(e["message"].get("content"),list) else []:
            if c.get("type")=="tool_result": print(tag,"TOOL_RESULT",str(c.get("content"))[:200])
    if e.get("type")=="result": print("RESULT:",e.get("result")[:800])
