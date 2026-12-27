# Assemblium v0.4 — Extreme Edition

**A real, working Linux x86-64 web browser written in 100% pure x86-64 NASM assembly (authored directly in NASM — zero C/Rust/Go compilers, zero libc, zero FreeType, zero OpenSSL/quiche, zero OpenGL/Mesa, zero `libpthread`, zero `libseccomp`, zero shared libraries).**

Raw Linux syscalls only — assembled with `nasm -f elf64` and linked with `ld --nostdlib -static` into a single **308.4 KB** static ELF binary (fitting **4.6× over** on a single 1.44 MB floppy disk!) with:

- **Live QUIC v1 (RFC 9000/9001) + HTTP/3 (RFC 9114) + QPACK (RFC 9204)** over raw UDP with hardware **`AES-NI` + `PCLMULQDQ`** AES-128-GCM, seamless **`h2` → `h1.1`** fallback, and fail-closed **TLS 1.3 X.509** verification (ECDSA P-256/P-384 + RSA PKCS#1/PSS)
- **Dual Strict W^X Native x86-64 JIT Compilers** for both **JavaScript** (**190×** speedup) and **WebAssembly `wasm32`** (**4.5×** speedup, byte-for-byte identical to interpreter/V8 on 576,000 Mandelbrot RGBA bytes)
- **Pure-ASM TrueType (`.ttf`) Bezier Vector Font Rasterizer** (SFNT `head`/`maxp`/`cmap`/`hhea`/`hmtx`/`loca`/`glyf`, quadratic Bezier flattening, 4× supersampled AA + LRU cache, automatic bitmap fallback in `FROM scratch` containers)
- **Pure-ASM Media & Graphics Stack:** **SVG** vector renderer, **PNG**, **Baseline JPEG (`SOF0`)**, **Animated GIF87a/89a (`LZW`)**, **HTML5 `<canvas>` 2D**, **SSE2 Software 3D `WebGL`** with 32-bit float Z-buffer (**~870 FPS** on 916-triangle torus+icosahedron), **Web Audio DSP + 16-bit PCM WAV**, and **Print-to-PDF 1.4**
- **Raw Linux OS Internals:** **`clone` + `futex`** 4-worker thread pool (zero `libpthread`), pure-syscall **`seccomp-bpf`** 30-syscall allowlist sandbox (`--sandbox`, zero `libseccomp`), **CSS Grid + Flexbox + `position: fixed`/`sticky`**, **Cookies + `localStorage` + JS `WebSocket`**, **`Ctrl+F`** live in-page find bar, **multi-tab raw X11 GUI**, **5-tab `F12` DevTools** (`Elements`, `Network`, `Console`, live x86-64/SSE2 **`JIT` Disassembler**, and live OS **`Sys`** telemetry), **CDP WebSocket**, and **MCP stdio** server.

![Assemblium v0.4 1080p Live Demo](demo/assemblium-demo.gif)

---

## Verified Authenticity & Measured Benchmarks

All numbers below are directly reproducible via `make verify`, `make test`, `bash scripts/bench.sh`, and `bash scripts/bench_12k.sh`:

| Metric | Measured Result |
|---|---|
| **Stripped static ELF size** | **315,832 bytes (308.4 KB)** |
| **`FROM scratch` Docker layer** | **308.4 KB** (`FROM scratch` + `COPY assemblium /assemblium`) |
| **Shared libraries (`ldd`)** | `not a dynamic executable` |
| **Dynamic section (`readelf -d`)** | `There is no dynamic section in this file.` |
| **Source code** | **92,044 lines** of pure x86-64 NASM Intel-syntax assembly across 38 `.asm`/`.inc` files |
| **Cold launch (`--version`, 50 runs)** | **0.061–0.103 ms p50** (`0.079 ms` min) |
| **1280×800 headless `--screenshot` (TrueType AA)** | **4.56–9.49 ms p50** (121.3 KB PNG, zero X11/libpng/FreeType) |
| **12,000-row HTML table extraction (`1.01 MB`, `108,010` nodes)** | **13.50 ms min** (12,000 rows exact) |
| **Pure-ASM JS Interpreter vs W^X x86-64 JS JIT (`--js-bench`)** | **14,087 µs → 74 µs (190× speedup, bit-identical `1002505`)** |
| **Pure-ASM WASM Interpreter vs W^X x86-64 WASM JIT (`mandelbrot.wasm`)** | **103.3 ms → 22.8 ms (4.5× speedup, 100% byte-identical across 576,000 RGBA bytes)** |
| **SSE2 3D WebGL Rasterizer (`demo/webgl.html`, 916 tris)** | **1.15 ms/frame** (60 FPS locked in GUI rAF loop, 54,960 tris/sec) |
| **Live HTTP/3 (`QUIC v1 + AES-NI + X.509`) — `https://example.com/`** | **200 OK · 13.6 ms · 2.7 MB RSS · `h3`** |
| **Live HTTP/3 (`QUIC v1 + AES-NI + X.509`) — `https://www.google.com/?hl=en`** | **200 OK · 2.9 MB RSS · `h3`** |
| **Live HTTP/3 (`QUIC v1 + AES-NI + X.509`) — `https://cloudflare.com/`** | **200 OK (301→200) · 5.9 MB RSS · `h3` · 3,993 DOM nodes** |
| **Live HTTP/2 (`TLS 1.3 + X.509`) — `https://news.ycombinator.com/`** | **200 OK · 2.9 MB RSS · `h2`** |
| **Live HTTP/2 (`TLS 1.3 + X.509`) — `https://en.wikipedia.org/wiki/X86-64`** | **200 OK · 5.7 MB RSS · `h2` · 12,201 DOM nodes** |
| **`--sandbox` (`seccomp-bpf`) enforcement** | Normal HTTPS fetch passes; disallowed `ptrace` terminated by kernel (`SIGSYS`, `-31`) |

```console
$ ldd ./assemblium
	not a dynamic executable
$ readelf -d ./assemblium

There is no dynamic section in this file.
$ wc -c ./assemblium
315832 ./assemblium
```

---

## Visually Verified Screenshots (100% Rendered by Pure x86-64 Assembly)

### `assemblium://about` — Built-In v0.4 Home Page (TrueType Bezier AA + CSS Grid + `clone+futex` + `seccomp-bpf`)
![assemblium://about v0.4](demo/screenshots/about_gui.png)

### `https://www.google.com/?hl=en` — Live Fail-Closed **HTTP/3 (QUIC v1 + AES-NI + X.509 OK)** + TrueType Font + Inline PNG
![Google over live HTTP/3 QUIC v1](demo/screenshots/google_h3_gui.png)

### `https://news.ycombinator.com/` — TrueType Typography + Horizontal Table Rows + Live `Ctrl+F` Find Bar
![Hacker News with Ctrl+F Find Highlight](demo/screenshots/hn_gui.png)

### `https://en.wikipedia.org/wiki/X86-64` — Decoded Baseline JPEG Photos + SVG Assets + `F12` Network Waterfall
![Wikipedia x86-64 JPEG photos and F12 Network waterfall](demo/screenshots/wiki_h3_f12.png)

### `demo/webgl.html` — 60 FPS SSE2 Software 3D Torus & Icosahedron (Z-Buffer) + `F12` `Sys` Kernel Telemetry Tab
![WebGL 3D Torus and Icosahedron with F12 Sys tab](demo/screenshots/webgl_3d.png)

### `demo/wasm_demo.html` — WebAssembly→x86-64 W^X JIT Mandelbrot + `F12` `JIT` Live x86-64 Disassembler
![WASM JIT Mandelbrot and F12 Live x86-64 Disassembler](demo/screenshots/wasm_jit_disasm.png)

### `demo/raycaster.html` — 60 FPS 3D Wolfenstein Raycaster Running on W^X x86-64 JS JIT
![3D Wolfenstein Raycaster on Canvas 2D](demo/screenshots/raycaster_jit.png)

---

## Use Assemblium as a 308 KB Pure-ASM MCP Server (`--mcp`)

Assemblium implements the **Model Context Protocol (MCP)** over stdio (newline-delimited JSON-RPC 2.0: `initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`) exposing 4 tools (`assemblium_fetch`, `assemblium_links`, `assemblium_screenshot`, `assemblium_eval`) backed by live fail-closed HTTP/3 + HTTP/2 + X.509 + pure-ASM PNG encoding.

Drop this into your **Claude Code**, **Cursor**, or **Codex** `mcpServers` config:

```json
{
  "mcpServers": {
    "assemblium": {
      "command": "/path/to/assemblium",
      "args": ["--mcp"]
    }
  }
}
```

---

## Architecture Overview (All Pure x86-64 NASM Assembly)

1. **Networking, Hardware Crypto, QUIC v1 / HTTP/3, X.509, HTTP/2, CDP & MCP (`src/net/`)**
   - **`quic.asm` + `h3.asm`:** Hardware `AES-NI` + `PCLMULQDQ` AES-128-GCM (`cpuid`-verified with software fallback), RFC 9000/9001 QUIC v1 over raw UDP (`Initial`/`Handshake`/`1-RTT`, header protection, varints, ACKs, Retry, out-of-order CRYPTO/STREAM reassembly, negative non-QUIC IPv4 cache), RFC 9114 HTTP/3 (`SETTINGS`/`HEADERS`/`DATA`) + RFC 9204 QPACK, reusing fail-closed X.509 verification.
   - **`tls13.asm` + `x509.asm`:** RFC 8446 TLS 1.3 (X25519, 4-lane SSE2 ChaCha20-Poly1305, SHA-256/384, HKDF, ALPN `h2`/`http/1.1`) and fail-closed PEM/ASN.1 DER X.509 chain verification (ECDSA P-256/P-384, RSA-PKCS#1 v1.5 & RSA-PSS up to 4096-bit, RFC 6125 wildcard SAN, `clock_gettime` validity) against `/etc/ssl/certs/ca-certificates.crt`.
   - **`h2.asm` + `http.asm` + `inflate.asm` + `dns.asm`:** Auto-prefer `h3` → `h2` → `h1.1`, RFC 7540 HTTP/2 multiplexing + RFC 7541 HPACK & Huffman, 32-entry Cookie jar (`Set-Cookie`/`Cookie`), `TCP_NODELAY`, keep-alive reuse, redirects, chunked transfer, RFC 1951/1952 DEFLATE/gzip/zlib with slice-by-4 CRC-32, and `/etc/resolv.conf` UDP DNS with 16-entry cache.
   - **`cdp.asm` + `mcp.asm`:** `--remote-debugging-port=<N>` (strictly `127.0.0.1`, SHA-1 + Base64 RFC 6455 WebSocket CDP) and `--mcp` stdio JSON-RPC 2.0 MCP server.

2. **OS Primitives, Multithreading & Sandboxing (`src/sys.asm`, `src/sys/threads.asm`, `src/mem.asm`)**
   - **`threads.asm`:** Raw Linux `clone(CLONE_THREAD_FLAGS)` + `mmap` 64 KB stacks + `futex(FUTEX_WAIT_PRIVATE/FUTEX_WAKE_PRIVATE)` 4-worker thread pool with zero `libpthread`.
   - **`sys.asm`:** Direct syscall ABI with atomic syscall telemetry counter (`g_sys_syscall_count`) and `--sandbox` pure-syscall **`seccomp-bpf`** (`prctl(PR_SET_NO_NEW_PRIVS)` + `seccomp(SECCOMP_SET_MODE_FILTER)` enforcing a strict 30-syscall x86-64 allowlist with `SECCOMP_RET_KILL_PROC`).

3. **DOM, CSS, JS Engine, Dual W^X x86-64 JITs & WebAssembly (`src/dom/`, `src/js/`)**
   - **`html.asm` + `css.asm`:** SSE2 HTML5 tokenizer & 131K-node `mmap` arena DOM (preserving inline `<svg>` subtrees), external `<link rel="stylesheet">`, **CSS Grid** (`display: grid`, `grid-template-columns`, `gap`), **CSS Flexbox**, `position: fixed`/`sticky`, and `border-radius`.
   - **`vm.asm` + `jit.asm`:** Pure-ASM JS engine (objects, arrays, closures, arrows, `try`/`catch`, `Math.*`, strings, `JSON.parse`/`stringify`, `fetch()`, dynamic DOM, `localStorage`, `document.cookie`, RFC 6455 `new WebSocket("ws://"/"wss://")`, `<canvas>` 2D & `WebGL`, `AudioContext`, `WebAssembly.instantiate`, `requestAnimationFrame`) + strict W^X x86-64 JS JIT (`mmap(PROT_RW)` → `mprotect(PROT_RX)`).
   - **`wasm.asm` + `wasm_jit.asm`:** Pure-ASM `wasm32` MVP parser & stack VM paired with a strict **W^X WebAssembly-to-x86-64+SSE2 JIT compiler** registered directly into the `F12` `JIT` Disassembler tab as `[WASM JIT]`.

4. **Typography, Media Codecs, 3D WebGL, Web Audio, PDF 1.4, X11 GUI & 5-Tab DevTools (`src/render/`, `src/media/`)**
   - **`ttf.asm` + `font.asm`:** Pure-ASM TrueType (`.ttf`) SFNT parser + quadratic Bezier contour flattener + 4× supersampled scanline AA rasterizer + 512-slot LRU cache (`10px..72px`), with seamless fallback to the embedded proportional Latin-1 AA bitmap atlas (`font.asm`) when no `.ttf` is present.
   - **`svg.asm` + `png.asm` + `jpeg.asm` + `gif.asm`:** Inline & external SVG vector rasterizer (`<rect>`, `<circle>`, `<ellipse>`, `<line>`, `<polyline>`, `<polygon>`, `<path M/L/H/V/C/Q/Z>`, `<g transform>`, `<text>`), PNG decoder & Fixed-Huffman LZ77/RLE encoder, Baseline JPEG (`SOF0`) decoder, and Animated GIF87a/89a LZW multi-frame decoder.
   - **`webgl.asm` + `audio.asm` + `pdf.asm`:** SSE2 software 3D triangle rasterizer with 32-bit float Z-buffer, backface culling, Blinn-Phong + rim Gouraud shading & depth-tested wireframe; 4-wide SSE2 polyphonic Web Audio DSP synthesizer + 16-bit PCM WAV export (`--audio-out`); standards-compliant **PDF 1.4** export (`--pdf`, selectable vector text, link annotations, embedded RGB images, verified by `pdfinfo`).
   - **`layout.asm` + `devtools.asm` + `x11.asm`:** Multi-tab raw `/tmp/.X11-unix/X<N>` X11 wire client, `Ctrl+F` live find bar with yellow/orange highlights, and **5-tab `F12` DevTools** (`Elements`, `Network` waterfall with `h3`/`h2`/`X.509`, `Console`, `JIT` live x86-64/SSE2 disassembler for `[JS JIT]` & `[WASM JIT]`, and `Sys` kernel/runtime telemetry).

---

## Honest Comparison & Scope Boundaries

Assemblium is an experimental pure-assembly browser engine — **not** a drop-in Chromium/Firefox replacement for React/Next.js single-page applications.

| Capability | Assemblium v0.4 (Pure x86-64 NASM) | Chromium (Blink + V8) |
|---|---|---|
| Binary size (stripped) | **308.4 KB** static ELF | ~250–350 MB+ |
| Shared library dependencies | **0** (`not a dynamic executable`) | ~80+ shared libraries |
| Cold launch (`--version`) | **0.06–0.10 ms** | ~40–150 ms |
| Peak RSS (`example.com` / `google.com`) | **2.7–2.9 MB** (incl. TrueType font + 4 threads) | ~80–200 MB+ |
| Transport & Crypto | **Live QUIC v1 / HTTP/3** (AES-NI/PCLMULQDQ), HTTP/2, TLS 1.3, fail-closed X.509 | Full TLS/QUIC/HTTP3 suite |
| Vector, Raster & 3D | **TrueType `.ttf`**, **SVG**, PNG, Baseline JPEG, **Animated GIF**, Canvas 2D, **SSE2 3D WebGL**, **PDF 1.4**, **Web Audio** | Full Skia/FreeType/HarfBuzz/ANGLE/Dawn |
| JavaScript & WASM | DOM/JSON/`fetch`/`WebSocket`/Canvas JS subset + **Dual W^X x86-64 JITs (JS + WASM)** | Full ES2025 + TurboFan/Maglev + WASM GC/SIMD |
| Security & OS | Raw `clone`+`futex` threads + pure-syscall `seccomp-bpf` (`--sandbox`) | Multi-process site-isolation + seccomp + namespaces |

### Explicit Limitations (v0.4)
- **JavaScript subset:** Supports objects, arrays, closures, arrow functions, `try`/`catch`, `Math.*`, string methods, `JSON.parse`/`stringify`, `fetch()`, `localStorage`, `document.cookie`, `WebSocket`, dynamic DOM, `<canvas>` 2D/WebGL, `AudioContext`, `requestAnimationFrame`, and `WebAssembly.instantiate`, plus a numeric W^X x86-64 JIT. It does **not** run React, Vue, Next.js, ES modules, `async`/`await`, RegExp, `Proxy`, or full ES2025.
- **WebAssembly subset:** Compiles and executes `wasm32` MVP core instructions (`i32`/`i64`/`f64`, linear memory, structured control flow, exports) via W^X x86-64 JIT with interpreter fallback; does not implement host imports, `call_indirect`/tables, multi-memory, WASM SIMD, or GC proposals.
- **WebGL & Audio subset:** `getContext("webgl")` provides a fixed-function Blinn-Phong + Z-buffer SSE2 3D triangle pipeline (`clearColor`, `clear`, `setMVP`, `setLight`, `setWireframe`, `drawTriangles`, and built-in 3D preset meshes) rather than a GLSL shader compiler; Web Audio supports 4 oscillator waveforms, gain, live oscilloscope waveform readout, and offline 16-bit PCM WAV export (no ALSA/PulseAudio live speaker playback).
- **QUIC/HTTP/3 & X.509 scope:** Implements single-connection QUIC v1 + HTTP/3 + QPACK static table + Huffman with AES-128-GCM (`AES-NI`/`PCLMULQDQ`) and ChaCha20-Poly1305 and fail-closed X.509 (ECDSA P-256/P-384, RSA PKCS#1/PSS) against `/etc/ssl/certs/ca-certificates.crt`; does not implement 0-RTT, connection migration, QPACK dynamic table updates, OCSP stapling, or CRLs.
- **Fonts, Images & CSS:** TrueType rasterizer supports BMP `cmap` format 4 and simple/compound quadratic outlines (no OpenType CFF/GPOS/GSUB shaping or RTL). Progressive JPEG (`SOF2`), WebP, and AVIF fall back to alt text. CSS supports Grid, Flexbox, `position: fixed/sticky`, `border-radius`, and horizontal tables, but not floats, transforms, CSS animations, or media queries.

---

## Build & Usage

### Prerequisites (Linux x86-64)
Only `nasm` and GNU `ld` (`binutils`) are required to build `./assemblium`:

```bash
make              # Builds stripped ./assemblium (308.4 KB) and ./assemblium-debug
make verify       # Verifies ELF size, ldd, and readelf -d
make test         # Runs all 18 test suites (RFC/AES-GCM/QUIC vectors, X.509, live H3/H2, WASM JIT, TTF, SVG, GIF, WebGL, Audio, PDF, seccomp, CDP, MCP)
```

### Interactive X11 GUI
```bash
./assemblium                                              # Opens built-in assemblium://about home page
./assemblium --sandbox "https://www.google.com/?hl=en"    # Live HTTP/3 QUIC v1 + seccomp-bpf sandbox
./assemblium --devtools --devtools-tab 4 demo/webgl.html  # 60 FPS SSE2 3D WebGL + F12 Sys telemetry tab
./assemblium --devtools --devtools-tab 3 demo/wasm_demo.html # WASM->x86-64 JIT Mandelbrot + F12 JIT Disassembler
./assemblium demo/raycaster.html                          # 60 FPS 3D Wolfenstein Raycaster (JS W^X JIT)
./assemblium demo/audio.html                              # Live Web Audio DSP Synthesizer & Oscilloscope
```
- **Shortcuts:** `Ctrl+F` live in-page find · `Ctrl+T` new tab · `Ctrl+W` close tab · `Ctrl+L` URL bar · `F12` toggle 5-tab DevTools · `Alt+Left`/`Alt+Right` history · `Up`/`Down`/`PgUp`/`PgDn`/`j`/`k`/`Space` scroll · `q`/`Ctrl+Q` quit.

### Headless CLI, Pure-ASM Screenshots, PDF 1.4, WAV, Sandbox, Benchmarks, CDP & MCP
```bash
./assemblium --headless --stats "https://www.google.com/?hl=en"
./assemblium --headless --stats --sandbox "https://cloudflare.com/"
./assemblium --headless --screenshot out.png "https://www.google.com/?hl=en"
./assemblium --headless --pdf out.pdf demo/interactive.html
./assemblium --headless --audio-out synth.wav demo/audio.html
./assemblium --js-bench
./assemblium --mcp
./assemblium --headless --remote-debugging-port=9222
bash scripts/bench_12k.sh
bash scripts/bench.sh
```

### `FROM scratch` Docker Image
```bash
docker build -t assemblium .
docker run --rm -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro \
  assemblium --headless --markdown https://example.com/
```

---

## License

MIT — see [LICENSE](LICENSE).
