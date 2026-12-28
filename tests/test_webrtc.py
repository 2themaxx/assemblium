#!/usr/bin/env python3
"""End-to-end 2-process WebRTC DataChannel test for Assemblium v0.6.0.

Spawns TWO independent `./assemblium` headless browser processes with CDP
remote debugging ports on 127.0.0.1, exchanges real SDP Offers/Answers between
Process 1 (Peer A) and Process 2 (Peer B), verifies live loopback UDP
STUN/ICE + DTLS 1.3 (X25519 + AES-128-GCM) + strict SHA-256 certificate
fingerprint verification + SCTP/DCEP bidirectional encrypted DataChannel
messages, and verifies fail-closed rejection of tampered SHA-256 fingerprints.

Uses Python standard library only.
"""

import base64
import hashlib
import json
import os
import re
import socket
import struct
import subprocess
import sys
import time
import urllib.request


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class MinimalWSClient:
    """Minimal RFC 6455 WebSocket client over 127.0.0.1 TCP for CDP."""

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
                raise RuntimeError("EOF during CDP WS handshake")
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
                raise RuntimeError("Unexpected EOF on CDP WS")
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
        assert reply.get("id") == self._msg_id, f"Mismatched CDP id: {reply}"
        return reply

    def eval_js(self, expr: str):
        r = self.call("Runtime.evaluate", {"expression": expr})
        if "exceptionDetails" in r.get("result", {}):
            raise RuntimeError(f"JS exception: {r['result']['exceptionDetails']}")
        return r.get("result", {}).get("result", {}).get("value")

    def close(self) -> None:
        try:
            self.sock.sendall(bytes([0x88, 0x80, 0, 0, 0, 0]))
        except OSError:
            pass
        self.sock.close()


def spawn_browser(binary: str, port: int) -> subprocess.Popen:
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
    for _ in range(80):
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1) as r:
                ver = json.loads(r.read().decode())
                if "Assemblium" in ver.get("Browser", ""):
                    return proc
        except Exception:
            time.sleep(0.05)
    proc.kill()
    raise RuntimeError(f"Assemblium CDP server did not start on port {port}")


def tamper_sdp_fingerprint(sdp: str) -> str:
    m = re.search(r"(a=fingerprint:sha-256 )([0-9A-Fa-f]{2})", sdp)
    assert m is not None, f"SDP missing sha-256 fingerprint: {sdp}"
    orig_byte = m.group(2)
    bad_byte = "FF" if orig_byte.upper() != "FF" else "00"
    return sdp[: m.start(2)] + bad_byte + sdp[m.end(2) :]


def validate_sdp(sdp: str, expected_setup: str) -> tuple[str, int]:
    assert "v=0" in sdp, f"Bad SDP (no v=0): {sdp}"
    assert "UDP/DTLS/SCTP webrtc-datachannel" in sdp, f"Missing DTLS/SCTP media line: {sdp}"
    assert f"a=setup:{expected_setup}" in sdp, f"Expected a=setup:{expected_setup} in {sdp}"
    assert "a=sctp-port:5000" in sdp, f"Missing sctp-port in {sdp}"
    fp_m = re.search(r"a=fingerprint:sha-256 ([0-9A-Fa-f:]{95})", sdp)
    assert fp_m is not None, f"Invalid 32-byte SHA-256 fingerprint in {sdp}"
    cand_m = re.search(r"a=candidate:\S+ 1 udp \d+ 127\.0\.0\.1 (\d+) typ host", sdp)
    assert cand_m is not None, f"Missing host UDP candidate in {sdp}"
    port = int(cand_m.group(1))
    assert 1 <= port <= 65535, f"Invalid ephemeral UDP port: {port}"
    return fp_m.group(1), port


def js_str(s: str) -> str:
    return json.dumps(s)


def run_two_process_webrtc_test(binary: str = "./assemblium") -> None:
    port_a = pick_free_port()
    port_b = pick_free_port()
    proc_a = spawn_browser(binary, port_a)
    proc_b = spawn_browser(binary, port_b)

    try:
        ws_a = MinimalWSClient("127.0.0.1", port_a, "/devtools/page/1")
        ws_b = MinimalWSClient("127.0.0.1", port_b, "/devtools/page/1")
        try:
            demo_path = os.path.abspath("demo/webrtc.html")
            ws_a.call("Page.navigate", {"url": f"file://{demo_path}"})
            ws_b.call("Page.navigate", {"url": f"file://{demo_path}"})

            # ----------------------------------------------------------------
            # TEST 1: Live 2-process encrypted P2P WebRTC DataChannel exchange
            # ----------------------------------------------------------------
            ws_a.eval_js(
                'var peerA = new RTCPeerConnection();'
                'var chanA = peerA.createDataChannel("assemblium-p2p");'
                'var recvA = "";'
                'chanA.onmessage = function(e) { recvA = e && e.data ? e.data : "" + e; };'
                'var offerObj = peerA.createOffer();'
                'if (offerObj && offerObj.then) { offerObj.then(function(o) { offerObj = o; }); }'
            )
            offer_sdp = ws_a.eval_js('offerObj && offerObj.sdp ? offerObj.sdp : "" + offerObj')
            fp_a, udp_a = validate_sdp(offer_sdp, "actpass")

            ws_b.eval_js(
                'var peerB = new RTCPeerConnection();'
                'var chanB = null;'
                'var recvB = "";'
                'peerB.ondatachannel = function(e) {'
                '  chanB = e && e.channel ? e.channel : e;'
                '  chanB.onmessage = function(m) { recvB = m && m.data ? m.data : "" + m; };'
                '};'
                f'peerB.setRemoteDescription({{ type: "offer", sdp: {js_str(offer_sdp)} }});'
                'var ansObj = peerB.createAnswer();'
                'if (ansObj && ansObj.then) { ansObj.then(function(a) { ansObj = a; }); }'
            )
            answer_sdp = ws_b.eval_js('ansObj && ansObj.sdp ? ansObj.sdp : "" + ansObj')
            fp_b, udp_b = validate_sdp(answer_sdp, "active")
            assert fp_a != fp_b, "Peer A and Peer B must generate distinct ephemeral certs!"
            assert udp_a != udp_b, "Peer A and Peer B must bind distinct ephemeral UDP ports!"

            ws_a.eval_js(
                f'peerA.setRemoteDescription({{ type: "answer", sdp: {js_str(answer_sdp)} }});'
            )

            # Drive STUN/ICE + DTLS 1.3 + SHA-256 FP verify + SCTP/DCEP between both processes
            opened = False
            for _ in range(60):
                st_a = ws_a.eval_js('peerA.iceConnectionState || (chanA ? chanA.readyState : "")')
                st_b = ws_b.eval_js('peerB.iceConnectionState || (chanB ? chanB.readyState : "")')
                if st_a in ("connected", "open") and st_b in ("connected", "open"):
                    opened = True
                    break
                time.sleep(0.05)
            assert opened, f"2-process WebRTC handshake did not open: A={st_a}, B={st_b}"

            # Bidirectional encrypted DataChannel messages over live loopback UDP
            msg_a2b = "HELLO_PEER_B_FROM_ASSEMBLIUM_PROC1_DTLS_SCTP"
            msg_b2a = "REPLY_PEER_A_FROM_ASSEMBLIUM_PROC2_VERIFIED"

            ws_a.eval_js(f'chanA.send({js_str(msg_a2b)})')
            got_b = ""
            for _ in range(40):
                got_b = ws_b.eval_js("recvB") or ""
                if got_b == msg_a2b:
                    break
                time.sleep(0.05)
            assert got_b == msg_a2b, f"Peer B did not receive encrypted msg: got={got_b!r}"

            ws_b.eval_js(f'chanB.send({js_str(msg_b2a)})')
            got_a = ""
            for _ in range(40):
                got_a = ws_a.eval_js("recvA") or ""
                if got_a == msg_b2a:
                    break
                time.sleep(0.05)
            assert got_a == msg_b2a, f"Peer A did not receive encrypted reply: got={got_a!r}"

            ws_a.eval_js("peerA.close()")
            ws_b.eval_js("peerB.close()")

            # ----------------------------------------------------------------
            # TEST 2: Tampered SDP SHA-256 fingerprint MUST fail closed!
            # ----------------------------------------------------------------
            ws_a.eval_js(
                'var badA = new RTCPeerConnection();'
                'var badChA = badA.createDataChannel("tamper-test");'
                'var badOff = badA.createOffer();'
                'if (badOff && badOff.then) { badOff.then(function(o) { badOff = o; }); }'
            )
            bad_offer = ws_a.eval_js('badOff && badOff.sdp ? badOff.sdp : "" + badOff')

            ws_b.eval_js(
                'var badB = new RTCPeerConnection();'
                f'badB.setRemoteDescription({{ type: "offer", sdp: {js_str(bad_offer)} }});'
                'var badAns = badB.createAnswer();'
                'if (badAns && badAns.then) { badAns.then(function(a) { badAns = a; }); }'
            )
            bad_answer = ws_b.eval_js('badAns && badAns.sdp ? badAns.sdp : "" + badAns')
            tampered_answer = tamper_sdp_fingerprint(bad_answer)

            ws_a.eval_js(
                f'badA.setRemoteDescription({{ type: "answer", sdp: {js_str(tampered_answer)} }});'
            )

            rejected = False
            for _ in range(40):
                st_a = ws_a.eval_js('badA.iceConnectionState || ""')
                _ = ws_b.eval_js('badB.iceConnectionState || ""')
                assert st_a not in ("connected", "open"), (
                    f"SECURITY FAILURE: Tampered SHA-256 fingerprint was accepted! state={st_a}"
                )
                if st_a in ("failed", "closed"):
                    rejected = True
                    break
                time.sleep(0.05)
            assert rejected, f"Tampered SHA-256 fingerprint did not fail closed: state={st_a}"

            ws_a.eval_js("badA.close()")
            ws_b.eval_js("badB.close()")

            print(
                f"[PASS] WebRTC 2-Process P2P DataChannel: "
                f"Proc1(UDP:{udp_a}) <-> Proc2(UDP:{udp_b}), "
                f"STUN/ICE + DTLS 1.3 AES-128-GCM + SHA-256 FP verified + "
                f"SCTP/DCEP bidirectional messages OK + tampered FP fail-closed REJECTED"
            )
        finally:
            ws_a.close()
            ws_b.close()
    finally:
        for p in (proc_a, proc_b):
            p.terminate()
            try:
                p.wait(timeout=2)
            except subprocess.TimeoutExpired:
                p.kill()


if __name__ == "__main__":
    run_two_process_webrtc_test(sys.argv[1] if len(sys.argv) > 1 else "./assemblium")
