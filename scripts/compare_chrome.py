#!/usr/bin/env python3
"""
scripts/compare_chrome.py
Captures side-by-side 1280x800 screenshots of host Google Chrome AND Assemblium
for all 8 target modern live websites into gitignored build/chrome_compare/.
NEVER commits Chrome screenshots or hardcodes anything into ./assemblium.
"""

import argparse
import json
import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_DIR = os.path.join(ROOT, "build", "chrome_compare")
BIN = os.path.join(ROOT, "assemblium")

SITES = [
    ("google",    "https://www.google.com/?hl=en"),
    ("wikipedia", "https://en.wikipedia.org/wiki/X86-64"),
    ("github",    "https://github.com/torvalds/linux"),
    ("react_dev", "https://react.dev/"),
    ("svelte",    "https://svelte.dev/"),
    ("preactjs",  "https://preactjs.com/"),
    ("hn",        "https://news.ycombinator.com/"),
    ("lobsters",  "https://lobste.rs/"),
]

CHROME_NODE = r"""
const { chromium } = require('./build/pw-node/node_modules/playwright-core');
const sites = JSON.parse(process.argv[1]);
const outDir = process.argv[2];
(async () => {
  const browser = await chromium.launch({
    executablePath: '/usr/bin/google-chrome',
    headless: true,
    args: ['--no-sandbox', '--disable-gpu', '--disable-dev-shm-usage']
  });
  const ctx = await browser.newContext({
    viewport: { width: 1280, height: 800 },
    locale: 'en-US',
    colorScheme: 'light'
  });
  for (const [name, url] of sites) {
    const page = await ctx.newPage();
    try {
      await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 20000 });
      await page.waitForTimeout(2000);
      const out = `${outDir}/chrome_${name}.png`;
      await page.screenshot({ path: out });
      console.log(`[CHROME]     ${name.padEnd(10)} OK -> ${out}`);
    } catch (e) {
      console.log(`[CHROME]     ${name.padEnd(10)} ERR: ${e.message}`);
    } finally {
      await page.close();
    }
  }
  await browser.close();
})();
"""


def capture_chrome(sites):
    os.makedirs(OUT_DIR, exist_ok=True)
    subprocess.run(["node", "-e", CHROME_NODE, json.dumps(sites), OUT_DIR], cwd=ROOT, check=True)


def capture_assemblium(sites, headless=True):
    os.makedirs(OUT_DIR, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="asm-cmp-") as td:
        for name, url in sites:
            out = os.path.join(OUT_DIR, f"asm_{name}.png")
            t0 = time.perf_counter()
            r = subprocess.run(
                [BIN, "--headless", "--data-dir", td, "--width", "1280", "--height", "800",
                 "--screenshot", out, url],
                capture_output=True, text=True, timeout=30
            )
            dt = (time.perf_counter() - t0) * 1000.0
            sz = os.path.getsize(out) if os.path.exists(out) else 0
            status = "OK" if r.returncode == 0 and sz > 1000 else f"RC={r.returncode}"
            print(f"[ASSEMBLIUM] {name.padEnd(10) if hasattr(name,'padEnd') else f'{name:10s}'} {status:6s} {dt:6.0f} ms | {sz:8,d} B -> {out}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--chrome-only", action="store_true")
    ap.add_argument("--asm-only", action="store_true")
    ap.add_argument("--site", help="Run only one site by short name")
    args = ap.parse_args()

    sites = [s for s in SITES if not args.site or s[0] == args.site]
    if not args.asm_only:
        capture_chrome(sites)
    if not args.chrome_only:
        capture_assemblium(sites)


if __name__ == "__main__":
    main()
