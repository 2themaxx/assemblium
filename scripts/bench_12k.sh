#!/usr/bin/env bash
set -euo pipefail

BIN="./assemblium"
if [[ ! -x "$BIN" ]]; then
  echo "Build ./assemblium first with 'make'." >&2
  exit 1
fi

FIXTURE="build/bench_12k.html"
mkdir -p build

# Generate deterministic 12,000-row HTML table fixture (~850 KB)
python3 - "$FIXTURE" <<'PY'
import sys
path = sys.argv[1]
rows = [
    "<!DOCTYPE html><html><head><title>12,000-Row Benchmark</title></head><body>",
    "<h1>Assemblium 12,000-Row DOM Extraction Benchmark</h1><table>"
]
for i in range(1, 12001):
    rows.append(f"<tr><td>{i}</td><td>item-{i:05d}</td><td><a href=\"/item/{i}\">Row {i}</a></td></tr>\n")
rows.append("</table></body></html>\n")
html = "".join(rows)
with open(path, "w", encoding="utf-8") as f:
    f.write(html)
print(f"Generated fixture: {path} ({len(html):,} bytes, 12,000 rows)")
PY

echo "Running 15 iterations of: $BIN --headless --links file://$(pwd)/$FIXTURE"
python3 - "$BIN" "$(pwd)/$FIXTURE" <<'PY'
import subprocess, sys, time, statistics

bin_path, fixture = sys.argv[1], sys.argv[2]
url = f"file://{fixture}"

# Warmup
r = subprocess.run([bin_path, "--headless", "--links", url], stdout=subprocess.PIPE, check=True)
lines = r.stdout.splitlines()
assert len(lines) == 12000, f"Expected 12000 extracted links, got {len(lines)}"

times_ms = []
for _ in range(15):
    t0 = time.perf_counter()
    r = subprocess.run([bin_path, "--headless", "--links", url], stdout=subprocess.PIPE, check=True)
    times_ms.append((time.perf_counter() - t0) * 1000.0)
    assert len(r.stdout.splitlines()) == 12000

times_ms.sort()
print(
    f"12,000-row parse + DOM link extraction (15 runs):\n"
    f"  min = {times_ms[0]:.2f} ms\n"
    f"  p50 = {statistics.median(times_ms):.2f} ms\n"
    f"  p95 = {times_ms[int(len(times_ms)*0.95)]:.2f} ms\n"
    f"  extracted = {len(lines)} rows (exact)"
)
PY

echo "--- Memory & DOM node count on 12,000-row fixture ---"
"$BIN" --headless --stats "file://$(pwd)/$FIXTURE"
