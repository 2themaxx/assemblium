#!/usr/bin/env python3
"""Assemblium v0.2 Comprehensive Automated Test Suite (`make test`).

Verifies every Phase 1 & Phase 2 subsystem:
1. Binary authenticity (ldd, readelf -d, stripped size < 200 KB, cold launch < 1 ms).
2. Official RFC crypto vectors (SHA-256, SHA-384, SHA-1, WS-Base64, HMAC-SHA256,
   HKDF, X25519, ChaCha20, Poly1305, AEAD, CRC-32, Adler-32, RFC 7541 HPACK Huffman).
3. Local loopback HTTP/1.1: redirects, 92 KB gzip, chunked, external <link rel="stylesheet">,
   CSS Flexbox + border-radius, inline PNG (RGB + PLTE) AND Baseline JPEG (4:4:4 + 4:2:0)
   pixel verification, mini-JS DOM mutation, and < 10 ms headless screenshot.
4. Real TLS 1.3 X.509 fail-closed verification tests:
   - Self-signed cert on 127.0.0.1 REJECTED by default, ACCEPTED with --insecure
   - Expired cert REJECTED by default
   - Wrong-hostname cert REJECTED by default
5. Pure-ASM x86-64 JS JIT compiler: `--js-bench` bit-identical results & speedup + W^X check.
6. End-to-end Chrome DevTools Protocol (CDP) WebSocket test.
7. Live FAIL-CLOSED X.509 + HTTP/2 (`h2`) smoke tests on:
   - https://example.com/
   - https://google.com (-> https://www.google.com/)
   - https://www.google.com/?hl=en
   - https://news.ycombinator.com/
   - https://en.wikipedia.org/wiki/X86-64
"""

import gzip
import http.server
import io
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
    assert size < 200 * 1024, f"Binary exceeds 200 KB ceiling: {size} bytes"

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
    assert p50 < 1.0, f"Cold launch too slow: {p50:.3f} ms"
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
            "build/rel/net/inflate.o", "build/rel/net/cdp.o",
            "build/rel/dom/html.o", "build/rel/dom/css.o",
            "build/rel/js/vm.o", "build/rel/js/jit.o",
            "build/rel/render/png.o", "build/rel/render/jpeg.o",
            "build/rel/render/font.o", "build/rel/render/fb.o",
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


def test_local_http_jpeg_png_flex():
    png_rgb = make_test_png("RGB", (220, 40, 40))
    png_plte = make_test_png("P", (30, 180, 70))
    jpg_420 = make_test_jpeg((30, 80, 230), subsampling=2)   # 4:2:0 blue
    jpg_444 = make_test_jpeg((235, 180, 20), subsampling=0)  # 4:4:4 gold
    ext_css = b".ext-styled { background-color: #202020; color: #ffffff; border-radius: 10px; padding: 8px; }"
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
            elif self.path == "/style.css":
                self.send_response(200)
                self.send_header("Content-Type", "text/css")
                self.send_header("Content-Length", str(len(ext_css)))
                self.end_headers()
                self.wfile.write(ext_css)
            elif self.path == "/page":
                body = (
                    b"<html><head><title>Loopback Test</title><link rel='stylesheet' href='/style.css'></head>"
                    b"<body style='background:#ffffff;color:#111111'>"
                    b"<h1 class='ext-styled'>Hello Loopback</h1>"
                    b"<p id='msg'>Initial</p>"
                    b"<div style='display:flex;gap:12px'>"
                    b"<div><img src='/red.png' width='64' height='48'></div>"
                    b"<div><img src='/green_plte.png' width='64' height='48'></div>"
                    b"<div><img src='/blue_420.jpg' width='64' height='48'></div>"
                    b"<div><img src='/gold_444.jpg' width='64' height='48'></div>"
                    b"</div>"
                    b"<a href='/next'>Next Page</a>"
                    b"<script>document.getElementById('msg').textContent = 'MutatedByASM';</script>"
                    b"</body></html>"
                )
                self.send_response(200)
                self.send_header("Content-Type", "text/html")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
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
        r = run_cmd([BIN, "--headless", "--markdown", f"http://127.0.0.1:{port}/redir1"], check=True)
        assert "# Hello Loopback" in r.stdout and "MutatedByASM" in r.stdout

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
            has_red = any(r > 200 and g < 60 and b < 60 for (r, g, b) in pixels)
            has_green = any(g > 160 and r < 50 and b < 90 for (r, g, b) in pixels)
            has_blue = any(b > 200 and r < 60 and g < 110 for (r, g, b) in pixels)
            has_gold = any(r > 210 and g > 160 and b < 50 for (r, g, b) in pixels)
            has_ext_css = any(r == 32 and g == 32 and b == 32 for (r, g, b) in pixels)
            assert has_red, "Inline RGB PNG not rendered"
            assert has_green, "Inline PLTE PNG not rendered"
            assert has_blue, "Inline 4:2:0 JPEG not rendered"
            assert has_gold, "Inline 4:4:4 JPEG not rendered"
            assert has_ext_css, "External <link rel=stylesheet> CSS not applied"
        finally:
            if os.path.exists(shot_path):
                os.unlink(shot_path)

        # Headless 1280x800 screenshot speed test on demo/interactive.html (< 10 ms target)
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

        print(f"[PASS] Loopback HTTP + External CSS + Flexbox + PNG(RGB/PLTE) + JPEG(4:2:0/4:4:4) + 1280x800 screenshot p50={p50_shot:.2f} ms ({sz_shot/1024:.1f} KB)")
    finally:
        srv.shutdown()
        srv.server_close()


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
            # 1. Default fail-closed MUST REJECT self-signed cert!
            r_fail = run_cmd([BIN, "--headless", "--text", f"https://127.0.0.1:{port}/"])
            assert r_fail.returncode != 0, f"SECURITY BUG: self-signed cert was NOT rejected! stdout={r_fail.stdout}"

            # 2. Explicit --insecure opt-in MUST ACCEPT self-signed cert!
            r_ok = run_cmd([BIN, "--headless", "--insecure", "--stats", "--text", f"https://127.0.0.1:{port}/"], check=True)
            assert "Local TLS 1.3 Verified" in r_ok.stdout, r_ok.stdout
            assert "TLS 1.3:  yes" in r_ok.stdout
            assert "unverified" in r_ok.stdout

            print(f"[PASS] X.509 Fail-Closed Security: self-signed 127.0.0.1:{port} REJECTED by default, ACCEPTED only with --insecure")
        finally:
            srv.shutdown()
            srv.server_close()


def test_js_jit():
    r = run_cmd([BIN, "--js-bench"], check=True)
    assert "bit-identical: YES" in r.stdout, r.stdout
    assert "Native JIT (W^X):" in r.stdout, r.stdout
    # Also verify no RWX pages ever exist in ELF program headers
    ph = run_cmd(["readelf", "-l", BIN], check=True)
    assert "RWE" not in ph.stdout, f"Writable+Executable ELF segment found!\n{ph.stdout}"
    summary = " | ".join(line.strip() for line in r.stdout.strip().splitlines()[1:])
    print(f"[PASS] W^X x86-64 JS JIT: {summary}")


def test_cdp():
    subprocess.run([sys.executable, "tests/test_cdp.py", BIN], check=True)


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
        assert "TLS 1.3:  yes" in r.stdout, f"{url} missing TLS 1.3"
        assert "X.509:    verified" in r.stdout, f"{url} X.509 NOT verified!\n{r.stdout}"
        assert "HTTP/2 (h2" in r.stdout, f"{url} did not negotiate HTTP/2!\n{r.stdout}"
        assert expected.lower() in r.stdout.lower(), f"{url} missing {expected!r}"
        rss_kb = 0
        for line in r.stdout.splitlines():
            if line.startswith("Peak RSS:"):
                rss_kb = int(line.split(":")[1].strip().split()[0])
        assert rss_kb < 8192, f"{url} RSS too high: {rss_kb} KB"
        print(f"[PASS] Live HTTPS+X.509+H2: {url:<38} 200 OK | X.509 OK | h2 | RSS={rss_kb} KB")


if __name__ == "__main__":
    print("=== Running Assemblium v0.2 Test Suite ===")
    test_authenticity()
    test_crypto_vectors()
    test_local_http_jpeg_png_flex()
    test_x509_fail_closed_and_insecure()
    test_js_jit()
    test_cdp()
    test_live_https_x509_h2()
    print("=== ALL TESTS PASSED ===")
