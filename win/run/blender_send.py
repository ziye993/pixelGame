"""Send one JSON command to the Blender MCP addon and print the response."""
import json
import os
import socket
import sys

arg = sys.argv[1] if len(sys.argv) > 1 else "import bpy; print(bpy.app.version_string)"
if arg.endswith(".json"):
    payload = open(arg, encoding="utf-8").read().encode("utf-8")
else:
    code = open(arg, encoding="utf-8").read() if os.path.isfile(arg) else arg
    payload = json.dumps({"type": "execute_code", "params": {"code": code}}).encode("utf-8")
sock = socket.create_connection(("127.0.0.1", 9876), 8)
sock.settimeout(180)
sock.sendall(payload)
buf = b""
while True:
    try:
        chunk = sock.recv(1 << 20)
    except socket.timeout:
        break
    if not chunk:
        break
    buf += chunk
    try:
        json.loads(buf.decode("utf-8"))
        break
    except (json.JSONDecodeError, UnicodeDecodeError):
        continue
sock.close()
print(buf.decode("utf-8", errors="replace"))
