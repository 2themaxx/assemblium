#!/usr/bin/env python3
"""
Assemblium v0.6.0 — Live Real-World JS-Heavy Website & SPA Verification.

Fetches 6 popular real-world HTTPS JS-heavy websites/SPAs using the pure x86-64
assembly ./assemblium binary (fail-closed PQ TLS 1.3, HTTP/2/HTTP/3, Brotli/gzip,
Unicode BMP TrueType, DOM/CSS, ES2022+ VM) and verifies clean execution, clean
UTF-8 text (zero mojibake), zero crashes, and non-empty rendered content.
"""

import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BIN = os.path.join(ROOT, "assemblium")

LIVE_SITES = [
    ("React.dev SPA", "https://react.dev/", ["React", "components"], 500),
    ("PreactJS SPA", "https://preactjs.com/", ["Preact", "Counter"], 500),
    ("Vue.js SPA", "https://vuejs.org/", ["Vue.js", "Docs"], 500),
    ("Svelte.dev SPA", "https://svelte.dev/", ["Svelte", "framework"], 500),
    ("GitHub Linux", "https://github.com/torvalds/linux", ["GitHub", "linux"], 500),
    ("htmx.org", "https://htmx.org/", ["htmx"], 500),
]


def main():
    bin_path = sys.argv[1] if len(sys.argv) > 1 else BIN
    assert os.path.exists(bin_path), f"Binary not found at {bin_path}; run `make assemblium` first"
    passed = 0
    with tempfile.TemporaryDirectory() as td:
        for name, url, markers, min_chars in LIVE_SITES:
            t0 = time.time()
            r = subprocess.run(
                [bin_path, "--headless", "--data-dir", td, "--stats", "--text", url],
                capture_output=True,
                text=True,
                timeout=25,
            )
            dt = time.time() - t0
            txt = r.stdout.strip()
            assert r.returncode == 0, f"{name} ({url}) exited with rc={r.returncode}: {r.stderr[:200]}"
            assert "Status:   200" in txt, f"{name} ({url}) did not return HTTP 200"
            assert "X.509:    verified" in txt, f"{name} ({url}) X.509 not verified"
            assert "Â©" not in txt and "â€" not in txt, f"{name} ({url}) has UTF-8 mojibake!"
            assert len(txt) >= min_chars, (
                f"{name} ({url}) rendered too little text ({len(txt)} < {min_chars} chars)"
            )
            matched = any(m.lower() in txt.lower() for m in markers)
            assert matched, f"{name} ({url}) missing expected markers {markers} in output preview: {txt[:200]!r}"
            br = "br" if "Brotli:   yes" in txt else "gzip/raw"
            proto = "h3" if "HTTP/3" in txt else ("h2" if "HTTP/2" in txt else "h1.1")
            passed += 1
            print(f"[PASS] {name:14s} | {proto:4s} | {br:8s} | {dt:5.2f}s | {len(txt):6d} chars | {url}")

    print(f"\nALL {passed}/{len(LIVE_SITES)} LIVE REAL-WORLD JS-HEAVY SITES/SPAS VERIFIED CLEANLY!")


if __name__ == "__main__":
    main()
