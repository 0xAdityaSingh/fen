#!/usr/bin/env python3
"""A pretend model service on this Mac only (127.0.0.1). The model's name picks what it does. Prints its port."""
import json, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    def log_message(self, *a): pass
    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers["Content-Length"]))); how = b["model"]; again = any(i.get("role") == "tool" or i.get("type") == "function_call_output" for i in b.get("messages", b.get("input", [])))
        if how == "plain" or not b.get("stream"):
            o = json.dumps({"choices": [{"message": {"role": "assistant", "content": "all at once"}}]}).encode(); self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(o); return
        if how == "nostream": self.send_response(400); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(b'{"error":{"message":"Your organization must be verified to stream this model"}}'); return
        if how == "refuse": self.send_response(429); self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(b'{"error":{"message":"slow down"}}'); return
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.end_headers()
        def ev(o): self.wfile.write(("data: " + (o if isinstance(o, str) else json.dumps(o)) + "\n\n").encode()); self.wfile.flush(); time.sleep(0.03)
        def d(x, end=None): ev({"choices": [{"delta": x, "finish_reason": end}]})
        try:
            if self.path.endswith("/responses"):
                for w in ["Hello ", "there"]: ev({"type": "response.output_text.delta", "delta": w})
                ev({"type": "response.completed", "response": {"output": [{"type": "message", "content": [{"type": "output_text", "text": "Hello there"}]}]}}); return
            if how == "tool" and not again:
                d({"role": "assistant", "content": "Let me ask. "}); d({"tool_calls": [{"index": 0, "id": "c1", "type": "function", "function": {"name": "ask_user", "arguments": "{\"quest"}, "extra": {"sig": "KEEP"}}]}); d({"tool_calls": [{"index": 0, "function": {"arguments": "ion\": \"Which?\"}"}}]}); d({}, "tool_calls"); ev("[DONE]"); return
            if how == "tool": kept = any((c.get("extra") or {}).get("sig") == "KEEP" for m in b["messages"] for c in m.get("tool_calls", []))
            for w in (["Kept " if kept else "Lost ", "it"] if how == "tool" else ["One ", "two ", "three"]):
                d({"content": w})
                if how == "slow": time.sleep(0.6)
            if how == "cut": return
            d({}, "stop"); ev("[DONE]")
        except (BrokenPipeError, ConnectionResetError): pass
s = ThreadingHTTPServer(("127.0.0.1", 0), H); print(s.server_port, flush=True); s.serve_forever()
