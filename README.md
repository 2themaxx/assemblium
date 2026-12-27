# Assemblium

**A real, working web browser written in 100% pure hand-written x86-64 Linux Assembly.**

Zero C. Zero `libc`. Zero OpenSSL. Zero `libX11`. Zero `libpng`. Zero `libjpeg`. Zero `zlib`. Zero V8/QuickJS. Zero shared libraries. Raw Linux syscalls only — assembled with `nasm -f elf64` and linked with `ld --nostdlib -static` into a single **156.4 KB** static ELF binary.

![Assemblium Live Demo](demo/assemblium-demo.gif)

---

## Verified Authenticity & Measured Benchmarks

All numbers below are directly reproducible via `make verify`, `make test`, `bash scripts/bench.sh`, and `bash scripts/bench_12k.sh`:

| Metric | Measured Result |
|---|---|
| **Stripped static ELF size** | **160,176 bytes (156.4 KB)** |
| **`FROM scratch` Docker layer** | **156.4 KB** (`FROM scratch` + `COPY assemblium /assemblium`) |
| **Shared libraries (`ldd`)** | `not a dynamic executable` |
| **Dynamic section (`readelf -d`)** | `There is no dynamic section in this file.` |
| **Source code** | **48,148 lines** of hand-written NASM Intel-syntax x86-64 assembly |
| **Cold launch (`--version`, 50 runs)** | **0.079 ms min · 0.094 ms p50 · 0.281 ms p95** |
| **1280×800 headless `--screenshot` (10 runs)** | **3.24 ms min · 3.69 ms p50** (87.2 KB Fixed-Huffman LZ77/RLE PNG, zero X11/libpng) |
| **12,000-row HTML table extraction (`1.01 MB`, `108,010` nodes)** | **10.63 ms min · 12.54 ms p50 · 14.25 ms p95** (12,000 rows exact) |
| **Pure-ASM JS Interpreter vs W^X x86-64 JIT (`--js-bench`)** | **8,964 µs → 77 µs (116×–166× speedup, bit-identical)** |
| **Peak RSS — `https://example.com/`** | **496 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://www.google.com/?hl=en`** | **624 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://news.ycombinator.com/`** | **712 KB** (`TLS 1.3 + X.509 OK + HTTP/2`) |
| **Peak RSS — `https://en.wikipedia.org/wiki/X86-64` (12,154 nodes)** | **3,560 KB (3.48 MB)** (`TLS 1.3 + X.509 OK + HTTP/2`) |

```console
$ ldd ./assemblium
	not a dynamic executable
$ readelf -d ./assemblium

There is no dynamic section in this file.
$ wc -c ./assemblium
160176 ./assemblium
```

---

## Screenshots (All Rendered by Pure x86-64 Assembly)

### `https://www.google.com/?hl=en` — Verified TLS 1.3 + X.509 + HTTP/2 + Inline PLTE PNG Logo
![Google rendered by Assemblium](demo/screenshots/google_gui.png)

### `https://news.ycombinator.com/` — External CSS + Proportional Anti-Aliased Typography
![Hacker News rendered by Assemblium](demo/screenshots/hn_gui.png)

### `https://en.wikipedia.org/wiki/X86-64` — Real Inline Baseline JPEG Photos (`src/render/jpeg.asm`) + `F12` Network Waterfall
![Wikipedia x86-64 with decoded JPEG photos](demo/screenshots/wiki_gui.png)
![Wikipedia F12 DevTools HTTP/2 X.509 Network Waterfall](demo/screenshots/wiki_network_f12.png)

### `demo/interactive.html` — CSS Flexbox + Pure-ASM W^X x86-64 JS JIT + `F12` DevTools (Elements & Console)
![Interactive Demo with F12 Elements & Live JIT Benchmark](demo/screenshots/demo_devtools_elements.png)
![Interactive Demo with F12 Console evaluating fib(20)](demo/screenshots/demo_devtools_console.png)

---

## What's Inside the 156.4 KB Binary

1. **Pure-ASM Networking, Crypto & Security (`src/net/`)**
   - **DNS (`dns.asm`):** Reads `/etc/resolv.conf` (fallback `1.1.1.1`), UDP `A`-record queries with `poll` timeout/retry, CNAME following, and a 16-entry `.bss` DNS cache.
   - **TLS 1.3 (`tls13.asm`):** Full RFC 8446 client over raw TCP syscalls — **X25519** (`RFC 7748`), **4-lane SSE2 ChaCha20-Poly1305** (`RFC 8439`), **SHA-256**, **HKDF**, `getrandom` ephemeral keys, and ALPN `h2`/`http/1.1` negotiation.
   - **Fail-Closed X.509 Verification (`x509.asm`):** Pure-ASM PEM + ASN.1 DER parser, **SHA-384**, unified multi-limb CIOS Montgomery arithmetic, **ECDSA P-256 (`secp256r1`)**, **ECDSA P-384 (`secp384r1`)**, **RSA-PKCS#1 v1.5** & **RSA-PSS** (up to 4096-bit), RFC 6125 wildcard SAN hostname verification, validity-window check via `clock_gettime`, and RFC 8446 `CertificateVerify` against `/etc/ssl/certs/ca-certificates.crt`. Fails closed by default (`--insecure` opt-in for local self-signed servers).
   - **HTTP/2 Multiplexing (`h2.asm`) + HTTP/1.1 (`http.asm`):** RFC 7540 binary framing (`SETTINGS`, `HEADERS`, `DATA`, `WINDOW_UPDATE`, `PING`, `GOAWAY`), RFC 7541 HPACK (static table + 287-byte Appendix B Huffman decoder + dynamic table), concurrent multi-stream fetching for HTML + external CSS + inline images over one TLS 1.3 connection, `TCP_NODELAY`, keep-alive reuse, redirects, chunked decoding, and RFC 1951/1952 **DEFLATE / gzip / zlib** (`inflate.asm`) with slice-by-4 CRC-32 and batched NMAX=5552 Adler-32.
   - **Chrome DevTools Protocol (`cdp.asm`):** `--remote-debugging-port=<N>` bound strictly to `127.0.0.1`, serving `/json/version`, `/json/list`, RFC 6455 WebSockets (**SHA-1** + Base64 handshake), `Browser.getVersion`, `Target.*`, `Page.navigate`, `Page.captureScreenshot`, `DOM.*`, and `Runtime.evaluate`.

2. **DOM, CSS, Mini-JS & W^X x86-64 JIT (`src/dom/`, `src/js/`)**
   - **Arena DOM (`html.asm`):** `mmap`-backed flat node arena (up to 131,072 nodes, demand-paged) with SSE2 (`pcmpeqb` + `pmovmskb` + `bsf`) tag/delimiter/entity scanning and HTML entity/UTF-8 punctuation decoding.
   - **CSS Engine (`css.asm`):** `<style>`, inline `style="..."`, external `<link rel="stylesheet">`, specificity cascade, **CSS Flexbox** (`display: flex`, `flex-direction`, `justify-content`, `align-items`, `flex-wrap`, `gap`, `flex-grow`), smooth `border-radius`, named/hex/`rgb()` colors, and box shorthands.
   - **Mini-JS Interpreter (`vm.asm`) + W^X x86-64 JIT Compiler (`jit.asm`):** DOM-scripting JS subset (`let`/`var`/`const`, loops, functions, recursion, `document.getElementById`/`querySelector`, `.textContent`, `.innerHTML`, `.value`, `.style.*`, `onclick`, `addEventListener("click")`) paired with a strict **W^X** baseline x86-64 JIT (`mmap(PROT_READ|PROT_WRITE)` → emit native x86-64 machine code → `mprotect(PROT_READ|PROT_EXEC)`, never simultaneous `RWX`) with automatic interpreter fallback.

3. **Software Rasterizer, PNG/JPEG Codecs, Raw X11 GUI & `F12` DevTools (`src/render/`)**
   - **PNG Codec (`png.asm`):** Decodes RGB, RGBA, grayscale, grayscale+alpha, and indexed palette (`PLTE` + `tRNS`) PNGs with all 5 scanline unfilters (`None`, `Sub`, `Up`, `Average`, `Paeth`); encodes screenshots with Fixed-Huffman LZ77/RLE DEFLATE.
   - **Baseline JPEG Decoder (`jpeg.asm`):** Pure-ASM `SOF0` JFIF/EXIF decoder (Huffman + dequantization + separable integer 8×8 IDCT + YCbCr→BGRA supporting 4:4:4, 4:2:2, 4:2:0, DRI, and grayscale).
   - **Typography & Framebuffer (`font.asm`, `fb.asm`):** Embedded 4-bit anti-aliased proportional sans-serif glyph atlas rendered with SSE2 division-free alpha blending, crisp 8×16 monospace for `<pre>`/`<code>`/DevTools, SSE2 scanline fills, and smooth circular `border-radius` corners.
   - **Raw X11 Wire Protocol (`x11.asm`), Multi-Tab Chrome (`layout.asm`), & `F12` DevTools (`devtools.asm`):** Direct `/tmp/.X11-unix/X<N>` binary protocol with `MIT-MAGIC-COOKIE-1` `.Xauthority` support, multi-tab strip (`Ctrl+T`/`Ctrl+W`), editable URL bar (`Ctrl+L`), clickable links/forms/buttons, live bottom telemetry HUD, and split-pane `F12` DevTools (**Elements**, **Network** waterfall, **Console** REPL).

---

## Honest Comparison & Scope

Assemblium is an experimental, minimal pure-assembly browser engine — **not** a drop-in Chromium/Firefox replacement for modern React/SPA web applications.

| Capability | Assemblium (Pure x86-64 ASM) | Chromium (Blink + V8) |
|---|---|---|
| Binary size (stripped) | **156.4 KB** static ELF | ~250–350 MB+ |
| Shared library dependencies | **0** (`not a dynamic executable`) | ~80+ shared libraries |
| Cold launch (`--version`) | **0.094 ms** | ~40–150 ms |
| Peak RSS (`example.com` / `google.com`) | **0.5–0.6 MB** | ~80–200 MB+ |
| TLS 1.3 + X.509 + HTTP/2 | Real RFC 8446 / 7540 / 7541 (ChaCha20-Poly1305 + X25519; P-256/P-384/RSA) | Full TLS/QUIC/HTTP3 suite |
| Images | PNG (RGB/RGBA/PLTE/Gray) + Baseline JPEG (`SOF0`) | PNG, Progressive JPEG, WebP, AVIF, SVG, GIF |
| CSS | Cascade, box model, Flexbox, `border-radius`, external CSS | Full CSS3/Grid/Animations/Transforms/WebFonts |
| JavaScript | Minimal DOM-scripting subset + W^X baseline x86-64 numeric JIT | Full ES2025 + TurboFan/Maglev + Web APIs |
| Target pages | Document web, news, wikis, forms, classic sites, headless extraction, CDP | Full SPA/WebGL/WebRTC/streaming web |

### Explicit Limitations (v0.2)
- **JavaScript engine:** Supports a minimal DOM-scripting subset (variables, 64-bit ints, strings, booleans, loops, functions, basic DOM/style/click APIs) plus a numeric W^X x86-64 JIT. It does **not** run React, Vue, Next.js, ES modules, Promises, `fetch()`, or full ES2025.
- **TLS 1.3 cipher & cert scope:** Negotiates `TLS_CHACHA20_POLY1305_SHA256` with `X25519` (supported by Google, Cloudflare, Fastly, Wikipedia, Let's Encrypt/nginx/OpenSSL); does not implement AES-GCM, OCSP stapling, or CRL revocation checking. Verifies ECDSA P-256, ECDSA P-384, and RSA (PKCS#1 v1.5 & PSS) chains against `/etc/ssl/certs/ca-certificates.crt`.
- **Images & fonts:** Decodes PNG (non-interlaced) and Baseline JPEG (`SOF0`); progressive JPEGs (`SOF2`), WebP, AVIF, and SVG fall back to alt text. Text rendering uses embedded ASCII proportional AA sans-serif and 8×16 monospace glyphs (non-Latin scripts are omitted).
- **CSS:** Supports cascade, colors, margins/padding, Flexbox, and `border-radius`; does not implement CSS Grid, floats, `position: absolute/fixed`, or media queries.

---

## Source Tree

```text
include/
  syscall.inc           Raw Linux x86-64 syscall numbers & constants
  abi.inc               Shared struct layouts (DOM, CSS, TLS, H2, Layout, Tabs, DevTools)
src/
  main.asm              ELF _start, CLI flags, multi-tab state, H2 subresource batching, GUI loop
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
  dom/
    html.asm            SSE2-accelerated HTML5 tokenizer & mmap arena DOM
    css.asm             CSS parser, specificity cascade, Flexbox, border-radius, external sheets
  js/
    vm.asm              Pure-ASM mini-JS interpreter + DOM/event bindings
    jit.asm             Strict W^X x86-64 baseline JIT compiler (mmap RW -> mprotect RX)
  render/
    png.asm             PNG decoder (all 5 unfilters + PLTE) & Fixed-Huffman LZ77/RLE PNG encoder
    jpeg.asm            Baseline JPEG (SOF0) decoder (Huffman + integer 8x8 IDCT + YCbCr->BGRA)
    font.asm            4-bit AA proportional sans-serif atlas + 8x16 monospace font
    fb.asm              SSE2 32-bit BGRA framebuffer, alpha-blended text, smooth rounded rects
    layout.asm          Box/inline/Flexbox layout, multi-tab chrome, live telemetry HUD
    devtools.asm        F12 split-pane DevTools drawer (Elements, Network waterfall, Console REPL)
    x11.asm             Raw X11 binary wire protocol over AF_UNIX + MIT-MAGIC-COOKIE-1
  cli/
    markdown.asm        Headless Markdown, plain-text, and resolved link extractors
```

---

## Build & Usage

### Prerequisites (Linux x86-64)
Only `nasm` and GNU `ld` (`binutils`) are required to build `./assemblium`:

```bash
make              # Builds stripped ./assemblium (156.4 KB) and ./assemblium-debug
make verify       # Verifies ELF size, ldd, and readelf -d
make test         # Runs full RFC crypto, X.509 fail-closed, HTTP/2, JPEG/PNG, JIT, CDP & live tests
```

### Interactive X11 GUI
```bash
./assemblium "https://www.google.com/?hl=en"
./assemblium --devtools demo/interactive.html
```
- **Shortcuts:** `Ctrl+T` new tab · `Ctrl+W` close tab · `Ctrl+L` focus URL bar · `F12` toggle DevTools · `Alt+Left`/`Alt+Right` history · `Up`/`Down`/`PgUp`/`PgDn`/`j`/`k`/`Space` scroll · `q`/`Ctrl+Q` quit.

### Headless CLI, Pure-ASM Screenshots & Benchmarks
```bash
# Headless Markdown / text / links / telemetry
./assemblium --headless --markdown https://news.ycombinator.com/
./assemblium --headless --stats https://en.wikipedia.org/wiki/X86-64

# Headless 1280x800 PNG screenshot (zero X11, zero Xvfb, zero libpng)
./assemblium --headless --screenshot out.png "https://www.google.com/?hl=en"

# Pure-ASM JS Interpreter vs Native W^X x86-64 JIT benchmark
./assemblium --js-bench

# Reproducible 12,000-row HTML table extraction & full benchmark suite
bash scripts/bench_12k.sh
bash scripts/bench.sh
```

### Chrome DevTools Protocol (CDP)
```bash
./assemblium --headless --remote-debugging-port=9222
# Or run the included zero-dependency Python WebSocket CDP demo:
python3 tests/test_cdp.py ./assemblium
```

### `FROM scratch` Docker Image (macOS / Windows / Linux)
```bash
docker build -t assemblium .
docker run --rm assemblium --headless --markdown https://example.com/
docker run --rm -v "$PWD:/out" assemblium --headless --screenshot /out/google.png "https://www.google.com/?hl=en"
```
*(Note: for fail-closed X.509 verification inside a `FROM scratch` container, bind-mount host CA certs via `-v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro`.)*

---

## License

MIT — see [LICENSE](LICENSE).
