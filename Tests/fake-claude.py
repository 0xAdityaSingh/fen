#!/usr/bin/env python3
"""Stands in for `claude`: the same messages over a pipe, no model, no network. Says a few words, asks something through Fen's tool, then answers in pieces."""
import json, sys, time
if "--help" in sys.argv: print("  --include-partial-messages  Include partial message chunks"); sys.exit()
def send(m): sys.stdout.write(json.dumps(m) + "\n"); sys.stdout.flush()
def ev(e, **k): send({"type": "stream_event", "event": e, "parent_tool_use_id": None, **k})
def say(parts):
    ev({"type": "message_start"})
    for p in parts: ev({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": p}}); time.sleep(0.03)
partial = "--include-partial-messages" in sys.argv
for line in sys.stdin:
    m = json.loads(line)
    if m.get("type") == "user":
        if partial:
            say(["Let me ", "look."]); ev({"type": "content_block_start", "index": 1, "content_block": {"type": "tool_use"}})
            ev({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "FROM A HELPER"}}, **{"parent_tool_use_id": "sub"}) if False else None
        send({"type": "control_request", "request_id": "r1", "request": {"subtype": "mcp_message", "message": {"id": 7, "method": "tools/call", "params": {"name": "ask_user", "arguments": {"question": "Which one?"}}}}})
    elif m.get("type") == "control_response" and m["response"]["request_id"] == "r1":
        got = m["response"]["response"]["mcp_response"]["result"]["content"][0]["text"]
        if partial: say(["You ", "said: ", got])
        send({"type": "result", "result": "You said: " + got, "is_error": False})
