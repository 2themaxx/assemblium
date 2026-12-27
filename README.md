# Assemblium

**A real, working web browser written in 100% pure x86-64 NASM assembly (authored directly in NASM — zero C/Rust compilers, zero libc, zero external libraries).**

Raw Linux syscalls only — assembled with `nasm -f elf64` and linked with `ld --nostdlib -static` into a single **216.4 KB** static ELF binary with TLS 1.3 + fail-closed X.509, HTTP/2 multiplexing, PNG + Baseline JPEG decoders, HTML5 `<canvas>` 2D, CSS Flexbox, a pure-ASM JavaScript engine with a strict **W^X x86-64 JIT compiler**, a pure-ASM **WebAssembly (`wasm32` MVP)** runtime, a multi-tab raw X11 GUI with **`F12` DevTools (including a live x86-64 JIT disassembler)**, Chrome DevTools Protocol (CDP), and a stdio **Model Context Protocol (MCP)** server.

![Assemblium v0.3 Live Demo](demo/assemblium-demo.gif)

---

## Verified Authenticity & Measured Benchmarks

All numbers below are directly reproducible via `make verify`, `make test`, `bash scripts/bench.sh`, and `bash scripts/bench_12k.sh`:

| Metric | Measured Result |
|---|---|
| **Stripped static ELF size** | **221,616 bytes (216.4 KB)** |
| **`FROM scratch` Docker layer** | **216.4 KB** (`FROM scratch` + `COPY assemblium /assemblium`) |
| **Shared libraries (`ldd`)** | `not a dynamic executable` |
| **Dynamic section (`readelf -d`)** | `There is no dynamic section in this file.` |
| **Source code** | **64,477 lines** of pure x86-64 NASM Intel-syntax assembly (zero C/Rust/Go) |
| **Cold launch (`--version`, 50 runs)** | **0.047 ms min · 0.062 ms p50 · 0.180 ms p95** |
| **1280×800 headless `--screenshot` (10 runs)** | **2.74 ms min · 3.16 ms p50** (87.2 KB Fixed-Huffman LZ77/RLE PNG, zero X11/libpng) |
| **12,000-row HTML table extraction (`1.01 MB`, `108,010` nodes)** | **10.61 ms min · 11.04 ms p50 · 12.46 ms p95** (12,000 rows exact) |
| **Pure-ASM JS Interpreter vs W^X x86-64 JIT (`--js-bench`)** | **11,237 µs → 71 µs (158× speedup, bit-identical)** |
| **Pure-ASM WebAssembly (`wasm32`) parity** | **Byte-for-byte identical to V8** across 576,000 RGBA Mandelbrot bytes (`2,026,728` iters) |
| **Peak RSS — `https://example.com/`** | **444 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://www.google.com/?hl=en`** | **632 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://news.ycombinator.com/`** | **652 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://en.wikipedia.org/wiki/X86-64` (12,154 nodes)** | **3,516 KB (3.43 MB)** (`TLS 1.3 + X.509 OK + HTTP/2`) |

```console
$ ldd ./assemblium
	not a dynamic executable
$ readelf -d ./assemblium

There is no dynamic section in this file.
$ wc -c ./assemblium
221616 ./assemblium
```

---

## Visually Verified Screenshots (All Rendered by Pure x86-64 Assembly)

### `assemblium://about` — Built-In Home Page with Live `cpuid` SIMD & ELF Telemetry
![assemblium://about](demo/screenshots/about_gui.png)

### `https://www.google.com/?hl=en` — Verified TLS 1.3 + X.509 + HTTP/2 + Inline PLTE PNG Logo + Latin-1 `©`
![Google rendered by Assemblium](demo/screenshots/google_gui.png)

### `https://news.ycombinator.com/` — Horizontal Table Rows + External CSS + Proportional AA Typography
![Hacker News rendered by Assemblium](demo/screenshots/hn_gui.png)

### `https://en.wikipedia.org/wiki/X86-64` — Real Baseline JPEG Photos (`src/render/jpeg.asm`) + `F12` HTTP/2 Network Waterfall
![Wikipedia x86-64 with decoded JPEG photos](demo/screenshots/wiki_gui.png)
![Wikipedia F12 DevTools HTTP/2 X.509 Network Waterfall](demo/screenshots/wiki_network_f12.png)

### `demo/raycaster.html` — Live 60 FPS `<canvas>` 3D Wolfenstein Raycaster + `F12` Live x86-64 JIT Disassembler
![3D Wolfenstein Raycaster + Live x86-64 JIT Disassembler](demo/screenshots/raycaster_jit.png)

### `demo/wasm_demo.html` — Pure-ASM WebAssembly (`wasm32` MVP) Mandelbrot Rendered onto HTML5 `<canvas>`
![Pure-ASM WebAssembly Mandelbrot on Canvas](demo/screenshots/wasm_canvas.png)

---

## Use Assemblium as a 216 KB Pure-ASM MCP Server (`--mcp`)

Assemblium implements the **Model Context Protocol (MCP)** over stdio (newline-delimited JSON-RPC 2.0: `initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`) with 4 built-in tools:

- **`assemblium_fetch`**: Fetch any URL over fail-closed TLS 1.3 + X.509 + HTTP/2 and return clean Markdown + title + protocol/TLS metadata.
- **`assemblium_links`**: Fetch a URL and return all resolved hyperlinks.
- **`assemblium_screenshot`**: Render a URL in Assemblium's software framebuffer (optional `width`/`height`) and return a real Base64 PNG `image` content block with zero X11, Xvfb, or libpng.
- **`assemblium_eval`**: Load a URL and evaluate a JavaScript expression in Assemblium's pure-ASM JS + W^X x86-64 JIT engine.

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

1. **Networking, Crypto, X.509, HTTP/2, CDP & MCP (`src/net/`)**
   - **`dns.asm`:** Reads `/etc/resolv.conf` (fallback `1.1.1.1`), raw UDP `A`-record queries with `poll` timeout/retry, CNAME following, and a 16-entry `.bss` DNS cache.
   - **`tls13.asm`:** RFC 8446 TLS 1.3 over raw TCP sockets — X25519 (`RFC 7748`), 4-lane SSE2 ChaCha20-Poly1305 (`RFC 8439`), SHA-256, HKDF, `getrandom` ephemeral keys, and ALPN `h2`/`http/1.1` negotiation.
   - **`x509.asm`:** Fail-closed PEM + ASN.1 DER parser, SHA-384, CIOS Montgomery big-integer arithmetic, ECDSA P-256 (`secp256r1`), ECDSA P-384 (`secp384r1`), RSA-PKCS#1 v1.5 & RSA-PSS (up to 4096-bit), RFC 6125 wildcard SAN hostname matching, `clock_gettime` validity checks, and RFC 8446 `CertificateVerify` against `/etc/ssl/certs/ca-certificates.crt` (`--insecure` explicit opt-in for self-signed local servers).
   - **`h2.asm` + `http.asm` + `inflate.asm`:** RFC 7540 HTTP/2 binary framing (`SETTINGS`, `HEADERS`, `DATA`, `WINDOW_UPDATE`, `PING`, `GOAWAY`), RFC 7541 HPACK (static table + 287-byte Appendix B Huffman decoder + dynamic table), concurrent multi-stream fetching for HTML + external CSS + inline images over one TLS 1.3 connection, `TCP_NODELAY`, keep-alive reuse, redirects, chunked decoding, and RFC 1951/1952 DEFLATE/gzip/zlib with slice-by-4 CRC-32 and batched Adler-32.
   - **`cdp.asm` + `mcp.asm`:** `--remote-debugging-port=<N>` (bound strictly to `127.0.0.1`, SHA-1 + Base64 RFC 6455 WebSockets, `Page.*`/`DOM.*`/`Runtime.evaluate`) and `--mcp` stdio JSON-RPC 2.0 MCP server.

2. **DOM, CSS, JS Engine, W^X x86-64 JIT & WebAssembly (`src/dom/`, `src/js/`)**
   - **`html.asm`:** SSE2 (`pcmpeqb` + `pmovmskb` + `bsf`) HTML5 tokenizer & `mmap` arena DOM (up to 131,072 demand-paged nodes) with Latin-1/CP1252 entity & UTF-8 decoding and dynamic DOM mutation (`createElement`/`appendChild`/`removeChild`).
   - **`css.asm`:** `<style>`, inline `style="..."`, external `<link rel="stylesheet">`, specificity cascade, **CSS Flexbox** (`display: flex`, `flex-direction`, `justify-content`, `align-items`, `flex-wrap`, `gap`, `flex-grow`), and smooth `border-radius`.
   - **`vm.asm`:** Pure-ASM JS engine with objects `{k:v}`, arrays `[...]`, closures & lexical scopes, arrow functions, `try`/`catch`/`throw`, `Math.*` (`sin`, `cos`, `sqrt`, `floor`, `abs`, `min`, `max`), string methods, recursive `JSON.parse`/`JSON.stringify`, `fetch(url)` wired directly to TLS 1.3 + HTTP/2, `document.createElement`/`appendChild`/`removeChild`/`classList`/`querySelectorAll`, `setTimeout`, `requestAnimationFrame`, `<canvas>` 2D bindings, `WebAssembly.instantiate`, and frame-boundary arena GC.
   - **`jit.asm`:** Strict **W^X** x86-64 baseline JIT (`mmap(PROT_READ|PROT_WRITE)` → emit native x86-64 machine code → `mprotect(PROT_READ|PROT_EXEC)`, never simultaneous `RWX`) with integer/bitwise/loop/recursive compilation, automatic interpreter fallback, and live introspection for the `F12` JIT Disassembler tab.
   - **`wasm.asm`:** Pure-ASM `wasm32` MVP binary parser & stack VM (`\0asm` v1, Type/Function/Memory/Global/Export/Code/Data sections, bounds-checked linear memory, `i32`/`i64`/SSE2 `f64` ops, structured control flow `block`/`loop`/`if`/`else`/`br`/`br_if`/`call`/`return`).

3. **Rendering, Media Codecs, Raw X11 GUI & `F12` DevTools (`src/render/`)**
   - **`png.asm` + `jpeg.asm`:** Pure-ASM PNG decoder (RGB/RGBA/Gray/PLTE+tRNS, all 5 unfilters), Fixed-Huffman LZ77/RLE PNG encoder, and Baseline JPEG (`SOF0`) decoder (Huffman + separable integer 8×8 IDCT + YCbCr→BGRA for 4:4:4, 4:2:2, 4:2:0, DRI, grayscale).
   - **`font.asm` + `fb.asm` + `canvas.asm`:** 4-bit anti-aliased proportional sans-serif glyph atlas with Latin-1 Supplement (`U+00A0`–`U+00FF`, `©`, `—`, `–`, accented European characters) rendered via SSE2 alpha blending, 8×16 monospace for code/DevTools, SSE2 scanline fills, smooth circular `border-radius`, and HTML5 `<canvas>` 2D pixel buffers.
   - **`layout.asm` + `devtools.asm` + `x11.asm`:** Horizontal `<table>` row alignment, CSS Flexbox, multi-tab chrome (`Ctrl+T`/`Ctrl+W`), raw `/tmp/.X11-unix/X<N>` binary X11 protocol with `MIT-MAGIC-COOKIE-1`, and `F12` split-pane DevTools (**Elements**, **Network** waterfall, **Console** REPL, and **JIT** live x86-64 disassembler).

---

## Honest Comparison & Scope Boundaries

Assemblium is an experimental pure-assembly browser engine — **not** a drop-in Chromium/Firefox replacement for full modern SPA frameworks.

| Capability | Assemblium v0.3 (Pure x86-64 NASM) | Chromium (Blink + V8) |
|---|---|---|
| Binary size (stripped) | **216.4 KB** static ELF | ~250–350 MB+ |
| Shared library dependencies | **0** (`not a dynamic executable`) | ~80+ shared libraries |
| Cold launch (`--version`) | **0.062 ms** | ~40–150 ms |
| Peak RSS (`example.com` / `google.com`) | **0.4–0.6 MB** | ~80–200 MB+ |
| TLS 1.3 + X.509 + HTTP/2 | Real RFC 8446 / 7540 / 7541 (ChaCha20-Poly1305 + X25519; P-256/P-384/RSA) | Full TLS/QUIC/HTTP3 suite |
| Images & Graphics | PNG (RGB/RGBA/PLTE/Gray), Baseline JPEG (`SOF0`), HTML5 `<canvas>` 2D | PNG, Progressive JPEG, WebP, AVIF, SVG, WebGL |
| CSS | Cascade, box model, horizontal tables, Flexbox, `border-radius`, external CSS | Full CSS3/Grid/Animations/Transforms/WebFonts |
| JavaScript & WASM | DOM/JSON/`fetch`/Canvas JS subset + W^X x86-64 numeric JIT + `wasm32` MVP | Full ES2025 + TurboFan/Maglev + WASM GC/SIMD |
| Automation | Built-in stdio MCP server (`--mcp`) + CDP WebSocket (`--remote-debugging-port`) | External CDP / WebDriver |

### Explicit Limitations (v0.3)
- **JavaScript subset:** Supports objects, arrays, closures, arrow functions, `try`/`catch`, `Math.*`, string methods, `JSON.parse`/`stringify`, `fetch()`, dynamic DOM APIs, `<canvas>` 2D, `requestAnimationFrame`, and `WebAssembly.instantiate`, plus a numeric W^X x86-64 JIT. It does **not** run React, Vue, Next.js, ES modules, `async`/`await`, RegExp, `Proxy`, or full ES2025.
- **WebAssembly subset:** Implements `wasm32` MVP core instructions (`i32`/`i64`/`f64`, linear memory, structured control flow, exports); does not yet implement host imports, `call_indirect`/tables, multi-memory, WASM SIMD, or GC proposals.
- **TLS 1.3 cipher & cert scope:** Negotiates `TLS_CHACHA20_POLY1305_SHA256` with `X25519` and verifies ECDSA P-256, ECDSA P-384, and RSA (PKCS#1 v1.5 & PSS) chains against `/etc/ssl/certs/ca-certificates.crt`; does not implement AES-GCM, OCSP stapling, or CRLs.
- **Images, fonts & CSS:** Decodes non-interlaced PNG and Baseline JPEG (`SOF0`); progressive JPEGs (`SOF2`), WebP, AVIF, and SVG fall back to alt text. Embedded anti-aliased glyphs cover ASCII + Latin-1 Supplement (`U+0020`–`U+00FF`, `€`, `•`, `–`, `—`); non-Latin scripts are omitted. CSS does not implement Grid, floats, `position: absolute/fixed`, or media queries.

---

## Source Tree

```text
include/
  syscall.inc           Raw Linux x86-64 syscall numbers & constants
  abi.inc               Shared struct layouts (DOM, CSS, TLS, H2, Canvas, JIT, Tabs, DevTools)
src/
  main.asm              ELF _start, CLI flags, --mcp, assemblium://about, multi-tab & 60 FPS rAF loop
  sys.asm               Raw syscall wrappers, monotonic/realtime clocks, /proc/self telemetry
  mem.asm               mmap page & bump-arena allocators
  util.asm              String, integer, URL parser/resolver/encoder helpers
  net/
    dns.asm             /etc/resolv.conf UDP DNS resolver + 16-entry cache
    x509.asm            PEM/DER parser, SHA-384, Montgomery big-int, ECDSA P-256/P-384, RSA PKCS1/PSS
    tls13.asm           RFC 8446 TLS 1.3, X25519, SSE2 ChaCha20-Poly1305, SHA-256, HKDF, ALPN
    h2.asm              RFC 7540 HTTP/2 multiplexing + RFC 7541 HPACK & Huffman
    inflate.asm         RFC 1951/1952 DEFLATE/zlib/gzip, slice-by-4 CRC-32, batched Adler-32
    http.asm            HTTP/1.1 + HTTP/2 client, keep-alive pool, TCP_NODELAY, redirects, chunked
    cdp.asm             SHA-1, Base64, RFC 6455 WebSocket server, Chrome DevTools Protocol
    mcp.asm             Pure-ASM stdio Model Context Protocol (MCP) JSON-RPC 2.0 server
  dom/
    html.asm            SSE2-accelerated HTML5 tokenizer, Latin-1 decoder & mmap arena DOM
    css.asm             CSS parser, specificity cascade, Flexbox, border-radius, external sheets
  js/
    vm.asm              Pure-ASM JS engine (objects, arrays, closures, JSON, fetch, DOM, Canvas, WASM)
    jit.asm             Strict W^X x86-64 baseline JIT compiler (mmap RW -> mprotect RX)
    wasm.asm            Pure-ASM WebAssembly (wasm32 MVP) binary parser & stack VM
  render/
    png.asm             PNG decoder (all 5 unfilters + PLTE) & Fixed-Huffman LZ77/RLE PNG encoder
    jpeg.asm            Baseline JPEG (SOF0) decoder (Huffman + integer 8x8 IDCT + YCbCr->BGRA)
    font.asm            4-bit AA proportional ASCII + Latin-1 sans-serif atlas + 8x16 monospace font
    fb.asm              SSE2 32-bit BGRA framebuffer, alpha-blended text, smooth rounded rects
    canvas.asm          HTML5 <canvas> 2D pixel buffer engine (SSE2 fillRect, RGBA->BGRA putImageData)
    layout.asm          Horizontal tables, CSS Flexbox, inline spacing, multi-tab chrome, telemetry HUD
    devtools.asm        F12 split-pane DevTools (Elements, Network waterfall, Console, live x86-64 JIT Disasm)
    x11.asm             Raw X11 binary wire protocol over AF_UNIX + MIT-MAGIC-COOKIE-1
  cli/
    markdown.asm        UTF-8 headless Markdown, plain-text, and resolved link extractors
```

---

## Build & Usage

### Prerequisites (Linux x86-64)
Only `nasm` and GNU `ld` (`binutils`) are required to build `./assemblium`:

```bash
make              # Builds stripped ./assemblium (216.4 KB) and ./assemblium-debug
make verify       # Verifies ELF size, ldd, and readelf -d
make test         # Runs RFC crypto, X.509, HTTP/2, JPEG/PNG, JS/fetch, Canvas/JIT, WASM, CDP, MCP & live tests
```

### Interactive X11 GUI
```bash
./assemblium                                  # Opens built-in assemblium://about home page
./assemblium "https://www.google.com/?hl=en"
./assemblium --devtools demo/raycaster.html   # Live 60 FPS 3D Raycaster + F12 JIT Disassembler
./assemblium demo/wasm_demo.html              # Pure-ASM WebAssembly Mandelbrot on <canvas>
```
- **Shortcuts:** `Ctrl+T` new tab · `Ctrl+W` close tab · `Ctrl+L` focus URL bar · `F12` toggle DevTools · `Alt+Left`/`Alt+Right` history · `Up`/`Down`/`PgUp`/`PgDn`/`j`/`k`/`Space` scroll · `q`/`Ctrl+Q` quit.

### Headless CLI, Pure-ASM Screenshots, Benchmarks, CDP & MCP
```bash
./assemblium --headless --markdown https://news.ycombinator.com/
./assemblium --headless --stats https://en.wikipedia.org/wiki/X86-64
./assemblium --headless --screenshot out.png "https://www.google.com/?hl=en"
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
