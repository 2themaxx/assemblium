#!/usr/bin/env python3
"""End-to-end Chrome DevTools Protocol (CDP) WebSocket demo & test for Assemblium.
Uses only Python standard library (zero pip dependencies).
"""

import base64
import hashlib
import io
import json
import os
import socket
import struct
import subprocess
import sys
import time
import urllib.request
from PIL import Image


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class MinimalWSClient:
    """Minimal RFC 6455 WebSocket client over 127.0.0.1 TCP."""

    def __init__(self, host: str, port: int, path: str):
        self.sock = socket.create_connection((host, port), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        req = (
            f"GET {path} HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n\r\n"
        ).encode("ascii")
        self.sock.sendall(req)
        resp = b""
        while b"\r\n\r\n" not in resp:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise RuntimeError("EOF during WS handshake")
            resp += chunk
        header = resp.split(b"\r\n\r\n", 1)[0].decode("latin1")
        assert "101 Switching Protocols" in header, f"Bad WS response: {header}"
        expected = base64.b64encode(
            hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()
        ).decode("ascii")
        assert expected in header, f"Invalid Sec-WebSocket-Accept: {header}"
        self._buf = resp.split(b"\r\n\r\n", 1)[1]
        self._msg_id = 0

    def _recv_exact(self, n: int) -> bytes:
        while len(self._buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("Unexpected EOF on WS")
            self._buf += chunk
        out = self._buf[:n]
        self._buf = self._buf[n:]
        return out

    def send_text(self, text: str) -> None:
        payload = text.encode("utf-8")
        mask = os.urandom(4)
        n = len(payload)
        hdr = bytearray([0x81])
        if n < 126:
            hdr.append(0x80 | n)
        elif n < 65536:
            hdr.append(0x80 | 126)
            hdr.extend(struct.pack("!H", n))
        else:
            hdr.append(0x80 | 127)
            hdr.extend(struct.pack("!Q", n))
        hdr.extend(mask)
        masked = bytes(b ^ mask[i & 3] for i, b in enumerate(payload))
        self.sock.sendall(bytes(hdr) + masked)

    def recv_text(self) -> str:
        b1, b2 = self._recv_exact(2)
        length = b2 & 0x7F
        if length == 126:
            length = struct.unpack("!H", self._recv_exact(2))[0]
        elif length == 127:
            length = struct.unpack("!Q", self._recv_exact(8))[0]
        if b2 & 0x80:
            mask = self._recv_exact(4)
            data = bytes(b ^ mask[i & 3] for i, b in enumerate(self._recv_exact(length)))
        else:
            data = self._recv_exact(length)
        return data.decode("utf-8")

    def call(self, method: str, params: dict | None = None) -> dict:
        self._msg_id += 1
        msg = {"id": self._msg_id, "method": method, "params": params or {}}
        self.send_text(json.dumps(msg))
        raw = self.recv_text()
        reply = json.loads(raw)
        assert reply.get("id") == self._msg_id, f"Mismatched id: {reply}"
        return reply

    def close(self) -> None:
        try:
            self.sock.sendall(bytes([0x88, 0x80, 0, 0, 0, 0]))
        except OSError:
            pass
        self.sock.close()


def run_cdp_test(binary: str = "./assemblium") -> None:
    port = pick_free_port()
    demo_path = os.path.abspath("demo/interactive.html")
    proc = subprocess.Popen(
        [
            binary,
            "--headless",
            f"--remote-debugging-port={port}",
            "--width", "800",
            "--height", "600",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        # Wait for HTTP /json/version on 127.0.0.1
        ver = None
        for _ in range(50):
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1) as r:
                    ver = json.loads(r.read().decode())
                    break
            except Exception:
                time.sleep(0.05)
        assert ver is not None, "CDP HTTP server did not start"
        assert "Assemblium" in ver["Browser"], ver

        with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=2) as r:
            targets = json.loads(r.read().decode())
        assert isinstance(targets, list) and len(targets) >= 1

        ws = MinimalWSClient("127.0.0.1", port, "/devtools/page/1")
        try:
            r = ws.call("Browser.getVersion")
            assert "Assemblium" in r["result"]["product"], r

            r = ws.call("Target.getTargets")
            assert len(r["result"]["targetInfos"]) >= 1

            r = ws.call("Target.attachToTarget", {"targetId": "1"})
            assert r["result"]["sessionId"]

            r = ws.call("Page.enable")
            assert "result" in r

            # Navigate to local interactive demo page
            r = ws.call("Page.navigate", {"url": f"file://{demo_path}"})
            assert r["result"]["frameId"] == "1"

            # DOM inspection
            doc = ws.call("DOM.getDocument")
            assert doc["result"]["root"]["nodeType"] == 9

            q = ws.call("DOM.querySelector", {"nodeId": 1, "selector": "#counter"})
            nid = q["result"]["nodeId"]
            assert nid > 0, f"#counter not found: {q}"

            qall = ws.call("DOM.querySelectorAll", {"nodeId": 1, "selector": "button"})
            assert len(qall["result"]["nodeIds"]) >= 3, qall

            outer = ws.call("DOM.getOuterHTML", {"nodeId": nid})
            assert "counter" in outer["result"]["outerHTML"], outer

            # Runtime.evaluate: invoke pure-ASM JS function & read mutated DOM!
            ev1 = ws.call("Runtime.evaluate", {"expression": "incrementCounter(); document.getElementById(\"counter\").textContent"})
            assert ev1["result"]["result"]["value"] == "1", ev1

            ev2 = ws.call("Runtime.evaluate", {"expression": "incrementCounter(); count * 10"})
            assert ev2["result"]["result"]["value"] == "20", ev2

            # Unsupported syntax (ES modules) must return clean structured exceptionDetails
            ev_err = ws.call("Runtime.evaluate", {"expression": "import * as esm from 'mod'"})
            assert "exceptionDetails" in ev_err["result"], ev_err

            # Page.captureScreenshot -> verify valid 800x600 PNG!
            shot = ws.call("Page.captureScreenshot")
            png_bytes = base64.b64decode(shot["result"]["data"])
            assert png_bytes[:8] == b"\x89PNG\r\n\x1a\n"
            img = Image.open(io.BytesIO(png_bytes))
            assert img.size == (800, 600), img.size

            print(
                f"[PASS] CDP end-to-end: /json/version, /json/list, WS handshake, "
                f"Page.navigate, DOM.querySelector/All/getOuterHTML, Runtime.evaluate (JS + error), "
                f"Page.captureScreenshot ({len(png_bytes)}B {img.size[0]}x{img.size[1]} PNG)"
            )
        finally:
            ws.close()
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            proc.kill()


if __name__ == "__main__":
    run_cdp_test(sys.argv[1] if len(sys.argv) > 1 else "./assemblium")
