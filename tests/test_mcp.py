#!/usr/bin/env python3
"""End-to-end Model Context Protocol (MCP) stdio JSON-RPC 2.0 test for Assemblium.
Uses only Python standard library + PIL (zero external MCP/network packages).
"""

import base64
import http.server
import io
import json
import select
import subprocess
import sys
import threading
from PIL import Image


def make_test_png() -> bytes:
    """Create a small valid 32x32 RGB PNG in memory."""
    img = Image.new("RGB", (32, 32), (24, 144, 255))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


TEST_PNG_BYTES = make_test_png()

TEST_HTML = """<!DOCTYPE html>
<html>
<head>
  <title>Assemblium MCP Test Page</title>
  <style>
    body { background: #ffffff; color: #1f2328; font-family: sans-serif; padding: 24px; }
    h1 { color: #0969da; }
  </style>
</head>
<body>
  <h1>Pure ASM MCP Server</h1>
  <p>Testing newline-delimited JSON-RPC 2.0 over stdio pipes.</p>
  <p><a href="/docs/guide.html">Read the Guide</a></p>
  <p><img src="/dot.png" width="32" height="32" alt="Blue badge"></p>
  <div id="status">initial</div>
  <script>
    function computeAnswer(x) {
      return x * 7 + 5;
    }
  </script>
</body>
</html>
""".encode("utf-8")


class McpTestHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/dot.png":
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.send_header("Content-Length", str(len(TEST_PNG_BYTES)))
            self.end_headers()
            self.wfile.write(TEST_PNG_BYTES)
        elif self.path == "/" or self.path.startswith("/?"):
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(TEST_HTML)))
            self.end_headers()
            self.wfile.write(TEST_HTML)
        else:
            body = b"<html><body><h1>Not Found</h1></body></html>"
            self.send_response(404)
            self.send_header("Content-Type", "text/html")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    def log_message(self, fmt, *args):
        pass


class McpStdioClient:
    """Minimal newline-delimited JSON-RPC 2.0 client over subprocess stdio."""

    def __init__(self, binary: str):
        self.proc = subprocess.Popen(
            [binary, "--mcp"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    def send(self, obj: dict) -> None:
        line = (json.dumps(obj, separators=(",", ":")) + "\n").encode("utf-8")
        assert self.proc.stdin is not None
        self.proc.stdin.write(line)
        self.proc.stdin.flush()

    def recv(self, timeout: float = 10.0) -> dict:
        assert self.proc.stdout is not None
        rlist, _, _ = select.select([self.proc.stdout], [], [], timeout)
        assert rlist, f"Timed out waiting for MCP stdout response (stderr={self._peek_stderr()})"
        raw = self.proc.stdout.readline()
        assert raw, f"Unexpected EOF from MCP server (stderr={self._peek_stderr()})"
        assert raw.endswith(b"\n"), f"Response missing trailing newline: {raw!r}"
        text = raw.decode("utf-8")
        # Must be strictly a single JSON line with no embedded newlines
        assert "\n" not in text[:-1], f"Embedded newline in JSON-RPC line: {text!r}"
        return json.loads(text)

    def expect_no_output(self, wait_sec: float = 0.15) -> None:
        assert self.proc.stdout is not None
        rlist, _, _ = select.select([self.proc.stdout], [], [], wait_sec)
        if rlist:
            spurious = self.proc.stdout.readline()
            raise AssertionError(f"Expected no output for notification, got: {spurious!r}")

    def _peek_stderr(self) -> str:
        if self.proc.stderr is None:
            return ""
        rlist, _, _ = select.select([self.proc.stderr], [], [], 0.05)
        if not rlist:
            return ""
        return self.proc.stderr.read1(4096).decode("utf-8", errors="replace")

    def close_and_wait(self, timeout: float = 5.0) -> int:
        if self.proc.stdin and not self.proc.stdin.closed:
            self.proc.stdin.close()
        return self.proc.wait(timeout=timeout)

    def terminate(self) -> None:
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def run_mcp_test(binary: str = "./assemblium") -> None:
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), McpTestHandler)
    port = server.server_address[1]
    base_url = f"http://127.0.0.1:{port}"
    srv_thread = threading.Thread(target=server.serve_forever, daemon=True)
    srv_thread.start()

    client = McpStdioClient(binary)
    try:
        # 1. initialize
        client.send({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "clientInfo": {"name": "test_mcp", "version": "1.0"},
            },
        })
        r = client.recv()
        assert r["jsonrpc"] == "2.0" and r["id"] == 1, r
        res = r["result"]
        assert res["protocolVersion"] == "2024-11-05", res
        assert res["serverInfo"]["name"] == "assemblium", res
        assert "tools" in res["capabilities"], res

        # 2. notifications/initialized -> must emit NO reply
        client.send({
            "jsonrpc": "2.0",
            "method": "notifications/initialized",
        })
        client.expect_no_output(0.15)

        # 3. ping (also verifies string ID preservation!)
        client.send({
            "jsonrpc": "2.0",
            "id": "ping-1",
            "method": "ping",
        })
        r = client.recv()
        assert r == {"jsonrpc": "2.0", "id": "ping-1", "result": {}}, r

        # 4. tools/list
        client.send({
            "jsonrpc": "2.0",
            "id": 2,
            "method": "tools/list",
        })
        r = client.recv()
        assert r["id"] == 2, r
        tools = {t["name"]: t for t in r["result"]["tools"]}
        expected_tools = {
            "assemblium_fetch",
            "assemblium_links",
            "assemblium_screenshot",
            "assemblium_eval",
        }
        assert expected_tools.issubset(set(tools.keys())), tools.keys()
        for name in expected_tools:
            schema = tools[name]["inputSchema"]
            assert schema["type"] == "object", schema
            if name not in ("assemblium_screenshot", "assemblium_eval"):
                assert "url" in schema["required"], schema
        assert "expression" in tools["assemblium_eval"]["inputSchema"]["required"]

        # 5. tools/call assemblium_fetch
        client.send({
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": {
                "name": "assemblium_fetch",
                "arguments": {"url": f"{base_url}/"},
            },
        })
        r = client.recv()
        assert r["id"] == 3, r
        assert not r["result"].get("isError"), r
        content = r["result"]["content"]
        assert len(content) == 1 and content[0]["type"] == "text", content
        txt = content[0]["text"]
        assert "Title: Assemblium MCP Test Page" in txt, txt
        assert f"URL: {base_url}/" in txt, txt
        assert "Status: 200" in txt, txt
        assert "Protocol: HTTP/1.1" in txt, txt
        assert "TLS 1.3: no" in txt, txt
        assert "# Pure ASM MCP Server" in txt, txt
        assert "Testing newline-delimited JSON-RPC 2.0 over stdio pipes." in txt, txt

        # 6. tools/call assemblium_links
        client.send({
            "jsonrpc": "2.0",
            "id": 4,
            "method": "tools/call",
            "params": {
                "name": "assemblium_links",
                "arguments": {"url": f"{base_url}/"},
            },
        })
        r = client.recv()
        assert r["id"] == 4, r
        assert not r["result"].get("isError"), r
        links_txt = r["result"]["content"][0]["text"]
        assert f"{base_url}/docs/guide.html" in links_txt, links_txt
        assert "Read the Guide" in links_txt, links_txt

        # 7. tools/call assemblium_screenshot (640x480)
        client.send({
            "jsonrpc": "2.0",
            "id": 5,
            "method": "tools/call",
            "params": {
                "name": "assemblium_screenshot",
                "arguments": {"url": f"{base_url}/", "width": 640, "height": 480},
            },
        })
        r = client.recv()
        assert r["id"] == 5, r
        assert not r["result"].get("isError"), r
        img_item = r["result"]["content"][0]
        assert img_item["type"] == "image", img_item
        assert img_item["mimeType"] == "image/png", img_item
        png_bytes = base64.b64decode(img_item["data"])
        assert png_bytes[:8] == b"\x89PNG\r\n\x1a\n", png_bytes[:16]
        img = Image.open(io.BytesIO(png_bytes))
        assert img.size == (640, 480), img.size

        # 8. tools/call assemblium_eval
        client.send({
            "jsonrpc": "2.0",
            "id": "eval-1",
            "method": "tools/call",
            "params": {
                "name": "assemblium_eval",
                "arguments": {
                    "url": f"{base_url}/",
                    "expression": "computeAnswer(6)",
                },
            },
        })
        r = client.recv()
        assert r["id"] == "eval-1", r
        assert not r["result"].get("isError"), r
        eval_item = r["result"]["content"][0]
        assert eval_item["type"] == "text" and eval_item["text"] == "47", eval_item

        # 8b. Verify unknown tool -> -32602 and unknown method -> -32601
        client.send({
            "jsonrpc": "2.0",
            "id": 6,
            "method": "tools/call",
            "params": {"name": "nonexistent_tool", "arguments": {}},
        })
        r = client.recv()
        assert r["id"] == 6 and r["error"]["code"] == -32602, r

        client.send({
            "jsonrpc": "2.0",
            "id": 7,
            "method": "unknown/method",
        })
        r = client.recv()
        assert r["id"] == 7 and r["error"]["code"] == -32601, r

        # 9. Clean EOF shutdown
        rc = client.close_and_wait(timeout=5.0)
        assert rc == 0, f"Expected exit code 0 on EOF, got {rc}"

        print(
            f"[PASS] MCP stdio end-to-end: initialize, notifications/initialized, ping, "
            f"tools/list (4 tools), assemblium_fetch, assemblium_links, "
            f"assemblium_screenshot ({len(png_bytes)}B {img.size[0]}x{img.size[1]} PNG), "
            f"assemblium_eval (47), error codes (-32602/-32601), clean EOF exit (0)"
        )
    finally:
        client.terminate()
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    run_mcp_test(sys.argv[1] if len(sys.argv) > 1 else "./assemblium")
