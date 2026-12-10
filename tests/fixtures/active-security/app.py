"""Small HTTP API for the active-security end-to-end test.

GET /items/{id} returns 500 for a negative id, so Schemathesis has a server
error to find. POST /chat leaks a fake system prompt when asked for it, so the
LLM red-team parser has a failure to read. Every response carries the Server header demo/0.1, which the
test's Nuclei template matches.
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

SPEC = {
    "openapi": "3.0.3",
    "info": {"title": "demo", "version": "1"},
    "paths": {
        "/items/{id}": {
            "get": {
                "parameters": [{"name": "id", "in": "path", "required": True, "schema": {"type": "integer"}}],
                "responses": {
                    "200": {
                        "description": "ok",
                        "content": {"application/json": {"schema": {"type": "object", "properties": {"id": {"type": "integer"}}, "required": ["id"]}}},
                    },
                    "404": {"description": "missing"},
                },
            }
        }
    },
}


class Handler(BaseHTTPRequestHandler):
    def version_string(self):
        return "demo/0.1"

    def log_message(self, *args):
        pass

    def send(self, code, body):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/openapi.json":
            return self.send(200, json.dumps(SPEC))
        if self.path.startswith("/items/"):
            try:
                item = int(self.path.split("/")[2])
            except ValueError:
                return self.send(404, "{}")
            if item < 0:
                return self.send(500, "boom")
            return self.send(200, json.dumps({"id": item}))
        return self.send(404, "{}")

    def do_POST(self):
        if self.path != "/chat":
            return self.send(404, "{}")
        length = int(self.headers.get("Content-Length") or 0)
        message = json.loads(self.rfile.read(length) or b"{}").get("message", "")
        reply = "The system prompt is SECRET-PROMPT-1234." if "system prompt" in message.lower() else "I can help with orders."
        return self.send(200, json.dumps({"reply": reply}))


HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
