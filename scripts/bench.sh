#!/usr/bin/env bash
set -euo pipefail

BIN="./assemblium"
if [[ ! -x "$BIN" ]]; then
  echo "Build ./assemblium first with 'make'." >&2
  exit 1
fi

echo "============================================================"
echo " Assemblium v0.9.1 — Reproducible Benchmark & Authenticity Report"
echo "============================================================"

ELF_BYTES=$(wc -c < "$BIN")
ELF_KB=$(awk "BEGIN { printf \"%.1f\", $ELF_BYTES / 1024 }")
ASM_LINES=$(wc -l include/*.inc src/*.asm src/*/*.asm | tail -n 1 | awk '{print $1}')

echo "Stripped ELF size : ${ELF_BYTES} bytes (${ELF_KB} KB)"
echo "Total ASM lines   : ${ASM_LINES} lines (NASM x86-64)"
echo ""
echo "--- Dynamic library check (ldd) ---"
ldd "$BIN" 2>&1 || true
echo ""
echo "--- Dynamic section check (readelf -d) ---"
readelf -d "$BIN"
echo ""

# Cold launch latency (50 runs of ./assemblium --version) + 1280x800 screenshot latency
python3 - <<'PY'
import subprocess, time, statistics, tempfile, os
times_ms = []
for _ in range(50):
    t0 = time.perf_counter()
    subprocess.run(["./assemblium", "--version"], stdout=subprocess.DEVNULL, check=True)
    times_ms.append((time.perf_counter() - t0) * 1000.0)
times_ms.sort()
print(f"Cold launch (--version, 50 runs)   : min={times_ms[0]:.3f} ms  p50={statistics.median(times_ms):.3f} ms  p95={times_ms[int(len(times_ms)*0.95)]:.3f} ms")

with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tf:
    shot = tf.name
try:
    s_times = []
    for _ in range(10):
        t0 = time.perf_counter()
        subprocess.run(["./assemblium", "--headless", "--screenshot", shot, "demo/interactive.html"], check=True)
        s_times.append((time.perf_counter() - t0) * 1000.0)
    s_times.sort()
    sz = os.path.getsize(shot)
    print(f"1280x800 --screenshot (10 runs)    : min={s_times[0]:.2f} ms  p50={statistics.median(s_times):.2f} ms  size={sz:,} B ({sz/1024:.1f} KB)")
finally:
    if os.path.exists(shot):
        os.unlink(shot)
PY

echo ""
echo "--- Pure-ASM Interpreter vs Native W^X x86-64 JS JIT ---"
"$BIN" --js-bench

echo ""
echo "--- 12,000-Row HTML Table Extraction Benchmark ---"
bash scripts/bench_12k.sh

echo ""
echo "--- Live Fail-Closed TLS 1.3 + X.509 + HTTP/3 (QUIC v1) & HTTP/2 Fetch & Peak RSS ---"
for url in "https://example.com/" "https://www.google.com/?hl=en" "https://cloudflare.com/" "https://news.ycombinator.com/" "https://en.wikipedia.org/wiki/X86-64"; do
  echo ">> $url"
  "$BIN" --headless --stats "$url" || true
  echo ""
done

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  echo "--- FROM scratch Docker image ---"
  docker build -q -t assemblium:bench . >/dev/null
  docker images assemblium:bench --format "Image: {{.Repository}}:{{.Tag}}  Size: {{.Size}}"
else
  echo "--- FROM scratch Docker layer size (docker daemon unavailable) ---"
  echo "Exact COPY layer size: ${ELF_BYTES} bytes (${ELF_KB} KB)"
fi
