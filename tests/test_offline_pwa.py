#!/usr/bin/env python3
"""End-to-end Offline PWA test for Assemblium v0.6.0.

Flow:
  1. Start local 127.0.0.1 HTTP server serving demo/offline_pwa.html and /sw.js.
  2. Run ./assemblium --headless --data-dir <tmpdir> --text http://127.0.0.1:<port>/offline_pwa.html.
  3. Verify online render, ServiceWorker registration, CacheStorage population, and IndexedDB persistence.
  4. SHUT DOWN THE HTTP SERVER COMPLETELY and confirm TCP connection is refused.
  5. Launch a BRAND NEW ./assemblium --headless --data-dir <tmpdir> process for the exact same URL.
  6. Verify HTTP 200 offline serve from ServiceWorker + CacheStorage + persistent IndexedDB with zero network!
"""

import http.server
import os
import socket
import subprocess
import sys
import tempfile
import threading

BIN = "./assemblium"
PWA_HTML_PATH = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "demo", "offline_pwa.html"))
SW_JS_BODY = (
    b"self.addEventListener('install', function(e) { self.skipWaiting(); });\n"
    b"self.addEventListener('fetch', function(e) { e.respondWith(caches.match(e.request)); });\n"
)


def pick_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def verify_port_closed(port: int) -> None:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.settimeout(1.0)
        rc = s.connect_ex(("127.0.0.1", port))
        assert rc != 0, f"HTTP server on 127.0.0.1:{port} is still listening!"


def run_offline_pwa_test(binary: str = BIN) -> None:
    assert os.path.exists(binary), f"Binary not found: {binary}"
    assert os.path.exists(PWA_HTML_PATH), f"Demo file not found: {PWA_HTML_PATH}"

    with open(PWA_HTML_PATH, "rb") as f:
        pwa_html_bytes = f.read()

    hits = {"html": 0, "sw": 0}

    class PwaHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.path in ("/", "/offline_pwa.html"):
                hits["html"] += 1
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Cache-Control", "public, max-age=3600")
                self.send_header("ETag", '"offline-pwa-v1"')
                self.send_header("Content-Length", str(len(pwa_html_bytes)))
                self.end_headers()
                self.wfile.write(pwa_html_bytes)
            elif self.path == "/sw.js":
                hits["sw"] += 1
                self.send_response(200)
                self.send_header("Content-Type", "application/javascript")
                self.send_header("Cache-Control", "public, max-age=3600")
                self.send_header("Content-Length", str(len(SW_JS_BODY)))
                self.end_headers()
                self.wfile.write(SW_JS_BODY)
            else:
                self.send_response(404)
                self.end_headers()

    port = pick_free_port()
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", port), PwaHandler)
    srv_thread = threading.Thread(target=srv.serve_forever, daemon=True)
    srv_thread.start()

    url = f"http://127.0.0.1:{port}/offline_pwa.html"

    with tempfile.TemporaryDirectory(prefix="assemblium-pwa-") as data_dir:
        # ------------------------------------------------------------------
        # Phase 1: Initial ONLINE load — populates SW, CacheStorage & IDB
        # ------------------------------------------------------------------
        try:
            res_online = subprocess.run(
                [binary, "--headless", "--data-dir", data_dir, "--stats", "--text", url],
                capture_output=True,
                text=True,
                timeout=15,
            )
            assert res_online.returncode == 0, (
                f"Online load failed (rc={res_online.returncode}):\n"
                f"STDOUT:\n{res_online.stdout}\nSTDERR:\n{res_online.stderr}"
            )
            assert hits["html"] >= 1, f"Expected local HTTP server hit, got hits={hits}"
            out1 = res_online.stdout
            assert "Assemblium Offline-First PWA" in out1, f"Missing title in online render:\n{out1}"
            assert "ServiceWorker: ACTIVE" in out1, f"ServiceWorker not active online:\n{out1}"
            assert "CacheStorage: HIT" in out1, f"CacheStorage not populated online:\n{out1}"
            assert "IndexedDB: 2 persisted records" in out1, f"IndexedDB records missing online:\n{out1}"

            # Confirm persistent files exist on disk under data_dir
            sw_files = os.listdir(os.path.join(data_dir, "sw"))
            swcache_files = os.listdir(os.path.join(data_dir, "swcache"))
            idb_dirs = os.listdir(os.path.join(data_dir, "idb"))
            assert len(sw_files) >= 1, f"No persisted SW registration in {data_dir}/sw"
            assert len(swcache_files) >= 1, f"No persisted CacheStorage data in {data_dir}/swcache"
            assert len(idb_dirs) >= 1, f"No persisted IndexedDB stores in {data_dir}/idb"
        finally:
            # ------------------------------------------------------------------
            # Phase 2: STOP THE HTTP SERVER COMPLETELY (ZERO NETWORK!)
            # ------------------------------------------------------------------
            srv.shutdown()
            srv.server_close()
            srv_thread.join(timeout=5)

        verify_port_closed(port)
        hits_before_offline = hits["html"]

        # ------------------------------------------------------------------
        # Phase 3: Fresh ./assemblium process reload of exact same URL OFFLINE
        # ------------------------------------------------------------------
        res_offline = subprocess.run(
            [binary, "--headless", "--data-dir", data_dir, "--stats", "--text", url],
            capture_output=True,
            text=True,
            timeout=15,
        )
        assert res_offline.returncode == 0, (
            f"Offline reload failed (rc={res_offline.returncode}):\n"
            f"STDOUT:\n{res_offline.stdout}\nSTDERR:\n{res_offline.stderr}"
        )
        assert hits["html"] == hits_before_offline, "Server unexpectedly received traffic during offline test"

        out2 = res_offline.stdout
        assert "Assemblium Offline-First PWA" in out2, f"Missing title in offline render:\n{out2}"
        assert "ServiceWorker: ACTIVE" in out2, f"ServiceWorker not active offline:\n{out2}"
        assert "CacheStorage: HIT" in out2, f"CacheStorage miss offline:\n{out2}"
        assert "IndexedDB: 2 persisted records" in out2, f"Persisted IndexedDB records lost across restart:\n{out2}"
        assert "Survived full process restart" in out2, f"Persisted note content missing offline:\n{out2}"

        print(
            "[PASS] Offline PWA end-to-end: online load -> HTTP server STOPPED -> "
            "fresh ./assemblium restart served 200 OK offline from ServiceWorker + "
            "CacheStorage + 2 persisted IndexedDB records"
        )


if __name__ == "__main__":
    bin_path = sys.argv[1] if len(sys.argv) > 1 else BIN
    run_offline_pwa_test(bin_path)
