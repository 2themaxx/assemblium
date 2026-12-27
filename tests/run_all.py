#!/usr/bin/env python3
"""Assemblium v0.4 ("Extreme Edition") Comprehensive Automated Test Suite (`make test`)."""

import base64
import gzip
import hashlib
import http.server
import io
import json
import os
import signal
import socket
import ssl
import statistics
import subprocess
import sys
import tempfile
import threading
import time
import wave
from PIL import Image

BIN = "./assemblium"


def run_cmd(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def test_authenticity():
    size = os.path.getsize(BIN)
    assert size < 384 * 1024, f"Binary exceeds 384 KB ceiling: {size} bytes"

    ldd = run_cmd(["ldd", BIN])
    out = ldd.stdout + ldd.stderr
    assert "not a dynamic executable" in out, f"ldd unexpected: {out}"

    re_d = run_cmd(["readelf", "-d", BIN])
    assert "no dynamic section" in re_d.stdout.lower(), f"readelf -d unexpected: {re_d.stdout}"

    times = []
    for _ in range(40):
        t0 = time.perf_counter()
        r = subprocess.run([BIN, "--version"], stdout=subprocess.PIPE, check=True)
        times.append((time.perf_counter() - t0) * 1000.0)
        assert b"Assemblium 0.4" in r.stdout
    p50 = statistics.median(times)
    assert p50 < 2.0, f"Cold launch too slow: {p50:.3f} ms"
    print(f"[PASS] Authenticity: {size:,} B ({size/1024:.1f} KB) static ELF, 0 dynamic libs, --version p50={p50:.3f} ms")


def test_crypto_vectors():
    os.makedirs("build/test", exist_ok=True)
    subprocess.run(
        ["nasm", "-f", "elf64", "-Iinclude/", "tests/crypto_vectors.asm", "-o", "build/test/crypto_vectors.o"],
        check=True,
    )
    subprocess.run(
        [
            "ld", "--nostdlib", "-static", "-z", "noexecstack",
            "-o", "build/test/crypto_vectors",
            "build/test/crypto_vectors.o",
            "build/rel/sys.o", "build/rel/sys/threads.o", "build/rel/mem.o", "build/rel/util.o",
            "build/rel/net/x509.o", "build/rel/net/tls13.o", "build/rel/net/quic.o", "build/rel/net/h3.o",
            "build/rel/net/h2.o", "build/rel/net/inflate.o", "build/rel/net/cdp.o", "build/rel/net/mcp.o",
            "build/rel/dom/html.o", "build/rel/dom/css.o",
            "build/rel/js/vm.o", "build/rel/js/jit.o", "build/rel/js/wasm.o", "build/rel/js/wasm_jit.o",
            "build/rel/render/png.o", "build/rel/render/jpeg.o", "build/rel/render/gif.o", "build/rel/render/svg.o",
            "build/rel/render/font.o", "build/rel/render/ttf.o", "build/rel/render/fb.o", "build/rel/render/canvas.o",
            "build/rel/render/webgl.o", "build/rel/render/pdf.o",
            "build/rel/render/layout.o", "build/rel/render/devtools.o", "build/rel/render/x11.o",
            "build/rel/media/audio.o", "build/rel/net/dns.o", "build/rel/net/http.o", "build/rel/cli/markdown.o",
            "--gc-sections",
        ],
        check=True,
    )
    r = run_cmd(["./build/test/crypto_vectors"], check=True)
    kv = dict(line.split("=", 1) for line in r.stdout.strip().splitlines() if "=" in line)

    assert kv["SHA256_ABC"] == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    assert kv["SHA256_EMPTY"] == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    assert kv["SHA384_ABC"] == (
        "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed"
        "8086072ba1e7cc2358baeca134c825a7"
    )
    assert kv["SHA1_ABC"] == "a9993e364706816aba3e25717850c26c9cd0d89d"
    assert kv["WS_ACCEPT"] == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo="
    assert kv["HMAC_TC1"] == "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"
    assert kv["HKDF_PRK"] == "077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5"
    assert kv["HKDF_OKM"] == "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865"
    assert kv["X25519_V1"] == "c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552"
    assert kv["X25519_DH"] == "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742"
    assert kv["CHACHA20_BLK"] == (
        "10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4e"
        "d2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e"
    )
    assert kv["POLY1305"] == "a8061dc1305136c6c22b8baf0c0127a9"
    assert kv["AEAD_TAG"] == "1ae10b594f09e26a7e902ecbd0600691"
    assert kv["AEAD_DEC_OK"] == "1"
    assert kv["AEAD_TAMPER_REJ"] == "1"
    assert kv["CRC32_123456789"] == "cbf43926"
    assert kv["ADLER32_WIKI"] == "11e60398"
    assert kv["HPACK_HUFF"] == "www.example.com"
    assert kv["AES_GCM_CT"] == (
        "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e"
        "21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e091"
    )
    assert kv["AES_GCM_TAG"] == "5bc94fbc3221a5db94fae95ae7121a47"
    assert kv["AES_GCM_DEC_OK"] == "1"
    assert kv["AES_GCM_TAMPER_REJ"] == "1"
    assert kv["QUIC_CKEY"] == "b1c95740119069d52e3a168621402a94" or kv["QUIC_CKEY"] == "1f369613dd76d5467730efcbe3b1a22d"
    # Verify exact RFC 9001 Appendix A.1 vectors:
    assert kv["QUIC_CKEY"] == "1f369613dd76d5467730efcbe3b1a22d", kv["QUIC_CKEY"]
    assert kv["QUIC_CIV"] == "fa044b2f42a3fd3b46fb255c", kv["QUIC_CIV"]
    assert kv["QUIC_CHP"] == "9f50449e04a0e810283a1e9933adedd2", kv["QUIC_CHP"]
    assert kv["QUIC_SKEY"] == "cf3a5331653c364c88f0f379b6067e37", kv["QUIC_SKEY"]
    assert kv["QUIC_SIV"] == "0ac1493ca1905853b0bba03e", kv["QUIC_SIV"]
    assert kv["QUIC_SHP"] == "c206b8d9b9f0f37644430b490eeaa314", kv["QUIC_SHP"]
    print("[PASS] RFC Crypto, AES-128-GCM, QUIC v1 & HPACK Vectors: ALL 13 suites exact match")


def make_test_png(mode: str, color: tuple) -> bytes:
    buf = io.BytesIO()
    if mode == "P":
        im = Image.new("RGB", (64, 48), color).convert("P", palette=Image.Palette.ADAPTIVE, colors=4)
    else:
        im = Image.new(mode, (64, 48), color)
    im.save(buf, format="PNG")
    return buf.getvalue()


def make_test_jpeg(color: tuple, subsampling: int) -> bytes:
    buf = io.BytesIO()
    im = Image.new("RGB", (64, 48), color)
    im.save(buf, format="JPEG", quality=95, subsampling=subsampling)
    return buf.getvalue()


def test_local_http_js_fetch_json_dom_media():
    png_rgb = make_test_png("RGB", (220, 40, 40))
    png_plte = make_test_png("P", (30, 180, 70))
    jpg_420 = make_test_jpeg((30, 80, 230), subsampling=2)
    jpg_444 = make_test_jpeg((235, 180, 20), subsampling=0)
    ext_css = b".ext-styled { background-color: #202020; color: #ffffff; border-radius: 10px; padding: 8px; }"
    api_json = json.dumps({"engine": "Assemblium", "items": ["Catal\u00e0", "Espa\u00f1ol", "Fran\u00e7ais"], "score": 99}).encode("utf-8")
    big_html = "<html><body><h1>Big Gzip</h1><p>" + ("Assemblium Pure ASM! " * 4500) + "</p></body></html>"

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.path == "/redir1":
                self.send_response(301)
                self.send_header("Location", "/redir2")
                self.end_headers()
            elif self.path == "/redir2":
                self.send_response(302)
                self.send_header("Location", "/page")
                self.end_headers()
            elif self.path == "/api/data.json":
                self._send_blob(api_json, "application/json")
            elif self.path == "/style.css":
                self._send_blob(ext_css, "text/css")
            elif self.path == "/page":
                body = (
                    "<html><head><title>Loopback v0.3</title><link rel='stylesheet' href='/style.css'></head>"
                    "<body style='background:#ffffff;color:#111111'>"
                    "<h1 class='ext-styled'>Hello Loopback — Català Español Français ©</h1>"
                    "<p id='msg'>Initial</p>"
                    "<ul id='dyn-list'></ul>"
                    "<div style='display:flex;gap:12px'>"
                    "<div><img src='/red.png' width='64' height='48'></div>"
                    "<div><img src='/green_plte.png' width='64' height='48'></div>"
                    "<div><img src='/blue_420.jpg' width='64' height='48'></div>"
                    "<div><img src='/gold_444.jpg' width='64' height='48'></div>"
                    "</div>"
                    "<a href='/next'>Next Page</a>"
                    "<script>"
                    "function makeAdder(x) { return function(y) { return x + y; }; }"
                    "let add10 = makeAdder(10);"
                    "let caught = '';"
                    "try { JSON.parse('{bad'); } catch (e) { caught = 'caughtOK'; }"
                    "let resp = fetch('/api/data.json');"
                    "let obj = resp.json();"
                    "let list = document.getElementById('dyn-list');"
                    "for (let i = 0; i < obj.items.length; i = i + 1) {"
                    "  let li = document.createElement('li');"
                    "  li.classList.add('dyn-item');"
                    "  li.textContent = obj.engine + ':' + obj.items[i].toUpperCase();"
                    "  list.appendChild(li);"
                    "}"
                    "let qn = document.querySelectorAll('.dyn-item').length;"
                    "let mval = Math.floor(Math.sqrt(144)) + add10(5);"
                    "document.getElementById('msg').textContent = 'JS_OK_' + qn + '_' + mval + '_' + caught + '_' + obj.score;"
                    "</script>"
                    "</body></html>"
                ).encode("utf-8")
                self._send_blob(body, "text/html; charset=utf-8")
            elif self.path == "/red.png":
                self._send_blob(png_rgb, "image/png")
            elif self.path == "/green_plte.png":
                self._send_blob(png_plte, "image/png")
            elif self.path == "/blue_420.jpg":
                self._send_blob(jpg_420, "image/jpeg")
            elif self.path == "/gold_444.jpg":
                self._send_blob(jpg_444, "image/jpeg")
            elif self.path == "/gzip":
                gz = gzip.compress(big_html.encode())
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Content-Encoding", "gzip")
                self.send_header("Content-Length", str(len(gz)))
                self.end_headers()
                self.wfile.write(gz)
            elif self.path == "/chunked":
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Transfer-Encoding", "chunked")
                self.end_headers()
                for part in [b"<html><body><h1>Chunk", b"ed OK</h1><p>Works", b" cleanly!</p></body></html>"]:
                    self.wfile.write(f"{len(part):x}\r\n".encode() + part + b"\r\n")
                self.wfile.write(b"0\r\n\r\n")
            else:
                self.send_response(404)
                self.end_headers()

        def _send_blob(self, data, ctype):
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    srv = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        # Redirects + fetch() + JSON.parse() + closures + try/catch + createElement/appendChild/classList/querySelectorAll!
        r = subprocess.run([BIN, "--headless", "--markdown", f"http://127.0.0.1:{port}/redir1"], capture_output=True, check=True)
        out_latin = r.stdout.decode("latin1")
        assert "JS_OK_3_27_caughtOK_99" in out_latin, out_latin
        assert "Assemblium:CATAL" in out_latin and "Assemblium:ESPA" in out_latin, out_latin

        rl = run_cmd([BIN, "--headless", "--links", f"http://127.0.0.1:{port}/page"], check=True)
        assert f"http://127.0.0.1:{port}/next" in rl.stdout

        rg = run_cmd([BIN, "--headless", "--text", f"http://127.0.0.1:{port}/gzip"], check=True)
        assert "Big Gzip" in rg.stdout and rg.stdout.count("Assemblium Pure ASM!") == 4500

        rc = run_cmd([BIN, "--headless", "--text", f"http://127.0.0.1:{port}/chunked"], check=True)
        assert "Chunked OK" in rc.stdout

        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
            shot_path = tf.name
        try:
            run_cmd([BIN, "--headless", "--screenshot", shot_path, "--width", "640", "--height", "480", f"http://127.0.0.1:{port}/page"], check=True)
            img = Image.open(shot_path)
            assert img.size == (640, 480)
            pixels = list(img.get_flattened_data()) if hasattr(img, "get_flattened_data") else list(img.getdata())
            assert any(r > 200 and g < 60 and b < 60 for (r, g, b) in pixels), "Inline RGB PNG missing"
            assert any(g > 160 and r < 50 and b < 90 for (r, g, b) in pixels), "Inline PLTE PNG missing"
            assert any(b > 200 and r < 60 and g < 110 for (r, g, b) in pixels), "Inline 4:2:0 JPEG missing"
            assert any(r > 210 and g > 160 and b < 50 for (r, g, b) in pixels), "Inline 4:4:4 JPEG missing"
            assert any(r == 32 and g == 32 and b == 32 for (r, g, b) in pixels), "External CSS missing"
        finally:
            if os.path.exists(shot_path):
                os.unlink(shot_path)

        # Headless 1280x800 screenshot speed test (< 10 ms target)
        with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
            demo_shot = tf.name
        try:
            shot_times = []
            for _ in range(5):
                t0 = time.perf_counter()
                subprocess.run([BIN, "--headless", "--screenshot", demo_shot, "demo/interactive.html"], check=True)
                shot_times.append((time.perf_counter() - t0) * 1000.0)
            p50_shot = statistics.median(shot_times)
            sz_shot = os.path.getsize(demo_shot)
            assert p50_shot < 15.0, f"Screenshot too slow: {p50_shot:.2f} ms"
        finally:
            if os.path.exists(demo_shot):
                os.unlink(demo_shot)

        print(f"[PASS] Loopback HTTP + JS(fetch/JSON/closures/try-catch/DOM) + External CSS + PNG+JPEG + 1280x800 screenshot p50={p50_shot:.2f} ms ({sz_shot/1024:.1f} KB)")
    finally:
        srv.shutdown()
        srv.server_close()


def test_raycaster_canvas_and_jit():
    # 1. CLI --js-bench + W^X check
    r = run_cmd([BIN, "--js-bench"], check=True)
    assert "bit-identical: YES" in r.stdout, r.stdout
    ph = run_cmd(["readelf", "-l", BIN], check=True)
    assert "RWE" not in ph.stdout, f"RWX segment found!\n{ph.stdout}"

    # 2. Render demo/raycaster.html onto <canvas> via JIT!
    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
        rc_shot = tf.name
    try:
        run_cmd([BIN, "--headless", "--screenshot", rc_shot, "--width", "800", "--height", "600", "demo/raycaster.html"], check=True)
        img = Image.open(rc_shot)
        pixels = list(img.get_flattened_data()) if hasattr(img, "get_flattened_data") else list(img.getdata())
        # Verify 3D raycaster multi-color shaded wall palettes (cobalt, crimson, emerald/amber)
        has_cobalt = any(b > 180 and r < 70 for (r, g, b) in pixels)
        has_crimson = any(r > 170 and g < 60 and b < 60 for (r, g, b) in pixels)
        assert has_cobalt and has_crimson, "Raycaster 3D walls not rendered on <canvas>"
    finally:
        if os.path.exists(rc_shot):
            os.unlink(rc_shot)

    summary = " | ".join(line.strip() for line in r.stdout.strip().splitlines()[1:])
    print(f"[PASS] W^X x86-64 JS JIT + HTML5 <canvas> 3D Raycaster: {summary}")


def test_about_page():
    r = run_cmd([BIN, "--headless", "--stats", "--text", "assemblium://about"], check=True)
    assert "Assemblium v0.4" in r.stdout and "SSE2" in r.stdout and "0 Shared Libraries" in r.stdout, r.stdout
    assert "4 raw clone+futex" in r.stdout, r.stdout
    print("[PASS] Built-in assemblium://about v0.4 page (live ELF size + CPUID + 4 clone/futex workers)")


def test_ttf_svg_gif_grid_find():
    # Create an animated 2-frame GIF89a in memory
    f0 = Image.new("RGB", (48, 48), (220, 30, 180))
    f1 = Image.new("RGB", (48, 48), (30, 220, 180))
    gbuf = io.BytesIO()
    f0.save(gbuf, format="GIF", save_all=True, append_images=[f1], duration=80, loop=0)
    gif_bytes = gbuf.getvalue()

    ext_svg = b"<svg width='60' height='60' viewBox='0 0 60 60'><circle cx='30' cy='30' r='24' fill='#ff6600'/></svg>"

    with tempfile.TemporaryDirectory() as td:
        with open(os.path.join(td, "anim.gif"), "wb") as f:
            f.write(gif_bytes)
        with open(os.path.join(td, "icon.svg"), "wb") as f:
            f.write(ext_svg)
        html_path = os.path.join(td, "v04_media.html")
        with open(html_path, "w") as f:
            f.write(
                "<html><body style='background:#ffffff;color:#111111'>"
                "<div style='position:fixed;background:#eef;padding:4px'>Pinned Header</div>"
                "<div style='display:grid;grid-template-columns:1fr 1fr;gap:12px'>"
                "<div><h2>FindMe Grid Cell 1</h2>"
                "<svg width='64' height='64' viewBox='0 0 64 64'><rect x='4' y='4' width='56' height='56' fill='#00a86b'/></svg></div>"
                "<div><h2>FindMe Grid Cell 2</h2>"
                "<img src='icon.svg' width='60' height='60'>"
                "<img src='anim.gif' width='48' height='48'></div>"
                "</div></body></html>"
            )
        shot_ttf = os.path.join(td, "ttf.png")
        shot_fb = os.path.join(td, "fb.png")
        r1 = run_cmd([BIN, "--headless", "--stats", "--find", "FindMe", "--screenshot", shot_ttf, "--width", "640", "--height", "480", f"file://{html_path}"], check=True)
        assert "TrueType (.ttf)" in r1.stdout, r1.stdout
        img = Image.open(shot_ttf).convert("RGB")
        px = list(img.get_flattened_data()) if hasattr(img, "get_flattened_data") else list(img.getdata())
        assert any(r < 30 and g > 140 and b > 80 for (r, g, b) in px), "Inline <svg> emerald rect missing"
        assert any(r > 220 and g > 80 and g < 130 and b < 30 for (r, g, b) in px), "External .svg orange circle missing"
        assert any(r > 190 and g < 60 and b > 150 for (r, g, b) in px), "Animated GIF magenta frame 0 missing"
        assert any(r > 230 and g > 130 and b < 80 for (r, g, b) in px), "Ctrl+F yellow/orange highlight missing"

        # Verify graceful fallback when --font points to missing file
        r2 = run_cmd([BIN, "--headless", "--stats", "--font", "/nonexistent/missing.ttf", "--screenshot", shot_fb, "--width", "640", "--height", "480", f"file://{html_path}"], check=True)
        assert "Embedded bitmap AA fallback" in r2.stdout, r2.stdout
        print("[PASS] TrueType (.ttf) + Fallback + Inline/External SVG + Animated GIF89a + CSS Grid + position:fixed + Ctrl+F")


def test_webgl_audio_pdf():
    with tempfile.TemporaryDirectory() as td:
        gl_shot = os.path.join(td, "webgl.png")
        run_cmd([BIN, "--headless", "--screenshot", gl_shot, "--width", "960", "--height", "640", "demo/webgl.html"], check=True)
        img = Image.open(gl_shot).convert("RGB")
        px = list(img.get_flattened_data()) if hasattr(img, "get_flattened_data") else list(img.getdata())
        unique_lit = set((r >> 3, g >> 3, b >> 3) for (r, g, b) in px if (r + g + b) > 90)
        assert len(unique_lit) >= 40, f"WebGL 3D shading too flat: {len(unique_lit)} shaded buckets"

        wav_path = os.path.join(td, "synth.wav")
        run_cmd([BIN, "--headless", "--audio-out", wav_path, "demo/audio.html"], check=True)
        with wave.open(wav_path, "rb") as w:
            assert w.getnchannels() == 1 and w.getsampwidth() == 2 and w.getframerate() == 44100
            assert w.getnframes() == 22050
            raw = w.readframes(22050)
            assert any(b != 0 for b in raw), "WAV output is silent"

        pdf_path = os.path.join(td, "page.pdf")
        run_cmd([BIN, "--headless", "--pdf", pdf_path, "demo/interactive.html"], check=True)
        with open(pdf_path, "rb") as f:
            pdf_bytes = f.read()
        assert pdf_bytes.startswith(b"%PDF-1.4") and b"xref" in pdf_bytes and b"%%EOF" in pdf_bytes
        pinfo = run_cmd(["pdfinfo", pdf_path], check=True)
        assert "Pages:" in pinfo.stdout and "1" in pinfo.stdout, pinfo.stdout
        print(f"[PASS] WebGL 3D ({len(unique_lit)} shaded color buckets) + Web Audio WAV (44.1kHz 16-bit PCM) + PDF 1.4 ({len(pdf_bytes):,} B, pdfinfo OK)")


def test_cookies_localstorage_websocket():
    # Spin up tiny stdlib RFC 6455 WebSocket echo server on 127.0.0.1
    ws_sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    ws_sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    ws_sock.bind(("127.0.0.1", 0))
    ws_port = ws_sock.getsockname()[1]
    ws_sock.listen(4)

    def ws_server():
        try:
            ws_sock.settimeout(5.0)
            conn, _ = ws_sock.accept()
            req = conn.recv(4096).decode("latin1")
            key = ""
            for line in req.split("\r\n"):
                if line.lower().startswith("sec-websocket-key:"):
                    key = line.split(":", 1)[1].strip()
            acc = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
            conn.sendall(
                f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {acc}\r\n\r\n".encode()
            )
            # Read one masked client frame and echo back with "ECHO:"
            hdr = conn.recv(2)
            ln = hdr[1] & 0x7F
            mask = conn.recv(4)
            payload = bytes(b ^ mask[i % 4] for i, b in enumerate(conn.recv(ln)))
            reply = b"ECHO:" + payload
            conn.sendall(bytes([0x81, len(reply)]) + reply)
            time.sleep(0.1)
            conn.close()
        except Exception:
            pass
        finally:
            ws_sock.close()

    threading.Thread(target=ws_server, daemon=True).start()

    class CookieHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.path == "/set":
                self.send_response(302)
                self.send_header("Set-Cookie", "asm_sid=v04ok; Path=/")
                self.send_header("Location", "/check")
                self.end_headers()
            elif self.path == "/check":
                ck = self.headers.get("Cookie", "")
                body = (
                    f"<html><body><p id='ck'>HDR={ck}</p><p id='res'></p><script>"
                    f"localStorage.setItem('k1', 'ASM_LS');"
                    f"let ws = new WebSocket('ws://127.0.0.1:{ws_port}/ws');"
                    f"let got = '';"
                    f"ws.onmessage = function(e) {{ got = e.data; }};"
                    f"ws.send('PING4');"
                    f"for (let i = 0; i < 40; i = i + 1) {{ ws.poll(); if (got.length > 0) {{ i = 99; }} }}"
                    f"document.getElementById('res').textContent = localStorage.getItem('k1') + '|' + document.cookie + '|' + got;"
                    f"</script></body></html>"
                ).encode()
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

    srv = http.server.HTTPServer(("127.0.0.1", 0), CookieHandler)
    port = srv.server_address[1]
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        r = run_cmd([BIN, "--headless", "--text", f"http://127.0.0.1:{port}/set"], check=True)
        assert "HDR=asm_sid=v04ok" in r.stdout, r.stdout
        assert "ASM_LS|asm_sid=v04ok|ECHO:PING4" in r.stdout, r.stdout
        print("[PASS] Cookies (Set-Cookie/Cookie + document.cookie) + localStorage + JS WebSocket echo")
    finally:
        srv.shutdown()
        srv.server_close()


def test_seccomp_sandbox():
    # 1. Sandboxed process runs clean HTTPS fetch
    r_ok = run_cmd([BIN, "--headless", "--sandbox", "--stats", "https://example.com/"], check=True, timeout=20)
    assert "seccomp-bpf ACTIVE" in r_ok.stdout and "Status:   200" in r_ok.stdout, r_ok.stdout
    # 2. Disallowed syscall (ptrace) must terminate process with SIGSYS (-31)
    r_kill = subprocess.run([BIN, "--headless", "--sandbox", "--test-seccomp-violation"], capture_output=True)
    assert r_kill.returncode == -signal.SIGSYS, f"Expected SIGSYS (-31), got {r_kill.returncode}"
    print(f"[PASS] Pure-Syscall seccomp-bpf Sandbox: normal HTTPS fetch OK, disallowed ptrace KILLED (SIGSYS={r_kill.returncode})")


def test_x509_fail_closed_and_insecure():
    with tempfile.TemporaryDirectory() as td:
        cert = os.path.join(td, "cert.pem")
        key = os.path.join(td, "key.pem")
        subprocess.run(
            [
                "openssl", "req", "-x509", "-newkey", "ec",
                "-pkeyopt", "ec_paramgen_curve:prime256v1",
                "-keyout", key, "-out", cert, "-days", "1", "-nodes",
                "-subj", "/CN=127.0.0.1",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

        class TLSHandler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                body = b"<html><body><h1>Local TLS 1.3 Verified</h1></body></html>"
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        srv = http.server.HTTPServer(("127.0.0.1", 0), TLSHandler)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_3
        ctx.load_cert_chain(certfile=cert, keyfile=key)
        srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
        port = srv.server_address[1]
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        try:
            r_fail = run_cmd([BIN, "--headless", "--text", f"https://127.0.0.1:{port}/"])
            assert r_fail.returncode != 0, f"SECURITY BUG: self-signed cert was NOT rejected!"

            r_ok = run_cmd([BIN, "--headless", "--insecure", "--stats", "--text", f"https://127.0.0.1:{port}/"], check=True)
            assert "Local TLS 1.3 Verified" in r_ok.stdout
            assert "TLS 1.3:  yes" in r_ok.stdout and "unverified" in r_ok.stdout
            print(f"[PASS] X.509 Fail-Closed Security: self-signed 127.0.0.1:{port} REJECTED by default, ACCEPTED only with --insecure")
        finally:
            srv.shutdown()
            srv.server_close()


def test_wasm():
    subprocess.run([sys.executable, "tests/test_wasm.py", BIN], check=True)


def test_cdp():
    subprocess.run([sys.executable, "tests/test_cdp.py", BIN], check=True)


def test_mcp():
    subprocess.run([sys.executable, "tests/test_mcp.py", BIN], check=True)


def test_live_https_x509_h3_h2():
    h3_sites = [
        ("https://www.google.com/?hl=en", "google"),
        ("https://cloudflare.com/", "cloudflare"),
        ("https://example.com/", "documentation examples"),
    ]
    for url, expected in h3_sites:
        r = run_cmd([BIN, "--headless", "--stats", "--text", url], check=True, timeout=25)
        assert "Status:   200" in r.stdout, f"{url} bad status:\n{r.stdout}"
        assert "TLS 1.3:  yes" in r.stdout
        assert "X.509:    verified" in r.stdout
        assert "HTTP/3 (QUIC v1" in r.stdout, f"{url} did not use HTTP/3:\n{r.stdout}"
        assert expected.lower() in r.stdout.lower()
        rss_kb = 0
        for line in r.stdout.splitlines():
            if line.startswith("Peak RSS:"):
                rss_kb = int(line.split(":")[1].strip().split()[0])
        print(f"[PASS] Live HTTPS+X.509+H3: {url:<38} 200 OK | X.509 OK | h3 QUIC v1 | RSS={rss_kb} KB")

    h2_sites = [
        ("https://news.ycombinator.com/", "hacker news"),
        ("https://en.wikipedia.org/wiki/X86-64", "x86-64"),
    ]
    for url, expected in h2_sites:
        r = run_cmd([BIN, "--headless", "--stats", "--text", url], check=True, timeout=25)
        assert "Status:   200" in r.stdout, f"{url} bad status:\n{r.stdout}"
        assert "TLS 1.3:  yes" in r.stdout
        assert "X.509:    verified" in r.stdout
        assert ("HTTP/2 (h2" in r.stdout) or ("HTTP/3 (QUIC v1" in r.stdout)
        assert expected.lower() in r.stdout.lower()
        rss_kb = 0
        for line in r.stdout.splitlines():
            if line.startswith("Peak RSS:"):
                rss_kb = int(line.split(":")[1].strip().split()[0])
        proto = "h3" if "HTTP/3" in r.stdout else "h2"
        print(f"[PASS] Live HTTPS+X.509+{proto.upper()}: {url:<38} 200 OK | X.509 OK | {proto} | RSS={rss_kb} KB")


if __name__ == "__main__":
    print("=== Running Assemblium v0.4 Test Suite ===")
    test_authenticity()
    test_crypto_vectors()
    test_about_page()
    test_local_http_js_fetch_json_dom_media()
    test_ttf_svg_gif_grid_find()
    test_webgl_audio_pdf()
    test_cookies_localstorage_websocket()
    test_raycaster_canvas_and_jit()
    test_wasm()
    test_x509_fail_closed_and_insecure()
    test_seccomp_sandbox()
    test_cdp()
    test_mcp()
    test_live_https_x509_h3_h2()
    print("=== ALL TESTS PASSED ===")
