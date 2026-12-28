#!/usr/bin/env python3
"""Assemblium v0.10.0 Scraping, Networking, Proxy, Cookie Jar, Parallel Fetch & Serve API Tests."""

import base64
import http.server
import json
import os
import select
import shutil
import socket
import ssl
import struct
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request

BIN = os.environ.get("ASSEMBLIUM_BIN", "./assemblium")


def free_port():
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def relay_sockets(a, b, timeout=5.0):
    try:
        while True:
            r, _, _ = select.select([a, b], [], [], timeout)
            if not r:
                break
            for s in r:
                data = s.recv(8192)
                if not data:
                    return
                (b if s is a else a).sendall(data)
    except Exception:
        pass


def recv_exact(sock, n):
    buf = b""
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise EOFError("unexpected EOF")
        buf += chunk
    return buf


class HttpProxyServer:
    """Real HTTP/1.1 proxy supporting plain absolute-URI forwarding and HTTPS CONNECT + Basic Auth."""

    def __init__(self, user="alice", passwd="s3cr3t"):
        self.expected_auth = "Basic " + base64.b64encode(f"{user}:{passwd}".encode()).decode()
        self.hits = {"http": 0, "connect": 0, "auth_fail": 0}
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen(32)
        self.port = self.sock.getsockname()[1]
        self._stop = False
        self.thread = threading.Thread(target=self._accept_loop, daemon=True)
        self.thread.start()

    def _accept_loop(self):
        self.sock.settimeout(0.5)
        while not self._stop:
            try:
                conn, _ = self.sock.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            threading.Thread(target=self._handle, args=(conn,), daemon=True).start()

    def _handle(self, conn):
        try:
            conn.settimeout(5.0)
            data = b""
            while b"\r\n\r\n" not in data:
                chunk = conn.recv(4096)
                if not chunk:
                    return
                data += chunk
            head, rest = data.split(b"\r\n\r\n", 1)
            lines = head.decode("latin1").split("\r\n")
            req_line = lines[0]
            hdrs = {}
            for line in lines[1:]:
                if ":" in line:
                    k, v = line.split(":", 1)
                    hdrs[k.strip().lower()] = v.strip()

            if hdrs.get("proxy-authorization") != self.expected_auth:
                self.hits["auth_fail"] += 1
                conn.sendall(
                    b"HTTP/1.1 407 Proxy Authentication Required\r\n"
                    b"Content-Length: 0\r\nConnection: close\r\n\r\n"
                )
                return

            method, target, ver = req_line.split(" ", 2)
            if method == "CONNECT":
                self.hits["connect"] += 1
                host, port_str = target.rsplit(":", 1)
                up = socket.create_connection((host, int(port_str)), timeout=5.0)
                conn.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                if rest:
                    up.sendall(rest)
                relay_sockets(conn, up)
                up.close()
            else:
                self.hits["http"] += 1
                if not target.startswith("http://"):
                    conn.sendall(b"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n")
                    return
                hp_path = target[7:]
                if "/" in hp_path:
                    hp, path = hp_path.split("/", 1)
                    path = "/" + path
                else:
                    hp, path = hp_path, "/"
                host, port_str = hp.split(":", 1) if ":" in hp else (hp, "80")
                up = socket.create_connection((host, int(port_str)), timeout=5.0)
                fwd = f"{method} {path} {ver}\r\n"
                for line in lines[1:]:
                    if not line.lower().startswith("proxy-authorization:"):
                        fwd += line + "\r\n"
                fwd += "\r\n"
                up.sendall(fwd.encode("latin1") + rest)
                relay_sockets(conn, up)
                up.close()
        except Exception:
            pass
        finally:
            try:
                conn.close()
            except Exception:
                pass

    def close(self):
        self._stop = True
        try:
            self.sock.close()
        except Exception:
            pass


class Socks5ProxyServer:
    """Real RFC 1928 + RFC 1929 SOCKS5/SOCKS5H proxy verifying username/password and ATYP."""

    def __init__(self, user="bob", passwd="p4ss"):
        self.user = user.encode()
        self.passwd = passwd.encode()
        self.hits = {"atyp_ipv4": 0, "atyp_domain": 0, "auth_ok": 0, "auth_fail": 0}
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen(32)
        self.port = self.sock.getsockname()[1]
        self._stop = False
        self.thread = threading.Thread(target=self._accept_loop, daemon=True)
        self.thread.start()

    def _accept_loop(self):
        self.sock.settimeout(0.5)
        while not self._stop:
            try:
                conn, _ = self.sock.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            threading.Thread(target=self._handle, args=(conn,), daemon=True).start()

    def _handle(self, conn):
        try:
            conn.settimeout(5.0)
            ver, nmethods = recv_exact(conn, 2)
            if ver != 5:
                return
            methods = recv_exact(conn, nmethods)
            if 2 in methods:
                conn.sendall(b"\x05\x02")
                aver, ulen = recv_exact(conn, 2)
                if aver != 1:
                    return
                user = recv_exact(conn, ulen)
                plen = recv_exact(conn, 1)[0]
                pw = recv_exact(conn, plen)
                if user == self.user and pw == self.passwd:
                    self.hits["auth_ok"] += 1
                    conn.sendall(b"\x01\x00")
                else:
                    self.hits["auth_fail"] += 1
                    conn.sendall(b"\x01\x01")
                    return
            elif 0 in methods:
                conn.sendall(b"\x05\x00")
            else:
                conn.sendall(b"\x05\xff")
                return

            ver, cmd, rsv, atyp = recv_exact(conn, 4)
            if ver != 5 or cmd != 1:
                conn.sendall(b"\x05\x07\x00\x01\x00\x00\x00\x00\x00\x00")
                return
            if atyp == 1:
                self.hits["atyp_ipv4"] += 1
                host = socket.inet_ntoa(recv_exact(conn, 4))
            elif atyp == 3:
                self.hits["atyp_domain"] += 1
                dlen = recv_exact(conn, 1)[0]
                host = recv_exact(conn, dlen).decode("latin1")
            else:
                conn.sendall(b"\x05\x08\x00\x01\x00\x00\x00\x00\x00\x00")
                return

            target_port = struct.unpack("!H", recv_exact(conn, 2))[0]
            up = socket.create_connection((host, target_port), timeout=5.0)
            conn.sendall(b"\x05\x00\x00\x01\x7f\x00\x00\x01\x00\x00")
            relay_sockets(conn, up)
            up.close()
        except Exception:
            pass
        finally:
            try:
                conn.close()
            except Exception:
                pass

    def close(self):
        self._stop = True
        try:
            self.sock.close()
        except Exception:
            pass


def make_test_servers(tmpdir):
    """Start primary HTTP, secondary cross-origin HTTP, and self-signed HTTPS test servers."""
    state = {
        "sub_hits": [],
        "asset_hits": [],
        "lock": threading.Lock(),
    }

    # Secondary cross-origin server for delayed subresources
    class SubHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def do_GET(self):
            with state["lock"]:
                state["sub_hits"].append(self.path)
            if self.path.startswith("/slow/"):
                time.sleep(0.12)
                body = b"/* delayed css */ .x { color: #123456; }"
                self.send_response(200)
                self.send_header("Content-Type", "text/css")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            else:
                self.send_response(404)
                self.end_headers()

    sub_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), SubHandler)
    sub_port = sub_srv.server_address[1]
    threading.Thread(target=sub_srv.serve_forever, daemon=True).start()

    # Primary server (also cloned for HTTPS)
    class MainHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def _send(self, code, body, ctype="text/html; charset=utf-8", extra_headers=None):
            if isinstance(body, str):
                body = body.encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            if extra_headers:
                for k, v in extra_headers:
                    self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/echo":
                ua = self.headers.get("User-Agent", "")
                xh = self.headers.get("X-Scrape-Key", "")
                ck = self.headers.get("Cookie", "")
                html = (
                    "<html><head><title>Echo Page</title></head><body>"
                    f"<p id='ua'>UA={ua}</p>"
                    f"<p id='xh'>XH={xh}</p>"
                    f"<p id='ck'>CK={ck}</p>"
                    "<p id='dc'></p>"
                    "<script>document.getElementById('dc').textContent='DC='+document.cookie;</script>"
                    "</body></html>"
                )
                self._send(200, html)
            elif self.path == "/cookie-login":
                self._send(
                    302,
                    "",
                    extra_headers=[
                        ("Set-Cookie", "sid=ho_secret_99; Path=/; HttpOnly; Max-Age=3600"),
                        ("Set-Cookie", "pub=js_visible_42; Path=/; Max-Age=3600"),
                        ("Set-Cookie", "scoped=admin_only; Path=/admin; Max-Age=3600"),
                        ("Location", "/echo"),
                    ],
                )
            elif self.path == "/admin/panel":
                ck = self.headers.get("Cookie", "")
                self._send(200, f"<html><body><p>ADMIN_CK={ck}</p></body></html>")
            elif self.path == "/hang":
                time.sleep(2.5)
                self._send(200, "<html><body>Too slow</body></html>")
            elif self.path == "/parallel":
                links = "\n".join(
                    f'<link rel="stylesheet" href="http://127.0.0.1:{sub_port}/slow/{i}.css">'
                    for i in range(6)
                )
                html = (
                    f"<html><head><title>Parallel Test</title>{links}</head>"
                    "<body><h1>Parallel Loaded</h1></body></html>"
                )
                self._send(200, html)
            elif self.path == "/article":
                html = (
                    "<html><head><title>Scraping Article</title>"
                    '<link rel="stylesheet" href="/asset.css"></head>'
                    "<body>"
                    "<nav><a href='/home'>Nav Home</a><a href='/about'>Nav About</a></nav>"
                    "<main><article>"
                    "<h1>Primary Headline</h1>"
                    "<p class='lead'>This is the core article paragraph with plenty of real content "
                    "designed so Readability extraction selects the main article over boilerplate navigation.</p>"
                    "<p class='detail'>Second detailed paragraph inside the primary article body for scraping tests.</p>"
                    "<a href='/target' class='cta'>Read More</a>"
                    "<button id='go'>Subscribe</button>"
                    "</article></main>"
                    "<footer>Copyright Boilerplate Footer</footer>"
                    '<img src="/pixel.png" width="4" height="4">'
                    "</body></html>"
                )
                self._send(200, html)
            elif self.path in ("/asset.css", "/pixel.png"):
                with state["lock"]:
                    state["asset_hits"].append(self.path)
                if self.path.endswith(".css"):
                    self._send(200, "body { color: black; }", "text/css")
                else:
                    self._send(200, b"", "image/png")
            elif self.path == "/dynamic":
                html = (
                    "<html><head><title>Dynamic Wait</title></head><body>"
                    "<div id='host'>Loading...</div>"
                    "<script>"
                    "setTimeout(function(){"
                    "  var d = document.createElement('div');"
                    "  d.id = 'ready-banner';"
                    "  d.textContent = 'ASYNC_READY_OK';"
                    "  document.body.appendChild(d);"
                    "}, 60);"
                    "</script></body></html>"
                )
                self._send(200, html)
            else:
                self._send(404, "<html><body>Not Found</body></html>")

    http_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MainHandler)
    http_port = http_srv.server_address[1]
    threading.Thread(target=http_srv.serve_forever, daemon=True).start()

    # Self-signed HTTPS server
    cert_pem = os.path.join(tmpdir, "cert.pem")
    key_pem = os.path.join(tmpdir, "key.pem")
    subprocess.run(
        [
            "openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
            "-keyout", key_pem, "-out", cert_pem, "-days", "1", "-nodes", "-subj", "/CN=127.0.0.1",
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    https_srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MainHandler)
    ssl_ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ssl_ctx.load_cert_chain(cert_pem, key_pem)
    https_srv.socket = ssl_ctx.wrap_socket(https_srv.socket, server_side=True)
    https_port = https_srv.server_address[1]
    threading.Thread(target=https_srv.serve_forever, daemon=True).start()

    return http_srv, http_port, https_srv, https_port, sub_srv, sub_port, state


def run_bin(args, timeout=15, check=True, env=None):
    return subprocess.run(
        [BIN] + args,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=check,
        env=env,
    )


def main():
    if not os.path.exists(BIN):
        print(f"[FAIL] Binary not found: {BIN}")
        sys.exit(1)

    tmpdir = tempfile.mkdtemp(prefix="assemblium_scrape_test_")
    http_srv, http_port, https_srv, https_port, sub_srv, sub_port, state = make_test_servers(tmpdir)
    http_proxy = HttpProxyServer("alice", "s3cr3t")
    socks_proxy = Socks5ProxyServer("bob", "p4ss")

    try:
        base_http = f"http://127.0.0.1:{http_port}"
        base_https = f"https://127.0.0.1:{https_port}"

        # 1. HTTP Proxy (plain HTTP + Basic Auth)
        r = run_bin(["--proxy", f"http://alice:s3cr3t@127.0.0.1:{http_proxy.port}", "--text", f"{base_http}/echo"])
        assert http_proxy.hits["http"] >= 1, f"HTTP proxy not used: {http_proxy.hits}"
        assert "UA=" in r.stdout, r.stdout
        print("[PASS] 1. HTTP proxy (plain HTTP + Proxy-Authorization Basic)")

        # 2. HTTP Proxy (HTTPS CONNECT tunnel + TLS 1.3 + Basic Auth)
        r = run_bin([
            "--insecure",
            "--proxy", f"http://alice:s3cr3t@127.0.0.1:{http_proxy.port}",
            "--text", f"{base_https}/echo",
        ])
        assert http_proxy.hits["connect"] >= 1, f"HTTPS CONNECT proxy not used: {http_proxy.hits}"
        assert "UA=" in r.stdout, r.stdout
        print("[PASS] 2. HTTP proxy (HTTPS CONNECT tunnel + TLS 1.3 + Basic Auth)")

        # 3. SOCKS5 & SOCKS5H Proxy (RFC 1928 + RFC 1929 auth)
        r = run_bin(["--proxy", f"socks5://bob:p4ss@127.0.0.1:{socks_proxy.port}", "--text", f"{base_http}/echo"])
        assert socks_proxy.hits["atyp_ipv4"] >= 1 and socks_proxy.hits["auth_ok"] >= 1, socks_proxy.hits
        assert "UA=" in r.stdout
        r = run_bin([
            "--insecure",
            "--proxy", f"socks5h://bob:p4ss@127.0.0.1:{socks_proxy.port}",
            "--text", f"{base_https}/echo",
        ])
        assert socks_proxy.hits["atyp_domain"] >= 1 and socks_proxy.hits["auth_ok"] >= 2, socks_proxy.hits
        assert "UA=" in r.stdout
        print("[PASS] 3. SOCKS5 & SOCKS5H proxy (RFC 1928 + RFC 1929 username/password + TLS 1.3)")

        # 4. --header, --user-agent, --timeout
        r = run_bin([
            "--user-agent", "AssembliumScraper/0.10",
            "--header", "X-Scrape-Key: alpha-99",
            "--text", f"{base_http}/echo",
        ])
        assert "UA=AssembliumScraper/0.10" in r.stdout, r.stdout
        assert "XH=alpha-99" in r.stdout, r.stdout

        t0 = time.monotonic()
        r_to = run_bin(["--timeout", "300", "--text", f"{base_http}/hang"], check=False, timeout=5)
        dt_ms = (time.monotonic() - t0) * 1000.0
        assert dt_ms < 1500.0, f"--timeout 300 did not abort hung request: {dt_ms:.0f} ms (rc={r_to.returncode})"
        print(f"[PASS] 4. --header, --user-agent, --timeout (aborted hang in {dt_ms:.0f} ms)")

        # 5. RFC 6265 Cookie Jar (302 redirect, Path scoping, HttpOnly hidden from document.cookie, Persistence)
        cookie_dir = os.path.join(tmpdir, "cookie_jar")
        os.makedirs(cookie_dir)
        r1 = run_bin(["--data-dir", cookie_dir, "--text", f"{base_http}/cookie-login"])
        assert "sid=ho_secret_99" in r1.stdout, f"HttpOnly cookie missing from 302 redirect request: {r1.stdout}"
        assert "pub=js_visible_42" in r1.stdout, r1.stdout
        assert "scoped=admin_only" not in r1.stdout, f"Path=/admin cookie leaked to /echo: {r1.stdout}"
        # Check document.cookie line (DC=...) strictly hides HttpOnly
        dc_lines = [l for l in r1.stdout.splitlines() if "DC=" in l]
        assert dc_lines and "pub=js_visible_42" in dc_lines[0], r1.stdout
        assert "ho_secret_99" not in dc_lines[0], f"HttpOnly cookie leaked into document.cookie: {dc_lines}"

        # Second run sharing --data-dir verifies persistence & Path=/admin scoping
        r2 = run_bin(["--data-dir", cookie_dir, "--text", f"{base_http}/admin/panel"])
        assert "sid=ho_secret_99" in r2.stdout and "scoped=admin_only" in r2.stdout, r2.stdout
        print("[PASS] 5. RFC 6265 Cookie Jar (302 redirect, Path scoping, HttpOnly hidden, --data-dir persistence)")

        # 6. Parallel Cross-Origin Subresource Fetch (6 x 120ms = 720ms seq -> must finish < 450ms!)
        state["sub_hits"].clear()
        shot_par = os.path.join(tmpdir, "par.png")
        t0 = time.monotonic()
        r_par = run_bin(["--screenshot", shot_par, "--text", f"{base_http}/parallel"])
        par_ms = (time.monotonic() - t0) * 1000.0
        assert "Parallel Loaded" in r_par.stdout, r_par.stdout
        assert len(state["sub_hits"]) == 6, f"Expected 6 subresource fetches, got {len(state['sub_hits'])}"
        assert par_ms < 450.0, f"Parallel fetch too slow: {par_ms:.1f} ms (expected < 450 ms vs >= 720 ms seq)"
        print(f"[PASS] 6. Parallel cross-origin subresources (6 x 120ms = 720ms seq -> {par_ms:.1f} ms parallel)")

        # 7. CLI Scraping Flags: --main-only, --select, --json, --block-assets, --wait-for, --wait-network-idle
        r_mo = run_bin(["--main-only", "--markdown", f"{base_http}/article"])
        assert "Primary Headline" in r_mo.stdout and "core article paragraph" in r_mo.stdout, r_mo.stdout

        r_sel = run_bin(["--select", ".lead", f"{base_http}/article"])
        assert "core article paragraph" in r_sel.stdout, r_sel.stdout
        assert "Boilerplate Footer" not in r_sel.stdout, r_sel.stdout

        r_json = run_bin(["--json", f"{base_http}/article"])
        jdata = json.loads(r_json.stdout)
        assert jdata.get("status") == 200 and "Scraping Article" in jdata.get("title", ""), jdata
        assert "Primary Headline" in jdata.get("markdown", ""), jdata

        state["asset_hits"].clear()
        shot_blk = os.path.join(tmpdir, "blk.png")
        r_blk = run_bin(["--block-assets", "--screenshot", shot_blk, "--text", f"{base_http}/article"])
        assert "Primary Headline" in r_blk.stdout
        assert len(state["asset_hits"]) == 0, f"--block-assets still fetched: {state['asset_hits']}"

        r_wf = run_bin(["--wait-for", "#ready-banner", "--wait-network-idle", "50", "--text", f"{base_http}/dynamic"])
        assert "ASYNC_READY_OK" in r_wf.stdout, r_wf.stdout
        print("[PASS] 7. CLI flags (--main-only, --select, --json, --block-assets, --wait-for, --wait-network-idle)")

        # 8. `assemblium serve --port <P>` Warm HTTP API Server
        serve_port = free_port()
        srv_proc = subprocess.Popen(
            [BIN, "serve", "--port", str(serve_port)],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        try:
            # Wait for /health
            healthy = False
            for _ in range(40):
                try:
                    with urllib.request.urlopen(f"http://127.0.0.1:{serve_port}/health", timeout=1.0) as resp:
                        h = json.loads(resp.read().decode())
                        if h.get("status") == "ok" and h.get("engine") == "assemblium":
                            healthy = True
                            break
                except Exception:
                    time.sleep(0.05)
            assert healthy, "assemblium serve failed to become healthy on /health"

            def post_api(path, payload):
                req = urllib.request.Request(
                    f"http://127.0.0.1:{serve_port}{path}",
                    data=json.dumps(payload).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=10.0) as resp:
                    assert resp.status == 200
                    return json.loads(resp.read().decode("utf-8"))

            d_fetch = post_api("/v1/fetch", {"url": f"{base_http}/article", "block_assets": True})
            assert d_fetch["status"] == 200 and "Scraping Article" in d_fetch["title"], d_fetch
            assert d_fetch["html_len"] > 100, d_fetch

            d_md = post_api("/v1/markdown", {"url": f"{base_http}/article", "main_only": True})
            assert "Primary Headline" in d_md["markdown"], d_md

            d_shot = post_api("/v1/screenshot", {"url": f"{base_http}/article", "som": True})
            png_bytes = base64.b64decode(d_shot["png_base64"])
            assert png_bytes.startswith(b"\x89PNG\r\n\x1a\n") and len(png_bytes) > 100, len(png_bytes)

            d_a11y = post_api("/v1/a11y", {"url": f"{base_http}/article"})
            assert d_a11y["refs"] >= 1 and "[e1]" in d_a11y["a11y"], d_a11y

            d_ext = post_api("/v1/extract", {"url": f"{base_http}/article", "select": ".lead"})
            assert "core article paragraph" in d_ext["text"], d_ext
            print("[PASS] 8. assemblium serve (/health, /v1/fetch, /v1/markdown, /v1/screenshot+som, /v1/a11y, /v1/extract)")
        finally:
            srv_proc.terminate()
            try:
                srv_proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                srv_proc.kill()

        print("\n=== ALL SCRAPING & NETWORKING TESTS PASSED (8/8) ===")
    finally:
        http_proxy.close()
        socks_proxy.close()
        http_srv.shutdown()
        https_srv.shutdown()
        sub_srv.shutdown()
        shutil.rmtree(tmpdir, ignore_errors=True)


if __name__ == "__main__":
    main()
