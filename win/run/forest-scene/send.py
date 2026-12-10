"""Send a Python file to the Blender MCP addon socket (127.0.0.1:9876) and print the result."""
import json
import socket
import sys

code = open(sys.argv[1], encoding="utf-8").read()
sock = socket.create_connection(("127.0.0.1", 9876), timeout=600)
sock.sendall(json.dumps({"type": "execute_code", "params": {"code": code}}).encode("utf-8"))
buf = b""
while True:
    chunk = sock.recv(65536)
    if not chunk:
        break
    buf += chunk
    try:
        reply = json.loads(buf.decode("utf-8"))
        break
    except ValueError:
        continue
sock.close()
result = reply.get("result", reply)
if isinstance(result, dict) and "result" in result:
    print(result["result"])
else:
    print(json.dumps(reply, ensure_ascii=False)[:4000])
