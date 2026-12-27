; src/main.asm - Assemblium v0.3 Entry Point, CLI, --mcp, assemblium://about,
;                Multi-Tab Chrome, F12 DevTools, 60 FPS rAF Loop & H2 Multiplexing
; Pure x86-64 Linux Assembly (authored directly in NASM, zero libc)

%include "syscall.inc"
%include "abi.inc"

extern sys_openat, sys_close, sys_write_all, sys_exit
extern sys_now_us, sys_get_rss_kb, sys_get_self_size, sys_stat
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len, str_cmp, str_ncmp, str_casecmp, str_eq_ci
extern u64_to_dec, dec_to_i64, url_parse, url_resolve, url_encode
extern print_str, print_cstr, print_u64

extern g_tls_insecure
extern http_fetch, http_fetch_batch_same_origin, http_response_free
extern dom_init, dom_reset, dom_free, html_parse, dom_get_attr
extern css_apply_document, css_parse_external_sheet
extern js_vm_init, js_vm_free, js_run_scripts, js_trigger_click, js_vm_get_jit_used
extern js_has_raf, js_tick_timers, js_dispatch_key
extern js_jit_bench
extern cli_render_markdown, cli_render_text, cli_render_links
extern png_decode, png_encode, jpeg_decode
extern canvas_reset_all
extern fb_init, fb_resize, fb_free
extern layout_init, layout_free, layout_build, layout_paint, layout_hit_test
extern devtools_handle_click, devtools_handle_key
extern x11_connect, x11_set_title, x11_present, x11_poll_event, x11_close
extern cdp_init, cdp_close, cdp_serve_once
extern mcp_serve_loop

%define SUBRES_MAX              16

section .rodata
str_version:
    db "Assemblium 0.3.0 (Linux x86-64, pure NASM assembly, 0 shared libraries)", 10, 0
str_usage:
    db "Usage: assemblium [OPTIONS] [URL]", 10
    db "Options:", 10
    db "  --version                     Print version and exit", 10
    db "  --help                        Show this help message", 10
    db "  --headless                    Run without X11 GUI", 10
    db "  --markdown                    Output page as Markdown (headless)", 10
    db "  --text                        Output page as plain text (headless)", 10
    db "  --links                       Output extracted links (headless)", 10
    db "  --stats                       Output fetch/TLS/HTTP2/memory telemetry", 10
    db "  --screenshot <file.png>       Render software framebuffer to PNG", 10
    db "  --width <px>                  Viewport width (default 1280)", 10
    db "  --height <px>                 Viewport height (default 800)", 10
    db "  --insecure                    Disable X.509 cert verification (opt-in)", 10
    db "  --js-bench                    Benchmark pure-ASM JS interpreter vs x86-64 JIT", 10
    db "  --devtools                    Open GUI with F12 DevTools drawer active", 10
    db "  --mcp                         Run stdio Model Context Protocol (MCP) server", 10
    db "  --remote-debugging-port=<N>   Start CDP WebSocket server on 127.0.0.1:N", 10, 0

opt_version:    db "--version", 0
opt_help:       db "--help", 0
opt_headless:   db "--headless", 0
opt_markdown:   db "--markdown", 0
opt_text:       db "--text", 0
opt_links:      db "--links", 0
opt_stats:      db "--stats", 0
opt_screenshot: db "--screenshot", 0
opt_width:      db "--width", 0
opt_height:     db "--height", 0
opt_insecure:   db "--insecure", 0
opt_js_bench:   db "--js-bench", 0
opt_devtools:   db "--devtools", 0
opt_mcp:        db "--mcp", 0
opt_cdp_eq:     db "--remote-debugging-port=", 0
opt_cdp:        db "--remote-debugging-port", 0

str_err_fetch:  db "assemblium: failed to fetch URL (TLS/X.509 or network error)", 10, 0
str_err_x11:    db "assemblium: failed to connect to X11 display (use --headless for CLI)", 10, 0
str_err_cdp:    db "assemblium: failed to bind CDP port on 127.0.0.1", 10, 0
str_err_png:    db "assemblium: failed to write screenshot PNG", 10, 0
str_cdp_ready:  db "DevTools listening on ws://127.0.0.1:", 0
str_cdp_tail:   db "/devtools/page/1", 10, 0

str_bench_hdr:  db "=== Assemblium Pure-ASM x86-64 JS JIT Benchmark ===", 10, 0
str_bench_int:  db "Interpreter (ASM): ", 0
str_bench_jit:  db "Native JIT (W^X):  ", 0
str_bench_us:   db " us  (result=", 0
str_bench_end:  db ")", 10, 0
str_bench_spd:  db "Speedup:           ", 0
str_bench_x:    db "x  (bit-identical: ", 0
str_bench_eq:   db "YES)", 10, 0
str_bench_neq:  db "NO)", 10, 0

str_stats_url:  db "URL:      ", 0
str_stats_st:   db "Status:   ", 0
str_stats_proto:db "Protocol: ", 0
str_proto_h2:   db "HTTP/2 (h2 multiplexed)", 10, 0
str_proto_h1:   db "HTTP/1.1", 10, 0
str_stats_tls:  db "TLS 1.3:  ", 0
str_stats_yes:  db "yes (pure ASM X25519 + ChaCha20-Poly1305)", 10, 0
str_stats_no:   db "no", 10, 0
str_stats_x509: db "X.509:    ", 0
str_x509_ok:    db "verified (host CA store, fail-closed)", 10, 0
str_x509_skip:  db "unverified (--insecure or non-HTTPS)", 10, 0
str_stats_elf:  db "ELF Size: ", 0
str_stats_bytes:db " bytes", 10, 0
str_stats_boot: db "Boot:     ", 0
str_stats_load: db "Load:     ", 0
str_stats_us:   db " us", 10, 0
str_stats_rss:  db "Peak RSS: ", 0
str_stats_kb:   db " KB", 10, 0
str_stats_nodes:db "DOM:      ", 0
str_stats_ncnt: db " nodes", 10, 0
str_nl:         db 10, 0

attr_href:      db "href"
attr_src:       db "src"
attr_rel:       db "rel"
attr_action:    db "action"
attr_method:    db "method"
attr_name:      db "name"
attr_type:      db "type"
attr_value:     db "value"
str_stylesheet: db "stylesheet"
str_submit:     db "submit"
str_post:       db "post"
str_https_pre:  db "https://"
str_file_pre:   db "file://"
str_about_url:  db "assemblium://about", 0
str_console_wel:db "Assemblium v0.3 JS Console (ASM Interpreter + W^X x86-64 JIT + WASM)", 10, 0
str_err_html_1: db "<html><body style='background:#fff;color:#1f2328;padding:32px'><h1>Connection / TLS Error</h1><p>Assemblium could not load: <b>", 0
str_err_html_2: db "</b></p><p>Possible cause: TLS X.509 certificate verification failed (fail-closed), DNS error, or network unreachable.</p></body></html>", 0

; Built-in assemblium://about page template (split for dynamic ELF size & CPUID SIMD)
about_html_p1:
    db "<!DOCTYPE html><html><head><title>assemblium://about</title><style>"
    db "body{background-color:#0d1117;color:#e6edf3;margin:18px;padding:12px;}"
    db ".hero{background-color:#161b22;border-color:#30363d;border-radius:12px;padding:20px;margin-bottom:14px;}"
    db ".row{display:flex;flex-direction:row;gap:14px;margin-bottom:14px;}"
    db ".card{background-color:#161b22;border-color:#30363d;border-radius:10px;padding:14px;flex-grow:1;}"
    db ".pill{background-color:#1f6feb;color:#ffffff;padding:6px;border-radius:6px;font-weight:bold;}"
    db ".ok{color:#7ee787;font-weight:bold;}"
    db ".dim{color:#8b949e;}"
    db "a{color:#58a6ff;}"
    db "</style></head><body>"
    db "<div class='hero'><center>"
    db "<h1>Assemblium v0.3</h1>"
    db "<p class='dim'>Pure x86-64 NASM Assembly Web Browser &mdash; Zero C/Rust, Zero libc, Zero Shared Libraries</p>"
    db "<p class='ok'>Static ELF: ", 0
about_html_p2:
    db " KB (", 0
about_html_p3:
    db " bytes) &middot; 0 Shared Libraries &middot; CPU SIMD: ", 0
about_html_simd_avx2: db "SSE2 + AVX2", 0
about_html_simd_sse2: db "SSE2", 0
about_html_p4:
    db "</p></center></div>"
    db "<div class='row'>"
    db "<div class='card'><h2>Networking &amp; Security</h2>"
    db "<p><span class='ok'>TLS 1.3:</span> X25519 + SSE2 ChaCha20-Poly1305 + SHA-256/384</p>"
    db "<p><span class='ok'>X.509:</span> Fail-closed ECDSA P-256/P-384 &amp; RSA PKCS1/PSS</p>"
    db "<p><span class='ok'>HTTP/2:</span> RFC 7540 multiplexing + RFC 7541 HPACK &amp; Huffman</p>"
    db "<p><span class='ok'>Automation:</span> MCP stdio (--mcp) &amp; CDP WebSocket</p>"
    db "</div>"
    db "<div class='card'><h2>Runtime &amp; Rendering</h2>"
    db "<p><span class='ok'>JS Engine:</span> Pure-ASM JS + W^X x86-64 Baseline JIT (PROT_RX)</p>"
    db "<p><span class='ok'>WebAssembly:</span> Pure-ASM wasm32 MVP runtime (i32/i64/f64/mem)</p>"
    db "<p><span class='ok'>Media &amp; UI:</span> PNG + Baseline JPEG + HTML5 Canvas 2D + Flexbox</p>"
    db "<p><span class='ok'>DevTools:</span> Press F12 for Elements, Network, Console &amp; JIT Disasm</p>"
    db "</div></div>"
    db "<div class='row'>"
    db "<div class='card'><h2>Live Verified HTTPS / HTTP/2 Sites</h2>"
    db "<p><a href='https://www.google.com/?hl=en'>Google Search (TLS 1.3 + X.509 + HTTP/2 + PNG)</a></p>"
    db "<p><a href='https://news.ycombinator.com/'>Hacker News (External CSS + Horizontal Table)</a></p>"
    db "<p><a href='https://en.wikipedia.org/wiki/X86-64'>Wikipedia: x86-64 (Inline JPEG + PNG + Latin-1)</a></p>"
    db "<p><a href='https://example.com/'>Example.com (496 KB RSS Smoke Check)</a></p>"
    db "</div>"
    db "<div class='card'><h2>Built-In Pure-ASM Demos</h2>"
    db "<p><a href='file://demo/raycaster.html'>3D Wolfenstein Raycaster (Canvas 2D + W^X x86-64 JIT)</a></p>"
    db "<p><a href='file://demo/wasm_demo.html'>WebAssembly Mandelbrot (Pure-ASM wasm32 on Canvas)</a></p>"
    db "<p><a href='file://demo/interactive.html'>Interactive JS + Flexbox + JIT Benchmark Showcase</a></p>"
    db "<p class='dim'>Shortcuts: Ctrl+T new tab &middot; Ctrl+L URL bar &middot; F12 DevTools</p>"
    db "</div></div></body></html>", 0

section .bss
align 16
g_state:        resb BS_SIZE
g_tabs:         resb (MAX_TABS * TAB_SIZE)
g_envp:         resq 1
g_opt_headless: resd 1
g_opt_markdown: resd 1
g_opt_text:     resd 1
g_opt_links:    resd 1
g_opt_stats:    resd 1
g_opt_width:    resd 1
g_opt_height:   resd 1
g_opt_cdp_port: resd 1
g_opt_devtools: resd 1
g_opt_mcp:      resd 1
g_opt_shot:     resq 1
g_opt_url:      resq 1

; Scratch arrays for subresource loading
g_sub_resps:    resb (SUBRES_MAX * RESP_SIZE)
g_sub_urls:     resb (SUBRES_MAX * URL_MAX_LEN)
g_sub_nodes:    resd SUBRES_MAX
g_sub_kinds:    resd SUBRES_MAX
g_sub_url_lens: resd SUBRES_MAX
g_sub_ptrs:     resq SUBRES_MAX
g_sub_plens:    resd SUBRES_MAX
g_sub_rptrs:    resq SUBRES_MAX
g_sub_map:      resd SUBRES_MAX

section .text

global _start
global browser_navigate
global browser_submit_form

; ============================================================================
; _start - Linux ELF entry point
; ============================================================================
_start:
    xor ebp, ebp
    mov r12, [rsp]
    lea r13, [rsp + 8]
    lea r14, [r13 + r12*8 + 8]
    and rsp, ~15

    call sys_now_us
    mov [rel g_state + BS_BOOT_START_US], rax
    mov [rel g_envp], r14

    mov dword [rel g_opt_width], ASSEMBLIUM_DEFAULT_W
    mov dword [rel g_opt_height], ASSEMBLIUM_DEFAULT_H
    mov dword [rel g_opt_cdp_port], 0
    mov dword [rel g_state + BS_FOCUSED_NODE], -1
    mov dword [rel g_state + BS_HOVER_NODE], -1
    mov dword [rel g_state + BS_HIST_POS], -1
    mov dword [rel g_state + BS_CDP + CDP_LISTEN_FD], -1
    mov dword [rel g_state + BS_CDP + CDP_CLIENT_FD], -1
    mov dword [rel g_state + BS_TAB_COUNT], 1
    mov dword [rel g_state + BS_ACTIVE_TAB], 0
    lea rax, [rel g_tabs]
    mov [rel g_state + BS_TABS_PTR], rax

    mov rbx, 1
.arg_loop:
    cmp rbx, r12
    jae .args_done
    mov r15, [r13 + rbx*8]

    mov rdi, r15
    lea rsi, [rel opt_version]
    call str_cmp
    test rax, rax
    jnz .chk_help
    mov edi, STDOUT_FD
    lea rsi, [rel str_version]
    call print_cstr
    xor edi, edi
    call sys_exit

.chk_help:
    mov rdi, r15
    lea rsi, [rel opt_help]
    call str_cmp
    test rax, rax
    jnz .chk_js_bench
    mov edi, STDOUT_FD
    lea rsi, [rel str_usage]
    call print_cstr
    xor edi, edi
    call sys_exit

.chk_js_bench:
    mov rdi, r15
    lea rsi, [rel opt_js_bench]
    call str_cmp
    test rax, rax
    jnz .chk_mcp
    call run_cli_js_bench
    xor edi, edi
    call sys_exit

.chk_mcp:
    mov rdi, r15
    lea rsi, [rel opt_mcp]
    call str_cmp
    test rax, rax
    jnz .chk_insecure
    mov dword [rel g_opt_mcp], 1
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_insecure:
    mov rdi, r15
    lea rsi, [rel opt_insecure]
    call str_cmp
    test rax, rax
    jnz .chk_devtools
    mov dword [rel g_tls_insecure], 1
    jmp .arg_next

.chk_devtools:
    mov rdi, r15
    lea rsi, [rel opt_devtools]
    call str_cmp
    test rax, rax
    jnz .chk_headless
    mov dword [rel g_opt_devtools], 1
    jmp .arg_next

.chk_headless:
    mov rdi, r15
    lea rsi, [rel opt_headless]
    call str_cmp
    test rax, rax
    jnz .chk_markdown
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_markdown:
    mov rdi, r15
    lea rsi, [rel opt_markdown]
    call str_cmp
    test rax, rax
    jnz .chk_text
    mov dword [rel g_opt_markdown], 1
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_text:
    mov rdi, r15
    lea rsi, [rel opt_text]
    call str_cmp
    test rax, rax
    jnz .chk_links
    mov dword [rel g_opt_text], 1
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_links:
    mov rdi, r15
    lea rsi, [rel opt_links]
    call str_cmp
    test rax, rax
    jnz .chk_stats
    mov dword [rel g_opt_links], 1
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_stats:
    mov rdi, r15
    lea rsi, [rel opt_stats]
    call str_cmp
    test rax, rax
    jnz .chk_screenshot
    mov dword [rel g_opt_stats], 1
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_screenshot:
    mov rdi, r15
    lea rsi, [rel opt_screenshot]
    call str_cmp
    test rax, rax
    jnz .chk_width
    inc rbx
    cmp rbx, r12
    jae .args_done
    mov rax, [r13 + rbx*8]
    mov [rel g_opt_shot], rax
    mov dword [rel g_opt_headless], 1
    jmp .arg_next

.chk_width:
    mov rdi, r15
    lea rsi, [rel opt_width]
    call str_cmp
    test rax, rax
    jnz .chk_height
    inc rbx
    cmp rbx, r12
    jae .args_done
    mov rdi, [r13 + rbx*8]
    call str_len
    mov rsi, rax
    mov rdi, [r13 + rbx*8]
    sub rsp, 16
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    add rsp, 16
    cmp eax, 320
    jl .arg_next
    cmp eax, 3840
    jg .arg_next
    mov [rel g_opt_width], eax
    jmp .arg_next

.chk_height:
    mov rdi, r15
    lea rsi, [rel opt_height]
    call str_cmp
    test rax, rax
    jnz .chk_cdp_eq
    inc rbx
    cmp rbx, r12
    jae .args_done
    mov rdi, [r13 + rbx*8]
    call str_len
    mov rsi, rax
    mov rdi, [r13 + rbx*8]
    sub rsp, 16
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    add rsp, 16
    cmp eax, 240
    jl .arg_next
    cmp eax, 2160
    jg .arg_next
    mov [rel g_opt_height], eax
    jmp .arg_next

.chk_cdp_eq:
    mov rdi, r15
    lea rsi, [rel opt_cdp_eq]
    mov edx, 24
    call str_ncmp
    test rax, rax
    jnz .chk_cdp
    lea rdi, [r15 + 24]
    call str_len
    mov rsi, rax
    lea rdi, [r15 + 24]
    sub rsp, 16
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    add rsp, 16
    mov [rel g_opt_cdp_port], eax
    jmp .arg_next

.chk_cdp:
    mov rdi, r15
    lea rsi, [rel opt_cdp]
    call str_cmp
    test rax, rax
    jnz .chk_url
    inc rbx
    cmp rbx, r12
    jae .args_done
    mov rdi, [r13 + rbx*8]
    call str_len
    mov rsi, rax
    mov rdi, [r13 + rbx*8]
    sub rsp, 16
    mov rdx, rsp
    call dec_to_i64
    mov eax, [rsp]
    add rsp, 16
    mov [rel g_opt_cdp_port], eax
    jmp .arg_next

.chk_url:
    cmp byte [r15], '-'
    je .arg_next
    mov [rel g_opt_url], r15

.arg_next:
    inc rbx
    jmp .arg_loop

.args_done:
    lea rdi, [rel g_state + BS_DOC]
    call dom_init
    test rax, rax
    js .fatal_exit

    lea rdi, [rel g_state + BS_LAYOUT]
    call layout_init
    test rax, rax
    js .fatal_exit

    lea rdi, [rel g_state + BS_FB]
    mov esi, [rel g_opt_width]
    mov edx, [rel g_opt_height]
    call fb_init
    test rax, rax
    js .fatal_exit

    mov rdi, HISTORY_MAX * URL_MAX_LEN
    call mem_alloc_pages
    mov [rel g_state + BS_HIST_BUF], rax

    mov rdi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_alloc_pages
    mov [rel g_state + BS_NETLOG_PTR], rax
    mov dword [rel g_state + BS_NETLOG_COUNT], 0

    mov rdi, 16384
    call mem_alloc_pages
    mov [rel g_state + BS_CONSOLE_LOG_PTR], rax
    test rax, rax
    jz .skip_cwel
    lea rdi, [rel str_console_wel]
    call str_len
    mov [rel g_state + BS_CONSOLE_LOG_LEN], eax
    mov rdi, [rel g_state + BS_CONSOLE_LOG_PTR]
    lea rsi, [rel str_console_wel]
    mov edx, eax
    call mem_copy
.skip_cwel:

    mov dword [rel g_tabs + TAB_ACTIVE], 1

    call sys_get_self_size
    mov [rel g_state + BS_ELF_SIZE], rax
    call sys_now_us
    sub rax, [rel g_state + BS_BOOT_START_US]
    mov [rel g_state + BS_BOOT_US], rax

    mov eax, [rel g_opt_headless]
    mov [rel g_state + BS_HEADLESS], eax
    xor eax, 1
    mov [rel g_state + BS_DRAW_CHROME], eax
    mov eax, [rel g_opt_devtools]
    mov [rel g_state + BS_DEVTOOLS_OPEN], eax

    ; --mcp stdio server mode!
    cmp dword [rel g_opt_mcp], 0
    je .not_mcp
    lea rdi, [rel g_state]
    call mcp_serve_loop
    xor edi, edi
    call sys_exit
.not_mcp:

    ; Initialize CDP server if requested
    mov esi, [rel g_opt_cdp_port]
    test esi, esi
    jz .after_cdp_init
    lea rdi, [rel g_state + BS_CDP]
    call cdp_init
    test rax, rax
    js .cdp_err
    mov edi, STDERR_FD
    lea rsi, [rel str_cdp_ready]
    call print_cstr
    mov edi, STDERR_FD
    mov esi, [rel g_opt_cdp_port]
    call print_u64
    mov edi, STDERR_FD
    lea rsi, [rel str_cdp_tail]
    call print_cstr
.after_cdp_init:

    ; Determine initial URL (default = assemblium://about!)
    mov rdi, [rel g_opt_url]
    test rdi, rdi
    jnz .have_url
    cmp dword [rel g_opt_headless], 0
    je .use_default_url
    cmp dword [rel g_opt_cdp_port], 0
    jne .run_headless_cdp
.use_default_url:
    lea rdi, [rel str_about_url]
    mov [rel g_opt_url], rdi
.have_url:
    sub rsp, URL_MAX_LEN
    mov rsi, rsp
    call normalize_input_url
    lea rdi, [rel g_state]
    mov rsi, rsp
    mov rdx, rax
    call browser_navigate
    add rsp, URL_MAX_LEN
    test rax, rax
    jns .nav_ok
    cmp dword [rel g_opt_headless], 0
    je .nav_ok
    cmp dword [rel g_opt_cdp_port], 0
    jne .nav_ok
    mov edi, STDERR_FD
    lea rsi, [rel str_err_fetch]
    call print_cstr
    mov edi, 1
    call sys_exit

.nav_ok:
    call sys_get_rss_kb
    mov [rel g_state + BS_RSS_KB], rax

    cmp dword [rel g_opt_headless], 0
    je .run_gui

    cmp dword [rel g_opt_markdown], 0
    je .chk_out_text
    lea rdi, [rel g_state + BS_DOC]
    mov esi, STDOUT_FD
    call cli_render_markdown
.chk_out_text:
    cmp dword [rel g_opt_text], 0
    je .chk_out_links
    lea rdi, [rel g_state + BS_DOC]
    mov esi, STDOUT_FD
    call cli_render_text
.chk_out_links:
    cmp dword [rel g_opt_links], 0
    je .chk_out_stats
    lea rdi, [rel g_state + BS_DOC]
    mov esi, STDOUT_FD
    call cli_render_links
.chk_out_stats:
    cmp dword [rel g_opt_stats], 0
    je .chk_out_shot
    call print_stats_stdout
.chk_out_shot:
    mov rdi, [rel g_opt_shot]
    test rdi, rdi
    jz .chk_headless_cdp
    call save_screenshot_png
    test rax, rax
    jns .chk_headless_cdp
    mov edi, STDERR_FD
    lea rsi, [rel str_err_png]
    call print_cstr
    mov edi, 1
    call sys_exit

.chk_headless_cdp:
    cmp dword [rel g_opt_cdp_port], 0
    jne .run_headless_cdp
    xor edi, edi
    call sys_exit

.run_headless_cdp:
    lea rdi, [rel g_state + BS_CDP]
    lea rsi, [rel g_state]
    mov edx, 100
    call cdp_serve_once
    jmp .run_headless_cdp

; ============================================================================
; Interactive Raw X11 GUI Mode (Multi-Tab + F12 DevTools + 60 FPS rAF Loop)
; ============================================================================
.run_gui:
    lea rdi, [rel g_state + BS_X11]
    mov esi, [rel g_opt_width]
    mov edx, [rel g_opt_height]
    mov rcx, [rel g_envp]
    call x11_connect
    test rax, rax
    js .x11_err

    call gui_update_title
    lea rdi, [rel g_state]
    call tab_sync_active_meta
    mov dword [rel g_state + BS_NEEDS_REPAINT], 1

.gui_loop:
    ; Tick JS requestAnimationFrame / setTimeout timers
    lea rdi, [rel g_state + BS_DOC]
    call js_has_raf
    test rax, rax
    jz .gui_chk_paint
    call sys_now_us
    xor edx, edx
    mov rcx, 1000
    div rcx                     ; now_ms
    mov rsi, rax
    lea rdi, [rel g_state + BS_DOC]
    call js_tick_timers
    test rax, rax
    jz .gui_chk_paint
    lea rdi, [rel g_state + BS_DOC]
    call js_vm_get_jit_used
    mov [rel g_state + BS_JIT_USED], eax
    cmp dword [rel g_state + BS_DOC + DOC_DIRTY], 0
    je .raf_paint_only
    lea rdi, [rel g_state + BS_DOC]
    call css_apply_document
    mov dword [rel g_state + BS_DOC + DOC_DIRTY], 0
    lea rdi, [rel g_state]
    call layout_build
.raf_paint_only:
    mov dword [rel g_state + BS_NEEDS_REPAINT], 1

.gui_chk_paint:
    cmp dword [rel g_state + BS_NEEDS_REPAINT], 0
    je .gui_poll
    call sys_get_rss_kb
    mov [rel g_state + BS_RSS_KB], rax
    lea rdi, [rel g_state + BS_DOC]
    call js_vm_get_jit_used
    mov [rel g_state + BS_JIT_USED], eax
    lea rdi, [rel g_state]
    call tab_sync_active_meta
    lea rdi, [rel g_state]
    mov esi, 1
    call layout_paint
    lea rdi, [rel g_state + BS_X11]
    lea rsi, [rel g_state + BS_FB]
    call x11_present
    mov dword [rel g_state + BS_NEEDS_REPAINT], 0

.gui_poll:
    ; Use 14ms poll timeout (~60 FPS) when rAF/timer is active, else 50ms
    lea rdi, [rel g_state + BS_DOC]
    call js_has_raf
    mov edx, 50
    test rax, rax
    jz .poll_fd
    mov edx, 14
.poll_fd:
    mov esi, [rel g_state + BS_CDP + CDP_CLIENT_FD]
    cmp esi, 0
    jge .have_extra_fd
    mov esi, [rel g_state + BS_CDP + CDP_LISTEN_FD]
.have_extra_fd:
    sub rsp, EV_SIZE
    lea rdi, [rel g_state + BS_X11]
    mov rcx, rsp
    call x11_poll_event
    cmp rax, 0
    jl .gui_quit_pop
    je .gui_timeout_pop
    cmp rax, 2
    je .gui_cdp_pop

    mov rdi, rsp
    call gui_handle_event
    add rsp, EV_SIZE
    test rax, rax
    jnz .gui_quit
    jmp .gui_loop

.gui_cdp_pop:
    add rsp, EV_SIZE
    lea rdi, [rel g_state + BS_CDP]
    lea rsi, [rel g_state]
    xor edx, edx
    call cdp_serve_once
    jmp .gui_loop

.gui_timeout_pop:
    add rsp, EV_SIZE
    cmp dword [rel g_state + BS_CDP + CDP_LISTEN_FD], 0
    jl .gui_loop
    lea rdi, [rel g_state + BS_CDP]
    lea rsi, [rel g_state]
    xor edx, edx
    call cdp_serve_once
    jmp .gui_loop

.gui_quit_pop:
    add rsp, EV_SIZE
.gui_quit:
    lea rdi, [rel g_state + BS_X11]
    call x11_close
    cmp dword [rel g_state + BS_CDP + CDP_LISTEN_FD], 0
    jl .clean_exit
    lea rdi, [rel g_state + BS_CDP]
    call cdp_close
.clean_exit:
    xor edi, edi
    call sys_exit

.cdp_err:
    mov edi, STDERR_FD
    lea rsi, [rel str_err_cdp]
    call print_cstr
    mov edi, 1
    call sys_exit

.x11_err:
    mov edi, STDERR_FD
    lea rsi, [rel str_err_x11]
    call print_cstr
    mov edi, 1
    call sys_exit

.fatal_exit:
    mov edi, 1
    call sys_exit

; ============================================================================
; detect_cpu_avx2() -> eax = 1 if AVX2 supported via CPUID, else 0
; ============================================================================
detect_cpu_avx2:
    push rbx
    xor eax, eax
    cpuid
    cmp eax, 7
    jb .no_avx2
    mov eax, 7
    xor ecx, ecx
    cpuid
    bt ebx, 5                   ; AVX2 = leaf 7 EBX bit 5
    setc al
    movzx eax, al
    pop rbx
    ret
.no_avx2:
    xor eax, eax
    pop rbx
    ret

; ============================================================================
; build_about_html(rdi=out_buf) -> rax = length
; Generates the live assemblium://about HTML page with ELF size & CPUID SIMD.
; ============================================================================
build_about_html:
    push rbx
    push r12
    push r13
    mov rbx, rdi                ; cursor
    mov r12, rdi                ; start

    ; Helper macro-like appends using str_len + mem_copy
    lea rdi, [rel about_html_p1]
    call str_len
    mov r13, rax
    mov rdi, rbx
    lea rsi, [rel about_html_p1]
    mov rdx, r13
    call mem_copy
    add rbx, r13

    ; ELF size in KB
    mov rdi, [rel g_state + BS_ELF_SIZE]
    shr rdi, 10
    mov rsi, rbx
    call u64_to_dec
    add rbx, rax

    lea rdi, [rel about_html_p2]
    call str_len
    mov r13, rax
    mov rdi, rbx
    lea rsi, [rel about_html_p2]
    mov rdx, r13
    call mem_copy
    add rbx, r13

    ; ELF size in bytes
    mov rdi, [rel g_state + BS_ELF_SIZE]
    mov rsi, rbx
    call u64_to_dec
    add rbx, rax

    lea rdi, [rel about_html_p3]
    call str_len
    mov r13, rax
    mov rdi, rbx
    lea rsi, [rel about_html_p3]
    mov rdx, r13
    call mem_copy
    add rbx, r13

    ; CPUID SIMD string
    call detect_cpu_avx2
    lea rsi, [rel about_html_simd_sse2]
    test eax, eax
    jz .copy_simd
    lea rsi, [rel about_html_simd_avx2]
.copy_simd:
    push rsi
    mov rdi, rsi
    call str_len
    mov r13, rax
    pop rsi
    mov rdi, rbx
    mov rdx, r13
    call mem_copy
    add rbx, r13

    lea rdi, [rel about_html_p4]
    call str_len
    mov r13, rax
    mov rdi, rbx
    lea rsi, [rel about_html_p4]
    mov rdx, r13
    call mem_copy
    add rbx, r13

    mov byte [rbx], 0
    mov rax, rbx
    sub rax, r12
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; run_cli_js_bench()
; ============================================================================
run_cli_js_bench:
    sub rsp, 48
    lea rdi, [rsp]
    lea rsi, [rsp + 8]
    lea rdx, [rsp + 16]
    lea rcx, [rsp + 24]
    call js_jit_bench

    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_hdr]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_int]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rsp]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_us]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rsp + 16]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_end]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_jit]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rsp + 8]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_us]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rsp + 24]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_end]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_spd]
    call print_cstr
    mov rax, [rsp]
    mov rcx, [rsp + 8]
    test rcx, rcx
    jnz .div_spd
    mov ecx, 1
.div_spd:
    xor edx, edx
    div rcx
    mov edi, STDOUT_FD
    mov rsi, rax
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_bench_x]
    call print_cstr
    mov rax, [rsp + 16]
    cmp rax, [rsp + 24]
    jne .neq
    lea rsi, [rel str_bench_eq]
    jmp .p_eq
.neq:
    lea rsi, [rel str_bench_neq]
.p_eq:
    mov edi, STDOUT_FD
    call print_cstr

    add rsp, 48
    ret

; ============================================================================
; netlog_record(rdi=state_ptr, rsi=url_ptr, rdx=url_len, rcx=resp_ptr)
; ============================================================================
netlog_record:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rcx
    mov r8, [rbx + BS_NETLOG_PTR]
    test r8, r8
    jz .done
    mov eax, [rbx + BS_NETLOG_COUNT]
    cmp eax, NETLOG_MAX
    jae .done
    inc dword [rbx + BS_NETLOG_COUNT]
    shl rax, 7
    lea r13, [r8 + rax]

    mov eax, [r12 + RESP_STATUS]
    mov [r13 + NLOG_STATUS], eax
    mov eax, [r12 + RESP_USED_H2]
    cmp dword [r12 + RESP_USED_TLS], 0
    jne .proto_set
    cmp rdx, 7
    jb .proto_set
    cmp dword [rsi], "file"
    jne .proto_set
    mov eax, 2
.proto_set:
    mov [r13 + NLOG_USED_H2], eax
    mov eax, [r12 + RESP_CERT_VERIFIED]
    mov [r13 + NLOG_CERT_OK], eax
    mov eax, [r12 + RESP_DNS_US]
    mov [r13 + NLOG_DNS_US], eax
    mov eax, [r12 + RESP_TLS_US]
    mov [r13 + NLOG_TLS_US], eax
    mov rax, [r12 + RESP_ELAPSED_US]
    mov [r13 + NLOG_TOTAL_US], eax
    mov rax, [r12 + RESP_RAW_WIRE_LEN]
    test rax, rax
    jnz .w_ok
    mov rax, [r12 + RESP_BODY_LEN]
.w_ok:
    mov [r13 + NLOG_WIRE_BYTES], eax
    mov rax, [r12 + RESP_BODY_LEN]
    mov [r13 + NLOG_BODY_BYTES], eax

    cmp rdx, 91
    jbe .ul_ok
    mov rdx, 91
.ul_ok:
    mov [r13 + NLOG_URL_LEN], edx
    lea rdi, [r13 + NLOG_URL]
    push rdx
    call mem_copy
    pop rdx
    mov byte [r13 + NLOG_URL + rdx], 0

.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; normalize_input_url(rdi=cstr, rsi=out_buf) -> rax = len
; ============================================================================
normalize_input_url:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    call str_len
    mov r13, rax
    xor ecx, ecx
.scan:
    lea rdx, [rcx + 3]
    cmp rdx, r13
    ja .no_scheme
    cmp byte [rbx + rcx], ':'
    jne .scan_next
    cmp word [rbx + rcx + 1], "//"
    je .copy_verbatim
.scan_next:
    inc rcx
    jmp .scan

.copy_verbatim:
    cmp r13, URL_MAX_LEN - 1
    jb .cv_ok
    mov r13, URL_MAX_LEN - 1
.cv_ok:
    mov rdi, r12
    mov rsi, rbx
    mov rdx, r13
    call mem_copy
    mov byte [r12 + r13], 0
    mov rax, r13
    jmp .done

.no_scheme:
    sub rsp, STAT_SIZE + 8
    mov rdi, rbx
    mov rsi, rsp
    call sys_stat
    add rsp, STAT_SIZE + 8
    test rax, rax
    jns .prepend_file
    mov rdi, r12
    lea rsi, [rel str_https_pre]
    mov edx, 8
    call mem_copy
    mov rcx, r13
    cmp rcx, URL_MAX_LEN - 9
    jb .h_ok
    mov rcx, URL_MAX_LEN - 9
.h_ok:
    lea rdi, [r12 + 8]
    mov rsi, rbx
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    add rcx, 8
    mov byte [r12 + rcx], 0
    mov rax, rcx
    jmp .done

.prepend_file:
    mov rdi, r12
    lea rsi, [rel str_file_pre]
    mov edx, 7
    call mem_copy
    mov rcx, r13
    cmp rcx, URL_MAX_LEN - 8
    jb .f_ok
    mov rcx, URL_MAX_LEN - 8
.f_ok:
    lea rdi, [r12 + 7]
    mov rsi, rbx
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    add rcx, 7
    mov byte [r12 + rcx], 0
    mov rax, rcx
.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; browser_navigate(rdi=state_ptr, rsi=url_ptr, rdx=url_len) -> rax
; ============================================================================
browser_navigate:
    push rbp
    mov rbp, rsp
    sub rsp, 16
    mov qword [rsp], 1
    mov ecx, HTTP_GET
    xor r8d, r8d
    xor r9d, r9d
    call browser_navigate_ex
    add rsp, 16
    pop rbp
    ret

browser_navigate_ex:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rax, [rsp + 48]         ; push_history
    sub rsp, RESP_SIZE + 32
    mov [rsp + RESP_SIZE], rax
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx

    mov r14, r13
    cmp r14, URL_MAX_LEN - 1
    jb .u_ok
    mov r14, URL_MAX_LEN - 1
.u_ok:
    lea rdi, [rbx + BS_URL_BUF]
    mov rsi, r12
    mov rdx, r14
    call mem_copy
    mov byte [rbx + BS_URL_BUF + r14], 0
    mov [rbx + BS_URL_LEN], r14d
    mov dword [rbx + BS_NETLOG_COUNT], 0

    ; Built-in assemblium://about handler!
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel str_about_url]
    mov ecx, 18
    call str_eq_ci
    test eax, eax
    jnz .serve_about

    ; Fetch via HTTP/1.1, HTTP/2, or file://
    mov rdi, r12
    mov rsi, r13
    mov edx, ecx
    mov rcx, r8
    mov r8, r9
    mov r9, rsp
    call http_fetch
    test rax, rax
    jns .fetch_ok

    cmp dword [rbx + BS_HEADLESS], 0
    jne .fetch_fail
    call canvas_reset_all
    lea rdi, [rbx + BS_DOC]
    call dom_reset
    lea rdi, [rbx + BS_DOC]
    call js_vm_free
    lea rdi, [rbx + BS_DOC]
    call js_vm_init
    sub rsp, 1536
    lea rdi, [rel str_err_html_1]
    call str_len
    mov r15, rax
    mov rdi, rsp
    lea rsi, [rel str_err_html_1]
    mov rdx, r15
    call mem_copy
    mov rcx, r14
    cmp rcx, 512
    jb .ec_ok
    mov rcx, 512
.ec_ok:
    lea rdi, [rsp + r15]
    lea rsi, [rbx + BS_URL_BUF]
    mov rdx, rcx
    push rcx
    call mem_copy
    pop rcx
    add r15, rcx
    lea rdi, [rel str_err_html_2]
    call str_len
    mov rdx, rax
    lea rdi, [rsp + r15]
    lea rsi, [rel str_err_html_2]
    push rdx
    call mem_copy
    pop rdx
    add r15, rdx
    lea rdi, [rbx + BS_DOC]
    mov rsi, rsp
    mov rdx, r15
    call html_parse
    add rsp, 1536
    lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov rdi, rbx
    call layout_build
    mov dword [rbx + BS_SCROLL_Y], 0
    mov dword [rbx + BS_NEEDS_REPAINT], 1
.fetch_fail:
    mov rax, -1
    jmp .ret

.serve_about:
    mov dword [rbx + BS_HTTP_STATUS], 200
    mov dword [rbx + BS_USED_TLS], 0
    mov dword [rbx + BS_USED_H2], 0
    mov dword [rbx + BS_CERT_VERIFIED], 0
    mov qword [rbx + BS_LOAD_US], 10
    cmp qword [rsp + RESP_SIZE], 0
    je .about_no_hist
    mov rdi, rbx
    call history_push
.about_no_hist:
    call canvas_reset_all
    lea rdi, [rbx + BS_DOC]
    call dom_reset
    lea rdi, [rbx + BS_DOC]
    call js_vm_free
    lea rdi, [rbx + BS_DOC]
    call js_vm_init
    ; Set base URL to file:// so relative demo links resolve cleanly
    lea rdi, [rel str_file_pre]
    mov esi, 7
    lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    lea rax, [rbx + BS_CUR_URL]
    mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    sub rsp, 8192
    mov rdi, rsp
    call build_about_html
    mov rdx, rax
    lea rdi, [rbx + BS_DOC]
    mov rsi, rsp
    call html_parse
    add rsp, 8192

    lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov dword [rbx + BS_DOC + DOC_DIRTY], 0
    mov dword [rbx + BS_SCROLL_Y], 0
    mov dword [rbx + BS_FOCUSED_NODE], -1
    mov dword [rbx + BS_HOVER_NODE], -1
    mov dword [rbx + BS_HOVER_URL_LEN], 0
    mov dword [rbx + BS_URL_FOCUSED], 0
    mov rdi, rbx
    call layout_build
    mov dword [rbx + BS_NEEDS_REPAINT], 1
    call sys_get_rss_kb
    mov [rbx + BS_RSS_KB], rax
    cmp dword [rbx + BS_X11 + X11_FD], 0
    jle .done_ok
    call gui_update_title
    jmp .done_ok

.fetch_ok:
    mov eax, [rsp + RESP_STATUS]
    mov [rbx + BS_HTTP_STATUS], eax
    mov eax, [rsp + RESP_USED_TLS]
    mov [rbx + BS_USED_TLS], eax
    mov eax, [rsp + RESP_USED_H2]
    mov [rbx + BS_USED_H2], eax
    mov eax, [rsp + RESP_CERT_VERIFIED]
    mov [rbx + BS_CERT_VERIFIED], eax
    mov rax, [rsp + RESP_ELAPSED_US]
    mov [rbx + BS_LOAD_US], rax

    mov r14d, [rsp + RESP_FINAL_URL_LEN]
    test r14d, r14d
    jz .parse_orig_url
    lea rdi, [rbx + BS_URL_BUF]
    lea rsi, [rsp + RESP_FINAL_URL]
    mov edx, r14d
    call mem_copy
    mov byte [rbx + BS_URL_BUF + r14], 0
    mov [rbx + BS_URL_LEN], r14d
.parse_orig_url:
    lea rdi, [rbx + BS_URL_BUF]
    mov esi, [rbx + BS_URL_LEN]
    lea rdx, [rbx + BS_CUR_URL]
    call url_parse

    mov rdi, rbx
    lea rsi, [rbx + BS_URL_BUF]
    mov edx, [rbx + BS_URL_LEN]
    mov rcx, rsp
    call netlog_record

    cmp qword [rsp + RESP_SIZE], 0
    je .skip_hist
    mov rdi, rbx
    call history_push
.skip_hist:

    call canvas_reset_all
    lea rdi, [rbx + BS_DOC]
    call dom_reset
    lea rdi, [rbx + BS_DOC]
    call js_vm_free
    lea rdi, [rbx + BS_DOC]
    call js_vm_init

    lea rax, [rbx + BS_CUR_URL]
    mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    lea rdi, [rbx + BS_DOC]
    mov rsi, [rsp + RESP_BODY_PTR]
    mov rdx, [rsp + RESP_BODY_LEN]
    call html_parse

    mov rdi, rsp
    call http_response_free

    lea rdi, [rbx + BS_DOC]
    call js_run_scripts
    lea rdi, [rbx + BS_DOC]
    call js_vm_get_jit_used
    mov [rbx + BS_JIT_USED], eax

    cmp dword [rbx + BS_HEADLESS], 0
    je .do_subres
    cmp qword [rel g_opt_shot], 0
    jne .do_subres
    cmp dword [rel g_opt_cdp_port], 0
    jne .do_subres
    cmp dword [rel g_opt_mcp], 0
    jne .do_subres
    cmp dword [rel g_opt_links], 0
    je .headless_css
    cmp dword [rel g_opt_markdown], 0
    jne .headless_css
    cmp dword [rel g_opt_text], 0
    jne .headless_css
    jmp .headless_fast_done
.headless_css:
    lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov dword [rbx + BS_DOC + DOC_DIRTY], 0
.headless_fast_done:
    call sys_get_rss_kb
    mov [rbx + BS_RSS_KB], rax
    jmp .done_ok

.do_subres:
    mov rdi, rbx
    call browser_load_subresources

    lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov dword [rbx + BS_DOC + DOC_DIRTY], 0

    mov dword [rbx + BS_SCROLL_Y], 0
    mov dword [rbx + BS_FOCUSED_NODE], -1
    mov dword [rbx + BS_HOVER_NODE], -1
    mov dword [rbx + BS_HOVER_URL_LEN], 0
    mov dword [rbx + BS_URL_FOCUSED], 0

    mov rdi, rbx
    call layout_build
    mov dword [rbx + BS_NEEDS_REPAINT], 1

    call sys_get_rss_kb
    mov [rbx + BS_RSS_KB], rax

    cmp dword [rbx + BS_X11 + X11_FD], 0
    jle .done_ok
    call gui_update_title

.done_ok:
    xor eax, eax
.ret:
    add rsp, RESP_SIZE + 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; browser_load_subresources(rdi=state_ptr)
; ============================================================================
browser_load_subresources:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, URL_SIZE + 64
    mov rbx, rdi
    lea r12, [rbx + BS_DOC]
    mov dword [rsp + URL_SIZE + 16], 0
    mov dword [rsp + URL_SIZE + 20], 0
    mov dword [rsp + URL_SIZE + 24], 0
    mov dword [rsp + URL_SIZE + 28], 0

    xor r13d, r13d
.scan_loop:
    cmp r13d, [r12 + DOC_NODE_COUNT]
    jae .fetch_phase
    mov eax, [rsp + URL_SIZE + 24]
    cmp eax, SUBRES_MAX
    jae .fetch_phase

    mov r14, r13
    shl r14, 7
    add r14, [r12 + DOC_NODES_PTR]
    cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    jne .scan_next
    mov ecx, [r14 + NODE_TAG_ID]

    cmp ecx, TAG_LINK
    je .is_link
    cmp ecx, TAG_IMG
    je .is_img
    jmp .scan_next

.is_link:
    cmp dword [rsp + URL_SIZE + 16], 4
    jae .scan_next
    mov rdi, r12
    mov esi, r13d
    lea rdx, [rel attr_rel]
    mov ecx, 3
    lea r8, [rsp + URL_SIZE]
    lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    test rax, rax
    jz .scan_next
    mov rdi, [rsp + URL_SIZE]
    mov rsi, [rsp + URL_SIZE + 8]
    lea rdx, [rel str_stylesheet]
    mov ecx, 10
    call str_eq_ci
    test rax, rax
    jz .scan_next
    mov rdi, r12
    mov esi, r13d
    lea rdx, [rel attr_href]
    mov ecx, 4
    lea r8, [rsp + URL_SIZE]
    lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    test rax, rax
    jz .scan_next
    mov r15d, 1
    jmp .queue_res

.is_img:
    cmp dword [rsp + URL_SIZE + 20], 12
    jae .scan_next
    mov rdi, r12
    mov esi, r13d
    lea rdx, [rel attr_src]
    mov ecx, 3
    lea r8, [rsp + URL_SIZE]
    lea r9, [rsp + URL_SIZE + 8]
    call dom_get_attr
    test rax, rax
    jz .scan_next
    mov r15d, 2

.queue_res:
    mov rsi, [rsp + URL_SIZE]
    mov rdx, [rsp + URL_SIZE + 8]
    test rdx, rdx
    jz .scan_next
    cmp rdx, 5
    jb .q_resolve
    cmp dword [rsi], "data"
    jne .q_resolve
    cmp byte [rsi + 4], ':'
    je .scan_next
.q_resolve:
    cmp r15d, 2
    jne .do_res_url
    cmp rdx, 4
    jb .do_res_url
    mov rcx, rdx
    xor r8d, r8d
.find_q:
    cmp r8, rcx
    jae .chk_svg
    cmp byte [rsi + r8], '?'
    je .chk_svg_at
    inc r8
    jmp .find_q
.chk_svg_at:
    mov rcx, r8
.chk_svg:
    cmp rcx, 4
    jb .do_res_url
    lea rdi, [rsi + rcx - 4]
    cmp dword [rdi], ".svg"
    je .scan_next

.do_res_url:
    mov eax, [rsp + URL_SIZE + 24]
    lea rcx, [rel g_sub_urls]
    imul r8, rax, URL_MAX_LEN
    add rcx, r8
    lea rdi, [rbx + BS_CUR_URL]
    mov r8d, URL_MAX_LEN
    call url_resolve
    test rax, rax
    jle .scan_next

    mov ecx, [rsp + URL_SIZE + 24]
    lea r8, [rel g_sub_url_lens]
    mov [r8 + rcx*4], eax
    lea r8, [rel g_sub_nodes]
    mov [r8 + rcx*4], r13d
    lea r8, [rel g_sub_kinds]
    mov [r8 + rcx*4], r15d
    inc dword [rsp + URL_SIZE + 24]
    cmp r15d, 1
    jne .inc_img
    inc dword [rsp + URL_SIZE + 16]
    jmp .scan_next
.inc_img:
    inc dword [rsp + URL_SIZE + 20]

.scan_next:
    inc r13d
    jmp .scan_loop

.fetch_phase:
    mov r14d, [rsp + URL_SIZE + 24]
    test r14d, r14d
    jz .done

    lea rdi, [rel g_sub_resps]
    imul rsi, r14, RESP_SIZE
    call mem_zero

    xor r13d, r13d
.part_loop:
    cmp r13d, r14d
    jae .run_batch
    imul rax, r13, URL_MAX_LEN
    lea rdi, [rel g_sub_urls]
    add rdi, rax
    lea r8, [rel g_sub_url_lens]
    mov esi, [r8 + r13*4]
    mov rdx, rsp
    call url_parse
    test rax, rax
    js .part_next

    cmp dword [rbx + BS_CUR_URL + URL_SCHEME], SCHEME_HTTPS
    jne .fetch_single
    mov eax, [rsp + URL_SCHEME]
    cmp eax, [rbx + BS_CUR_URL + URL_SCHEME]
    jne .fetch_single
    mov eax, [rsp + URL_PORT]
    cmp eax, [rbx + BS_CUR_URL + URL_PORT]
    jne .fetch_single
    lea rdi, [rsp + URL_HOST]
    mov esi, [rsp + URL_HOST_LEN]
    lea rdx, [rbx + BS_CUR_URL + URL_HOST]
    mov ecx, [rbx + BS_CUR_URL + URL_HOST_LEN]
    call str_eq_ci
    test eax, eax
    jz .fetch_single

    imul rax, r13, URL_MAX_LEN
    lea r8, [rel g_sub_urls]
    add r8, rax
    lea r9, [rel g_sub_url_lens]
    mov r9d, [r9 + r13*4]
    mov ecx, 8
.find_path_slash:
    cmp ecx, r9d
    jae .fetch_single
    cmp byte [r8 + rcx], '/'
    je .got_path_off
    inc ecx
    jmp .find_path_slash
.got_path_off:
    mov eax, [rsp + URL_SIZE + 28]
    lea r10, [rel g_sub_ptrs]
    lea r11, [r8 + rcx]
    mov [r10 + rax*8], r11
    lea r10, [rel g_sub_plens]
    mov r11d, r9d
    sub r11d, ecx
    mov [r10 + rax*4], r11d
    lea r10, [rel g_sub_rptrs]
    imul r11, r13, RESP_SIZE
    lea rdx, [rel g_sub_resps]
    add rdx, r11
    mov [r10 + rax*8], rdx
    lea r10, [rel g_sub_map]
    mov [r10 + rax*4], r13d
    inc dword [rsp + URL_SIZE + 28]
    jmp .part_next

.fetch_single:
    imul rax, r13, URL_MAX_LEN
    lea rdi, [rel g_sub_urls]
    add rdi, rax
    lea r8, [rel g_sub_url_lens]
    mov esi, [r8 + r13*4]
    mov edx, HTTP_GET
    xor ecx, ecx
    xor r8d, r8d
    imul r9, r13, RESP_SIZE
    lea rax, [rel g_sub_resps]
    add r9, rax
    call http_fetch

.part_next:
    inc r13d
    jmp .part_loop

.run_batch:
    mov r8d, [rsp + URL_SIZE + 28]
    test r8d, r8d
    jz .process_resps
    lea rdi, [rbx + BS_CUR_URL]
    lea rsi, [rel g_sub_ptrs]
    lea rdx, [rel g_sub_plens]
    lea rcx, [rel g_sub_rptrs]
    call http_fetch_batch_same_origin

.process_resps:
    xor r13d, r13d
.proc_loop:
    cmp r13d, r14d
    jae .done
    imul r15, r13, RESP_SIZE
    lea rax, [rel g_sub_resps]
    add r15, rax

    cmp dword [r15 + RESP_STATUS], 0
    je .proc_next

    imul rax, r13, URL_MAX_LEN
    lea rsi, [rel g_sub_urls]
    add rsi, rax
    lea r8, [rel g_sub_url_lens]
    mov edx, [r8 + r13*4]
    mov rdi, rbx
    mov rcx, r15
    call netlog_record

    cmp dword [r15 + RESP_STATUS], 200
    jne .proc_free
    cmp qword [r15 + RESP_BODY_PTR], 0
    je .proc_free
    cmp qword [r15 + RESP_BODY_LEN], 4
    jb .proc_free

    lea r8, [rel g_sub_kinds]
    cmp dword [r8 + r13*4], 1
    je .handle_css

    cmp dword [r12 + DOC_IMAGE_COUNT], DOM_MAX_IMAGES
    jae .proc_free
    mov rdi, [r15 + RESP_BODY_PTR]
    mov eax, [r12 + DOC_IMAGE_COUNT]
    imul rax, IMG_SIZE
    add rax, [r12 + DOC_IMAGES_PTR]
    push rax
    cmp dword [rdi], 0x474E5089
    je .try_png
    cmp word [rdi], 0xD8FF
    je .try_jpeg
    pop rax
    jmp .proc_free

.try_png:
    mov rsi, [r15 + RESP_BODY_LEN]
    lea rdx, [rax + IMG_PIXELS]
    lea rcx, [rax + IMG_WIDTH]
    lea r8,  [rax + IMG_HEIGHT]
    lea r9,  [rax + IMG_ALLOC_SIZE]
    call png_decode
    jmp .img_decoded

.try_jpeg:
    mov rsi, [r15 + RESP_BODY_LEN]
    lea rdx, [rax + IMG_PIXELS]
    lea rcx, [rax + IMG_WIDTH]
    lea r8,  [rax + IMG_HEIGHT]
    lea r9,  [rax + IMG_ALLOC_SIZE]
    call jpeg_decode

.img_decoded:
    pop rcx
    test rax, rax
    js .proc_free
    mov dword [rcx + IMG_VALID], 1
    lea r8, [rel g_sub_nodes]
    mov eax, [r8 + r13*4]
    shl rax, 7
    add rax, [r12 + DOC_NODES_PTR]
    mov edx, [r12 + DOC_IMAGE_COUNT]
    mov [rax + NODE_IMG_INDEX], edx
    or dword [rax + NODE_FLAGS], NFLAG_IMG_LOADED
    inc dword [r12 + DOC_IMAGE_COUNT]
    jmp .proc_free

.handle_css:
    mov rdi, r12
    mov rsi, [r15 + RESP_BODY_PTR]
    mov rdx, [r15 + RESP_BODY_LEN]
    call css_parse_external_sheet

.proc_free:
    mov rdi, r15
    call http_response_free

.proc_next:
    inc r13d
    jmp .proc_loop

.done:
    add rsp, URL_SIZE + 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Multi-Tab State Management
; ============================================================================
tab_sync_active_meta:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx + BS_ACTIVE_TAB]
    imul rax, TAB_SIZE
    lea r12, [rel g_tabs]
    add r12, rax
    mov dword [r12 + TAB_ACTIVE], 1
    mov rsi, [rbx + BS_DOC + DOC_TITLE_PTR]
    mov ecx, [rbx + BS_DOC + DOC_TITLE_LEN]
    test rsi, rsi
    jz .use_url_t
    test ecx, ecx
    jnz .copy_t
.use_url_t:
    lea rsi, [rbx + BS_URL_BUF]
    mov ecx, [rbx + BS_URL_LEN]
.copy_t:
    cmp ecx, 120
    jbe .tl_ok
    mov ecx, 120
.tl_ok:
    mov [r12 + TAB_TITLE_LEN], ecx
    lea rdi, [r12 + TAB_TITLE]
    mov edx, ecx
    push rcx
    call mem_copy
    pop rcx
    mov byte [r12 + TAB_TITLE + rcx], 0
    pop r12
    pop rbx
    ret

tab_save_active:
    push rbx
    push r12
    mov rbx, rdi
    call tab_sync_active_meta
    mov eax, [rbx + BS_ACTIVE_TAB]
    imul rax, TAB_SIZE
    lea r12, [rel g_tabs]
    add r12, rax

    mov eax, [rbx + BS_SCROLL_Y]
    mov [r12 + TAB_SCROLL_Y], eax
    mov eax, [rbx + BS_USED_TLS]
    mov [r12 + TAB_USED_TLS], eax
    mov eax, [rbx + BS_USED_H2]
    mov [r12 + TAB_USED_H2], eax
    mov eax, [rbx + BS_CERT_VERIFIED]
    mov [r12 + TAB_CERT_VERIFIED], eax
    mov eax, [rbx + BS_HTTP_STATUS]
    mov [r12 + TAB_HTTP_STATUS], eax
    mov rax, [rbx + BS_LOAD_US]
    mov [r12 + TAB_LOAD_US], rax
    mov eax, [rbx + BS_HIST_POS]
    mov [r12 + TAB_HIST_POS], eax
    mov eax, [rbx + BS_HIST_COUNT]
    mov [r12 + TAB_HIST_COUNT], eax
    mov rax, [rbx + BS_HIST_BUF]
    mov [r12 + TAB_HIST_BUF], rax
    mov rax, [rbx + BS_NETLOG_PTR]
    mov [r12 + TAB_NETLOG_PTR], rax
    mov eax, [rbx + BS_NETLOG_COUNT]
    mov [r12 + TAB_NETLOG_COUNT], eax
    mov eax, [rbx + BS_URL_LEN]
    mov [r12 + TAB_URL_LEN], eax
    lea rdi, [r12 + TAB_URL]
    lea rsi, [rbx + BS_URL_BUF]
    mov edx, URL_MAX_LEN
    call mem_copy
    lea rdi, [r12 + TAB_DOC]
    lea rsi, [rbx + BS_DOC]
    mov edx, DOC_SIZE
    call mem_copy

    pop r12
    pop rbx
    ret

tab_switch:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r13d, esi
    cmp r13d, 0
    jl .done
    cmp r13d, [rbx + BS_TAB_COUNT]
    jge .done
    cmp r13d, [rbx + BS_ACTIVE_TAB]
    je .done

    mov rdi, rbx
    call tab_save_active

    mov [rbx + BS_ACTIVE_TAB], r13d
    imul rax, r13, TAB_SIZE
    lea r12, [rel g_tabs]
    add r12, rax

    mov eax, [r12 + TAB_SCROLL_Y]
    mov [rbx + BS_SCROLL_Y], eax
    mov eax, [r12 + TAB_USED_TLS]
    mov [rbx + BS_USED_TLS], eax
    mov eax, [r12 + TAB_USED_H2]
    mov [rbx + BS_USED_H2], eax
    mov eax, [r12 + TAB_CERT_VERIFIED]
    mov [rbx + BS_CERT_VERIFIED], eax
    mov eax, [r12 + TAB_HTTP_STATUS]
    mov [rbx + BS_HTTP_STATUS], eax
    mov rax, [r12 + TAB_LOAD_US]
    mov [rbx + BS_LOAD_US], rax
    mov eax, [r12 + TAB_HIST_POS]
    mov [rbx + BS_HIST_POS], eax
    mov eax, [r12 + TAB_HIST_COUNT]
    mov [rbx + BS_HIST_COUNT], eax
    mov rax, [r12 + TAB_HIST_BUF]
    mov [rbx + BS_HIST_BUF], rax
    mov rax, [r12 + TAB_NETLOG_PTR]
    mov [rbx + BS_NETLOG_PTR], rax
    mov eax, [r12 + TAB_NETLOG_COUNT]
    mov [rbx + BS_NETLOG_COUNT], eax
    mov eax, [r12 + TAB_URL_LEN]
    mov [rbx + BS_URL_LEN], eax
    lea rdi, [rbx + BS_URL_BUF]
    lea rsi, [r12 + TAB_URL]
    mov edx, URL_MAX_LEN
    call mem_copy
    lea rdi, [rbx + BS_DOC]
    lea rsi, [r12 + TAB_DOC]
    mov edx, DOC_SIZE
    call mem_copy

    lea rdi, [rbx + BS_URL_BUF]
    mov esi, [rbx + BS_URL_LEN]
    lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    lea rax, [rbx + BS_CUR_URL]
    mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax

    mov dword [rbx + BS_FOCUSED_NODE], -1
    mov dword [rbx + BS_HOVER_NODE], -1
    mov dword [rbx + BS_HOVER_URL_LEN], 0
    mov dword [rbx + BS_URL_FOCUSED], 0

    mov rdi, rbx
    call layout_build
    call gui_update_title
    mov dword [rbx + BS_NEEDS_REPAINT], 1

.done:
    pop r13
    pop r12
    pop rbx
    ret

tab_new:
    push rbx
    push r12
    mov rbx, rdi
    mov eax, [rbx + BS_TAB_COUNT]
    cmp eax, MAX_TABS
    jae .done

    call tab_save_active

    mov r12d, [rbx + BS_TAB_COUNT]
    inc dword [rbx + BS_TAB_COUNT]
    mov [rbx + BS_ACTIVE_TAB], r12d

    lea rdi, [rbx + BS_DOC]
    call dom_init
    mov rdi, HISTORY_MAX * URL_MAX_LEN
    call mem_alloc_pages
    mov [rbx + BS_HIST_BUF], rax
    mov dword [rbx + BS_HIST_POS], -1
    mov dword [rbx + BS_HIST_COUNT], 0
    mov rdi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_alloc_pages
    mov [rbx + BS_NETLOG_PTR], rax
    mov dword [rbx + BS_NETLOG_COUNT], 0

    lea rdi, [rel str_about_url]
    call str_len
    mov rdx, rax
    mov rdi, rbx
    lea rsi, [rel str_about_url]
    call browser_navigate
    mov rdi, rbx
    call tab_save_active
    mov dword [rbx + BS_NEEDS_REPAINT], 1

.done:
    pop r12
    pop rbx
    ret

tab_close:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov ecx, [rbx + BS_TAB_COUNT]
    cmp ecx, 1
    jle .done
    cmp r12d, 0
    jl .done
    cmp r12d, ecx
    jge .done

    mov rdi, rbx
    call tab_save_active

    imul rax, r12, TAB_SIZE
    lea r13, [rel g_tabs]
    add r13, rax
    lea rdi, [r13 + TAB_DOC]
    call js_vm_free
    lea rdi, [r13 + TAB_DOC]
    call dom_free
    mov rdi, [r13 + TAB_HIST_BUF]
    mov rsi, HISTORY_MAX * URL_MAX_LEN
    call mem_free_pages
    mov rdi, [r13 + TAB_NETLOG_PTR]
    mov rsi, NETLOG_MAX * NETLOG_ENTRY_SIZE
    call mem_free_pages

    mov ecx, r12d
    inc ecx
.shift_loop:
    cmp ecx, [rbx + BS_TAB_COUNT]
    jge .shift_done
    imul rax, rcx, TAB_SIZE
    lea rsi, [rel g_tabs]
    add rsi, rax
    lea rdi, [rsi - TAB_SIZE]
    mov edx, TAB_SIZE
    push rcx
    call mem_copy
    pop rcx
    inc ecx
    jmp .shift_loop
.shift_done:
    dec dword [rbx + BS_TAB_COUNT]

    mov eax, [rbx + BS_ACTIVE_TAB]
    cmp eax, [rbx + BS_TAB_COUNT]
    jl .act_ok
    mov eax, [rbx + BS_TAB_COUNT]
    dec eax
.act_ok:
    mov [rbx + BS_ACTIVE_TAB], eax
    imul rcx, rax, TAB_SIZE
    lea r13, [rel g_tabs]
    add r13, rcx
    mov edx, [r13 + TAB_SCROLL_Y]
    mov [rbx + BS_SCROLL_Y], edx
    mov edx, [r13 + TAB_USED_TLS]
    mov [rbx + BS_USED_TLS], edx
    mov edx, [r13 + TAB_USED_H2]
    mov [rbx + BS_USED_H2], edx
    mov edx, [r13 + TAB_CERT_VERIFIED]
    mov [rbx + BS_CERT_VERIFIED], edx
    mov edx, [r13 + TAB_HTTP_STATUS]
    mov [rbx + BS_HTTP_STATUS], edx
    mov rdx, [r13 + TAB_LOAD_US]
    mov [rbx + BS_LOAD_US], rdx
    mov edx, [r13 + TAB_HIST_POS]
    mov [rbx + BS_HIST_POS], edx
    mov edx, [r13 + TAB_HIST_COUNT]
    mov [rbx + BS_HIST_COUNT], edx
    mov rdx, [r13 + TAB_HIST_BUF]
    mov [rbx + BS_HIST_BUF], rdx
    mov rdx, [r13 + TAB_NETLOG_PTR]
    mov [rbx + BS_NETLOG_PTR], rdx
    mov edx, [r13 + TAB_NETLOG_COUNT]
    mov [rbx + BS_NETLOG_COUNT], edx
    mov edx, [r13 + TAB_URL_LEN]
    mov [rbx + BS_URL_LEN], edx
    lea rdi, [rbx + BS_URL_BUF]
    lea rsi, [r13 + TAB_URL]
    mov edx, URL_MAX_LEN
    call mem_copy
    lea rdi, [rbx + BS_DOC]
    lea rsi, [r13 + TAB_DOC]
    mov edx, DOC_SIZE
    call mem_copy
    lea rdi, [rbx + BS_URL_BUF]
    mov esi, [rbx + BS_URL_LEN]
    lea rdx, [rbx + BS_CUR_URL]
    call url_parse
    lea rax, [rbx + BS_CUR_URL]
    mov [rbx + BS_DOC + DOC_BASE_URL_PTR], rax
    mov rdi, rbx
    call layout_build
    call gui_update_title
    mov dword [rbx + BS_NEEDS_REPAINT], 1

.done:
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; browser_submit_form(rdi=state_ptr, rsi=trigger_node_idx) -> rax
; ============================================================================
browser_submit_form:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 4096
    mov rbx, rdi
    lea r12, [rbx + BS_DOC]
    mov r13d, esi

.find_form:
    cmp r13d, 0
    jl .no_form
    mov rax, r13
    shl rax, 7
    add rax, [r12 + DOC_NODES_PTR]
    cmp dword [rax + NODE_TAG_ID], TAG_FORM
    je .found_form
    mov r13d, [rax + NODE_PARENT]
    jmp .find_form

.found_form:
    xor r14d, r14d
    xor r15d, r15d
.scan_inputs:
    cmp r15d, [r12 + DOC_NODE_COUNT]
    jae .inputs_done
    mov rax, r15
    shl rax, 7
    add rax, [r12 + DOC_NODES_PTR]
    cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    jne .next_in
    cmp dword [rax + NODE_TAG_ID], TAG_INPUT
    jne .next_in
    mov ecx, [rax + NODE_PARENT]
.anc_loop:
    cmp ecx, 0
    jl .next_in
    cmp ecx, r13d
    je .is_desc
    mov rdx, rcx
    shl rdx, 7
    add rdx, [r12 + DOC_NODES_PTR]
    mov ecx, [rdx + NODE_PARENT]
    jmp .anc_loop

.is_desc:
    push rax
    mov rdi, r12
    mov esi, r15d
    lea rdx, [rel attr_type]
    mov ecx, 4
    lea r8, [rsp + 8 + 3072]
    lea r9, [rsp + 8 + 3080]
    call dom_get_attr
    pop rdx
    test rax, rax
    jz .get_name
    push rdx
    mov rdi, [rsp + 8 + 3072]
    mov rsi, [rsp + 8 + 3080]
    lea rdx, [rel str_submit]
    mov ecx, 6
    call str_eq_ci
    pop rdx
    test rax, rax
    jnz .next_in

.get_name:
    push rdx
    mov rdi, r12
    mov esi, r15d
    lea rdx, [rel attr_name]
    mov ecx, 4
    lea r8, [rsp + 8 + 3072]
    lea r9, [rsp + 8 + 3080]
    call dom_get_attr
    pop rdx
    test rax, rax
    jz .next_in
    cmp qword [rsp + 3080], 0
    je .next_in

    test r14d, r14d
    jz .enc_name
    cmp r14d, 2000
    jae .inputs_done
    mov byte [rsp + r14], '&'
    inc r14d
.enc_name:
    push rdx
    mov rdi, [rsp + 8 + 3072]
    mov rsi, [rsp + 8 + 3080]
    lea rdx, [rsp + 8 + r14]
    mov rcx, 2000
    sub rcx, r14
    call url_encode
    pop rdx
    add r14d, eax
    cmp r14d, 2000
    jae .inputs_done
    mov byte [rsp + r14], '='
    inc r14d

    mov rdi, [rdx + NODE_INPUT_BUF]
    test rdi, rdi
    jz .val_from_attr
    mov esi, [rdx + NODE_INPUT_LEN]
    jmp .enc_val
.val_from_attr:
    mov rdi, r12
    mov esi, r15d
    lea rdx, [rel attr_value]
    mov ecx, 5
    lea r8, [rsp + 3072]
    lea r9, [rsp + 3080]
    call dom_get_attr
    test rax, rax
    jz .next_in
    mov rdi, [rsp + 3072]
    mov rsi, [rsp + 3080]
.enc_val:
    lea rdx, [rsp + r14]
    mov rcx, 2040
    sub rcx, r14
    call url_encode
    add r14d, eax

.next_in:
    inc r15d
    jmp .scan_inputs

.inputs_done:
    mov byte [rsp + r14], 0

    mov rdi, r12
    mov esi, r13d
    lea rdx, [rel attr_action]
    mov ecx, 6
    lea r8, [rsp + 3072]
    lea r9, [rsp + 3080]
    call dom_get_attr
    test rax, rax
    jnz .have_action
    lea rsi, [rsp + 3072]
    xor edx, edx
    jmp .resolve_action
.have_action:
    mov rsi, [rsp + 3072]
    mov rdx, [rsp + 3080]
.resolve_action:
    lea rdi, [rbx + BS_CUR_URL]
    lea rcx, [rsp + 2048]
    mov r8d, URL_MAX_LEN
    call url_resolve
    mov r15, rax

    mov rdi, r12
    mov esi, r13d
    lea rdx, [rel attr_method]
    mov ecx, 6
    lea r8, [rsp + 3072]
    lea r9, [rsp + 3080]
    call dom_get_attr
    test rax, rax
    jz .do_get
    mov rdi, [rsp + 3072]
    mov rsi, [rsp + 3080]
    lea rdx, [rel str_post]
    mov ecx, 4
    call str_eq_ci
    test rax, rax
    jz .do_get

    sub rsp, 16
    mov qword [rsp], 1
    mov rdi, rbx
    lea rsi, [rsp + 16 + 2048]
    mov rdx, r15
    mov ecx, HTTP_POST
    lea r8, [rsp + 16]
    mov r9d, r14d
    call browser_navigate_ex
    add rsp, 16
    jmp .done

.do_get:
    test r14d, r14d
    jz .nav_get
    mov byte [rsp + 2048 + r15], '?'
    inc r15
    mov rcx, URL_MAX_LEN - 1
    sub rcx, r15
    cmp r14, rcx
    cmova r14, rcx
    lea rdi, [rsp + 2048 + r15]
    mov rsi, rsp
    mov rdx, r14
    call mem_copy
    add r15, r14
    mov byte [rsp + 2048 + r15], 0
.nav_get:
    mov rdi, rbx
    lea rsi, [rsp + 2048]
    mov rdx, r15
    call browser_navigate
    jmp .done

.no_form:
    xor eax, eax
.done:
    add rsp, 4096
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; History helpers
; ============================================================================
history_push:
    mov rax, [rdi + BS_HIST_BUF]
    test rax, rax
    jz .ret
    mov ecx, [rdi + BS_HIST_POS]
    inc ecx
    cmp ecx, HISTORY_MAX
    jl .slot_ok
    mov ecx, HISTORY_MAX - 1
.slot_ok:
    mov [rdi + BS_HIST_POS], ecx
    lea edx, [ecx + 1]
    mov [rdi + BS_HIST_COUNT], edx
    imul rcx, URL_MAX_LEN
    add rax, rcx
    push rdi
    mov rdx, [rdi + BS_URL_LEN]
    and edx, 0x3FF
    lea rsi, [rdi + BS_URL_BUF]
    mov rdi, rax
    push rax
    push rdx
    call mem_copy
    pop rdx
    pop rax
    mov byte [rax + rdx], 0
    pop rdi
.ret:
    ret

history_go:
    mov eax, [rdi + BS_HIST_POS]
    add eax, esi
    test eax, eax
    js .ret
    cmp eax, [rdi + BS_HIST_COUNT]
    jge .ret
    mov [rdi + BS_HIST_POS], eax
    imul rax, URL_MAX_LEN
    add rax, [rdi + BS_HIST_BUF]
    push rdi
    push rax
    mov rdi, rax
    call str_len
    mov rdx, rax
    pop rsi
    pop rdi
    sub rsp, 16
    mov qword [rsp], 0
    mov ecx, HTTP_GET
    xor r8d, r8d
    xor r9d, r9d
    call browser_navigate_ex
    add rsp, 16
.ret:
    ret

; ============================================================================
; GUI Event Handling
; ============================================================================
gui_handle_event:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    lea r12, [rel g_state]
    mov eax, [rbx + EV_TYPE]

    cmp eax, EV_CLOSE
    je .quit
    cmp eax, EV_EXPOSE
    je .on_expose
    cmp eax, EV_RESIZE
    je .on_resize
    cmp eax, EV_MOUSE_MOVE
    je .on_mouse_move
    cmp eax, EV_MOUSE_DOWN
    je .on_mouse_down
    cmp eax, EV_KEYPRESS
    je .on_keypress
    jmp .cont

.on_expose:
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.on_resize:
    mov esi, [rbx + EV_W]
    mov edx, [rbx + EV_H]
    cmp esi, 200
    jl .cont
    cmp edx, 150
    jl .cont
    cmp esi, [r12 + BS_FB + FB_WIDTH]
    jne .do_resize
    cmp edx, [r12 + BS_FB + FB_HEIGHT]
    je .cont
.do_resize:
    lea rdi, [r12 + BS_FB]
    call fb_resize
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.on_mouse_move:
    sub rsp, 16
    mov rdi, r12
    mov esi, [rbx + EV_X]
    mov edx, [rbx + EV_Y]
    mov rcx, rsp
    lea r8, [rsp + 8]
    call layout_hit_test
    mov ecx, [rsp]
    mov edx, [rsp + 8]
    add rsp, 16
    test rax, rax
    jz .clear_hover
    cmp ecx, HKIND_LINK
    jne .clear_hover
    cmp edx, [r12 + BS_HOVER_NODE]
    je .cont
    mov [r12 + BS_HOVER_NODE], edx
    sub rsp, 16
    lea rdi, [r12 + BS_DOC]
    mov esi, edx
    lea rdx, [rel attr_href]
    mov ecx, 4
    mov r8, rsp
    lea r9, [rsp + 8]
    call dom_get_attr
    test rax, rax
    jz .clr_h_pop
    lea rdi, [r12 + BS_CUR_URL]
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    lea rcx, [r12 + BS_HOVER_URL]
    mov r8d, 512
    call url_resolve
    mov [r12 + BS_HOVER_URL_LEN], eax
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    add rsp, 16
    jmp .cont
.clr_h_pop:
    add rsp, 16
.clear_hover:
    cmp dword [r12 + BS_HOVER_NODE], -1
    je .cont
    mov dword [r12 + BS_HOVER_NODE], -1
    mov dword [r12 + BS_HOVER_URL_LEN], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.on_mouse_down:
    mov eax, [rbx + EV_BUTTON]
    cmp eax, 4
    je .wheel_up
    cmp eax, 5
    je .wheel_down
    cmp eax, 1
    jne .cont

    cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    je .hit_browser
    mov rdi, r12
    mov esi, [rbx + EV_X]
    mov edx, [rbx + EV_Y]
    call devtools_handle_click
    test rax, rax
    jz .hit_browser
    mov dword [r12 + BS_URL_FOCUSED], 0
    mov dword [r12 + BS_FOCUSED_NODE], -1
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.hit_browser:
    mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    sub rsp, 16
    mov rdi, r12
    mov esi, [rbx + EV_X]
    mov edx, [rbx + EV_Y]
    mov rcx, rsp
    lea r8, [rsp + 8]
    call layout_hit_test
    mov ecx, [rsp]
    mov r13d, [rsp + 8]
    add rsp, 16
    test rax, rax
    jz .unfocus_all

    cmp ecx, HKIND_CHROME_BACK
    je .click_back
    cmp ecx, HKIND_CHROME_FWD
    je .click_fwd
    cmp ecx, HKIND_CHROME_URL
    je .click_url
    cmp ecx, HKIND_CHROME_DEVTOOLS
    je .toggle_devtools
    cmp ecx, HKIND_CHROME_TAB
    je .click_tab
    cmp ecx, HKIND_CHROME_TAB_CLOSE
    je .click_tab_close
    cmp ecx, HKIND_CHROME_TAB_NEW
    je .click_tab_new
    cmp ecx, HKIND_LINK
    je .click_link
    cmp ecx, HKIND_INPUT
    je .click_input
    cmp ecx, HKIND_BUTTON
    je .click_button
    jmp .unfocus_all

.wheel_up:
    cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    je .wu_page
    mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub eax, CHROME_BOT_H + DEVTOOLS_H
    cmp [rbx + EV_Y], eax
    jl .wu_page
    mov eax, [r12 + BS_DEVTOOLS_SCROLL]
    sub eax, 3
    test eax, eax
    jns .wu_dt_ok
    xor eax, eax
.wu_dt_ok:
    mov [r12 + BS_DEVTOOLS_SCROLL], eax
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.wu_page:
    mov edi, -64
    call gui_scroll_by
    jmp .cont

.wheel_down:
    cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    je .wd_page
    mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub eax, CHROME_BOT_H + DEVTOOLS_H
    cmp [rbx + EV_Y], eax
    jl .wd_page
    add dword [r12 + BS_DEVTOOLS_SCROLL], 3
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.wd_page:
    mov edi, 64
    call gui_scroll_by
    jmp .cont

.toggle_devtools:
    xor dword [r12 + BS_DEVTOOLS_OPEN], 1
    mov dword [r12 + BS_DEVTOOLS_SCROLL], 0
    mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.click_tab:
    mov rdi, r12
    mov esi, r13d
    call tab_switch
    jmp .cont

.click_tab_close:
    mov rdi, r12
    mov esi, r13d
    call tab_close
    jmp .cont

.click_tab_new:
    mov rdi, r12
    call tab_new
    jmp .cont

.click_back:
    mov rdi, r12
    mov esi, -1
    call history_go
    jmp .cont

.click_fwd:
    mov rdi, r12
    mov esi, 1
    call history_go
    jmp .cont

.click_url:
    mov dword [r12 + BS_URL_FOCUSED], 1
    mov dword [r12 + BS_FOCUSED_NODE], -1
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.click_input:
    mov dword [r12 + BS_URL_FOCUSED], 0
    mov [r12 + BS_FOCUSED_NODE], r13d
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.click_button:
    mov dword [r12 + BS_URL_FOCUSED], 0
    mov dword [r12 + BS_FOCUSED_NODE], -1
    lea rdi, [r12 + BS_DOC]
    mov esi, r13d
    call js_trigger_click
    test rax, rax
    jz .try_form_submit
    lea rdi, [r12 + BS_DOC]
    call js_vm_get_jit_used
    mov [r12 + BS_JIT_USED], eax
    cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    je .btn_repaint
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov rdi, r12
    call layout_build
    call gui_update_title
.btn_repaint:
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.try_form_submit:
    mov rdi, r12
    mov esi, r13d
    call browser_submit_form
    jmp .cont

.click_link:
    mov dword [r12 + BS_URL_FOCUSED], 0
    mov dword [r12 + BS_FOCUSED_NODE], -1
    lea rdi, [r12 + BS_DOC]
    mov esi, r13d
    call js_trigger_click
    test rax, rax
    jz .follow_href
    cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    je .cont
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.follow_href:
    sub rsp, URL_MAX_LEN + 16
    lea rdi, [r12 + BS_DOC]
    mov esi, r13d
    lea rdx, [rel attr_href]
    mov ecx, 4
    lea r8, [rsp + URL_MAX_LEN]
    lea r9, [rsp + URL_MAX_LEN + 8]
    call dom_get_attr
    test rax, rax
    jz .link_done
    lea rdi, [r12 + BS_CUR_URL]
    mov rsi, [rsp + URL_MAX_LEN]
    mov rdx, [rsp + URL_MAX_LEN + 8]
    mov rcx, rsp
    mov r8d, URL_MAX_LEN
    call url_resolve
    test rax, rax
    jle .link_done
    mov rdi, r12
    mov rsi, rsp
    mov rdx, rax
    call browser_navigate
.link_done:
    add rsp, URL_MAX_LEN + 16
    jmp .cont

.unfocus_all:
    mov dword [r12 + BS_URL_FOCUSED], 0
    mov dword [r12 + BS_FOCUSED_NODE], -1
    mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

; --- Keyboard handling ---
.on_keypress:
    mov eax, [rbx + EV_KEY]
    mov ecx, [rbx + EV_MODS]

    cmp eax, UIKEY_F12
    je .toggle_devtools

    test ecx, MOD_CTRL
    jz .chk_alt_nav
    cmp eax, 'q'
    je .quit
    cmp eax, 'Q'
    je .quit
    cmp eax, 't'
    je .click_tab_new
    cmp eax, 'T'
    je .click_tab_new
    cmp eax, 'w'
    je .ctrl_w
    cmp eax, 'W'
    je .ctrl_w
    cmp eax, 'l'
    je .focus_url_clear
    cmp eax, 'L'
    je .focus_url_clear
    jmp .chk_alt_nav

.ctrl_w:
    mov rdi, r12
    mov esi, [r12 + BS_ACTIVE_TAB]
    call tab_close
    jmp .cont

.focus_url_clear:
    mov dword [r12 + BS_URL_FOCUSED], 1
    mov dword [r12 + BS_FOCUSED_NODE], -1
    mov dword [r12 + BS_CONSOLE_FOCUSED], 0
    mov dword [r12 + BS_URL_LEN], 0
    mov byte [r12 + BS_URL_BUF], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.chk_alt_nav:
    test ecx, MOD_ALT
    jz .chk_dt_keys
    cmp eax, UIKEY_LEFT
    je .click_back
    cmp eax, UIKEY_RIGHT
    je .click_fwd

.chk_dt_keys:
    cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    je .chk_url_focus
    ; Forward keys to DevTools when Console is focused OR JIT tab is open and navigating
    cmp dword [r12 + BS_CONSOLE_FOCUSED], 0
    jne .do_dt_key
    cmp dword [r12 + BS_DEVTOOLS_TAB], DTAB_JIT
    jne .chk_url_focus
.do_dt_key:
    push rax
    push rcx
    mov rdi, r12
    mov esi, eax
    mov edx, ecx
    call devtools_handle_key
    mov edx, eax
    pop rcx
    pop rax
    test edx, edx
    jnz .cont

.chk_url_focus:
    cmp dword [r12 + BS_URL_FOCUSED], 0
    je .chk_input_focus
    cmp eax, UIKEY_ESCAPE
    je .unfocus_all
    cmp eax, UIKEY_ENTER
    je .submit_url_bar
    cmp eax, UIKEY_BACKSPACE
    jne .url_char
    mov edx, [r12 + BS_URL_LEN]
    test edx, edx
    jz .cont
    dec edx
    mov [r12 + BS_URL_LEN], edx
    mov byte [r12 + BS_URL_BUF + rdx], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.url_char:
    cmp eax, 32
    jl .cont
    cmp eax, 126
    jg .cont
    mov edx, [r12 + BS_URL_LEN]
    cmp edx, URL_MAX_LEN - 2
    jae .cont
    mov [r12 + BS_URL_BUF + rdx], al
    inc edx
    mov [r12 + BS_URL_LEN], edx
    mov byte [r12 + BS_URL_BUF + rdx], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.submit_url_bar:
    sub rsp, URL_MAX_LEN
    lea rdi, [r12 + BS_URL_BUF]
    mov rsi, rsp
    call normalize_input_url
    mov rdi, r12
    mov rsi, rsp
    mov rdx, rax
    call browser_navigate
    add rsp, URL_MAX_LEN
    jmp .cont

.chk_input_focus:
    mov r13d, [r12 + BS_FOCUSED_NODE]
    cmp r13d, 0
    jl .chk_js_keydown
    cmp eax, UIKEY_ESCAPE
    je .unfocus_all
    cmp eax, UIKEY_ENTER
    jne .in_edit
    mov rdi, r12
    mov esi, r13d
    call browser_submit_form
    jmp .cont
.in_edit:
    mov rdx, r13
    shl rdx, 7
    add rdx, [r12 + BS_DOC + DOC_NODES_PTR]
    mov r8, [rdx + NODE_INPUT_BUF]
    test r8, r8
    jz .chk_js_keydown
    cmp eax, UIKEY_BACKSPACE
    jne .in_char
    mov r9d, [rdx + NODE_INPUT_LEN]
    test r9d, r9d
    jz .cont
    dec r9d
    mov [rdx + NODE_INPUT_LEN], r9d
    mov byte [r8 + r9], 0
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.in_char:
    cmp eax, 32
    jl .cont
    cmp eax, 126
    jg .cont
    mov r9d, [rdx + NODE_INPUT_LEN]
    cmp r9d, 250
    jae .cont
    mov [r8 + r9], al
    inc r9d
    mov [rdx + NODE_INPUT_LEN], r9d
    mov byte [r8 + r9], 0
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.chk_js_keydown:
    ; Dispatch keydown to page JS listeners (e.g. 3D raycaster WASD / Arrows!)
    push rax
    lea rdi, [r12 + BS_DOC]
    mov esi, eax
    mov edx, 1
    call js_dispatch_key
    mov edx, eax
    pop rax
    test edx, edx
    jz .nav_keys
    cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    je .kd_repaint
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0
    mov rdi, r12
    call layout_build
.kd_repaint:
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont

.nav_keys:
    cmp eax, 'q'
    je .quit
    cmp eax, UIKEY_UP
    je .k_up
    cmp eax, 'k'
    je .k_up
    cmp eax, UIKEY_DOWN
    je .k_down
    cmp eax, 'j'
    je .k_down
    cmp eax, UIKEY_PGUP
    je .k_pgup
    cmp eax, UIKEY_PGDN
    je .k_pgdn
    cmp eax, ' '
    je .k_pgdn
    cmp eax, UIKEY_HOME
    je .k_home
    cmp eax, UIKEY_END
    je .k_end
    jmp .cont

.k_up:
    mov edi, -48
    call gui_scroll_by
    jmp .cont
.k_down:
    mov edi, 48
    call gui_scroll_by
    jmp .cont
.k_pgup:
    mov edi, -500
    call gui_scroll_by
    jmp .cont
.k_pgdn:
    mov edi, 500
    call gui_scroll_by
    jmp .cont
.k_home:
    mov dword [r12 + BS_SCROLL_Y], 0
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    jmp .cont
.k_end:
    mov edi, 1000000
    call gui_scroll_by
    jmp .cont

.cont:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.quit:
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret

gui_scroll_by:
    lea rsi, [rel g_state]
    mov eax, [rsi + BS_SCROLL_Y]
    add eax, edi
    test eax, eax
    jns .chk_max
    xor eax, eax
.chk_max:
    mov ecx, [rsi + BS_FB + FB_HEIGHT]
    sub ecx, CHROME_HEADER_H + CHROME_BOT_H
    cmp dword [rsi + BS_DEVTOOLS_OPEN], 0
    je .no_dt_h
    sub ecx, DEVTOOLS_H
.no_dt_h:
    mov edx, [rsi + BS_LAYOUT + LAY_CONTENT_H]
    sub edx, ecx
    test edx, edx
    jns .clamp
    xor edx, edx
.clamp:
    cmp eax, edx
    cmovg eax, edx
    cmp eax, [rsi + BS_SCROLL_Y]
    je .ret
    mov [rsi + BS_SCROLL_Y], eax
    mov dword [rsi + BS_NEEDS_REPAINT], 1
.ret:
    ret

gui_update_title:
    lea rdi, [rel g_state]
    mov rsi, [rdi + BS_DOC + DOC_TITLE_PTR]
    mov edx, [rdi + BS_DOC + DOC_TITLE_LEN]
    test rsi, rsi
    jz .ret
    test edx, edx
    jz .ret
    add rdi, BS_X11
    jmp x11_set_title
.ret:
    ret

; ============================================================================
; save_screenshot_png(rdi=out_path_cstr) -> rax = 0 ok, -1 err
; ============================================================================
save_screenshot_png:
    push rbx
    push r12
    sub rsp, 32
    mov rbx, rdi

    lea rdi, [rel g_state]
    xor esi, esi
    call layout_paint

    lea r12, [rel g_state + BS_FB]
    mov rdi, [r12 + FB_PIXELS]
    mov esi, [r12 + FB_WIDTH]
    mov edx, [r12 + FB_HEIGHT]
    mov ecx, [r12 + FB_STRIDE]
    lea r8, [rsp]
    lea r9, [rsp + 8]
    lea rax, [rsp + 16]
    sub rsp, 16
    mov [rsp], rax
    call png_encode
    add rsp, 16
    test rax, rax
    js .fail

    mov edi, AT_FDCWD
    mov rsi, rbx
    mov edx, O_WRONLY | O_CREAT | O_TRUNC
    mov ecx, 0644o
    call sys_openat
    test rax, rax
    js .fail_free
    mov r12, rax
    mov rdi, r12
    mov rsi, [rsp]
    mov rdx, [rsp + 8]
    call sys_write_all
    push rax
    mov rdi, r12
    call sys_close
    pop rax
    push rax
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 24]
    call mem_free_pages
    pop rax
    test rax, rax
    js .fail
    xor eax, eax
    jmp .ret

.fail_free:
    mov rdi, [rsp]
    mov rsi, [rsp + 16]
    call mem_free_pages
.fail:
    mov rax, -1
.ret:
    add rsp, 32
    pop r12
    pop rbx
    ret

; ============================================================================
; print_stats_stdout()
; ============================================================================
print_stats_stdout:
    push rbx
    lea rbx, [rel g_state]

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_url]
    call print_cstr
    mov edi, STDOUT_FD
    lea rsi, [rbx + BS_URL_BUF]
    mov edx, [rbx + BS_URL_LEN]
    call print_str
    mov edi, STDOUT_FD
    lea rsi, [rel str_nl]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_st]
    call print_cstr
    mov edi, STDOUT_FD
    mov esi, [rbx + BS_HTTP_STATUS]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_nl]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_proto]
    call print_cstr
    mov edi, STDOUT_FD
    lea rsi, [rel str_proto_h2]
    cmp dword [rbx + BS_USED_H2], 0
    jne .p_proto
    lea rsi, [rel str_proto_h1]
.p_proto:
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_tls]
    call print_cstr
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_yes]
    cmp dword [rbx + BS_USED_TLS], 0
    jne .p_tls
    lea rsi, [rel str_stats_no]
.p_tls:
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_x509]
    call print_cstr
    mov edi, STDOUT_FD
    lea rsi, [rel str_x509_ok]
    cmp dword [rbx + BS_CERT_VERIFIED], 0
    jne .p_x509
    lea rsi, [rel str_x509_skip]
.p_x509:
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_elf]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rbx + BS_ELF_SIZE]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_bytes]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_boot]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rbx + BS_BOOT_US]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_us]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_load]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rbx + BS_LOAD_US]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_us]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_rss]
    call print_cstr
    mov edi, STDOUT_FD
    mov rsi, [rbx + BS_RSS_KB]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_kb]
    call print_cstr

    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_nodes]
    call print_cstr
    mov edi, STDOUT_FD
    mov esi, [rbx + BS_DOC + DOC_NODE_COUNT]
    call print_u64
    mov edi, STDOUT_FD
    lea rsi, [rel str_stats_ncnt]
    call print_cstr

    pop rbx
    ret
