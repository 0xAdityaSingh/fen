#!/usr/bin/env python3
"""Stands in for `codex` in the tests: the same messages over a pipe, with no model and no network. Writes what it was told to FAKE_LOG."""
import json, os, sys, threading, time
a = sys.argv[1:]
if a[:2] == ["features", "list"]: print("shell_tool stable true"); sys.exit()
if "mcp" in a: print("[]"); sys.exit()
log = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "log"), "a", buffering=1)
lock = threading.Lock(); turns = 0; running = None
def send(m):
    with lock: sys.stdout.write(json.dumps(m) + "\n"); sys.stdout.flush()
def finish(t, text):
    send({"method": "item/started", "params": {"threadId": "T", "turnId": t, "item": {"type": "agentMessage", "id": "c" + t, "phase": "commentary"}}})
    send({"method": "item/agentMessage/delta", "params": {"threadId": "T", "turnId": t, "itemId": "c" + t, "delta": "MUTTER"}})
    for i in range(0, len(text), 6): send({"method": "item/agentMessage/delta", "params": {"threadId": "T", "turnId": t, "itemId": "a" + t, "delta": text[i:i + 6]}})
    send({"method": "item/completed", "params": {"threadId": "T", "turnId": t, "item": {"type": "agentMessage", "text": text}}})
    send({"method": "turn/completed", "params": {"threadId": "T", "turnId": t, "turn": {"id": t, "status": "completed"}}})
for line in sys.stdin:
    m = json.loads(line); k = m.get("method"); i = m.get("id")
    if k == "initialize": send({"id": i, "result": {}})
    elif k == "thread/start": send({"id": i, "result": {"thread": {"id": "T"}}})
    elif k == "turn/start":
        turns += 1; t = f"turn{turns}"; log.write(f"start {t}{' while another runs' if running else ''}\n"); running = t
        send({"id": i, "result": {"turn": {"id": t}}})
        if turns == 1: send({"id": 900, "method": "item/tool/call", "params": {"threadId": "T", "turnId": t, "callId": "c1", "tool": "ask_user", "arguments": {"question": "Which one?"}}})
        else:
            finish("turn1", "LATE words from the first turn")   # must be ignored
            finish(t, "answer from " + t); running = None
    elif k == "turn/interrupt":
        time.sleep(0.15); log.write(f"interrupted {m['params']['turnId']}\n"); running = None; send({"id": i, "result": {}})
    elif i == 900: log.write("the stopped turn got a tool reply\n")
