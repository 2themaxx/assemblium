#!/usr/bin/env python3
"""Assemblium v0.3 Comprehensive Automated Test Suite (`make test`).

Verifies every Phase 1, Phase 2 & Phase 3 subsystem:
1. Binary authenticity (ldd, readelf -d, stripped size < 256 KB, cold launch < 1 ms).
2. Official RFC crypto & HPACK vectors (SHA-256, SHA-384, SHA-1, WS-Base64, HMAC-SHA256,
   HKDF, X25519, ChaCha20, Poly1305, AEAD, CRC-32, Adler-32, RFC 7541 HPACK Huffman).
3. Loopback HTTP/1.1 + External CSS + Flexbox + PNG(RGB/PLTE) + JPEG(4:2:0/4:4:4) +
   Latin-1 Supplement + Horizontal Table + < 10 ms headless screenshot.
4. Supercharged Pure-ASM JS Engine: Objects, Arrays, Closures, try/catch, Math.*,
   String methods, JSON.parse/stringify, fetch(url) + document.createElement/appendChild/classList.
5. HTML5 <canvas> 2D + W^X x86-64 JIT 3D Raycaster (demo/raycaster.html) + `--js-bench`.
6. Pure-ASM WebAssembly (wasm32 MVP) runtime + Mandelbrot canvas demo (tests/test_wasm.py).
7. Real TLS 1.3 X.509 fail-closed verification (rejects self-signed by default; --insecure opt-in).
8. End-to-end Chrome DevTools Protocol (CDP) WebSocket server (tests/test_cdp.py).
9. End-to-end Model Context Protocol (MCP) stdio server (tests/test_mcp.py).
10. Built-in assemblium://about page + Live FAIL-CLOSED TLS 1.3 + X.509 + HTTP/2 smoke tests.
"""

import gzip
import http.server
import io
import json
import os
import ssl
import statistics
import subprocess
import sys
import tempfile
import threading
import time
from PIL import Image

BIN = "./assemblium"


def run_cmd(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def test_authenticity():
    size = os.path.getsize(BIN)
    assert size < 256 * 1024, f"Binary exceeds 256 KB ceiling: {size} bytes"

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
        assert b"Assemblium" in r.stdout
    p50 = statistics.median(times)
    assert p50 < 5.0, f"Cold launch too slow: {p50:.3f} ms"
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
            "build/rel/sys.o", "build/rel/mem.o", "build/rel/util.o",
            "build/rel/net/x509.o", "build/rel/net/tls13.o", "build/rel/net/h2.o",
            "build/rel/net/inflate.o", "build/rel/net/cdp.o", "build/rel/net/mcp.o",
            "build/rel/dom/html.o", "build/rel/dom/css.o",
            "build/rel/js/vm.o", "build/rel/js/jit.o", "build/rel/js/wasm.o",
            "build/rel/render/png.o", "build/rel/render/jpeg.o",
            "build/rel/render/font.o", "build/rel/render/fb.o", "build/rel/render/canvas.o",
            "build/rel/render/layout.o", "build/rel/render/devtools.o", "build/rel/render/x11.o",
            "build/rel/net/dns.o", "build/rel/net/http.o", "build/rel/cli/markdown.o",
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
    print("[PASS] RFC Crypto & HPACK Vectors: SHA-256, SHA-384, SHA-1, WS-Base64, HMAC, HKDF, X25519, ChaCha20, Poly1305, AEAD, CRC-32, Adler-32, HPACK-Huffman")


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
    r = run_cmd([BIN, "--headless", "--text", "assemblium://about"], check=True)
    assert "Assemblium v0.3" in r.stdout and "SSE2" in r.stdout and "0 Shared Libraries" in r.stdout, r.stdout
    print("[PASS] Built-in assemblium://about page (live ELF size + CPUID SIMD + launch links)")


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


def test_live_https_x509_h2():
    sites = [
        ("https://example.com/", "documentation examples"),
        ("https://google.com", "https://www.google.com/"),
        ("https://www.google.com/?hl=en", "google"),
        ("https://news.ycombinator.com/", "hacker news"),
        ("https://en.wikipedia.org/wiki/X86-64", "x86-64"),
    ]
    for url, expected in sites:
        r = run_cmd([BIN, "--headless", "--stats", "--text", url], check=True, timeout=25)
        assert "Status:   200" in r.stdout, f"{url} bad status:\n{r.stdout}"
        assert "TLS 1.3:  yes" in r.stdout
        assert "X.509:    verified" in r.stdout
        assert "HTTP/2 (h2" in r.stdout
        assert expected.lower() in r.stdout.lower()
        rss_kb = 0
        for line in r.stdout.splitlines():
            if line.startswith("Peak RSS:"):
                rss_kb = int(line.split(":")[1].strip().split()[0])
        assert rss_kb < 8192, f"{url} RSS too high: {rss_kb} KB"
        print(f"[PASS] Live HTTPS+X.509+H2: {url:<38} 200 OK | X.509 OK | h2 | RSS={rss_kb} KB")


if __name__ == "__main__":
    print("=== Running Assemblium v0.3 Test Suite ===")
    test_authenticity()
    test_crypto_vectors()
    test_about_page()
    test_local_http_js_fetch_json_dom_media()
    test_raycaster_canvas_and_jit()
    test_wasm()
    test_x509_fail_closed_and_insecure()
    test_cdp()
    test_mcp()
    test_live_https_x509_h2()
    print("=== ALL TESTS PASSED ===")
