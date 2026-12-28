#!/usr/bin/env bash
# scripts/bench_compare.sh
# Reproducible live head-to-head comparison: Assemblium vs. Headless Chromium
# Reports ONLY live-measured results from benchmarks/results.json (zero guesses or cited estimates).
# Run `make bench-chromium` to refresh benchmarks/results.json on this machine.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESULTS="${ROOT_DIR}/benchmarks/results.json"

if [ ! -f "${RESULTS}" ] || [ "${1:-}" = "--run" ]; then
    echo "Running live head-to-head benchmark (make bench-chromium)..."
    python3 "${ROOT_DIR}/benchmarks/run_chromium_bench.py"
fi

python3 - "${RESULTS}" <<'PY'
import json, sys

with open(sys.argv[1], "r") as f:
    d = json.load(f)

m = d["meta"]
s1 = d["suite1_footprint"]
s2 = d["suite2_cold_start"]
s3 = d["suite3_crawl_1000"]
s4 = d["suite4_cdp_loop"]
s5 = d["suite5_dom_12k"]
s6 = d["suite6_concurrency"]
s7 = d["suite7_live_sites"]
s8 = d["suite8_compute"]

print("=" * 84)
print(" Assemblium vs. Headless Chromium — Live Head-to-Head Summary")
print("=" * 84)
print(f" Assemblium : {m['assemblium_version']}")
print(f" Chromium   : {m['chromium_version']}")
print(f" Host       : {m['cpu']} ({m['logical_cores']} cores, {m['ram_gb']} GB RAM) | {m['kernel']}")
print(f" Measured   : {m['timestamp_utc']} (100% live, zero cited estimates)")
print("")
print("| Benchmark | Assemblium (Pure ASM) | Headless Chromium | Advantage |")
print("|---|---:|---:|---:|")
print(f"| Binary Size (ELF / Runtime Dir) | {s1['assemblium_binary_kb']:.1f} KB (0 .so) | {s1['chrome_binary_mb']:.1f} MB ({s1['chrome_payload_dir_mb']:.1f} MB dir, {s1['chrome_shared_libs']} .so) | {s1['ratio_binary']}x / {s1['ratio_payload']}x smaller |")
print(f"| Cold Start (`--version`, p50) | {s2['cold_version_ms']['assemblium']['p50']:.2f} ms | {s2['cold_version_ms']['chromium']['p50']:.2f} ms | {s2['cold_version_ms']['speedup_p50']}x faster |")
print(f"| Cold-Start -> 1280x800 PNG (p50) | {s2['cold_to_png']['assemblium_wall_ms']['p50']:.2f} ms ({s2['cold_to_png']['assemblium_rss_mb']['p50']:.1f} MB) | {s2['cold_to_png']['chromium_wall_ms']['p50']:.1f} ms ({s2['cold_to_png']['chromium_rss_mb']['p50']:.1f} MB) | {s2['cold_to_png']['wall_speedup_p50']}x faster, {s2['cold_to_png']['rss_ratio_p50']}x less RAM |")
c1a, c1c = s3["single_worker"]["assemblium"], s3["single_worker"]["chromium"]
print(f"| 1,000-Page Warm CDP Crawl (1w) | {c1a['wall_s']:.2f} s ({c1a['pages_per_sec']:.0f} p/s, {c1a['peak_rss_mb']:.1f} MB) | {c1c['wall_s']:.2f} s ({c1c['pages_per_sec']:.1f} p/s, {c1c['peak_rss_mb']:.1f} MB) | {s3['single_worker']['wall_speedup']}x faster, {s3['single_worker']['rss_ratio']}x less RAM |")
c4a, c4c = s3["four_workers"]["assemblium"], s3["four_workers"]["chromium"]
print(f"| 1,000-Page Warm CDP Crawl (4w) | {c4a['wall_s']:.2f} s ({c4a['pages_per_sec']:.0f} p/s, {c4a['peak_rss_mb']:.1f} MB) | {c4c['wall_s']:.2f} s ({c4c['pages_per_sec']:.1f} p/s, {c4c['peak_rss_mb']:.1f} MB) | {s3['four_workers']['wall_speedup']}x faster, {s3['four_workers']['rss_ratio']}x less RAM |")
print(f"| 50-Step Warm CDP + PNG Loop | {s4['assemblium']['wall_s']:.2f} s ({s4['assemblium']['cycle_ms']['p50']:.1f} ms/op, {s4['assemblium']['peak_rss_mb']:.1f} MB) | {s4['chromium']['wall_s']:.2f} s ({s4['chromium']['cycle_ms']['p50']:.1f} ms/op, {s4['chromium']['peak_rss_mb']:.1f} MB) | {s4['wall_speedup']}x faster, {s4['rss_ratio']}x less RAM |")
print(f"| 12,000-Row DOM Extract (Cold p50) | {s5['cold']['assemblium_wall_ms']['p50']:.1f} ms ({s5['cold']['assemblium_rss_mb']['p50']:.1f} MB) | {s5['cold']['chromium_wall_ms']['p50']:.1f} ms ({s5['cold']['chromium_rss_mb']['p50']:.1f} MB) | {s5['cold']['wall_speedup_p50']}x faster, {s5['cold']['rss_ratio_p50']}x less RAM |")
cap = s6["derived_capacity"]
print(f"| Concurrent Agents / 16 GB RAM | ~{cap['assemblium_per_16gb']:,} ({cap['assemblium_mb_per_instance']:.2f} MB/inst) | ~{cap['chromium_per_16gb']:,} ({cap['chromium_mb_per_instance']:.1f} MB/inst) | {cap['density_multiplier']}x density |")
print(f"| WASM Mandelbrot Warm (Honest) | {s8['wasm_mandelbrot_480x300']['assemblium_wasm_jit_warm_ms']:.1f} ms (W^X baseline JIT) | {s8['wasm_mandelbrot_480x300']['chromium_v8_wasm_warm_ms']['p50']:.1f} ms (V8 TurboFan) | V8 {s8['wasm_mandelbrot_480x300']['v8_warm_speedup_over_asm_jit']}x faster warm |")
print("")
print("Full breakdown & charts: BENCHMARKS.md | Raw data: benchmarks/results.json")
PY
