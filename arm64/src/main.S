// Translated from src/main.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/main.asm - Assemblium v0.6.0 Entry Point, Multi-Process Site Isolation,
//                Post-Quantum X25519MLKEM768 + HTTP/3 + Brotli, ES2022+ JS,
//                WASI + Full wasm32 JIT, WebRTC, ServiceWorker/IDB, Raw X11/Wayland,
//                VP8 WebP/WebM, WOFF/WOFF2 @font-face, Raw ALSA, CDP, MCP & DevTools
// Pure x86-64 Linux Assembly (authored directly in NASM, zero libc)

.section .rodata, "a", %progbits
.balign 4
str_version:
    .ascii "Assemblium 0.10.1 (arm64, pure assembly, 0 C/libc)"
    .byte 10, 0
str_usage:
    .ascii "Usage: assemblium [OPTIONS] [URL] | assemblium serve --port <N> [--workers <K>]"
    .byte 10
    .ascii "Options:"
    .byte 10
    .ascii "  --version                     Print version and exit"
    .byte 10
    .ascii "  --help                        Show this help message"
    .byte 10
    .ascii "  --headless                    Run without GUI (seccomp sandbox ON by default)"
    .byte 10
    .ascii "  --markdown                    Output page as Markdown (headless)"
    .byte 10
    .ascii "  --main-only                   Extract main article content only (Readability)"
    .byte 10
    .ascii "  --text                        Output page as plain text (headless)"
    .byte 10
    .ascii "  --links                       Output extracted links (headless)"
    .byte 10
    .ascii "  --a11y                        Output compact accessibility ref tree [e1]..[eN]"
    .byte 10
    .ascii "  --select <css>                Extract elements matching CSS selector"
    .byte 10
    .ascii "  --json                        Output structured JSON (url/title/markdown/links/a11y)"
    .byte 10
    .ascii "  --stats                       Output fetch/PQ/HTTP3/Brotli/Sandbox/memory telemetry"
    .byte 10
    .ascii "  --screenshot <file.png>       Render software framebuffer to PNG"
    .byte 10
    .ascii "  --screenshot-som <file.png>   Render PNG with Set-of-Mark [1],[2] visual tags"
    .byte 10
    .ascii "  --som                         Overlay Set-of-Mark badges on --screenshot"
    .byte 10
    .ascii "  --proxy <url>                 Proxy (http://, socks5://, socks5h:// with optional user:pass)"
    .byte 10
    .ascii "  --header <Name: Value>        Add custom HTTP request header (repeatable)"
    .byte 10
    .ascii "  --user-agent <ua>             Override HTTP User-Agent"
    .byte 10
    .ascii "  --timeout <ms>                Network request timeout in ms"
    .byte 10
    .ascii "  --block-assets                Block images, fonts, CSS, and media for fast scraping"
    .byte 10
    .ascii "  --block-images                Block image subresources"
    .byte 10
    .ascii "  --block-fonts                 Block @font-face web font downloads"
    .byte 10
    .ascii "  --block-media                 Block audio/video subresources"
    .byte 10
    .ascii "  --wait-for <css>              Wait for CSS selector to appear (async JS/timers)"
    .byte 10
    .ascii "  --wait-network-idle <ms>      Wait for timers/network idle before extracting"
    .byte 10
    .ascii "  --pdf <file.pdf>              Export laid-out page to PDF 1.4"
    .byte 10
    .ascii "  --audio-out <file.wav>        Export Web Audio DSP synthesis to 16-bit PCM WAV"
    .byte 10
    .ascii "  --font <file.ttf>             Load TrueType vector font (pure-ASM rasterizer)"
    .byte 10
    .ascii "  --data-dir <dir>              Persistent HTTP cache / Cookies / SW / IDB directory"
    .byte 10
    .ascii "  --wad <file.wad>              IWAD path for WASI/DOOM demos"
    .byte 10
    .ascii "  --width <px>                  Viewport width (default 1280)"
    .byte 10
    .ascii "  --height <px>                 Viewport height (default 800)"
    .byte 10
    .ascii "  --http3 / --no-http3          Prefer or disable HTTP/3 QUIC v1"
    .byte 10
    .ascii "  --isolate                     Enable Chrome multi-process site isolation"
    .byte 10
    .ascii "  --display <auto|x11|wayland>  Select raw display wire protocol backend"
    .byte 10
    .ascii "  --sandbox / --no-sandbox      Force or opt-out of seccomp-bpf sandbox"
    .byte 10
    .ascii "  --insecure                    Disable X.509 cert verification (opt-in)"
    .byte 10
    .ascii "  --js-bench                    Benchmark pure-ASM JS interpreter vs arm64 JIT"
    .byte 10
    .ascii "  --devtools / --devtools-tab   Open GUI with F12 DevTools drawer active"
    .byte 10
    .ascii "  --load-extension=<dir>        Load unpacked Chrome Manifest V3 extension(s)"
    .byte 10
    .ascii "  --find <query>                Open Ctrl+F Find Bar with query"
    .byte 10
    .ascii "  --mcp                         Run 10-tool stateful stdio MCP server"
    .byte 10
    .ascii "  --remote-debugging-port=<N>   Start Playwright-compatible CDP server on 127.0.0.1:N"
    .byte 10, 0

opt_version:
    .ascii "--version"
    .byte 0
opt_help:
    .ascii "--help"
    .byte 0
opt_headless:
    .ascii "--headless"
    .byte 0
opt_markdown:
    .ascii "--markdown"
    .byte 0
opt_text:
    .ascii "--text"
    .byte 0
opt_links:
    .ascii "--links"
    .byte 0
opt_stats:
    .ascii "--stats"
    .byte 0
opt_screenshot:
    .ascii "--screenshot"
    .byte 0
opt_pdf:
    .ascii "--pdf"
    .byte 0
opt_audio_out:
    .ascii "--audio-out"
    .byte 0
opt_font:
    .ascii "--font"
    .byte 0
opt_data_dir:
    .ascii "--data-dir"
    .byte 0
opt_wad:
    .ascii "--wad"
    .byte 0
opt_load_ext:
    .ascii "--load-extension"
    .byte 0
opt_load_ext_eq:
    .ascii "--load-extension="
    .byte 0
opt_width:
    .ascii "--width"
    .byte 0
opt_height:
    .ascii "--height"
    .byte 0
opt_http3:
    .ascii "--http3"
    .byte 0
opt_no_http3:
    .ascii "--no-http3"
    .byte 0
opt_isolate:
    .ascii "--isolate"
    .byte 0
opt_test_iso:
    .ascii "--test-isolation"
    .byte 0
opt_display:
    .ascii "--display"
    .byte 0
opt_disp_wl:
    .ascii "wayland"
    .byte 0
opt_disp_x11:
    .ascii "x11"
    .byte 0
opt_disp_droid:
    .ascii "android"
    .byte 0
opt_sandbox:
    .ascii "--sandbox"
    .byte 0
opt_sec_test:
    .ascii "--test-seccomp-violation"
    .byte 0
opt_insecure:
    .ascii "--insecure"
    .byte 0
opt_js_bench:
    .ascii "--js-bench"
    .byte 0
opt_devtools:
    .ascii "--devtools"
    .byte 0
opt_dt_tab:
    .ascii "--devtools-tab"
    .byte 0
opt_find:
    .ascii "--find"
    .byte 0
opt_mcp:
    .ascii "--mcp"
    .byte 0
opt_cdp_eq:
    .ascii "--remote-debugging-port="
    .byte 0
opt_cdp:
    .ascii "--remote-debugging-port"
    .byte 0
opt_serve:
    .ascii "serve"
    .byte 0
opt_port:
    .ascii "--port"
    .byte 0
opt_workers:
    .ascii "--workers"
    .byte 0
opt_a11y:
    .ascii "--a11y"
    .byte 0
opt_shot_som:
    .ascii "--screenshot-som"
    .byte 0
opt_som:
    .ascii "--som"
    .byte 0
opt_main_only:
    .ascii "--main-only"
    .byte 0
opt_select:
    .ascii "--select"
    .byte 0
opt_json:
    .ascii "--json"
    .byte 0
opt_proxy:
    .ascii "--proxy"
    .byte 0
opt_header:
    .ascii "--header"
    .byte 0
opt_ua:
    .ascii "--user-agent"
    .byte 0
opt_timeout:
    .ascii "--timeout"
    .byte 0
opt_blk_assets:
    .ascii "--block-assets"
    .byte 0
opt_blk_imgs:
    .ascii "--block-images"
    .byte 0
opt_blk_fonts:
    .ascii "--block-fonts"
    .byte 0
opt_blk_media:
    .ascii "--block-media"
    .byte 0
opt_wait_for:
    .ascii "--wait-for"
    .byte 0
opt_wait_idle:
    .ascii "--wait-network-idle"
    .byte 0
opt_no_sandbox:
    .ascii "--no-sandbox"
    .byte 0

str_iso_ok:
    .ascii "ISOLATION_TEST_PASS: 2 isolated renderers (Landlock+seccomp+memfd), Tab 0 ud2 crash caught, Tab 1 alive"
    .byte 10, 0
str_iso_fail:
    .ascii "ISOLATION_TEST_FAIL"
    .byte 10, 0

str_err_fetch:
    .ascii "assemblium: failed to fetch URL (TLS/X.509 or network error)"
    .byte 10, 0
str_err_x11:
    .ascii "assemblium: failed to connect to X11/Wayland display (use --headless for CLI)"
    .byte 10, 0
str_err_cdp:
    .ascii "assemblium: failed to bind CDP port on 127.0.0.1"
    .byte 10, 0
str_err_png:
    .ascii "assemblium: failed to write screenshot PNG"
    .byte 10, 0
str_err_pdf:
    .ascii "assemblium: failed to write PDF 1.4 file"
    .byte 10, 0
str_err_wav:
    .ascii "assemblium: failed to write WAV audio file"
    .byte 10, 0
str_err_sbx:
    .ascii "assemblium: failed to install seccomp-bpf sandbox"
    .byte 10, 0
str_cdp_ready:
    .ascii "DevTools listening on ws://127.0.0.1:"
    .byte 0
str_cdp_tail:
    .ascii "/devtools/browser/1"
    .byte 10, 0

str_bench_hdr:
    .ascii "=== Assemblium Pure-ASM arm64 JS JIT Benchmark ==="
    .byte 10, 0
str_bench_int:
    .ascii "Interpreter (ASM): "
    .byte 0
str_bench_jit:
    .ascii "Native JIT (W^X):  "
    .byte 0
str_bench_us:
    .ascii " us  (result="
    .byte 0
str_bench_end:
    .byte 0x29, 10, 0
str_bench_spd:
    .ascii "Speedup:           "
    .byte 0
str_bench_x:
    .ascii "x  (bit-identical: "
    .byte 0
str_bench_eq:
    .ascii "YES)"
    .byte 10, 0
str_bench_neq:
    .ascii "NO)"
    .byte 10, 0

str_stats_url:
    .ascii "URL:      "
    .byte 0
str_stats_st:
    .ascii "Status:   "
    .byte 0
str_stats_proto:
    .ascii "Protocol: "
    .byte 0
str_proto_h3:
    .ascii "HTTP/3 (QUIC v1 over UDP + QPACK + AES-NI)"
    .byte 10, 0
str_proto_h2:
    .ascii "HTTP/2 (h2 multiplexed)"
    .byte 10, 0
str_proto_h1:
    .ascii "HTTP/1.1"
    .byte 10, 0
str_stats_tls:
    .ascii "TLS 1.3:  "
    .byte 0
str_stats_yes:
    .ascii "yes (pure ASM X25519 + AES-128-GCM / ChaCha20-Poly1305)"
    .byte 10, 0
str_stats_no:
    .ascii "no"
    .byte 10, 0
str_stats_pq:
    .ascii "PQ KEM:   "
    .byte 0
str_pq_yes:
    .ascii "X25519MLKEM768 (FIPS 203 Post-Quantum Hybrid)"
    .byte 10, 0
str_pq_no:
    .ascii "X25519 (classical)"
    .byte 10, 0
str_stats_x509:
    .ascii "X.509:    "
    .byte 0
str_x509_ok:
    .ascii "verified (host CA store, fail-closed)"
    .byte 10, 0
str_x509_skip:
    .ascii "unverified (--insecure or non-HTTPS)"
    .byte 10, 0
str_stats_elf:
    .ascii "ELF Size: "
    .byte 0
str_stats_bytes:
    .ascii " bytes"
    .byte 10, 0
str_stats_boot:
    .ascii "Boot:     "
    .byte 0
str_stats_load:
    .ascii "Load:     "
    .byte 0
str_stats_us:
    .ascii " us"
    .byte 10, 0
str_stats_rss:
    .ascii "Peak RSS: "
    .byte 0
str_stats_kb:
    .ascii " KB"
    .byte 10, 0
str_stats_nodes:
    .ascii "DOM:      "
    .byte 0
str_stats_ncnt:
    .ascii " nodes"
    .byte 10, 0
str_stats_ttf:
    .ascii "Font:     "
    .byte 0
str_ttf_yes:
    .ascii "TrueType (.ttf) Bezier AA (pure ASM, 0 FreeType)"
    .byte 10, 0
str_ttf_no:
    .ascii "Embedded bitmap AA fallback"
    .byte 10, 0
str_stats_thr:
    .ascii "Threads:  "
    .byte 0
str_thr_sfx:
    .ascii " raw clone+futex workers (0 libpthread)"
    .byte 10, 0
str_stats_sbx:
    .ascii "Sandbox:  "
    .byte 0
str_sbx_yes:
    .ascii "seccomp-bpf ACTIVE (30-syscall allowlist)"
    .byte 10, 0
str_sbx_no:
    .ascii "inactive (pass --sandbox to enable)"
    .byte 10, 0
str_stats_iso:
    .ascii "Isolate:  "
    .byte 0
str_iso_yes:
    .ascii "Multi-process Site Isolation (Landlock + seccomp + memfd)"
    .byte 10, 0
str_iso_no:
    .ascii "Single-process (pass --isolate to enable)"
    .byte 10, 0
str_stats_br:
    .ascii "Brotli:   "
    .byte 0
str_br_yes:
    .ascii "yes (RFC 7932 pure ASM)"
    .byte 10, 0
str_br_no:
    .ascii "no"
    .byte 10, 0
str_stats_cache:
    .ascii "Cache:    "
    .byte 0
str_cache_yes:
    .ascii "HIT (ServiceWorker / persistent HTTP disk cache)"
    .byte 10, 0
str_cache_no:
    .ascii "MISS (live network or file)"
    .byte 10, 0
str_stats_alsa:
    .ascii "ALSA:     "
    .byte 0
str_alsa_yes:
    .ascii "raw kernel /dev/snd/pcm ioctl active (0 libasound)"
    .byte 10, 0
str_alsa_no:
    .ascii "silent/WAV fallback (headless or device busy)"
    .byte 10, 0
str_nl:
    .byte 10, 0

attr_href:
    .ascii "href"
attr_src:
    .ascii "src"
attr_rel:
    .ascii "rel"
attr_media:
    .ascii "media"
attr_disabled:
    .ascii "disabled"
attr_action:
    .ascii "action"
attr_method:
    .ascii "method"
attr_name:
    .ascii "name"
attr_type:
    .ascii "type"
attr_value:
    .ascii "value"
attr_srcset:
    .ascii "srcset"
str_stylesheet:
    .ascii "stylesheet"
str_print:
    .ascii "print"
str_dark_media:
    .ascii "dark"
str_picture:
    .ascii "picture"
str_source:
    .ascii "source"
str_img_png:
    .ascii "image/png"
str_img_jpeg:
    .ascii "image/jpeg"
str_max_width:
    .ascii "max-width"
str_submit:
    .ascii "submit"
str_post:
    .ascii "post"
str_https_pre:
    .ascii "https://"
str_file_pre:
    .ascii "file://"
str_about_url:
    .ascii "assemblium://about"
    .byte 0
str_console_wel:
    .ascii "Assemblium v0.10.1 JS Console (Shadow DOM, Custom Elements, MSE H.264 Main + AAC-LC, W^X JS/WASM/WGSL JIT, Agent MCP/CDP)"
    .byte 10, 0
str_err_html_1:
    .ascii "<html><body style='background:#fff;color:#1f2328;padding:32px'><h1>Connection / TLS Error</h1><p>Assemblium could not load: <b>"
    .byte 0
str_err_html_2:
    .ascii "</b></p><p>Possible cause: TLS X.509 certificate verification failed (fail-closed), DNS error, or network unreachable.</p></body></html>"
    .byte 0

// Built-in assemblium://about v0.6.0 page template
about_html_p1:
    .ascii "<!DOCTYPE html><html><head><title>assemblium://about</title><style>"
    .ascii "body{background-color:#0d1117;color:#e6edf3;margin:14px;padding:8px;}"
    .ascii ".hero{background-color:#161b22;border-color:#30363d;border-radius:12px;padding:16px;margin-bottom:10px;}"
    .ascii ".grid{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:10px;}"
    .ascii ".card{background-color:#161b22;border-color:#30363d;border-radius:10px;padding:12px;}"
    .ascii ".ok{color:#7ee787;font-weight:bold;}"
    .ascii ".pq{color:#d2a8ff;font-weight:bold;}"
    .ascii ".cy{color:#79c0ff;font-weight:bold;}"
    .ascii ".dim{color:#8b949e;}"
    .ascii "a{color:#58a6ff;}"
    .ascii "</style></head><body>"
    .ascii "<div class='hero'><center>"
    .ascii "<h1>Assemblium v0.10.1</h1>"
    .ascii "<p class='dim'>100% Pure arm64 Assembly Web Browser &mdash; 1.1 MB Static ELF, Zero C/Rust, Zero libc, Zero Shared Libraries</p>"
    .ascii "<p class='ok'>Static ELF: "
    .byte 0
about_html_p2:
    .ascii " KB ("
    .byte 0
about_html_p3:
    .ascii " bytes) &middot; 0 Shared Libraries &middot; CPU: "
    .byte 0
about_html_simd_full:
    .ascii "NEON + AES + PMULL"
    .byte 0
about_html_simd_avx2:
    .ascii "NEON"
    .byte 0
about_html_simd_sse2:
    .ascii "NEON"
    .byte 0
about_html_p3b:
    .ascii " &middot; Threads: "
    .byte 0
about_html_p3c:
    .ascii " raw clone+futex</p></center></div>"
    .ascii "<div class='grid'>"
    .ascii "<div class='card'><h2>Security, Isolation &amp; Modern Net</h2>"
    .ascii "<p><span class='pq'>Post-Quantum TLS 1.3:</span> FIPS 203 ML-KEM-768 + X25519 (0x11EC) over QUIC v1 / HTTP/3</p>"
    .ascii "<p><span class='ok'>MV3 Extensions &amp; WebRTC Video:</span> Chrome Manifest V3 DNR (&lt;1 us), 2-Process VP8 + DTLS-SRTP Video Call</p>"
    .ascii "<p><span class='ok'>Site Isolation &amp; Storage:</span> Landlock + seccomp-bpf + memfd SHM, Brotli, WOFF2, ServiceWorker &amp; IndexedDB</p>"
    .ascii "<p><span class='ok'>AI Agents &amp; Scraping:</span> Set-of-Mark (--screenshot-som), 10-Tool MCP, Playwright CDP, Serve API &amp; Proxies</p>"
    .ascii "</div>"
    .ascii "<div class='card'><h2>JIT Compilers, Media &amp; Web Standards</h2>"
    .ascii "<p><span class='cy'>WebGPU NEON + WASI + JS JIT:</span> 3 strict W^X JITs &mdash; WGSL NEON 3D, DOOM (1,614 FPS), SQLite 3.55, 99.87% WASM</p>"
    .ascii "<p><span class='cy'>Real Web Media &amp; PDF:</span> H.264 Main CABAC + AAC-LC + fMP4 MSE + Built-In PDF 1.4-1.7 Renderer</p>"
    .ascii "<p><span class='cy'>ES2022+ &amp; Frameworks:</span> 86.5% TC39 Test262 (173/200), unmodified React 18, Preact 10, htmx 2 &amp; live SPAs</p>"
    .ascii "<p><span class='cy'>Chrome-Grade CSS4 &amp; Acid2:</span> @layer/@supports/Nesting/oklch/RTL Arabic BiDi + Canonical Acid2 (0 red px)</p>"
    .ascii "</div></div>"
    .ascii "<div class='grid'>"
    .ascii "<div class='card'><h2>Live Post-Quantum HTTPS / HTTP/3 / Brotli Sites</h2>"
    .ascii "<p><a href='https://www.google.com/?hl=en'>Google Search (Live PQ X25519MLKEM768 + HTTP/3 + RTL Arabic)</a></p>"
    .ascii "<p><a href='https://react.dev/'>React.dev</a> &middot; <a href='https://github.com/torvalds/linux'>GitHub Linux</a> &middot; <a href='https://en.wikipedia.org/wiki/X86-64'>Wikipedia x86-64</a></p>"
    .ascii "<p><a href='https://svelte.dev/'>Svelte.dev</a> &middot; <a href='https://preactjs.com/'>PreactJS</a> &middot; <a href='https://news.ycombinator.com/'>Hacker News</a> &middot; <a href='https://lobste.rs/'>Lobsters</a></p>"
    .ascii "<p><a href='https://cloudflare.com/'>Cloudflare (Live HTTP/3 + Brotli)</a> &middot; <a href='https://htmx.org/'>htmx.org</a></p>"
    .ascii "</div>"
    .ascii "<div class='card'><h2>Third-Party Proofs &amp; Built-In Demos</h2>"
    .ascii "<p><a href='file://demo/doom_real.html'>Real Unmodified DOOM</a> &middot; <a href='file://demo/webgpu.html'>WebGPU NEON 3D</a> &middot; <a href='file://demo/video_mp4.html'>H.264 MP4 Video</a></p>"
    .ascii "<p><a href='file://demo/webrtc_video.html'>WebRTC Video Call</a> &middot; <a href='file://tests/fixtures/acid2_w3c.html'>Canonical W3C Acid2</a> &middot; <a href='file://demo/offline_pwa.html'>Offline PWA</a></p>"
    .ascii "<p><a href='file://demo/webgl.html'>NEON 3D WebGL</a> &middot; <a href='file://demo/wasm_demo.html'>WASM Mandelbrot</a> &middot; <a href='file://demo/raycaster.html'>3D Raycaster</a></p>"
    .ascii "<p><a href='file://demo/audio.html'>Web Audio DSP</a> &middot; <a href='file://demo/video.html'>VP8 WebM</a> &middot; <a href='file://tests/fixtures/acid1_w3c.htm'>Canonical W3C Acid1</a></p>"
    .ascii "</div></div></body></html>"
    .byte 0

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_state:
    .skip 4608
g_tabs:
    .skip 12288
g_envp:
    .skip 8
g_opt_headless:
    .skip 4
g_opt_markdown:
    .skip 4
g_opt_text:
    .skip 4
g_opt_links:
    .skip 4
g_opt_stats:
    .skip 4
g_opt_width:
    .skip 4
g_opt_height:
    .skip 4
g_opt_cdp_port:
    .skip 4
g_opt_devtools:
    .skip 4
g_opt_dt_tab:
    .skip 4
g_opt_mcp:
    .skip 4
g_opt_sandbox:
    .skip 4
g_opt_sec_test:
    .skip 4
g_opt_isolate:
    .skip 4
g_opt_test_iso:
    .skip 4
g_opt_disp_mode:
    .skip 4    // 0=auto, 1=x11, 2=wayland
g_opt_h3_mode:
    .skip 4
g_opt_shot:
    .skip 8
g_opt_pdf:
    .skip 8
g_opt_audio:
    .skip 8
g_opt_font:
    .skip 8
g_opt_data_dir:
    .skip 8
g_opt_wad:
    .skip 8
g_opt_find:
    .skip 8
g_opt_url:
    .skip 8
g_opt_serve:
    .skip 4
g_opt_srv_port:
    .skip 4
g_opt_srv_wrks:
    .skip 4
g_opt_a11y:
    .skip 4
g_opt_json:
    .skip 4
g_opt_no_sbx:
    .skip 4
g_opt_proxy_set:
    .skip 4
g_opt_pad_v10:
    .skip 4

// Scratch arrays for subresource loading
g_sub_resps:
    .skip 129024
g_sub_urls:
    .skip 98304
g_sub_nodes:
    .skip 384
g_sub_kinds:
    .skip 384
g_sub_url_lens:
    .skip 384
g_sub_ptrs:
    .skip 768
g_sub_plens:
    .skip 384
g_sub_rptrs:
    .skip 768
g_sub_map:
    .skip 384

.section .text, "ax", %progbits
.balign 16

.global _start
.global assemblium_main
.global browser_navigate
.global browser_submit_form

// ============================================================================
// _start - Linux ELF entry point
// ============================================================================
// Linux and Android entry: the kernel leaves argc, argv, envp and auxv at SP.
_start:
    bl __rt_start
    b assemblium_main

// ============================================================================
// assemblium_main(rdi=argc, rsi=argv, rdx=envp) - Cross-OS entry point
// ============================================================================
assemblium_main:
    mov x21, x0
    mov x22, x1
    mov x23, x2

    call sys_now_us
    adrp x16, g_state+1616    // mov [rel g_state + BS_BOOT_START_US], rax
    str x8, [x16, :lo12:g_state+1616]
    adrp x16, g_envp
    str x23, [x16, :lo12:g_envp]

    mov w14, #1280    // mov dword [rel g_opt_width], ASSEMBLIUM_DEFAULT_W
    adrp x16, g_opt_width
    str w14, [x16, :lo12:g_opt_width]
    mov w14, #800    // mov dword [rel g_opt_height], ASSEMBLIUM_DEFAULT_H
    adrp x16, g_opt_height
    str w14, [x16, :lo12:g_opt_height]
    adrp x16, g_opt_cdp_port
    str wzr, [x16, :lo12:g_opt_cdp_port]
    mov w14, #1
    adrp x16, g_opt_h3_mode
    str w14, [x16, :lo12:g_opt_h3_mode]
    mov w14, #1    // mov dword [rel g_state + BS_PREFER_H3], 1
    adrp x16, g_state+3836
    str w14, [x16, :lo12:g_state+3836]
    mov w14, #-1    // mov dword [rel g_state + BS_FOCUSED_NODE], -1
    adrp x16, g_state+1588
    str w14, [x16, :lo12:g_state+1588]
    mov w14, #-1    // mov dword [rel g_state + BS_HOVER_NODE], -1
    adrp x16, g_state+1600
    str w14, [x16, :lo12:g_state+1600]
    mov w14, #-1    // mov dword [rel g_state + BS_PICKER_NODE], -1
    adrp x16, g_state+4052
    str w14, [x16, :lo12:g_state+4052]
    mov w14, #-1    // mov dword [rel g_state + BS_SELECTED_NODE], -1
    adrp x16, g_state+4056
    str w14, [x16, :lo12:g_state+4056]
    mov w14, #-1    // mov dword [rel g_state + BS_HIST_POS], -1
    adrp x16, g_state+1656
    str w14, [x16, :lo12:g_state+1656]
    call ext_init
    adrp x0, webgpu_get_jit_count
    add x0, x0, :lo12:webgpu_get_jit_count
    adrp x1, webgpu_get_jit_entry
    add x1, x1, :lo12:webgpu_get_jit_entry
    call devtools_set_wgsl_jit_cb
    mov w14, #-1    // mov dword [rel g_state + BS_CDP + CDP_LISTEN_FD], -1
    adrp x16, g_state+432
    str w14, [x16, :lo12:g_state+432]
    mov w14, #-1    // mov dword [rel g_state + BS_CDP + CDP_CLIENT_FD], -1
    adrp x16, g_state+436
    str w14, [x16, :lo12:g_state+436]
    mov w14, #1    // mov dword [rel g_state + BS_TAB_COUNT], 1
    adrp x16, g_state+3536
    str w14, [x16, :lo12:g_state+3536]
    adrp x16, g_state+3540    // mov dword [rel g_state + BS_ACTIVE_TAB], 0
    str wzr, [x16, :lo12:g_state+3540]
    adrp x8, g_tabs
    add x8, x8, :lo12:g_tabs
    adrp x16, g_state+3544    // mov [rel g_state + BS_TABS_PTR], rax
    str x8, [x16, :lo12:g_state+3544]

    mov w19, #1
assemblium_main.arg_loop:
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x24, [x22, x19, lsl #3]

    mov x0, x24
    adrp x1, opt_version
    add x1, x1, :lo12:opt_version
    call str_cmp
    cbnz x8, assemblium_main.chk_help
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_version
    add x1, x1, :lo12:str_version
    call print_cstr
    mov w0, #0
    call sys_exit

assemblium_main.chk_help:
    mov x0, x24
    adrp x1, opt_help
    add x1, x1, :lo12:opt_help
    call str_cmp
    cbnz x8, assemblium_main.chk_js_bench
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_usage
    add x1, x1, :lo12:str_usage
    call print_cstr
    mov w0, #0
    call sys_exit

assemblium_main.chk_js_bench:
    mov x0, x24
    adrp x1, opt_js_bench
    add x1, x1, :lo12:opt_js_bench
    call str_cmp
    cbnz x8, assemblium_main.chk_mcp
    call run_cli_js_bench
    mov w0, #0
    call sys_exit

assemblium_main.chk_mcp:
    mov x0, x24
    adrp x1, opt_mcp
    add x1, x1, :lo12:opt_mcp
    call str_cmp
    cbnz x8, assemblium_main.chk_insecure
    mov w14, #1
    adrp x16, g_opt_mcp
    str w14, [x16, :lo12:g_opt_mcp]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_insecure:
    mov x0, x24
    adrp x1, opt_insecure
    add x1, x1, :lo12:opt_insecure
    call str_cmp
    cbnz x8, assemblium_main.chk_devtools
    mov w14, #1
    adrp x16, g_tls_insecure
    str w14, [x16, :lo12:g_tls_insecure]
    b assemblium_main.arg_next

assemblium_main.chk_devtools:
    mov x0, x24
    adrp x1, opt_devtools
    add x1, x1, :lo12:opt_devtools
    call str_cmp
    cbnz x8, assemblium_main.chk_dt_tab
    mov w14, #1
    adrp x16, g_opt_devtools
    str w14, [x16, :lo12:g_opt_devtools]
    b assemblium_main.arg_next

assemblium_main.chk_dt_tab:
    mov x0, x24
    adrp x1, opt_dt_tab
    add x1, x1, :lo12:opt_dt_tab
    call str_cmp
    cbnz x8, assemblium_main.chk_http3
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    cmp w8, #0
    b.lt assemblium_main.arg_next
    cmp w8, #5    // cmp eax, DTAB_PERF
    b.gt assemblium_main.arg_next
    adrp x16, g_opt_dt_tab
    str w8, [x16, :lo12:g_opt_dt_tab]
    mov w14, #1
    adrp x16, g_opt_devtools
    str w14, [x16, :lo12:g_opt_devtools]
    b assemblium_main.arg_next

assemblium_main.chk_http3:
    mov x0, x24
    adrp x1, opt_http3
    add x1, x1, :lo12:opt_http3
    call str_cmp
    cbnz x8, assemblium_main.chk_no_http3
    mov w14, #2
    adrp x16, g_opt_h3_mode
    str w14, [x16, :lo12:g_opt_h3_mode]
    b assemblium_main.arg_next

assemblium_main.chk_no_http3:
    mov x0, x24
    adrp x1, opt_no_http3
    add x1, x1, :lo12:opt_no_http3
    call str_cmp
    cbnz x8, assemblium_main.chk_isolate
    adrp x16, g_opt_h3_mode
    str wzr, [x16, :lo12:g_opt_h3_mode]
    b assemblium_main.arg_next

assemblium_main.chk_isolate:
    mov x0, x24
    adrp x1, opt_isolate
    add x1, x1, :lo12:opt_isolate
    call str_cmp
    cbnz x8, assemblium_main.chk_test_iso
    mov w14, #1
    adrp x16, g_opt_isolate
    str w14, [x16, :lo12:g_opt_isolate]
    b assemblium_main.arg_next

assemblium_main.chk_test_iso:
    mov x0, x24
    adrp x1, opt_test_iso
    add x1, x1, :lo12:opt_test_iso
    call str_cmp
    cbnz x8, assemblium_main.chk_display
    mov w14, #1
    adrp x16, g_opt_test_iso
    str w14, [x16, :lo12:g_opt_test_iso]
    b assemblium_main.arg_next

assemblium_main.chk_display:
    mov x0, x24
    adrp x1, opt_display
    add x1, x1, :lo12:opt_display
    call str_cmp
    cbnz x8, assemblium_main.chk_sandbox
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    adrp x1, opt_disp_wl
    add x1, x1, :lo12:opt_disp_wl
    call str_cmp
    cbnz x8, assemblium_main.chk_disp_x11
    mov w14, #2
    adrp x16, g_opt_disp_mode
    str w14, [x16, :lo12:g_opt_disp_mode]
    b assemblium_main.arg_next
assemblium_main.chk_disp_x11:
    ldr x0, [x22, x19, lsl #3]
    adrp x1, opt_disp_x11
    add x1, x1, :lo12:opt_disp_x11
    call str_cmp
    cbnz x8, assemblium_main.chk_disp_droid
    mov w14, #1
    adrp x16, g_opt_disp_mode
    str w14, [x16, :lo12:g_opt_disp_mode]
    b assemblium_main.arg_next
assemblium_main.chk_disp_droid:
    ldr x0, [x22, x19, lsl #3]
    adrp x1, opt_disp_droid
    add x1, x1, :lo12:opt_disp_droid
    call str_cmp
    cbnz x8, assemblium_main.arg_next
    mov w14, #3
    adrp x16, g_opt_disp_mode
    str w14, [x16, :lo12:g_opt_disp_mode]
    call android_init
    b assemblium_main.arg_next

assemblium_main.chk_sandbox:
    mov x0, x24
    adrp x1, opt_sandbox
    add x1, x1, :lo12:opt_sandbox
    call str_cmp
    cbnz x8, assemblium_main.chk_sec_test
    mov w14, #1
    adrp x16, g_opt_sandbox
    str w14, [x16, :lo12:g_opt_sandbox]
    b assemblium_main.arg_next

assemblium_main.chk_sec_test:
    mov x0, x24
    adrp x1, opt_sec_test
    add x1, x1, :lo12:opt_sec_test
    call str_cmp
    cbnz x8, assemblium_main.chk_pdf
    mov w14, #1
    adrp x16, g_opt_sec_test
    str w14, [x16, :lo12:g_opt_sec_test]
    mov w14, #1
    adrp x16, g_opt_sandbox
    str w14, [x16, :lo12:g_opt_sandbox]
    b assemblium_main.arg_next

assemblium_main.chk_pdf:
    mov x0, x24
    adrp x1, opt_pdf
    add x1, x1, :lo12:opt_pdf
    call str_cmp
    cbnz x8, assemblium_main.chk_audio_out
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_pdf
    add x16, x16, :lo12:g_opt_pdf
    str x8, [x16]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_audio_out:
    mov x0, x24
    adrp x1, opt_audio_out
    add x1, x1, :lo12:opt_audio_out
    call str_cmp
    cbnz x8, assemblium_main.chk_font
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_audio
    add x16, x16, :lo12:g_opt_audio
    str x8, [x16]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_font:
    mov x0, x24
    adrp x1, opt_font
    add x1, x1, :lo12:opt_font
    call str_cmp
    cbnz x8, assemblium_main.chk_data_dir
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_font
    add x16, x16, :lo12:g_opt_font
    str x8, [x16]
    b assemblium_main.arg_next

assemblium_main.chk_data_dir:
    mov x0, x24
    adrp x1, opt_data_dir
    add x1, x1, :lo12:opt_data_dir
    call str_cmp
    cbnz x8, assemblium_main.chk_wad
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_data_dir
    add x16, x16, :lo12:g_opt_data_dir
    str x8, [x16]
    b assemblium_main.arg_next

assemblium_main.chk_wad:
    mov x0, x24
    adrp x1, opt_wad
    add x1, x1, :lo12:opt_wad
    call str_cmp
    cbnz x8, assemblium_main.chk_load_ext
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_wad
    add x16, x16, :lo12:g_opt_wad
    str x8, [x16]
    b assemblium_main.arg_next

assemblium_main.chk_load_ext:
    mov x0, x24
    adrp x1, opt_load_ext
    add x1, x1, :lo12:opt_load_ext
    call str_cmp
    cbnz x8, assemblium_main.chk_load_ext_eq
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call ext_load_dir
    call ext_get_loaded_count
    adrp x16, g_state+4040    // mov [rel g_state + BS_EXT_LOADED], eax
    str w8, [x16, :lo12:g_state+4040]
    b assemblium_main.arg_next

assemblium_main.chk_load_ext_eq:
    mov x0, x24
    adrp x1, opt_load_ext_eq
    add x1, x1, :lo12:opt_load_ext_eq
    mov w2, #17
    call str_casecmp
    cbnz x8, assemblium_main.chk_find
    add x0, x24, #17
    call ext_load_dir
    call ext_get_loaded_count
    adrp x16, g_state+4040    // mov [rel g_state + BS_EXT_LOADED], eax
    str w8, [x16, :lo12:g_state+4040]
    b assemblium_main.arg_next

assemblium_main.chk_find:
    mov x0, x24
    adrp x1, opt_find
    add x1, x1, :lo12:opt_find
    call str_cmp
    cbnz x8, assemblium_main.chk_headless
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_find
    add x16, x16, :lo12:g_opt_find
    str x8, [x16]
    b assemblium_main.arg_next

assemblium_main.chk_headless:
    mov x0, x24
    adrp x1, opt_headless
    add x1, x1, :lo12:opt_headless
    call str_cmp
    cbnz x8, assemblium_main.chk_markdown
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_markdown:
    mov x0, x24
    adrp x1, opt_markdown
    add x1, x1, :lo12:opt_markdown
    call str_cmp
    cbnz x8, assemblium_main.chk_text
    mov w14, #1
    adrp x16, g_opt_markdown
    str w14, [x16, :lo12:g_opt_markdown]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_text:
    mov x0, x24
    adrp x1, opt_text
    add x1, x1, :lo12:opt_text
    call str_cmp
    cbnz x8, assemblium_main.chk_links
    mov w14, #1
    adrp x16, g_opt_text
    str w14, [x16, :lo12:g_opt_text]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_links:
    mov x0, x24
    adrp x1, opt_links
    add x1, x1, :lo12:opt_links
    call str_cmp
    cbnz x8, assemblium_main.chk_stats
    mov w14, #1
    adrp x16, g_opt_links
    str w14, [x16, :lo12:g_opt_links]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_stats:
    mov x0, x24
    adrp x1, opt_stats
    add x1, x1, :lo12:opt_stats
    call str_cmp
    cbnz x8, assemblium_main.chk_screenshot
    mov w14, #1
    adrp x16, g_opt_stats
    str w14, [x16, :lo12:g_opt_stats]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_screenshot:
    mov x0, x24
    adrp x1, opt_screenshot
    add x1, x1, :lo12:opt_screenshot
    call str_cmp
    cbnz x8, assemblium_main.chk_width
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_shot
    add x16, x16, :lo12:g_opt_shot
    str x8, [x16]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_width:
    mov x0, x24
    adrp x1, opt_width
    add x1, x1, :lo12:opt_width
    call str_cmp
    cbnz x8, assemblium_main.chk_height
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    cmp w8, #320
    b.lt assemblium_main.arg_next
    cmp w8, #3840
    b.gt assemblium_main.arg_next
    adrp x16, g_opt_width
    str w8, [x16, :lo12:g_opt_width]
    b assemblium_main.arg_next

assemblium_main.chk_height:
    mov x0, x24
    adrp x1, opt_height
    add x1, x1, :lo12:opt_height
    call str_cmp
    cbnz x8, assemblium_main.chk_cdp_eq
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    cmp w8, #240
    b.lt assemblium_main.arg_next
    cmp w8, #2160
    b.gt assemblium_main.arg_next
    adrp x16, g_opt_height
    str w8, [x16, :lo12:g_opt_height]
    b assemblium_main.arg_next

assemblium_main.chk_cdp_eq:
    mov x0, x24
    adrp x1, opt_cdp_eq
    add x1, x1, :lo12:opt_cdp_eq
    mov w2, #24
    call str_ncmp
    cbnz x8, assemblium_main.chk_cdp
    add x0, x24, #24
    call str_len
    mov x1, x8
    add x0, x24, #24
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_opt_cdp_port
    str w8, [x16, :lo12:g_opt_cdp_port]
    b assemblium_main.arg_next

assemblium_main.chk_cdp:
    mov x0, x24
    adrp x1, opt_cdp
    add x1, x1, :lo12:opt_cdp
    call str_cmp
    cbnz x8, assemblium_main.chk_serve
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_opt_cdp_port
    str w8, [x16, :lo12:g_opt_cdp_port]
    b assemblium_main.arg_next

assemblium_main.chk_serve:
    mov x0, x24
    adrp x1, opt_serve
    add x1, x1, :lo12:opt_serve
    call str_cmp
    cbnz x8, assemblium_main.chk_port
    mov w14, #1
    adrp x16, g_opt_serve
    str w14, [x16, :lo12:g_opt_serve]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    adrp x16, g_opt_srv_port
    ldr w14, [x16, :lo12:g_opt_srv_port]
    cbnz w14, assemblium_main.arg_next
    mov w14, #8080
    adrp x16, g_opt_srv_port
    str w14, [x16, :lo12:g_opt_srv_port]
    b assemblium_main.arg_next

assemblium_main.chk_port:
    mov x0, x24
    adrp x1, opt_port
    add x1, x1, :lo12:opt_port
    call str_cmp
    cbnz x8, assemblium_main.chk_workers
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_opt_srv_port
    str w8, [x16, :lo12:g_opt_srv_port]
    b assemblium_main.arg_next

assemblium_main.chk_workers:
    mov x0, x24
    adrp x1, opt_workers
    add x1, x1, :lo12:opt_workers
    call str_cmp
    cbnz x8, assemblium_main.chk_a11y
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_opt_srv_wrks
    str w8, [x16, :lo12:g_opt_srv_wrks]
    b assemblium_main.arg_next

assemblium_main.chk_a11y:
    mov x0, x24
    adrp x1, opt_a11y
    add x1, x1, :lo12:opt_a11y
    call str_cmp
    cbnz x8, assemblium_main.chk_shot_som
    mov w14, #1
    adrp x16, g_opt_a11y
    str w14, [x16, :lo12:g_opt_a11y]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_shot_som:
    mov x0, x24
    adrp x1, opt_shot_som
    add x1, x1, :lo12:opt_shot_som
    call str_cmp
    cbnz x8, assemblium_main.chk_som
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_opt_shot
    add x16, x16, :lo12:g_opt_shot
    str x8, [x16]
    mov w14, #1    // mov dword [rel g_state + BS_SOM_ACTIVE], 1
    adrp x16, g_state+4400
    str w14, [x16, :lo12:g_state+4400]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_som:
    mov x0, x24
    adrp x1, opt_som
    add x1, x1, :lo12:opt_som
    call str_cmp
    cbnz x8, assemblium_main.chk_main_only
    mov w14, #1    // mov dword [rel g_state + BS_SOM_ACTIVE], 1
    adrp x16, g_state+4400
    str w14, [x16, :lo12:g_state+4400]
    b assemblium_main.arg_next

assemblium_main.chk_main_only:
    mov x0, x24
    adrp x1, opt_main_only
    add x1, x1, :lo12:opt_main_only
    call str_cmp
    cbnz x8, assemblium_main.chk_select
    mov w14, #1    // mov dword [rel g_state + BS_MAIN_ONLY], 1
    adrp x16, g_state+4396
    str w14, [x16, :lo12:g_state+4396]
    b assemblium_main.arg_next

assemblium_main.chk_select:
    mov x0, x24
    adrp x1, opt_select
    add x1, x1, :lo12:opt_select
    call str_cmp
    cbnz x8, assemblium_main.chk_json
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_state+4416    // mov [rel g_state + BS_SELECT_PTR], rax
    str x8, [x16, :lo12:g_state+4416]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_json:
    mov x0, x24
    adrp x1, opt_json
    add x1, x1, :lo12:opt_json
    call str_cmp
    cbnz x8, assemblium_main.chk_proxy
    mov w14, #1
    adrp x16, g_opt_json
    str w14, [x16, :lo12:g_opt_json]
    mov w14, #1
    adrp x16, g_opt_headless
    str w14, [x16, :lo12:g_opt_headless]
    b assemblium_main.arg_next

assemblium_main.chk_proxy:
    mov x0, x24
    adrp x1, opt_proxy
    add x1, x1, :lo12:opt_proxy
    call str_cmp
    cbnz x8, assemblium_main.chk_header
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call http_set_proxy
    mov w14, #1
    adrp x16, g_opt_proxy_set
    str w14, [x16, :lo12:g_opt_proxy_set]
    b assemblium_main.arg_next

assemblium_main.chk_header:
    mov x0, x24
    adrp x1, opt_header
    add x1, x1, :lo12:opt_header
    call str_cmp
    cbnz x8, assemblium_main.chk_ua
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call http_add_header
    b assemblium_main.arg_next

assemblium_main.chk_ua:
    mov x0, x24
    adrp x1, opt_ua
    add x1, x1, :lo12:opt_ua
    call str_cmp
    cbnz x8, assemblium_main.chk_timeout
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call http_set_user_agent
    b assemblium_main.arg_next

assemblium_main.chk_timeout:
    mov x0, x24
    adrp x1, opt_timeout
    add x1, x1, :lo12:opt_timeout
    call str_cmp
    cbnz x8, assemblium_main.chk_blk_assets
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_state+4412    // mov [rel g_state + BS_TIMEOUT_MS], eax
    str w8, [x16, :lo12:g_state+4412]
    mov w0, w8
    call http_set_timeout_ms
    b assemblium_main.arg_next

assemblium_main.chk_blk_assets:
    mov x0, x24
    adrp x1, opt_blk_assets
    add x1, x1, :lo12:opt_blk_assets
    call str_cmp
    cbnz x8, assemblium_main.chk_blk_imgs
    adrp x16, g_state+4392    // or dword [rel g_state + BS_BLOCK_FLAGS], BS_BLOCK_ALL
    ldr w14, [x16, :lo12:g_state+4392]
    orr w14, w14, #0xf
    str w14, [x16, :lo12:g_state+4392]
    b assemblium_main.arg_next

assemblium_main.chk_blk_imgs:
    mov x0, x24
    adrp x1, opt_blk_imgs
    add x1, x1, :lo12:opt_blk_imgs
    call str_cmp
    cbnz x8, assemblium_main.chk_blk_fonts
    adrp x16, g_state+4392    // or dword [rel g_state + BS_BLOCK_FLAGS], BS_BLOCK_IMG
    ldr w14, [x16, :lo12:g_state+4392]
    orr w14, w14, #0x1
    str w14, [x16, :lo12:g_state+4392]
    b assemblium_main.arg_next

assemblium_main.chk_blk_fonts:
    mov x0, x24
    adrp x1, opt_blk_fonts
    add x1, x1, :lo12:opt_blk_fonts
    call str_cmp
    cbnz x8, assemblium_main.chk_blk_media
    adrp x16, g_state+4392    // or dword [rel g_state + BS_BLOCK_FLAGS], BS_BLOCK_FONT
    ldr w14, [x16, :lo12:g_state+4392]
    orr w14, w14, #0x2
    str w14, [x16, :lo12:g_state+4392]
    b assemblium_main.arg_next

assemblium_main.chk_blk_media:
    mov x0, x24
    adrp x1, opt_blk_media
    add x1, x1, :lo12:opt_blk_media
    call str_cmp
    cbnz x8, assemblium_main.chk_wait_for
    adrp x16, g_state+4392    // or dword [rel g_state + BS_BLOCK_FLAGS], BS_BLOCK_MEDIA
    ldr w14, [x16, :lo12:g_state+4392]
    orr w14, w14, #0x4
    str w14, [x16, :lo12:g_state+4392]
    b assemblium_main.arg_next

assemblium_main.chk_wait_for:
    mov x0, x24
    adrp x1, opt_wait_for
    add x1, x1, :lo12:opt_wait_for
    call str_cmp
    cbnz x8, assemblium_main.chk_wait_idle
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x8, [x22, x19, lsl #3]
    adrp x16, g_state+4424    // mov [rel g_state + BS_WAIT_SEL_PTR], rax
    str x8, [x16, :lo12:g_state+4424]
    b assemblium_main.arg_next

assemblium_main.chk_wait_idle:
    mov x0, x24
    adrp x1, opt_wait_idle
    add x1, x1, :lo12:opt_wait_idle
    call str_cmp
    cbnz x8, assemblium_main.chk_no_sandbox
    add x19, x19, #1
    cmp x19, x21
    b.hs assemblium_main.args_done
    ldr x0, [x22, x19, lsl #3]
    call str_len
    mov x1, x8
    ldr x0, [x22, x19, lsl #3]
    sub x28, x28, #16
    mov x2, x28
    call dec_to_i64
    ldr w8, [x28]
    add x28, x28, #16
    adrp x16, g_state+4408    // mov [rel g_state + BS_WAIT_IDLE_MS], eax
    str w8, [x16, :lo12:g_state+4408]
    b assemblium_main.arg_next

assemblium_main.chk_no_sandbox:
    mov x0, x24
    adrp x1, opt_no_sandbox
    add x1, x1, :lo12:opt_no_sandbox
    call str_cmp
    cbnz x8, assemblium_main.chk_url
    mov w14, #1
    adrp x16, g_opt_no_sbx
    str w14, [x16, :lo12:g_opt_no_sbx]
    mov w14, #1    // mov dword [rel g_state + BS_NO_SANDBOX], 1
    adrp x16, g_state+4404
    str w14, [x16, :lo12:g_state+4404]
    b assemblium_main.arg_next

assemblium_main.chk_url:
    ldrb w14, [x24]
    cmp w14, #45
    b.eq assemblium_main.arg_next
    adrp x16, g_opt_url
    add x16, x16, :lo12:g_opt_url
    str x24, [x16]

assemblium_main.arg_next:
    add x19, x19, #1
    b assemblium_main.arg_loop

assemblium_main.args_done:
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call dom_init
    cmp x8, #0
    b.mi assemblium_main.fatal_exit

    adrp x0, g_state+288    // lea rdi, [rel g_state + BS_LAYOUT]
    add x0, x0, :lo12:g_state+288
    call layout_init
    cmp x8, #0
    b.mi assemblium_main.fatal_exit

    adrp x0, g_state+256    // lea rdi, [rel g_state + BS_FB]
    add x0, x0, :lo12:g_state+256
    adrp x16, g_opt_width
    ldr w1, [x16, :lo12:g_opt_width]
    adrp x16, g_opt_height
    ldr w2, [x16, :lo12:g_opt_height]
    call fb_init
    cmp x8, #0
    b.mi assemblium_main.fatal_exit

    adrp x16, g_opt_width
    ldr w0, [x16, :lo12:g_opt_width]
    adrp x16, g_opt_height
    ldr w1, [x16, :lo12:g_opt_height]
    call css_set_viewport

    mov w0, #32768    // mov rdi, HISTORY_MAX * URL_MAX_LEN
    call mem_alloc_pages
    adrp x16, g_state+1664    // mov [rel g_state + BS_HIST_BUF], rax
    str x8, [x16, :lo12:g_state+1664]

    mov w0, #8192    // mov rdi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_alloc_pages
    adrp x16, g_state+3512    // mov [rel g_state + BS_NETLOG_PTR], rax
    str x8, [x16, :lo12:g_state+3512]
    adrp x16, g_state+3520    // mov dword [rel g_state + BS_NETLOG_COUNT], 0
    str wzr, [x16, :lo12:g_state+3520]

    mov w0, #16384
    call mem_alloc_pages
    adrp x16, g_state+3524    // mov [rel g_state + BS_CONSOLE_LOG_PTR], rax
    add x16, x16, :lo12:g_state+3524
    str x8, [x16]
    cbz x8, assemblium_main.skip_cwel
    adrp x0, str_console_wel
    add x0, x0, :lo12:str_console_wel
    call str_len
    adrp x16, g_state+3532    // mov [rel g_state + BS_CONSOLE_LOG_LEN], eax
    str w8, [x16, :lo12:g_state+3532]
    adrp x16, g_state+3524    // mov rdi, [rel g_state + BS_CONSOLE_LOG_PTR]
    add x16, x16, :lo12:g_state+3524
    ldr x0, [x16]
    adrp x1, str_console_wel
    add x1, x1, :lo12:str_console_wel
    mov w2, w8
    call mem_copy
assemblium_main.skip_cwel:

    mov w14, #1    // mov dword [rel g_tabs + TAB_ACTIVE], 1
    adrp x16, g_tabs
    str w14, [x16, :lo12:g_tabs]

    call sys_get_self_size
    adrp x16, g_state+1640    // mov [rel g_state + BS_ELF_SIZE], rax
    str x8, [x16, :lo12:g_state+1640]
    call sys_now_us
    adrp x16, g_state+1616    // sub rax, [rel g_state + BS_BOOT_START_US]
    ldr x15, [x16, :lo12:g_state+1616]
    sub x8, x8, x15
    adrp x16, g_state+1624    // mov [rel g_state + BS_BOOT_US], rax
    str x8, [x16, :lo12:g_state+1624]

    adrp x16, g_opt_headless
    ldr w8, [x16, :lo12:g_opt_headless]
    adrp x16, g_state+3472    // mov [rel g_state + BS_HEADLESS], eax
    str w8, [x16, :lo12:g_state+3472]
    eor w8, w8, #0x1
    adrp x16, g_state+3476    // mov [rel g_state + BS_DRAW_CHROME], eax
    str w8, [x16, :lo12:g_state+3476]
    adrp x16, g_opt_devtools
    ldr w8, [x16, :lo12:g_opt_devtools]
    adrp x16, g_state+3492    // mov [rel g_state + BS_DEVTOOLS_OPEN], eax
    str w8, [x16, :lo12:g_state+3492]
    adrp x16, g_opt_dt_tab
    ldr w8, [x16, :lo12:g_opt_dt_tab]
    adrp x16, g_state+3496    // mov [rel g_state + BS_DEVTOOLS_TAB], eax
    str w8, [x16, :lo12:g_state+3496]

// Configure HTTP/3 preference & environment proxies (HTTP_PROXY/HTTPS_PROXY/ALL_PROXY)
    adrp x16, g_opt_h3_mode
    ldr w0, [x16, :lo12:g_opt_h3_mode]
    adrp x16, g_state+3836    // mov [rel g_state + BS_PREFER_H3], edi
    str w0, [x16, :lo12:g_state+3836]
    call http_set_prefer_h3
    adrp x16, g_opt_proxy_set
    ldr w14, [x16, :lo12:g_opt_proxy_set]
    cbnz w14, assemblium_main.skip_env_proxy
    adrp x16, g_envp
    ldr x0, [x16, :lo12:g_envp]
    call http_init_env_proxy
assemblium_main.skip_env_proxy:

// Initialize persistent storage (HTTP disk cache / ServiceWorker / IndexedDB / Cookie Jar)
    adrp x16, g_opt_data_dir
    add x16, x16, :lo12:g_opt_data_dir
    ldr x0, [x16]
    adrp x16, g_state+4024    // mov [rel g_state + BS_DATA_DIR_PTR], rdi
    str x0, [x16, :lo12:g_state+4024]
    cbnz x0, assemblium_main.do_storage_init
    adrp x16, g_opt_links
    ldr w14, [x16, :lo12:g_opt_links]
    cbnz w14, assemblium_main.skip_storage_init
assemblium_main.do_storage_init:
    adrp x16, g_opt_data_dir
    add x16, x16, :lo12:g_opt_data_dir
    ldr x0, [x16]
    adrp x16, g_envp
    ldr x1, [x16, :lo12:g_envp]
    call storage_init
    adrp x16, g_opt_data_dir
    add x16, x16, :lo12:g_opt_data_dir
    ldr x0, [x16]
    call http_cookie_init
assemblium_main.skip_storage_init:

// Pass --wad path to WASI/DOOM runtime if provided
    adrp x16, g_opt_wad
    add x16, x16, :lo12:g_opt_wad
    ldr x0, [x16]
    adrp x16, g_state+4032    // mov [rel g_state + BS_WAD_PATH_PTR], rdi
    str x0, [x16, :lo12:g_state+4032]
    cbz x0, assemblium_main.no_cli_wad
    call wasi_set_wad_path
assemblium_main.no_cli_wad:

// Pre-populate Ctrl+F find query if --find was passed
    adrp x16, g_opt_find
    add x16, x16, :lo12:g_opt_find
    ldr x1, [x16]
    cbz x1, assemblium_main.no_cli_find
    mov x0, x1
    call str_len
    cmp x8, #126
    b.ls assemblium_main.cf_ok
    mov w8, #126
assemblium_main.cf_ok:
    adrp x16, g_state+3824    // mov [rel g_state + BS_FIND_LEN], eax
    str w8, [x16, :lo12:g_state+3824]
    mov w14, #1    // mov dword [rel g_state + BS_FIND_OPEN], 1
    adrp x16, g_state+3820
    str w14, [x16, :lo12:g_state+3820]
    adrp x0, g_state+3840    // lea rdi, [rel g_state + BS_FIND_BUF]
    add x0, x0, :lo12:g_state+3840
    adrp x16, g_opt_find
    add x16, x16, :lo12:g_opt_find
    ldr x1, [x16]
    mov w2, w8
    stp x8, x0, [x28, #-16]!
    call mem_copy
    ldp x8, x0, [x28], #16
    strb wzr, [x0, x8]
assemblium_main.no_cli_find:

// Initialize TrueType (.ttf) Bezier rasterizer & raw clone+futex workers
// (skip on pure text-only --links/--text/--markdown CLI for sub-12ms extraction!)
    adrp x16, g_opt_headless
    ldr w14, [x16, :lo12:g_opt_headless]
    cbz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_shot
    add x16, x16, :lo12:g_opt_shot
    ldr x14, [x16]
    cbnz x14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_pdf
    add x16, x16, :lo12:g_opt_pdf
    ldr x14, [x16]
    cbnz x14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_audio
    add x16, x16, :lo12:g_opt_audio
    ldr x14, [x16]
    cbnz x14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_stats
    ldr w14, [x16, :lo12:g_opt_stats]
    cbnz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_cdp_port
    ldr w14, [x16, :lo12:g_opt_cdp_port]
    cbnz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_mcp
    ldr w14, [x16, :lo12:g_opt_mcp]
    cbnz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_serve
    ldr w14, [x16, :lo12:g_opt_serve]
    cbnz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_a11y
    ldr w14, [x16, :lo12:g_opt_a11y]
    cbnz w14, assemblium_main.init_gfx_thr
    adrp x16, g_opt_json
    ldr w14, [x16, :lo12:g_opt_json]
    cbnz w14, assemblium_main.init_gfx_thr
    b assemblium_main.skip_thr
assemblium_main.init_gfx_thr:
    adrp x16, g_opt_font
    add x16, x16, :lo12:g_opt_font
    ldr x0, [x16]
    call ttf_init
    adrp x16, g_state+3816    // mov [rel g_state + BS_TTF_ACTIVE], eax
    str w8, [x16, :lo12:g_state+3816]

    mov w0, #4
    call threads_init
    call threads_get_count
    adrp x16, g_state+3968    // mov [rel g_state + BS_THREAD_COUNT], eax
    str w8, [x16, :lo12:g_state+3968]

// Probe raw Linux kernel ALSA PCM ioctl (clean 0 fallback on headless hosts)
    mov w0, #44100
    mov w1, #2
    call alsa_init
    adrp x16, g_state+4016    // mov [rel g_state + BS_ALSA_ACTIVE], eax
    str w8, [x16, :lo12:g_state+4016]
assemblium_main.skip_thr:

// Handle --test-isolation self-test (spawns 2 isolated renderers, checks Landlock, crashes Tab 0, verifies Tab 1 alive!)
    adrp x16, g_opt_test_iso
    ldr w14, [x16, :lo12:g_opt_test_iso]
    cbz w14, assemblium_main.chk_iso_flag
    call run_isolation_self_test
    mov w0, w8
    call sys_exit

assemblium_main.chk_iso_flag:
    adrp x16, g_opt_isolate
    ldr w14, [x16, :lo12:g_opt_isolate]
    cbz w14, assemblium_main.after_iso_init
    call iso_init_browser
    mov w0, #0
    adrp x16, g_opt_width
    ldr w1, [x16, :lo12:g_opt_width]
    adrp x16, g_opt_height
    ldr w2, [x16, :lo12:g_opt_height]
    call iso_spawn_renderer
    cmp x8, #0
    b.mi assemblium_main.after_iso_init
    mov w14, #1    // mov dword [rel g_state + BS_ISOLATION_ACTIVE], 1
    adrp x16, g_state+3976
    str w14, [x16, :lo12:g_state+3976]
    sub x28, x28, #32
    mov w0, #0
    mov x1, x28    // pid_out
    add x2, x28, #8    // crashed_out
    add x3, x28, #16    // memfd_bytes_out
    add x4, x28, #24    // landlock_out
    call iso_get_info
    ldr w8, [x28]
    adrp x16, g_state+3980    // mov [rel g_state + BS_RENDERER_PID], eax
    str w8, [x16, :lo12:g_state+3980]
    ldr w8, [x28, #8]
    adrp x16, g_state+3984    // mov [rel g_state + BS_RENDERER_CRASHED], eax
    str w8, [x16, :lo12:g_state+3984]
    ldr x8, [x28, #16]
    adrp x16, g_state+4000    // mov [rel g_state + BS_MEMFD_BYTES], rax
    str x8, [x16, :lo12:g_state+4000]
    ldr w8, [x28, #24]
    adrp x16, g_state+3988    // mov [rel g_state + BS_LANDLOCK_ACTIVE], eax
    str w8, [x16, :lo12:g_state+3988]
    add x28, x28, #32
assemblium_main.after_iso_init:

// Sandbox-by-default in --headless, --mcp, and serve modes (unless --no-sandbox);
// explicit --sandbox fails closed on error, default auto-sandbox degrades cleanly on nested containers.
    adrp x16, g_opt_sandbox
    ldr w14, [x16, :lo12:g_opt_sandbox]
    cbnz w14, assemblium_main.do_explicit_sbx
    adrp x16, g_opt_no_sbx
    ldr w14, [x16, :lo12:g_opt_no_sbx]
    cbnz w14, assemblium_main.after_sandbox
    adrp x16, g_opt_headless
    ldr w14, [x16, :lo12:g_opt_headless]
    cbnz w14, assemblium_main.do_auto_sbx
    adrp x16, g_opt_mcp
    ldr w14, [x16, :lo12:g_opt_mcp]
    cbnz w14, assemblium_main.do_auto_sbx
    adrp x16, g_opt_serve
    ldr w14, [x16, :lo12:g_opt_serve]
    cbnz w14, assemblium_main.do_auto_sbx
    b assemblium_main.after_sandbox
assemblium_main.do_auto_sbx:
    call sys_install_seccomp_sandbox
    cmp x8, #0
    b.mi assemblium_main.after_sandbox
    mov w14, #1    // mov dword [rel g_state + BS_SANDBOX_ACTIVE], 1
    adrp x16, g_state+3812
    str w14, [x16, :lo12:g_state+3812]
    b assemblium_main.after_sandbox
assemblium_main.do_explicit_sbx:
    call sys_install_seccomp_sandbox
    cmp x8, #0
    b.mi assemblium_main.sbx_err
    mov w14, #1    // mov dword [rel g_state + BS_SANDBOX_ACTIVE], 1
    adrp x16, g_state+3812
    str w14, [x16, :lo12:g_state+3812]
    adrp x16, g_opt_sec_test
    ldr w14, [x16, :lo12:g_opt_sec_test]
    cbz w14, assemblium_main.after_sandbox
    call sys_test_seccomp_violation
    mov w0, #99
    call sys_exit
assemblium_main.after_sandbox:

// assemblium serve --port <N> [--workers <K>] warm HTTP API daemon!
    adrp x16, g_opt_serve
    ldr w14, [x16, :lo12:g_opt_serve]
    cbz w14, assemblium_main.not_serve
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    adrp x16, g_opt_srv_port
    ldr w1, [x16, :lo12:g_opt_srv_port]
    adrp x16, g_opt_srv_wrks
    ldr w2, [x16, :lo12:g_opt_srv_wrks]
    call serve_run_loop
    mov w0, #0
    call sys_exit
assemblium_main.not_serve:

// --mcp stdio server mode!
    adrp x16, g_opt_mcp
    ldr w14, [x16, :lo12:g_opt_mcp]
    cbz w14, assemblium_main.not_mcp
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    call mcp_serve_loop
    mov w0, #0
    call sys_exit
assemblium_main.not_mcp:

// Initialize CDP server if requested
    adrp x16, g_opt_cdp_port
    ldr w1, [x16, :lo12:g_opt_cdp_port]
    cbz w1, assemblium_main.after_cdp_init
    adrp x0, g_state+432    // lea rdi, [rel g_state + BS_CDP]
    add x0, x0, :lo12:g_state+432
    call cdp_init
    cmp x8, #0
    b.mi assemblium_main.cdp_err
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_cdp_ready
    add x1, x1, :lo12:str_cdp_ready
    call print_cstr
    mov w0, #2    // mov edi, STDERR_FD
    adrp x16, g_opt_cdp_port
    ldr w1, [x16, :lo12:g_opt_cdp_port]
    call print_u64
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_cdp_tail
    add x1, x1, :lo12:str_cdp_tail
    call print_cstr
assemblium_main.after_cdp_init:

// Determine initial URL (default = assemblium://about!)
    adrp x16, g_opt_url
    add x16, x16, :lo12:g_opt_url
    ldr x0, [x16]
    cbnz x0, assemblium_main.have_url
    adrp x16, g_opt_headless
    ldr w14, [x16, :lo12:g_opt_headless]
    cbz w14, assemblium_main.use_default_url
    adrp x16, g_opt_cdp_port
    ldr w14, [x16, :lo12:g_opt_cdp_port]
    cbnz w14, assemblium_main.run_headless_cdp
assemblium_main.use_default_url:
    adrp x0, str_about_url
    add x0, x0, :lo12:str_about_url
    adrp x16, g_opt_url
    add x16, x16, :lo12:g_opt_url
    str x0, [x16]
assemblium_main.have_url:
    sub x28, x28, #1024    // sub rsp, URL_MAX_LEN
    mov x1, x28
    call normalize_input_url
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    mov x1, x28
    mov x2, x8
    call browser_navigate
    add x28, x28, #1024    // add rsp, URL_MAX_LEN
    cmp x8, #0
    b.pl assemblium_main.nav_ok
    adrp x16, g_opt_headless
    ldr w14, [x16, :lo12:g_opt_headless]
    cbz w14, assemblium_main.nav_ok
    adrp x16, g_opt_cdp_port
    ldr w14, [x16, :lo12:g_opt_cdp_port]
    cbnz w14, assemblium_main.nav_ok
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_fetch
    add x1, x1, :lo12:str_err_fetch
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.nav_ok:
    call sys_get_rss_kb
    adrp x16, g_state+1648    // mov [rel g_state + BS_RSS_KB], rax
    str x8, [x16, :lo12:g_state+1648]

    adrp x16, g_opt_headless
    ldr w14, [x16, :lo12:g_opt_headless]
    cbz w14, assemblium_main.run_gui

    adrp x16, g_opt_markdown
    ldr w14, [x16, :lo12:g_opt_markdown]
    cbz w14, assemblium_main.chk_out_text
    // cmp dword [rel g_state + BS_MAIN_ONLY], 0
    adrp x16, g_state+4396
    ldr w14, [x16, :lo12:g_state+4396]
    cbnz w14, assemblium_main.do_md_main_only
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    mov w1, #1    // mov esi, STDOUT_FD
    call cli_render_markdown
    b assemblium_main.chk_out_text
assemblium_main.do_md_main_only:
    mov w0, #0x100000
    call mem_alloc_pages
    cbz x8, assemblium_main.chk_out_text
    str x8, [x28, #-8]!
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    mov x1, x8
    mov w2, #0x100000
    mov w3, #1
    call cli_render_markdown_ex
    mov x2, x8
    ldr x1, [x28], #8
    str x1, [x28, #-8]!
    mov w0, #1    // mov edi, STDOUT_FD
    call sys_write_all
    ldr x0, [x28], #8
    mov w1, #0x100000
    call mem_free_pages
assemblium_main.chk_out_text:
    adrp x16, g_opt_text
    ldr w14, [x16, :lo12:g_opt_text]
    cbz w14, assemblium_main.chk_out_links
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    mov w1, #1    // mov esi, STDOUT_FD
    call cli_render_text
assemblium_main.chk_out_links:
    adrp x16, g_opt_links
    ldr w14, [x16, :lo12:g_opt_links]
    cbz w14, assemblium_main.chk_out_select
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    mov w1, #1    // mov esi, STDOUT_FD
    call cli_render_links
assemblium_main.chk_out_select:
    // cmp qword [rel g_state + BS_SELECT_PTR], 0
    adrp x16, g_state+4416
    ldr x14, [x16, :lo12:g_state+4416]
    cbz x14, assemblium_main.chk_out_a11y
    mov w0, #0x100000
    call mem_alloc_pages
    cbz x8, assemblium_main.chk_out_a11y
    str x8, [x28, #-8]!
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    adrp x16, g_state+4416    // mov rsi, [rel g_state + BS_SELECT_PTR]
    ldr x1, [x16, :lo12:g_state+4416]
    mov x2, x8
    mov w3, #0x100000
    call cli_render_select
    mov x2, x8
    ldr x1, [x28], #8
    str x1, [x28, #-8]!
    mov w0, #1    // mov edi, STDOUT_FD
    call sys_write_all
    ldr x0, [x28], #8
    mov w1, #0x100000
    call mem_free_pages
assemblium_main.chk_out_a11y:
    adrp x16, g_opt_a11y
    ldr w14, [x16, :lo12:g_opt_a11y]
    cbz w14, assemblium_main.chk_out_json
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    adrp x1, g_state+288    // lea rsi, [rel g_state + BS_LAYOUT]
    add x1, x1, :lo12:g_state+288
    call a11y_build
    mov w0, #0x80000
    call mem_alloc_pages
    cbz x8, assemblium_main.chk_out_json
    str x8, [x28, #-8]!
    mov x0, x8
    mov w1, #0x80000
    call a11y_format_text
    mov w2, w8
    ldr x1, [x28], #8
    str x1, [x28, #-8]!
    mov w0, #1    // mov edi, STDOUT_FD
    call sys_write_all
    ldr x0, [x28], #8
    mov w1, #0x80000
    call mem_free_pages
assemblium_main.chk_out_json:
    adrp x16, g_opt_json
    ldr w14, [x16, :lo12:g_opt_json]
    cbz w14, assemblium_main.chk_out_stats
    mov w0, #0x100000
    call mem_alloc_pages
    cbz x8, assemblium_main.chk_out_stats
    str x8, [x28, #-8]!
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    mov x1, x8
    mov w2, #0x100000
    call cli_render_json
    mov x2, x8
    ldr x1, [x28], #8
    str x1, [x28, #-8]!
    mov w0, #1    // mov edi, STDOUT_FD
    call sys_write_all
    ldr x0, [x28], #8
    mov w1, #0x100000
    call mem_free_pages
assemblium_main.chk_out_stats:
    adrp x16, g_opt_stats
    ldr w14, [x16, :lo12:g_opt_stats]
    cbz w14, assemblium_main.chk_out_shot
    call print_stats_stdout
assemblium_main.chk_out_shot:
    adrp x16, g_opt_shot
    add x16, x16, :lo12:g_opt_shot
    ldr x0, [x16]
    cbz x0, assemblium_main.chk_out_pdf
    call save_screenshot_png
    cmp x8, #0
    b.pl assemblium_main.chk_out_pdf
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_png
    add x1, x1, :lo12:str_err_png
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.chk_out_pdf:
    adrp x16, g_opt_pdf
    add x16, x16, :lo12:g_opt_pdf
    ldr x1, [x16]
    cbz x1, assemblium_main.chk_out_audio
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    call pdf_export_file
    cmp x8, #0
    b.pl assemblium_main.chk_out_audio
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_pdf
    add x1, x1, :lo12:str_err_pdf
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.chk_out_audio:
    adrp x16, g_opt_audio
    add x16, x16, :lo12:g_opt_audio
    ldr x0, [x16]
    cbz x0, assemblium_main.chk_headless_cdp
    mov w1, #500
    mov w2, #44100
    call audio_write_wav
    cmp x8, #0
    b.pl assemblium_main.chk_headless_cdp
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_wav
    add x1, x1, :lo12:str_err_wav
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.chk_headless_cdp:
    adrp x16, g_opt_cdp_port
    ldr w14, [x16, :lo12:g_opt_cdp_port]
    cbnz w14, assemblium_main.run_headless_cdp
    mov w0, #0
    call sys_exit

assemblium_main.run_headless_cdp:
    adrp x0, g_state+432    // lea rdi, [rel g_state + BS_CDP]
    add x0, x0, :lo12:g_state+432
    adrp x1, g_state
    add x1, x1, :lo12:g_state
    mov w2, #100
    call cdp_serve_once
    b assemblium_main.run_headless_cdp

// ============================================================================
// Interactive Raw X11 / Raw Wayland GUI Mode
// ============================================================================
assemblium_main.run_gui:
    adrp x0, g_state+336    // lea rdi, [rel g_state + BS_X11]
    add x0, x0, :lo12:g_state+336
    adrp x16, g_opt_width
    ldr w1, [x16, :lo12:g_opt_width]
    adrp x16, g_opt_height
    ldr w2, [x16, :lo12:g_opt_height]
    adrp x16, g_envp
    ldr x3, [x16, :lo12:g_envp]
    call disp_connect
    cmp x8, #0
    b.mi assemblium_main.x11_err

    call gui_update_title
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    call tab_sync_active_meta
    mov w14, #1    // mov dword [rel g_state + BS_NEEDS_REPAINT], 1
    adrp x16, g_state+1604
    str w14, [x16, :lo12:g_state+1604]

assemblium_main.gui_loop:
// Tick animated GIFs and VP8 WebM <video> elements if present
    // cmp dword [rel g_state + BS_DOC + DOC_IMAGE_COUNT], 0
    adrp x16, g_state+80
    ldr w14, [x16, :lo12:g_state+80]
    cbz w14, assemblium_main.gui_chk_raf
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    str x8, [x28, #-8]!
    mov x1, x8
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call gif_tick_animations
    cbz w8, assemblium_main.tick_webm
    mov w14, #1    // mov dword [rel g_state + BS_NEEDS_REPAINT], 1
    adrp x16, g_state+1604
    str w14, [x16, :lo12:g_state+1604]
assemblium_main.tick_webm:
    ldr x1, [x28], #8
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call webm_tick_videos
    cbz w8, assemblium_main.tick_mp4
    mov w14, #1    // mov dword [rel g_state + BS_NEEDS_REPAINT], 1
    adrp x16, g_state+1604
    str w14, [x16, :lo12:g_state+1604]
assemblium_main.tick_mp4:
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call mp4_tick_videos
    cbz w8, assemblium_main.gui_chk_raf
    mov w14, #1    // mov dword [rel g_state + BS_NEEDS_REPAINT], 1
    adrp x16, g_state+1604
    str w14, [x16, :lo12:g_state+1604]

assemblium_main.gui_chk_raf:
// Tick JS requestAnimationFrame / setTimeout timers
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call js_has_raf
    cbz x8, assemblium_main.gui_chk_paint
    call sys_now_us
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3    // now_ms
    msub x2, x12, x3, x8
    mov x8, x12
    mov x1, x8
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call js_tick_timers
    cbz x8, assemblium_main.gui_chk_paint
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call js_vm_get_jit_used
    adrp x16, g_state+3488    // mov [rel g_state + BS_JIT_USED], eax
    str w8, [x16, :lo12:g_state+3488]
    // cmp dword [rel g_state + BS_DOC + DOC_DIRTY], 0
    adrp x16, g_state+132
    ldr w14, [x16, :lo12:g_state+132]
    cbz w14, assemblium_main.raf_paint_only
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call css_apply_document
    adrp x16, g_state+132    // mov dword [rel g_state + BS_DOC + DOC_DIRTY], 0
    str wzr, [x16, :lo12:g_state+132]
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    call layout_build
assemblium_main.raf_paint_only:
    mov w14, #1    // mov dword [rel g_state + BS_NEEDS_REPAINT], 1
    adrp x16, g_state+1604
    str w14, [x16, :lo12:g_state+1604]

assemblium_main.gui_chk_paint:
    // cmp dword [rel g_state + BS_NEEDS_REPAINT], 0
    adrp x16, g_state+1604
    ldr w14, [x16, :lo12:g_state+1604]
    cbz w14, assemblium_main.gui_poll
    call sys_get_rss_kb
    adrp x16, g_state+1648    // mov [rel g_state + BS_RSS_KB], rax
    str x8, [x16, :lo12:g_state+1648]
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call js_vm_get_jit_used
    adrp x16, g_state+3488    // mov [rel g_state + BS_JIT_USED], eax
    str w8, [x16, :lo12:g_state+3488]
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    call tab_sync_active_meta
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    mov w1, #1
    call layout_paint
    adrp x0, g_state+336    // lea rdi, [rel g_state + BS_X11]
    add x0, x0, :lo12:g_state+336
    adrp x1, g_state+256    // lea rsi, [rel g_state + BS_FB]
    add x1, x1, :lo12:g_state+256
    call disp_present
    adrp x16, g_state+1604    // mov dword [rel g_state + BS_NEEDS_REPAINT], 0
    str wzr, [x16, :lo12:g_state+1604]

assemblium_main.gui_poll:
// Use 14ms poll timeout (~60 FPS) when rAF/timer is active, else 50ms
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    call js_has_raf
    mov w2, #50
    cbz x8, assemblium_main.poll_fd
    mov w2, #14
assemblium_main.poll_fd:
    adrp x16, g_state+436    // mov esi, [rel g_state + BS_CDP + CDP_CLIENT_FD]
    ldr w1, [x16, :lo12:g_state+436]
    cmp w1, #0
    b.ge assemblium_main.have_extra_fd
    adrp x16, g_state+432    // mov esi, [rel g_state + BS_CDP + CDP_LISTEN_FD]
    ldr w1, [x16, :lo12:g_state+432]
assemblium_main.have_extra_fd:
    sub x28, x28, #32    // sub rsp, EV_SIZE
    adrp x0, g_state+336    // lea rdi, [rel g_state + BS_X11]
    add x0, x0, :lo12:g_state+336
    mov x3, x28
    call disp_poll_event
    cmp x8, #0
    b.lt assemblium_main.gui_quit_pop
    b.eq assemblium_main.gui_timeout_pop
    cmp x8, #2
    b.eq assemblium_main.gui_cdp_pop

    mov x0, x28
    call gui_handle_event
    add x28, x28, #32    // add rsp, EV_SIZE
    cbnz x8, assemblium_main.gui_quit
    b assemblium_main.gui_loop

assemblium_main.gui_cdp_pop:
    add x28, x28, #32    // add rsp, EV_SIZE
    adrp x0, g_state+432    // lea rdi, [rel g_state + BS_CDP]
    add x0, x0, :lo12:g_state+432
    adrp x1, g_state
    add x1, x1, :lo12:g_state
    mov w2, #0
    call cdp_serve_once
    b assemblium_main.gui_loop

assemblium_main.gui_timeout_pop:
    add x28, x28, #32    // add rsp, EV_SIZE
    adrp x16, g_state+432    // cmp dword [rel g_state + BS_CDP + CDP_LISTEN_FD], 0
    ldr w14, [x16, :lo12:g_state+432]
    cmp w14, #0
    b.lt assemblium_main.gui_loop
    adrp x0, g_state+432    // lea rdi, [rel g_state + BS_CDP]
    add x0, x0, :lo12:g_state+432
    adrp x1, g_state
    add x1, x1, :lo12:g_state
    mov w2, #0
    call cdp_serve_once
    b assemblium_main.gui_loop

assemblium_main.gui_quit_pop:
    add x28, x28, #32    // add rsp, EV_SIZE
assemblium_main.gui_quit:
    // cmp dword [rel g_state + BS_ISOLATION_ACTIVE], 0
    adrp x16, g_state+3976
    ldr w14, [x16, :lo12:g_state+3976]
    cbz w14, assemblium_main.no_iso_down
    call iso_shutdown_all
assemblium_main.no_iso_down:
    adrp x0, g_state+336    // lea rdi, [rel g_state + BS_X11]
    add x0, x0, :lo12:g_state+336
    call disp_close
    adrp x16, g_state+432    // cmp dword [rel g_state + BS_CDP + CDP_LISTEN_FD], 0
    ldr w14, [x16, :lo12:g_state+432]
    cmp w14, #0
    b.lt assemblium_main.clean_exit
    adrp x0, g_state+432    // lea rdi, [rel g_state + BS_CDP]
    add x0, x0, :lo12:g_state+432
    call cdp_close
assemblium_main.clean_exit:
    mov w0, #0
    call sys_exit

assemblium_main.cdp_err:
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_cdp
    add x1, x1, :lo12:str_err_cdp
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.x11_err:
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_x11
    add x1, x1, :lo12:str_err_x11
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.sbx_err:
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_err_sbx
    add x1, x1, :lo12:str_err_sbx
    call print_cstr
    mov w0, #1
    call sys_exit

assemblium_main.fatal_exit:
    mov w0, #1
    call sys_exit

// ============================================================================
// Display Backend Dispatch (Raw X11 vs Raw Wayland)
// ============================================================================
disp_connect:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov x23, x3
    adrp x16, g_opt_disp_mode
    ldr w8, [x16, :lo12:g_opt_disp_mode]
    cmp w8, #1
    b.eq disp_connect.use_x11
    cmp w8, #2
    b.eq disp_connect.use_wl
    cmp w8, #3
    b.eq disp_connect.use_droid
// Auto: try Wayland if available, else X11
    mov x0, x23
    call wl_is_available
    cbz w8, disp_connect.use_x11
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov x3, x23
    call wl_connect
    cmp x8, #0
    b.pl disp_connect.wl_ok
disp_connect.use_x11:
    adrp x16, g_state+3992    // mov dword [rel g_state + BS_DISPLAY_BACKEND], 0
    str wzr, [x16, :lo12:g_state+3992]
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov x3, x23
    call x11_connect
    b disp_connect.d_ret
disp_connect.use_wl:
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov x3, x23
    call wl_connect
    cmp x8, #0
    b.mi disp_connect.d_ret
disp_connect.wl_ok:
    mov w14, #1    // mov dword [rel g_state + BS_DISPLAY_BACKEND], 1
    adrp x16, g_state+3992
    str w14, [x16, :lo12:g_state+3992]
    b disp_connect.d_ret
disp_connect.use_droid:
    mov w14, #2    // mov dword [rel g_state + BS_DISPLAY_BACKEND], 2
    adrp x16, g_state+3992
    str w14, [x16, :lo12:g_state+3992]
    call android_connect
disp_connect.d_ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

disp_set_title:
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 1
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #1
    b.eq wl_set_title
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 2
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #2
    b.eq android_set_title
    b x11_set_title

disp_present:
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 1
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #1
    b.eq wl_present
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 2
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #2
    b.eq android_present
    b x11_present

disp_poll_event:
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 1
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #1
    b.eq wl_poll_event
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 2
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #2
    b.eq android_poll_event
    b x11_poll_event

disp_close:
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 1
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #1
    b.eq wl_close
    adrp x16, g_state+3992    // cmp dword [rel g_state + BS_DISPLAY_BACKEND], 2
    ldr w14, [x16, :lo12:g_state+3992]
    cmp w14, #2
    b.eq android_close
    b x11_close

// ============================================================================
// run_isolation_self_test() -> eax (0 pass, 1 fail)
// ============================================================================
run_isolation_self_test:
    call iso_init_browser
    mov w0, #0
    mov w1, #320
    mov w2, #240
    call iso_spawn_renderer
    cmp x8, #0
    b.mi run_isolation_self_test.iso_fail
    mov w0, #1
    mov w1, #320
    mov w2, #240
    call iso_spawn_renderer
    cmp x8, #0
    b.mi run_isolation_self_test.iso_fail
// Verify Landlock + seccomp sandbox blocks /etc/shadow inside Tab 0
    mov w0, #0
    call iso_renderer_test_sandbox
    cmp x8, #0
    b.mi run_isolation_self_test.iso_fail
// Inject ud2 crash into Tab 0 -> must isolate cleanly!
    mov w0, #0
    call iso_renderer_inject_crash
    cmp x8, #0
    b.mi run_isolation_self_test.iso_fail
// Verify Tab 1 is still alive!
    mov w0, #1
    call iso_renderer_ping
    cmp x8, #0
    b.mi run_isolation_self_test.iso_fail
    call iso_shutdown_all
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_iso_ok
    add x1, x1, :lo12:str_iso_ok
    call print_cstr
    mov w8, #0
    return
run_isolation_self_test.iso_fail:
    call iso_shutdown_all
    mov w0, #2    // mov edi, STDERR_FD
    adrp x1, str_iso_fail
    add x1, x1, :lo12:str_iso_fail
    call print_cstr
    mov w8, #1
    return

// ============================================================================
// detect_cpu_features() -> eax = bit0:AVX2, bit1:AES-NI+PCLMULQDQ
// ============================================================================
detect_cpu_avx2:
    str x19, [x28, #-8]!
    mov w4, #0
    mov w8, #1
    bl __cpuid
    ubfx w15, w3, #25, #1    // AES-NI
    negs wzr, w15
    b.hs detect_cpu_avx2.chk_leaf7
    ubfx w15, w3, #1, #1    // PCLMULQDQ
    negs wzr, w15
    b.hs detect_cpu_avx2.chk_leaf7
    orr w4, w4, #0x2
detect_cpu_avx2.chk_leaf7:
    mov w8, #0
    bl __cpuid
    cmp w8, #7
    b.lo detect_cpu_avx2.done_cpu
    mov w8, #7
    mov w3, #0
    bl __cpuid
    ubfx w15, w19, #5, #1    // AVX2
    negs wzr, w15
    b.hs detect_cpu_avx2.done_cpu
    orr w4, w4, #0x1
detect_cpu_avx2.done_cpu:
    mov w8, w4
    ldr x19, [x28], #8
    return

// ============================================================================
// build_about_html(rdi=out_buf) -> rax = length
// Generates the live assemblium://about HTML page with ELF size & CPUID SIMD.
// ============================================================================
build_about_html:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // cursor
    mov x21, x0    // start

// Helper macro-like appends using str_len + mem_copy
    adrp x0, about_html_p1
    add x0, x0, :lo12:about_html_p1
    call str_len
    mov x22, x8
    mov x0, x19
    adrp x1, about_html_p1
    add x1, x1, :lo12:about_html_p1
    mov x2, x22
    call mem_copy
    add x19, x19, x22

// ELF size in KB
    adrp x16, g_state+1640    // mov rdi, [rel g_state + BS_ELF_SIZE]
    ldr x0, [x16, :lo12:g_state+1640]
    lsr x0, x0, #10
    mov x1, x19
    call u64_to_dec
    add x19, x19, x8

    adrp x0, about_html_p2
    add x0, x0, :lo12:about_html_p2
    call str_len
    mov x22, x8
    mov x0, x19
    adrp x1, about_html_p2
    add x1, x1, :lo12:about_html_p2
    mov x2, x22
    call mem_copy
    add x19, x19, x22

// ELF size in bytes
    adrp x16, g_state+1640    // mov rdi, [rel g_state + BS_ELF_SIZE]
    ldr x0, [x16, :lo12:g_state+1640]
    mov x1, x19
    call u64_to_dec
    add x19, x19, x8

    adrp x0, about_html_p3
    add x0, x0, :lo12:about_html_p3
    call str_len
    mov x22, x8
    mov x0, x19
    adrp x1, about_html_p3
    add x1, x1, :lo12:about_html_p3
    mov x2, x22
    call mem_copy
    add x19, x19, x22

// CPUID SIMD + AES-NI string
    call detect_cpu_avx2
    adrp x1, about_html_simd_full
    add x1, x1, :lo12:about_html_simd_full
    cmp w8, #3
    b.eq build_about_html.copy_simd
    adrp x1, about_html_simd_avx2
    add x1, x1, :lo12:about_html_simd_avx2
    tst w8, #0x1
    b.ne build_about_html.copy_simd
    adrp x1, about_html_simd_sse2
    add x1, x1, :lo12:about_html_simd_sse2
build_about_html.copy_simd:
    str x1, [x28, #-8]!
    mov x0, x1
    call str_len
    mov x22, x8
    ldr x1, [x28], #8
    mov x0, x19
    mov x2, x22
    call mem_copy
    add x19, x19, x22

    adrp x0, about_html_p3b
    add x0, x0, :lo12:about_html_p3b
    call str_len
    mov x22, x8
    mov x0, x19
    adrp x1, about_html_p3b
    add x1, x1, :lo12:about_html_p3b
    mov x2, x22
    call mem_copy
    add x19, x19, x22

    adrp x16, g_state+3968    // mov edi, [rel g_state + BS_THREAD_COUNT]
    ldr w0, [x16, :lo12:g_state+3968]
    mov x1, x19
    call u64_to_dec
    add x19, x19, x8

    adrp x0, about_html_p3c
    add x0, x0, :lo12:about_html_p3c
    call str_len
    mov x22, x8
    mov x0, x19
    adrp x1, about_html_p3c
    add x1, x1, :lo12:about_html_p3c
    mov x2, x22
    call mem_copy
    add x19, x19, x22

    strb wzr, [x19]
    mov x8, x19
    sub x8, x8, x21
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// run_cli_js_bench()
// ============================================================================
run_cli_js_bench:
    sub x28, x28, #48
    mov x0, x28
    add x1, x28, #8
    add x2, x28, #16
    add x3, x28, #24
    call js_jit_bench

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_hdr
    add x1, x1, :lo12:str_bench_hdr
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_int
    add x1, x1, :lo12:str_bench_int
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_us
    add x1, x1, :lo12:str_bench_us
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28, #16]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_end
    add x1, x1, :lo12:str_bench_end
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_jit
    add x1, x1, :lo12:str_bench_jit
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28, #8]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_us
    add x1, x1, :lo12:str_bench_us
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28, #24]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_end
    add x1, x1, :lo12:str_bench_end
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_spd
    add x1, x1, :lo12:str_bench_spd
    call print_cstr
    ldr x8, [x28]
    ldr x3, [x28, #8]
    cbnz x3, run_cli_js_bench.div_spd
    mov w3, #1
run_cli_js_bench.div_spd:
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov w0, #1    // mov edi, STDOUT_FD
    mov x1, x8
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_bench_x
    add x1, x1, :lo12:str_bench_x
    call print_cstr
    ldr x8, [x28, #16]
    ldr x15, [x28, #24]
    cmp x8, x15
    b.ne run_cli_js_bench.neq
    adrp x1, str_bench_eq
    add x1, x1, :lo12:str_bench_eq
    b run_cli_js_bench.p_eq
run_cli_js_bench.neq:
    adrp x1, str_bench_neq
    add x1, x1, :lo12:str_bench_neq
run_cli_js_bench.p_eq:
    mov w0, #1    // mov edi, STDOUT_FD
    call print_cstr

    add x28, x28, #48
    return

// ============================================================================
// netlog_record(rdi=state_ptr, rsi=url_ptr, rdx=url_len, rcx=resp_ptr)
// ============================================================================
netlog_record:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x3
    ldr x4, [x19, #3512]    // mov r8, [rbx + BS_NETLOG_PTR]
    cbz x4, netlog_record.done
    ldr w8, [x19, #3520]    // mov eax, [rbx + BS_NETLOG_COUNT]
    cmp w8, #64    // cmp eax, NETLOG_MAX
    b.hs netlog_record.done
    ldr w14, [x19, #3520]    // inc dword [rbx + BS_NETLOG_COUNT]
    add w14, w14, #1
    str w14, [x19, #3520]
    lsl x8, x8, #7
    add x22, x4, x8

    ldr w8, [x21]    // mov eax, [r12 + RESP_STATUS]
    str w8, [x22]    // mov [r13 + NLOG_STATUS], eax
    ldr w8, [x21, #1280]    // mov eax, [r12 + RESP_USED_H2]
    // cmp dword [r12 + RESP_USED_H3], 0
    ldr w14, [x21, #1304]
    cbz w14, netlog_record.chk_file_proto
    mov w8, #3
    b netlog_record.proto_set
netlog_record.chk_file_proto:
    // cmp dword [r12 + RESP_USED_TLS], 0
    ldr w14, [x21, #4]
    cbnz w14, netlog_record.proto_set
    cmp x2, #7
    b.lo netlog_record.proto_set
    ldr w14, [x1]
    movz w13, #0x6966
    movk w13, #0x656c, lsl #16
    cmp w14, w13
    b.ne netlog_record.proto_set
    mov w8, #2
netlog_record.proto_set:
    str w8, [x22, #4]    // mov [r13 + NLOG_USED_H2], eax
    ldr w8, [x21, #1284]    // mov eax, [r12 + RESP_CERT_VERIFIED]
    // cmp dword [r12 + RESP_USED_PQ], 0
    ldr w14, [x21, #1308]
    cbz w14, netlog_record.cert_flags_ok
    orr w8, w8, #0x2    // bit1 = PQ X25519MLKEM768
netlog_record.cert_flags_ok:
    str w8, [x22, #8]    // mov [r13 + NLOG_CERT_OK], eax
    ldr w8, [x21, #1288]    // mov eax, [r12 + RESP_DNS_US]
    str w8, [x22, #12]    // mov [r13 + NLOG_DNS_US], eax
    ldr w8, [x21, #1292]    // mov eax, [r12 + RESP_TLS_US]
    str w8, [x22, #16]    // mov [r13 + NLOG_TLS_US], eax
    ldr x8, [x21, #32]    // mov rax, [r12 + RESP_ELAPSED_US]
    str w8, [x22, #20]    // mov [r13 + NLOG_TOTAL_US], eax
    ldr x8, [x21, #1296]    // mov rax, [r12 + RESP_RAW_WIRE_LEN]
    cbnz x8, netlog_record.w_ok
    ldr x8, [x21, #16]    // mov rax, [r12 + RESP_BODY_LEN]
netlog_record.w_ok:
    str w8, [x22, #24]    // mov [r13 + NLOG_WIRE_BYTES], eax
    ldr x8, [x21, #16]    // mov rax, [r12 + RESP_BODY_LEN]
    str w8, [x22, #28]    // mov [r13 + NLOG_BODY_BYTES], eax

    cmp x2, #91
    b.ls netlog_record.ul_ok
    mov w2, #91
netlog_record.ul_ok:
    str w2, [x22, #32]    // mov [r13 + NLOG_URL_LEN], edx
    add x0, x22, #36    // lea rdi, [r13 + NLOG_URL]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x16, x22, x2    // mov byte [r13 + NLOG_URL + rdx], 0
    strb wzr, [x16, #36]

netlog_record.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// normalize_input_url(rdi=cstr, rsi=out_buf) -> rax = len
// ============================================================================
normalize_input_url:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    call str_len
    mov x22, x8
    mov w3, #0
normalize_input_url.scan:
    add x2, x3, #3
    cmp x2, x22
    b.hi normalize_input_url.no_scheme
    ldrb w14, [x19, x3]
    cmp w14, #58
    b.ne normalize_input_url.scan_next
    add x16, x19, x3
    ldrh w14, [x16, #1]
    mov w13, #12079
    cmp w14, w13
    b.eq normalize_input_url.copy_verbatim
normalize_input_url.scan_next:
    add x3, x3, #1
    b normalize_input_url.scan

normalize_input_url.copy_verbatim:
    cmp x22, #1023    // cmp r13, URL_MAX_LEN - 1
    b.lo normalize_input_url.cv_ok
    mov w22, #1023    // mov r13, URL_MAX_LEN - 1
normalize_input_url.cv_ok:
    mov x0, x21
    mov x1, x19
    mov x2, x22
    call mem_copy
    strb wzr, [x21, x22]
    mov x8, x22
    b normalize_input_url.done

normalize_input_url.no_scheme:
    sub x28, x28, #152    // sub rsp, STAT_SIZE + 8
    mov x0, x19
    mov x1, x28
    call sys_stat
    add x28, x28, #152    // add rsp, STAT_SIZE + 8
    cmp x8, #0
    b.pl normalize_input_url.prepend_file
    mov x0, x21
    adrp x1, str_https_pre
    add x1, x1, :lo12:str_https_pre
    mov w2, #8
    call mem_copy
    mov x3, x22
    cmp x3, #1015    // cmp rcx, URL_MAX_LEN - 9
    b.lo normalize_input_url.h_ok
    mov w3, #1015    // mov rcx, URL_MAX_LEN - 9
normalize_input_url.h_ok:
    add x0, x21, #8
    mov x1, x19
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x3, x3, #8
    strb wzr, [x21, x3]
    mov x8, x3
    b normalize_input_url.done

normalize_input_url.prepend_file:
    mov x0, x21
    adrp x1, str_file_pre
    add x1, x1, :lo12:str_file_pre
    mov w2, #7
    call mem_copy
    mov x3, x22
    cmp x3, #1016    // cmp rcx, URL_MAX_LEN - 8
    b.lo normalize_input_url.f_ok
    mov w3, #1016    // mov rcx, URL_MAX_LEN - 8
normalize_input_url.f_ok:
    add x0, x21, #7
    mov x1, x19
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x3, x3, #7
    strb wzr, [x21, x3]
    mov x8, x3
normalize_input_url.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// browser_navigate(rdi=state_ptr, rsi=url_ptr, rdx=url_len) -> rax
// ============================================================================
browser_navigate:
    str x20, [x28, #-8]!
    mov x20, x28
    sub x28, x28, #16
    mov x14, #1
    str x14, [x28]
    mov w3, #0    // mov ecx, HTTP_GET
    mov w4, #0
    mov w5, #0
    call browser_navigate_ex
    add x28, x28, #16
    ldr x20, [x28], #8
    return

browser_navigate_ex:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    ldr x8, [x28, #48]    // push_history
    sub x28, x28, #1376    // sub rsp, RESP_SIZE + 32
    str x8, [x28, #1344]    // mov [rsp + RESP_SIZE], rax
    str x3, [x28, #1352]    // mov [rsp + RESP_SIZE + 8], rcx  ; method (HTTP_GET / HTTP_POST)
    str x4, [x28, #1360]    // mov [rsp + RESP_SIZE + 16], r8  ; post_body
    str x5, [x28, #1368]    // mov [rsp + RESP_SIZE + 24], r9  ; post_len
    mov x19, x0
    mov x21, x1
    mov x22, x2

    mov x23, x22
    cmp x23, #1023    // cmp r14, URL_MAX_LEN - 1
    b.lo browser_navigate_ex.u_ok
    mov w23, #1023    // mov r14, URL_MAX_LEN - 1
browser_navigate_ex.u_ok:
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    mov x1, x21
    mov x2, x23
    call mem_copy
    add x16, x19, x23    // mov byte [rbx + BS_URL_BUF + r14], 0
    strb wzr, [x16, #1672]
    str w23, [x19, #1596]    // mov [rbx + BS_URL_LEN], r14d
    str wzr, [x19, #3520]    // mov dword [rbx + BS_NETLOG_COUNT], 0

// Built-in assemblium://about handler!
    mov x0, x21
    mov x1, x22
    adrp x2, str_about_url
    add x2, x2, :lo12:str_about_url
    mov w3, #18
    call str_eq_ci
    cbnz w8, browser_navigate_ex.serve_about

// Fetch via HTTP/1.1, HTTP/2, HTTP/3, or file://
    mov x0, x21
    mov x1, x22
    ldr w2, [x28, #1352]    // mov edx, [rsp + RESP_SIZE + 8]
    ldr x3, [x28, #1360]    // mov rcx, [rsp + RESP_SIZE + 16]
    ldr x4, [x28, #1368]    // mov r8,  [rsp + RESP_SIZE + 24]
    mov x5, x28
    call http_fetch
    cmp x8, #0
    b.pl browser_navigate_ex.fetch_ok

// Offline ServiceWorker CacheStorage fallback on GET failure!
    // cmp dword [rsp + RESP_SIZE + 8], HTTP_GET
    ldr w14, [x28, #1352]
    cbnz w14, browser_navigate_ex.after_sw_fallback
    mov x0, x21
    mov w1, w22
    mov x2, x28
    call sw_intercept_fetch
    cbnz w8, browser_navigate_ex.fetch_ok
browser_navigate_ex.after_sw_fallback:

    // cmp dword [rbx + BS_HEADLESS], 0
    ldr w14, [x19, #3472]
    cbnz w14, browser_navigate_ex.fetch_fail
    call canvas_reset_all
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call dom_reset
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_free
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_init
    sub x28, x28, #1536
    adrp x0, str_err_html_1
    add x0, x0, :lo12:str_err_html_1
    call str_len
    mov x24, x8
    mov x0, x28
    adrp x1, str_err_html_1
    add x1, x1, :lo12:str_err_html_1
    mov x2, x24
    call mem_copy
    mov x3, x23
    cmp x3, #512
    b.lo browser_navigate_ex.ec_ok
    mov w3, #512
browser_navigate_ex.ec_ok:
    add x0, x28, x24
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x24, x24, x3
    adrp x0, str_err_html_2
    add x0, x0, :lo12:str_err_html_2
    call str_len
    mov x2, x8
    add x0, x28, x24
    adrp x1, str_err_html_2
    add x1, x1, :lo12:str_err_html_2
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x24, x24, x2
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x28
    mov x2, x24
    call html_parse
    add x28, x28, #1536
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19
    call layout_build
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4096]    // mov [rbx + BS_PERF_LAYOUT_US], eax
    str wzr, [x19, #1584]    // mov dword [rbx + BS_SCROLL_Y], 0
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
browser_navigate_ex.fetch_fail:
    mov x8, #-1
    b browser_navigate_ex.ret

browser_navigate_ex.serve_about:
    mov w14, #200    // mov dword [rbx + BS_HTTP_STATUS], 200
    str w14, [x19, #1612]
    str wzr, [x19, #1608]    // mov dword [rbx + BS_USED_TLS], 0
    str wzr, [x19, #3480]    // mov dword [rbx + BS_USED_H2], 0
    str wzr, [x19, #3808]    // mov dword [rbx + BS_USED_H3], 0
    str wzr, [x19, #3972]    // mov dword [rbx + BS_USED_PQ], 0
    str wzr, [x19, #3484]    // mov dword [rbx + BS_CERT_VERIFIED], 0
    str wzr, [x19, #4008]    // mov dword [rbx + BS_USED_BR], 0
    str wzr, [x19, #4012]    // mov dword [rbx + BS_FROM_CACHE], 0
    mov x14, #10    // mov qword [rbx + BS_LOAD_US], 10
    str x14, [x19, #1632]
    // cmp qword [rsp + RESP_SIZE], 0
    ldr x14, [x28, #1344]
    cbz x14, browser_navigate_ex.about_no_hist
    mov x0, x19
    call history_push
browser_navigate_ex.about_no_hist:
    call canvas_reset_all
    call gif_reset_animations
    call webm_reset_videos
    call mp4_reset_videos
    call mse_reset_all
    call webgl_reset
    call webgpu_reset
    call pdf_view_close
    str wzr, [x19, #4068]    // mov dword [rbx + BS_PDF_MODE], 0
    mov w14, #-1    // mov dword [rbx + BS_PICKER_NODE], -1
    str w14, [x19, #4052]
    mov w14, #-1    // mov dword [rbx + BS_SELECTED_NODE], -1
    str w14, [x19, #4056]
    call ext_reset_page_stats
    str wzr, [x19, #4044]    // mov dword [rbx + BS_EXT_BLOCKED], 0
    call audio_reset
    call js_jit_reset_wasm
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call dom_reset
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_free
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_init
// Set base URL to file:// so relative demo links resolve cleanly
    adrp x0, str_file_pre
    add x0, x0, :lo12:str_file_pre
    mov w1, #7
    add x2, x19, #496    // lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    add x8, x19, #496    // lea rax, [rbx + BS_CUR_URL]
    str x8, [x19, #112]    // mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    sub x28, x28, #8192
    mov x0, x28
    call build_about_html
    mov x2, x8
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x28
    call html_parse
    add x28, x28, #8192

    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
    str wzr, [x19, #1584]    // mov dword [rbx + BS_SCROLL_Y], 0
    mov w14, #-1    // mov dword [rbx + BS_FOCUSED_NODE], -1
    str w14, [x19, #1588]
    mov w14, #-1    // mov dword [rbx + BS_HOVER_NODE], -1
    str w14, [x19, #1600]
    str wzr, [x19, #3208]    // mov dword [rbx + BS_HOVER_URL_LEN], 0
    str wzr, [x19, #1592]    // mov dword [rbx + BS_URL_FOCUSED], 0
    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19
    call layout_build
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4096]    // mov [rbx + BS_PERF_LAYOUT_US], eax
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    call sys_get_rss_kb
    str x8, [x19, #1648]    // mov [rbx + BS_RSS_KB], rax
    ldr w14, [x19, #336]    // cmp dword [rbx + BS_X11 + X11_FD], 0
    cmp w14, #0
    b.le browser_navigate_ex.done_ok
    call gui_update_title
    b browser_navigate_ex.done_ok

browser_navigate_ex.fetch_ok:
    ldr w8, [x28]    // mov eax, [rsp + RESP_STATUS]
    str w8, [x19, #1612]    // mov [rbx + BS_HTTP_STATUS], eax
    ldr w8, [x28, #4]    // mov eax, [rsp + RESP_USED_TLS]
    str w8, [x19, #1608]    // mov [rbx + BS_USED_TLS], eax
    ldr w8, [x28, #1280]    // mov eax, [rsp + RESP_USED_H2]
    str w8, [x19, #3480]    // mov [rbx + BS_USED_H2], eax
    ldr w8, [x28, #1304]    // mov eax, [rsp + RESP_USED_H3]
    str w8, [x19, #3808]    // mov [rbx + BS_USED_H3], eax
    ldr w8, [x28, #1308]    // mov eax, [rsp + RESP_USED_PQ]
    str w8, [x19, #3972]    // mov [rbx + BS_USED_PQ], eax
    ldr w8, [x28, #1284]    // mov eax, [rsp + RESP_CERT_VERIFIED]
    str w8, [x19, #3484]    // mov [rbx + BS_CERT_VERIFIED], eax
    ldr w8, [x28, #1312]    // mov eax, [rsp + RESP_USED_BR]
    str w8, [x19, #4008]    // mov [rbx + BS_USED_BR], eax
    ldr w8, [x28, #1316]    // mov eax, [rsp + RESP_FROM_CACHE]
    str w8, [x19, #4012]    // mov [rbx + BS_FROM_CACHE], eax
    ldr x8, [x28, #32]    // mov rax, [rsp + RESP_ELAPSED_US]
    str x8, [x19, #1632]    // mov [rbx + BS_LOAD_US], rax

    ldr w23, [x28, #40]    // mov r14d, [rsp + RESP_FINAL_URL_LEN]
    cbz w23, browser_navigate_ex.parse_orig_url
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    add x1, x28, #48    // lea rsi, [rsp + RESP_FINAL_URL]
    mov w2, w23
    call mem_copy
    add x16, x19, x23    // mov byte [rbx + BS_URL_BUF + r14], 0
    strb wzr, [x16, #1672]
    str w23, [x19, #1596]    // mov [rbx + BS_URL_LEN], r14d
browser_navigate_ex.parse_orig_url:
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    ldr w1, [x19, #1596]    // mov esi, [rbx + BS_URL_LEN]
    add x2, x19, #496    // lea rdx, [rbx + BS_CUR_URL]
    call url_parse

    mov x0, x19
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    ldr w2, [x19, #1596]    // mov edx, [rbx + BS_URL_LEN]
    mov x3, x28
    call netlog_record

    // cmp qword [rsp + RESP_SIZE], 0
    ldr x14, [x28, #1344]
    cbz x14, browser_navigate_ex.skip_hist
    mov x0, x19
    call history_push
browser_navigate_ex.skip_hist:
// Record network stage timings for F12 Perf Flamegraph
    ldr w8, [x28, #1288]    // mov eax, [rsp + RESP_DNS_US]
    str w8, [x19, #4072]    // mov [rbx + BS_PERF_DNS_US], eax
    ldr w8, [x28, #1292]    // mov eax, [rsp + RESP_TLS_US]
    str w8, [x19, #4076]    // mov [rbx + BS_PERF_TLS_US], eax
    ldr w8, [x28, #32]    // mov eax, [rsp + RESP_ELAPSED_US]
    ldr w15, [x28, #1288]    // sub eax, [rsp + RESP_DNS_US]
    sub w8, w8, w15
    ldr w15, [x28, #1292]    // sub eax, [rsp + RESP_TLS_US]
    sub w8, w8, w15
    cmp w8, #0
    b.pl browser_navigate_ex.perf_http_ok
    mov w8, #0
browser_navigate_ex.perf_http_ok:
    str w8, [x19, #4080]    // mov [rbx + BS_PERF_HTTP_US], eax
    str wzr, [x19, #4084]    // mov dword [rbx + BS_PERF_DECOMP_US], 0
    str wzr, [x19, #4088]    // mov dword [rbx + BS_PERF_HTML_US], 0
    str wzr, [x19, #4092]    // mov dword [rbx + BS_PERF_CSS_US], 0
    str wzr, [x19, #4096]    // mov dword [rbx + BS_PERF_LAYOUT_US], 0
    str wzr, [x19, #4100]    // mov dword [rbx + BS_PERF_JS_US], 0
    str wzr, [x19, #4104]    // mov dword [rbx + BS_PERF_JIT_US], 0

    call canvas_reset_all
    call gif_reset_animations
    call webm_reset_videos
    call mp4_reset_videos
    call mse_reset_all
    call webgl_reset
    call webgpu_reset
    call pdf_view_close
    str wzr, [x19, #4068]    // mov dword [rbx + BS_PDF_MODE], 0
    mov w14, #-1    // mov dword [rbx + BS_PICKER_NODE], -1
    str w14, [x19, #4052]
    mov w14, #-1    // mov dword [rbx + BS_SELECTED_NODE], -1
    str w14, [x19, #4056]
    call ext_reset_page_stats
    call audio_reset
    call js_jit_reset_wasm
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call dom_reset
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_free
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_init

// Native Built-In PDF 1.4-1.7 Viewer check (%PDF- header)
    ldr x0, [x28, #8]    // mov rdi, [rsp + RESP_BODY_PTR]
    ldr x1, [x28, #16]    // mov rsi, [rsp + RESP_BODY_LEN]
    call pdf_view_is_pdf
    cbz w8, browser_navigate_ex.not_pdf_doc
    ldr x0, [x28, #8]    // mov rdi, [rsp + RESP_BODY_PTR]
    ldr x1, [x28, #16]    // mov rsi, [rsp + RESP_BODY_LEN]
    add x2, x19, #1672    // lea rdx, [rbx + BS_URL_BUF]
    ldr w3, [x19, #1596]    // mov ecx, [rbx + BS_URL_LEN]
    call pdf_view_load
    cbnz w8, browser_navigate_ex.not_pdf_doc
    mov w14, #1    // mov dword [rbx + BS_PDF_MODE], 1
    str w14, [x19, #4068]
    str wzr, [x19, #1584]    // mov dword [rbx + BS_SCROLL_Y], 0
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    mov x0, x28
    call http_response_free
    call sys_get_rss_kb
    str x8, [x19, #1648]    // mov [rbx + BS_RSS_KB], rax
    b browser_navigate_ex.done_ok
browser_navigate_ex.not_pdf_doc:

    add x8, x19, #496    // lea rax, [rbx + BS_CUR_URL]
    str x8, [x19, #112]    // mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28, #16]    // mov rsi, [rsp + 8 + RESP_BODY_PTR]
    ldr x2, [x28, #24]    // mov rdx, [rsp + 8 + RESP_BODY_LEN]
    call html_parse
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4088]    // mov [rbx + BS_PERF_HTML_US], eax

    mov x0, x28
    call http_response_free

    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_run_scripts
// Inject matching Manifest V3 extension content_scripts JS
    call ext_get_loaded_count
    cbz w8, browser_navigate_ex.mv3_js_done
    sub x28, x28, #32
    mov w23, #0
browser_navigate_ex.mv3_js_loop:
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    ldr w1, [x19, #1596]    // mov esi, [rbx + BS_URL_LEN]
    mov w2, w23
    mov x3, x28
    add x4, x28, #8
    call ext_match_content_js
    cbz w8, browser_navigate_ex.mv3_js_pop
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    add x3, x28, #16
    mov w4, #16
    mov w5, #0
    call js_eval
    add w23, w23, #1
    b browser_navigate_ex.mv3_js_loop
browser_navigate_ex.mv3_js_pop:
    add x28, x28, #32
browser_navigate_ex.mv3_js_done:
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4100]    // mov [rbx + BS_PERF_JS_US], eax

    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_vm_get_jit_used
    str w8, [x19, #3488]    // mov [rbx + BS_JIT_USED], eax

// Optional --wait-for <css> (up to 3000ms) followed by optional --wait-network-idle <ms>
    // cmp qword [rbx + BS_WAIT_SEL_PTR], 0
    ldr x14, [x19, #4424]
    cbnz x14, browser_navigate_ex.do_wait_loop
    // cmp dword [rbx + BS_WAIT_IDLE_MS], 0
    ldr w14, [x19, #4408]
    cbz w14, browser_navigate_ex.after_wait_loop
browser_navigate_ex.do_wait_loop:
    sub x28, x28, #32    // [rsp..15]=timespec(15ms), [rsp+16]=start_us, [rsp+24]=max_wait_us
    str xzr, [x28]
    movz x14, #0xe1c0    // 15 ms sleep step
    movk x14, #0xe4, lsl #16
    str x14, [x28, #8]

// Phase A: wait for --wait-for selector (up to 3000 ms or --timeout)
    // cmp qword [rbx + BS_WAIT_SEL_PTR], 0
    ldr x14, [x19, #4424]
    cbz x14, browser_navigate_ex.wl_idle_phase
    call sys_now_us
    str x8, [x28, #16]
    ldr w8, [x19, #4412]    // mov eax, [rbx + BS_TIMEOUT_MS]
    cbnz w8, browser_navigate_ex.wl_have_to
    mov w8, #3000
browser_navigate_ex.wl_have_to:
    mov x13, #1000
    mul x8, x8, x13
    str x8, [x28, #24]
browser_navigate_ex.wl_sel_iter:
    ldr x0, [x19, #4424]    // mov rdi, [rbx + BS_WAIT_SEL_PTR]
    call str_len
    mov x2, x8
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x19, #4424]    // mov rsi, [rbx + BS_WAIT_SEL_PTR]
    call dom_query_selector
    cmp w8, #0
    b.pl browser_navigate_ex.wl_idle_phase
    call sys_now_us
    mov x3, x8
    ldr x15, [x28, #16]
    sub x3, x3, x15
    ldr x15, [x28, #24]
    cmp x3, x15
    b.hs browser_navigate_ex.wl_idle_phase
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov x1, x8
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_tick_timers
    mov x0, x28
    mov w1, #0
    call sys_nanosleep
    b browser_navigate_ex.wl_sel_iter

// Phase B: wait --wait-network-idle <ms> while ticking timers
browser_navigate_ex.wl_idle_phase:
    ldr w8, [x19, #4408]    // mov eax, [rbx + BS_WAIT_IDLE_MS]
    cbz w8, browser_navigate_ex.wl_done
    mov x13, #1000
    mul x8, x8, x13
    str x8, [x28, #24]
    call sys_now_us
    str x8, [x28, #16]
browser_navigate_ex.wl_idle_iter:
    call sys_now_us
    mov x3, x8
    ldr x15, [x28, #16]
    sub x3, x3, x15
    ldr x15, [x28, #24]
    cmp x3, x15
    b.hs browser_navigate_ex.wl_done
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov x1, x8
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call js_tick_timers
    mov x0, x28
    mov w1, #0
    call sys_nanosleep
    b browser_navigate_ex.wl_idle_iter
browser_navigate_ex.wl_done:
    add x28, x28, #32
browser_navigate_ex.after_wait_loop:

    // cmp dword [rbx + BS_HEADLESS], 0
    ldr w14, [x19, #3472]
    cbz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_shot
    add x16, x16, :lo12:g_opt_shot
    ldr x14, [x16]
    cbnz x14, browser_navigate_ex.do_subres
    adrp x16, g_opt_pdf
    add x16, x16, :lo12:g_opt_pdf
    ldr x14, [x16]
    cbnz x14, browser_navigate_ex.do_subres
    adrp x16, g_opt_cdp_port
    ldr w14, [x16, :lo12:g_opt_cdp_port]
    cbnz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_mcp
    ldr w14, [x16, :lo12:g_opt_mcp]
    cbnz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_serve
    ldr w14, [x16, :lo12:g_opt_serve]
    cbnz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_a11y
    ldr w14, [x16, :lo12:g_opt_a11y]
    cbnz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_json
    ldr w14, [x16, :lo12:g_opt_json]
    cbnz w14, browser_navigate_ex.do_subres
    adrp x16, g_opt_links
    ldr w14, [x16, :lo12:g_opt_links]
    cbz w14, browser_navigate_ex.headless_css
    adrp x16, g_opt_markdown
    ldr w14, [x16, :lo12:g_opt_markdown]
    cbnz w14, browser_navigate_ex.headless_css
    adrp x16, g_opt_text
    ldr w14, [x16, :lo12:g_opt_text]
    cbnz w14, browser_navigate_ex.headless_css
    b browser_navigate_ex.headless_fast_done
browser_navigate_ex.headless_css:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
browser_navigate_ex.headless_fast_done:
    call sys_get_rss_kb
    str x8, [x19, #1648]    // mov [rbx + BS_RSS_KB], rax
    b browser_navigate_ex.done_ok

browser_navigate_ex.do_subres:
    mov x0, x19
    call browser_load_subresources

// Inject matching Manifest V3 extension content_scripts CSS before cascade
    call ext_get_loaded_count
    cbz w8, browser_navigate_ex.mv3_css_done
    sub x28, x28, #16
    mov w23, #0
browser_navigate_ex.mv3_css_loop:
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    ldr w1, [x19, #1596]    // mov esi, [rbx + BS_URL_LEN]
    mov w2, w23
    mov x3, x28
    add x4, x28, #8
    call ext_match_content_css
    cbz w8, browser_navigate_ex.mv3_css_pop
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call css_parse_external_sheet
    add w23, w23, #1
    b browser_navigate_ex.mv3_css_loop
browser_navigate_ex.mv3_css_pop:
    add x28, x28, #16
browser_navigate_ex.mv3_css_done:
    call ext_get_blocked_count
    str w8, [x19, #4044]    // mov [rbx + BS_EXT_BLOCKED], eax

    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4092]    // mov [rbx + BS_PERF_CSS_US], eax

// Fetch any @import url(...) stylesheets collected by css.asm (up to 8)
    sub x28, x28, #2912    // sub rsp, URL_MAX_LEN + RESP_SIZE + 544
    str wzr, [x28, #2880]    // mov dword [rsp + URL_MAX_LEN + RESP_SIZE + 512], 0  ; idx
    str wzr, [x28, #2884]    // mov dword [rsp + URL_MAX_LEN + RESP_SIZE + 516], 0  ; any_loaded
browser_navigate_ex.imp_loop:
    ldr w0, [x28, #2880]    // mov edi, [rsp + URL_MAX_LEN + RESP_SIZE + 512]
    cmp w0, #8
    b.hs browser_navigate_ex.imp_done
    add x1, x28, #2368    // lea rsi, [rsp + URL_MAX_LEN + RESP_SIZE]  ; 512-byte out_buf
    mov w2, #512
    call css_get_import_url
    cbz w8, browser_navigate_ex.imp_done
    add x0, x28, #2368    // lea rdi, [rsp + URL_MAX_LEN + RESP_SIZE]
    call str_len
    cbz x8, browser_navigate_ex.imp_next
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    add x1, x28, #2368    // lea rsi, [rsp + URL_MAX_LEN + RESP_SIZE]
    mov x2, x8
    mov x3, x28
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le browser_navigate_ex.imp_next
    mov x0, x28
    mov x1, x8
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    add x5, x28, #1024    // lea r9, [rsp + URL_MAX_LEN]
    call http_fetch
    cmp x8, #0
    b.mi browser_navigate_ex.imp_next
    ldr w14, [x28, #1024]    // cmp dword [rsp + URL_MAX_LEN + RESP_STATUS], 200
    cmp w14, #200
    b.ne browser_navigate_ex.imp_free
    // cmp qword [rsp + URL_MAX_LEN + RESP_BODY_PTR], 0
    ldr x14, [x28, #1032]
    cbz x14, browser_navigate_ex.imp_free
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28, #1032]    // mov rsi, [rsp + URL_MAX_LEN + RESP_BODY_PTR]
    ldr x2, [x28, #1040]    // mov rdx, [rsp + URL_MAX_LEN + RESP_BODY_LEN]
    call css_parse_external_sheet
    mov w14, #1    // mov dword [rsp + URL_MAX_LEN + RESP_SIZE + 516], 1
    str w14, [x28, #2884]
browser_navigate_ex.imp_free:
    add x0, x28, #1024    // lea rdi, [rsp + URL_MAX_LEN]
    call http_response_free
browser_navigate_ex.imp_next:
    ldr w14, [x28, #2880]    // inc dword [rsp + URL_MAX_LEN + RESP_SIZE + 512]
    add w14, w14, #1
    str w14, [x28, #2880]
    b browser_navigate_ex.imp_loop
browser_navigate_ex.imp_done:
    // cmp dword [rsp + URL_MAX_LEN + RESP_SIZE + 516], 0
    ldr w14, [x28, #2884]
    cbz w14, browser_navigate_ex.imp_after_reapply
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
browser_navigate_ex.imp_after_reapply:
    add x28, x28, #2912    // add rsp, URL_MAX_LEN + RESP_SIZE + 544

// Fetch external CSS mask-image: url(...) SVGs/PNGs AFTER CSS cascade!
    mov x0, x19
    call browser_load_css_masks

// Render visible inline <svg> nodes AFTER CSS cascade so currentColor & CSS sizing apply!
    mov x0, x19
    call browser_render_inline_svgs

// Load @font-face WOFF/TTF web font if declared in CSS (unless --block-fonts)
    ldr w14, [x19, #4392]    // test dword [rbx + BS_BLOCK_FLAGS], BS_BLOCK_FONT
    tst w14, #0x2
    b.ne browser_navigate_ex.skip_webfont_outer
    sub x28, x28, #2912    // sub rsp, URL_MAX_LEN + RESP_SIZE + 544
    add x0, x28, #2368    // lea rdi, [rsp + URL_MAX_LEN + RESP_SIZE]
    mov w1, #512
    call css_get_fontface_url
    cbz w8, browser_navigate_ex.no_webfont
    mov w2, w8
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    add x1, x28, #2368    // lea rsi, [rsp + URL_MAX_LEN + RESP_SIZE]
    mov x3, x28
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le browser_navigate_ex.no_webfont
    mov x0, x28
    mov x1, x8
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    add x5, x28, #1024    // lea r9, [rsp + URL_MAX_LEN]
    call http_fetch
    cmp x8, #0
    b.mi browser_navigate_ex.no_webfont
    ldr w14, [x28, #1024]    // cmp dword [rsp + URL_MAX_LEN + RESP_STATUS], 200
    cmp w14, #200
    b.ne browser_navigate_ex.wf_free
    ldr x0, [x28, #1032]    // mov rdi, [rsp + URL_MAX_LEN + RESP_BODY_PTR]
    ldr x1, [x28, #1040]    // mov rsi, [rsp + URL_MAX_LEN + RESP_BODY_LEN]
    cmp x1, #4
    b.lo browser_navigate_ex.wf_try_woff1
    ldr w14, [x0]    // 'wOF2'
    movz w13, #0x4f77
    movk w13, #0x3246, lsl #16
    cmp w14, w13
    b.ne browser_navigate_ex.wf_try_woff1
    call woff2_load
    b browser_navigate_ex.wf_chk_res
browser_navigate_ex.wf_try_woff1:
    call woff_load
browser_navigate_ex.wf_chk_res:
    cbz x8, browser_navigate_ex.wf_free
    mov w14, #1    // mov dword [rbx + BS_TTF_ACTIVE], 1
    str w14, [x19, #3816]
browser_navigate_ex.wf_free:
    add x0, x28, #1024    // lea rdi, [rsp + URL_MAX_LEN]
    call http_response_free
browser_navigate_ex.no_webfont:
    add x28, x28, #2912    // add rsp, URL_MAX_LEN + RESP_SIZE + 544
browser_navigate_ex.skip_webfont_outer:

    str wzr, [x19, #1584]    // mov dword [rbx + BS_SCROLL_Y], 0
    mov w14, #-1    // mov dword [rbx + BS_FOCUSED_NODE], -1
    str w14, [x19, #1588]
    mov w14, #-1    // mov dword [rbx + BS_HOVER_NODE], -1
    str w14, [x19, #1600]
    str wzr, [x19, #3208]    // mov dword [rbx + BS_HOVER_URL_LEN], 0
    str wzr, [x19, #1592]    // mov dword [rbx + BS_URL_FOCUSED], 0

    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19
    call layout_build
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4096]    // mov [rbx + BS_PERF_LAYOUT_US], eax
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]

    call sys_get_rss_kb
    str x8, [x19, #1648]    // mov [rbx + BS_RSS_KB], rax

    ldr w14, [x19, #336]    // cmp dword [rbx + BS_X11 + X11_FD], 0
    cmp w14, #0
    b.le browser_navigate_ex.done_ok
    call gui_update_title

browser_navigate_ex.done_ok:
    mov w8, #0
browser_navigate_ex.ret:
    add x28, x28, #1376    // add rsp, RESP_SIZE + 32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// browser_load_subresources(rdi=state_ptr)
// ============================================================================
browser_load_subresources:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1152    // sub rsp, URL_SIZE + 64
    mov x19, x0
    mov x21, x19    // lea r12, [rbx + BS_DOC]
    str wzr, [x28, #1104]    // mov dword [rsp + URL_SIZE + 16], 0
    str wzr, [x28, #1108]    // mov dword [rsp + URL_SIZE + 20], 0
    str wzr, [x28, #1112]    // mov dword [rsp + URL_SIZE + 24], 0
    str wzr, [x28, #1116]    // mov dword [rsp + URL_SIZE + 28], 0

    mov w22, #0
browser_load_subresources.scan_loop:
    ldr w15, [x21, #32]    // cmp r13d, [r12 + DOC_NODE_COUNT]
    cmp w22, w15
    b.hs browser_load_subresources.fetch_phase
    ldr w8, [x28, #1112]    // mov eax, [rsp + URL_SIZE + 24]
    cmp w8, #96    // cmp eax, SUBRES_MAX
    b.hs browser_load_subresources.fetch_phase

    mov x23, x22
    lsl x23, x23, #7
    ldr x15, [x21, #24]    // add r14, [r12 + DOC_NODES_PTR]
    add x23, x23, x15
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_load_subresources.scan_next
    ldr w3, [x23, #4]    // mov ecx, [r14 + NODE_TAG_ID]

    cmp w3, #43    // cmp ecx, TAG_LINK
    b.eq browser_load_subresources.chk_blk_css
    cmp w3, #36    // cmp ecx, TAG_IMG
    b.eq browser_load_subresources.chk_blk_img
    cmp w3, #46    // cmp ecx, TAG_VIDEO
    b.eq browser_load_subresources.chk_blk_med
    cmp w3, #57    // cmp ecx, TAG_AUDIO
    b.eq browser_load_subresources.chk_blk_med
    b browser_load_subresources.scan_next
browser_load_subresources.chk_blk_css:
    ldr w14, [x19, #4392]    // test dword [rbx + BS_BLOCK_FLAGS], BS_BLOCK_CSS
    tst w14, #0x8
    b.ne browser_load_subresources.scan_next
    b browser_load_subresources.is_link
browser_load_subresources.chk_blk_img:
    ldr w14, [x19, #4392]    // test dword [rbx + BS_BLOCK_FLAGS], BS_BLOCK_IMG
    tst w14, #0x1
    b.ne browser_load_subresources.scan_next
    b browser_load_subresources.is_img
browser_load_subresources.chk_blk_med:
    ldr w14, [x19, #4392]    // test dword [rbx + BS_BLOCK_FLAGS], BS_BLOCK_MEDIA
    tst w14, #0x4
    b.ne browser_load_subresources.scan_next
    b browser_load_subresources.is_video

browser_load_subresources.is_video:
    ldr w14, [x28, #1108]    // cmp dword [rsp + URL_SIZE + 20], 12
    cmp w14, #12
    b.hs browser_load_subresources.scan_next
    mov x0, x21
    mov w1, w22
    adrp x2, attr_src
    add x2, x2, :lo12:attr_src
    mov w3, #3
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbz x8, browser_load_subresources.scan_next
    mov w24, #3    // kind 3 = video (WebM VP8)
    b browser_load_subresources.queue_res

browser_load_subresources.is_inline_svg:
    ldr w14, [x21, #80]    // cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    cmp w14, #128
    b.hs browser_load_subresources.scan_next
    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    ldr x15, [x21, #72]    // add rax, [r12 + DOC_IMAGES_PTR]
    add x8, x8, x15
    mov x0, x21
    mov w1, w22
    mov x2, x8
    sub x28, x28, #16
    str x8, [x28]
    call svg_render_dom_node
    ldr x3, [x28]
    add x28, x28, #16
    cmp x8, #0
    b.mi browser_load_subresources.scan_next
    mov w14, #1    // mov dword [rcx + IMG_VALID], 1
    str w14, [x3, #36]
    ldr w2, [x21, #80]    // mov edx, [r12 + DOC_IMAGE_COUNT]
    str w2, [x23, #100]    // mov [r14 + NODE_IMG_INDEX], edx
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_IMG_LOADED
    orr w14, w14, #0x2
    str w14, [x23, #36]
    ldr w14, [x21, #80]    // inc dword [r12 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x21, #80]
    b browser_load_subresources.scan_next

browser_load_subresources.is_link:
    ldr w14, [x28, #1104]    // cmp dword [rsp + URL_SIZE + 16], 32
    cmp w14, #32
    b.hs browser_load_subresources.scan_next
    mov x0, x21
    mov w1, w22
    adrp x2, attr_rel
    add x2, x2, :lo12:attr_rel
    mov w3, #3
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbz x8, browser_load_subresources.scan_next
    ldr x0, [x28, #1088]    // mov rdi, [rsp + URL_SIZE]
    ldr x1, [x28, #1096]    // mov rsi, [rsp + URL_SIZE + 8]
    adrp x2, str_stylesheet
    add x2, x2, :lo12:str_stylesheet
    mov w3, #10
    call str_eq_ci
    cbz x8, browser_load_subresources.scan_next
// Skip disabled stylesheets (<link rel="stylesheet" disabled>)
    mov x0, x21
    mov w1, w22
    adrp x2, attr_disabled
    add x2, x2, :lo12:attr_disabled
    mov w3, #8
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbnz x8, browser_load_subresources.scan_next
// Skip print-only stylesheets (<link rel="stylesheet" media="print">)
    mov x0, x21
    mov w1, w22
    adrp x2, attr_media
    add x2, x2, :lo12:attr_media
    mov w3, #5
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbz x8, browser_load_subresources.link_get_href
    ldr x0, [x28, #1088]    // mov rdi, [rsp + URL_SIZE]
    ldr x1, [x28, #1096]    // mov rsi, [rsp + URL_SIZE + 8]
    adrp x2, str_print
    add x2, x2, :lo12:str_print
    mov w3, #5
    call str_eq_ci
    cbnz x8, browser_load_subresources.scan_next
// Also skip dark-color-scheme-only stylesheets (viewport defaults to light scheme)
    ldr x0, [x28, #1088]    // mov rdi, [rsp + URL_SIZE]
    ldr x1, [x28, #1096]    // mov rsi, [rsp + URL_SIZE + 8]
    adrp x2, str_dark_media
    add x2, x2, :lo12:str_dark_media
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.pl browser_load_subresources.scan_next
browser_load_subresources.link_get_href:
    mov x0, x21
    mov w1, w22
    adrp x2, attr_href
    add x2, x2, :lo12:attr_href
    mov w3, #4
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbz x8, browser_load_subresources.scan_next
    mov w24, #1
    b browser_load_subresources.queue_res

browser_load_subresources.is_img:
    ldr w14, [x28, #1108]    // cmp dword [rsp + URL_SIZE + 20], 64
    cmp w14, #64
    b.hs browser_load_subresources.scan_next

// HTML5 <picture><source srcset="..." type="image/png|jpeg" media="..."> selection
    ldr w8, [x23, #8]    // mov eax, [r14 + NODE_PARENT]
    cmp w8, #0
    b.mi browser_load_subresources.img_plain_src
    ldr w15, [x21, #32]    // cmp eax, [r12 + DOC_NODE_COUNT]
    cmp w8, w15
    b.hs browser_load_subresources.img_plain_src
    mov x2, x8
    lsl x2, x2, #7
    ldr x15, [x21, #24]    // add rdx, [r12 + DOC_NODES_PTR]
    add x2, x2, x15
    ldr w14, [x2]    // cmp dword [rdx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_load_subresources.img_plain_src
    ldr w14, [x2, #4]    // cmp dword [rdx + NODE_TAG_ID], TAG_PICTURE
    cmp w14, #54
    b.ne browser_load_subresources.img_plain_src

// Walk children of <picture> looking for first matching <source> (PNG/JPEG, light/desktop media)
    ldr w24, [x2, #12]    // mov r15d, [rdx + NODE_FIRST_CHILD]
browser_load_subresources.pic_src_lp:
    cmp w24, #0
    b.mi browser_load_subresources.img_plain_src
    cmp w24, w22
    b.eq browser_load_subresources.img_plain_src
    ldr w15, [x21, #32]    // cmp r15d, [r12 + DOC_NODE_COUNT]
    cmp w24, w15
    b.hs browser_load_subresources.img_plain_src
    mov x8, x24
    lsl x8, x8, #7
    ldr x15, [x21, #24]    // add rax, [r12 + DOC_NODES_PTR]
    add x8, x8, x15
    ldr w2, [x8, #20]    // mov edx, [rax + NODE_NEXT_SIBLING]
    str x2, [x28, #-8]!    // save next_sib
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_load_subresources.pic_src_next
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_SOURCE
    cmp w14, #55
    b.ne browser_load_subresources.pic_src_next

// Check type attr (if present, accept image/png or image/jpeg only)
    mov x0, x21
    mov w1, w24
    adrp x2, attr_type
    add x2, x2, :lo12:attr_type
    mov w3, #4
    add x4, x28, #1096    // lea r8, [rsp + URL_SIZE + 8]
    add x5, x28, #1104    // lea r9, [rsp + URL_SIZE + 16]
    call dom_get_attr
    cbz x8, browser_load_subresources.pic_chk_media
    ldr x0, [x28, #1096]    // mov rdi, [rsp + URL_SIZE + 8]
    ldr x1, [x28, #1104]    // mov rsi, [rsp + URL_SIZE + 16]
    adrp x2, str_img_png
    add x2, x2, :lo12:str_img_png
    mov w3, #9
    call str_eq_ci
    cbnz x8, browser_load_subresources.pic_chk_media
    ldr x0, [x28, #1096]    // mov rdi, [rsp + URL_SIZE + 8]
    ldr x1, [x28, #1104]    // mov rsi, [rsp + URL_SIZE + 16]
    adrp x2, str_img_jpeg
    add x2, x2, :lo12:str_img_jpeg
    mov w3, #10
    call str_eq_ci
    cbz x8, browser_load_subresources.pic_src_next

browser_load_subresources.pic_chk_media:
// Check media attr: skip dark-scheme or narrow max-width sources on desktop viewport
    mov x0, x21
    mov w1, w24
    adrp x2, attr_media
    add x2, x2, :lo12:attr_media
    mov w3, #5
    add x4, x28, #1096    // lea r8, [rsp + URL_SIZE + 8]
    add x5, x28, #1104    // lea r9, [rsp + URL_SIZE + 16]
    call dom_get_attr
    cbz x8, browser_load_subresources.pic_get_srcset
    ldr x0, [x28, #1096]    // mov rdi, [rsp + URL_SIZE + 8]
    ldr x1, [x28, #1104]    // mov rsi, [rsp + URL_SIZE + 16]
    adrp x2, str_dark_media
    add x2, x2, :lo12:str_dark_media
    mov w3, #4
    call str_find_substr_ci
    cmp x8, #0
    b.pl browser_load_subresources.pic_src_next
    ldr x0, [x28, #1096]    // mov rdi, [rsp + URL_SIZE + 8]
    ldr x1, [x28, #1104]    // mov rsi, [rsp + URL_SIZE + 16]
    adrp x2, str_max_width
    add x2, x2, :lo12:str_max_width
    mov w3, #9
    call str_find_substr_ci
    cmp x8, #0
    b.pl browser_load_subresources.pic_src_next

browser_load_subresources.pic_get_srcset:
    mov x0, x21
    mov w1, w24
    adrp x2, attr_srcset
    add x2, x2, :lo12:attr_srcset
    mov w3, #6
    add x4, x28, #1096    // lea r8, [rsp + URL_SIZE + 8]
    add x5, x28, #1104    // lea r9, [rsp + URL_SIZE + 16]
    call dom_get_attr
    cbz x8, browser_load_subresources.pic_src_next
    ldr x1, [x28, #1096]    // mov rsi, [rsp + URL_SIZE + 8]
    ldr x3, [x28, #1104]    // mov rcx, [rsp + URL_SIZE + 16]
browser_load_subresources.ps_trim:
    cbz x3, browser_load_subresources.pic_src_next
    ldrb w8, [x1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq browser_load_subresources.ps_tadv
    and w14, w8, #0xff
    cmp w14, #9
    b.eq browser_load_subresources.ps_tadv
    and w14, w8, #0xff
    cmp w14, #10
    b.eq browser_load_subresources.ps_tadv
    and w14, w8, #0xff
    cmp w14, #13
    b.ne browser_load_subresources.ps_tok
browser_load_subresources.ps_tadv:
    add x1, x1, #1
    sub x3, x3, #1
    b browser_load_subresources.ps_trim
browser_load_subresources.ps_tok:
    mov w2, #0
browser_load_subresources.ps_scan:
    cmp x2, x3
    b.hs browser_load_subresources.ps_done
    ldrb w8, [x1, x2]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq browser_load_subresources.ps_done
    and w14, w8, #0xff
    cmp w14, #9
    b.eq browser_load_subresources.ps_done
    and w14, w8, #0xff
    cmp w14, #10
    b.eq browser_load_subresources.ps_done
    and w14, w8, #0xff
    cmp w14, #13
    b.eq browser_load_subresources.ps_done
    and w14, w8, #0xff
    cmp w14, #44
    b.eq browser_load_subresources.ps_done
    add x2, x2, #1
    b browser_load_subresources.ps_scan
browser_load_subresources.ps_done:
    cbz x2, browser_load_subresources.pic_src_next
    ldr x8, [x28], #8    // discard saved next_sib
    str x1, [x28, #1088]    // mov [rsp + URL_SIZE], rsi
    str x2, [x28, #1096]    // mov [rsp + URL_SIZE + 8], rdx
    mov w24, #2
    b browser_load_subresources.queue_res

browser_load_subresources.pic_src_next:
    ldr x24, [x28], #8    // next_sib
    b browser_load_subresources.pic_src_lp

browser_load_subresources.img_plain_src:
    mov x0, x21
    mov w1, w22
    adrp x2, attr_src
    add x2, x2, :lo12:attr_src
    mov w3, #3
    add x4, x28, #1088    // lea r8, [rsp + URL_SIZE]
    add x5, x28, #1096    // lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    cbz x8, browser_load_subresources.scan_next
    mov w24, #2

browser_load_subresources.queue_res:
    ldr x1, [x28, #1088]    // mov rsi, [rsp + URL_SIZE]
    ldr x2, [x28, #1096]    // mov rdx, [rsp + URL_SIZE + 8]
    cbz x2, browser_load_subresources.scan_next
    cmp x2, #5
    b.lo browser_load_subresources.q_resolve
    ldr w14, [x1]
    movz w13, #0x6164
    movk w13, #0x6174, lsl #16
    cmp w14, w13
    b.ne browser_load_subresources.q_resolve
    ldrb w14, [x1, #4]
    cmp w14, #58
    b.eq browser_load_subresources.scan_next
browser_load_subresources.q_resolve:
browser_load_subresources.do_res_url:
    ldr w8, [x28, #1112]    // mov eax, [rsp + URL_SIZE + 24]
    adrp x3, g_sub_urls
    add x3, x3, :lo12:g_sub_urls
    lsl x4, x8, #10    // imul r8, rax, URL_MAX_LEN
    add x3, x3, x4
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le browser_load_subresources.scan_next

    ldr w3, [x28, #1112]    // mov ecx, [rsp + URL_SIZE + 24]
    adrp x4, g_sub_url_lens
    add x4, x4, :lo12:g_sub_url_lens
    str w8, [x4, x3, lsl #2]
    adrp x4, g_sub_nodes
    add x4, x4, :lo12:g_sub_nodes
    str w22, [x4, x3, lsl #2]
    adrp x4, g_sub_kinds
    add x4, x4, :lo12:g_sub_kinds
    str w24, [x4, x3, lsl #2]
    ldr w14, [x28, #1112]    // inc dword [rsp + URL_SIZE + 24]
    add w14, w14, #1
    str w14, [x28, #1112]
    cmp w24, #1
    b.ne browser_load_subresources.inc_img
    ldr w14, [x28, #1104]    // inc dword [rsp + URL_SIZE + 16]
    add w14, w14, #1
    str w14, [x28, #1104]
    b browser_load_subresources.scan_next
browser_load_subresources.inc_img:
    ldr w14, [x28, #1108]    // inc dword [rsp + URL_SIZE + 20]
    add w14, w14, #1
    str w14, [x28, #1108]

browser_load_subresources.scan_next:
    add w22, w22, #1
    b browser_load_subresources.scan_loop

browser_load_subresources.fetch_phase:
    ldr w23, [x28, #1112]    // mov r14d, [rsp + URL_SIZE + 24]
    cbz w23, browser_load_subresources.done

    adrp x0, g_sub_resps
    add x0, x0, :lo12:g_sub_resps
    mov x13, #1344    // imul rsi, r14, RESP_SIZE
    mul x1, x23, x13
    call mem_zero

// Build NUL-terminated URL pointer table for parallel multi-origin fetcher
    mov w22, #0
browser_load_subresources.build_par_ptrs:
    cmp w22, w23
    b.hs browser_load_subresources.run_par_chunks
    lsl x8, x22, #10    // imul rax, r13, URL_MAX_LEN
    adrp x3, g_sub_urls
    add x3, x3, :lo12:g_sub_urls
    add x3, x3, x8
    adrp x4, g_sub_ptrs
    add x4, x4, :lo12:g_sub_ptrs
    str x3, [x4, x22, lsl #3]
    add w22, w22, #1
    b browser_load_subresources.build_par_ptrs

browser_load_subresources.run_par_chunks:
// Dispatch subresources concurrently in chunks of up to 64 via http_fetch_parallel!
    mov w22, #0
browser_load_subresources.par_chunk_lp:
    cmp w22, w23
    b.hs browser_load_subresources.process_resps
    mov w2, w23
    sub w2, w2, w22
    cmp w2, #64
    b.ls browser_load_subresources.par_cnt_ok
    mov w2, #64
browser_load_subresources.par_cnt_ok:
    str x2, [x28, #-8]!
    adrp x0, g_sub_ptrs
    add x0, x0, :lo12:g_sub_ptrs
    add x0, x0, x22, lsl #3
    mov x13, #1344    // imul rax, r13, RESP_SIZE
    mul x8, x22, x13
    adrp x1, g_sub_resps
    add x1, x1, :lo12:g_sub_resps
    add x1, x1, x8
    adrp x16, g_tls_insecure
    ldr w3, [x16, :lo12:g_tls_insecure]
    call http_fetch_parallel
    ldr x2, [x28], #8
    add w22, w22, w2
    b browser_load_subresources.par_chunk_lp

browser_load_subresources.process_resps:
    mov w22, #0
browser_load_subresources.proc_loop:
    cmp w22, w23
    b.hs browser_load_subresources.done
    mov x13, #1344    // imul r15, r13, RESP_SIZE
    mul x24, x22, x13
    adrp x8, g_sub_resps
    add x8, x8, :lo12:g_sub_resps
    add x24, x24, x8

    // cmp dword [r15 + RESP_STATUS], 0
    ldr w14, [x24]
    cbnz w14, browser_load_subresources.proc_log_sub
    ldr w14, [x24, #1284]    // test dword [r15 + RESP_CERT_VERIFIED], 4
    tst w14, #0x4
    b.eq browser_load_subresources.proc_next
browser_load_subresources.proc_log_sub:

    lsl x8, x22, #10    // imul rax, r13, URL_MAX_LEN
    adrp x1, g_sub_urls
    add x1, x1, :lo12:g_sub_urls
    add x1, x1, x8
    adrp x4, g_sub_url_lens
    add x4, x4, :lo12:g_sub_url_lens
    ldr w2, [x4, x22, lsl #2]
    mov x0, x19
    mov x3, x24
    call netlog_record

    ldr w14, [x24]    // cmp dword [r15 + RESP_STATUS], 200
    cmp w14, #200
    b.ne browser_load_subresources.proc_free
    // cmp qword [r15 + RESP_BODY_PTR], 0
    ldr x14, [x24, #8]
    cbz x14, browser_load_subresources.proc_free
    ldr x14, [x24, #16]    // cmp qword [r15 + RESP_BODY_LEN], 4
    cmp x14, #4
    b.lo browser_load_subresources.proc_free

    adrp x4, g_sub_kinds
    add x4, x4, :lo12:g_sub_kinds
    ldr w14, [x4, x22, lsl #2]
    cmp w14, #1
    b.eq browser_load_subresources.handle_css
    ldr w14, [x4, x22, lsl #2]
    cmp w14, #3
    b.eq browser_load_subresources.handle_video

    ldr w14, [x21, #80]    // cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    cmp w14, #128
    b.hs browser_load_subresources.proc_free
    ldr x0, [x24, #8]    // mov rdi, [r15 + RESP_BODY_PTR]
    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    ldr x15, [x21, #72]    // add rax, [r12 + DOC_IMAGES_PTR]
    add x8, x8, x15
    str x8, [x28, #-8]!
    ldr w14, [x0]
    movz w13, #0x5089
    movk w13, #0x474e, lsl #16
    cmp w14, w13
    b.eq browser_load_subresources.try_png
    ldrh w14, [x0]
    mov w13, #55551
    cmp w14, w13
    b.eq browser_load_subresources.try_jpeg
    ldr w14, [x0]    // "GIF8"
    movz w13, #0x4947
    movk w13, #0x3846, lsl #16
    cmp w14, w13
    b.eq browser_load_subresources.try_gif
    ldr w14, [x0]
    movz w13, #0x4952
    movk w13, #0x4646, lsl #16
    cmp w14, w13
    b.ne browser_load_subresources.chk_svg_sig
    ldr x14, [x24, #16]    // cmp qword [r15 + RESP_BODY_LEN], 16
    cmp x14, #16
    b.lo browser_load_subresources.chk_svg_sig
    ldr w14, [x0, #8]
    movz w13, #0x4557
    movk w13, #0x5042, lsl #16
    cmp w14, w13
    b.eq browser_load_subresources.try_webp
browser_load_subresources.chk_svg_sig:
// Check for SVG XML ("<svg" or "<?xml")
    ldr w14, [x0]
    movz w13, #0x733c
    movk w13, #0x6776, lsl #16
    cmp w14, w13
    b.eq browser_load_subresources.try_svg
    ldr w14, [x0]
    movz w13, #0x3f3c
    movk w13, #0x6d78, lsl #16
    cmp w14, w13
    b.eq browser_load_subresources.try_svg
    ldrb w14, [x0]
    cmp w14, #60
    b.eq browser_load_subresources.try_svg
    ldr x8, [x28], #8
    b browser_load_subresources.proc_free

browser_load_subresources.handle_video:
    ldr w14, [x21, #80]    // cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    cmp w14, #128
    b.hs browser_load_subresources.proc_free
    ldr x0, [x24, #8]    // mov rdi, [r15 + RESP_BODY_PTR]
    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    ldr x15, [x21, #72]    // add rax, [r12 + DOC_IMAGES_PTR]
    add x8, x8, x15
    str x8, [x28, #-8]!
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    stp x1, x0, [x28, #-16]!
    call mp4_is_mp4
    ldp x1, x0, [x28], #16
    cbz w8, browser_load_subresources.hv_webm
    ldr x2, [x28]
    ldr w3, [x21, #80]    // mov ecx, [r12 + DOC_IMAGE_COUNT]
    call mp4_decode
    b browser_load_subresources.img_decoded
browser_load_subresources.hv_webm:
    ldr x2, [x28]
    ldr w3, [x21, #80]    // mov ecx, [r12 + DOC_IMAGE_COUNT]
    call webm_decode
    b browser_load_subresources.img_decoded

browser_load_subresources.try_webp:
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    mov x2, x8
    call webp_decode
    b browser_load_subresources.img_decoded

browser_load_subresources.try_png:
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    mov x2, x8    // lea rdx, [rax + IMG_PIXELS]
    add x3, x8, #16    // lea rcx, [rax + IMG_WIDTH]
    add x4, x8, #20    // lea r8,  [rax + IMG_HEIGHT]
    add x5, x8, #8    // lea r9,  [rax + IMG_ALLOC_SIZE]
    call png_decode
    b browser_load_subresources.img_decoded

browser_load_subresources.try_jpeg:
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    mov x2, x8    // lea rdx, [rax + IMG_PIXELS]
    add x3, x8, #16    // lea rcx, [rax + IMG_WIDTH]
    add x4, x8, #20    // lea r8,  [rax + IMG_HEIGHT]
    add x5, x8, #8    // lea r9,  [rax + IMG_ALLOC_SIZE]
    call jpeg_decode
    b browser_load_subresources.img_decoded

browser_load_subresources.try_gif:
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    mov x2, x8
    ldr w3, [x21, #80]    // mov ecx, [r12 + DOC_IMAGE_COUNT]
    call gif_decode
    b browser_load_subresources.img_decoded

browser_load_subresources.try_svg:
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    mov x2, x8
    mov w3, #0
    mov w4, #0
    call svg_decode_xml

browser_load_subresources.img_decoded:
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi browser_load_subresources.proc_free
    mov w14, #1    // mov dword [rcx + IMG_VALID], 1
    str w14, [x3, #36]
    adrp x4, g_sub_nodes
    add x4, x4, :lo12:g_sub_nodes
    ldr w8, [x4, x22, lsl #2]
    lsl x8, x8, #7
    ldr x15, [x21, #24]    // add rax, [r12 + DOC_NODES_PTR]
    add x8, x8, x15
    ldr w2, [x21, #80]    // mov edx, [r12 + DOC_IMAGE_COUNT]
    str w2, [x8, #100]    // mov [rax + NODE_IMG_INDEX], edx
    ldr w14, [x8, #36]    // or dword [rax + NODE_FLAGS], NFLAG_IMG_LOADED
    orr w14, w14, #0x2
    str w14, [x8, #36]
    ldr w14, [x21, #80]    // inc dword [r12 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x21, #80]
    b browser_load_subresources.proc_free

browser_load_subresources.handle_css:
    mov x0, x21
    ldr x1, [x24, #8]    // mov rsi, [r15 + RESP_BODY_PTR]
    ldr x2, [x24, #16]    // mov rdx, [r15 + RESP_BODY_LEN]
    call css_parse_external_sheet

browser_load_subresources.proc_free:
    mov x0, x24
    call http_response_free

browser_load_subresources.proc_next:
    add w22, w22, #1
    b browser_load_subresources.proc_loop

browser_load_subresources.done:
    add x28, x28, #1152    // add rsp, URL_SIZE + 64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// browser_load_css_masks(rdi=state_ptr)
// Fetches external CSS mask-image / -webkit-mask-image url(...) assets (up to 24
// unique URLs, batched over same-origin HTTP/2) AFTER css_apply_document, decodes
// SVG/PNG/GIF masks into DOC_IMAGES_PTR, and populates CE_MASK_IMG_IDX = idx + 1!
// ============================================================================

browser_load_css_masks:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1536    // sub rsp, URL_SIZE + (MASK_BATCH_MAX * 16) + 64
// Stack layout:
// [rsp + 0 .. URL_SIZE-1]                    = scratch Url struct
// [rsp + URL_SIZE + 0]                       = raw_ptrs/lens[MASK_BATCH_MAX] (qword ptr, qword len)
// [rsp + URL_SIZE + MASK_BATCH_MAX*16 + 0]   = mask_cnt (dword)
// [rsp + URL_SIZE + MASK_BATCH_MAX*16 + 4]   = h2_cnt (dword)
// [rsp + URL_SIZE + MASK_BATCH_MAX*16 + 8]   = tmp_url_ptr (qword)
// [rsp + URL_SIZE + MASK_BATCH_MAX*16 + 16]  = tmp_url_len (qword)
    mov x19, x0
    mov x21, x19    // lea r12, [rbx + BS_DOC]
    str wzr, [x28, #1472]    // mov dword [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0], 0
    str wzr, [x28, #1476]    // mov dword [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 4], 0

// 1. Scan visible elements for external mask-image URLs (deduped by raw URL string)
    mov w22, #0
browser_load_css_masks.m_scan:
    ldr w15, [x21, #32]    // cmp r13d, [r12 + DOC_NODE_COUNT]
    cmp w22, w15
    b.hs browser_load_css_masks.m_fetch
    ldr w14, [x28, #1472]    // cmp dword [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0], MASK_BATCH_MAX
    cmp w14, #24
    b.hs browser_load_css_masks.m_fetch

    mov x23, x22
    lsl x23, x23, #7
    ldr x15, [x21, #24]    // add r14, [r12 + DOC_NODES_PTR]
    add x23, x23, x15
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_load_css_masks.m_snext

    mov w0, w22
    call css_get_ext
    cbz x8, browser_load_css_masks.m_snext
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_HAS_MASK_MAIN
    tst w14, #0x4000000
    b.eq browser_load_css_masks.m_snext
    ldr x1, [x8, #320]    // mov rsi, [rax + CE_MASK_URL_PTR]
    ldr w2, [x8, #328]    // mov edx, [rax + CE_MASK_URL_LEN]
    cbz x1, browser_load_css_masks.m_snext
    cmp w2, #5
    b.lt browser_load_css_masks.m_snext
// Skip data: URIs (decoded instantaneously in-memory by layout.asm!)
    ldr w14, [x1]
    movz w13, #0x6164
    movk w13, #0x6174, lsl #16
    cmp w14, w13
    b.ne browser_load_css_masks.m_chk_vis
    ldrb w14, [x1, #4]
    cmp w14, #58
    b.eq browser_load_css_masks.m_snext

browser_load_css_masks.m_chk_vis:
// Check visibility of self + ancestors so display:none icons don't trigger HTTP fetches
    mov w24, w22
browser_load_css_masks.m_vis:
    cmp w24, #0
    b.mi browser_load_css_masks.m_vis_ok
    ldr w15, [x21, #32]    // cmp r15d, [r12 + DOC_NODE_COUNT]
    cmp w24, w15
    b.hs browser_load_css_masks.m_vis_ok
    mov x3, x24
    lsl x3, x3, #7
    ldr x15, [x21, #24]    // add rcx, [r12 + DOC_NODES_PTR]
    add x3, x3, x15
    // cmp byte [rcx + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x3, #56]
    cbz w14, browser_load_css_masks.m_snext
    ldr w14, [x3, #36]    // test dword [rcx + NODE_FLAGS], NFLAG_HIDDEN | NFLAG_SR_ONLY
    movz w13, #0x1
    movk w13, #0x80, lsl #16
    tst w14, w13
    b.ne browser_load_css_masks.m_snext
    ldr w14, [x3, #4]    // cmp dword [rcx + NODE_TAG_ID], TAG_TEMPLATE
    cmp w14, #51
    b.eq browser_load_css_masks.m_snext
    ldr w24, [x3, #8]    // mov r15d, [rcx + NODE_PARENT]
    b browser_load_css_masks.m_vis

browser_load_css_masks.m_vis_ok:
    str x1, [x28, #1480]    // mov [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 8], rsi
    sxtw x2, w2
    str x2, [x28, #1488]    // mov [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 16], rdx

// Deduplicate against already-queued mask URLs
    ldr w3, [x28, #1472]    // mov ecx, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0]
    mov w24, #0
browser_load_css_masks.m_dedup:
    cmp w24, w3
    b.hs browser_load_css_masks.m_queue
    mov x8, x24
    lsl x8, x8, #4
    add x16, x28, x8    // cmp rdx, [rsp + URL_SIZE + rax + 8]
    ldr x15, [x16, #1096]
    cmp x2, x15
    b.ne browser_load_css_masks.m_dd_next
    stp x2, x3, [x28, #-16]!
    str x1, [x28, #-8]!
    add x16, x28, x8    // mov rdi, [rsp + 24 + URL_SIZE + rax + 0]
    ldr x0, [x16, #1112]
    mov x3, x2
    mov x2, x1
    mov x1, x3
    call str_ncmp
    ldp x1, x2, [x28], #16
    ldr x3, [x28], #8
    cbz w8, browser_load_css_masks.m_snext    // already queued!
browser_load_css_masks.m_dd_next:
    add w24, w24, #1
    b browser_load_css_masks.m_dedup

browser_load_css_masks.m_queue:
// Resolve URL into g_sub_urls[mask_cnt]
    ldr w8, [x28, #1472]    // mov eax, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0]
    adrp x3, g_sub_urls
    add x3, x3, :lo12:g_sub_urls
    lsl x4, x8, #10    // imul r8, rax, URL_MAX_LEN
    add x3, x3, x4
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    ldr x1, [x28, #1480]    // mov rsi, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 8]
    ldr x2, [x28, #1488]    // mov rdx, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 16]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le browser_load_css_masks.m_snext

    ldr w3, [x28, #1472]    // mov ecx, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0]
    adrp x4, g_sub_url_lens
    add x4, x4, :lo12:g_sub_url_lens
    str w8, [x4, x3, lsl #2]
    mov x4, x3
    lsl x4, x4, #4
    ldr x8, [x28, #1480]    // mov rax, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 8]
    add x16, x28, x4    // mov [rsp + URL_SIZE + r8 + 0], rax
    str x8, [x16, #1088]
    ldr x8, [x28, #1488]    // mov rax, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 16]
    add x16, x28, x4    // mov [rsp + URL_SIZE + r8 + 8], rax
    str x8, [x16, #1096]
    ldr w14, [x28, #1472]    // inc dword [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0]
    add w14, w14, #1
    str w14, [x28, #1472]

browser_load_css_masks.m_snext:
    add w22, w22, #1
    b browser_load_css_masks.m_scan

browser_load_css_masks.m_fetch:
    ldr w23, [x28, #1472]    // mov r14d, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 0]
    cbz w23, browser_load_css_masks.m_done

    adrp x0, g_sub_resps
    add x0, x0, :lo12:g_sub_resps
    mov x13, #1344    // imul rsi, r14, RESP_SIZE
    mul x1, x23, x13
    call mem_zero

    mov w22, #0
browser_load_css_masks.m_part:
    cmp w22, w23
    b.hs browser_load_css_masks.m_run_batch
    lsl x8, x22, #10    // imul rax, r13, URL_MAX_LEN
    adrp x0, g_sub_urls
    add x0, x0, :lo12:g_sub_urls
    add x0, x0, x8
    adrp x4, g_sub_url_lens
    add x4, x4, :lo12:g_sub_url_lens
    ldr w1, [x4, x22, lsl #2]
    mov x2, x28
    call url_parse
    cmp x8, #0
    b.mi browser_load_css_masks.m_pnext

    ldr w14, [x19, #496]    // cmp dword [rbx + BS_CUR_URL + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne browser_load_css_masks.m_single
    ldr w8, [x28]    // mov eax, [rsp + URL_SCHEME]
    ldr w15, [x19, #496]    // cmp eax, [rbx + BS_CUR_URL + URL_SCHEME]
    cmp w8, w15
    b.ne browser_load_css_masks.m_single
    ldr w8, [x28, #4]    // mov eax, [rsp + URL_PORT]
    ldr w15, [x19, #500]    // cmp eax, [rbx + BS_CUR_URL + URL_PORT]
    cmp w8, w15
    b.ne browser_load_css_masks.m_single
    add x0, x28, #16    // lea rdi, [rsp + URL_HOST]
    ldr w1, [x28, #8]    // mov esi, [rsp + URL_HOST_LEN]
    add x2, x19, #512    // lea rdx, [rbx + BS_CUR_URL + URL_HOST]
    ldr w3, [x19, #504]    // mov ecx, [rbx + BS_CUR_URL + URL_HOST_LEN]
    call str_eq_ci
    cbz w8, browser_load_css_masks.m_single

    lsl x8, x22, #10    // imul rax, r13, URL_MAX_LEN
    adrp x4, g_sub_urls
    add x4, x4, :lo12:g_sub_urls
    add x4, x4, x8
    adrp x5, g_sub_url_lens
    add x5, x5, :lo12:g_sub_url_lens
    ldr w5, [x5, x22, lsl #2]
    mov w3, #8
browser_load_css_masks.m_slash:
    cmp w3, w5
    b.hs browser_load_css_masks.m_single
    ldrb w14, [x4, x3]
    cmp w14, #47
    b.eq browser_load_css_masks.m_got_path
    add w3, w3, #1
    b browser_load_css_masks.m_slash
browser_load_css_masks.m_got_path:
    ldr w8, [x28, #1476]    // mov eax, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 4]
    adrp x9, g_sub_ptrs
    add x9, x9, :lo12:g_sub_ptrs
    add x10, x4, x3
    str x10, [x9, x8, lsl #3]
    adrp x9, g_sub_plens
    add x9, x9, :lo12:g_sub_plens
    mov w10, w5
    sub w10, w10, w3
    str w10, [x9, x8, lsl #2]
    adrp x9, g_sub_rptrs
    add x9, x9, :lo12:g_sub_rptrs
    mov x13, #1344    // imul r11, r13, RESP_SIZE
    mul x10, x22, x13
    adrp x2, g_sub_resps
    add x2, x2, :lo12:g_sub_resps
    add x2, x2, x10
    str x2, [x9, x8, lsl #3]
    ldr w14, [x28, #1476]    // inc dword [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 4]
    add w14, w14, #1
    str w14, [x28, #1476]
    b browser_load_css_masks.m_pnext

browser_load_css_masks.m_single:
    lsl x8, x22, #10    // imul rax, r13, URL_MAX_LEN
    adrp x0, g_sub_urls
    add x0, x0, :lo12:g_sub_urls
    add x0, x0, x8
    adrp x4, g_sub_url_lens
    add x4, x4, :lo12:g_sub_url_lens
    ldr w1, [x4, x22, lsl #2]
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    mov x13, #1344    // imul r9, r13, RESP_SIZE
    mul x5, x22, x13
    adrp x8, g_sub_resps
    add x8, x8, :lo12:g_sub_resps
    add x5, x5, x8
    call http_fetch

browser_load_css_masks.m_pnext:
    add w22, w22, #1
    b browser_load_css_masks.m_part

browser_load_css_masks.m_run_batch:
    ldr w4, [x28, #1476]    // mov r8d, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 4]
    cbz w4, browser_load_css_masks.m_decode
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    adrp x1, g_sub_ptrs
    add x1, x1, :lo12:g_sub_ptrs
    adrp x2, g_sub_plens
    add x2, x2, :lo12:g_sub_plens
    adrp x3, g_sub_rptrs
    add x3, x3, :lo12:g_sub_rptrs
    call http_fetch_batch_same_origin

browser_load_css_masks.m_decode:
    mov w22, #0
browser_load_css_masks.m_dloop:
    cmp w22, w23
    b.hs browser_load_css_masks.m_done
    mov x13, #1344    // imul r15, r13, RESP_SIZE
    mul x24, x22, x13
    adrp x8, g_sub_resps
    add x8, x8, :lo12:g_sub_resps
    add x24, x24, x8

    ldr w14, [x24]    // cmp dword [r15 + RESP_STATUS], 200
    cmp w14, #200
    b.ne browser_load_css_masks.m_dfree
    // cmp qword [r15 + RESP_BODY_PTR], 0
    ldr x14, [x24, #8]
    cbz x14, browser_load_css_masks.m_dfree
    ldr x14, [x24, #16]    // cmp qword [r15 + RESP_BODY_LEN], 4
    cmp x14, #4
    b.lo browser_load_css_masks.m_dfree
    ldr w14, [x21, #80]    // cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    cmp w14, #128
    b.hs browser_load_css_masks.m_dfree

    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    ldr x15, [x21, #72]    // add rax, [r12 + DOC_IMAGES_PTR]
    add x8, x8, x15
    ldr x0, [x24, #8]    // mov rdi, [r15 + RESP_BODY_PTR]
    ldr x1, [x24, #16]    // mov rsi, [r15 + RESP_BODY_LEN]
    str x8, [x28, #-8]!
    ldr w14, [x0]
    movz w13, #0x5089
    movk w13, #0x474e, lsl #16
    cmp w14, w13
    b.eq browser_load_css_masks.m_png
    ldr w14, [x0]
    movz w13, #0x4947
    movk w13, #0x3846, lsl #16
    cmp w14, w13
    b.eq browser_load_css_masks.m_gif
// SVG XML (skip leading ws)
    mov w3, #0
browser_load_css_masks.m_svg_ws:
    cmp x3, x1
    b.hs browser_load_css_masks.m_bad_img
    ldrb w14, [x0, x3]
    cmp w14, #32
    b.hi browser_load_css_masks.m_svg_lt
    add x3, x3, #1
    b browser_load_css_masks.m_svg_ws
browser_load_css_masks.m_svg_lt:
    ldrb w14, [x0, x3]
    cmp w14, #60
    b.ne browser_load_css_masks.m_bad_img
    add x0, x0, x3
    sub x1, x1, x3
    mov x2, x8
    mov w3, #0
    mov w4, #0
    call svg_decode_xml
    b browser_load_css_masks.m_dec_done
browser_load_css_masks.m_png:
    mov x2, x8    // lea rdx, [rax + IMG_PIXELS]
    add x3, x8, #16    // lea rcx, [rax + IMG_WIDTH]
    add x4, x8, #20    // lea r8,  [rax + IMG_HEIGHT]
    add x5, x8, #8    // lea r9,  [rax + IMG_ALLOC_SIZE]
    call png_decode
    b browser_load_css_masks.m_dec_done
browser_load_css_masks.m_gif:
    mov x2, x8
    ldr w3, [x21, #80]    // mov ecx, [r12 + DOC_IMAGE_COUNT]
    call gif_decode
    b browser_load_css_masks.m_dec_done
browser_load_css_masks.m_bad_img:
    ldr x8, [x28], #8
    b browser_load_css_masks.m_dfree

browser_load_css_masks.m_dec_done:
    ldr x3, [x28], #8    // ImageAsset*
    cmp x8, #0
    b.mi browser_load_css_masks.m_dfree
    mov w14, #1    // mov dword [rcx + IMG_VALID], 1
    str w14, [x3, #36]
    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    ldr w14, [x21, #80]    // inc dword [r12 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x21, #80]
    add w8, w8, #1    // img_idx_plus_1
    str w8, [x28, #1496]    // mov [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 24], eax

// Assign CE_MASK_IMG_IDX = img_idx + 1 to every element matching raw URL [r13]
    mov x4, x22
    lsl x4, x4, #4
    add x16, x28, x4    // mov r9, [rsp + URL_SIZE + r8 + 0]  ; raw_ptr
    ldr x5, [x16, #1088]
    add x16, x28, x4    // mov r10, [rsp + URL_SIZE + r8 + 8]  ; raw_len
    ldr x9, [x16, #1096]
    mov w3, #0
browser_load_css_masks.m_bind:
    ldr w15, [x21, #32]    // cmp ecx, [r12 + DOC_NODE_COUNT]
    cmp w3, w15
    b.hs browser_load_css_masks.m_dfree
    stp x5, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    mov w0, w3
    call css_get_ext
    ldp x9, x5, [x28], #16
    ldr x3, [x28], #8
    cbz x8, browser_load_css_masks.m_bnext
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_HAS_MASK_MAIN
    tst w14, #0x4000000
    b.eq browser_load_css_masks.m_bnext
    ldr w14, [x8, #328]    // cmp [rax + CE_MASK_URL_LEN], r10d
    cmp w14, w9
    b.ne browser_load_css_masks.m_bnext
    stp x3, x8, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    ldr x0, [x8, #320]    // mov rdi, [rax + CE_MASK_URL_PTR]
    mov x1, x5
    mov x2, x9
    call str_ncmp
    mov w2, w8
    ldp x9, x5, [x28], #16
    ldp x3, x8, [x28], #16
    cbnz w2, browser_load_css_masks.m_bnext
    ldr w2, [x28, #1496]    // mov edx, [rsp + URL_SIZE + (MASK_BATCH_MAX * 16) + 24]
    str w2, [x8, #332]    // mov [rax + CE_MASK_IMG_IDX], edx
browser_load_css_masks.m_bnext:
    add w3, w3, #1
    b browser_load_css_masks.m_bind

browser_load_css_masks.m_dfree:
    mov x0, x24
    call http_response_free
    add w22, w22, #1
    b browser_load_css_masks.m_dloop

browser_load_css_masks.m_done:
    add x28, x28, #1536    // add rsp, URL_SIZE + (MASK_BATCH_MAX * 16) + 64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// browser_render_inline_svgs(rdi=state_ptr)
// Renders visible inline <svg> elements AFTER css_apply_document so computed
// currentColor (NODE_STYLE_FG) and CSS width/height apply, skipping SVGs inside
// display:none / sr-only / hidden / <template> / closed <details> ancestors.
// ============================================================================
browser_render_inline_svgs:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0
    mov x21, x19    // lea r12, [rbx + BS_DOC]
    mov w22, #0
browser_render_inline_svgs.svg_loop:
    ldr w15, [x21, #32]    // cmp r13d, [r12 + DOC_NODE_COUNT]
    cmp w22, w15
    b.hs browser_render_inline_svgs.svg_done
    ldr w14, [x21, #80]    // cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    cmp w14, #128
    b.hs browser_render_inline_svgs.svg_done
    mov x23, x22
    lsl x23, x23, #7
    ldr x15, [x21, #24]    // add r14, [r12 + DOC_NODES_PTR]
    add x23, x23, x15
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_render_inline_svgs.svg_next
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_SVG
    cmp w14, #45
    b.ne browser_render_inline_svgs.svg_next
// Walk self + ancestors to skip SVGs inside hidden subtrees
    mov w24, w22
browser_render_inline_svgs.vis_chk:
    cmp w24, #0
    b.mi browser_render_inline_svgs.vis_ok
    ldr w15, [x21, #32]    // cmp r15d, [r12 + DOC_NODE_COUNT]
    cmp w24, w15
    b.hs browser_render_inline_svgs.vis_ok
    mov x8, x24
    lsl x8, x8, #7
    ldr x15, [x21, #24]    // add rax, [r12 + DOC_NODES_PTR]
    add x8, x8, x15
    // cmp byte [rax + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x8, #56]
    cbz w14, browser_render_inline_svgs.svg_next
    ldr w14, [x8, #36]    // test dword [rax + NODE_FLAGS], NFLAG_HIDDEN | NFLAG_SR_ONLY
    movz w13, #0x1
    movk w13, #0x80, lsl #16
    tst w14, w13
    b.ne browser_render_inline_svgs.svg_next
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_TEMPLATE
    cmp w14, #51
    b.eq browser_render_inline_svgs.svg_next
    ldr w24, [x8, #8]    // mov r15d, [rax + NODE_PARENT]
    b browser_render_inline_svgs.vis_chk
browser_render_inline_svgs.vis_ok:
    ldr w8, [x21, #80]    // mov eax, [r12 + DOC_IMAGE_COUNT]
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    ldr x15, [x21, #72]    // add rax, [r12 + DOC_IMAGES_PTR]
    add x8, x8, x15
    mov x0, x21
    mov w1, w22
    mov x2, x8
    sub x28, x28, #16
    str x8, [x28]
    call svg_render_dom_node
    ldr x3, [x28]
    add x28, x28, #16
    cmp x8, #0
    b.mi browser_render_inline_svgs.svg_next
    mov w14, #1    // mov dword [rcx + IMG_VALID], 1
    str w14, [x3, #36]
    ldr w2, [x21, #80]    // mov edx, [r12 + DOC_IMAGE_COUNT]
    str w2, [x23, #100]    // mov [r14 + NODE_IMG_INDEX], edx
    ldr w14, [x23, #36]    // or dword [r14 + NODE_FLAGS], NFLAG_IMG_LOADED
    orr w14, w14, #0x2
    str w14, [x23, #36]
    ldr w14, [x21, #80]    // inc dword [r12 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x21, #80]
browser_render_inline_svgs.svg_next:
    add w22, w22, #1
    b browser_render_inline_svgs.svg_loop
browser_render_inline_svgs.svg_done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Multi-Tab State Management
// ============================================================================
tab_sync_active_meta:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w8, [x19, #3540]    // mov eax, [rbx + BS_ACTIVE_TAB]
    mov x13, #1536    // imul rax, TAB_SIZE
    mul x8, x8, x13
    adrp x21, g_tabs
    add x21, x21, :lo12:g_tabs
    add x21, x21, x8
    mov w14, #1    // mov dword [r12 + TAB_ACTIVE], 1
    str w14, [x21]
    ldr x1, [x19, #56]    // mov rsi, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w3, [x19, #64]    // mov ecx, [rbx + BS_DOC + DOC_TITLE_LEN]
    cbz x1, tab_sync_active_meta.use_url_t
    cbnz w3, tab_sync_active_meta.copy_t
tab_sync_active_meta.use_url_t:
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    ldr w3, [x19, #1596]    // mov ecx, [rbx + BS_URL_LEN]
tab_sync_active_meta.copy_t:
    cmp w3, #120
    b.ls tab_sync_active_meta.tl_ok
    mov w3, #120
tab_sync_active_meta.tl_ok:
    str w3, [x21, #64]    // mov [r12 + TAB_TITLE_LEN], ecx
    add x0, x21, #68    // lea rdi, [r12 + TAB_TITLE]
    mov w2, w3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x21, x3    // mov byte [r12 + TAB_TITLE + rcx], 0
    strb wzr, [x16, #68]
    ldp x21, x19, [x28], #16
    return

tab_save_active:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    call tab_sync_active_meta
    ldr w8, [x19, #3540]    // mov eax, [rbx + BS_ACTIVE_TAB]
    mov x13, #1536    // imul rax, TAB_SIZE
    mul x8, x8, x13
    adrp x21, g_tabs
    add x21, x21, :lo12:g_tabs
    add x21, x21, x8

    ldr w8, [x19, #1584]    // mov eax, [rbx + BS_SCROLL_Y]
    str w8, [x21, #4]    // mov [r12 + TAB_SCROLL_Y], eax
    ldr w8, [x19, #1608]    // mov eax, [rbx + BS_USED_TLS]
    str w8, [x21, #8]    // mov [r12 + TAB_USED_TLS], eax
    ldr w8, [x19, #3480]    // mov eax, [rbx + BS_USED_H2]
    str w8, [x21, #12]    // mov [r12 + TAB_USED_H2], eax
    ldr w8, [x19, #3808]    // mov eax, [rbx + BS_USED_H3]
    str w8, [x21, #1472]    // mov [r12 + TAB_USED_H3], eax
    ldr w8, [x19, #3972]    // mov eax, [rbx + BS_USED_PQ]
    str w8, [x21, #1476]    // mov [r12 + TAB_USED_PQ], eax
    ldr w8, [x19, #3484]    // mov eax, [rbx + BS_CERT_VERIFIED]
    str w8, [x21, #16]    // mov [r12 + TAB_CERT_VERIFIED], eax
    ldr w8, [x19, #1612]    // mov eax, [rbx + BS_HTTP_STATUS]
    str w8, [x21, #20]    // mov [r12 + TAB_HTTP_STATUS], eax
    ldr x8, [x19, #1632]    // mov rax, [rbx + BS_LOAD_US]
    str x8, [x21, #24]    // mov [r12 + TAB_LOAD_US], rax
    ldr w8, [x19, #1656]    // mov eax, [rbx + BS_HIST_POS]
    str w8, [x21, #32]    // mov [r12 + TAB_HIST_POS], eax
    ldr w8, [x19, #1660]    // mov eax, [rbx + BS_HIST_COUNT]
    str w8, [x21, #36]    // mov [r12 + TAB_HIST_COUNT], eax
    ldr x8, [x19, #1664]    // mov rax, [rbx + BS_HIST_BUF]
    str x8, [x21, #40]    // mov [r12 + TAB_HIST_BUF], rax
    ldr x8, [x19, #3512]    // mov rax, [rbx + BS_NETLOG_PTR]
    str x8, [x21, #48]    // mov [r12 + TAB_NETLOG_PTR], rax
    ldr w8, [x19, #3520]    // mov eax, [rbx + BS_NETLOG_COUNT]
    str w8, [x21, #56]    // mov [r12 + TAB_NETLOG_COUNT], eax
    ldr w8, [x19, #1596]    // mov eax, [rbx + BS_URL_LEN]
    str w8, [x21, #60]    // mov [r12 + TAB_URL_LEN], eax
    add x0, x21, #192    // lea rdi, [r12 + TAB_URL]
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    mov w2, #1024    // mov edx, URL_MAX_LEN
    call mem_copy
    add x0, x21, #1216    // lea rdi, [r12 + TAB_DOC]
    mov x1, x19    // lea rsi, [rbx + BS_DOC]
    mov w2, #256    // mov edx, DOC_SIZE
    call mem_copy

    ldp x21, x19, [x28], #16
    return

tab_switch:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w22, w1
    cmp w22, #0
    b.lt tab_switch.done
    ldr w15, [x19, #3536]    // cmp r13d, [rbx + BS_TAB_COUNT]
    cmp w22, w15
    b.ge tab_switch.done
    ldr w15, [x19, #3540]    // cmp r13d, [rbx + BS_ACTIVE_TAB]
    cmp w22, w15
    b.eq tab_switch.done

    mov x0, x19
    call tab_save_active

    str w22, [x19, #3540]    // mov [rbx + BS_ACTIVE_TAB], r13d
    mov x13, #1536    // imul rax, r13, TAB_SIZE
    mul x8, x22, x13
    adrp x21, g_tabs
    add x21, x21, :lo12:g_tabs
    add x21, x21, x8

    ldr w8, [x21, #4]    // mov eax, [r12 + TAB_SCROLL_Y]
    str w8, [x19, #1584]    // mov [rbx + BS_SCROLL_Y], eax
    ldr w8, [x21, #8]    // mov eax, [r12 + TAB_USED_TLS]
    str w8, [x19, #1608]    // mov [rbx + BS_USED_TLS], eax
    ldr w8, [x21, #12]    // mov eax, [r12 + TAB_USED_H2]
    str w8, [x19, #3480]    // mov [rbx + BS_USED_H2], eax
    ldr w8, [x21, #1472]    // mov eax, [r12 + TAB_USED_H3]
    str w8, [x19, #3808]    // mov [rbx + BS_USED_H3], eax
    ldr w8, [x21, #1476]    // mov eax, [r12 + TAB_USED_PQ]
    str w8, [x19, #3972]    // mov [rbx + BS_USED_PQ], eax
    ldr w8, [x21, #16]    // mov eax, [r12 + TAB_CERT_VERIFIED]
    str w8, [x19, #3484]    // mov [rbx + BS_CERT_VERIFIED], eax
    ldr w8, [x21, #20]    // mov eax, [r12 + TAB_HTTP_STATUS]
    str w8, [x19, #1612]    // mov [rbx + BS_HTTP_STATUS], eax
    ldr x8, [x21, #24]    // mov rax, [r12 + TAB_LOAD_US]
    str x8, [x19, #1632]    // mov [rbx + BS_LOAD_US], rax
    ldr w8, [x21, #32]    // mov eax, [r12 + TAB_HIST_POS]
    str w8, [x19, #1656]    // mov [rbx + BS_HIST_POS], eax
    ldr w8, [x21, #36]    // mov eax, [r12 + TAB_HIST_COUNT]
    str w8, [x19, #1660]    // mov [rbx + BS_HIST_COUNT], eax
    ldr x8, [x21, #40]    // mov rax, [r12 + TAB_HIST_BUF]
    str x8, [x19, #1664]    // mov [rbx + BS_HIST_BUF], rax
    ldr x8, [x21, #48]    // mov rax, [r12 + TAB_NETLOG_PTR]
    str x8, [x19, #3512]    // mov [rbx + BS_NETLOG_PTR], rax
    ldr w8, [x21, #56]    // mov eax, [r12 + TAB_NETLOG_COUNT]
    str w8, [x19, #3520]    // mov [rbx + BS_NETLOG_COUNT], eax
    ldr w8, [x21, #60]    // mov eax, [r12 + TAB_URL_LEN]
    str w8, [x19, #1596]    // mov [rbx + BS_URL_LEN], eax
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    add x1, x21, #192    // lea rsi, [r12 + TAB_URL]
    mov w2, #1024    // mov edx, URL_MAX_LEN
    call mem_copy
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x21, #1216    // lea rsi, [r12 + TAB_DOC]
    mov w2, #256    // mov edx, DOC_SIZE
    call mem_copy

    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    ldr w1, [x19, #1596]    // mov esi, [rbx + BS_URL_LEN]
    add x2, x19, #496    // lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    add x8, x19, #496    // lea rax, [rbx + BS_CUR_URL]
    str x8, [x19, #112]    // mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    mov w14, #-1    // mov dword [rbx + BS_FOCUSED_NODE], -1
    str w14, [x19, #1588]
    mov w14, #-1    // mov dword [rbx + BS_HOVER_NODE], -1
    str w14, [x19, #1600]
    str wzr, [x19, #3208]    // mov dword [rbx + BS_HOVER_URL_LEN], 0
    str wzr, [x19, #1592]    // mov dword [rbx + BS_URL_FOCUSED], 0

    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19
    call layout_build
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4096]    // mov [rbx + BS_PERF_LAYOUT_US], eax
    call gui_update_title
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]

tab_switch.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

tab_new:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    ldr w8, [x19, #3536]    // mov eax, [rbx + BS_TAB_COUNT]
    cmp w8, #8    // cmp eax, MAX_TABS
    b.hs tab_new.done

    call tab_save_active

    ldr w21, [x19, #3536]    // mov r12d, [rbx + BS_TAB_COUNT]
    ldr w14, [x19, #3536]    // inc dword [rbx + BS_TAB_COUNT]
    add w14, w14, #1
    str w14, [x19, #3536]
    str w21, [x19, #3540]    // mov [rbx + BS_ACTIVE_TAB], r12d

    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call dom_init
    mov w0, #32768    // mov rdi, HISTORY_MAX * URL_MAX_LEN
    call mem_alloc_pages
    str x8, [x19, #1664]    // mov [rbx + BS_HIST_BUF], rax
    mov w14, #-1    // mov dword [rbx + BS_HIST_POS], -1
    str w14, [x19, #1656]
    str wzr, [x19, #1660]    // mov dword [rbx + BS_HIST_COUNT], 0
    mov w0, #8192    // mov rdi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_alloc_pages
    str x8, [x19, #3512]    // mov [rbx + BS_NETLOG_PTR], rax
    str wzr, [x19, #3520]    // mov dword [rbx + BS_NETLOG_COUNT], 0

    adrp x0, str_about_url
    add x0, x0, :lo12:str_about_url
    call str_len
    mov x2, x8
    mov x0, x19
    adrp x1, str_about_url
    add x1, x1, :lo12:str_about_url
    call browser_navigate
    mov x0, x19
    call tab_save_active
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]

tab_new.done:
    ldp x21, x19, [x28], #16
    return

tab_close:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    ldr w3, [x19, #3536]    // mov ecx, [rbx + BS_TAB_COUNT]
    cmp w3, #1
    b.le tab_close.done
    cmp w21, #0
    b.lt tab_close.done
    cmp w21, w3
    b.ge tab_close.done

    mov x0, x19
    call tab_save_active

    mov x13, #1536    // imul rax, r12, TAB_SIZE
    mul x8, x21, x13
    adrp x22, g_tabs
    add x22, x22, :lo12:g_tabs
    add x22, x22, x8
    add x0, x22, #1216    // lea rdi, [r13 + TAB_DOC]
    call js_vm_free
    add x0, x22, #1216    // lea rdi, [r13 + TAB_DOC]
    call dom_free
    ldr x0, [x22, #40]    // mov rdi, [r13 + TAB_HIST_BUF]
    mov w1, #32768    // mov rsi, HISTORY_MAX * URL_MAX_LEN
    call mem_free_pages
    ldr x0, [x22, #48]    // mov rdi, [r13 + TAB_NETLOG_PTR]
    mov w1, #8192    // mov rsi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_free_pages

    mov w3, w21
    add w3, w3, #1
tab_close.shift_loop:
    ldr w15, [x19, #3536]    // cmp ecx, [rbx + BS_TAB_COUNT]
    cmp w3, w15
    b.ge tab_close.shift_done
    mov x13, #1536    // imul rax, rcx, TAB_SIZE
    mul x8, x3, x13
    adrp x1, g_tabs
    add x1, x1, :lo12:g_tabs
    add x1, x1, x8
    sub x0, x1, #1536    // lea rdi, [rsi - TAB_SIZE]
    mov w2, #1536    // mov edx, TAB_SIZE
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add w3, w3, #1
    b tab_close.shift_loop
tab_close.shift_done:
    ldr w14, [x19, #3536]    // dec dword [rbx + BS_TAB_COUNT]
    sub w14, w14, #1
    str w14, [x19, #3536]

    ldr w8, [x19, #3540]    // mov eax, [rbx + BS_ACTIVE_TAB]
    ldr w15, [x19, #3536]    // cmp eax, [rbx + BS_TAB_COUNT]
    cmp w8, w15
    b.lt tab_close.act_ok
    ldr w8, [x19, #3536]    // mov eax, [rbx + BS_TAB_COUNT]
    sub w8, w8, #1
tab_close.act_ok:
    str w8, [x19, #3540]    // mov [rbx + BS_ACTIVE_TAB], eax
    mov x13, #1536    // imul rcx, rax, TAB_SIZE
    mul x3, x8, x13
    adrp x22, g_tabs
    add x22, x22, :lo12:g_tabs
    add x22, x22, x3
    ldr w2, [x22, #4]    // mov edx, [r13 + TAB_SCROLL_Y]
    str w2, [x19, #1584]    // mov [rbx + BS_SCROLL_Y], edx
    ldr w2, [x22, #8]    // mov edx, [r13 + TAB_USED_TLS]
    str w2, [x19, #1608]    // mov [rbx + BS_USED_TLS], edx
    ldr w2, [x22, #12]    // mov edx, [r13 + TAB_USED_H2]
    str w2, [x19, #3480]    // mov [rbx + BS_USED_H2], edx
    ldr w2, [x22, #1472]    // mov edx, [r13 + TAB_USED_H3]
    str w2, [x19, #3808]    // mov [rbx + BS_USED_H3], edx
    ldr w2, [x22, #1476]    // mov edx, [r13 + TAB_USED_PQ]
    str w2, [x19, #3972]    // mov [rbx + BS_USED_PQ], edx
    ldr w2, [x22, #16]    // mov edx, [r13 + TAB_CERT_VERIFIED]
    str w2, [x19, #3484]    // mov [rbx + BS_CERT_VERIFIED], edx
    ldr w2, [x22, #20]    // mov edx, [r13 + TAB_HTTP_STATUS]
    str w2, [x19, #1612]    // mov [rbx + BS_HTTP_STATUS], edx
    ldr x2, [x22, #24]    // mov rdx, [r13 + TAB_LOAD_US]
    str x2, [x19, #1632]    // mov [rbx + BS_LOAD_US], rdx
    ldr w2, [x22, #32]    // mov edx, [r13 + TAB_HIST_POS]
    str w2, [x19, #1656]    // mov [rbx + BS_HIST_POS], edx
    ldr w2, [x22, #36]    // mov edx, [r13 + TAB_HIST_COUNT]
    str w2, [x19, #1660]    // mov [rbx + BS_HIST_COUNT], edx
    ldr x2, [x22, #40]    // mov rdx, [r13 + TAB_HIST_BUF]
    str x2, [x19, #1664]    // mov [rbx + BS_HIST_BUF], rdx
    ldr x2, [x22, #48]    // mov rdx, [r13 + TAB_NETLOG_PTR]
    str x2, [x19, #3512]    // mov [rbx + BS_NETLOG_PTR], rdx
    ldr w2, [x22, #56]    // mov edx, [r13 + TAB_NETLOG_COUNT]
    str w2, [x19, #3520]    // mov [rbx + BS_NETLOG_COUNT], edx
    ldr w2, [x22, #60]    // mov edx, [r13 + TAB_URL_LEN]
    str w2, [x19, #1596]    // mov [rbx + BS_URL_LEN], edx
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    add x1, x22, #192    // lea rsi, [r13 + TAB_URL]
    mov w2, #1024    // mov edx, URL_MAX_LEN
    call mem_copy
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x22, #1216    // lea rsi, [r13 + TAB_DOC]
    mov w2, #256    // mov edx, DOC_SIZE
    call mem_copy
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    ldr w1, [x19, #1596]    // mov esi, [rbx + BS_URL_LEN]
    add x2, x19, #496    // lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    add x8, x19, #496    // lea rax, [rbx + BS_CUR_URL]
    str x8, [x19, #112]    // mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax
    call sys_now_us
    str x8, [x28, #-8]!
    mov x0, x19
    call layout_build
    call sys_now_us
    ldr x3, [x28], #8
    sub x8, x8, x3
    str w8, [x19, #4096]    // mov [rbx + BS_PERF_LAYOUT_US], eax
    call gui_update_title
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]

tab_close.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// browser_submit_form(rdi=state_ptr, rsi=trigger_node_idx) -> rax
// ============================================================================
browser_submit_form:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #4096
    mov x19, x0
    mov x21, x19    // lea r12, [rbx + BS_DOC]
    mov w22, w1

browser_submit_form.find_form:
    cmp w22, #0
    b.lt browser_submit_form.no_form
    mov x8, x22
    lsl x8, x8, #7
    ldr x15, [x21, #24]    // add rax, [r12 + DOC_NODES_PTR]
    add x8, x8, x15
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_FORM
    cmp w14, #38
    b.eq browser_submit_form.found_form
    ldr w22, [x8, #8]    // mov r13d, [rax + NODE_PARENT]
    b browser_submit_form.find_form

browser_submit_form.found_form:
    mov w23, #0
    mov w24, #0
browser_submit_form.scan_inputs:
    ldr w15, [x21, #32]    // cmp r15d, [r12 + DOC_NODE_COUNT]
    cmp w24, w15
    b.hs browser_submit_form.inputs_done
    mov x8, x24
    lsl x8, x8, #7
    ldr x15, [x21, #24]    // add rax, [r12 + DOC_NODES_PTR]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne browser_submit_form.next_in
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_INPUT
    cmp w14, #39
    b.ne browser_submit_form.next_in
    ldr w3, [x8, #8]    // mov ecx, [rax + NODE_PARENT]
browser_submit_form.anc_loop:
    cmp w3, #0
    b.lt browser_submit_form.next_in
    cmp w3, w22
    b.eq browser_submit_form.is_desc
    mov x2, x3
    lsl x2, x2, #7
    ldr x15, [x21, #24]    // add rdx, [r12 + DOC_NODES_PTR]
    add x2, x2, x15
    ldr w3, [x2, #8]    // mov ecx, [rdx + NODE_PARENT]
    b browser_submit_form.anc_loop

browser_submit_form.is_desc:
    str x8, [x28, #-8]!
    mov x0, x21
    mov w1, w24
    adrp x2, attr_type
    add x2, x2, :lo12:attr_type
    mov w3, #4
    add x4, x28, #3080
    add x5, x28, #3088
    call dom_get_attr
    ldr x2, [x28], #8
    cbz x8, browser_submit_form.get_name
    str x2, [x28, #-8]!
    ldr x0, [x28, #3080]
    ldr x1, [x28, #3088]
    adrp x2, str_submit
    add x2, x2, :lo12:str_submit
    mov w3, #6
    call str_eq_ci
    ldr x2, [x28], #8
    cbnz x8, browser_submit_form.next_in

browser_submit_form.get_name:
    str x2, [x28, #-8]!
    mov x0, x21
    mov w1, w24
    adrp x2, attr_name
    add x2, x2, :lo12:attr_name
    mov w3, #4
    add x4, x28, #3080
    add x5, x28, #3088
    call dom_get_attr
    ldr x2, [x28], #8
    cbz x8, browser_submit_form.next_in
    ldr x14, [x28, #3080]
    cbz x14, browser_submit_form.next_in

    cbz w23, browser_submit_form.enc_name
    cmp w23, #2000
    b.hs browser_submit_form.inputs_done
    mov w14, #38
    strb w14, [x28, x23]
    add w23, w23, #1
browser_submit_form.enc_name:
    str x2, [x28, #-8]!
    ldr x0, [x28, #3080]
    ldr x1, [x28, #3088]
    add x2, x28, x23
    add x2, x2, #8
    mov w3, #2000
    sub x3, x3, x23
    call url_encode
    ldr x2, [x28], #8
    add w23, w23, w8
    cmp w23, #2000
    b.hs browser_submit_form.inputs_done
    mov w14, #61
    strb w14, [x28, x23]
    add w23, w23, #1

    ldr x0, [x2, #108]    // mov rdi, [rdx + NODE_INPUT_BUF]
    cbz x0, browser_submit_form.val_from_attr
    ldr w1, [x2, #116]    // mov esi, [rdx + NODE_INPUT_LEN]
    b browser_submit_form.enc_val
browser_submit_form.val_from_attr:
    mov x0, x21
    mov w1, w24
    adrp x2, attr_value
    add x2, x2, :lo12:attr_value
    mov w3, #5
    add x4, x28, #3072
    add x5, x28, #3080
    call dom_get_attr
    cbz x8, browser_submit_form.next_in
    ldr x0, [x28, #3072]
    ldr x1, [x28, #3080]
browser_submit_form.enc_val:
    add x2, x28, x23
    mov w3, #2040
    sub x3, x3, x23
    call url_encode
    add w23, w23, w8

browser_submit_form.next_in:
    add w24, w24, #1
    b browser_submit_form.scan_inputs

browser_submit_form.inputs_done:
    strb wzr, [x28, x23]

    mov x0, x21
    mov w1, w22
    adrp x2, attr_action
    add x2, x2, :lo12:attr_action
    mov w3, #6
    add x4, x28, #3072
    add x5, x28, #3080
    call dom_get_attr
    cbnz x8, browser_submit_form.have_action
    add x1, x28, #3072
    mov w2, #0
    b browser_submit_form.resolve_action
browser_submit_form.have_action:
    ldr x1, [x28, #3072]
    ldr x2, [x28, #3080]
browser_submit_form.resolve_action:
    add x0, x19, #496    // lea rdi, [rbx + BS_CUR_URL]
    add x3, x28, #2048
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    mov x24, x8

    mov x0, x21
    mov w1, w22
    adrp x2, attr_method
    add x2, x2, :lo12:attr_method
    mov w3, #6
    add x4, x28, #3072
    add x5, x28, #3080
    call dom_get_attr
    cbz x8, browser_submit_form.do_get
    ldr x0, [x28, #3072]
    ldr x1, [x28, #3080]
    adrp x2, str_post
    add x2, x2, :lo12:str_post
    mov w3, #4
    call str_eq_ci
    cbz x8, browser_submit_form.do_get

    sub x28, x28, #16
    mov x14, #1
    str x14, [x28]
    mov x0, x19
    add x1, x28, #2064
    mov x2, x24
    mov w3, #1    // mov ecx, HTTP_POST
    add x4, x28, #16
    mov w5, w23
    call browser_navigate_ex
    add x28, x28, #16
    b browser_submit_form.done

browser_submit_form.do_get:
    cbz w23, browser_submit_form.nav_get
    mov w14, #63
    add x16, x28, x24
    strb w14, [x16, #2048]
    add x24, x24, #1
    mov w3, #1023    // mov rcx, URL_MAX_LEN - 1
    sub x3, x3, x24
    cmp x23, x3
    csel x23, x3, x23, hi
    add x0, x28, x24
    add x0, x0, #2048
    mov x1, x28
    mov x2, x23
    call mem_copy
    add x24, x24, x23
    add x16, x28, x24
    strb wzr, [x16, #2048]
browser_submit_form.nav_get:
    mov x0, x19
    add x1, x28, #2048
    mov x2, x24
    call browser_navigate
    b browser_submit_form.done

browser_submit_form.no_form:
    mov w8, #0
browser_submit_form.done:
    add x28, x28, #4096
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// History helpers
// ============================================================================
history_push:
    ldr x8, [x0, #1664]    // mov rax, [rdi + BS_HIST_BUF]
    cbz x8, history_push.ret
    ldr w3, [x0, #1656]    // mov ecx, [rdi + BS_HIST_POS]
    add w3, w3, #1
    cmp w3, #32    // cmp ecx, HISTORY_MAX
    b.lt history_push.slot_ok
    mov w3, #31    // mov ecx, HISTORY_MAX - 1
history_push.slot_ok:
    str w3, [x0, #1656]    // mov [rdi + BS_HIST_POS], ecx
    add w2, w3, #1
    str w2, [x0, #1660]    // mov [rdi + BS_HIST_COUNT], edx
    lsl x3, x3, #10    // imul rcx, URL_MAX_LEN
    add x8, x8, x3
    str x0, [x28, #-8]!
    add x16, x0, #1596    // mov rdx, [rdi + BS_URL_LEN]
    ldr x2, [x16]
    and w2, w2, #0x3ff
    add x1, x0, #1672    // lea rsi, [rdi + BS_URL_BUF]
    mov x0, x8
    stp x2, x8, [x28, #-16]!
    call mem_copy
    ldp x2, x8, [x28], #16
    strb wzr, [x8, x2]
    ldr x0, [x28], #8
history_push.ret:
    return

history_go:
    ldr w8, [x0, #1656]    // mov eax, [rdi + BS_HIST_POS]
    add w8, w8, w1
    cmp w8, #0
    b.mi history_go.ret
    ldr w15, [x0, #1660]    // cmp eax, [rdi + BS_HIST_COUNT]
    cmp w8, w15
    b.ge history_go.ret
    str w8, [x0, #1656]    // mov [rdi + BS_HIST_POS], eax
    lsl x8, x8, #10    // imul rax, URL_MAX_LEN
    ldr x15, [x0, #1664]    // add rax, [rdi + BS_HIST_BUF]
    add x8, x8, x15
    stp x8, x0, [x28, #-16]!
    mov x0, x8
    call str_len
    mov x2, x8
    ldp x1, x0, [x28], #16
    sub x28, x28, #16
    str xzr, [x28]
    mov w3, #0    // mov ecx, HTTP_GET
    mov w4, #0
    mov w5, #0
    call browser_navigate_ex
    add x28, x28, #16
history_go.ret:
    return

// ============================================================================
// GUI Event Handling
// ============================================================================
gui_handle_event:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    adrp x21, g_state
    add x21, x21, :lo12:g_state
    ldr w8, [x19]    // mov eax, [rbx + EV_TYPE]

    cmp w8, #6    // cmp eax, EV_CLOSE
    b.eq gui_handle_event.quit
    cmp w8, #1    // cmp eax, EV_EXPOSE
    b.eq gui_handle_event.on_expose
    cmp w8, #2    // cmp eax, EV_RESIZE
    b.eq gui_handle_event.on_resize
    cmp w8, #5    // cmp eax, EV_MOUSE_MOVE
    b.eq gui_handle_event.on_mouse_move
    cmp w8, #4    // cmp eax, EV_MOUSE_DOWN
    b.eq gui_handle_event.on_mouse_down
    cmp w8, #3    // cmp eax, EV_KEYPRESS
    b.eq gui_handle_event.on_keypress
    cmp w8, #7    // cmp eax, EV_SCROLL
    b.eq gui_handle_event.on_scroll
    b gui_handle_event.cont

gui_handle_event.on_expose:
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.on_resize:
    ldr w1, [x19, #24]    // mov esi, [rbx + EV_W]
    ldr w2, [x19, #28]    // mov edx, [rbx + EV_H]
    cmp w1, #200
    b.lt gui_handle_event.cont
    cmp w2, #150
    b.lt gui_handle_event.cont
    ldr w15, [x21, #272]    // cmp esi, [r12 + BS_FB + FB_WIDTH]
    cmp w1, w15
    b.ne gui_handle_event.do_resize
    ldr w15, [x21, #276]    // cmp edx, [r12 + BS_FB + FB_HEIGHT]
    cmp w2, w15
    b.eq gui_handle_event.cont
gui_handle_event.do_resize:
    add x0, x21, #256    // lea rdi, [r12 + BS_FB]
    call fb_resize
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.on_mouse_move:
    ldr w8, [x19, #4]    // mov eax, [rbx + EV_X]
    str w8, [x21, #4384]    // mov [r12 + BS_MOUSE_X], eax
    ldr w8, [x19, #8]    // mov eax, [rbx + EV_Y]
    str w8, [x21, #4388]    // mov [r12 + BS_MOUSE_Y], eax
// Live Chrome Box-Model DOM Picker hover!
    // cmp dword [r12 + BS_PICKER_ACTIVE], 0
    ldr w14, [x21, #4048]
    cbz w14, gui_handle_event.mm_normal
    mov x0, x21
    ldr w1, [x19, #4]    // mov esi, [rbx + EV_X]
    ldr w2, [x19, #8]    // mov edx, [rbx + EV_Y]
    mov w3, #74    // mov ecx, CHROME_HEADER_H
    call devtools_pick_node_at
    ldr w15, [x21, #4052]    // cmp eax, [r12 + BS_PICKER_NODE]
    cmp w8, w15
    b.eq gui_handle_event.cont
    str w8, [x21, #4052]    // mov [r12 + BS_PICKER_NODE], eax
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.mm_normal:
    sub x28, x28, #16
    mov x0, x21
    ldr w1, [x19, #4]    // mov esi, [rbx + EV_X]
    ldr w2, [x19, #8]    // mov edx, [rbx + EV_Y]
    mov x3, x28
    add x4, x28, #8
    call layout_hit_test
    ldr w3, [x28]
    ldr w2, [x28, #8]
    add x28, x28, #16
    cbz x8, gui_handle_event.clear_hover
    cmp w3, #1    // cmp ecx, HKIND_LINK
    b.ne gui_handle_event.clear_hover
    ldr w15, [x21, #1600]    // cmp edx, [r12 + BS_HOVER_NODE]
    cmp w2, w15
    b.eq gui_handle_event.cont
    str w2, [x21, #1600]    // mov [r12 + BS_HOVER_NODE], edx
    sub x28, x28, #16
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w2
    adrp x2, attr_href
    add x2, x2, :lo12:attr_href
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz x8, gui_handle_event.clr_h_pop
    add x0, x21, #496    // lea rdi, [r12 + BS_CUR_URL]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    add x3, x21, #2696    // lea rcx, [r12 + BS_HOVER_URL]
    mov w4, #512
    call url_resolve
    str w8, [x21, #3208]    // mov [r12 + BS_HOVER_URL_LEN], eax
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    add x28, x28, #16
    b gui_handle_event.cont
gui_handle_event.clr_h_pop:
    add x28, x28, #16
gui_handle_event.clear_hover:
    ldr w14, [x21, #1600]    // cmp dword [r12 + BS_HOVER_NODE], -1
    cmn w14, #1
    b.eq gui_handle_event.cont
    mov w14, #-1    // mov dword [r12 + BS_HOVER_NODE], -1
    str w14, [x21, #1600]
    str wzr, [x21, #3208]    // mov dword [r12 + BS_HOVER_URL_LEN], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.on_mouse_down:
    ldr w8, [x19, #20]    // mov eax, [rbx + EV_BUTTON]
    cmp w8, #4
    b.eq gui_handle_event.wheel_up
    cmp w8, #5
    b.eq gui_handle_event.wheel_down
    cmp w8, #1
    b.ne gui_handle_event.cont
    mov x0, x21
    call android_url_restore

    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, gui_handle_event.hit_browser
    mov x0, x21
    ldr w1, [x19, #4]    // mov esi, [rbx + EV_X]
    ldr w2, [x19, #8]    // mov edx, [rbx + EV_Y]
    call devtools_handle_click
    cbz x8, gui_handle_event.hit_browser
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.hit_browser:
// If Box-Model Picker is active and user clicks in viewport, select that DOM node in Elements/Styles!
    // cmp dword [r12 + BS_PICKER_ACTIVE], 0
    ldr w14, [x21, #4048]
    cbz w14, gui_handle_event.hb_chk_pdf
    ldr w14, [x19, #8]    // cmp dword [rbx + EV_Y], CHROME_HEADER_H
    cmp w14, #74
    b.lt gui_handle_event.hb_chk_pdf
    mov x0, x21
    ldr w1, [x19, #4]    // mov esi, [rbx + EV_X]
    ldr w2, [x19, #8]    // mov edx, [rbx + EV_Y]
    mov w3, #74    // mov ecx, CHROME_HEADER_H
    call devtools_pick_node_at
    str w8, [x21, #4056]    // mov [r12 + BS_SELECTED_NODE], eax
    str w8, [x21, #4052]    // mov [r12 + BS_PICKER_NODE], eax
    str wzr, [x21, #4048]    // mov dword [r12 + BS_PICKER_ACTIVE], 0
    mov w14, #1    // mov dword [r12 + BS_DEVTOOLS_OPEN], 1
    str w14, [x21, #3492]
    str wzr, [x21, #3496]    // mov dword [r12 + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.hb_chk_pdf:
// If native PDF viewer is active and user clicks below browser header, forward to PDF toolbar/nav!
    // cmp dword [r12 + BS_PDF_MODE], 0
    ldr w14, [x21, #4068]
    cbz w14, gui_handle_event.hb_normal
    ldr w14, [x19, #8]    // cmp dword [rbx + EV_Y], CHROME_HEADER_H
    cmp w14, #74
    b.lt gui_handle_event.hb_normal
    ldr w0, [x19, #4]    // mov edi, [rbx + EV_X]
    ldr w1, [x19, #8]    // mov esi, [rbx + EV_Y]
    mov w2, #74    // mov edx, CHROME_HEADER_H
    ldr w3, [x21, #272]    // mov ecx, [r12 + BS_FB + FB_WIDTH]
    call pdf_view_handle_click
    cbz w8, gui_handle_event.cont
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.hb_normal:
    str wzr, [x21, #3504]    // mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    sub x28, x28, #16
    mov x0, x21
    ldr w1, [x19, #4]    // mov esi, [rbx + EV_X]
    ldr w2, [x19, #8]    // mov edx, [rbx + EV_Y]
    mov x3, x28
    add x4, x28, #8
    call layout_hit_test
    ldr w3, [x28]
    ldr w22, [x28, #8]
    add x28, x28, #16
    cbz x8, gui_handle_event.unfocus_all

    cmp w3, #4    // cmp ecx, HKIND_CHROME_BACK
    b.eq gui_handle_event.click_back
    cmp w3, #5    // cmp ecx, HKIND_CHROME_FWD
    b.eq gui_handle_event.click_fwd
    cmp w3, #6    // cmp ecx, HKIND_CHROME_URL
    b.eq gui_handle_event.click_url
    cmp w3, #7    // cmp ecx, HKIND_CHROME_DEVTOOLS
    b.eq gui_handle_event.toggle_devtools
    cmp w3, #8    // cmp ecx, HKIND_CHROME_TAB
    b.eq gui_handle_event.click_tab
    cmp w3, #9    // cmp ecx, HKIND_CHROME_TAB_CLOSE
    b.eq gui_handle_event.click_tab_close
    cmp w3, #10    // cmp ecx, HKIND_CHROME_TAB_NEW
    b.eq gui_handle_event.click_tab_new
    cmp w3, #1    // cmp ecx, HKIND_LINK
    b.eq gui_handle_event.click_link
    cmp w3, #2    // cmp ecx, HKIND_INPUT
    b.eq gui_handle_event.click_input
    cmp w3, #3    // cmp ecx, HKIND_BUTTON
    b.eq gui_handle_event.click_button
    cmp w3, #13    // cmp ecx, HKIND_VIDEO_PLAY
    b.eq gui_handle_event.click_vid_play
    cmp w3, #15    // cmp ecx, HKIND_VIDEO_MUTE
    b.eq gui_handle_event.click_vid_mute
    cmp w3, #14    // cmp ecx, HKIND_VIDEO_SEEK
    b.eq gui_handle_event.click_vid_seek
    b gui_handle_event.unfocus_all

gui_handle_event.click_vid_play:
    mov w0, w22
    mov w1, #0    // cmd=0 toggle play/pause
    mov w2, #0
    call mp4_video_control
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.click_vid_mute:
    mov w0, w22
    mov w1, #4    // cmd=4 toggle mute
    mov w2, #0
    call mp4_video_control
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.click_vid_seek:
    mov w0, w22
    mov w1, #3    // cmd=3 seek
    mov w2, #500
    call mp4_video_control
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.wheel_up:
    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, gui_handle_event.wu_page
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub w8, w8, #302    // sub eax, CHROME_BOT_H + DEVTOOLS_H
    ldr w14, [x19, #8]    // cmp [rbx + EV_Y], eax
    cmp w14, w8
    b.lt gui_handle_event.wu_page
    ldr w8, [x21, #3500]    // mov eax, [r12 + BS_DEVTOOLS_SCROLL]
    sub w8, w8, #3
    cmp w8, #0
    b.pl gui_handle_event.wu_dt_ok
    mov w8, #0
gui_handle_event.wu_dt_ok:
    str w8, [x21, #3500]    // mov [r12 + BS_DEVTOOLS_SCROLL], eax
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.wu_page:
    mov w0, #-64
    call gui_scroll_by
    b gui_handle_event.cont

gui_handle_event.wheel_down:
    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, gui_handle_event.wd_page
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub w8, w8, #302    // sub eax, CHROME_BOT_H + DEVTOOLS_H
    ldr w14, [x19, #8]    // cmp [rbx + EV_Y], eax
    cmp w14, w8
    b.lt gui_handle_event.wd_page
    ldr w14, [x21, #3500]    // add dword [r12 + BS_DEVTOOLS_SCROLL], 3
    add w14, w14, #3
    str w14, [x21, #3500]
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.wd_page:
    mov w0, #64
    call gui_scroll_by
    b gui_handle_event.cont

gui_handle_event.on_scroll:
    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, gui_handle_event.os_page
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub w8, w8, #302    // sub eax, CHROME_BOT_H + DEVTOOLS_H
    ldr w14, [x19, #8]    // cmp [rbx + EV_Y], eax
    cmp w14, w8
    b.lt gui_handle_event.os_page
    ldr w8, [x19, #28]    // mov eax, [rbx + EV_H]
    asr w8, w8, #3    // about one line for 8 pixels
    ldr w15, [x21, #3500]    // add eax, [r12 + BS_DEVTOOLS_SCROLL]
    add w8, w8, w15
    b gui_handle_event.os_clamp
gui_handle_event.os_page:
    ldr w0, [x19, #28]    // mov edi, [rbx + EV_H]
    call gui_scroll_by
    b gui_handle_event.cont
gui_handle_event.os_clamp:
    cmp w8, #0
    b.pl gui_handle_event.wu_dt_ok
    mov w8, #0
    b gui_handle_event.wu_dt_ok

gui_handle_event.toggle_devtools:
    ldr w14, [x21, #3492]    // xor dword [r12 + BS_DEVTOOLS_OPEN], 1
    eor w14, w14, #0x1
    str w14, [x21, #3492]
    str wzr, [x21, #3500]    // mov dword [r12 + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x21, #3504]    // mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.click_tab:
    mov x0, x21
    mov w1, w22
    call tab_switch
    b gui_handle_event.cont

gui_handle_event.click_tab_close:
    mov x0, x21
    mov w1, w22
    call tab_close
    b gui_handle_event.cont

gui_handle_event.click_tab_new:
    mov x0, x21
    call tab_new
    b gui_handle_event.cont

gui_handle_event.click_back:
    mov x0, x21
    mov w1, #-1
    call history_go
    b gui_handle_event.cont

gui_handle_event.click_fwd:
    mov x0, x21
    mov w1, #1
    call history_go
    b gui_handle_event.cont

gui_handle_event.click_url:
    mov x0, x21
    call android_url_tap
    mov w14, #1    // mov dword [r12 + BS_URL_FOCUSED], 1
    str w14, [x21, #1592]
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.click_input:
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    str w22, [x21, #1588]    // mov [r12 + BS_FOCUSED_NODE], r13d
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.click_button:
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w22
    call js_trigger_click
    cbz x8, gui_handle_event.try_form_submit
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call js_vm_get_jit_used
    str w8, [x21, #3488]    // mov [r12 + BS_JIT_USED], eax
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, gui_handle_event.btn_repaint
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov x0, x21
    call layout_build
    call gui_update_title
gui_handle_event.btn_repaint:
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.try_form_submit:
    mov x0, x21
    mov w1, w22
    call browser_submit_form
    b gui_handle_event.cont

gui_handle_event.click_link:
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w22
    call js_trigger_click
    cbz x8, gui_handle_event.follow_href
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, gui_handle_event.cont
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.follow_href:
    sub x28, x28, #1040    // sub rsp, URL_MAX_LEN + 16
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w22
    adrp x2, attr_href
    add x2, x2, :lo12:attr_href
    mov w3, #4
    add x4, x28, #1024    // lea r8, [rsp + URL_MAX_LEN]
    add x5, x28, #1032    // lea r9, [rsp + URL_MAX_LEN + 8]
    call dom_get_attr
    cbz x8, gui_handle_event.link_done
    add x0, x21, #496    // lea rdi, [r12 + BS_CUR_URL]
    ldr x1, [x28, #1024]    // mov rsi, [rsp + URL_MAX_LEN]
    ldr x2, [x28, #1032]    // mov rdx, [rsp + URL_MAX_LEN + 8]
    mov x3, x28
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le gui_handle_event.link_done
    mov x0, x21
    mov x1, x28
    mov x2, x8
    call browser_navigate
gui_handle_event.link_done:
    add x28, x28, #1040    // add rsp, URL_MAX_LEN + 16
    b gui_handle_event.cont

gui_handle_event.unfocus_all:
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    str wzr, [x21, #3504]    // mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

// --- Keyboard handling ---
gui_handle_event.on_keypress:
    ldr w8, [x19, #12]    // mov eax, [rbx + EV_KEY]
    ldr w3, [x19, #16]    // mov ecx, [rbx + EV_MODS]

    cmp w8, #270    // cmp eax, UIKEY_F12
    b.eq gui_handle_event.toggle_devtools

    tst w3, #0x2    // test ecx, MOD_CTRL
    b.eq gui_handle_event.chk_alt_nav
    cmp w8, #113
    b.eq gui_handle_event.quit
    cmp w8, #81
    b.eq gui_handle_event.quit
    cmp w8, #116
    b.eq gui_handle_event.click_tab_new
    cmp w8, #84
    b.eq gui_handle_event.click_tab_new
    cmp w8, #119
    b.eq gui_handle_event.ctrl_w
    cmp w8, #87
    b.eq gui_handle_event.ctrl_w
    cmp w8, #108
    b.eq gui_handle_event.focus_url_clear
    cmp w8, #76
    b.eq gui_handle_event.focus_url_clear
    cmp w8, #102
    b.eq gui_handle_event.open_find_bar
    cmp w8, #70
    b.eq gui_handle_event.open_find_bar
// Ctrl+Shift+C: Chrome Box-Model DOM Picker toggle!
    tst w3, #0x1    // test ecx, MOD_SHIFT
    b.eq gui_handle_event.chk_alt_nav
    cmp w8, #99
    b.eq gui_handle_event.toggle_picker
    cmp w8, #67
    b.eq gui_handle_event.toggle_picker
    b gui_handle_event.chk_alt_nav

gui_handle_event.toggle_picker:
    ldr w14, [x21, #4048]    // xor dword [r12 + BS_PICKER_ACTIVE], 1
    eor w14, w14, #0x1
    str w14, [x21, #4048]
    mov w14, #1    // mov dword [r12 + BS_DEVTOOLS_OPEN], 1
    str w14, [x21, #3492]
    str wzr, [x21, #3496]    // mov dword [r12 + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.open_find_bar:
    mov w14, #1    // mov dword [r12 + BS_FIND_OPEN], 1
    str w14, [x21, #3820]
    str wzr, [x21, #1592]    // mov dword [r12 + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    str wzr, [x21, #3504]    // mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.ctrl_w:
    mov x0, x21
    ldr w1, [x21, #3540]    // mov esi, [r12 + BS_ACTIVE_TAB]
    call tab_close
    b gui_handle_event.cont

gui_handle_event.focus_url_clear:
    mov w14, #1    // mov dword [r12 + BS_URL_FOCUSED], 1
    str w14, [x21, #1592]
    mov w14, #-1    // mov dword [r12 + BS_FOCUSED_NODE], -1
    str w14, [x21, #1588]
    str wzr, [x21, #3504]    // mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    str wzr, [x21, #1596]    // mov dword [r12 + BS_URL_LEN], 0
    strb wzr, [x21, #1672]    // mov byte [r12 + BS_URL_BUF], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.chk_alt_nav:
    tst w3, #0x4    // test ecx, MOD_ALT
    b.eq gui_handle_event.chk_dt_keys
    cmp w8, #263    // cmp eax, UIKEY_LEFT
    b.eq gui_handle_event.click_back
    cmp w8, #264    // cmp eax, UIKEY_RIGHT
    b.eq gui_handle_event.click_fwd

gui_handle_event.chk_dt_keys:
// Forward page/zoom keys to Native PDF Viewer when active (unless URL bar / DevTools focused)
    // cmp dword [r12 + BS_PDF_MODE], 0
    ldr w14, [x21, #4068]
    cbz w14, gui_handle_event.chk_find_keys
    // cmp dword [r12 + BS_URL_FOCUSED], 0
    ldr w14, [x21, #1592]
    cbnz w14, gui_handle_event.chk_find_keys
    // cmp dword [r12 + BS_CONSOLE_FOCUSED], 0
    ldr w14, [x21, #3504]
    cbnz w14, gui_handle_event.chk_find_keys
    // cmp dword [r12 + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x21, #4060]
    cbnz w14, gui_handle_event.chk_find_keys
    mov w0, w8
    call pdf_view_handle_key
    cbz w8, gui_handle_event.chk_find_keys
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.chk_find_keys:
// Handle Ctrl+F Find Bar typing when open
    // cmp dword [r12 + BS_FIND_OPEN], 0
    ldr w14, [x21, #3820]
    cbz w14, gui_handle_event.chk_dt_keys_real
    cmp w8, #259    // cmp eax, UIKEY_ESCAPE
    b.ne gui_handle_event.find_chk_enter
    str wzr, [x21, #3820]    // mov dword [r12 + BS_FIND_OPEN], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.find_chk_enter:
    cmp w8, #258    // cmp eax, UIKEY_ENTER
    b.ne gui_handle_event.find_chk_bs
    ldr w2, [x21, #3832]    // mov edx, [r12 + BS_FIND_MATCH_CNT]
    cbz w2, gui_handle_event.cont
    ldr w4, [x21, #3828]    // mov r8d, [r12 + BS_FIND_MATCH_IDX]
    tst w3, #0x1    // test ecx, MOD_SHIFT
    b.ne gui_handle_event.find_prev
    add w4, w4, #1
    cmp w4, w2
    b.lo gui_handle_event.find_set_idx
    mov w4, #0
    b gui_handle_event.find_set_idx
gui_handle_event.find_prev:
    subs w4, w4, #1
    b.pl gui_handle_event.find_set_idx
    sub w4, w2, #1
gui_handle_event.find_set_idx:
    str w4, [x21, #3828]    // mov [r12 + BS_FIND_MATCH_IDX], r8d
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.find_chk_bs:
    cmp w8, #257    // cmp eax, UIKEY_BACKSPACE
    b.ne gui_handle_event.find_chk_ch
    ldr w2, [x21, #3824]    // mov edx, [r12 + BS_FIND_LEN]
    cbz w2, gui_handle_event.cont
    sub w2, w2, #1
    str w2, [x21, #3824]    // mov [r12 + BS_FIND_LEN], edx
    add x16, x21, x2    // mov byte [r12 + BS_FIND_BUF + rdx], 0
    strb wzr, [x16, #3840]
    str wzr, [x21, #3828]    // mov dword [r12 + BS_FIND_MATCH_IDX], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.find_chk_ch:
    cmp w8, #32
    b.lt gui_handle_event.chk_dt_keys_real
    cmp w8, #126
    b.gt gui_handle_event.chk_dt_keys_real
    ldr w2, [x21, #3824]    // mov edx, [r12 + BS_FIND_LEN]
    cmp w2, #126
    b.hs gui_handle_event.cont
    add x16, x21, x2    // mov [r12 + BS_FIND_BUF + rdx], al
    strb w8, [x16, #3840]
    add w2, w2, #1
    str w2, [x21, #3824]    // mov [r12 + BS_FIND_LEN], edx
    add x16, x21, x2    // mov byte [r12 + BS_FIND_BUF + rdx], 0
    strb wzr, [x16, #3840]
    str wzr, [x21, #3828]    // mov dword [r12 + BS_FIND_MATCH_IDX], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.chk_dt_keys_real:
    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, gui_handle_event.chk_url_focus
// Forward keys to DevTools when Console is focused OR JIT tab is open and navigating
    // cmp dword [r12 + BS_CONSOLE_FOCUSED], 0
    ldr w14, [x21, #3504]
    cbnz w14, gui_handle_event.do_dt_key
    ldr w14, [x21, #3496]    // cmp dword [r12 + BS_DEVTOOLS_TAB], DTAB_JIT
    cmp w14, #3
    b.ne gui_handle_event.chk_url_focus
gui_handle_event.do_dt_key:
    stp x3, x8, [x28, #-16]!
    mov x0, x21
    mov w1, w8
    mov w2, w3
    call devtools_handle_key
    mov w2, w8
    ldp x3, x8, [x28], #16
    cbnz w2, gui_handle_event.cont

gui_handle_event.chk_url_focus:
    // cmp dword [r12 + BS_URL_FOCUSED], 0
    ldr w14, [x21, #1592]
    cbz w14, gui_handle_event.chk_input_focus
    cmp w8, #259    // cmp eax, UIKEY_ESCAPE
    b.eq gui_handle_event.unfocus_all
    cmp w8, #258    // cmp eax, UIKEY_ENTER
    b.eq gui_handle_event.submit_url_bar
    cmp w8, #257    // cmp eax, UIKEY_BACKSPACE
    b.ne gui_handle_event.url_char
    ldr w2, [x21, #1596]    // mov edx, [r12 + BS_URL_LEN]
    cbz w2, gui_handle_event.cont
    sub w2, w2, #1
    str w2, [x21, #1596]    // mov [r12 + BS_URL_LEN], edx
    add x16, x21, x2    // mov byte [r12 + BS_URL_BUF + rdx], 0
    strb wzr, [x16, #1672]
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.url_char:
    cmp w8, #32
    b.lt gui_handle_event.cont
    cmp w8, #126
    b.gt gui_handle_event.cont
    ldr w2, [x21, #1596]    // mov edx, [r12 + BS_URL_LEN]
    cmp w2, #1022    // cmp edx, URL_MAX_LEN - 2
    b.hs gui_handle_event.cont
    add x16, x21, x2    // mov [r12 + BS_URL_BUF + rdx], al
    strb w8, [x16, #1672]
    add w2, w2, #1
    str w2, [x21, #1596]    // mov [r12 + BS_URL_LEN], edx
    add x16, x21, x2    // mov byte [r12 + BS_URL_BUF + rdx], 0
    strb wzr, [x16, #1672]
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.submit_url_bar:
    sub x28, x28, #1024    // sub rsp, URL_MAX_LEN
    add x0, x21, #1672    // lea rdi, [r12 + BS_URL_BUF]
    mov x1, x28
    call normalize_input_url
    mov x0, x21
    mov x1, x28
    mov x2, x8
    call browser_navigate
    add x28, x28, #1024    // add rsp, URL_MAX_LEN
    b gui_handle_event.cont

gui_handle_event.chk_input_focus:
    ldr w22, [x21, #1588]    // mov r13d, [r12 + BS_FOCUSED_NODE]
    cmp w22, #0
    b.lt gui_handle_event.chk_js_keydown
    cmp w8, #259    // cmp eax, UIKEY_ESCAPE
    b.eq gui_handle_event.unfocus_all
    cmp w8, #258    // cmp eax, UIKEY_ENTER
    b.ne gui_handle_event.in_edit
    mov x0, x21
    mov w1, w22
    call browser_submit_form
    b gui_handle_event.cont
gui_handle_event.in_edit:
    mov x2, x22
    lsl x2, x2, #7
    ldr x15, [x21, #24]    // add rdx, [r12 + BS_DOC + DOC_NODES_PTR]
    add x2, x2, x15
    ldr x4, [x2, #108]    // mov r8, [rdx + NODE_INPUT_BUF]
    cbz x4, gui_handle_event.chk_js_keydown
    cmp w8, #257    // cmp eax, UIKEY_BACKSPACE
    b.ne gui_handle_event.in_char
    ldr w5, [x2, #116]    // mov r9d, [rdx + NODE_INPUT_LEN]
    cbz w5, gui_handle_event.cont
    sub w5, w5, #1
    str w5, [x2, #116]    // mov [rdx + NODE_INPUT_LEN], r9d
    strb wzr, [x4, x5]
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.in_char:
    cmp w8, #32
    b.lt gui_handle_event.cont
    cmp w8, #126
    b.gt gui_handle_event.cont
    ldr w5, [x2, #116]    // mov r9d, [rdx + NODE_INPUT_LEN]
    cmp w5, #250
    b.hs gui_handle_event.cont
    strb w8, [x4, x5]
    add w5, w5, #1
    str w5, [x2, #116]    // mov [rdx + NODE_INPUT_LEN], r9d
    strb wzr, [x4, x5]
    mov x0, x21
    call layout_build
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.chk_js_keydown:
// Dispatch keydown to page JS listeners (e.g. 3D raycaster WASD / Arrows!)
    str x8, [x28, #-8]!
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w8
    mov w2, #1
    call js_dispatch_key
    mov w2, w8
    ldr x8, [x28], #8
    cbz w2, gui_handle_event.nav_keys
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, gui_handle_event.kd_repaint
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov x0, x21
    call layout_build
gui_handle_event.kd_repaint:
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont

gui_handle_event.nav_keys:
    cmp w8, #113
    b.eq gui_handle_event.quit
    cmp w8, #261    // cmp eax, UIKEY_UP
    b.eq gui_handle_event.k_up
    cmp w8, #107
    b.eq gui_handle_event.k_up
    cmp w8, #262    // cmp eax, UIKEY_DOWN
    b.eq gui_handle_event.k_down
    cmp w8, #106
    b.eq gui_handle_event.k_down
    cmp w8, #265    // cmp eax, UIKEY_PGUP
    b.eq gui_handle_event.k_pgup
    cmp w8, #266    // cmp eax, UIKEY_PGDN
    b.eq gui_handle_event.k_pgdn
    cmp w8, #32
    b.eq gui_handle_event.k_pgdn
    cmp w8, #267    // cmp eax, UIKEY_HOME
    b.eq gui_handle_event.k_home
    cmp w8, #268    // cmp eax, UIKEY_END
    b.eq gui_handle_event.k_end
    b gui_handle_event.cont

gui_handle_event.k_up:
    mov w0, #-48
    call gui_scroll_by
    b gui_handle_event.cont
gui_handle_event.k_down:
    mov w0, #48
    call gui_scroll_by
    b gui_handle_event.cont
gui_handle_event.k_pgup:
    mov w0, #-500
    call gui_scroll_by
    b gui_handle_event.cont
gui_handle_event.k_pgdn:
    mov w0, #500
    call gui_scroll_by
    b gui_handle_event.cont
gui_handle_event.k_home:
    str wzr, [x21, #1584]    // mov dword [r12 + BS_SCROLL_Y], 0
    mov w14, #1    // mov dword [r12 + BS_NEEDS_REPAINT], 1
    str w14, [x21, #1604]
    b gui_handle_event.cont
gui_handle_event.k_end:
    movz w0, #0x4240
    movk w0, #0xf, lsl #16
    call gui_scroll_by
    b gui_handle_event.cont

gui_handle_event.cont:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
gui_handle_event.quit:
    mov w8, #1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

gui_scroll_by:
    adrp x1, g_state
    add x1, x1, :lo12:g_state
    ldr w8, [x1, #1584]    // mov eax, [rsi + BS_SCROLL_Y]
    add w8, w8, w0
    cmp w8, #0
    b.pl gui_scroll_by.chk_max
    mov w8, #0
gui_scroll_by.chk_max:
    ldr w3, [x1, #276]    // mov ecx, [rsi + BS_FB + FB_HEIGHT]
    sub w3, w3, #100    // sub ecx, CHROME_HEADER_H + CHROME_BOT_H
    // cmp dword [rsi + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x1, #3492]
    cbz w14, gui_scroll_by.no_dt_h
    sub w3, w3, #276    // sub ecx, DEVTOOLS_H
gui_scroll_by.no_dt_h:
    ldr w2, [x1, #320]    // mov edx, [rsi + BS_LAYOUT + LAY_CONTENT_H]
    sub w2, w2, w3
    cmp w2, #0
    b.pl gui_scroll_by.clamp
    mov w2, #0
gui_scroll_by.clamp:
    cmp w8, w2
    csel w8, w2, w8, gt
    ldr w15, [x1, #1584]    // cmp eax, [rsi + BS_SCROLL_Y]
    cmp w8, w15
    b.eq gui_scroll_by.ret
    str w8, [x1, #1584]    // mov [rsi + BS_SCROLL_Y], eax
    mov w14, #1    // mov dword [rsi + BS_NEEDS_REPAINT], 1
    str w14, [x1, #1604]
gui_scroll_by.ret:
    return

gui_update_title:
    adrp x0, g_state
    add x0, x0, :lo12:g_state
    ldr x1, [x0, #56]    // mov rsi, [rdi + BS_DOC + DOC_TITLE_PTR]
    ldr w2, [x0, #64]    // mov edx, [rdi + BS_DOC + DOC_TITLE_LEN]
    cbz x1, gui_update_title.ret
    cbz w2, gui_update_title.ret
    add x0, x0, #336    // add rdi, BS_X11
    b disp_set_title
gui_update_title.ret:
    return

// ============================================================================
// save_screenshot_png(rdi=out_path_cstr) -> rax = 0 ok, -1 err
// ============================================================================
save_screenshot_png:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #32
    mov x19, x0

    adrp x0, g_state
    add x0, x0, :lo12:g_state
    mov w1, #0
    call layout_paint

    // cmp dword [rel g_state + BS_SOM_ACTIVE], 0
    adrp x16, g_state+4400
    ldr w14, [x16, :lo12:g_state+4400]
    cbz w14, save_screenshot_png.shot_no_som
    adrp x0, g_state    // lea rdi, [rel g_state + BS_DOC]
    add x0, x0, :lo12:g_state
    adrp x1, g_state+288    // lea rsi, [rel g_state + BS_LAYOUT]
    add x1, x1, :lo12:g_state+288
    call a11y_build
    adrp x0, g_state+256    // lea rdi, [rel g_state + BS_FB]
    add x0, x0, :lo12:g_state+256
    adrp x16, g_state+1584    // mov esi, [rel g_state + BS_SCROLL_Y]
    ldr w1, [x16, :lo12:g_state+1584]
    call a11y_paint_som
save_screenshot_png.shot_no_som:

    adrp x21, g_state+256    // lea r12, [rel g_state + BS_FB]
    add x21, x21, :lo12:g_state+256
    ldr x0, [x21]    // mov rdi, [r12 + FB_PIXELS]
    ldr w1, [x21, #16]    // mov esi, [r12 + FB_WIDTH]
    ldr w2, [x21, #20]    // mov edx, [r12 + FB_HEIGHT]
    ldr w3, [x21, #24]    // mov ecx, [r12 + FB_STRIDE]
    mov x4, x28
    add x5, x28, #8
    add x8, x28, #16
    sub x28, x28, #16
    str x8, [x28]
    call png_encode
    add x28, x28, #16
    cmp x8, #0
    b.mi save_screenshot_png.fail

    mov w0, #-100    // mov edi, AT_FDCWD
    mov x1, x19
    mov w2, #577    // mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov w3, #420
    call sys_openat
    cmp x8, #0
    b.mi save_screenshot_png.fail_free
    mov x21, x8
    mov x0, x21
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call sys_write_all
    str x8, [x28, #-8]!
    mov x0, x21
    call sys_close
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    ldr x0, [x28, #8]
    ldr x1, [x28, #24]
    call mem_free_pages
    ldr x8, [x28], #8
    cmp x8, #0
    b.mi save_screenshot_png.fail
    mov w8, #0
    b save_screenshot_png.ret

save_screenshot_png.fail_free:
    ldr x0, [x28]
    ldr x1, [x28, #16]
    call mem_free_pages
save_screenshot_png.fail:
    mov x8, #-1
save_screenshot_png.ret:
    add x28, x28, #32
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// print_stats_stdout()
// ============================================================================
print_stats_stdout:
    str x19, [x28, #-8]!
    adrp x19, g_state
    add x19, x19, :lo12:g_state

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_url
    add x1, x1, :lo12:str_stats_url
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    ldr w2, [x19, #1596]    // mov edx, [rbx + BS_URL_LEN]
    call print_str
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_nl
    add x1, x1, :lo12:str_nl
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_st
    add x1, x1, :lo12:str_stats_st
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr w1, [x19, #1612]    // mov esi, [rbx + BS_HTTP_STATUS]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_nl
    add x1, x1, :lo12:str_nl
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_proto
    add x1, x1, :lo12:str_stats_proto
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_proto_h3
    add x1, x1, :lo12:str_proto_h3
    // cmp dword [rbx + BS_USED_H3], 0
    ldr w14, [x19, #3808]
    cbnz w14, print_stats_stdout.p_proto
    adrp x1, str_proto_h2
    add x1, x1, :lo12:str_proto_h2
    // cmp dword [rbx + BS_USED_H2], 0
    ldr w14, [x19, #3480]
    cbnz w14, print_stats_stdout.p_proto
    adrp x1, str_proto_h1
    add x1, x1, :lo12:str_proto_h1
print_stats_stdout.p_proto:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_tls
    add x1, x1, :lo12:str_stats_tls
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_yes
    add x1, x1, :lo12:str_stats_yes
    // cmp dword [rbx + BS_USED_TLS], 0
    ldr w14, [x19, #1608]
    cbnz w14, print_stats_stdout.p_tls
    adrp x1, str_stats_no
    add x1, x1, :lo12:str_stats_no
print_stats_stdout.p_tls:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_pq
    add x1, x1, :lo12:str_stats_pq
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_pq_yes
    add x1, x1, :lo12:str_pq_yes
    // cmp dword [rbx + BS_USED_PQ], 0
    ldr w14, [x19, #3972]
    cbnz w14, print_stats_stdout.p_pq
    adrp x1, str_pq_no
    add x1, x1, :lo12:str_pq_no
print_stats_stdout.p_pq:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_x509
    add x1, x1, :lo12:str_stats_x509
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_x509_ok
    add x1, x1, :lo12:str_x509_ok
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbnz w14, print_stats_stdout.p_x509
    adrp x1, str_x509_skip
    add x1, x1, :lo12:str_x509_skip
print_stats_stdout.p_x509:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_elf
    add x1, x1, :lo12:str_stats_elf
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x19, #1640]    // mov rsi, [rbx + BS_ELF_SIZE]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_bytes
    add x1, x1, :lo12:str_stats_bytes
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_boot
    add x1, x1, :lo12:str_stats_boot
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x19, #1624]    // mov rsi, [rbx + BS_BOOT_US]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_us
    add x1, x1, :lo12:str_stats_us
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_load
    add x1, x1, :lo12:str_stats_load
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x19, #1632]    // mov rsi, [rbx + BS_LOAD_US]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_us
    add x1, x1, :lo12:str_stats_us
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_rss
    add x1, x1, :lo12:str_stats_rss
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x19, #1648]    // mov rsi, [rbx + BS_RSS_KB]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_kb
    add x1, x1, :lo12:str_stats_kb
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_nodes
    add x1, x1, :lo12:str_stats_nodes
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr w1, [x19, #32]    // mov esi, [rbx + BS_DOC + DOC_NODE_COUNT]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_ncnt
    add x1, x1, :lo12:str_stats_ncnt
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_ttf
    add x1, x1, :lo12:str_stats_ttf
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_ttf_yes
    add x1, x1, :lo12:str_ttf_yes
    // cmp dword [rbx + BS_TTF_ACTIVE], 0
    ldr w14, [x19, #3816]
    cbnz w14, print_stats_stdout.p_ttf
    adrp x1, str_ttf_no
    add x1, x1, :lo12:str_ttf_no
print_stats_stdout.p_ttf:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_thr
    add x1, x1, :lo12:str_stats_thr
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    ldr w1, [x19, #3968]    // mov esi, [rbx + BS_THREAD_COUNT]
    call print_u64
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_thr_sfx
    add x1, x1, :lo12:str_thr_sfx
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_sbx
    add x1, x1, :lo12:str_stats_sbx
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_sbx_yes
    add x1, x1, :lo12:str_sbx_yes
    // cmp dword [rbx + BS_SANDBOX_ACTIVE], 0
    ldr w14, [x19, #3812]
    cbnz w14, print_stats_stdout.p_sbx
    adrp x1, str_sbx_no
    add x1, x1, :lo12:str_sbx_no
print_stats_stdout.p_sbx:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_iso
    add x1, x1, :lo12:str_stats_iso
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_iso_yes
    add x1, x1, :lo12:str_iso_yes
    // cmp dword [rbx + BS_ISOLATION_ACTIVE], 0
    ldr w14, [x19, #3976]
    cbnz w14, print_stats_stdout.p_iso
    adrp x1, str_iso_no
    add x1, x1, :lo12:str_iso_no
print_stats_stdout.p_iso:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_br
    add x1, x1, :lo12:str_stats_br
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_br_yes
    add x1, x1, :lo12:str_br_yes
    // cmp dword [rbx + BS_USED_BR], 0
    ldr w14, [x19, #4008]
    cbnz w14, print_stats_stdout.p_br
    adrp x1, str_br_no
    add x1, x1, :lo12:str_br_no
print_stats_stdout.p_br:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_cache
    add x1, x1, :lo12:str_stats_cache
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_cache_yes
    add x1, x1, :lo12:str_cache_yes
    // cmp dword [rbx + BS_FROM_CACHE], 0
    ldr w14, [x19, #4012]
    cbnz w14, print_stats_stdout.p_cache
    adrp x1, str_cache_no
    add x1, x1, :lo12:str_cache_no
print_stats_stdout.p_cache:
    call print_cstr

    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_stats_alsa
    add x1, x1, :lo12:str_stats_alsa
    call print_cstr
    mov w0, #1    // mov edi, STDOUT_FD
    adrp x1, str_alsa_yes
    add x1, x1, :lo12:str_alsa_yes
    // cmp dword [rbx + BS_ALSA_ACTIVE], 0
    ldr w14, [x19, #4016]
    cbnz w14, print_stats_stdout.p_alsa
    adrp x1, str_alsa_no
    add x1, x1, :lo12:str_alsa_no
print_stats_stdout.p_alsa:
    call print_cstr

    ldr x19, [x28], #8
    return
