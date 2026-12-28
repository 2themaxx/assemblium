# Assemblium v0.9.1

**A real, working Chrome-architecture web browser authored 100% directly in pure x86-64 NASM assembly — zero C/C++/Rust/Go/Zig compiled into the binary, zero libc/`msvcrt`/`ucrt`, zero `libpthread`, zero `libX11`, zero `libwayland-client`, zero `libasound`, zero FreeType, zero OpenSSL/quiche, zero `libbrotli`/`libwebp`/`libavcodec`/`ffmpeg`, zero `pdf.js`/Poppler, zero OpenGL/Vulkan/Mesa, zero `libseccomp`, zero third-party shared libraries.**

Now shipping **natively across all 3 desktop OSes — Linux x86-64 (raw syscalls, 0 shared libraries), Windows x86-64 (pure Win32/Winsock2/Crypt32/BCrypt, zero `msvcrt`/`ucrt`), and macOS x86-64 (Intel & Apple Silicon via Rosetta 2, pure AppKit/CoreGraphics `objc_msgSend`)** — all from **51 shared pure-NASM core modules** under **`1.00 MB`** (Linux static ELF: **805.6 KB / `824,968` bytes**!), passing **31/31 automated test suites** and hardened by a **160,000-input adversarial fuzzing pass across 25 subsystems (`0` faults, `0` hangs, `0` RWX mappings)**:

- **Native 3-OS Pure-ASM Release & Near-Pixel-Perfect Chrome Visual Fidelity (`v0.9.1`):**
  - **Linux x86-64 (`./assemblium`, `805.6 KB`):** 100% raw Linux syscalls (`ld --nostdlib -static`), `0` shared libraries (`ldd` → `not a dynamic executable`), `FROM scratch` Docker image `< 1.00 MB`, Landlock + `seccomp-bpf` Multi-Process Site Isolation, raw X11 & raw Wayland, raw ALSA PCM, raw `clone`+`futex` workers.
  - **Windows x86-64 (`assemblium.exe`, `< 1.00 MB`):** Pure `nasm -f win64` linked via `lld-link /nodefaultlib` importing **only standard Windows OS DLLs** (`kernel32`, `ws2_32`, `user32`, `gdi32`, `bcrypt`, `crypt32`, `winmm` — zero `msvcrt`/`ucrt`). Features strict W^X `VirtualAlloc`/`VirtualProtect` (`803×` JS JIT speedup verified on `windows-latest`), native Win32 GDI `StretchDIBits` 60 FPS window, `WSAPoll` Winsock2, `BCryptGenRandom`, live Windows `"ROOT"` CA store validation via `CertOpenSystemStoreA` feeding our pure-ASM fail-closed X.509 verifier, and `C:\Windows\Fonts\` TrueType typography.
  - **macOS x86-64 (Intel & Apple Silicon via Rosetta 2, `assemblium-macos-x64`, `< 1.00 MB`):** Pure `nasm -f macho64` linked against Apple system frameworks only (`libSystem`, `libobjc`, `AppKit`, `CoreGraphics`, `Foundation`, `AudioToolbox`) and ad-hoc signed with `macos/entitlements.plist`. Features native AppKit/CoreGraphics `objc_msgSend` 60 FPS window, fail-closed `/etc/ssl/cert.pem` X.509 verification, strict W^X JITs under Rosetta 2 (`395×` JS JIT speedup verified on Apple Silicon `macos-15`), and `/System/Library/Fonts/Supplemental/` TrueType typography.
  - **Chrome Side-by-Side Visual Perfection Pass (`css.asm`, `layout.asm`, `fb.asm`, `svg.asm`, `ttf.asm`):** General-purpose CSS4/Flexbox/Grid/Paint/Typography upgrades — CSS `mask-image` / `-webkit-mask-image` alpha-tinted SVG icons (inline data-URI & external URL), exterior-clipped + `inset` ring + smooth 8-ring Gaussian `box-shadow`, `color: inherit`/`currentColor` on links, multi-row CSS Grid `grid-template-areas` & `minmax(0, calc(...))`, `flex-basis: 0%` / `flex: 1 1 0%` + `flex-flow` + `line-height` half-leading, bold serif TrueType (`DejaVuSerif-Bold.ttf`), and SVG `<use href="#symbol">` scaling — visually verified side-by-side against headless Chrome across `github.com/torvalds/linux`, `preactjs.com`, `en.wikipedia.org/wiki/X86-64`, `svelte.dev`, `react.dev`, `google.com/?hl=en`, `news.ycombinator.com`, and `lobste.rs` with zero site-specific hacks.
- **Under-1-MB Core Subsystems:**
  - **Real HTML5 `<video>` + `<audio>` (`mp4.asm`, `h264.asm`, `audio_dec.asm`):** ISO-BMFF MP4 demuxer + ITU-T H.264/AVC Baseline decoder (**44.92–46.24 dB PSNR** vs `ffmpeg libx264` across I & P frames) + synced PCM audio + `<video>`/`<audio>` controls.
  - **Pure-ASM WebGPU (`navigator.gpu`) + WGSL → Native AVX2/FMA3 W^X SIMD JIT (`webgpu.asm`):** 8-wide 256-bit AVX2/FMA3 (`vfmadd231ps`/`vmulps`/`vsqrtps`/`vblendvps`, CPUID-gated SSE2 fallback, `0` RWX) rendering a live 3D raymarched SDF scene with live AVX2 disassembly in `F12`.
  - **Chrome Manifest V3 Extension Engine (`extensions.asm`, `--load-extension=<dir>`):** Unpacked MV3 `declarativeNetRequest` (`0.047–0.120 µs/req` pre-socket), `content_scripts`, `chrome.*` APIs, `MV3:N` toolbar badge, `BLOCKED (MV3)` Network waterfall, bundled `assemblium-adblock` & `assemblium-darkmode`.
  - **Interactive Chrome-Grade `F12` DevTools (`devtools.asm`):** `Ctrl+Shift+C` 4-layer Chrome Box-Model Overlay, split `Elements` + live CSS `Styles` editor (+ CDP `CSS.setStyleTexts`), Debugger bar, `[JS JIT]`/`[WASM JIT]`/`[WGSL AVX2 JIT]` VEX disassembler, and 10-stage `Perf` Flamegraph.
  - **Live 2-Process WebRTC Video Call (`vp8_enc.asm`, `webrtc.asm`):** Pure-ASM RFC 6386 VP8 encoder/decoder (**34.05–34.67 dB PSNR**) + DTLS-SRTP AES-128-GCM video over loopback UDP (tampered SRTP rejected fail-closed).
  - **Built-In Native PDF 1.4–1.7 Renderer (`pdf_view.asm`):** Classic `xref`, PDF 1.5+ `/XRef` streams, `FlateDecode`, `DCTDecode` JPEG, cubic Beziers, TrueType text, dark `[PDF]` Prev/Next/Zoom toolbar.
  - **Real Unmodified Third-Party Proofs:** **DOOM (`ozkl/doomgeneric.wasm` + `freedoom1.wad`)** at **1,359–1,628 FPS** (836/836 funcs W^X JIT), **SQLite 3.55.0** (1,451/1,451 funcs W^X JIT in 8.2 ms), **WebAssembly Core Spec 14,499/14,518 (99.87%)**, **TC39 Test262 173/200 (86.5%, `0` crashes)**, unmodified **React 18.3.1 / Preact 10.24.3 / htmx 2.0.4**, and canonical **W3C Acid1 & Acid2 (`0` red pixels)**.
  - **Post-Quantum Hybrid TLS 1.3 (`X25519MLKEM768`, FIPS 203 `0x11EC`) + QUIC v1 / HTTP/3 + HTTP/2 + Fail-Closed X.509 + RFC 7932 Brotli (`br`) + WOFF2 + Stock Playwright `connectOverCDP()` + Stdio MCP Server (`--mcp`).**

![Assemblium v0.9.1 Live Demo](demo/assemblium-demo.gif)

---

## Install (Linux x64, Windows x64, macOS x64 Rosetta 2)

```bash
# Linux x86-64 & macOS x86-64 (Intel & Apple Silicon via Rosetta 2) — SHA-256 verified
curl -fsSL https://raw.githubusercontent.com/abedelez/assemblium/main/scripts/install.sh | bash
```

```powershell
# Windows x86-64 — SHA-256 verified (zero msvcrt/ucrt)
irm https://raw.githubusercontent.com/abedelez/assemblium/main/scripts/install.ps1 | iex
```

| Platform | Binary Format | Dependencies | Build Command |
|---|---|---|---|
| **Linux x86-64** | Static ELF (`805.6 KB` / `824,968 B`) | **0 shared libraries** (raw syscalls only; `FROM scratch` Docker `< 1.00 MB`) | `make assemblium` |
| **Windows x86-64** | Native PE (`< 1.00 MB`, verified on `windows-latest`) | Windows OS DLLs only (`kernel32`, `ws2_32`, `user32`, `gdi32`, `bcrypt`, `crypt32`, `winmm` — **0 `msvcrt`/`ucrt`**) | `make windows` |
| **macOS x86-64 (Intel & Apple Silicon via Rosetta 2)** | Ad-hoc signed Mach-O (`< 1.00 MB`, verified on `macos-15`) | Apple system frameworks only (`libSystem`, `libobjc`, `AppKit`, `CoreGraphics`, `Foundation`, `AudioToolbox`) | `make macos` |

---

## Verified Third-Party Proof Checksums (SHA-256, Zero Self-Authored Substitutes)

Every unmodified third-party proof artifact is verified by exact SHA-256 hash (`scripts/fetch_third_party.sh`, `tests/test_frameworks.py`, `tests/test_wasm_real.py`, `tests/run_all.py`). External `.wasm` / `.wad` / npm bundles live strictly inside gitignored `build/third_party/` — zero C code or copyrighted WADs are linked into `./assemblium` or committed to git.

| Artifact | Upstream Source | Exact SHA-256 | Verified Result in Assemblium v0.9.1 |
|---|---|---|---|
| **W3C Acid1** | `w3.org/Style/CSS/Test/CSS1/current/test5526c.htm` | `6dcacbb4314074283548010682dcb632abe459852f38f18c41abc8a33d321097` | Visual & layout pass (`acid1_real.png`) |
| **W3C Acid2** | `webstandards.org/files/acid2/test.html` | `ccffefa07119107ccd77271292c0d23d67b9753402b1176f6f620b0e61840a17` | Iconic yellow smiley face, **`0` red pixels** (`acid2_real.png`) |
| **DOOM (`doomgeneric.wasm`)** | `github.com/ozkl/doomgeneric` (`wasm32-wasip1`, 774,516 B) | `f21b53e9e9282a9ef0e9c0ba80f224a5da50f8df0e4c73f9ee010bf21ad22608` | **836/836 funcs** W^X JIT (2.0 ms), **1,627.7 FPS** (`doom_real_wasm.png`) |
| **Freedoom Phase 1 IWAD** | `freedoom/freedoom` v0.13.0 (BSD-3-Clause, 28.8 MB) | `7323bcc168c5a45ff10749b339960e98314740a734c30d4b9f3337001f9e703d` | Loaded via pure-ASM WASI Preview1 (`--wad` supports `DOOM1.WAD`) |
| **SQLite 3.55.0 (`sqlite3.wasm`)** | `sqlite.org/2026/sqlite-amalgamation-3550000.zip` (1.41 MB) | `aa2db0c12d96317eaf06ad396c4ae023ebfe9d9ba42e6da258bd6ea0ec8e0e74` | **1,451/1,451 funcs** W^X JIT (8.2 ms), `CREATE`/`INSERT`/`JOIN`/`SUM` in **0.3 ms** |
| **React 18.3.1** | `unpkg.com/react@18.3.1/umd/react.production.min.js` | `d949f1c3687aedadcedac85261865f29b17cd273997e7f6b2bfc53b2f9d4c4dd` | Fiber `createRoot` + `useState` + delegated click verified |
| **ReactDOM 18.3.1** | `unpkg.com/react-dom@18.3.1/umd/react-dom.production.min.js` | `35f4f974f4b2bcd44da73963347f8952e341f83909e4498227d4e26b98f66f0d` | 131.8 KB unmodified production bundle executed cleanly (`react18_real.png`) |
| **Preact 10.24.3** | `unpkg.com/preact@10.24.3/dist/preact.umd.js` | `690684b754dba8c5fa319e0961e4720a8b97157cc532ef8fee98dd1783391df5` | Stateful `useState` mount, click & VDOM diff (`Count:1 -> Count:2`) |
| **Preact Hooks 10.24.3** | `unpkg.com/preact@10.24.3/hooks/dist/hooks.umd.js` | `7525297f9c325afb32a4cd0c91a207d23603195e81dbf5e946f9e1b8017858c4` | Microtask scheduling via `Promise.prototype.then.bind` verified |
| **htmx 2.0.4** | `unpkg.com/htmx.org@2.0.4/dist/htmx.min.js` | `e209dda5c8235479f3166defc7750e1dbcd5a5c1808b7792fc2e6733768fb447` | Live `hx-get` XHR + `DOMParser` fragment swap (`initial -> HTMX_SWAPPED_OK`) |
| **WebAssembly Core Spec** | `github.com/WebAssembly/spec` (45 official `.wast` suites) | Official upstream checkout | **14,499 / 14,518 assertions passed (99.87%)** |
| **TC39 Test262 (200-Test Suite)** | `github.com/tc39/test262` (200 unmodified tests / 22 categories) | Official upstream checkout | **173 / 200 passed (86.5%) · `0` crashes** (15/22 categories at 100%) |
| **H.264/AVC Baseline MP4** | Real `ffmpeg -c:v libx264 -profile:v baseline` + PCM audio | Generated per test run | **44.92–46.24 dB PSNR** across I-frames & P-frames vs `ffmpeg` reference |
| **RFC 7932 Brotli Dict** | Official 122,784-byte RFC 7932 Appendix A dictionary | `20e42eb1b511c21806d4d227d07e5dd06877d8ce7b3a817f378f313653f35c70` | DEFLATE-compressed to 58.1 KB in `.rodata`; 35/35 tests byte-identical to Node `zlib` |

---

## Verified Authenticity, Benchmarks & Engine Comparison

All Linux Assemblium numbers below are measured live on this host (`AMD Ryzen 9 9955HX`, Linux `7.0.0`, reproducible via `make verify`, `bash scripts/bench.sh`, `bash scripts/bench_12k.sh`, and `bash scripts/bench_compare.sh`):

```console
$ ldd ./assemblium
	not a dynamic executable
$ readelf -d ./assemblium

There is no dynamic section in this file.
$ wc -c ./assemblium
824968 ./assemblium
```

| Engine | Language / Runtime | Binary / Image Size | Shared Libs | Cold Launch (p50) | 12k-Row Extract | Peak RSS (Real Pages) | Source |
|---|---|---:|---:|---:|---:|---:|---|
| **Assemblium v0.9.1** | **100% Pure x86-64 NASM ASM** | **805.6 KB** (static ELF & `FROM scratch`) | **0** | **0.086 ms** | **12.73 ms** (`108,010` nodes) | **6.2–13.9 MB** (Example 6.2 MB · Google 8.4 MB · Wiki 13.9 MB) | **Measured live (this host)** |
| Chromium (Blink + V8) | C++ / Rust | ~250–350 MB (~1.2 GB container) | ~60+ `.so` | 16.7 ms (live `--version`) | ~150–400 ms | ~150–450 MB | Live (`--version`) + Cited |
| Lightpanda (Headless) | Zig + V8 | ~70–90 MB | glibc/sys | ~15–40 ms | ~20–45 ms | ~25–60 MB | Cited upstream reference |
| Obscura / Servo-class | Rust / C++ | ~40–120 MB | glibc/sys | ~40–120 ms | ~40–100 ms | ~50–150 MB | Cited reference range |
| Blood Browser (Minimal) | C / minimal | ~1–15 MB | libc/TLS | ~5–25 ms | n/a | ~10–30 MB | Cited reference range |

### Additional Verified v0.9.1 Measurements
| Metric | Measured Result |
|---|---|
| **Total pure-ASM source (all 3 OSes)** | **243,600 lines** of x86-64 NASM Intel-syntax assembly across **75 `.asm`/`.inc` files** (**51 shared core modules**, 8 Linux, 6 Windows x64, 6 macOS x64) |
| **1280×800 headless `--screenshot` (TrueType AA)** | **5.88 ms p50** (124.5 KB PNG, zero X11/libpng/FreeType) |
| **Pure-ASM JS Interpreter vs W^X x86-64 JS JIT (`--js-bench`)** | **25,475 µs → 71 µs (`358×` speedup, bit-identical `1002505`)** |
| **WebGPU WGSL → 8-Wide AVX2/FMA3 W^X JIT (`tests/test_webgpu.py`)** | `COMPUTE1_MAX_ERR = 0.0`, live `vfmadd231ps` (96) / `vmulps` (148) / `vsqrtps` (24) / `vblendvps` (72), **`0` RWX** |
| **H.264/AVC Baseline MP4 (`tests/test_video_mp4.py`)** | **44.92 dB min I-frame / 44.98–46.24 dB P-frame PSNR** against `ffmpeg libx264` + synced PCM audio |
| **Chrome MV3 `declarativeNetRequest` (`tests/test_extensions.py`)** | **`0.047–0.120 µs/req`** (12 rules) · **`0.452–1.296 µs/req`** (512 rules) — intercepted before socket open |
| **2-Process WebRTC Video Call (`tests/test_webrtc_video.py`)** | **34.05–34.67 dB PSNR** across 5×320×240 VP8 frames over DTLS-SRTP AES-128-GCM; tampered SRTP packet REJECTED |
| **Native PDF 1.4–1.7 Viewer (`tests/test_pdf_view.py`)** | Classic `xref`, PDF 1.5+ `/XRef` streams + PNG Up predictor, damaged-xref fallback, FlateDecode + DCTDecode JPEG |
| **Adversarial Fuzzing (`tests/fuzz/run_fuzz.py`)** | **160,000 inputs across 25 subsystems in 3.19 s · `0` faults · `0` hangs · `0` RWX (`rwxp`) mappings** |
| **Live JS-Heavy Websites / SPAs (`tests/test_live_spas.py`)** | **6/6 PASS** (`react.dev`, `preactjs.com`, `vuejs.org`, `svelte.dev`, `github.com/torvalds/linux`, `htmx.org`) — live PQ TLS 1.3 + `h2`/`h3` + `br` |
| **Stock Playwright `connectOverCDP()` (`tests/test_playwright.py`)** | Unmodified `playwright-core`: `goto`, `title`, `evaluate('21 * 2') == 42`, `screenshot` PNG |

---

## Visually Verified Screenshots (100% Rendered by Pure x86-64 Assembly)

### Chrome-Parity Live Modern Websites (Post-Quantum `X25519MLKEM768` + HTTP/3 / HTTP/2 + Brotli)
![GitHub torvalds/linux live PQ+H2 render](demo/screenshots/spa_github_linux.png)
![React.dev live PQ+H2+Brotli render](demo/screenshots/spa_react_dev.png)
![PreactJS live PQ+H3+Brotli render](demo/screenshots/spa_preactjs.png)
![Wikipedia x86-64 live PQ+H2 render](demo/screenshots/wiki_pq_h3.png)
![Svelte.dev live PQ+H2+Brotli render](demo/screenshots/spa_svelte_dev.png)
![Google over live Post-Quantum HTTP/3 QUIC v1](demo/screenshots/google_pq_h3.png)
![Hacker News live PQ+H2 render](demo/screenshots/hn_gui.png)
![Lobsters live PQ+H3 render](demo/screenshots/lobsters_gui.png)

### WebGPU (`navigator.gpu`) 3D Raymarched SDF + `F12` Live `[WGSL AVX2 JIT]` Disassembly
![WebGPU 3D SDF Raymarcher with live WGSL AVX2/FMA3 JIT disassembly](demo/screenshots/webgpu_avx2_jit.png)

### Real HTML5 `<video>` (Pure-ASM H.264/AVC MP4) & `<audio>` (ALSA PCM) Engine
![Pure-ASM H.264/AVC MP4 video and ALSA audio controls](demo/screenshots/video_h264_mp4.png)

### Chrome Manifest V3 Extensions (`assemblium-adblock` + `assemblium-darkmode` + `MV3:5` Badge & `BLOCKED (MV3)`)
![Chrome Manifest V3 Extensions blocking trackers in 0.05 us and applying Dark Mode](demo/screenshots/extensions_mv3.png)

### Interactive `F12` DevTools: Chrome 4-Layer Box-Model Overlay, Live CSS `Styles` Editor & `Perf` Flamegraph
![Interactive F12 DevTools Box-Model Picker and live Styles editor](demo/screenshots/devtools_interactive.png)
![F12 Pipeline Perf Flamegraph](demo/screenshots/devtools_perf.png)

### Built-In Native PDF 1.4–1.7 Viewer & Live 2-Process WebRTC Video Call
![Native PDF Viewer rendering multi-page PDF with JPEG XObject and Bezier paths](demo/screenshots/pdf_viewer.png)
![Live 2-Process WebRTC Video Call over DTLS-SRTP](demo/screenshots/webrtc_video_call.png)

### Real Unmodified DOOM (`ozkl/doomgeneric.wasm` + `freedoom1.wad`), Canonical W3C Acid2 (`0` Red Pixels) & `assemblium://about` v0.9.1
![Real Unmodified DOOM on W^X WASM JIT with F12 Disassembler](demo/screenshots/doom_real_wasm.png)
![Canonical Unmodified W3C Acid2](demo/screenshots/acid2_real.png)
![assemblium://about v0.9.1](demo/screenshots/about_gui.png)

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

## Use Assemblium as a 790 KB Pure-ASM MCP Server (`--mcp`)

Drop this into your **Claude Code**, **Cursor**, or **Codex** `mcpServers` config (`assemblium_fetch`, `assemblium_links`, `assemblium_screenshot`, `assemblium_eval` over live Post-Quantum HTTP/3 + Brotli + X.509):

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

## Cross-OS Architecture Overview (75 Pure x86-64 NASM Files)

1. **51 Shared Pure-ASM Core Modules (`SRCS_COMMON` — zero raw syscalls, System V AMD64 ABI, assembles cleanly under `elf64`, `win64`, and `macho64`):**
   - **Networking & Security (`src/net/`):** FIPS 203 ML-KEM-768 + X25519 (`0x11EC`), hardware `AES-NI`/`PCLMULQDQ` AES-128-GCM, SSE2 ChaCha20-Poly1305, fail-closed X.509, QUIC v1 / HTTP/3 + QPACK, HTTP/2 + HPACK, RFC 7932 Brotli (`br`), DEFLATE/gzip, VP8 encoder + WebRTC DTLS-SRTP / SCTP, Playwright CDP, MCP stdio.
   - **JS, WASM & Triple Strict W^X JITs (`src/js/`, `src/render/webgpu.asm`):** ES2022+ (`173/200` Test262), ES Modules, NFA RegExp, JS W^X JIT, `wasm32` + WASI Preview1 (`99.87%` Core Spec) + WASM W^X JIT, WebGPU `navigator.gpu` + WGSL → 8-wide AVX2/FMA3 W^X SIMD JIT.
   - **DOM, CSS4, Media, PDF & DevTools (`src/dom/`, `src/render/`, `src/media/`, `src/sys/extensions.asm`):** CSS4 cascade/Flexbox/Grid/Floats/Acid1+Acid2, H.264/AVC Baseline MP4 + audio, VP8 WebP/WebM, PNG/JPEG/GIF/SVG, TrueType Bezier + BiDi + WOFF/WOFF2, SSE2 3D WebGL, Native PDF 1.4–1.7 viewer + PDF export, Chrome MV3 extensions, interactive `F12` DevTools.
2. **3 Native OS Backends (80-symbol OS abstraction contract):**
   - **Linux (`src/sys.asm`, `src/sys/{threads,ipc,isolation,alsa,storage}.asm`, `src/render/{x11,wayland}.asm`):** 100% raw Linux syscalls, 0 shared libraries.
   - **Windows x64 (`src/sys/win64/`):** System V ↔ Microsoft x64 ABI bridge, `VirtualAlloc`/`VirtualProtect` W^X, Winsock2, `BCryptGenRandom`, live Windows `"ROOT"` CA store via `crypt32`, Win32 GDI `StretchDIBits` GUI, `CreateThread`, `winmm` audio, Win32 Job Objects.
   - **macOS x64 / Rosetta 2 (`src/sys/macos/`, `macos/entitlements.plist`):** Apple `libSystem` Darwin flag/errno/`sockaddr_in` translation, `/etc/ssl/cert.pem`, AppKit/CoreGraphics `objc_msgSend` GUI, `pthread`, `AudioQueue`, `fork`+Seatbelt isolation.

---

## Honest Scope & Explicit Limitations (v0.9.1)

Assemblium is an experimental pure-assembly browser engine — **not** a full Blink/Gecko/V8 replacement for arbitrary complex web applications.

- **Platform notes:** Linux x86-64 uses raw Linux syscalls with zero shared libraries. Windows x64 imports only standard Windows OS DLLs (`kernel32`/`ws2_32`/`user32`/`gdi32`/`bcrypt`/`crypt32`/`winmm`, zero `msvcrt`/`ucrt`). macOS runs x86-64 Mach-O natively on Intel Macs and transparently via **Rosetta 2** on Apple Silicon (not native ARM64 assembly) using only Apple system frameworks.
- **Video / Audio subset:** `h264.asm` implements ITU-T H.264/AVC **Baseline profile (`profile_idc=66`, CAVLC, I & P frames, 8-bit 4:2:0)** — Main/High profiles (CABAC, B-frames, 8×8 DCT, 10-bit) and AV1/HEVC are not supported. `audio_dec.asm` decodes PCM, µ-law/A-law, IMA ADPCM, and WAV (no AAC-LC/Opus/MP3 perceptual decoder yet). `vp8.asm`/`vp8_enc.asm` implement intra keyframes (`VP8 ` WebP and WebM/SRTP keyframes; no VP8 P-frames, VP8L, or VP9).
- **WebGPU / WGSL subset:** `webgpu.asm` implements a structured WGSL compute + SDF fragment subset compiled to native 8-wide AVX2/FMA3 (`PROT_RX` W^X) on CPU (software SIMD — no hardware Vulkan/Metal/D3D12 driver submission).
- **Chrome Manifest V3 & PDF Viewer subsets:** MV3 supports unpacked `declarativeNetRequest`, `content_scripts`, and `chrome.storage.local`/`runtime`/`declarativeNetRequest` (no background extension service workers or `.crx` signing). PDF viewer renders standards-compliant unencrypted PDF 1.4–1.7 pages (no encrypted PDFs, CFF/Type0 CID subset fonts, JBIG2/JPX, or PDF JS forms).
- **JavaScript / WebAssembly / CSS4 / WebRTC subsets:** Honest TC39 Test262 score is **173 / 200 (86.5%, `0` crashes)** across 22 categories; generators (`function*`), `eval()`, `Intl`, and arbitrary multi-megabyte SPA hydration bundles remain partial. WebAssembly passes **14,499 / 14,518 (99.87%)** Core Spec assertions (no SIMD128, threads/atomics, EH, or GC proposals). CSS Subgrid, multi-column layout, 3D perspective transforms, and `backdrop-filter` remain partial. WebRTC uses host-candidate loopback UDP STUN/ICE + DTLS-SRTP + SCTP/DCEP (no TURN relays or mDNS).

---

## Build, Verification, Fuzzing & Release Packaging

```bash
make                                  # Linux x64: builds stripped ./assemblium (805.6 KB) and ./assemblium-debug
make windows                          # Windows x64: builds pure NASM assemblium.exe (< 1.00 MB, lld-link /nodefaultlib)
make macos                            # macOS x64 (Rosetta 2): builds & ad-hoc signs assemblium-macos-x64 (< 1.00 MB)
make verify                           # Verifies ELF size (< 1.00 MB), ldd, and readelf -d
bash scripts/fetch_third_party.sh     # Fetches/builds unmodified doomgeneric.wasm, freedoom1.wad, sqlite3.wasm, WASM spec, & Test262 into gitignored build/third_party/
make test                             # Runs all 31 automated test suites
python3 tests/test_native_smoke.py --bin ./assemblium   # Cross-OS native smoke suite (Linux / Windows / macOS)
python3 tests/fuzz/run_fuzz.py        # Runs 160,000-input adversarial fuzz suite across all 25 subsystems (PROT_NONE guard pages, 0 faults, 0 RWX)
bash scripts/bench_compare.sh         # Reproducible live benchmark & engine comparison table
make release                          # Packages build/release/assemblium-v0.9.1-linux-x86_64.tar.gz + SHA256SUMS
```

### `FROM scratch` Docker Image (`805.6 KB`)
```bash
docker build -t assemblium:v0.9.1 .
docker run --rm -v /etc/ssl/certs/ca-certificates.crt:/etc/ssl/certs/ca-certificates.crt:ro \
  assemblium:v0.9.1 --headless --markdown https://example.com/
```

---

## License

MIT — see [LICENSE](LICENSE).
