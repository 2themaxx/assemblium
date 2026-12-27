# Assemblium v0.5

**A real, working Chrome-architecture Linux x86-64 web browser written in 100% pure x86-64 NASM assembly (authored directly in NASM — zero C/Rust/Go compilers, zero libc, zero `libpthread`, zero `libX11`, zero `libwayland-client`, zero FreeType, zero OpenSSL/quiche, zero `libwebp`/`ffmpeg`, zero OpenGL/Mesa, zero `libseccomp`, zero shared libraries).**

Raw Linux syscalls only — assembled with `nasm -f elf64` and linked with `ld --nostdlib -static` into a single **384.4 KB** static ELF binary (fitting **3.7× over** on a 1987 1.44 MB floppy disk!) with:

- **Chrome Multi-Process Site Isolation (`--isolate`):** Browser Compositor + isolated per-tab Renderer processes over `AF_UNIX` `SOCK_SEQPACKET` IPC with zero-copy `memfd_create` + `MAP_SHARED` framebuffers, locked down via raw **Linux Landlock LSM + strict `seccomp-bpf`** (zero `libseccomp`) — a `ud2` crash inside one renderer tab is cleanly isolated while the Browser Compositor and sibling tabs survive.
- **Post-Quantum Hybrid TLS 1.3 (`X25519MLKEM768`, FIPS 203 `0x11EC`) over Live QUIC v1 / HTTP/3 & HTTP/2:** Pure-ASM **Keccak-f[1600] / SHA3-256 / SHA3-512 / SHAKE128 / SHAKE256 + NIST FIPS 203 ML-KEM-768** negotiating live fail-closed Post-Quantum `X25519MLKEM768` + hardware `AES-NI`/`PCLMULQDQ` + X.509 against `google.com`, `cloudflare.com`, `example.com`, `news.ycombinator.com`, and `en.wikipedia.org` (with 1-RTT `X25519` fallback for classical servers).
- **SPA-Capable Pure-ASM JS Engine & Dual Strict W^X x86-64 JITs (JS + Full `wasm32` MVP):** Prototypes, `class`/`extends`/`super`/`new`/`this`, `Promise` + microtask queue + `async`/`await`, `Map`/`Set`, TypedArrays (`ArrayBuffer`, `Uint8Array`, `Int32Array`, `Float64Array`), pure-ASM NFA `RegExp`, `URL`/`URLSearchParams`/`FormData`, `MutationObserver`, `ShadowDOM` — booting a real Preact/React-architecture Virtual DOM TodoMVC SPA (`demo/spa_app.html`) AND JIT-compiling **playable 60 FPS DOOM E1M1 (`.wasm`)** directly to native `PROT_READ|PROT_EXEC` x86-64 at **~710–758 FPS**!
- **Modern CSS3, W3C Acid1, WOFF Web Fonts & Pure-ASM VP8 (`WebP` + `<video>` WebM):** CSS variables (`var(--x)`), `calc()`, `@media`, `::before`/`::after`, `z-index`, `opacity`, `box-shadow`, 2D `transform`, `@keyframes`, `box-sizing: border-box`, floats/clearance (**W3C Acid1 pass**), `@font-face` WOFF 1.0 → TrueType Bezier AA rasterizer, and RFC 6386 VP8 decoding **live WebP images** (`46.55 dB PSNR`) and **EBML/Matroska WebM `<video>`** (`45.13 dB PSNR`).
- **Stock Playwright `connectOverCDP()` + MCP stdio + Native Raw Wayland & Raw X11:** Unmodified stock `playwright-core` `chromium.connectOverCDP` drives Assemblium (`goto`, `title`, `evaluate`, `screenshot`), alongside a built-in `--mcp` stdio server, raw `/tmp/.X11-unix/X<N>` X11 wire client, native raw Wayland (`wl_registry`/`wl_shm`/`xdg_toplevel`/`wl_seat`) wire client (`--display auto|wayland|x11`), SSE2 software 3D `WebGL`, Web Audio DSP/WAV, Print-to-PDF 1.4, and **5-tab `F12` DevTools** (`Elements`, `Network` with `PQ+X.509`, `Console`, live x86-64/SSE2 `JIT` Disassembler, and live OS `Sys` Isolation telemetry).

![Assemblium v0.5 1080p Live Demo](demo/assemblium-demo.gif)

---

## Verified Authenticity & Measured Benchmarks

All numbers below are directly reproducible via `make verify`, `make test`, `bash scripts/bench.sh`, and `bash scripts/bench_12k.sh`:

| Metric | Measured Result |
|---|---|
| **Stripped static ELF size** | **393,656 bytes (384.4 KB)** |
| **`FROM scratch` Docker layer** | **384.4 KB** (`FROM scratch` + `COPY assemblium /assemblium`) |
| **Shared libraries (`ldd`)** | `not a dynamic executable` |
| **Dynamic section (`readelf -d`)** | `There is no dynamic section in this file.` |
| **Source code** | **114,946 lines** of pure x86-64 NASM Intel-syntax assembly across 45 `.asm`/`.inc` files |
| **Cold launch (`--version`, 50 runs)** | **0.043 ms min · 0.051 ms p50 · 0.131 ms p95** |
| **1280×800 headless `--screenshot` (TrueType AA)** | **3.80 ms min · 4.04 ms p50** (121.3 KB PNG, zero X11/libpng/FreeType) |
| **12,000-row HTML table extraction (`1.01 MB`, `108,010` nodes)** | **9.31 ms min · 10.63 ms p50 · 11.97 ms p95** (12,000 rows exact) |
| **Pure-ASM JS Interpreter vs W^X x86-64 JS JIT (`--js-bench`)** | **16,440 µs → 65 µs (252× speedup, bit-identical `1002505`)** |
| **WASM Interpreter vs W^X x86-64 WASM JIT (`mandelbrot.wasm`)** | **124.9 ms → 22.4 ms (5.6× speedup, 100% byte-identical across 576,000 RGBA bytes)** |
| **WASM Interpreter vs W^X x86-64 WASM JIT (`doom.wasm` 480×300)** | **17.9 ms → 1.32 ms (13.5× speedup, 758 FPS, 13/13 funcs RX JIT)** |
| **SSE2 3D WebGL Rasterizer (`demo/webgl.html`, 916 tris)** | **1.15 ms/frame** (60 FPS locked in GUI rAF loop, 54,960 tris/sec) |
| **Pure-ASM VP8 Decoder Accuracy (`vp8.asm`)** | **46.55 dB PSNR** (`ffmpeg` WebP) · **45.13 dB PSNR** (`demo/clip.webm` 18 keyframes) |
| **Live Post-Quantum `X25519MLKEM768` + `h3` — `https://www.google.com/?hl=en`** | **200 OK · PQ X25519MLKEM768 · h3 · X.509 OK · 3.0 MB RSS** |
| **Live Post-Quantum `X25519MLKEM768` + `h3` — `https://cloudflare.com/`** | **200 OK (301→200) · PQ X25519MLKEM768 · h3 · X.509 OK · 6.2 MB RSS** |
| **Live Post-Quantum `X25519MLKEM768` + `h2` — `https://news.ycombinator.com/`** | **200 OK · PQ X25519MLKEM768 · h2 · X.509 OK · 3.1 MB RSS** |
| **Live Post-Quantum `X25519MLKEM768` + `h2` — `https://en.wikipedia.org/wiki/X86-64`** | **200 OK · PQ X25519MLKEM768 · h2 · X.509 OK · 6.1 MB RSS · 12,201 nodes** |
| **Chrome Multi-Process Site Isolation (`--test-isolation`)** | 2 isolated renderers (`Landlock + seccomp + memfd`); Tab 0 `ud2` crash caught, Tab 1 alive |
| **Stock Playwright `connectOverCDP()` (`tests/test_playwright.py`)** | Unmodified `playwright-core`: `goto`, `title`, `evaluate('21 * 2') == 42`, `screenshot` PNG |

```console
$ ldd ./assemblium
	not a dynamic executable
$ readelf -d ./assemblium

There is no dynamic section in this file.
$ wc -c ./assemblium
393656 ./assemblium
```

---

## Visually Verified Screenshots (100% Rendered by Pure x86-64 Assembly)

### `assemblium://about` — Built-In v0.5 Home Page (TrueType AA + CSS Grid + Site Isolation + `seccomp-bpf`)
![assemblium://about v0.5](demo/screenshots/about_gui.png)

### `https://www.google.com/?hl=en` — Live **Post-Quantum `X25519MLKEM768` + HTTP/3 + X.509 OK** + TrueType Font
![Google over live Post-Quantum HTTP/3 QUIC v1](demo/screenshots/google_pq_h3.png)

### `https://news.ycombinator.com/` — Live **Post-Quantum HTTP/2** + Horizontal Table + Live `Ctrl+F` Find Bar
![Hacker News with PQ HTTP/2 and Ctrl+F](demo/screenshots/hn_gui.png)

### `https://en.wikipedia.org/wiki/X86-64` — Decoded JPEG Photos + `F12` Network Waterfall with **`PQ+X.509`** Badges
![Wikipedia x86-64 with PQ+X.509 Network Waterfall](demo/screenshots/wiki_pq_h3.png)

### `demo/acid1.html` — W3C CSS1 Acid1 Box Model, Floats (`left`/`right`/`clear: both`), & Concentric `calc()` Pass
![W3C Acid1 CSS Compliance Test](demo/screenshots/acid1.png)

### `demo/spa_app.html` — Preact/React-Architecture Virtual DOM TodoMVC SPA (`class`/`extends`, `async`/`await`, `RegExp`, `Map`)
![Pure-ASM Virtual DOM TodoMVC SPA](demo/screenshots/spa_todomvc.png)

### `demo/doom.html` — Playable 60 FPS DOOM E1M1 (`wasm32`) + `F12` `JIT` Live x86-64 Disassembler (`1,405 µs/frame`)
![Playable 60 FPS DOOM E1M1 with live WASM JIT Disassembler](demo/screenshots/doom_wasm_jit.png)

### `demo/webgl.html` — 60 FPS SSE2 Software 3D WebGL + `F12` `Sys` Tab (Site Isolation + Landlock + `seccomp-bpf`)
![WebGL 3D Torus and Icosahedron with F12 Sys Site Isolation Tab](demo/screenshots/webgl_3d.png)

---

## Drive Assemblium with Stock Playwright (`connectOverCDP`)

```javascript
const { chromium } = require("playwright-core");

// Start Assemblium: ./assemblium --headless --remote-debugging-port=9222
const browser = await chromium.connectOverCDP("http://127.0.0.1:9222");
const page = browser.contexts()[0].pages()[0];
await page.goto("https://example.com/");
console.log("Title:", await page.title());
console.log("Eval:", await page.evaluate("21 * 2"));
await page.screenshot({ path: "assemblium_pw.png" });
await browser.close();
```

---

## Use Assemblium as a 384 KB Pure-ASM MCP Server (`--mcp`)

Drop this into your **Claude Code**, **Cursor**, or **Codex** `mcpServers` config (`assemblium_fetch`, `assemblium_links`, `assemblium_screenshot`, `assemblium_eval` over live Post-Quantum HTTP/3 + X.509):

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

## Architecture Overview (45 Pure x86-64 NASM Files)

1. **OS Isolation, IPC, Multithreading & Sandboxing (`src/sys.asm`, `src/sys/`, `src/mem.asm`)**
   - **`isolation.asm` + `ipc.asm`:** Chrome-style multi-process site isolation (`fork` + `AF_UNIX` `SOCK_SEQPACKET` + `SCM_RIGHTS` FD passing + zero-copy `memfd_create` `MAP_SHARED` framebuffers), raw **Landlock LSM** (`landlock_create_ruleset` / `landlock_add_rule` / `landlock_restrict_self`, read-only `/usr/share/fonts`) + strict 20-instruction renderer `seccomp-bpf` allowlist, graceful `CLONE_NEWUSER`/`CLONE_NEWNET` probe when permitted by host kernel, and crash isolation/recovery.
   - **`threads.asm` + `sys.asm`:** Raw Linux `clone` + `futex` 4-worker thread pool (zero `libpthread`), atomic syscall telemetry counter, and `--sandbox` 30-syscall `seccomp-bpf` allowlist.

2. **Post-Quantum Crypto, QUIC v1 / HTTP/3, TLS 1.3, X.509, HTTP/2, Playwright CDP & MCP (`src/net/`)**
   - **`mlkem768.asm`:** Keccak-f[1600], SHA3-256, SHA3-512, SHAKE128, SHAKE256, and NIST FIPS 203 ML-KEM-768 (`NTT`/`InvNTT`, `SampleNTT`, `SamplePolyCBD_2`, KeyGen, Encaps, Decaps with constant-time implicit rejection).
   - **`quic.asm` + `h3.asm` + `tls13.asm` + `x509.asm` + `h2.asm` + `http.asm` + `inflate.asm` + `dns.asm`:** Hybrid `X25519MLKEM768` (`0x11EC`) with multi-packet QUIC Initial ClientHello fragmentation, hardware `AES-NI` + `PCLMULQDQ` AES-128-GCM, 4-lane SSE2 ChaCha20-Poly1305, fail-closed X.509 (ECDSA P-256/P-384, RSA PKCS#1/PSS), HTTP/3 + QPACK, HTTP/2 + HPACK, Cookie jar, and DNS cache.
   - **`cdp.asm` + `mcp.asm`:** Stock Playwright `connectOverCDP` (`/json/version`, `/devtools/browser/1`, `sessionId` routing, 64-bit WebSocket frames up to 1 MB, `Target.*`/`Page.*`/`Runtime.*`/`DOM.*`) and `--mcp` stdio JSON-RPC 2.0 server.

3. **SPA JavaScript Engine, NFA RegExp, Full `wasm32` MVP & Dual W^X x86-64 JITs (`src/js/`)**
   - **`regex.asm` + `vm.asm` + `jit.asm`:** Pure-ASM NFA `RegExp`, prototypes, `class`/`extends`/`super`/`new`/`this`, `Promise` + microtask queue + `async`/`await`, `Map`/`Set`, TypedArrays, `URL`/`URLSearchParams`/`FormData`, `MutationObserver`, `ShadowDOM`, `fetch()`, `JSON`, `localStorage`, `WebSocket`, `<canvas>` 2D/WebGL, `AudioContext`, and W^X x86-64 JS JIT.
   - **`wasm.asm` + `wasm_jit.asm`:** Full `wasm32` MVP (`Table`/`Element`/`call_indirect`, `memory.size`/`grow`, active `data` segments, SSE `f32` + `f64`, `i64` rotates, sign-extension, `select`) compiled to native `PROT_RX` x86-64 machine code and registered live as `[WASM JIT]` in `F12`.

4. **CSS3, TrueType + WOFF, VP8 (`WebP` + WebM), SVG/PNG/JPEG/GIF, SSE2 3D WebGL, Web Audio, PDF 1.4, Raw X11 & Raw Wayland (`src/dom/`, `src/render/`, `src/media/`)**
   - **`html.asm` + `css.asm` + `layout.asm`:** SSE2 HTML5 tokenizer, CSS3 (`var()`, `calc()`, `@media`, `@font-face`, `::before`/`::after`, `z-index`, `opacity`, `box-shadow`, `transform`, `@keyframes`, `border-box`, floats/clearance for W3C Acid1, Grid, Flexbox, `fixed`/`sticky`), `Ctrl+F` find bar, `PQ X25519MLKEM768` HUD, and Crash Recovery Banner.
   - **`ttf.asm` + `woff.asm` + `font.asm`:** TrueType `.ttf` Bezier AA rasterizer + WOFF 1.0 unwrapper + embedded Latin-1 bitmap AA fallback.
   - **`vp8.asm` + `svg.asm` + `png.asm` + `jpeg.asm` + `gif.asm` + `webgl.asm` + `audio.asm` + `pdf.asm`:** RFC 6386 VP8 keyframe decoder for WebP images & EBML/Matroska WebM `<video>`, SVG vector rasterizer, PNG, Baseline JPEG, Animated GIF, SSE2 3D WebGL Z-buffer rasterizer, Web Audio DSP/WAV, and PDF 1.4 export.
   - **`x11.asm` + `wayland.asm` + `devtools.asm`:** Raw X11 wire client, native raw Wayland wire client (`wl_registry`, `wl_compositor`, `wl_shm` via `SCM_RIGHTS` `memfd`, `xdg_wm_base`/`xdg_toplevel`, `wl_seat`), and 5-tab `F12` DevTools.

---

## Honest Comparison & Scope Boundaries

Assemblium is an experimental pure-assembly browser engine — **not** a drop-in Chromium/Firefox replacement for arbitrary production websites.

| Capability | Assemblium v0.5 (Pure x86-64 NASM) | Chromium (Blink + V8) |
|---|---|---|
| Binary size (stripped) | **384.4 KB** static ELF | ~250–350 MB+ |
| Shared library dependencies | **0** (`not a dynamic executable`) | ~80+ shared libraries |
| Cold launch (`--version`) | **0.051 ms** | ~40–150 ms |
| Peak RSS (`example.com` / `google.com`) | **2.8–3.0 MB** (incl. TrueType + 4 threads) | ~80–200 MB+ |
| Security & Transport | **Post-Quantum `X25519MLKEM768` + QUIC v1 / HTTP/3**, X.509, **Landlock + `seccomp-bpf` + Multi-Process Isolation** | Full PQ TLS/QUIC + multi-process site isolation |
| Display & Media | **Raw X11 & Raw Wayland**, **TrueType + WOFF**, **VP8 WebP/WebM**, SVG, PNG, JPEG, GIF, **SSE2 3D WebGL**, **PDF 1.4**, **Web Audio** | Full Ozone/Skia/FreeType/HarfBuzz/FFmpeg/ANGLE |
| JS & WebAssembly | **SPA JS (`class`, `Promise`/`async`, `Map`/`Set`, TypedArrays, NFA `RegExp`, ShadowDOM) + Dual W^X x86-64 JITs (JS + Full `wasm32` MVP)** | Full ES2025 + TurboFan/Maglev + WASM GC/SIMD |
| Automation | **Stock Playwright `connectOverCDP()` + MCP stdio (`--mcp`)** | Full CDP / BiDi |

### Explicit Limitations (v0.5)
- **JavaScript subset:** Runs component-based Virtual DOM SPAs (`class`/`extends`, `Promise`/`async`/`await`, `Map`/`Set`, TypedArrays, NFA `RegExp`, `URL`, `MutationObserver`, `ShadowDOM`, `fetch`, `JSON`, `localStorage`, `WebSocket`), plus a numeric W^X x86-64 JIT. Does **not** implement ES modules (`import`/`export`), `Proxy`/`Reflect`, `Symbol`, generators (`function*`), `WeakMap`, or unmodified mega-bundles like full production React 19 / Next.js / Webpack apps.
- **Playwright CDP subset:** Verified with unmodified stock `playwright-core` `chromium.connectOverCDP` for `goto`, `title`, `evaluate`, `screenshot`, and DOM inspection; does not implement network interception (`page.route`), multi-frame OOPIF targeting, or full Playwright auto-waiting locator engines.
- **VP8 / WebM & WebGL subset:** `vp8.asm` decodes RFC 6386 VP8 keyframes (`-g 1` WebM clips and lossy `VP8 ` WebP images); lossless `VP8L`, animated WebP, inter-predicted VP8 P-frames, VP9, AV1, and audio tracks in WebM are not implemented. `getContext("webgl")` provides a fixed-function Blinn-Phong + Z-buffer SSE2 3D triangle pipeline rather than a GLSL shader compiler.
- **WebAssembly subset:** Compiles and executes full `wasm32` MVP core instructions (`call_indirect`, `memory.grow`, `f32`/`f64`, `i64`, `select`, sign-extension, `data` segments — running our 19.9 KB standalone E1M1 DOOM `.wasm` at 758 FPS); does not implement arbitrary host imports (WASI), multi-memory, WASM SIMD128, or GC proposals.
- **Wayland & Isolation scope:** Raw Wayland client implements `wl_compositor`, `wl_shm`, `xdg_wm_base`/`xdg_toplevel`, and `wl_seat` (verified against a loopback Wayland compositor socket; no EGL/dmabuf or fractional scaling). Site isolation locks renderers with Landlock LSM + strict `seccomp-bpf` + `memfd` SHM (attempting `CLONE_NEWUSER`/`CLONE_NEWNET` when permitted by host sysctls).

---

## Build & Usage

```bash
make              # Builds stripped ./assemblium (384.4 KB) and ./assemblium-debug
make verify       # Verifies ELF size, ldd, and readelf -d
make test         # Runs all 23 test suites (FIPS 203 ML-KEM-768, live PQ H3/H2, Site Isolation, Wayland, Playwright, DOOM WASM JIT, SPA, Acid1, VP8, WebGL, PDF, MCP)
```

### Interactive GUI (Raw X11 or Raw Wayland)
```bash
./assemblium --isolate --sandbox                                # Built-in assemblium://about v0.5
./assemblium "https://www.google.com/?hl=en"                    # Live Post-Quantum X25519MLKEM768 + HTTP/3
./assemblium --devtools --devtools-tab 3 demo/doom.html         # Playable 60 FPS DOOM E1M1 + F12 WASM JIT Disasm
./assemblium demo/spa_app.html                                  # Virtual DOM TodoMVC SPA
./assemblium demo/acid1.html                                    # W3C Acid1 CSS Compliance Test
./assemblium demo/video.html                                    # Pure-ASM VP8 WebM <video> + CSS3
./assemblium --isolate --sandbox --devtools --devtools-tab 4 demo/webgl.html
./assemblium --display wayland assemblium://about               # Force native raw Wayland wire protocol
```

### Headless CLI, Playwright CDP, MCP, PDF 1.4, WAV & Benchmarks
```bash
./assemblium --test-isolation
./assemblium --headless --stats "https://www.google.com/?hl=en"
./assemblium --headless --screenshot out.png demo/doom.html
./assemblium --headless --pdf out.pdf demo/acid1.html
./assemblium --headless --audio-out synth.wav demo/audio.html
./assemblium --headless --remote-debugging-port=9222            # Connect with stock Playwright connectOverCDP!
./assemblium --mcp                                              # Connect from Claude Code / Cursor / Codex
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
