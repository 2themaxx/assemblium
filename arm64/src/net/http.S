// Translated from src/net/http.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/http.asm - Pure x86-64 Assembly HTTP/1.1 + HTTP/2 + HTTP/3 + TLS 1.3 + Proxy + RFC 6265 Cookie Jar
// Supports GET/POST, redirects (301/302/303/307/308), chunked transfer-encoding,
// br/gzip/deflate decompression, HTTP & SOCKS5/SOCKS5H proxies (RFC 1928/1929),
// custom headers/User-Agent/timeouts, persistent RFC 6265 cookie jar,
// thread-safe multi-origin keep-alive pool, and parallel subresource fetching.

.section .rodata, "a", %progbits
.balign 4
str_get:
    .ascii "GET "
str_post:
    .ascii "POST "
str_connect:
    .ascii "CONNECT "
str_http_pre:
    .ascii "http://"
str_http11:
    .ascii " HTTP/1.1"
    .byte 13, 10
    .ascii "Host: "
str_ua_hdr:
    .byte 13, 10
    .ascii "User-Agent: "
str_default_ua:
    .ascii "Assemblium/0.10.1 (Linux aarch64; Pure ASM)"
str_std_hdrs_rest:
    .byte 13, 10
    .ascii "Accept: text/html,image/png,*/*;q=0.8"
    .byte 13, 10
    .ascii "Accept-Encoding: br, gzip"
    .byte 13, 10
    .ascii "Accept-Language: en-US,en;q=0.9"
    .byte 13, 10
    .ascii "Connection: keep-alive"
    .byte 13, 10
str_proxy_auth_hdr:
    .ascii "Proxy-Authorization: Basic "
str_post_hdrs:
    .ascii "Content-Type: application/x-www-form-urlencoded"
    .byte 13, 10
    .ascii "Content-Length: "
str_crlf:
    .byte 13, 10
str_crlf2:
    .byte 13, 10, 13, 10
str_lf2:
    .byte 10, 10
str_http10:
    .ascii "HTTP/1.0"

hdr_location:
    .ascii "Location"
hdr_ctype:
    .ascii "Content-Type"
hdr_clen:
    .ascii "Content-Length"
hdr_te:
    .ascii "Transfer-Encoding"
hdr_ce:
    .ascii "Content-Encoding"
hdr_conn:
    .ascii "Connection"
hdr_set_cookie:
    .ascii "Set-Cookie"
hdr_etag:
    .ascii "ETag"
hdr_cc:
    .ascii "Cache-Control"
hdr_ua_prefix:
    .ascii "user-agent:"
str_cookie_hdr:
    .ascii "Cookie: "
str_inm_hdr:
    .ascii "If-None-Match: "
str_loopback:
    .ascii "127.0.0.1"
str_localhost:
    .ascii "localhost"
tok_chunked:
    .ascii "chunked"
tok_br:
    .ascii "br"
tok_gzip:
    .ascii "gzip"
tok_deflate:
    .ascii "deflate"
tok_nostore:
    .ascii "no-store"
tok_maxage:
    .ascii "max-age="
tok_close:
    .ascii "close"
tok_keepalive:
    .ascii "keep-alive"

// Proxy scheme & env prefixes
sch_http:
    .ascii "http://"
sch_socks5:
    .ascii "socks5://"
sch_socks5h:
    .ascii "socks5h://"
env_p1:
    .ascii "HTTPS_PROXY="
    .byte 0
env_p2:
    .ascii "https_proxy="
    .byte 0
env_p3:
    .ascii "HTTP_PROXY="
    .byte 0
env_p4:
    .ascii "http_proxy="
    .byte 0
env_p5:
    .ascii "ALL_PROXY="
    .byte 0
env_p6:
    .ascii "all_proxy="
    .byte 0

// Cookie attribute names & persistence strings
ck_attr_domain:
    .ascii "domain"
ck_attr_path:
    .ascii "path"
ck_attr_maxage:
    .ascii "max-age"
ck_attr_expires:
    .ascii "expires"
ck_attr_secure:
    .ascii "secure"
ck_attr_httponly:
    .ascii "httponly"
ck_attr_samesite:
    .ascii "samesite"
ck_ss_lax:
    .ascii "lax"
ck_ss_strict:
    .ascii "strict"
ck_ss_none:
    .ascii "none"
ck_file_suffix:
    .ascii "/cookies.txt"
    .byte 0
ck_file_hdr:
    .ascii "# Assemblium RFC 6265 Cookie Jar"
    .byte 10
ck_slash:
    .byte 0x2f

// HTTP date month names (3 bytes each x 12 = 36 bytes) and cumulative days before month (non-leap)
ck_months:
    .ascii "janfebmaraprmayjunjulaugsepoctnovdec"
.balign 2
ck_mdays:
    .hword 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334

// Cookie JSON fragments
j_ck_name:
    .ascii "{\042name\042:\042"
j_ck_val:
    .ascii "\042,\042value\042:\042"
j_ck_dom:
    .ascii "\042,\042domain\042:\042"
j_ck_path:
    .ascii "\042,\042path\042:\042"
j_ck_sec:
    .ascii "\042,\042secure\042:"
j_ck_ho:
    .ascii ",\042httpOnly\042:"
j_true:
    .ascii "true"
j_false:
    .ascii "false"

ext_png:
    .ascii ".png"
ctype_png:
    .ascii "image/png"
ctype_html:
    .ascii "text/html"

// Proxy types

// Custom headers (up to 16 x 256 bytes)

// RFC 6265 Cookie Jar (256 entries x 1024 bytes = 256 KB in .bss, 0 bytes on disk)

// Multi-origin Keep-Alive Pool (6 slots x 800 bytes = 4.8 KB in .bss)

.section .data, "aw", %progbits
.balign 4
.balign 4
g_prefer_h3:
    .word 1    // default 1: auto-prefer HTTP/3 (QUIC v1) on public HTTPS:443

.section .bss, "aw", %nobits
.balign 8
.balign 8
// Spinlocks (0 = unlocked, 1 = locked)
g_cookie_lock:
    .skip 4
g_ka_lock:
    .skip 4
g_dns_lock:
    .skip 4
g_br_lock:
    .skip 4
g_br_primed:
    .skip 4
g_storage_lock:
    .skip 4
g_parallel_active:
    .skip 4
g_timeout_ms:
    .skip 4

// Proxy config
.balign 8
g_proxy_type:
    .skip 4    // PROXY_*
g_proxy_port:
    .skip 4
g_proxy_host_len:
    .skip 4
g_proxy_user_len:
    .skip 4
g_proxy_pass_len:
    .skip 4
g_proxy_has_auth:
    .skip 4
g_proxy_b64_len:
    .skip 4
g_proxy_explicit:
    .skip 4
g_proxy_host:
    .skip 256
g_proxy_user:
    .skip 128
g_proxy_pass:
    .skip 128
g_proxy_auth_b64:
    .skip 384

// Custom User-Agent & Custom Headers
.balign 8
g_custom_ua_len:
    .skip 4
g_custom_hdr_count:
    .skip 4
g_custom_ua:
    .skip 256
g_custom_hdrs:
    .skip 4096

// RFC 6265 Cookie Jar + Persistence Path
.balign 8
g_cookie_rr:
    .skip 4
g_cookie_file_len:
    .skip 4
g_cookie_file_path:
    .skip 512
.balign 8
g_cookie_jar:
    .skip 262144

// Thread-safe 6-slot Keep-Alive Connection Pool
.balign 8
g_ka_stamp_ctr:
    .skip 8
g_ka_pool:
    .skip 4800

.section .text, "ax", %progbits
.balign 16

.global http_fetch
.global http_response_free
.global http_fetch_batch_same_origin
.global http_set_prefer_h3
.global http_cookie_set
.global http_cookie_get
.global http_cookie_get_path
.global http_set_proxy
.global http_init_env_proxy
.global http_add_header
.global http_clear_custom_headers
.global http_set_user_agent
.global http_set_timeout_ms
.global http_cookie_init
.global http_cookie_save
.global http_cookie_get_all_json
.global http_cookie_set_cdp
.global http_cookie_delete_cdp
.global http_fetch_parallel

// ============================================================================
// Tiny Atomic Spinlock Helpers (rdi = lock_ptr)
// ============================================================================
spin_lock:
spin_lock.try:
    mov w8, #1
.Lt1:
    ldaxr w14, [x0]
    stlxr w13, w8, [x0]
    cbnz w13, .Lt1
    dmb ish
    mov w8, w14
    cbz w8, spin_lock.acquired
spin_lock.spin:
    yield
    ldar w14, [x0]
    cbnz w14, spin_lock.spin
    b spin_lock.try
spin_lock.acquired:
    return

spin_unlock:
    stlr wzr, [x0]
    return

// Thread-safe DNS wrapper (guards dns.asm static dns_cache)
dns_resolve_locked:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    adrp x0, g_dns_lock
    add x0, x0, :lo12:g_dns_lock
    call spin_lock
    mov x0, x19
    mov x1, x21
    mov x2, x22
    call dns_resolve
    mov x19, x8
    adrp x0, g_dns_lock
    add x0, x0, :lo12:g_dns_lock
    call spin_unlock
    mov x8, x19
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// Configuration Exports: H3, Timeout, User-Agent, Custom Headers, Proxy
// ============================================================================
http_set_prefer_h3:
    adrp x16, g_prefer_h3
    str w0, [x16, :lo12:g_prefer_h3]
    return

http_set_timeout_ms:
    adrp x16, g_timeout_ms
    str w0, [x16, :lo12:g_timeout_ms]
    return

http_set_user_agent:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    cbz x0, http_set_user_agent.clear
    mov x19, x0
    call str_len
    cbz x8, http_set_user_agent.clear
    cmp x8, #255
    b.ls http_set_user_agent.len_ok
    mov w8, #255
http_set_user_agent.len_ok:
    mov x21, x8
    adrp x0, g_custom_ua
    add x0, x0, :lo12:g_custom_ua
    mov x1, x19
    mov x2, x21
    call mem_copy
    adrp x0, g_custom_ua
    add x0, x0, :lo12:g_custom_ua
    strb wzr, [x0, x21]
    adrp x16, g_custom_ua_len
    str w21, [x16, :lo12:g_custom_ua_len]
    b http_set_user_agent.done
http_set_user_agent.clear:
    adrp x16, g_custom_ua_len
    str wzr, [x16, :lo12:g_custom_ua_len]
    adrp x16, g_custom_ua
    strb wzr, [x16, :lo12:g_custom_ua]
http_set_user_agent.done:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

http_clear_custom_headers:
    adrp x16, g_custom_hdr_count
    str wzr, [x16, :lo12:g_custom_hdr_count]
    return

// http_add_header(rdi=hdr_cstr) -> eax = 0 ok, -1 err
http_add_header:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    cbz x0, http_add_header.err
    adrp x16, g_custom_hdr_count
    ldr w8, [x16, :lo12:g_custom_hdr_count]
    cmp w8, #16    // cmp eax, MAX_CUSTOM_HDRS
    b.hs http_add_header.err
    mov x19, x0
    call str_len
// Strip trailing CR/LF
http_add_header.trim_end:
    cbz x8, http_add_header.err
    add x16, x19, x8
    ldrb w3, [x16, #-1]
    and w14, w3, #0xff
    cmp w14, #13
    b.eq http_add_header.dec_len
    and w14, w3, #0xff
    cmp w14, #10
    b.eq http_add_header.dec_len
    b http_add_header.chk_colon
http_add_header.dec_len:
    sub x8, x8, #1
    b http_add_header.trim_end
http_add_header.chk_colon:
    cmp x8, #251
    b.ls http_add_header.len_ok
    mov w8, #251
http_add_header.len_ok:
    mov x21, x8
// Verify ':' present and no embedded CR/LF
    mov w3, #0
    mov w2, #0    // saw_colon = 0
http_add_header.scan:
    cmp x3, x21
    b.hs http_add_header.scan_done
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #13
    b.eq http_add_header.err
    and w14, w8, #0xff
    cmp w14, #10
    b.eq http_add_header.err
    and w14, w8, #0xff
    cmp w14, #58
    b.ne http_add_header.scan_next
    mov w2, #1
http_add_header.scan_next:
    add x3, x3, #1
    b http_add_header.scan
http_add_header.scan_done:
    cbz w2, http_add_header.err

    adrp x16, g_custom_hdr_count
    ldr w8, [x16, :lo12:g_custom_hdr_count]
    lsl x8, x8, #8    // * CHDR_SIZE (256)
    adrp x0, g_custom_hdrs
    add x0, x0, :lo12:g_custom_hdrs
    add x0, x0, x8
    str w21, [x0]    // mov [rdi + CHDR_LEN], r12d
    add x0, x0, #4    // add rdi, CHDR_STR
    mov x1, x19
    mov x2, x21
    str x0, [x28, #-8]!
    call mem_copy
    ldr x0, [x28], #8
    strb wzr, [x0, x21]
    adrp x16, g_custom_hdr_count
    ldr w14, [x16, :lo12:g_custom_hdr_count]
    add w14, w14, #1
    str w14, [x16, :lo12:g_custom_hdr_count]
    mov w8, #0
    b http_add_header.ret
http_add_header.err:
    mov w8, #-1
http_add_header.ret:
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// Internal: http_set_proxy_ex(rdi=proxy_url_cstr, esi=is_explicit) -> eax = 0 ok, -1 err
http_set_proxy:
    mov w1, #1
http_set_proxy_ex:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #312    // [0..255] cred_buf, [256] is_explicit, [264] tmp_num, [272] ptype, [276] def_port
    str w1, [x28, #256]

    cbz x0, http_set_proxy_ex.clear_proxy
    mov x19, x0
    call str_len
    mov x21, x8    // len
// Trim leading/trailing whitespace
http_set_proxy_ex.tl:
    cbz x21, http_set_proxy_ex.clear_proxy
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_set_proxy_ex.tl_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_set_proxy_ex.tl_inc
    b http_set_proxy_ex.tr
http_set_proxy_ex.tl_inc:
    add x19, x19, #1
    sub x21, x21, #1
    b http_set_proxy_ex.tl
http_set_proxy_ex.tr:
    cbz x21, http_set_proxy_ex.clear_proxy
    add x16, x19, x21
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_set_proxy_ex.tr_dec
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_set_proxy_ex.tr_dec
    and w14, w8, #0xff
    cmp w14, #13
    b.eq http_set_proxy_ex.tr_dec
    and w14, w8, #0xff
    cmp w14, #10
    b.eq http_set_proxy_ex.tr_dec
    b http_set_proxy_ex.parse_scheme
http_set_proxy_ex.tr_dec:
    sub x21, x21, #1
    b http_set_proxy_ex.tr

http_set_proxy_ex.clear_proxy:
    adrp x16, g_proxy_type    // mov dword [rel g_proxy_type], PROXY_NONE
    str wzr, [x16, :lo12:g_proxy_type]
    adrp x16, g_proxy_has_auth
    str wzr, [x16, :lo12:g_proxy_has_auth]
    adrp x16, g_proxy_host_len
    str wzr, [x16, :lo12:g_proxy_host_len]
    adrp x16, g_proxy_b64_len
    str wzr, [x16, :lo12:g_proxy_b64_len]
    ldr w14, [x28, #256]
    cbz w14, http_set_proxy_ex.clr_ka
    adrp x16, g_proxy_explicit
    str wzr, [x16, :lo12:g_proxy_explicit]
http_set_proxy_ex.clr_ka:
    call ka_close_all
    mov w8, #0
    b http_set_proxy_ex.ret

http_set_proxy_ex.parse_scheme:
// Check "socks5h://" (10), "socks5://" (9), "http://" (7)
    cmp x21, #10
    b.lo http_set_proxy_ex.chk_s5
    mov x0, x19
    adrp x1, sch_socks5h
    add x1, x1, :lo12:sch_socks5h
    mov w2, #10
    call str_casecmp
    cbnz x8, http_set_proxy_ex.chk_s5
    mov w14, #3    // mov dword [rsp + 272], PROXY_SOCKS5H
    str w14, [x28, #272]
    mov w14, #1080
    str w14, [x28, #276]
    add x19, x19, #10
    sub x21, x21, #10
    b http_set_proxy_ex.parse_auth
http_set_proxy_ex.chk_s5:
    cmp x21, #9
    b.lo http_set_proxy_ex.chk_http
    mov x0, x19
    adrp x1, sch_socks5
    add x1, x1, :lo12:sch_socks5
    mov w2, #9
    call str_casecmp
    cbnz x8, http_set_proxy_ex.chk_http
    mov w14, #2    // mov dword [rsp + 272], PROXY_SOCKS5
    str w14, [x28, #272]
    mov w14, #1080
    str w14, [x28, #276]
    add x19, x19, #9
    sub x21, x21, #9
    b http_set_proxy_ex.parse_auth
http_set_proxy_ex.chk_http:
    cmp x21, #7
    b.lo http_set_proxy_ex.err
    mov x0, x19
    adrp x1, sch_http
    add x1, x1, :lo12:sch_http
    mov w2, #7
    call str_casecmp
    cbnz x8, http_set_proxy_ex.err
    mov w14, #1    // mov dword [rsp + 272], PROXY_HTTP
    str w14, [x28, #272]
    mov w14, #80
    str w14, [x28, #276]
    add x19, x19, #7
    sub x21, x21, #7

http_set_proxy_ex.parse_auth:
// Truncate authority at first '/', '?', '#'
    mov w3, #0
http_set_proxy_ex.auth_end_lp:
    cmp x3, x21
    b.hs http_set_proxy_ex.auth_end_got
    ldrb w8, [x19, x3]
    and w14, w8, #0xff
    cmp w14, #47
    b.eq http_set_proxy_ex.auth_end_got
    and w14, w8, #0xff
    cmp w14, #63
    b.eq http_set_proxy_ex.auth_end_got
    and w14, w8, #0xff
    cmp w14, #35
    b.eq http_set_proxy_ex.auth_end_got
    add x3, x3, #1
    b http_set_proxy_ex.auth_end_lp
http_set_proxy_ex.auth_end_got:
    mov x21, x3
    cbz x21, http_set_proxy_ex.err

// Find last '@' in authority [rbx .. rbx+r12)
    mov x22, #-1    // at_pos
    mov w3, #0
http_set_proxy_ex.find_at:
    cmp x3, x21
    b.hs http_set_proxy_ex.at_done
    ldrb w14, [x19, x3]
    cmp w14, #64
    b.ne http_set_proxy_ex.at_next
    mov x22, x3
http_set_proxy_ex.at_next:
    add x3, x3, #1
    b http_set_proxy_ex.find_at
http_set_proxy_ex.at_done:
    adrp x16, g_proxy_has_auth
    str wzr, [x16, :lo12:g_proxy_has_auth]
    adrp x16, g_proxy_user_len
    str wzr, [x16, :lo12:g_proxy_user_len]
    adrp x16, g_proxy_pass_len
    str wzr, [x16, :lo12:g_proxy_pass_len]
    adrp x16, g_proxy_b64_len
    str wzr, [x16, :lo12:g_proxy_b64_len]
    cmp x22, #0
    b.mi http_set_proxy_ex.parse_hostport

// Credentials in [rbx .. rbx+r13); find first ':'
    mov w23, #0
http_set_proxy_ex.find_c_colon:
    cmp x23, x22
    b.hs http_set_proxy_ex.no_c_colon
    ldrb w14, [x19, x23]
    cmp w14, #58
    b.eq http_set_proxy_ex.got_c_colon
    add x23, x23, #1
    b http_set_proxy_ex.find_c_colon
http_set_proxy_ex.no_c_colon:
    mov x23, x22    // user = whole cred, pass = ""
    mov w24, #0
    b http_set_proxy_ex.copy_creds
http_set_proxy_ex.got_c_colon:
    mov x24, x22
    sub x24, x24, x23
    sub x24, x24, #1    // pass_len
http_set_proxy_ex.copy_creds:
    cmp x23, #127
    b.ls http_set_proxy_ex.ul_ok
    mov w23, #127
http_set_proxy_ex.ul_ok:
    cmp x24, #127
    b.ls http_set_proxy_ex.pl_ok
    mov w24, #127
http_set_proxy_ex.pl_ok:
    adrp x0, g_proxy_user
    add x0, x0, :lo12:g_proxy_user
    mov x1, x19
    mov x2, x23
    call mem_copy
    adrp x0, g_proxy_user
    add x0, x0, :lo12:g_proxy_user
    strb wzr, [x0, x23]
    adrp x16, g_proxy_user_len
    str w23, [x16, :lo12:g_proxy_user_len]

    adrp x0, g_proxy_pass
    add x0, x0, :lo12:g_proxy_pass
    add x1, x19, x23
    add x1, x1, #1
    mov x2, x24
    cbz x24, http_set_proxy_ex.pass_nul
    call mem_copy
http_set_proxy_ex.pass_nul:
    adrp x0, g_proxy_pass
    add x0, x0, :lo12:g_proxy_pass
    strb wzr, [x0, x24]
    adrp x16, g_proxy_pass_len
    str w24, [x16, :lo12:g_proxy_pass_len]

// Build "user:pass" in [rsp+0..255] and Base64-encode to g_proxy_auth_b64
    mov x0, x28
    adrp x1, g_proxy_user
    add x1, x1, :lo12:g_proxy_user
    mov x2, x23
    call mem_copy
    mov w14, #58
    strb w14, [x28, x23]
    add x0, x28, x23
    add x0, x0, #1
    adrp x1, g_proxy_pass
    add x1, x1, :lo12:g_proxy_pass
    mov x2, x24
    cbz x24, http_set_proxy_ex.b64_go
    call mem_copy
http_set_proxy_ex.b64_go:
    add x1, x23, x24
    add x1, x1, #1
    mov x0, x28
    adrp x2, g_proxy_auth_b64
    add x2, x2, :lo12:g_proxy_auth_b64
    mov w3, #383
    call base64_encode
    adrp x16, g_proxy_b64_len
    str w8, [x16, :lo12:g_proxy_b64_len]
    mov w14, #1
    adrp x16, g_proxy_has_auth
    str w14, [x16, :lo12:g_proxy_has_auth]

// Advance past '@'
    add x19, x19, x22
    add x19, x19, #1
    sub x21, x21, x22
    sub x21, x21, #1
    cbz x21, http_set_proxy_ex.err

http_set_proxy_ex.parse_hostport:
// Scan [rbx .. rbx+r12) for ':'
    mov w22, #0
http_set_proxy_ex.find_hp_colon:
    cmp x22, x21
    b.hs http_set_proxy_ex.no_port
    ldrb w14, [x19, x22]
    cmp w14, #58
    b.eq http_set_proxy_ex.got_port
    add x22, x22, #1
    b http_set_proxy_ex.find_hp_colon
http_set_proxy_ex.no_port:
    mov x23, x21    // host_len
    ldr w8, [x28, #276]    // default port
    mov w24, w8
    b http_set_proxy_ex.store_proxy
http_set_proxy_ex.got_port:
    mov x23, x22    // host_len
    mov x1, x21
    sub x1, x1, x22
    sub x1, x1, #1
    cbz x1, http_set_proxy_ex.err
    add x0, x19, x22
    add x0, x0, #1
    add x2, x28, #264
    call dec_to_i64
    cbz x8, http_set_proxy_ex.err
    ldr x8, [x28, #264]
    cmp x8, #1
    b.lt http_set_proxy_ex.err
    mov x13, #65535
    cmp x8, x13
    b.gt http_set_proxy_ex.err
    mov w24, w8

http_set_proxy_ex.store_proxy:
    cbz x23, http_set_proxy_ex.err
    cmp x23, #255
    b.hi http_set_proxy_ex.err
    adrp x0, g_proxy_host
    add x0, x0, :lo12:g_proxy_host
    mov x1, x19
    mov x2, x23
    call mem_copy
    adrp x0, g_proxy_host
    add x0, x0, :lo12:g_proxy_host
    strb wzr, [x0, x23]
    adrp x16, g_proxy_host_len
    str w23, [x16, :lo12:g_proxy_host_len]
    adrp x16, g_proxy_port
    str w24, [x16, :lo12:g_proxy_port]
    ldr w8, [x28, #272]
    adrp x16, g_proxy_type
    str w8, [x16, :lo12:g_proxy_type]
    ldr w14, [x28, #256]
    cbz w14, http_set_proxy_ex.done_ka
    mov w14, #1
    adrp x16, g_proxy_explicit
    str w14, [x16, :lo12:g_proxy_explicit]
http_set_proxy_ex.done_ka:
    call ka_close_all
    mov w8, #0
    b http_set_proxy_ex.ret
http_set_proxy_ex.err:
    mov w8, #-1
http_set_proxy_ex.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// http_init_env_proxy(rdi=envp)
http_init_env_proxy:
    adrp x16, g_proxy_explicit
    ldr w14, [x16, :lo12:g_proxy_explicit]
    cbnz w14, http_init_env_proxy.ret_fast
    cbz x0, http_init_env_proxy.ret_fast
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // 6 env key pointers + align
    mov x21, x0    // envp
    adrp x8, env_p1
    add x8, x8, :lo12:env_p1
    str x8, [x28]
    adrp x8, env_p2
    add x8, x8, :lo12:env_p2
    str x8, [x28, #8]
    adrp x8, env_p3
    add x8, x8, :lo12:env_p3
    str x8, [x28, #16]
    adrp x8, env_p4
    add x8, x8, :lo12:env_p4
    str x8, [x28, #24]
    adrp x8, env_p5
    add x8, x8, :lo12:env_p5
    str x8, [x28, #32]
    adrp x8, env_p6
    add x8, x8, :lo12:env_p6
    str x8, [x28, #40]

    mov w22, #0    // key idx 0..5
http_init_env_proxy.key_lp:
    cmp w22, #6
    b.hs http_init_env_proxy.done
    ldr x23, [x28, x22, lsl #3]    // key_cstr
    mov x0, x23
    call str_len
    mov x24, x8    // key_len

    mov x19, x21    // scan envp
http_init_env_proxy.env_lp:
    ldr x0, [x19]
    cbz x0, http_init_env_proxy.next_key
    mov w3, #0
http_init_env_proxy.cmp_lp:
    cmp x3, x24
    b.hs http_init_env_proxy.matched
    ldrb w14, [x0, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x23, x3]
    cmp w14, w15
    b.ne http_init_env_proxy.env_next
    add x3, x3, #1
    b http_init_env_proxy.cmp_lp
http_init_env_proxy.matched:
    add x0, x0, x24    // value after '='
    ldrb w14, [x0]
    cbz w14, http_init_env_proxy.env_next
    mov w1, #0    // is_explicit = 0
    call http_set_proxy_ex
    cbz w8, http_init_env_proxy.done    // configured!
http_init_env_proxy.env_next:
    add x19, x19, #8
    b http_init_env_proxy.env_lp
http_init_env_proxy.next_key:
    add w22, w22, #1
    b http_init_env_proxy.key_lp
http_init_env_proxy.done:
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
http_init_env_proxy.ret_fast:
    return

// ============================================================================
// RFC 6265 Persistent Cookie Jar (256 entries, Domain/Path/Secure/HttpOnly/Expires/Max-Age)
// ============================================================================

// Internal: cookie_host_matches(rdi=req_host, esi=req_len, rdx=ck_dom, ecx=ck_len, r8d=hostonly) -> eax
cookie_host_matches:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov w21, w1
    mov x22, x2
    mov w23, w3

    cbz w23, cookie_host_matches.no
    cmp w21, w23
    b.lo cookie_host_matches.no
    b.eq cookie_host_matches.exact
    cbnz w4, cookie_host_matches.no    // host-only cookie requires exact host match
    mov w8, w21
    sub w8, w8, w23
    add x16, x19, x8
    ldrb w14, [x16, #-1]
    cmp w14, #46
    b.ne cookie_host_matches.no
    add x0, x19, x8
    mov x1, x22
    mov w2, w23
    call str_casecmp
    cbnz x8, cookie_host_matches.no
    mov w8, #1
    b cookie_host_matches.ret
cookie_host_matches.exact:
    mov x0, x19
    mov x1, x22
    mov w2, w23
    call str_casecmp
    cbnz x8, cookie_host_matches.no
    mov w8, #1
    b cookie_host_matches.ret
cookie_host_matches.no:
    mov w8, #0
cookie_host_matches.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: cookie_path_matches(rdi=req_path, esi=req_len, rdx=ck_path, ecx=ck_len) -> eax
// RFC 6265 Section 5.1.4 path-match
cookie_path_matches:
// Strip query '?' from req_len
    mov w4, #0
cookie_path_matches.q_lp:
    cmp w4, w1
    b.hs cookie_path_matches.q_done
    ldrb w14, [x0, x4]
    cmp w14, #63
    b.eq cookie_path_matches.q_cut
    add w4, w4, #1
    b cookie_path_matches.q_lp
cookie_path_matches.q_cut:
    mov w1, w4
cookie_path_matches.q_done:
    cbz w3, cookie_path_matches.yes
    cmp w1, w3
    b.lo cookie_path_matches.no
// Compare prefix [0..ecx)
    mov w4, #0
cookie_path_matches.cmp_lp:
    cmp w4, w3
    b.hs cookie_path_matches.prefix_ok
    ldrb w14, [x0, x4]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    ldrb w15, [x2, x4]
    cmp w14, w15
    b.ne cookie_path_matches.no
    add w4, w4, #1
    b cookie_path_matches.cmp_lp
cookie_path_matches.prefix_ok:
    cmp w1, w3
    b.eq cookie_path_matches.yes    // exact match
    add x16, x2, x3
    ldrb w14, [x16, #-1]
    cmp w14, #47
    b.eq cookie_path_matches.yes    // ck_path ends with '/'
    ldrb w14, [x0, x3]
    cmp w14, #47
    b.eq cookie_path_matches.yes    // next char in req_path is '/'
cookie_path_matches.no:
    mov w8, #0
    return
cookie_path_matches.yes:
    mov w8, #1
    return

// Internal: cookie_parse_http_date(rdi=str, rsi=len) -> rax = unix_sec (>= 1) or 0 on parse fail
// Parses RFC 1123/850 HTTP-date e.g. "Wed, 21 Oct 2026 07:28:00 GMT"
cookie_parse_http_date:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [0]=day, [8]=mon(0..11), [16]=year, [24]=hms_sec, [32]=tmp
    mov x19, x0
    add x21, x0, x1    // end

// Find first digit (day of month)
cookie_parse_http_date.find_d:
    cmp x19, x21
    b.hs cookie_parse_http_date.fail
    ldrb w8, [x19]
    sub w8, w8, #48
    cmp w8, #9
    b.ls cookie_parse_http_date.got_d
    add x19, x19, #1
    b cookie_parse_http_date.find_d
cookie_parse_http_date.got_d:
    mov x0, x19
    mov x1, x21
    sub x1, x1, x19
    mov x2, x28
    call dec_to_i64
    cbz x8, cookie_parse_http_date.fail
    add x19, x19, x8
// Skip separators (' ', '-')
cookie_parse_http_date.skip_m:
    cmp x19, x21
    b.hs cookie_parse_http_date.fail
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq cookie_parse_http_date.sm_n
    and w14, w8, #0xff
    cmp w14, #45
    b.eq cookie_parse_http_date.sm_n
    b cookie_parse_http_date.got_m
cookie_parse_http_date.sm_n:
    add x19, x19, #1
    b cookie_parse_http_date.skip_m
cookie_parse_http_date.got_m:
    add x8, x19, #3
    cmp x8, x21
    b.hi cookie_parse_http_date.fail
// Match 3-letter month name
    mov w22, #0
cookie_parse_http_date.mon_lp:
    cmp w22, #12
    b.hs cookie_parse_http_date.fail
    mov x0, x19
    adrp x1, ck_months
    add x1, x1, :lo12:ck_months
    mov x13, #3
    mul x8, x22, x13
    add x1, x1, x8
    mov w2, #3
    call str_casecmp
    cbz x8, cookie_parse_http_date.mon_ok
    add w22, w22, #1
    b cookie_parse_http_date.mon_lp
cookie_parse_http_date.mon_ok:
    str x22, [x28, #8]    // month 0..11
    add x19, x19, #3
// Skip to year digits
cookie_parse_http_date.find_y:
    cmp x19, x21
    b.hs cookie_parse_http_date.fail
    ldrb w8, [x19]
    sub w8, w8, #48
    cmp w8, #9
    b.ls cookie_parse_http_date.got_y
    add x19, x19, #1
    b cookie_parse_http_date.find_y
cookie_parse_http_date.got_y:
    mov x0, x19
    mov x1, x21
    sub x1, x1, x19
    add x2, x28, #16
    call dec_to_i64
    cbz x8, cookie_parse_http_date.fail
    add x19, x19, x8
    ldr x8, [x28, #16]
    cmp x8, #100
    b.hs cookie_parse_http_date.y_ok
    cmp x8, #70
    b.hs cookie_parse_http_date.y_1900
    add x8, x8, #2000
    b cookie_parse_http_date.y_set
cookie_parse_http_date.y_1900:
    add x8, x8, #1900
cookie_parse_http_date.y_set:
    str x8, [x28, #16]
cookie_parse_http_date.y_ok:
// Parse HH:MM:SS (optional; default 0)
    str xzr, [x28, #24]
cookie_parse_http_date.find_h:
    cmp x19, x21
    b.hs cookie_parse_http_date.calc_ts
    ldrb w8, [x19]
    sub w8, w8, #48
    cmp w8, #9
    b.ls cookie_parse_http_date.got_h
    add x19, x19, #1
    b cookie_parse_http_date.find_h
cookie_parse_http_date.got_h:
    mov x0, x19
    mov x1, x21
    sub x1, x1, x19
    add x2, x28, #32
    call dec_to_i64
    cbz x8, cookie_parse_http_date.calc_ts
    add x19, x19, x8
    ldr x23, [x28, #32]
    mov x13, #3600
    mul x23, x23, x13
    cmp x19, x21
    b.hs cookie_parse_http_date.hms_done
    ldrb w14, [x19]
    cmp w14, #58
    b.ne cookie_parse_http_date.hms_done
    add x19, x19, #1
    mov x0, x19
    mov x1, x21
    sub x1, x1, x19
    add x2, x28, #32
    call dec_to_i64
    add x19, x19, x8
    ldr x3, [x28, #32]
    mov x13, #60
    mul x3, x3, x13
    add x23, x23, x3
    cmp x19, x21
    b.hs cookie_parse_http_date.hms_done
    ldrb w14, [x19]
    cmp w14, #58
    b.ne cookie_parse_http_date.hms_done
    add x19, x19, #1
    mov x0, x19
    mov x1, x21
    sub x1, x1, x19
    add x2, x28, #32
    call dec_to_i64
    ldr x15, [x28, #32]
    add x23, x23, x15
cookie_parse_http_date.hms_done:
    str x23, [x28, #24]

cookie_parse_http_date.calc_ts:
    ldr x23, [x28, #16]    // year
    cmp x23, #1970
    b.ge cookie_parse_http_date.y_ge_1970
    mov w8, #1    // pre-1970 -> immediately expired (1 <= now)
    b cookie_parse_http_date.ret
cookie_parse_http_date.y_ge_1970:
// Days from 1970 to year: (y-1970)*365 + leap_days(1970..y-1)
// leap_days(y-1) - leap_days(1969) where leap_days(n) = n/4 - n/100 + n/400 (for 1969: 477)
    mov x3, x23
    sub x3, x3, #1970
    mov x13, #365
    mul x3, x3, x13
    sub x8, x23, #1
    mov x4, x8
    lsr x4, x4, #2    // (y-1)/4
    mov w2, #0
    mov w5, #100
    udiv x12, x8, x5    // rax = (y-1)/100
    msub x2, x12, x5, x8
    mov x8, x12
    sub x4, x4, x8
    lsr x8, x8, #2    // (y-1)/400
    add x4, x4, x8
    sub x4, x4, #477    // minus leap_days(1969)
    add x3, x3, x4

// Add cumulative days for month
    ldr x22, [x28, #8]    // mon 0..11
    adrp x4, ck_mdays
    add x4, x4, :lo12:ck_mdays
    ldrh w8, [x4, x22, lsl #1]
    add x3, x3, x8

// Leap day if mon >= 2 and year is leap
    cmp x22, #2
    b.lo cookie_parse_http_date.add_day
    tst x23, #0x3
    b.ne cookie_parse_http_date.add_day
    mov x8, x23
    mov w2, #0
    mov w5, #100
    udiv x12, x8, x5
    msub x2, x12, x5, x8
    mov x8, x12
    cbnz x2, cookie_parse_http_date.is_leap
    tst x8, #0x3
    b.ne cookie_parse_http_date.add_day
cookie_parse_http_date.is_leap:
    add x3, x3, #1
cookie_parse_http_date.add_day:
    ldr x8, [x28]    // day 1..31
    sub x8, x8, #1
    add x3, x3, x8
    movz x13, #0x5180
    movk x13, #0x1, lsl #16
    mul x3, x3, x13
    ldr x15, [x28, #24]
    add x3, x3, x15
    cbnz x3, cookie_parse_http_date.ts_ok
    mov w3, #1    // 1970-01-01 00:00:00 -> return 1 (expired, not 0=session!)
cookie_parse_http_date.ts_ok:
    mov x8, x3
    b cookie_parse_http_date.ret
cookie_parse_http_date.fail:
    mov w8, #0
cookie_parse_http_date.ret:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: cookie_store_locked(rdi=dom, esi=dlen, rdx=path, ecx=plen, r8=name, r9d=nlen,
//                               [rbp+16]=val, [rbp+24]=vlen, [rbp+32]=flags, [rbp+40]=expires, [rbp+48]=delete_now, [rbp+56]=from_http)
// Caller MUST hold g_cookie_lock!
cookie_store_locked:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72
// Save reg args
    str x0, [x28]    // dom
    str x1, [x28, #8]    // dlen
    str x2, [x28, #16]    // path
    str x3, [x28, #24]    // plen
    str x4, [x28, #32]    // name
    str x5, [x28, #40]    // nlen

// Search existing slot matching (dom, path, name) + track first free slot
    adrp x19, g_cookie_jar
    add x19, x19, :lo12:g_cookie_jar
    mov w21, #-1    // match_slot
    mov w22, #-1    // free_slot
    mov w23, #0    // i = 0
cookie_store_locked.scan:
    cmp w23, #256    // cmp r14d, CK_MAX_ENTRIES
    b.hs cookie_store_locked.scan_done
    mov x8, x23
    lsl x8, x8, #10    // * CK_ENTRY_SIZE (1024)
    add x24, x19, x8
    // cmp dword [r15 + CK_USED], 0
    ldr w14, [x24]
    cbnz w14, cookie_store_locked.chk_slot
    cmn w22, #1
    b.ne cookie_store_locked.s_next
    mov w22, w23
    b cookie_store_locked.s_next
cookie_store_locked.chk_slot:
    ldr w8, [x28, #8]
    ldr w14, [x24, #16]    // cmp [r15 + CK_DOM_LEN], eax
    cmp w14, w8
    b.ne cookie_store_locked.s_next
    ldr w8, [x28, #24]
    ldr w14, [x24, #20]    // cmp [r15 + CK_PATH_LEN], eax
    cmp w14, w8
    b.ne cookie_store_locked.s_next
    ldr w8, [x28, #40]
    ldr w14, [x24, #24]    // cmp [r15 + CK_NAME_LEN], eax
    cmp w14, w8
    b.ne cookie_store_locked.s_next
    add x0, x24, #32    // lea rdi, [r15 + CK_DOM]
    ldr x1, [x28]
    ldr w2, [x28, #8]
    call str_casecmp
    cbnz x8, cookie_store_locked.s_next
// Exact compare path and name
    add x0, x24, #160    // lea rdi, [r15 + CK_PATH]
    ldr x1, [x28, #16]
    ldr w3, [x28, #24]
    mov w8, #0
cookie_store_locked.p_cmp:
    cmp w8, w3
    b.hs cookie_store_locked.p_eq
    ldrb w14, [x0, x8]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    ldrb w15, [x1, x8]
    cmp w14, w15
    b.ne cookie_store_locked.s_next
    add w8, w8, #1
    b cookie_store_locked.p_cmp
cookie_store_locked.p_eq:
    add x0, x24, #288    // lea rdi, [r15 + CK_NAME]
    ldr x1, [x28, #32]
    ldr w3, [x28, #40]
    mov w8, #0
cookie_store_locked.n_cmp:
    cmp w8, w3
    b.hs cookie_store_locked.found_match
    ldrb w14, [x0, x8]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    ldrb w15, [x1, x8]
    cmp w14, w15
    b.ne cookie_store_locked.s_next
    add w8, w8, #1
    b cookie_store_locked.n_cmp
cookie_store_locked.found_match:
    mov w21, w23
    b cookie_store_locked.scan_done
cookie_store_locked.s_next:
    add w23, w23, #1
    b cookie_store_locked.scan

cookie_store_locked.scan_done:
// If deleting, clear matched slot and return
    ldr w14, [x20, #48]
    cbz w14, cookie_store_locked.not_del
    cmn w21, #1
    b.eq cookie_store_locked.done
    mov x8, x21
    lsl x8, x8, #10
    add x24, x19, x8
// JS cannot delete an HttpOnly cookie
    ldr w14, [x20, #56]
    cbnz w14, cookie_store_locked.do_del
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_HTTPONLY
    tst w14, #0x2
    b.ne cookie_store_locked.done
cookie_store_locked.do_del:
    str wzr, [x24]    // mov dword [r15 + CK_USED], 0
    b cookie_store_locked.done

cookie_store_locked.not_del:
    cmn w21, #1
    b.ne cookie_store_locked.use_match
    cmn w22, #1
    b.ne cookie_store_locked.use_free
// Round-robin eviction
    adrp x16, g_cookie_rr
    ldr w22, [x16, :lo12:g_cookie_rr]
    adrp x16, g_cookie_rr
    ldr w14, [x16, :lo12:g_cookie_rr]
    add w14, w14, #1
    str w14, [x16, :lo12:g_cookie_rr]
    and w22, w22, #0xff    // and r13d, (CK_MAX_ENTRIES - 1)
cookie_store_locked.use_free:
    mov w21, w22
    b cookie_store_locked.write_slot
cookie_store_locked.use_match:
// RFC 6265: JS (from_http==0) cannot overwrite an existing HttpOnly cookie
    ldr w14, [x20, #56]
    cbnz w14, cookie_store_locked.write_slot
    mov x8, x21
    lsl x8, x8, #10
    add x16, x19, x8    // test dword [rbx + rax + CK_FLAGS], CKF_HTTPONLY
    ldr w14, [x16, #4]
    tst w14, #0x2
    b.ne cookie_store_locked.done

cookie_store_locked.write_slot:
    mov x8, x21
    lsl x8, x8, #10
    add x24, x19, x8
    mov w14, #1    // mov dword [r15 + CK_USED], 1
    str w14, [x24]
    ldr w8, [x20, #32]
    str w8, [x24, #4]    // mov [r15 + CK_FLAGS], eax
    ldr x8, [x20, #40]
    str x8, [x24, #8]    // mov [r15 + CK_EXPIRES], rax

// Copy dom
    ldr x3, [x28, #8]
    cmp x3, #127
    b.ls cookie_store_locked.dl_ok
    mov w3, #127
cookie_store_locked.dl_ok:
    str w3, [x24, #16]    // mov [r15 + CK_DOM_LEN], ecx
    add x0, x24, #32    // lea rdi, [r15 + CK_DOM]
    ldr x1, [x28]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + CK_DOM + rcx], 0
    strb wzr, [x16, #32]

// Copy path
    ldr x3, [x28, #24]
    cmp x3, #127
    b.ls cookie_store_locked.pl_ok
    mov w3, #127
cookie_store_locked.pl_ok:
    str w3, [x24, #20]    // mov [r15 + CK_PATH_LEN], ecx
    add x0, x24, #160    // lea rdi, [r15 + CK_PATH]
    ldr x1, [x28, #16]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + CK_PATH + rcx], 0
    strb wzr, [x16, #160]

// Copy name
    ldr x3, [x28, #40]
    cmp x3, #127
    b.ls cookie_store_locked.nl_ok
    mov w3, #127
cookie_store_locked.nl_ok:
    str w3, [x24, #24]    // mov [r15 + CK_NAME_LEN], ecx
    add x0, x24, #288    // lea rdi, [r15 + CK_NAME]
    ldr x1, [x28, #32]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + CK_NAME + rcx], 0
    strb wzr, [x16, #288]

// Copy val
    ldr x3, [x20, #24]
    cmp x3, #607
    b.ls cookie_store_locked.vl_ok
    mov w3, #607
cookie_store_locked.vl_ok:
    str w3, [x24, #28]    // mov [r15 + CK_VAL_LEN], ecx
    cbz x3, cookie_store_locked.val_nul
    add x0, x24, #416    // lea rdi, [r15 + CK_VAL]
    ldr x1, [x20, #16]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
cookie_store_locked.val_nul:
    add x16, x24, x3    // mov byte [r15 + CK_VAL + rcx], 0
    strb wzr, [x16, #416]

cookie_store_locked.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// http_cookie_set(rdi=host, esi=host_len, rdx=cookie, ecx=cookie_len)
// Public API for JS document.cookie (from_http = 0, default path = "/")
// ----------------------------------------------------------------------------
http_cookie_set:
    str x20, [x28, #-8]!
    mov x20, x28
    mov x4, x2    // cookie
    mov w5, w3    // cookie_len
    adrp x2, ck_slash    // default path "/"
    add x2, x2, :lo12:ck_slash
    mov w3, #1
    sub x28, x28, #16
    str xzr, [x28]    // from_http = 0
    call http_cookie_set_ex
    add x28, x28, #16
    ldr x20, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: http_cookie_set_ex(rdi=host, esi=hlen, rdx=req_path, ecx=rplen,
//                              r8=cookie, r9d=clen, [rbp+16]=from_http)
// Full RFC 6265 Set-Cookie parser: Domain, Path, Max-Age, Expires, Secure, HttpOnly, SameSite.
// ----------------------------------------------------------------------------

http_cookie_set_ex:
    cbz x0, http_cookie_set_ex.ret_fast
    cbz w1, http_cookie_set_ex.ret_fast
    cbz x4, http_cookie_set_ex.ret_fast
    cbz w5, http_cookie_set_ex.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #360    // sub rsp, CKS_FRAME

    str x0, [x20, #-48]    // mov [rbp - CKS_HOST], rdi
    str w1, [x20, #-56]    // mov [rbp - CKS_HLEN], esi
    ldr w8, [x20, #16]
    str w8, [x20, #-60]    // mov [rbp - CKS_FROM_HTTP], eax
    add x8, x4, x5
    str x8, [x20, #-64]    // mov [rbp - CKS_END], rax
    mov w14, #4    // mov dword [rbp - CKS_FLAGS], CKF_HOSTONLY
    str w14, [x20, #-104]
    str wzr, [x20, #-108]    // mov dword [rbp - CKS_DEL_NOW], 0
    str wzr, [x20, #-112]    // mov dword [rbp - CKS_HAS_MAXAGE], 0
    str xzr, [x20, #-128]    // mov qword [rbp - CKS_EXPIRES], 0

// Initialize default domain = lowercase(host)
    cmp w1, #127
    b.ls http_cookie_set_ex.dl_init
    mov w1, #127
http_cookie_set_ex.dl_init:
    str w1, [x20, #-116]    // mov [rbp - CKS_DOM_LEN], esi
    mov w3, #0
    sub x9, x20, #264    // lea r10, [rbp - CKS_DOM_BUF]
http_cookie_set_ex.lc_h:
    cmp w3, w1
    b.hs http_cookie_set_ex.lc_h_done
    ldrb w8, [x0, x3]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo http_cookie_set_ex.lc_h_st
    and w14, w8, #0xff
    cmp w14, #90
    b.hi http_cookie_set_ex.lc_h_st
    add w14, w8, #32
    bfi x8, x14, #0, #8
http_cookie_set_ex.lc_h_st:
    strb w8, [x9, x3]
    add w3, w3, #1
    b http_cookie_set_ex.lc_h
http_cookie_set_ex.lc_h_done:
    strb wzr, [x9, x3]

// Compute RFC 6265 default path from req_path (rdx, ecx)
    sub x9, x20, #392    // lea r10, [rbp - CKS_PATH_BUF]
    cbz x2, http_cookie_set_ex.def_slash
    cbz w3, http_cookie_set_ex.def_slash
    ldrb w14, [x2]
    cmp w14, #47
    b.ne http_cookie_set_ex.def_slash
// Strip query '?'
    mov w8, #0
http_cookie_set_ex.dp_q:
    cmp w8, w3
    b.hs http_cookie_set_ex.dp_q_done
    ldrb w14, [x2, x8]
    cmp w14, #63
    b.eq http_cookie_set_ex.dp_q_cut
    add w8, w8, #1
    b http_cookie_set_ex.dp_q
http_cookie_set_ex.dp_q_cut:
    mov w3, w8
http_cookie_set_ex.dp_q_done:
// Find last '/' in [0..ecx)
    mov w8, w3
    sub w8, w8, #1
http_cookie_set_ex.dp_sl:
    cmp w8, #0
    b.le http_cookie_set_ex.def_slash
    ldrb w14, [x2, x8]
    cmp w14, #47
    b.eq http_cookie_set_ex.dp_use
    sub w8, w8, #1
    b http_cookie_set_ex.dp_sl
http_cookie_set_ex.dp_use:
    cmp w8, #127
    b.ls http_cookie_set_ex.dp_len_ok
    mov w8, #127
http_cookie_set_ex.dp_len_ok:
    str w8, [x20, #-120]    // mov [rbp - CKS_PATH_LEN], eax
    stp x5, x4, [x28, #-16]!
    mov x0, x9
    mov x1, x2
    mov w2, w8
    str x8, [x28, #-8]!
    call mem_copy
    ldp x8, x5, [x28], #16
    ldr x4, [x28], #8
    sub x9, x20, #392    // lea r10, [rbp - CKS_PATH_BUF]
    strb wzr, [x9, x8]
    b http_cookie_set_ex.parse_nv
http_cookie_set_ex.def_slash:
    mov w14, #47
    strb w14, [x9]
    strb wzr, [x9, #1]
    mov w14, #1    // mov dword [rbp - CKS_PATH_LEN], 1
    str w14, [x20, #-120]

http_cookie_set_ex.parse_nv:
// Parse first segment "name=value" up to ';'
    mov x21, x4    // seg_start
    ldr x22, [x20, #-64]    // mov r13, [rbp - CKS_END]
    mov x23, x21
http_cookie_set_ex.find_s1:
    cmp x23, x22
    b.hs http_cookie_set_ex.got_s1
    ldrb w14, [x23]
    cmp w14, #59
    b.eq http_cookie_set_ex.got_s1
    add x23, x23, #1
    b http_cookie_set_ex.find_s1
http_cookie_set_ex.got_s1:
    mov x24, x23    // next_attr_pos
// Find '=' inside [r12..r14)
    mov x19, x21
http_cookie_set_ex.eq_lp:
    cmp x19, x23
    b.hs http_cookie_set_ex.done    // no '=' -> invalid
    ldrb w14, [x19]
    cmp w14, #61
    b.eq http_cookie_set_ex.got_eq
    add x19, x19, #1
    b http_cookie_set_ex.eq_lp
http_cookie_set_ex.got_eq:
// Trim name [r12..rbx)
    mov x4, x21
    mov x5, x19
http_cookie_set_ex.nt_l:
    cmp x4, x5
    b.hs http_cookie_set_ex.done
    ldrb w14, [x4]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.nt_li
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.nt_li
    b http_cookie_set_ex.nt_r
http_cookie_set_ex.nt_li:
    add x4, x4, #1
    b http_cookie_set_ex.nt_l
http_cookie_set_ex.nt_r:
    cmp x5, x4
    b.ls http_cookie_set_ex.done
    ldrb w14, [x5, #-1]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.nt_rd
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.nt_rd
    b http_cookie_set_ex.nt_ok
http_cookie_set_ex.nt_rd:
    sub x5, x5, #1
    b http_cookie_set_ex.nt_r
http_cookie_set_ex.nt_ok:
    sub x5, x5, x4
    cbz x5, http_cookie_set_ex.done
    str x4, [x20, #-72]    // mov [rbp - CKS_NAME_PTR], r8
    str x5, [x20, #-80]    // mov [rbp - CKS_NAME_LEN], r9

// Trim val [rbx+1..r14)
    add x4, x19, #1
    mov x5, x23
http_cookie_set_ex.vt_l:
    cmp x4, x5
    b.hs http_cookie_set_ex.vt_ok
    ldrb w14, [x4]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.vt_li
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.vt_li
    b http_cookie_set_ex.vt_r
http_cookie_set_ex.vt_li:
    add x4, x4, #1
    b http_cookie_set_ex.vt_l
http_cookie_set_ex.vt_r:
    cmp x5, x4
    b.ls http_cookie_set_ex.vt_ok
    ldrb w14, [x5, #-1]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.vt_rd
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.vt_rd
    b http_cookie_set_ex.vt_ok
http_cookie_set_ex.vt_rd:
    sub x5, x5, #1
    b http_cookie_set_ex.vt_r
http_cookie_set_ex.vt_ok:
    sub x5, x5, x4
    str x4, [x20, #-88]    // mov [rbp - CKS_VAL_PTR], r8
    str x5, [x20, #-96]    // mov [rbp - CKS_VAL_LEN], r9

// Parse attributes loop (r15 points at ';' or end)
http_cookie_set_ex.attr_loop:
    ldr x22, [x20, #-64]    // mov r13, [rbp - CKS_END]
    cmp x24, x22
    b.hs http_cookie_set_ex.attrs_done
    ldrb w14, [x24]
    cmp w14, #59
    b.ne http_cookie_set_ex.attr_seg
    add x24, x24, #1
http_cookie_set_ex.attr_seg:
    mov x21, x24    // attr start
http_cookie_set_ex.attr_semi:
    cmp x24, x22
    b.hs http_cookie_set_ex.attr_got
    ldrb w14, [x24]
    cmp w14, #59
    b.eq http_cookie_set_ex.attr_got
    add x24, x24, #1
    b http_cookie_set_ex.attr_semi
http_cookie_set_ex.attr_got:
// Segment is [r12..r15); split on optional '=' into aname and aval
    mov x23, x24    // seg_end
    mov x19, x21
http_cookie_set_ex.attr_eq:
    cmp x19, x23
    b.hs http_cookie_set_ex.attr_no_eq
    ldrb w14, [x19]
    cmp w14, #61
    b.eq http_cookie_set_ex.attr_has_eq
    add x19, x19, #1
    b http_cookie_set_ex.attr_eq
http_cookie_set_ex.attr_no_eq:
    mov x4, x21    // aname_start
    mov x5, x23    // aname_end
    mov w9, #0    // aval_start = 0
    mov w10, #0    // aval_len = 0
    b http_cookie_set_ex.trim_aname
http_cookie_set_ex.attr_has_eq:
    mov x4, x21
    mov x5, x19
    add x9, x19, #1
    mov x10, x23
// Trim aval [r10..r11)
http_cookie_set_ex.avl:
    cmp x9, x10
    b.hs http_cookie_set_ex.av_done
    ldrb w14, [x9]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.avli
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.avli
    b http_cookie_set_ex.avr
http_cookie_set_ex.avli:
    add x9, x9, #1
    b http_cookie_set_ex.avl
http_cookie_set_ex.avr:
    cmp x10, x9
    b.ls http_cookie_set_ex.av_done
    ldrb w14, [x10, #-1]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.avrd
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.avrd
    b http_cookie_set_ex.av_done
http_cookie_set_ex.avrd:
    sub x10, x10, #1
    b http_cookie_set_ex.avr
http_cookie_set_ex.av_done:
    sub x10, x10, x9

http_cookie_set_ex.trim_aname:
http_cookie_set_ex.anl:
    cmp x4, x5
    b.hs http_cookie_set_ex.attr_loop
    ldrb w14, [x4]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.anli
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.anli
    b http_cookie_set_ex.anr
http_cookie_set_ex.anli:
    add x4, x4, #1
    b http_cookie_set_ex.anl
http_cookie_set_ex.anr:
    cmp x5, x4
    b.ls http_cookie_set_ex.attr_loop
    ldrb w14, [x5, #-1]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_cookie_set_ex.anrd
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_cookie_set_ex.anrd
    b http_cookie_set_ex.an_ready
http_cookie_set_ex.anrd:
    sub x5, x5, #1
    b http_cookie_set_ex.anr
http_cookie_set_ex.an_ready:
    sub x5, x5, x4    // r9 = aname_len, r8 = aname_ptr, r10 = aval_ptr, r11 = aval_len
// Dispatch by length
    cmp x5, #6
    b.eq http_cookie_set_ex.chk_a6
    cmp x5, #4
    b.eq http_cookie_set_ex.chk_a4
    cmp x5, #7
    b.eq http_cookie_set_ex.chk_a7
    cmp x5, #8
    b.eq http_cookie_set_ex.chk_a8
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.chk_a4:
// "Path"
    mov x0, x4
    adrp x1, ck_attr_path
    add x1, x1, :lo12:ck_attr_path
    mov w2, #4
    stp x10, x9, [x28, #-16]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    cbnz x8, http_cookie_set_ex.attr_loop
    cbz x10, http_cookie_set_ex.attr_loop
    ldrb w14, [x9]
    cmp w14, #47
    b.ne http_cookie_set_ex.attr_loop
    cmp x10, #127
    b.ls http_cookie_set_ex.ap_ok
    mov w10, #127
http_cookie_set_ex.ap_ok:
    str w10, [x20, #-120]    // mov [rbp - CKS_PATH_LEN], r11d
    sub x0, x20, #392    // lea rdi, [rbp - CKS_PATH_BUF]
    mov x1, x9
    mov x2, x10
    str x10, [x28, #-8]!
    call mem_copy
    ldr x10, [x28], #8
    sub x0, x20, #392    // lea rdi, [rbp - CKS_PATH_BUF]
    strb wzr, [x0, x10]
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.chk_a6:
// "Domain" or "Secure"
    mov x0, x4
    adrp x1, ck_attr_secure
    add x1, x1, :lo12:ck_attr_secure
    mov w2, #6
    stp x9, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x4, [x28], #8
    cbnz x8, http_cookie_set_ex.chk_dom
    ldr w14, [x20, #-104]    // or dword [rbp - CKS_FLAGS], CKF_SECURE
    orr w14, w14, #0x1
    str w14, [x20, #-104]
    b http_cookie_set_ex.attr_loop
http_cookie_set_ex.chk_dom:
    mov x0, x4
    adrp x1, ck_attr_domain
    add x1, x1, :lo12:ck_attr_domain
    mov w2, #6
    stp x10, x9, [x28, #-16]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    cbnz x8, http_cookie_set_ex.attr_loop
    cbz x10, http_cookie_set_ex.attr_loop
    ldrb w14, [x9]
    cmp w14, #46
    b.ne http_cookie_set_ex.dom_chk
    add x9, x9, #1
    sub x10, x10, #1
    cbz x10, http_cookie_set_ex.attr_loop
http_cookie_set_ex.dom_chk:
// Verify request host matches this Domain= (reject cross-site cookie set!)
    stp x10, x9, [x28, #-16]!
    ldr x0, [x20, #-48]    // mov rdi, [rbp - CKS_HOST]
    ldr w1, [x20, #-56]    // mov esi, [rbp - CKS_HLEN]
    mov x2, x9
    mov w3, w10
    mov w4, #0    // allow suffix match
    call cookie_host_matches
    ldp x10, x9, [x28], #16
    cbz w8, http_cookie_set_ex.done    // RFC 6265: ignore entire cookie on invalid Domain!
    cmp x10, #127
    b.ls http_cookie_set_ex.dl_set
    mov w10, #127
http_cookie_set_ex.dl_set:
    str w10, [x20, #-116]    // mov [rbp - CKS_DOM_LEN], r11d
    ldr w14, [x20, #-104]    // and dword [rbp - CKS_FLAGS], ~CKF_HOSTONLY
    and w14, w14, #0xfffffffb
    str w14, [x20, #-104]
    sub x0, x20, #264    // lea rdi, [rbp - CKS_DOM_BUF]
    mov w3, #0
http_cookie_set_ex.dlc_lp:
    cmp x3, x10
    b.hs http_cookie_set_ex.dlc_done
    ldrb w8, [x9, x3]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo http_cookie_set_ex.dlc_st
    and w14, w8, #0xff
    cmp w14, #90
    b.hi http_cookie_set_ex.dlc_st
    add w14, w8, #32
    bfi x8, x14, #0, #8
http_cookie_set_ex.dlc_st:
    strb w8, [x0, x3]
    add x3, x3, #1
    b http_cookie_set_ex.dlc_lp
http_cookie_set_ex.dlc_done:
    strb wzr, [x0, x10]
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.chk_a7:
// "Max-Age" or "Expires"
    mov x0, x4
    adrp x1, ck_attr_maxage
    add x1, x1, :lo12:ck_attr_maxage
    mov w2, #7
    stp x9, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x4, [x28], #8
    cbnz x8, http_cookie_set_ex.chk_exp
    cbz x10, http_cookie_set_ex.attr_loop
    mov x0, x9
    mov x1, x10
    sub x2, x20, #136    // lea rdx, [rbp - CKS_TMP_NUM]
    call dec_to_i64
    cbz x8, http_cookie_set_ex.attr_loop
    mov w14, #1    // mov dword [rbp - CKS_HAS_MAXAGE], 1
    str w14, [x20, #-112]
    ldr x21, [x20, #-136]    // mov r12, [rbp - CKS_TMP_NUM]
    cmp x21, #0
    b.gt http_cookie_set_ex.ma_pos
    mov w14, #1    // mov dword [rbp - CKS_DEL_NOW], 1
    str w14, [x20, #-108]
    b http_cookie_set_ex.attr_loop
http_cookie_set_ex.ma_pos:
    call sys_now_unix_sec
    add x8, x8, x21
    str x8, [x20, #-128]    // mov [rbp - CKS_EXPIRES], rax
    str wzr, [x20, #-108]    // mov dword [rbp - CKS_DEL_NOW], 0
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.chk_exp:
    mov x0, x4
    adrp x1, ck_attr_expires
    add x1, x1, :lo12:ck_attr_expires
    mov w2, #7
    stp x10, x9, [x28, #-16]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    cbnz x8, http_cookie_set_ex.attr_loop
    // cmp dword [rbp - CKS_HAS_MAXAGE], 0
    ldr w14, [x20, #-112]    // Max-Age takes precedence over Expires
    cbnz w14, http_cookie_set_ex.attr_loop
    cbz x10, http_cookie_set_ex.attr_loop
    mov x0, x9
    mov x1, x10
    call cookie_parse_http_date
    cbz x8, http_cookie_set_ex.attr_loop
    str x8, [x20, #-128]    // mov [rbp - CKS_EXPIRES], rax
    str x8, [x28, #-8]!
    call sys_now_unix_sec
    ldr x3, [x28], #8
    cmp x3, x8
    b.hi http_cookie_set_ex.attr_loop
    mov w14, #1    // mov dword [rbp - CKS_DEL_NOW], 1
    str w14, [x20, #-108]
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.chk_a8:
// "HttpOnly" or "SameSite"
    mov x0, x4
    adrp x1, ck_attr_httponly
    add x1, x1, :lo12:ck_attr_httponly
    mov w2, #8
    stp x9, x4, [x28, #-16]!
    str x10, [x28, #-8]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    ldr x4, [x28], #8
    cbnz x8, http_cookie_set_ex.chk_ss
    // cmp dword [rbp - CKS_FROM_HTTP], 0
    ldr w14, [x20, #-60]    // JS cannot set HttpOnly
    cbz w14, http_cookie_set_ex.attr_loop
    ldr w14, [x20, #-104]    // or dword [rbp - CKS_FLAGS], CKF_HTTPONLY
    orr w14, w14, #0x2
    str w14, [x20, #-104]
    b http_cookie_set_ex.attr_loop
http_cookie_set_ex.chk_ss:
    mov x0, x4
    adrp x1, ck_attr_samesite
    add x1, x1, :lo12:ck_attr_samesite
    mov w2, #8
    stp x10, x9, [x28, #-16]!
    call str_casecmp
    ldp x10, x9, [x28], #16
    cbnz x8, http_cookie_set_ex.attr_loop
    cmp x10, #3
    b.ne http_cookie_set_ex.ss_chk6
    mov x0, x9
    adrp x1, ck_ss_lax
    add x1, x1, :lo12:ck_ss_lax
    mov w2, #3
    call str_casecmp
    cbnz x8, http_cookie_set_ex.attr_loop
    ldr w14, [x20, #-104]    // or dword [rbp - CKS_FLAGS], (1 << CKF_SS_SHIFT)
    orr w14, w14, #0x10
    str w14, [x20, #-104]
    b http_cookie_set_ex.attr_loop
http_cookie_set_ex.ss_chk6:
    cmp x10, #6
    b.ne http_cookie_set_ex.ss_chk4
    mov x0, x9
    adrp x1, ck_ss_strict
    add x1, x1, :lo12:ck_ss_strict
    mov w2, #6
    call str_casecmp
    cbnz x8, http_cookie_set_ex.attr_loop
    ldr w14, [x20, #-104]    // or dword [rbp - CKS_FLAGS], (2 << CKF_SS_SHIFT)
    orr w14, w14, #0x20
    str w14, [x20, #-104]
    b http_cookie_set_ex.attr_loop
http_cookie_set_ex.ss_chk4:
    cmp x10, #4
    b.ne http_cookie_set_ex.attr_loop
    mov x0, x9
    adrp x1, ck_ss_none
    add x1, x1, :lo12:ck_ss_none
    mov w2, #4
    call str_casecmp
    cbnz x8, http_cookie_set_ex.attr_loop
    ldr w14, [x20, #-104]    // or dword [rbp - CKS_FLAGS], (3 << CKF_SS_SHIFT)
    orr w14, w14, #0x30
    str w14, [x20, #-104]
    b http_cookie_set_ex.attr_loop

http_cookie_set_ex.attrs_done:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

// Stack args for cookie_store_locked (6 qwords = 48B, keeps 16B align!)
    sub x28, x28, #48
    ldr x8, [x20, #-88]    // mov rax, [rbp - CKS_VAL_PTR]
    str x8, [x28]
    ldr x8, [x20, #-96]    // mov rax, [rbp - CKS_VAL_LEN]
    str x8, [x28, #8]
    ldr w8, [x20, #-104]    // mov eax, [rbp - CKS_FLAGS]
    str x8, [x28, #16]
    ldr x8, [x20, #-128]    // mov rax, [rbp - CKS_EXPIRES]
    str x8, [x28, #24]
    ldr w8, [x20, #-108]    // mov eax, [rbp - CKS_DEL_NOW]
    str x8, [x28, #32]
    ldr w8, [x20, #-60]    // mov eax, [rbp - CKS_FROM_HTTP]
    str x8, [x28, #40]

    sub x0, x20, #264    // lea rdi, [rbp - CKS_DOM_BUF]
    ldr w1, [x20, #-116]    // mov esi, [rbp - CKS_DOM_LEN]
    sub x2, x20, #392    // lea rdx, [rbp - CKS_PATH_BUF]
    ldr w3, [x20, #-120]    // mov ecx, [rbp - CKS_PATH_LEN]
    ldr x4, [x20, #-72]    // mov r8, [rbp - CKS_NAME_PTR]
    ldr w5, [x20, #-80]    // mov r9d, [rbp - CKS_NAME_LEN]
    call cookie_store_locked
    add x28, x28, #48

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock

// Auto-persist to cookies.txt if initialized
    adrp x16, g_cookie_file_len
    ldr w14, [x16, :lo12:g_cookie_file_len]
    cbz w14, http_cookie_set_ex.done
    call http_cookie_save

http_cookie_set_ex.done:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_cookie_set_ex.ret_fast:
    return

// ----------------------------------------------------------------------------
// Internal: http_cookie_build_ex(rdi=host, esi=hlen, rdx=path_or_null, ecx=plen,
//                                r8d=flags(bit0=is_https, bit1=include_httponly),
//                                r9=out_buf, [rbp+16]=out_cap) -> rax = len
// ----------------------------------------------------------------------------
http_cookie_build_ex:
    mov w8, #0
    cbz x0, http_cookie_build_ex.ret_fast
    cbz w1, http_cookie_build_ex.ret_fast
    cbz x5, http_cookie_build_ex.ret_fast
    ldr w14, [x28, #8]    // out_cap before push rbp
    cmp w14, #0
    b.le http_cookie_build_ex.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56
// [0]=host, [8]=hlen, [16]=path, [24]=plen, [32]=flags, [40]=out_cap, [48]=now_sec
    str x0, [x28]
    str w1, [x28, #8]
    str x2, [x28, #16]
    str w3, [x28, #24]
    str w4, [x28, #32]
    ldr w8, [x20, #16]
    str w8, [x28, #40]
    mov x21, x5    // out_buf
    mov w22, #0    // pos = 0

    call sys_now_unix_sec
    str x8, [x28, #48]

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

    adrp x19, g_cookie_jar
    add x19, x19, :lo12:g_cookie_jar
    mov w23, #0
http_cookie_build_ex.lp:
    cmp w23, #256    // cmp r14d, CK_MAX_ENTRIES
    b.hs http_cookie_build_ex.done
    mov x8, x23
    lsl x8, x8, #10
    add x24, x19, x8
    // cmp dword [r15 + CK_USED], 0
    ldr w14, [x24]
    cbz w14, http_cookie_build_ex.next

// Check expiry
    ldr x8, [x24, #8]    // mov rax, [r15 + CK_EXPIRES]
    cbz x8, http_cookie_build_ex.chk_flags
    ldr x15, [x28, #48]
    cmp x8, x15
    b.hi http_cookie_build_ex.chk_flags
    str wzr, [x24]    // mov dword [r15 + CK_USED], 0  ; lazily expire
    b http_cookie_build_ex.next

http_cookie_build_ex.chk_flags:
    ldr w8, [x24, #4]    // mov eax, [r15 + CK_FLAGS]
// Secure check: if cookie is Secure and request is not HTTPS -> skip (note: for JS include_httponly==0, allow or check?)
    tst w8, #0x1    // test eax, CKF_SECURE
    b.eq http_cookie_build_ex.chk_ho
    ldr w14, [x28, #32]    // is_https
    tst w14, #0x1
    b.eq http_cookie_build_ex.next
http_cookie_build_ex.chk_ho:
// HttpOnly check: strictly hide from JS (bit1 == 0)!
    tst w8, #0x2    // test eax, CKF_HTTPONLY
    b.eq http_cookie_build_ex.chk_dom
    ldr w14, [x28, #32]    // include_httponly
    tst w14, #0x2
    b.eq http_cookie_build_ex.next

http_cookie_build_ex.chk_dom:
    ldr x0, [x28]
    ldr w1, [x28, #8]
    add x2, x24, #32    // lea rdx, [r15 + CK_DOM]
    ldr w3, [x24, #16]    // mov ecx, [r15 + CK_DOM_LEN]
    ldr w4, [x24, #4]    // mov r8d, [r15 + CK_FLAGS]
    and w4, w4, #0x4    // and r8d, CKF_HOSTONLY
    call cookie_host_matches
    cbz w8, http_cookie_build_ex.next

// Path check (if path_or_null != 0)
    ldr x0, [x28, #16]
    cbz x0, http_cookie_build_ex.emit_ck
    ldr w1, [x28, #24]
    add x2, x24, #160    // lea rdx, [r15 + CK_PATH]
    ldr w3, [x24, #20]    // mov ecx, [r15 + CK_PATH_LEN]
    call cookie_path_matches
    cbz w8, http_cookie_build_ex.next

http_cookie_build_ex.emit_ck:
// Need space for optional "; " + name + "=" + val
    ldr w8, [x24, #24]    // mov eax, [r15 + CK_NAME_LEN]
    ldr w15, [x24, #28]    // add eax, [r15 + CK_VAL_LEN]
    add w8, w8, w15
    add w8, w8, #1    // '='
    mov w3, w22
    cbz w3, http_cookie_build_ex.no_sep
    add w3, w3, #2
http_cookie_build_ex.no_sep:
    add w3, w3, w8
    ldr w15, [x28, #40]
    cmp w3, w15
    b.hs http_cookie_build_ex.done
    cbz w22, http_cookie_build_ex.cp_name
    mov w14, #59
    strb w14, [x21, x22]
    mov w14, #32
    add x16, x21, x22
    strb w14, [x16, #1]
    add w22, w22, #2
http_cookie_build_ex.cp_name:
    add x0, x21, x22
    add x1, x24, #288    // lea rsi, [r15 + CK_NAME]
    ldr w2, [x24, #24]    // mov edx, [r15 + CK_NAME_LEN]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add w22, w22, w2
    mov w14, #61
    strb w14, [x21, x22]
    add w22, w22, #1
    ldr w2, [x24, #28]    // mov edx, [r15 + CK_VAL_LEN]
    cbz w2, http_cookie_build_ex.next
    add x0, x21, x22
    add x1, x24, #416    // lea rsi, [r15 + CK_VAL]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add w22, w22, w2
http_cookie_build_ex.next:
    add w23, w23, #1
    b http_cookie_build_ex.lp

http_cookie_build_ex.done:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock
    ldr w15, [x28, #40]
    cmp w22, w15
    b.hs http_cookie_build_ex.ret
    strb wzr, [x21, x22]
http_cookie_build_ex.ret:
    mov w8, w22
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_cookie_build_ex.ret_fast:
    return

// ----------------------------------------------------------------------------
// http_cookie_get(rdi=host, esi=host_len, rdx=out_buf, ecx=out_cap) -> rax = len
// Public API for JS document.cookie: STRICTLY hides HttpOnly cookies!
// ----------------------------------------------------------------------------
http_cookie_get:
    str x20, [x28, #-8]!
    mov x20, x28
    mov x5, x2    // out_buf
    sub x28, x28, #16
    str x3, [x28]    // out_cap
    mov w2, #0    // path = NULL (any path for host)
    mov w3, #0
    mov w4, #1    // bit0=1 (allow reading Secure in JS), bit1=0 (HIDE HttpOnly!)
    call http_cookie_build_ex
    add x28, x28, #16
    ldr x20, [x28], #8
    return

// http_cookie_get_path(rdi=host, rsi=host_len, rdx=path, rcx=path_len, r8=out_buf, r9=out_cap) -> rax=len
http_cookie_get_path:
    str x20, [x28, #-8]!
    mov x20, x28
    sub x28, x28, #16
    str x5, [x28]    // out_cap
    mov x5, x4    // out_buf
    mov w4, #1    // bit0=1 (allow Secure), bit1=0 (HIDE HttpOnly!)
    call http_cookie_build_ex
    add x28, x28, #16
    ldr x20, [x28], #8
    return

// ----------------------------------------------------------------------------
// http_cookie_init(rdi=data_dir_cstr)
// Sets <data_dir>/cookies.txt path and loads existing non-expired cookies.
// ----------------------------------------------------------------------------
http_cookie_init:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // [0..63]=field ptrs/lens (8x8? use stack), [64]=buf, [72]=len, [80]=now, [88]=tmp

    cbz x0, http_cookie_init.clear_path
    mov x19, x0
    call str_len
    cbz x8, http_cookie_init.clear_path
    cmp x8, #490
    b.hi http_cookie_init.clear_path
// Strip trailing '/'
http_cookie_init.strip:
    cmp x8, #1
    b.ls http_cookie_init.build_path
    add x16, x19, x8
    ldrb w14, [x16, #-1]
    cmp w14, #47
    b.ne http_cookie_init.build_path
    sub x8, x8, #1
    b http_cookie_init.strip

http_cookie_init.build_path:
    mov x21, x8
    adrp x0, g_cookie_file_path
    add x0, x0, :lo12:g_cookie_file_path
    mov x1, x19
    mov x2, x21
    call mem_copy
    adrp x0, g_cookie_file_path
    add x0, x0, :lo12:g_cookie_file_path
    add x0, x0, x21
    adrp x1, ck_file_suffix
    add x1, x1, :lo12:ck_file_suffix
    mov w2, #13    // "/cookies.txt\0"
    call mem_copy
    add w21, w21, #12
    adrp x16, g_cookie_file_len
    str w21, [x16, :lo12:g_cookie_file_len]

// Open cookies.txt for reading
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, g_cookie_file_path
    add x1, x1, :lo12:g_cookie_file_path
    mov w2, #0    // O_RDONLY
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi http_cookie_init.done
    mov w21, w8    // fd

// Allocate 128 KB temporary read buffer
    mov w0, #0x20000
    call mem_alloc_pages
    cbz x8, http_cookie_init.close_fd
    str x8, [x28, #64]
    mov x22, x8

    mov w0, w21
    mov x1, x22
    mov w2, #0x1ffff
    call sys_read_full
    mov x23, x8
    mov w0, w21
    call sys_close
    cmp x23, #0
    b.le http_cookie_init.free_buf
    strb wzr, [x22, x23]

    call sys_now_unix_sec
    str x8, [x28, #80]

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

// Parse lines: domain\thostonly\tpath\tsecure\thttponly\texpires\tname\tvalue\n
    mov x19, x22    // p
    add x24, x22, x23    // end
http_cookie_init.line_lp:
    cmp x19, x24
    b.hs http_cookie_init.parse_done
    mov x21, x19    // line_start
http_cookie_init.eol_lp:
    cmp x19, x24
    b.hs http_cookie_init.got_line
    ldrb w14, [x19]
    cmp w14, #10
    b.eq http_cookie_init.got_line
    add x19, x19, #1
    b http_cookie_init.eol_lp
http_cookie_init.got_line:
    mov x22, x19    // line_end
    cmp x19, x24
    b.hs http_cookie_init.chk_cr
    add x19, x19, #1
http_cookie_init.chk_cr:
    cmp x22, x21
    b.ls http_cookie_init.line_lp
    ldrb w14, [x22, #-1]
    cmp w14, #13
    b.ne http_cookie_init.chk_comment
    sub x22, x22, #1
http_cookie_init.chk_comment:
    cmp x22, x21
    b.ls http_cookie_init.line_lp
    ldrb w14, [x21]
    cmp w14, #35
    b.eq http_cookie_init.line_lp

// Split 8 tab-separated fields: f0=dom, f1=hostonly, f2=path, f3=secure, f4=httponly, f5=exp, f6=name, f7=val
// Store ptrs at [rsp+0..56] (wait: only 8 ptrs needed, lengths derived from next-1!)
    mov w3, #0    // field idx 0..7
    mov x4, x21    // cur
http_cookie_init.f_lp:
    str x4, [x28, x3, lsl #3]
    cmp w3, #7
    b.eq http_cookie_init.f_done
http_cookie_init.f_tab:
    cmp x4, x22
    b.hs http_cookie_init.line_lp    // malformed (< 8 fields)
    ldrb w14, [x4]
    cmp w14, #9
    b.eq http_cookie_init.f_got_tab
    add x4, x4, #1
    b http_cookie_init.f_tab
http_cookie_init.f_got_tab:
    strb wzr, [x4]    // NUL-terminate field in-place!
    add x4, x4, #1
    add w3, w3, #1
    b http_cookie_init.f_lp
http_cookie_init.f_done:
    strb wzr, [x22]    // NUL-terminate value

// Parse expires (f5)
    ldr x0, [x28, #40]
    call str_len
    ldr x0, [x28, #40]
    mov x1, x8
    add x2, x28, #88
    call dec_to_i64
    ldr x8, [x28, #88]
    cbz x8, http_cookie_init.exp_ok
    ldr x15, [x28, #80]
    cmp x8, x15
    b.ls http_cookie_init.line_lp    // already expired!
http_cookie_init.exp_ok:
    mov x23, x8    // expires

// Build flags from f1 (hostonly), f3 (secure), f4 (httponly)
    mov w9, #0
    ldr x3, [x28, #8]
    ldrb w14, [x3]
    cmp w14, #49
    b.ne http_cookie_init.fl_sec
    orr w9, w9, #0x4    // or r10d, CKF_HOSTONLY
http_cookie_init.fl_sec:
    ldr x3, [x28, #24]
    ldrb w14, [x3]
    cmp w14, #49
    b.ne http_cookie_init.fl_ho
    orr w9, w9, #0x1    // or r10d, CKF_SECURE
http_cookie_init.fl_ho:
    ldr x3, [x28, #32]
    ldrb w14, [x3]
    cmp w14, #49
    b.ne http_cookie_init.fl_done
    orr w9, w9, #0x2    // or r10d, CKF_HTTPONLY
http_cookie_init.fl_done:
// Compute lengths into callee-saved/stack slots safely (never hold across call!)
    str x9, [x28, #72]    // save flags
    str x23, [x28, #96]    // save expires (preserve [rsp+80]=now_sec!)
    ldr x0, [x28]    // dom
    call str_len
    mov x21, x8    // r12 = dlen
    ldr x0, [x28, #16]    // path
    call str_len
    mov x22, x8    // r13 = plen
    ldr x0, [x28, #48]    // name
    call str_len
    mov x23, x8    // r14 = nlen
    ldr x0, [x28, #56]    // val
    call str_len    // rax = vlen

    cbz x21, http_cookie_init.line_lp
    cbz x23, http_cookie_init.line_lp

    sub x28, x28, #48
    ldr x3, [x28, #104]    // val
    str x3, [x28]
    str x8, [x28, #8]    // vlen
    ldr x3, [x28, #120]    // flags
    str x3, [x28, #16]
    ldr x3, [x28, #144]    // expires
    str x3, [x28, #24]
    str xzr, [x28, #32]    // delete_now = 0
    mov x14, #1    // from_http = 1
    str x14, [x28, #40]
    ldr x0, [x28, #48]    // dom
    mov x1, x21    // dlen
    ldr x2, [x28, #64]    // path
    mov x3, x22    // plen
    ldr x4, [x28, #96]    // name
    mov x5, x23    // nlen
    call cookie_store_locked
    add x28, x28, #48
    b http_cookie_init.line_lp

http_cookie_init.parse_done:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock
http_cookie_init.free_buf:
    ldr x0, [x28, #64]
    mov w1, #0x20000
    call mem_free_pages
    b http_cookie_init.done
http_cookie_init.close_fd:
    mov w0, w21
    call sys_close
    b http_cookie_init.done
http_cookie_init.clear_path:
    adrp x16, g_cookie_file_len
    str wzr, [x16, :lo12:g_cookie_file_len]
http_cookie_init.done:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// http_cookie_save()
// Writes all active non-expired cookies to <data_dir>/cookies.txt.
// ----------------------------------------------------------------------------
http_cookie_save:
    adrp x16, g_cookie_file_len
    ldr w14, [x16, :lo12:g_cookie_file_len]
    cbz w14, http_cookie_save.ret_fast
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [0]=buf, [8]=now, [16..47]=num_str

    mov w0, #0x20000
    call mem_alloc_pages
    cbz x8, http_cookie_save.done
    str x8, [x28]
    mov x21, x8    // out_buf
    mov w22, #0    // pos = 0

    call sys_now_unix_sec
    str x8, [x28, #8]

// Header line
    mov x0, x21
    adrp x1, ck_file_hdr
    add x1, x1, :lo12:ck_file_hdr
    mov w2, #33
    call mem_copy
    mov w22, #33

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

    adrp x19, g_cookie_jar
    add x19, x19, :lo12:g_cookie_jar
    mov w23, #0
http_cookie_save.lp:
    cmp w23, #256    // cmp r14d, CK_MAX_ENTRIES
    b.hs http_cookie_save.unlock
    mov x8, x23
    lsl x8, x8, #10
    add x24, x19, x8
    // cmp dword [r15 + CK_USED], 0
    ldr w14, [x24]
    cbz w14, http_cookie_save.next
    ldr x8, [x24, #8]    // mov rax, [r15 + CK_EXPIRES]
    cbz x8, http_cookie_save.fmt
    ldr x15, [x28, #8]
    cmp x8, x15
    b.ls http_cookie_save.next
http_cookie_save.fmt:
// Ensure room (worst case line < 1050 bytes)
    add x8, x22, #1100
    cmp x8, #131072
    b.hs http_cookie_save.unlock
// dom \t
    add x0, x21, x22
    add x1, x24, #32    // lea rsi, [r15 + CK_DOM]
    ldr w2, [x24, #16]    // mov edx, [r15 + CK_DOM_LEN]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x22, x22, x2
    mov w14, #9
    strb w14, [x21, x22]
    add x22, x22, #1
// hostonly ('1'/'0') \t
    mov w14, #48
    bfi x8, x14, #0, #8
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_HOSTONLY
    tst w14, #0x4
    b.eq http_cookie_save.ho_st
    mov w14, #49
    bfi x8, x14, #0, #8
http_cookie_save.ho_st:
    strb w8, [x21, x22]
    mov w14, #9
    add x16, x21, x22
    strb w14, [x16, #1]
    add x22, x22, #2
// path \t
    add x0, x21, x22
    add x1, x24, #160    // lea rsi, [r15 + CK_PATH]
    ldr w2, [x24, #20]    // mov edx, [r15 + CK_PATH_LEN]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x22, x22, x2
    mov w14, #9
    strb w14, [x21, x22]
    add x22, x22, #1
// secure \t httponly \t
    mov w14, #48
    bfi x8, x14, #0, #8
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_SECURE
    tst w14, #0x1
    b.eq http_cookie_save.sc_st
    mov w14, #49
    bfi x8, x14, #0, #8
http_cookie_save.sc_st:
    strb w8, [x21, x22]
    mov w14, #9
    add x16, x21, x22
    strb w14, [x16, #1]
    mov w14, #48
    bfi x8, x14, #0, #8
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_HTTPONLY
    tst w14, #0x2
    b.eq http_cookie_save.ht_st
    mov w14, #49
    bfi x8, x14, #0, #8
http_cookie_save.ht_st:
    add x16, x21, x22
    strb w8, [x16, #2]
    mov w14, #9
    add x16, x21, x22
    strb w14, [x16, #3]
    add x22, x22, #4
// expires \t
    ldr x0, [x24, #8]    // mov rdi, [r15 + CK_EXPIRES]
    add x1, x28, #16
    call u64_to_dec
    add x0, x21, x22
    add x1, x28, #16
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    add x22, x22, x8
    mov w14, #9
    strb w14, [x21, x22]
    add x22, x22, #1
// name \t val \n
    add x0, x21, x22
    add x1, x24, #288    // lea rsi, [r15 + CK_NAME]
    ldr w2, [x24, #24]    // mov edx, [r15 + CK_NAME_LEN]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x22, x22, x2
    mov w14, #9
    strb w14, [x21, x22]
    add x22, x22, #1
    ldr w2, [x24, #28]    // mov edx, [r15 + CK_VAL_LEN]
    cbz w2, http_cookie_save.nl
    add x0, x21, x22
    add x1, x24, #416    // lea rsi, [r15 + CK_VAL]
    str x2, [x28, #-8]!
    call mem_copy
    ldr x2, [x28], #8
    add x22, x22, x2
http_cookie_save.nl:
    mov w14, #10
    strb w14, [x21, x22]
    add x22, x22, #1
http_cookie_save.next:
    add w23, w23, #1
    b http_cookie_save.lp

http_cookie_save.unlock:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock

// Write out_buf[0..r13) to cookies.txt
    mov w0, #-100    // mov edi, AT_FDCWD
    adrp x1, g_cookie_file_path
    add x1, x1, :lo12:g_cookie_file_path
    mov w2, #577    // mov edx, (O_WRONLY | O_CREAT | O_TRUNC)
    mov w3, #420    // 0644
    call sys_openat
    cmp x8, #0
    b.mi http_cookie_save.free_buf
    mov w23, w8
    mov w0, w23
    mov x1, x21
    mov x2, x22
    call sys_write_all
    mov w0, w23
    call sys_close

http_cookie_save.free_buf:
    ldr x0, [x28]
    mov w1, #0x20000
    call mem_free_pages
http_cookie_save.done:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_cookie_save.ret_fast:
    return

// Internal: ck_json_esc(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8d=slen) -> rax=new_pos
ck_json_esc:
    mov x8, x1
    mov w5, #0
ck_json_esc.lp:
    cmp w5, w4
    b.hs ck_json_esc.done
    ldrb w9, [x3, x5]
    and w14, w9, #0xff
    cmp w14, #34
    b.eq ck_json_esc.esc
    and w14, w9, #0xff
    cmp w14, #92
    b.eq ck_json_esc.esc
    and w14, w9, #0xff
    cmp w14, #32
    b.lo ck_json_esc.skip
    add x10, x8, #1
    cmp x10, x2
    b.hs ck_json_esc.done
    strb w9, [x0, x8]
    add x8, x8, #1
    b ck_json_esc.skip
ck_json_esc.esc:
    add x10, x8, #2
    cmp x10, x2
    b.hs ck_json_esc.done
    mov w14, #92
    strb w14, [x0, x8]
    add x16, x0, x8
    strb w9, [x16, #1]
    add x8, x8, #2
ck_json_esc.skip:
    add w5, w5, #1
    b ck_json_esc.lp
ck_json_esc.done:
    return

// ----------------------------------------------------------------------------
// http_cookie_get_all_json(rdi=out_buf, esi=cap) -> eax = len
// Returns JSON array [{"name":...,"value":...,"domain":...,"path":...,"secure":...,"httpOnly":...}]
// ----------------------------------------------------------------------------
http_cookie_get_all_json:
    mov w8, #0
    cbz x0, http_cookie_get_all_json.ret_fast
    cmp w1, #3
    b.lt http_cookie_get_all_json.ret_fast
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [0]=cap, [8]=now, [16]=cnt

    mov x21, x0    // out_buf
    sxtw x8, w1
    sub x8, x8, #1    // reserve NUL
    str x8, [x28]
    str xzr, [x28, #16]
    call sys_now_unix_sec
    str x8, [x28, #8]

    mov w14, #91
    strb w14, [x21]
    mov w22, #1    // pos = 1

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

    adrp x19, g_cookie_jar
    add x19, x19, :lo12:g_cookie_jar
    mov w23, #0
http_cookie_get_all_json.lp:
    cmp w23, #256    // cmp r14d, CK_MAX_ENTRIES
    b.hs http_cookie_get_all_json.done
    mov x8, x23
    lsl x8, x8, #10
    add x24, x19, x8
    // cmp dword [r15 + CK_USED], 0
    ldr w14, [x24]
    cbz w14, http_cookie_get_all_json.next
    ldr x8, [x24, #8]    // mov rax, [r15 + CK_EXPIRES]
    cbz x8, http_cookie_get_all_json.emit
    ldr x15, [x28, #8]
    cmp x8, x15
    b.ls http_cookie_get_all_json.next
http_cookie_get_all_json.emit:
// Check minimum headroom (~128B + fields)
    ldr x8, [x28]
    sub x8, x8, x22
    cmp x8, #64
    b.lo http_cookie_get_all_json.done
    ldr x14, [x28, #16]
    cbz x14, http_cookie_get_all_json.no_comma
    mov w14, #44
    strb w14, [x21, x22]
    add x22, x22, #1
http_cookie_get_all_json.no_comma:
    ldr x14, [x28, #16]
    add x14, x14, #1
    str x14, [x28, #16]
// {"name":"
    mov x0, x21
    mov x1, x22
    adrp x2, j_ck_name
    add x2, x2, :lo12:j_ck_name
    mov w3, #9
    ldr x4, [x28]
    call buf_append
    mov x0, x21
    mov x1, x8
    ldr x2, [x28]
    add x3, x24, #288    // lea rcx, [r15 + CK_NAME]
    ldr w4, [x24, #24]    // mov r8d, [r15 + CK_NAME_LEN]
    call ck_json_esc
// ","value":"
    mov x0, x21
    mov x1, x8
    adrp x2, j_ck_val
    add x2, x2, :lo12:j_ck_val
    mov w3, #11
    ldr x4, [x28]
    call buf_append
    mov x0, x21
    mov x1, x8
    ldr x2, [x28]
    add x3, x24, #416    // lea rcx, [r15 + CK_VAL]
    ldr w4, [x24, #28]    // mov r8d, [r15 + CK_VAL_LEN]
    call ck_json_esc
// ","domain":"
    mov x0, x21
    mov x1, x8
    adrp x2, j_ck_dom
    add x2, x2, :lo12:j_ck_dom
    mov w3, #12
    ldr x4, [x28]
    call buf_append
    mov x0, x21
    mov x1, x8
    ldr x2, [x28]
    add x3, x24, #32    // lea rcx, [r15 + CK_DOM]
    ldr w4, [x24, #16]    // mov r8d, [r15 + CK_DOM_LEN]
    call ck_json_esc
// ","path":"
    mov x0, x21
    mov x1, x8
    adrp x2, j_ck_path
    add x2, x2, :lo12:j_ck_path
    mov w3, #10
    ldr x4, [x28]
    call buf_append
    mov x0, x21
    mov x1, x8
    ldr x2, [x28]
    add x3, x24, #160    // lea rcx, [r15 + CK_PATH]
    ldr w4, [x24, #20]    // mov r8d, [r15 + CK_PATH_LEN]
    call ck_json_esc
// ","secure":
    mov x0, x21
    mov x1, x8
    adrp x2, j_ck_sec
    add x2, x2, :lo12:j_ck_sec
    mov w3, #11
    ldr x4, [x28]
    call buf_append
    adrp x2, j_false
    add x2, x2, :lo12:j_false
    mov w3, #5
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_SECURE
    tst w14, #0x1
    b.eq http_cookie_get_all_json.sec_emit
    adrp x2, j_true
    add x2, x2, :lo12:j_true
    mov w3, #4
http_cookie_get_all_json.sec_emit:
    mov x0, x21
    mov x1, x8
    ldr x4, [x28]
    call buf_append
// ,"httpOnly":
    mov x0, x21
    mov x1, x8
    adrp x2, j_ck_ho
    add x2, x2, :lo12:j_ck_ho
    mov w3, #12
    ldr x4, [x28]
    call buf_append
    adrp x2, j_false
    add x2, x2, :lo12:j_false
    mov w3, #5
    ldr w14, [x24, #4]    // test dword [r15 + CK_FLAGS], CKF_HTTPONLY
    tst w14, #0x2
    b.eq http_cookie_get_all_json.ho_emit
    adrp x2, j_true
    add x2, x2, :lo12:j_true
    mov w3, #4
http_cookie_get_all_json.ho_emit:
    mov x0, x21
    mov x1, x8
    ldr x4, [x28]
    call buf_append
    mov x22, x8
    ldr x15, [x28]
    cmp x22, x15
    b.hs http_cookie_get_all_json.done
    mov w14, #125
    strb w14, [x21, x22]
    add x22, x22, #1
http_cookie_get_all_json.next:
    add w23, w23, #1
    b http_cookie_get_all_json.lp

http_cookie_get_all_json.done:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock
    ldr x15, [x28]
    cmp x22, x15
    b.hs http_cookie_get_all_json.nul
    mov w14, #93
    strb w14, [x21, x22]
    add x22, x22, #1
http_cookie_get_all_json.nul:
    strb wzr, [x21, x22]
    mov w8, w22
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_cookie_get_all_json.ret_fast:
    return

// ----------------------------------------------------------------------------
// http_cookie_set_cdp(rdi=domain, rsi=path, rdx=name, rcx=val, r8d=flags) -> eax = 0 ok, -1 err
// flags: bit0=Secure, bit1=HttpOnly
// ----------------------------------------------------------------------------
http_cookie_set_cdp:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #168    // [0..127]=dom_lc, [128]=path, [136]=name, [144]=val, [152]=flags, [160]=dlen

    cbz x0, http_cookie_set_cdp.err
    cbz x2, http_cookie_set_cdp.err
    mov x19, x0    // domain
    ldrb w14, [x19]
    cmp w14, #46
    b.ne http_cookie_set_cdp.dom_len
    add x19, x19, #1
http_cookie_set_cdp.dom_len:
    str x1, [x28, #128]    // path
    str x2, [x28, #136]    // name
    str x3, [x28, #144]    // val
    and w4, w4, #0x3    // and r8d, (CKF_SECURE | CKF_HTTPONLY)
    str w4, [x28, #152]

    mov x0, x19
    call str_len
    cbz x8, http_cookie_set_cdp.err
    cmp x8, #127
    b.ls http_cookie_set_cdp.dl_ok
    mov w8, #127
http_cookie_set_cdp.dl_ok:
    str w8, [x28, #160]
    mov w3, #0
http_cookie_set_cdp.lc:
    cmp w3, w8
    b.hs http_cookie_set_cdp.lc_done
    ldrb w2, [x19, x3]
    and w14, w2, #0xff
    cmp w14, #65
    b.lo http_cookie_set_cdp.lc_st
    and w14, w2, #0xff
    cmp w14, #90
    b.hi http_cookie_set_cdp.lc_st
    add w14, w2, #32
    bfi x2, x14, #0, #8
http_cookie_set_cdp.lc_st:
    strb w2, [x28, x3]
    add w3, w3, #1
    b http_cookie_set_cdp.lc
http_cookie_set_cdp.lc_done:
    strb wzr, [x28, x8]

    ldr x21, [x28, #128]
    cbz x21, http_cookie_set_cdp.use_sl
    ldrb w14, [x21]
    cbz w14, http_cookie_set_cdp.use_sl
    mov x0, x21
    call str_len
    mov x22, x8
    b http_cookie_set_cdp.get_nl
http_cookie_set_cdp.use_sl:
    adrp x21, ck_slash
    add x21, x21, :lo12:ck_slash
    mov w22, #1
http_cookie_set_cdp.get_nl:
    ldr x0, [x28, #136]
    call str_len
    cbz x8, http_cookie_set_cdp.err
    mov x23, x8    // nlen
    ldr x24, [x28, #144]
    mov w8, #0
    cbz x24, http_cookie_set_cdp.go_store
    mov x0, x24
    call str_len
http_cookie_set_cdp.go_store:
    mov x19, x8    // vlen
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

    sub x28, x28, #48
    str x24, [x28]    // val
    str x19, [x28, #8]    // vlen
    ldr w8, [x28, #200]
    str x8, [x28, #16]    // flags
    str xzr, [x28, #24]    // expires = 0 (session)
    str xzr, [x28, #32]    // delete_now = 0
    mov x14, #1    // from_http = 1
    str x14, [x28, #40]
    add x0, x28, #48    // dom_lc
    ldr w1, [x28, #208]    // dlen
    mov x2, x21    // path
    mov x3, x22    // plen
    ldr x4, [x28, #184]    // name
    mov x5, x23    // nlen
    call cookie_store_locked
    add x28, x28, #48

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock

    adrp x16, g_cookie_file_len
    ldr w14, [x16, :lo12:g_cookie_file_len]
    cbz w14, http_cookie_set_cdp.ok
    call http_cookie_save
http_cookie_set_cdp.ok:
    mov w8, #0
    b http_cookie_set_cdp.ret
http_cookie_set_cdp.err:
    mov w8, #-1
http_cookie_set_cdp.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// http_cookie_delete_cdp(rdi=name, rsi=domain) -> eax = 0
// ----------------------------------------------------------------------------
http_cookie_delete_cdp:
    cbz x0, http_cookie_delete_cdp.ret_zero
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [0]=name, [8]=nlen, [16]=dlen

    str x0, [x28]
    mov x21, x1    // domain (may be NULL)
    call str_len
    str x8, [x28, #8]
    mov w8, #0
    cbz x21, http_cookie_delete_cdp.dlen_set
    ldrb w14, [x21]
    cmp w14, #46
    b.ne http_cookie_delete_cdp.dlen_go
    add x21, x21, #1
http_cookie_delete_cdp.dlen_go:
    mov x0, x21
    call str_len
http_cookie_delete_cdp.dlen_set:
    str x8, [x28, #16]

    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_lock

    adrp x19, g_cookie_jar
    add x19, x19, :lo12:g_cookie_jar
    mov w23, #0
http_cookie_delete_cdp.lp:
    cmp w23, #256    // cmp r14d, CK_MAX_ENTRIES
    b.hs http_cookie_delete_cdp.unlock
    mov x8, x23
    lsl x8, x8, #10
    add x24, x19, x8
    // cmp dword [r15 + CK_USED], 0
    ldr w14, [x24]
    cbz w14, http_cookie_delete_cdp.next
    ldr w8, [x28, #8]
    ldr w14, [x24, #24]    // cmp [r15 + CK_NAME_LEN], eax
    cmp w14, w8
    b.ne http_cookie_delete_cdp.next
// Exact name match
    ldr x0, [x28]
    add x1, x24, #288    // lea rsi, [r15 + CK_NAME]
    mov w3, #0
http_cookie_delete_cdp.nc:
    cmp w3, w8
    b.hs http_cookie_delete_cdp.name_ok
    ldrb w14, [x0, x3]
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    ldrb w15, [x1, x3]
    cmp w14, w15
    b.ne http_cookie_delete_cdp.next
    add w3, w3, #1
    b http_cookie_delete_cdp.nc
http_cookie_delete_cdp.name_ok:
    ldr w3, [x28, #16]
    cbz w3, http_cookie_delete_cdp.del_slot
    mov x0, x21
    mov w1, w3
    add x2, x24, #32    // lea rdx, [r15 + CK_DOM]
    ldr w3, [x24, #16]    // mov ecx, [r15 + CK_DOM_LEN]
    mov w4, #0
    call cookie_host_matches
    cbz w8, http_cookie_delete_cdp.next
http_cookie_delete_cdp.del_slot:
    str wzr, [x24]    // mov dword [r15 + CK_USED], 0
http_cookie_delete_cdp.next:
    add w23, w23, #1
    b http_cookie_delete_cdp.lp

http_cookie_delete_cdp.unlock:
    adrp x0, g_cookie_lock
    add x0, x0, :lo12:g_cookie_lock
    call spin_unlock
    adrp x16, g_cookie_file_len
    ldr w14, [x16, :lo12:g_cookie_file_len]
    cbz w14, http_cookie_delete_cdp.done
    call http_cookie_save
http_cookie_delete_cdp.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_cookie_delete_cdp.ret_zero:
    mov w8, #0
    return

// ============================================================================
// Response Cleanup & Low-Level I/O / Timeout / Proxy Helpers
// ============================================================================

http_response_free:
    cbz x0, http_response_free.done
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19, #8]    // mov rdi, [rbx + RESP_BODY_PTR]
    ldr x1, [x19, #24]    // mov rsi, [rbx + RESP_BODY_CAP]
    cbz x0, http_response_free.clear
    cbz x1, http_response_free.clear
    call mem_free_pages
http_response_free.clear:
    str xzr, [x19, #8]    // mov qword [rbx + RESP_BODY_PTR], 0
    str xzr, [x19, #16]    // mov qword [rbx + RESP_BODY_LEN], 0
    str xzr, [x19, #24]    // mov qword [rbx + RESP_BODY_CAP], 0
    ldr x19, [x28], #8
http_response_free.done:
    return

// buf_append(rdi=dst, rsi=pos, rdx=src, rcx=len, r8=cap) -> rax=new_pos
buf_append:
    mov x5, x4
    sub x5, x5, x1
    cmp x3, x5
    csel x3, x5, x3, hi
    cbz x3, buf_append.ret_pos
    stp x3, x1, [x28, #-16]!
    add x0, x0, x1
    mov x1, x2
    mov x2, x3
    call mem_copy
    ldp x3, x1, [x28], #16
    add x1, x1, x3
buf_append.ret_pos:
    mov x8, x1
    return

// http_send_all(rdi=fd, rsi=tls_or_null, rdx=buf, rcx=len) -> rax (0 ok, -1 err)
http_send_all:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3
    cbnz x21, http_send_all.tls_loop
    mov x0, x19
    mov x1, x22
    mov x2, x23
    call sys_write_all
    cmp x8, #0
    b.mi http_send_all.err
    mov w8, #0
    b http_send_all.ret
http_send_all.tls_loop:
    cbz x23, http_send_all.ok
    mov x0, x21
    mov x1, x22
    mov x2, x23
    call tls_write
    cmp x8, #0
    b.le http_send_all.err
    add x22, x22, x8
    sub x23, x23, x8
    b http_send_all.tls_loop
http_send_all.ok:
    mov w8, #0
    b http_send_all.ret
http_send_all.err:
    mov x8, #-1
http_send_all.ret:
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// http_poll_read(edi=fd) -> eax = 0 ready, -1 timeout/err
// If g_timeout_ms == 0, returns 0 immediately.
http_poll_read:
    adrp x16, g_timeout_ms
    ldr w8, [x16, :lo12:g_timeout_ms]
    cbz w8, http_poll_read.ok_fast
    str x19, [x28, #-8]!
    sub x28, x28, #16    // pollfd (8B) + align
    mov w19, w8
    str w0, [x28]    // fd
    mov w14, #1
    strh w14, [x28, #4]
    strh wzr, [x28, #6]
http_poll_read.retry:
    mov x0, x28
    mov w1, #1
    mov w2, w19
    call sys_poll
    cmn x8, #4
    b.eq http_poll_read.retry
    cmp x8, #0
    b.le http_poll_read.err
    mov w8, #0
    b http_poll_read.ret
http_poll_read.err:
    mov w8, #-1
http_poll_read.ret:
    add x28, x28, #16
    ldr x19, [x28], #8
    return
http_poll_read.ok_fast:
    mov w8, #0
    return

// http_read_exact_fd(edi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
http_read_exact_fd:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov w19, w0
    mov x21, x1
    mov x22, x2
http_read_exact_fd.lp:
    cbz x22, http_read_exact_fd.ok
    mov w0, w19
    call http_poll_read
    cmp w8, #0
    b.mi http_read_exact_fd.err
    mov w0, w19
    mov x1, x21
    mov x2, x22
    call sys_read
    cmn x8, #4
    b.eq http_read_exact_fd.lp
    cmp x8, #0
    b.le http_read_exact_fd.err
    add x21, x21, x8
    sub x22, x22, x8
    b http_read_exact_fd.lp
http_read_exact_fd.ok:
    mov w8, #0
    b http_read_exact_fd.ret
http_read_exact_fd.err:
    mov x8, #-1
http_read_exact_fd.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// http_connect_tcp(edi=ipv4_netorder, esi=port_hostorder) -> eax = fd or -1
// Enables TCP_NODELAY and honors g_timeout_ms via O_NONBLOCK + sys_poll(POLLOUT).
http_connect_tcp:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #40    // [0..15]=sockaddr, [16..23]=pollfd, [24]=tmp_num, [28]=saved_fl
    mov w21, w0    // ipv4
    mov w22, w1    // port

    mov w0, #2    // mov edi, AF_INET
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi http_connect_tcp.fail
    mov w19, w8    // fd

    mov w14, #1
    str w14, [x28, #24]
    mov w0, w19
    mov w1, #6    // mov esi, IPPROTO_TCP
    mov w2, #1    // mov edx, TCP_NODELAY
    add x3, x28, #24
    mov w4, #4
    call sys_setsockopt

// Non-blocking connect when g_timeout_ms > 0
    mov w23, #0    // used_nonblock = 0
    adrp x16, g_timeout_ms
    ldr w14, [x16, :lo12:g_timeout_ms]
    cbz w14, http_connect_tcp.do_conn
    mov w0, w19
    mov w1, #3    // mov esi, F_GETFL
    mov w2, #0
    call sys_fcntl
    cmp x8, #0
    b.mi http_connect_tcp.do_conn
    str w8, [x28, #28]
    mov w23, #1
    mov w0, w19
    mov w1, #4    // mov esi, F_SETFL
    mov w2, w8
    orr w2, w2, #0x800    // or edx, O_NONBLOCK
    call sys_fcntl

http_connect_tcp.do_conn:
    mov w14, #2    // mov word [rsp + 0], AF_INET
    strh w14, [x28]
    mov w8, w22
    rev16 w14, w8    // htons(port)
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
    str w21, [x28, #4]
    str xzr, [x28, #8]

    mov w0, w19
    mov x1, x28
    mov w2, #16
    call sys_connect
    cbz x8, http_connect_tcp.conn_ok
    cbz w23, http_connect_tcp.close_fail
    cmn x8, #115
    b.eq http_connect_tcp.poll_conn
    cmn x8, #11
    b.ne http_connect_tcp.close_fail

http_connect_tcp.poll_conn:
    str w19, [x28, #16]
    mov w14, #4
    strh w14, [x28, #20]
    strh wzr, [x28, #22]
http_connect_tcp.poll_retry:
    add x0, x28, #16
    mov w1, #1
    adrp x16, g_timeout_ms
    ldr w2, [x16, :lo12:g_timeout_ms]
    call sys_poll
    cmn x8, #4
    b.eq http_connect_tcp.poll_retry
    cmp x8, #0
    b.le http_connect_tcp.close_fail
    ldrh w8, [x28, #22]
    tst w8, #0x18
    b.ne http_connect_tcp.close_fail

http_connect_tcp.conn_ok:
    cbz w23, http_connect_tcp.ret_fd
    mov w0, w19
    mov w1, #4    // mov esi, F_SETFL
    ldr w2, [x28, #28]
    call sys_fcntl
http_connect_tcp.ret_fd:
    mov w8, w19
    b http_connect_tcp.ret
http_connect_tcp.close_fail:
    mov w0, w19
    call sys_close
http_connect_tcp.fail:
    mov w8, #-1
http_connect_tcp.ret:
    add x28, x28, #40
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// Proxy Handshakes: HTTP CONNECT & RFC 1928/1929 SOCKS5 / SOCKS5H
// ----------------------------------------------------------------------------

// proxy_http_connect(edi=fd, rsi=url_struct) -> rax = 0 ok, -1 err
proxy_http_connect:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #1088    // [0..1023]=io_buf, [1024..1055]=num_str, [1056]=tmp
    mov w19, w0    // fd
    mov x21, x1    // Url*

    mov x22, x28    // buf
    mov w23, #0    // pos = 0

// "CONNECT " + host + ":" + port + " HTTP/1.1\r\nHost: " + host + ":" + port + "\r\n"
    mov x0, x22
    mov w1, #0
    adrp x2, str_connect
    add x2, x2, :lo12:str_connect
    mov w3, #8
    mov w4, #1024
    call buf_append
    mov x23, x8

    mov x0, x22
    mov x1, x23
    add x2, x21, #16    // lea rdx, [r12 + URL_HOST]
    ldr w3, [x21, #8]    // mov ecx, [r12 + URL_HOST_LEN]
    mov w4, #1024
    call buf_append
    mov x23, x8
    mov w14, #58
    strb w14, [x22, x23]
    add x23, x23, #1
    ldr w0, [x21, #4]    // mov edi, [r12 + URL_PORT]
    add x1, x28, #1024
    call u64_to_dec
    mov x0, x22
    mov x1, x23
    add x2, x28, #1024
    mov x3, x8
    mov w4, #1024
    call buf_append
    mov x23, x8

    mov x0, x22
    mov x1, x23
    adrp x2, str_http11
    add x2, x2, :lo12:str_http11
    mov w3, #17
    mov w4, #1024
    call buf_append
    mov x23, x8

    mov x0, x22
    mov x1, x23
    add x2, x21, #16    // lea rdx, [r12 + URL_HOST]
    ldr w3, [x21, #8]    // mov ecx, [r12 + URL_HOST_LEN]
    mov w4, #1024
    call buf_append
    mov x23, x8
    mov w14, #58
    strb w14, [x22, x23]
    add x23, x23, #1
    ldr w0, [x21, #4]    // mov edi, [r12 + URL_PORT]
    add x1, x28, #1024
    call u64_to_dec
    mov x0, x22
    mov x1, x23
    add x2, x28, #1024
    mov x3, x8
    mov w4, #1024
    call buf_append
    mov x23, x8

    mov x0, x22
    mov x1, x23
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov w4, #1024
    call buf_append
    mov x23, x8

// Optional Proxy-Authorization: Basic <b64>\r\n
    adrp x16, g_proxy_has_auth
    ldr w14, [x16, :lo12:g_proxy_has_auth]
    cbz w14, proxy_http_connect.end_conn_hdrs
    mov x0, x22
    mov x1, x23
    adrp x2, str_proxy_auth_hdr
    add x2, x2, :lo12:str_proxy_auth_hdr
    mov w3, #27
    mov w4, #1024
    call buf_append
    mov x0, x22
    mov x1, x8
    adrp x2, g_proxy_auth_b64
    add x2, x2, :lo12:g_proxy_auth_b64
    adrp x16, g_proxy_b64_len
    ldr w3, [x16, :lo12:g_proxy_b64_len]
    mov w4, #1024
    call buf_append
    mov x0, x22
    mov x1, x8
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov w4, #1024
    call buf_append
    mov x23, x8

proxy_http_connect.end_conn_hdrs:
    mov x0, x22
    mov x1, x23
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov w4, #1024
    call buf_append
    mov x23, x8

    mov w0, w19
    mov w1, #0
    mov x2, x22
    mov x3, x23
    call http_send_all
    cmp x8, #0
    b.mi proxy_http_connect.fail

// Read proxy response 1 byte at a time until "\r\n\r\n" (never over-read into TLS!)
    mov w23, #0
proxy_http_connect.rd_hdr:
    cmp w23, #1023
    b.hs proxy_http_connect.fail
    mov w0, w19
    add x1, x22, x23
    mov w2, #1
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_http_connect.fail
    add w23, w23, #1
    cmp w23, #4
    b.lo proxy_http_connect.rd_hdr
    add x16, x22, x23    // "\r\n\r\n"
    ldr w14, [x16, #-4]
    movz w13, #0xa0d
    movk w13, #0xa0d, lsl #16
    cmp w14, w13
    b.ne proxy_http_connect.rd_hdr

// Parse HTTP status code (must be 200)
    mov w3, #0
proxy_http_connect.sp_lp:
    cmp w3, w23
    b.hs proxy_http_connect.fail
    ldrb w14, [x22, x3]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #10
    b.eq proxy_http_connect.fail
    and w14, w8, #0xff
    cmp w14, #32
    b.eq proxy_http_connect.got_sp
    add w3, w3, #1
    b proxy_http_connect.sp_lp
proxy_http_connect.got_sp:
    add w3, w3, #1
    add x0, x22, x3
    mov w1, w23
    sub w1, w1, w3
    add x2, x28, #1056
    call dec_to_i64
    cbz x8, proxy_http_connect.fail
    ldr x14, [x28, #1056]
    cmp x14, #200
    b.ne proxy_http_connect.fail
    mov w8, #0
    b proxy_http_connect.ret
proxy_http_connect.fail:
    mov x8, #-1
proxy_http_connect.ret:
    add x28, x28, #1088
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// proxy_socks5_handshake(edi=fd, rsi=url_struct, edx=is_socks5h) -> rax = 0 ok, -1 err
// Full RFC 1928 + RFC 1929 SOCKS5 / SOCKS5H client handshake.
proxy_socks5_handshake:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #304    // [0..287]=pkt, [288]=ipv4
    mov w19, w0    // fd
    mov x21, x1    // Url*
    mov w22, w2    // is_socks5h

// 1. RFC 1928 Greeting
    mov w14, #5    // VER=5
    strb w14, [x28]
    adrp x16, g_proxy_has_auth
    ldr w14, [x16, :lo12:g_proxy_has_auth]
    cbnz w14, proxy_socks5_handshake.greet_auth
    mov w14, #1    // NMETHODS=1
    strb w14, [x28, #1]
    strb wzr, [x28, #2]    // NO AUTH
    mov w3, #3
    b proxy_socks5_handshake.send_greet
proxy_socks5_handshake.greet_auth:
    mov w14, #2    // NMETHODS=2
    strb w14, [x28, #1]
    strb wzr, [x28, #2]    // NO AUTH
    mov w14, #2    // USER/PASS (RFC 1929)
    strb w14, [x28, #3]
    mov w3, #4
proxy_socks5_handshake.send_greet:
    mov w0, w19
    mov w1, #0
    mov x2, x28
    call http_send_all
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail

// Read 2-byte method selection [VER, METHOD]
    mov w0, w19
    mov x1, x28
    mov w2, #2
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail
    ldrb w14, [x28]
    cmp w14, #5
    b.ne proxy_socks5_handshake.fail
    ldrb w8, [x28, #1]
    cbz w8, proxy_socks5_handshake.do_connect    // 0x00 = No auth required
    cmp w8, #2
    b.ne proxy_socks5_handshake.fail    // unsupported / 0xFF rejected

// 2. RFC 1929 Username/Password sub-negotiation
    adrp x16, g_proxy_has_auth
    ldr w14, [x16, :lo12:g_proxy_has_auth]
    cbz w14, proxy_socks5_handshake.fail
    mov w14, #1    // auth sub-negotiation VER=1
    strb w14, [x28]
    adrp x16, g_proxy_user_len
    ldr w23, [x16, :lo12:g_proxy_user_len]
    strb w23, [x28, #1]
    add x0, x28, #2
    adrp x1, g_proxy_user
    add x1, x1, :lo12:g_proxy_user
    mov w2, w23
    cbz w2, proxy_socks5_handshake.auth_pass
    call mem_copy
proxy_socks5_handshake.auth_pass:
    add w4, w23, #2
    adrp x16, g_proxy_pass_len
    ldr w3, [x16, :lo12:g_proxy_pass_len]
    strb w3, [x28, x4]
    add w4, w4, #1
    add x0, x28, x4
    adrp x1, g_proxy_pass
    add x1, x1, :lo12:g_proxy_pass
    mov w2, w3
    stp x3, x4, [x28, #-16]!
    cbz w2, proxy_socks5_handshake.auth_send
    call mem_copy
proxy_socks5_handshake.auth_send:
    ldp x3, x4, [x28], #16
    add w3, w3, w4    // total auth packet len
    mov w0, w19
    mov w1, #0
    mov x2, x28
    call http_send_all
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail

// Read 2-byte auth reply [VER, STATUS]
    mov w0, w19
    mov x1, x28
    mov w2, #2
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail
    // STATUS == 0x00 -> auth success
    ldrb w14, [x28, #1]
    cbnz w14, proxy_socks5_handshake.fail

proxy_socks5_handshake.do_connect:
// 3. RFC 1928 CONNECT request
    mov w14, #5    // VER=5
    strb w14, [x28]
    mov w14, #1    // CMD=CONNECT
    strb w14, [x28, #1]
    strb wzr, [x28, #2]    // RSV=0
    cbnz w22, proxy_socks5_handshake.atyp_domain

// socks5:// -> resolve target locally, ATYP=0x01 (IPv4)
    add x0, x21, #16    // lea rdi, [r12 + URL_HOST]
    ldr w1, [x21, #8]    // mov esi, [r12 + URL_HOST_LEN]
    add x2, x28, #288
    call dns_resolve_locked
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail
    mov w14, #1
    strb w14, [x28, #3]
    ldr w8, [x28, #288]
    str w8, [x28, #4]
    ldr w8, [x21, #4]    // mov eax, [r12 + URL_PORT]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x28, #8]
    mov w3, #10
    b proxy_socks5_handshake.send_conn

proxy_socks5_handshake.atyp_domain:
// socks5h:// -> ATYP=0x03 (remote DNS domain)
    ldr w23, [x21, #8]    // mov r14d, [r12 + URL_HOST_LEN]
    cmp w23, #255
    b.hi proxy_socks5_handshake.fail
    mov w14, #3
    strb w14, [x28, #3]
    strb w23, [x28, #4]
    add x0, x28, #5
    add x1, x21, #16    // lea rsi, [r12 + URL_HOST]
    mov w2, w23
    call mem_copy
    ldr w8, [x21, #4]    // mov eax, [r12 + URL_PORT]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    add x16, x28, x23
    strh w8, [x16, #5]
    add w3, w23, #7

proxy_socks5_handshake.send_conn:
    mov w0, w19
    mov w1, #0
    mov x2, x28
    call http_send_all
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail

// Read 4-byte reply header [VER, REP, RSV, ATYP]
    mov w0, w19
    mov x1, x28
    mov w2, #4
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail
    ldrb w14, [x28]
    cmp w14, #5
    b.ne proxy_socks5_handshake.fail
    // REP == 0x00 (succeeded)
    ldrb w14, [x28, #1]
    cbnz w14, proxy_socks5_handshake.fail

// Drain BND.ADDR + BND.PORT cleanly
    ldrb w8, [x28, #3]
    cmp w8, #1
    b.eq proxy_socks5_handshake.drain_v4
    cmp w8, #4
    b.eq proxy_socks5_handshake.drain_v6
    cmp w8, #3
    b.ne proxy_socks5_handshake.fail
// Domain: read 1 byte len, then len + 2
    mov w0, w19
    mov x1, x28
    mov w2, #1
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail
    ldrb w2, [x28]
    add w2, w2, #2
    b proxy_socks5_handshake.drain_go
proxy_socks5_handshake.drain_v4:
    mov w2, #6
    b proxy_socks5_handshake.drain_go
proxy_socks5_handshake.drain_v6:
    mov w2, #18
proxy_socks5_handshake.drain_go:
    mov w0, w19
    mov x1, x28
    call http_read_exact_fd
    cmp x8, #0
    b.mi proxy_socks5_handshake.fail

    mov w8, #0
    b proxy_socks5_handshake.ret
proxy_socks5_handshake.fail:
    mov x8, #-1
proxy_socks5_handshake.ret:
    add x28, x28, #304
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Thread-Safe 6-Slot Multi-Origin Keep-Alive Connection Pool
// ============================================================================

// Internal: ka_close_slot_unlocked(rdi=slot_ptr)
// Closes H2, TLS, and TCP fd of a single slot and marks KAS_FREE.
ka_close_slot_unlocked:
    str x19, [x28, #-8]!
    mov x19, x0
    // cmp dword [rbx + KAS_STATE], KAS_FREE
    ldr w14, [x19]
    cbz w14, ka_close_slot_unlocked.done
    str wzr, [x19]    // mov dword [rbx + KAS_STATE], KAS_FREE
    // cmp dword [rbx + KAS_IS_H2], 0
    ldr w14, [x19, #20]
    cbz w14, ka_close_slot_unlocked.chk_tls
    // cmp dword [rbx + KAS_H2 + H2CONN_ACTIVE], 0
    ldr w14, [x19, #760]
    cbz w14, ka_close_slot_unlocked.chk_tls
    add x0, x19, #736    // lea rdi, [rbx + KAS_H2]
    call h2_close_conn
ka_close_slot_unlocked.chk_tls:
    str wzr, [x19, #20]    // mov dword [rbx + KAS_IS_H2], 0
    ldr w14, [x19, #4]    // cmp dword [rbx + KAS_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne ka_close_slot_unlocked.close_fd
    // cmp qword [rbx + KAS_TLS + TLS_IO_BUF], 0
    ldr x14, [x19, #640]
    cbz x14, ka_close_slot_unlocked.close_fd
    add x0, x19, #288    // lea rdi, [rbx + KAS_TLS]
    call tls_close
ka_close_slot_unlocked.close_fd:
    ldr w0, [x19, #12]    // mov edi, [rbx + KAS_FD]
    mov w14, #-1    // mov dword [rbx + KAS_FD], -1
    str w14, [x19, #12]
    cmp w0, #0
    b.mi ka_close_slot_unlocked.done
    call sys_close
ka_close_slot_unlocked.done:
    ldr x19, [x28], #8
    return

// Internal: ka_close_all() - closes all IDLE slots in g_ka_pool
ka_close_all:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock
    adrp x19, g_ka_pool
    add x19, x19, :lo12:g_ka_pool
    mov w21, #0
ka_close_all.lp:
    cmp w21, #6    // cmp r12d, KA_POOL_SLOTS
    b.hs ka_close_all.unlock
    mov x13, #800    // imul rax, r12, KAS_SIZE
    mul x8, x21, x13
    add x0, x19, x8
    ldr w14, [x0]    // cmp dword [rdi + KAS_STATE], KAS_IDLE
    cmp w14, #1
    b.ne ka_close_all.next
    call ka_close_slot_unlocked
ka_close_all.next:
    add w21, w21, #1
    b ka_close_all.lp
ka_close_all.unlock:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// Internal: ka_checkout_match(rdi=url_struct, esi=want_h2_only) -> rax = slot_idx (0..5) or -1
// If matched H1 slot: caller takes ownership (slot set KAS_FREE, caller copies fd+tls before unlock?
// Better: for H1, copy into caller's stack inside ka_checkout_h1_or_h2!)
//
// ka_checkout_any(rdi=url_struct, rsi=out_fd_ptr, rdx=out_tls_ptr) -> eax =
//   -1 = miss
//   0..5 = checked out H2 slot index (marked KAS_BUSY_H2, caller uses &g_ka_pool[idx])
//   0x100 = checked out H1 connection (copied into *out_fd_ptr and *out_tls_ptr)
ka_checkout_any:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0    // Url*
    mov x22, x1    // out_fd_ptr
    mov x23, x2    // out_tls_ptr

    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock

    adrp x19, g_ka_pool
    add x19, x19, :lo12:g_ka_pool
    mov w24, #0
ka_checkout_any.lp:
    cmp w24, #6    // cmp r15d, KA_POOL_SLOTS
    b.hs ka_checkout_any.miss
    mov x13, #800    // imul rax, r15, KAS_SIZE
    mul x8, x24, x13
    add x0, x19, x8
    ldr w14, [x0]    // cmp dword [rdi + KAS_STATE], KAS_IDLE
    cmp w14, #1
    b.ne ka_checkout_any.next
    ldr w8, [x21]    // mov eax, [r12 + URL_SCHEME]
    ldr w15, [x0, #4]    // cmp eax, [rdi + KAS_SCHEME]
    cmp w8, w15
    b.ne ka_checkout_any.next
    ldr w8, [x21, #4]    // mov eax, [r12 + URL_PORT]
    ldr w15, [x0, #8]    // cmp eax, [rdi + KAS_PORT]
    cmp w8, w15
    b.ne ka_checkout_any.next
// Ensure 16B alignment when saving rdi across calls
    sub x28, x28, #8
    str x0, [x28, #-8]!
    add x0, x0, #32    // lea rdi, [rdi + KAS_HOST]
    ldr w1, [x0, #-16]    // mov esi, [rdi - KAS_HOST + KAS_HOST_LEN]
    add x2, x21, #16    // lea rdx, [r12 + URL_HOST]
    ldr w3, [x21, #8]    // mov ecx, [r12 + URL_HOST_LEN]
    call str_eq_ci
    ldr x0, [x28], #8
    add x28, x28, #8
    cbz x8, ka_checkout_any.next

// Match! Is it H2 or H1?
    ldr w14, [x0, #20]    // cmp dword [rdi + KAS_IS_H2], 1
    cmp w14, #1
    b.ne ka_checkout_any.take_h1
    ldr w14, [x0, #760]    // cmp dword [rdi + KAS_H2 + H2CONN_ACTIVE], 1
    cmp w14, #1
    b.ne ka_checkout_any.next
    mov w14, #2    // mov dword [rdi + KAS_STATE], KAS_BUSY_H2
    str w14, [x0]
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, w24    // H2 slot idx (0..5)
    b ka_checkout_any.ret

ka_checkout_any.take_h1:
    str wzr, [x0]    // mov dword [rdi + KAS_STATE], KAS_FREE
    ldr w8, [x0, #12]    // mov eax, [rdi + KAS_FD]
    str w8, [x22]
    mov w14, #-1    // mov dword [rdi + KAS_FD], -1
    str w14, [x0, #12]
    ldr w14, [x21]    // cmp dword [r12 + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne ka_checkout_any.h1_done
    sub x28, x28, #8
    str x0, [x28, #-8]!
    mov x1, x0
    add x1, x1, #288    // add rsi, KAS_TLS
    mov x0, x23
    mov w2, #448    // mov edx, TLS_SIZE
    call mem_copy
    ldr x0, [x28], #8
    add x28, x28, #8
    str xzr, [x0, #640]    // mov qword [rdi + KAS_TLS + TLS_IO_BUF], 0
ka_checkout_any.h1_done:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, #256    // H1 checkout marker
    b ka_checkout_any.ret

ka_checkout_any.next:
    add w24, w24, #1
    b ka_checkout_any.lp

ka_checkout_any.miss:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, #-1
ka_checkout_any.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: ka_alloc_slot_locked() -> rax = slot_idx (0..5) or -1 (if all BUSY_H2)
// Caller MUST hold g_ka_lock! Picks FREE slot or evicts oldest IDLE slot.
ka_alloc_slot_locked:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    adrp x19, g_ka_pool
    add x19, x19, :lo12:g_ka_pool
    mov w21, #-1    // best_idle_idx
    mov x22, #-1    // oldest_stamp (u64 max)
    mov w3, #0
ka_alloc_slot_locked.lp:
    cmp w3, #6    // cmp ecx, KA_POOL_SLOTS
    b.hs ka_alloc_slot_locked.evict
    mov x13, #800    // imul rax, rcx, KAS_SIZE
    mul x8, x3, x13
    add x0, x19, x8
    ldr w8, [x0]    // mov eax, [rdi + KAS_STATE]
    // cmp eax, KAS_FREE
    cbz w8, ka_alloc_slot_locked.found_free
    cmp w8, #1    // cmp eax, KAS_IDLE
    b.ne ka_alloc_slot_locked.next
    ldr x8, [x0, #24]    // mov rax, [rdi + KAS_STAMP]
    cmp x8, x22
    b.hs ka_alloc_slot_locked.next
    mov x22, x8
    mov w21, w3
ka_alloc_slot_locked.next:
    add w3, w3, #1
    b ka_alloc_slot_locked.lp
ka_alloc_slot_locked.found_free:
    mov w8, w3
    b ka_alloc_slot_locked.ret
ka_alloc_slot_locked.evict:
    cmn w21, #1
    b.eq ka_alloc_slot_locked.none
    mov x13, #800    // imul rax, r12, KAS_SIZE
    mul x8, x21, x13
    add x0, x19, x8
    call ka_close_slot_unlocked
    mov w8, w21
    b ka_alloc_slot_locked.ret
ka_alloc_slot_locked.none:
    mov w8, #-1
ka_alloc_slot_locked.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: ka_store_h1(rdi=url_struct, esi=fd, rdx=tls_ptr_or_null) -> eax = 0 stored, -1 full
ka_store_h1:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x21, x0    // Url*
    mov w22, w1    // fd
    mov x23, x2    // tls_ptr

    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock
    call ka_alloc_slot_locked
    cmp w8, #0
    b.mi ka_store_h1.full
    mov x13, #800    // imul rbx, rax, KAS_SIZE
    mul x19, x8, x13
    adrp x2, g_ka_pool
    add x2, x2, :lo12:g_ka_pool
    add x19, x19, x2

    ldr w8, [x21]    // mov eax, [r12 + URL_SCHEME]
    str w8, [x19, #4]    // mov [rbx + KAS_SCHEME], eax
    ldr w8, [x21, #4]    // mov eax, [r12 + URL_PORT]
    str w8, [x19, #8]    // mov [rbx + KAS_PORT], eax
    str w22, [x19, #12]    // mov [rbx + KAS_FD], r13d
    str wzr, [x19, #20]    // mov dword [rbx + KAS_IS_H2], 0
    ldr w3, [x21, #8]    // mov ecx, [r12 + URL_HOST_LEN]
    str w3, [x19, #16]    // mov [rbx + KAS_HOST_LEN], ecx
    add x0, x19, #32    // lea rdi, [rbx + KAS_HOST]
    add x1, x21, #16    // lea rsi, [r12 + URL_HOST]
    mov w2, w3
    call mem_copy
    cbz x23, ka_store_h1.mark_idle
    add x0, x19, #288    // lea rdi, [rbx + KAS_TLS]
    mov x1, x23
    mov w2, #448    // mov edx, TLS_SIZE
    call mem_copy
    str xzr, [x23, #352]    // mov qword [r14 + TLS_IO_BUF], 0
ka_store_h1.mark_idle:
    adrp x16, g_ka_stamp_ctr
    ldr x14, [x16, :lo12:g_ka_stamp_ctr]
    add x14, x14, #1
    str x14, [x16, :lo12:g_ka_stamp_ctr]
    adrp x16, g_ka_stamp_ctr
    ldr x8, [x16, :lo12:g_ka_stamp_ctr]
    str x8, [x19, #24]    // mov [rbx + KAS_STAMP], rax
    mov w14, #1    // mov dword [rbx + KAS_STATE], KAS_IDLE
    str w14, [x19]
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, #0
    b ka_store_h1.ret
ka_store_h1.full:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, #-1
ka_store_h1.ret:
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// Internal: ka_install_h2(rdi=url_struct, esi=fd, rdx=tls_ptr) -> eax = slot_idx (0..5, BUSY_H2) or -1
ka_install_h2:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov w22, w1
    mov x23, x2

    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock
    call ka_alloc_slot_locked
    cmp w8, #0
    b.mi ka_install_h2.full
    mov w24, w8
    mov x13, #800    // imul rbx, rax, KAS_SIZE
    mul x19, x8, x13
    adrp x2, g_ka_pool
    add x2, x2, :lo12:g_ka_pool
    add x19, x19, x2

    ldr w8, [x21]    // mov eax, [r12 + URL_SCHEME]
    str w8, [x19, #4]    // mov [rbx + KAS_SCHEME], eax
    ldr w8, [x21, #4]    // mov eax, [r12 + URL_PORT]
    str w8, [x19, #8]    // mov [rbx + KAS_PORT], eax
    str w22, [x19, #12]    // mov [rbx + KAS_FD], r13d
    mov w14, #1    // mov dword [rbx + KAS_IS_H2], 1
    str w14, [x19, #20]
    ldr w3, [x21, #8]    // mov ecx, [r12 + URL_HOST_LEN]
    str w3, [x19, #16]    // mov [rbx + KAS_HOST_LEN], ecx
    add x0, x19, #32    // lea rdi, [rbx + KAS_HOST]
    add x1, x21, #16    // lea rsi, [r12 + URL_HOST]
    mov w2, w3
    call mem_copy
    add x0, x19, #288    // lea rdi, [rbx + KAS_TLS]
    mov x1, x23
    mov w2, #448    // mov edx, TLS_SIZE
    call mem_copy
    str xzr, [x23, #352]    // mov qword [r14 + TLS_IO_BUF], 0
    mov w14, #2    // mov dword [rbx + KAS_STATE], KAS_BUSY_H2
    str w14, [x19]
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock

// Initialize H2 outside lock (we own KAS_BUSY_H2 exclusively!)
    add x0, x19, #736    // lea rdi, [rbx + KAS_H2]
    add x1, x19, #288    // lea rsi, [rbx + KAS_TLS]
    call h2_init_conn
    cmp x8, #0
    b.pl ka_install_h2.ok
// Init failed -> release slot
    mov w0, w24
    mov w1, #0    // force close
    call ka_release_h2
    mov w8, #-1
    b ka_install_h2.ret
ka_install_h2.ok:
    mov w8, w24
    b ka_install_h2.ret
ka_install_h2.full:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    mov w8, #-1
ka_install_h2.ret:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// Internal: ka_release_h2(edi=slot_idx, esi=keep_alive)
ka_release_h2:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov w19, w0
    mov w21, w1
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock
    mov x13, #800    // imul rax, rbx, KAS_SIZE
    mul x8, x19, x13
    adrp x0, g_ka_pool
    add x0, x0, :lo12:g_ka_pool
    add x0, x0, x8
    cbz w21, ka_release_h2.close
    ldr w14, [x0, #760]    // cmp dword [rdi + KAS_H2 + H2CONN_ACTIVE], 1
    cmp w14, #1
    b.ne ka_release_h2.close
    adrp x16, g_ka_stamp_ctr
    ldr x14, [x16, :lo12:g_ka_stamp_ctr]
    add x14, x14, #1
    str x14, [x16, :lo12:g_ka_stamp_ctr]
    adrp x16, g_ka_stamp_ctr
    ldr x8, [x16, :lo12:g_ka_stamp_ctr]
    str x8, [x0, #24]    // mov [rdi + KAS_STAMP], rax
    mov w14, #1    // mov dword [rdi + KAS_STATE], KAS_IDLE
    str w14, [x0]
    b ka_release_h2.unlock
ka_release_h2.close:
    call ka_close_slot_unlocked
ka_release_h2.unlock:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// Internal helper: chunked_is_complete(rdi=body_ptr, rsi=body_len) -> rax
// ----------------------------------------------------------------------------
chunked_is_complete:
    mov x4, x0
    add x5, x0, x1
chunked_is_complete.chunk_loop:
    cmp x4, x5
    b.hs chunked_is_complete.incomplete
    mov x9, x4
chunked_is_complete.find_lf:
    cmp x9, x5
    b.hs chunked_is_complete.incomplete
    ldrb w14, [x9]
    cmp w14, #10
    b.eq chunked_is_complete.got_lf
    add x9, x9, #1
    b chunked_is_complete.find_lf
chunked_is_complete.got_lf:
    mov x2, x4
chunked_is_complete.skip_ws:
    cmp x2, x9
    b.hs chunked_is_complete.incomplete
    ldrb w8, [x2]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq chunked_is_complete.ws_next
    and w14, w8, #0xff
    cmp w14, #9
    b.eq chunked_is_complete.ws_next
    b chunked_is_complete.parse_hex
chunked_is_complete.ws_next:
    add x2, x2, #1
    b chunked_is_complete.skip_ws
chunked_is_complete.parse_hex:
    mov w3, #0
    mov w10, #0
chunked_is_complete.hex_loop:
    cmp x2, x9
    b.hs chunked_is_complete.hex_done
    ldrb w8, [x2]
    and w14, w8, #0xff
    cmp w14, #48
    b.lo chunked_is_complete.hex_done
    and w14, w8, #0xff
    cmp w14, #57
    b.ls chunked_is_complete.hex_dig
    and w14, w8, #0xff
    cmp w14, #97
    b.lo chunked_is_complete.hex_upper
    and w14, w8, #0xff
    cmp w14, #102
    b.hi chunked_is_complete.hex_done
    sub w8, w8, #87
    b chunked_is_complete.hex_acc
chunked_is_complete.hex_upper:
    and w14, w8, #0xff
    cmp w14, #65
    b.lo chunked_is_complete.hex_done
    and w14, w8, #0xff
    cmp w14, #70
    b.hi chunked_is_complete.hex_done
    sub w8, w8, #55
    b chunked_is_complete.hex_acc
chunked_is_complete.hex_dig:
    sub w8, w8, #48
chunked_is_complete.hex_acc:
    lsl x3, x3, #4
    orr x3, x3, x8
    cmp x3, #4194304    // cmp rcx, HTTP_MAX_CAP
    b.hi chunked_is_complete.incomplete
    add w10, w10, #1
    add x2, x2, #1
    b chunked_is_complete.hex_loop
chunked_is_complete.hex_done:
    cbz w10, chunked_is_complete.incomplete
    add x4, x9, #1
    cbz x3, chunked_is_complete.trailer_loop
    mov x8, x5
    sub x8, x8, x4
    cmp x8, x3
    b.ls chunked_is_complete.incomplete
    add x4, x4, x3
    ldrb w14, [x4]
    cmp w14, #13
    b.ne chunked_is_complete.chk_lf
    add x4, x4, #1
    cmp x4, x5
    b.hs chunked_is_complete.incomplete
    ldrb w14, [x4]
    cmp w14, #10
    b.ne chunked_is_complete.incomplete
    add x4, x4, #1
    b chunked_is_complete.chunk_loop
chunked_is_complete.chk_lf:
    ldrb w14, [x4]
    cmp w14, #10
    b.ne chunked_is_complete.incomplete
    add x4, x4, #1
    b chunked_is_complete.chunk_loop
chunked_is_complete.trailer_loop:
    cmp x4, x5
    b.hs chunked_is_complete.incomplete
    ldrb w8, [x4]
    and w14, w8, #0xff
    cmp w14, #10
    b.eq chunked_is_complete.done_lf
    and w14, w8, #0xff
    cmp w14, #13
    b.eq chunked_is_complete.chk_done_crlf
chunked_is_complete.tr_scan:
    add x4, x4, #1
    cmp x4, x5
    b.hs chunked_is_complete.incomplete
    ldrb w14, [x4]
    cmp w14, #10
    b.ne chunked_is_complete.tr_scan
    add x4, x4, #1
    b chunked_is_complete.trailer_loop
chunked_is_complete.chk_done_crlf:
    add x8, x4, #1
    cmp x8, x5
    b.hs chunked_is_complete.incomplete
    ldrb w14, [x8]
    cmp w14, #10
    b.ne chunked_is_complete.incomplete
    add x4, x8, #1
    b chunked_is_complete.complete
chunked_is_complete.done_lf:
    add x4, x4, #1
chunked_is_complete.complete:
    mov x8, x4
    sub x8, x8, x0
    return
chunked_is_complete.incomplete:
    mov w8, #0
    return

// ============================================================================
// http_fetch(rdi=url_str, rsi=url_len, rdx=method, rcx=post_body, r8=post_len, r9=out_resp_ptr) -> rax
// Returns 0 on success, -1 on error, -2 if blocked by MV3 DNR.
// Thread-safe: all per-request state is on stack; shared pools/caches are locked.
// ============================================================================

http_fetch:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #8192    // sub rsp, H_FRAME
    sub x28, x28, #328

    mov x21, x0
    mov x22, x1
    str x2, [x20, #-56]    // mov [rbp - H_METHOD], rdx
    str x3, [x20, #-64]    // mov [rbp - H_POST_BODY], rcx
    str x4, [x20, #-72]    // mov [rbp - H_POST_LEN], r8
    str x5, [x20, #-80]    // mov [rbp - H_RESP], r9
    str wzr, [x20, #-96]    // mov dword [rbp - H_REDIR_CNT], 0
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]
    mov w14, #-1    // mov dword [rbp - H_H2_SLOT], -1
    str w14, [x20, #-236]
    str wzr, [x20, #-104]    // mov dword [rbp - H_USED_TLS], 0
    str wzr, [x20, #-220]    // mov dword [rbp - H_DNS_US], 0
    str wzr, [x20, #-224]    // mov dword [rbp - H_TLS_US], 0
    str wzr, [x20, #-228]    // mov dword [rbp - H_CERT_OK], 0
    str wzr, [x20, #-232]    // mov dword [rbp - H_USED_PQ], 0
    str xzr, [x20, #-216]    // mov qword [rbp - H_WIRE_LEN], 0
    str xzr, [x20, #-160]    // mov qword [rbp - H_BUF_PTR], 0
    str xzr, [x20, #-168]    // mov qword [rbp - H_BUF_CAP], 0

    cbz x21, http_fetch.fail
    cbz x22, http_fetch.fail
    cbz x5, http_fetch.fail

    mov x0, x5
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero

    call sys_now_us
    str x8, [x20, #-48]    // mov [rbp - H_START_US], rax

    cmp x22, #1023    // cmp r13, URL_MAX_LEN - 1
    b.lo http_fetch.u_ok
    mov w22, #1023    // mov r13, URL_MAX_LEN - 1
http_fetch.u_ok:
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    mov x1, x21
    mov x2, x22
    call mem_copy
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    strb wzr, [x0, x22]
    str x22, [x20, #-88]    // mov [rbp - H_CUR_URL_LEN], r13

http_fetch.fetch_loop:
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]
    mov w14, #-1    // mov dword [rbp - H_H2_SLOT], -1
    str w14, [x20, #-236]
    str wzr, [x20, #-104]    // mov dword [rbp - H_USED_TLS], 0
    str xzr, [x20, #-160]    // mov qword [rbp - H_BUF_PTR], 0
    str xzr, [x20, #-168]    // mov qword [rbp - H_BUF_CAP], 0

// Chrome Manifest V3 declarativeNetRequest filter
    call ext_get_loaded_count
    cbz w8, http_fetch.mv3_allow
    sub x28, x28, #1024    // sub rsp, URL_MAX_LEN
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr x1, [x20, #-88]    // mov rsi, [rbp - H_CUR_URL_LEN]
    mov w2, #5
    mov x3, x28
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call ext_check_request
    cmp w8, #1
    b.eq http_fetch.mv3_blocked
    cmp w8, #2
    b.ne http_fetch.mv3_allow_pop
    mov x0, x28
    call str_len
    cmp x8, #1023    // cmp rax, URL_MAX_LEN - 1
    b.lo http_fetch.mv3_rlen_ok
    mov w8, #1023    // mov rax, URL_MAX_LEN - 1
http_fetch.mv3_rlen_ok:
    str x8, [x20, #-88]    // mov [rbp - H_CUR_URL_LEN], rax
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    mov x1, x28
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    strb wzr, [x0, x8]
http_fetch.mv3_allow_pop:
    add x28, x28, #1024    // add rsp, URL_MAX_LEN
    b http_fetch.mv3_allow
http_fetch.mv3_blocked:
    add x28, x28, #1024    // add rsp, URL_MAX_LEN
    ldr x5, [x20, #-80]    // mov r9, [rbp - H_RESP]
    str wzr, [x5]    // mov dword [r9 + RESP_STATUS], 0
    mov w14, #4    // mov dword [r9 + RESP_CERT_VERIFIED], 4
    str w14, [x5, #1284]
    ldr x8, [x20, #-88]    // mov rax, [rbp - H_CUR_URL_LEN]
    str w8, [x5, #40]    // mov [r9 + RESP_FINAL_URL_LEN], eax
    add x0, x5, #48    // lea rdi, [r9 + RESP_FINAL_URL]
    sub x1, x20, #2888    // lea rsi, [rbp - H_CUR_URL]
    mov x2, x8
    call mem_copy
    mov x8, #-2
    b http_fetch.ret
http_fetch.mv3_allow:

    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr x1, [x20, #-88]    // mov rsi, [rbp - H_CUR_URL_LEN]
    sub x2, x20, #1864    // lea rdx, [rbp - H_URL_STRUCT]
    call url_parse
    cmp x8, #0
    b.mi http_fetch.fail

    sub x19, x20, #1864    // lea rbx, [rbp - H_URL_STRUCT]
    ldr w8, [x19]    // mov eax, [rbx + URL_SCHEME]
    cmp w8, #3    // cmp eax, SCHEME_FILE
    b.eq http_fetch.handle_file
    cmp w8, #1    // cmp eax, SCHEME_HTTP
    b.eq http_fetch.handle_net
    cmp w8, #2    // cmp eax, SCHEME_HTTPS
    b.eq http_fetch.handle_net
    b http_fetch.fail

// ----------------------------------------------------------------------------
// file:// handler
// ----------------------------------------------------------------------------
http_fetch.handle_file:
    mov w0, #-100    // mov edi, AT_FDCWD
    add x1, x19, #272    // lea rsi, [rbx + URL_PATH]
    mov w2, #0
    mov w3, #0
    call sys_openat
    cmp x8, #0
    b.mi http_fetch.fail
    mov w21, w8

    mov w0, w21
    sub x1, x20, #4096    // lea rsi, [rbp - H_REQ_BUF]
    sub x1, x1, #3912
    call sys_fstat
    cmp x8, #0
    b.mi http_fetch.file_close_fail
    sub x16, x20, #4096    // mov r13, [rbp - H_REQ_BUF + STAT_ST_SIZE]
    sub x16, x16, #3864
    ldr x22, [x16]
    cmp x22, #0
    b.mi http_fetch.file_close_fail
    cmp x22, #4194304    // cmp r13, HTTP_MAX_CAP
    b.hi http_fetch.file_close_fail

    add x23, x22, #1
    add x23, x23, #4095
    and x23, x23, #0xfffffffffffff000
    mov x0, x23
    call mem_alloc_pages
    cbz x8, http_fetch.file_close_fail
    mov x24, x8

    cbz x22, http_fetch.file_read_done
    mov w0, w21
    mov x1, x24
    mov x2, x22
    call sys_read_full
    cmp x8, #0
    b.mi http_fetch.file_free_fail
    mov x22, x8
http_fetch.file_read_done:
    mov w0, w21
    call sys_close
    strb wzr, [x24, x22]

    ldr x21, [x20, #-80]    // mov r12, [rbp - H_RESP]
    mov w14, #200    // mov dword [r12 + RESP_STATUS], 200
    str w14, [x21]
    str x22, [x21, #1296]    // mov [r12 + RESP_RAW_WIRE_LEN], r13
    str x24, [x21, #8]    // mov [r12 + RESP_BODY_PTR], r15
    str x22, [x21, #16]    // mov [r12 + RESP_BODY_LEN], r13
    str x23, [x21, #24]    // mov [r12 + RESP_BODY_CAP], r14

    ldr x3, [x20, #-88]    // mov rcx, [rbp - H_CUR_URL_LEN]
    add x0, x21, #48    // lea rdi, [r12 + RESP_FINAL_URL]
    sub x1, x20, #2888    // lea rsi, [rbp - H_CUR_URL]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x21, x3    // mov byte [r12 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]
    str w3, [x21, #40]    // mov [r12 + RESP_FINAL_URL_LEN], ecx

    ldr w8, [x19, #12]    // mov eax, [rbx + URL_PATH_LEN]
    cmp w8, #4
    b.lo http_fetch.file_html
    add x0, x19, #272    // lea rdi, [rbx + URL_PATH]
    add x0, x0, x8
    sub x0, x0, #4
    adrp x1, ext_png
    add x1, x1, :lo12:ext_png
    mov w2, #4
    call str_casecmp
    cbnz x8, http_fetch.file_html
    add x0, x21, #1072    // lea rdi, [r12 + RESP_CTYPE]
    adrp x1, ctype_png
    add x1, x1, :lo12:ctype_png
    mov w2, #9
    call mem_copy
    strb wzr, [x21, #1081]    // mov byte [r12 + RESP_CTYPE + 9], 0
    mov w14, #9    // mov dword [r12 + RESP_CTYPE_LEN], 9
    str w14, [x21, #44]
    b http_fetch.file_done
http_fetch.file_html:
    add x0, x21, #1072    // lea rdi, [r12 + RESP_CTYPE]
    adrp x1, ctype_html
    add x1, x1, :lo12:ctype_html
    mov w2, #9
    call mem_copy
    strb wzr, [x21, #1081]    // mov byte [r12 + RESP_CTYPE + 9], 0
    mov w14, #9    // mov dword [r12 + RESP_CTYPE_LEN], 9
    str w14, [x21, #44]
http_fetch.file_done:
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x21, #32]    // mov [r12 + RESP_ELAPSED_US], rax
    mov w8, #0
    b http_fetch.ret

http_fetch.file_free_fail:
    mov x0, x24
    mov x1, x23
    call mem_free_pages
http_fetch.file_close_fail:
    mov w0, w21
    call sys_close
    b http_fetch.fail

// ----------------------------------------------------------------------------
// http:// and https:// handler
// ----------------------------------------------------------------------------
http_fetch.handle_net:
    str wzr, [x20, #-128]    // mov dword [rbp - H_FLAGS], 0
    sub x16, x20, #4096    // mov dword [rbp - H_USED_BR], 0
    sub x16, x16, #3932
    str wzr, [x16]
    sub x16, x20, #4096    // mov dword [rbp - H_CACHE_STALE], 0
    sub x16, x16, #3936
    str wzr, [x16]
    mov w14, #300    // mov dword [rbp - H_CACHE_MAXAGE], 300
    sub x16, x20, #4096
    sub x16, x16, #3940
    str w14, [x16]
    sub x16, x20, #4096    // mov dword [rbp - H_CACHE_ETAG_LEN], 0
    sub x16, x16, #3944
    str wzr, [x16]
    sub x16, x20, #4096    // mov dword [rbp - H_RESP_ETAG_LEN], 0
    sub x16, x16, #3948
    str wzr, [x16]
    sub x16, x20, #8192    // mov byte [rbp - H_CACHE_ETAG], 0
    sub x16, x16, #112
    strb wzr, [x16]
    sub x16, x20, #8192    // mov byte [rbp - H_RESP_ETAG], 0
    sub x16, x16, #368
    strb wzr, [x16]
    adrp x16, g_proxy_type
    ldr w8, [x16, :lo12:g_proxy_type]
    sub x16, x20, #4096    // mov [rbp - H_PROXY_MODE], eax
    sub x16, x16, #3952
    str w8, [x16]

// Persistent disk cache lookup for GET (skip if custom headers, custom UA, or proxy set)
    // cmp qword [rbp - H_METHOD], HTTP_GET
    ldr x14, [x20, #-56]
    cbnz x14, http_fetch.chk_h3_pref
    adrp x16, g_custom_hdr_count
    ldr w14, [x16, :lo12:g_custom_hdr_count]
    cbnz w14, http_fetch.chk_h3_pref
    adrp x16, g_proxy_type
    ldr w14, [x16, :lo12:g_proxy_type]
    cbnz w14, http_fetch.chk_h3_pref
    adrp x16, g_custom_ua_len
    ldr w14, [x16, :lo12:g_custom_ua_len]
    cbnz w14, http_fetch.chk_h3_pref
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-88]    // mov esi, [rbp - H_CUR_URL_LEN]
    ldr x2, [x20, #-80]    // mov rdx, [rbp - H_RESP]
    sub x3, x20, #8192    // lea rcx, [rbp - H_CACHE_ETAG]
    sub x3, x3, #112
    mov w4, #256
    call storage_cache_lookup
    cmp w8, #1
    b.ne http_fetch.chk_cache_stale
    ldr x24, [x20, #-80]    // mov r15, [rbp - H_RESP]
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax
    mov w8, #0
    b http_fetch.ret
http_fetch.chk_cache_stale:
    cmp w8, #2
    b.ne http_fetch.chk_h3_pref
    mov w14, #1    // mov dword [rbp - H_CACHE_STALE], 1
    sub x16, x20, #4096
    sub x16, x16, #3936
    str w14, [x16]
    sub x0, x20, #8192    // lea rdi, [rbp - H_CACHE_ETAG]
    sub x0, x0, #112
    call str_len
    sub x16, x20, #4096    // mov [rbp - H_CACHE_ETAG_LEN], eax
    sub x16, x16, #3944
    str w8, [x16]
    cbnz w8, http_fetch.connect_try

http_fetch.chk_h3_pref:
// Disable UDP QUIC/H3 whenever a proxy, custom header, custom UA, timeout, or parallel worker is active!
    // cmp dword [rbp - H_PROXY_MODE], PROXY_NONE
    sub x16, x20, #4096
    sub x16, x16, #3952
    ldr w14, [x16]
    cbnz w14, http_fetch.connect_try
    adrp x16, g_custom_hdr_count
    ldr w14, [x16, :lo12:g_custom_hdr_count]
    cbnz w14, http_fetch.connect_try
    adrp x16, g_custom_ua_len
    ldr w14, [x16, :lo12:g_custom_ua_len]
    cbnz w14, http_fetch.connect_try
    adrp x16, g_timeout_ms
    ldr w14, [x16, :lo12:g_timeout_ms]
    cbnz w14, http_fetch.connect_try
    adrp x16, g_parallel_active
    ldr w14, [x16, :lo12:g_parallel_active]
    cbnz w14, http_fetch.connect_try

    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.connect_try
    ldr w14, [x19, #4]    // cmp dword [rbx + URL_PORT], 443
    cmp w14, #443
    b.ne http_fetch.connect_try
    adrp x16, g_prefer_h3
    ldr w8, [x16, :lo12:g_prefer_h3]
    cbz w8, http_fetch.connect_try
    cmp w8, #2
    b.hs http_fetch.try_h3
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    adrp x2, str_loopback
    add x2, x2, :lo12:str_loopback
    mov w3, #9
    call str_eq_ci
    cbnz x8, http_fetch.connect_try
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    adrp x2, str_localhost
    add x2, x2, :lo12:str_localhost
    mov w3, #9
    call str_eq_ci
    cbnz x8, http_fetch.connect_try

http_fetch.try_h3:
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-56]    // mov esi, [rbp - H_METHOD]
    ldr x2, [x20, #-64]    // mov rdx, [rbp - H_POST_BODY]
    ldr x3, [x20, #-72]    // mov rcx, [rbp - H_POST_LEN]
    ldr x4, [x20, #-80]    // mov r8,  [rbp - H_RESP]
    adrp x16, g_tls_insecure
    ldr w5, [x16, :lo12:g_tls_insecure]
    call h3_fetch
    cmp x8, #0
    b.pl http_fetch.h3_ok
    ldr x0, [x20, #-80]    // mov rdi, [rbp - H_RESP]
    call http_response_free
    ldr x0, [x20, #-80]    // mov rdi, [rbp - H_RESP]
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero
    b http_fetch.connect_try

http_fetch.h3_ok:
    ldr x24, [x20, #-80]    // mov r15, [rbp - H_RESP]
    ldr w8, [x24]    // mov eax, [r15 + RESP_STATUS]
    cmp w8, #301
    b.eq http_fetch.h3_is_redir
    cmp w8, #302
    b.eq http_fetch.h3_is_redir
    cmp w8, #303
    b.eq http_fetch.h3_is_redir
    cmp w8, #307
    b.eq http_fetch.h3_is_redir
    cmp w8, #308
    b.ne http_fetch.h3_finish
http_fetch.h3_is_redir:
    // cmp dword [r15 + RESP_FINAL_URL_LEN], 0
    ldr w14, [x24, #40]
    cbz w14, http_fetch.h3_finish
    ldr w14, [x20, #-96]    // cmp dword [rbp - H_REDIR_CNT], HTTP_MAX_REDIR
    cmp w14, #8
    b.hs http_fetch.h3_finish
    b http_fetch.h2_is_redir

http_fetch.h3_finish:
    ldr x3, [x20, #-88]    // mov rcx, [rbp - H_CUR_URL_LEN]
    add x0, x24, #48    // lea rdi, [r15 + RESP_FINAL_URL]
    sub x1, x20, #2888    // lea rsi, [rbp - H_CUR_URL]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]
    str w3, [x24, #40]    // mov [r15 + RESP_FINAL_URL_LEN], ecx
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax
    // cmp qword [rbp - H_METHOD], HTTP_GET
    ldr x14, [x20, #-56]
    cbnz x14, http_fetch.h3_ret_ok
    ldr w14, [x24]    // cmp dword [r15 + RESP_STATUS], 200
    cmp w14, #200
    b.ne http_fetch.h3_ret_ok
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_lock
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-88]    // mov esi, [rbp - H_CUR_URL_LEN]
    ldr x2, [x24, #8]    // mov rdx, [r15 + RESP_BODY_PTR]
    ldr x3, [x24, #16]    // mov rcx, [r15 + RESP_BODY_LEN]
    mov w4, #0
    mov w5, #300
    call storage_cache_store
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_unlock
http_fetch.h3_ret_ok:
    mov w8, #0
    b http_fetch.ret

http_fetch.connect_try:
    sub x19, x20, #1864    // lea rbx, [rbp - H_URL_STRUCT]
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]
    mov w14, #-1    // mov dword [rbp - H_H2_SLOT], -1
    str w14, [x20, #-236]
    str wzr, [x20, #-104]    // mov dword [rbp - H_USED_TLS], 0
    str wzr, [x20, #-224]    // mov dword [rbp - H_TLS_US], 0
    str wzr, [x20, #-228]    // mov dword [rbp - H_CERT_OK], 0
    str wzr, [x20, #-232]    // mov dword [rbp - H_USED_PQ], 0
    ldrb w14, [x20, #-128]    // and byte [rbp - H_FLAGS], HFL_RETRY_DONE
    mov w13, #-254
    and w14, w14, w13
    strb w14, [x20, #-128]

// 0. Try thread-safe keep-alive pool (only when no proxy configured & not retrying)
    // cmp dword [rbp - H_PROXY_MODE], PROXY_NONE
    sub x16, x20, #4096
    sub x16, x16, #3952
    ldr w14, [x16]
    cbnz w14, http_fetch.do_fresh_connect
    ldrb w14, [x20, #-128]    // test byte [rbp - H_FLAGS], HFL_RETRY_DONE
    tst w14, #0x2
    b.ne http_fetch.do_fresh_connect

    mov x0, x19
    sub x1, x20, #100    // lea rsi, [rbp - H_FD]
    sub x2, x20, #776    // lea rdx, [rbp - H_TLS]
    call ka_checkout_any
    cmn w8, #1
    b.eq http_fetch.do_fresh_connect
    cmp w8, #256
    b.eq http_fetch.ka_h1_hit

// Checked out H2 pool slot (eax = 0..5, marked BUSY_H2)
    str w8, [x20, #-236]    // mov [rbp - H_H2_SLOT], eax
    mov x13, #800    // imul rcx, rax, KAS_SIZE
    mul x3, x8, x13
    adrp x2, g_ka_pool
    add x2, x2, :lo12:g_ka_pool
    add x2, x2, x3
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_REUSED
    orr w14, w14, #0x1
    strb w14, [x20, #-128]
    mov w14, #1    // mov dword [rbp - H_USED_TLS], 1
    str w14, [x20, #-104]
    ldr w8, [x2, #660]    // mov eax, [rdx + KAS_TLS + TLS_CERT_VERIFIED]
    str w8, [x20, #-228]    // mov [rbp - H_CERT_OK], eax
    ldr w8, [x2, #672]    // mov eax, [rdx + KAS_TLS + TLS_USED_PQ]
    str w8, [x20, #-232]    // mov [rbp - H_USED_PQ], eax
    ldr w8, [x2, #668]    // mov eax, [rdx + KAS_TLS + TLS_HS_US]
    str w8, [x20, #-224]    // mov [rbp - H_TLS_US], eax
    b http_fetch.do_h2_fetch

http_fetch.ka_h1_hit:
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_REUSED
    orr w14, w14, #0x1
    strb w14, [x20, #-128]
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.build_req
    mov w14, #1    // mov dword [rbp - H_USED_TLS], 1
    str w14, [x20, #-104]
    sub x16, x20, #404    // mov eax, [rbp - H_TLS + TLS_CERT_VERIFIED]
    ldr w8, [x16]
    str w8, [x20, #-228]    // mov [rbp - H_CERT_OK], eax
    sub x16, x20, #392    // mov eax, [rbp - H_TLS + TLS_USED_PQ]
    ldr w8, [x16]
    str w8, [x20, #-232]    // mov [rbp - H_USED_PQ], eax
    sub x16, x20, #396    // mov eax, [rbp - H_TLS + TLS_HS_US]
    ldr w8, [x16]
    str w8, [x20, #-224]    // mov [rbp - H_TLS_US], eax
    b http_fetch.build_req

http_fetch.do_fresh_connect:
// Check proxy mode!
    sub x16, x20, #4096    // mov eax, [rbp - H_PROXY_MODE]
    sub x16, x16, #3952
    ldr w8, [x16]
    // cmp eax, PROXY_NONE
    cbnz w8, http_fetch.connect_via_proxy

// Direct TCP connection: DNS + connect
    call sys_now_us
    str x8, [x20, #-248]    // mov [rbp - H_DNS_T0], rax
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    sub x2, x20, #108    // lea rdx, [rbp - H_IPV4]
    call dns_resolve_locked
    cmp x8, #0
    b.mi http_fetch.fail
    call sys_now_us
    ldr x15, [x20, #-248]    // sub rax, [rbp - H_DNS_T0]
    sub x8, x8, x15
    ldr w14, [x20, #-220]    // add [rbp - H_DNS_US], eax
    add w14, w14, w8
    str w14, [x20, #-220]

    ldr w0, [x20, #-108]    // mov edi, [rbp - H_IPV4]
    ldr w1, [x19, #4]    // mov esi, [rbx + URL_PORT]
    call http_connect_tcp
    cmp w8, #0
    b.mi http_fetch.fail
    str w8, [x20, #-100]    // mov [rbp - H_FD], eax
    b http_fetch.after_tcp_connect

http_fetch.connect_via_proxy:
// Resolve proxy host & connect TCP to proxy
    call sys_now_us
    str x8, [x20, #-248]    // mov [rbp - H_DNS_T0], rax
    adrp x0, g_proxy_host
    add x0, x0, :lo12:g_proxy_host
    adrp x16, g_proxy_host_len
    ldr w1, [x16, :lo12:g_proxy_host_len]
    sub x2, x20, #108    // lea rdx, [rbp - H_IPV4]
    call dns_resolve_locked
    cmp x8, #0
    b.mi http_fetch.fail
    call sys_now_us
    ldr x15, [x20, #-248]    // sub rax, [rbp - H_DNS_T0]
    sub x8, x8, x15
    ldr w14, [x20, #-220]    // add [rbp - H_DNS_US], eax
    add w14, w14, w8
    str w14, [x20, #-220]

    ldr w0, [x20, #-108]    // mov edi, [rbp - H_IPV4]
    adrp x16, g_proxy_port
    ldr w1, [x16, :lo12:g_proxy_port]
    call http_connect_tcp
    cmp w8, #0
    b.mi http_fetch.fail
    str w8, [x20, #-100]    // mov [rbp - H_FD], eax

    sub x16, x20, #4096    // mov eax, [rbp - H_PROXY_MODE]
    sub x16, x16, #3952
    ldr w8, [x16]
    cmp w8, #1    // cmp eax, PROXY_HTTP
    b.eq http_fetch.px_http
// SOCKS5 or SOCKS5H
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    mov x1, x19
    mov w2, #0
    cmp w8, #3    // cmp eax, PROXY_SOCKS5H
    cset w12, eq
    bfi x2, x12, #0, #8
    call proxy_socks5_handshake
    cmp x8, #0
    b.mi http_fetch.cleanup_fail
    b http_fetch.after_tcp_connect

http_fetch.px_http:
// For HTTPS over HTTP proxy, establish CONNECT tunnel; for plain HTTP, skip CONNECT and use absolute-URI!
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.build_req
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    mov x1, x19
    call proxy_http_connect
    cmp x8, #0
    b.mi http_fetch.cleanup_fail

http_fetch.after_tcp_connect:
// If HTTPS, perform fail-closed TLS 1.3 + X.509 handshake (with target hostname SNI!)
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.build_req
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    mov w1, #448    // mov esi, TLS_SIZE
    call mem_zero
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    ldr w1, [x20, #-100]    // mov esi, [rbp - H_FD]
    add x2, x19, #16    // lea rdx, [rbx + URL_HOST]
    ldr w3, [x19, #8]    // mov ecx, [rbx + URL_HOST_LEN]
    call tls_connect
    cmp x8, #0
    b.mi http_fetch.cleanup_fail
    mov w14, #1    // mov dword [rbp - H_USED_TLS], 1
    str w14, [x20, #-104]
    sub x16, x20, #404    // mov eax, [rbp - H_TLS + TLS_CERT_VERIFIED]
    ldr w8, [x16]
    str w8, [x20, #-228]    // mov [rbp - H_CERT_OK], eax
    sub x16, x20, #392    // mov eax, [rbp - H_TLS + TLS_USED_PQ]
    ldr w8, [x16]
    str w8, [x20, #-232]    // mov [rbp - H_USED_PQ], eax
    sub x16, x20, #396    // mov eax, [rbp - H_TLS + TLS_HS_US]
    ldr w8, [x16]
    str w8, [x20, #-224]    // mov [rbp - H_TLS_US], eax

// Check ALPN: if h2 (1) and not revalidating stale cache ETag, install H2 in pool
    // cmp dword [rbp - H_CACHE_ETAG_LEN], 0
    sub x16, x20, #4096
    sub x16, x16, #3944
    ldr w14, [x16]
    cbnz w14, http_fetch.build_req
    sub x16, x20, #408    // cmp dword [rbp - H_TLS + TLS_ALPN_PROTO], 1
    ldr w14, [x16]
    cmp w14, #1
    b.ne http_fetch.build_req

    mov x0, x19
    ldr w1, [x20, #-100]    // mov esi, [rbp - H_FD]
    sub x2, x20, #776    // lea rdx, [rbp - H_TLS]
    call ka_install_h2
    cmp w8, #0
    b.mi http_fetch.cleanup_fail
    str w8, [x20, #-236]    // mov [rbp - H_H2_SLOT], eax
    mov w14, #-1    // mov dword [rbp - H_FD], -1  ; pool slot owns fd + tls now
    str w14, [x20, #-100]

// ----------------------------------------------------------------------------
// HTTP/2 single-request execution
// ----------------------------------------------------------------------------
http_fetch.do_h2_fetch:
    sub x19, x20, #1864    // lea rbx, [rbp - H_URL_STRUCT]
    sub x21, x20, #296    // lea r12, [rbp - H_H2REQ]
    add x8, x19, #272    // lea rax, [rbx + URL_PATH]
    str x8, [x21]    // mov [r12 + H2REQ_PATH_PTR], rax
    ldr w8, [x19, #12]    // mov eax, [rbx + URL_PATH_LEN]
    str w8, [x21, #8]    // mov [r12 + H2REQ_PATH_LEN], eax
    ldr w8, [x20, #-56]    // mov eax, [rbp - H_METHOD]
    str w8, [x21, #12]    // mov [r12 + H2REQ_METHOD], eax
    ldr x8, [x20, #-64]    // mov rax, [rbp - H_POST_BODY]
    str x8, [x21, #16]    // mov [r12 + H2REQ_BODY_PTR], rax
    ldr x8, [x20, #-72]    // mov rax, [rbp - H_POST_LEN]
    str x8, [x21, #24]    // mov [r12 + H2REQ_BODY_LEN], rax
    ldr x8, [x20, #-80]    // mov rax, [rbp - H_RESP]
    str x8, [x21, #32]    // mov [r12 + H2REQ_RESP_PTR], rax
    str wzr, [x21, #40]    // mov dword [r12 + H2REQ_STREAM_ID], 0
    str wzr, [x21, #44]    // mov dword [r12 + H2REQ_DONE], 0

    ldr w8, [x20, #-236]    // mov eax, [rbp - H_H2_SLOT]
    mov x13, #800    // imul rcx, rax, KAS_SIZE
    mul x3, x8, x13
    adrp x0, g_ka_pool
    add x0, x0, :lo12:g_ka_pool
    add x0, x0, x3
    add x0, x0, #736    // add rdi, KAS_H2
    add x1, x19, #16    // lea rsi, [rbx + URL_HOST]
    ldr w2, [x19, #8]    // mov edx, [rbx + URL_HOST_LEN]
    mov x3, x21
    mov w4, #1
    call h2_fetch_multi
    mov x22, x8

// Release H2 slot back to IDLE (unless proxy active or GOAWAY/error)
    ldr w0, [x20, #-236]    // mov edi, [rbp - H_H2_SLOT]
    mov w14, #-1    // mov dword [rbp - H_H2_SLOT], -1
    str w14, [x20, #-236]
    mov w1, #0
    cmp x22, #0
    b.mi http_fetch.h2_rel
    // cmp dword [rbp - H_PROXY_MODE], PROXY_NONE
    sub x16, x20, #4096
    sub x16, x16, #3952
    ldr w14, [x16]
    cbnz w14, http_fetch.h2_rel
    mov w1, #1
http_fetch.h2_rel:
    call ka_release_h2

    cmp x22, #0
    b.pl http_fetch.h2_chk_redir
    ldrb w14, [x20, #-128]    // mov al, [rbp - H_FLAGS]
    bfi x8, x14, #0, #8
    and w14, w8, #0xffffff03    // and al, (HFL_REUSED | HFL_RETRY_DONE)
    bfi x8, x14, #0, #8
    and w14, w8, #0xff    // cmp al, HFL_REUSED
    cmp w14, #1
    b.ne http_fetch.fail
    mov w14, #2    // mov dword [rbp - H_FLAGS], HFL_RETRY_DONE
    str w14, [x20, #-128]
    b http_fetch.connect_try

http_fetch.h2_chk_redir:
    ldr x24, [x20, #-80]    // mov r15, [rbp - H_RESP]
    ldr w8, [x24]    // mov eax, [r15 + RESP_STATUS]
    cmp w8, #301
    b.eq http_fetch.h2_is_redir
    cmp w8, #302
    b.eq http_fetch.h2_is_redir
    cmp w8, #303
    b.eq http_fetch.h2_is_redir
    cmp w8, #307
    b.eq http_fetch.h2_is_redir
    cmp w8, #308
    b.ne http_fetch.h2_finish
http_fetch.h2_is_redir:
    // cmp dword [r15 + RESP_FINAL_URL_LEN], 0
    ldr w14, [x24, #40]
    cbz w14, http_fetch.h2_finish
    ldr w14, [x20, #-96]    // cmp dword [rbp - H_REDIR_CNT], HTTP_MAX_REDIR
    cmp w14, #8
    b.hs http_fetch.h2_finish

    sub x0, x20, #1864    // lea rdi, [rbp - H_URL_STRUCT]
    add x1, x24, #48    // lea rsi, [r15 + RESP_FINAL_URL]
    ldr w2, [x24, #40]    // mov edx, [r15 + RESP_FINAL_URL_LEN]
    sub x3, x20, #3912    // lea rcx, [rbp - H_NEXT_URL]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    mov x23, x8

    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    sub x1, x20, #3912    // lea rsi, [rbp - H_NEXT_URL]
    mov x2, x23
    call mem_copy
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    strb wzr, [x0, x23]
    str x23, [x20, #-88]    // mov [rbp - H_CUR_URL_LEN], r14

    ldr w8, [x24]    // mov eax, [r15 + RESP_STATUS]
    cmp w8, #303
    b.hi http_fetch.h2_redir_go
    str xzr, [x20, #-56]    // mov qword [rbp - H_METHOD], HTTP_GET
    str xzr, [x20, #-64]    // mov qword [rbp - H_POST_BODY], 0
    str xzr, [x20, #-72]    // mov qword [rbp - H_POST_LEN], 0
http_fetch.h2_redir_go:
    mov x0, x24
    call http_response_free
    ldr w14, [x20, #-96]    // inc dword [rbp - H_REDIR_CNT]
    add w14, w14, #1
    str w14, [x20, #-96]
    b http_fetch.fetch_loop

http_fetch.h2_finish:
    ldr w8, [x20, #-232]    // mov eax, [rbp - H_USED_PQ]
    str w8, [x24, #1308]    // mov [r15 + RESP_USED_PQ], eax
    ldr w8, [x20, #-220]    // mov eax, [rbp - H_DNS_US]
    str w8, [x24, #1288]    // mov [r15 + RESP_DNS_US], eax
    ldr x3, [x20, #-88]    // mov rcx, [rbp - H_CUR_URL_LEN]
    add x0, x24, #48    // lea rdi, [r15 + RESP_FINAL_URL]
    sub x1, x20, #2888    // lea rsi, [rbp - H_CUR_URL]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]
    str w3, [x24, #40]    // mov [r15 + RESP_FINAL_URL_LEN], ecx
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax
    // cmp qword [rbp - H_METHOD], HTTP_GET
    ldr x14, [x20, #-56]
    cbnz x14, http_fetch.h2_ret_ok
    ldr w14, [x24]    // cmp dword [r15 + RESP_STATUS], 200
    cmp w14, #200
    b.ne http_fetch.h2_ret_ok
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_lock
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-88]    // mov esi, [rbp - H_CUR_URL_LEN]
    ldr x2, [x24, #8]    // mov rdx, [r15 + RESP_BODY_PTR]
    ldr x3, [x24, #16]    // mov rcx, [r15 + RESP_BODY_LEN]
    mov w4, #0
    mov w5, #300
    call storage_cache_store
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_unlock
http_fetch.h2_ret_ok:
    mov w8, #0
    b http_fetch.ret

// ----------------------------------------------------------------------------
// 4. Build HTTP/1.1 request headers into H_REQ_BUF (4096 bytes)
// ----------------------------------------------------------------------------
http_fetch.build_req:
    sub x21, x20, #4096    // lea r12, [rbp - H_REQ_BUF]
    sub x21, x21, #3912
    mov w22, #0
    mov w23, #4096

    ldr x14, [x20, #-56]    // cmp qword [rbp - H_METHOD], HTTP_POST
    cmp x14, #1
    b.eq http_fetch.m_post
    adrp x2, str_get
    add x2, x2, :lo12:str_get
    mov w3, #4
    b http_fetch.m_emit
http_fetch.m_post:
    adrp x2, str_post
    add x2, x2, :lo12:str_post
    mov w3, #5
http_fetch.m_emit:
    mov x0, x21
    mov x1, x22
    mov x4, x23
    call buf_append
    mov x22, x8

// If plain HTTP via HTTP proxy, emit absolute-URI: "http://host[:port]" before path!
    sub x16, x20, #4096    // cmp dword [rbp - H_PROXY_MODE], PROXY_HTTP
    sub x16, x16, #3952
    ldr w14, [x16]
    cmp w14, #1
    b.ne http_fetch.emit_path
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTP
    cmp w14, #1
    b.ne http_fetch.emit_path
    mov x0, x21
    mov x1, x22
    adrp x2, str_http_pre
    add x2, x2, :lo12:str_http_pre
    mov w3, #7
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    add x2, x19, #16    // lea rdx, [rbx + URL_HOST]
    ldr w3, [x19, #8]    // mov ecx, [rbx + URL_HOST_LEN]
    mov x4, x23
    call buf_append
    mov x22, x8
    ldr w8, [x19, #4]    // mov eax, [rbx + URL_PORT]
    cmp w8, #80
    b.eq http_fetch.emit_path
    mov w14, #58
    strb w14, [x21, x22]
    add x22, x22, #1
    mov w0, w8
    sub x1, x20, #328    // lea rsi, [rbp - H_NUM_STR]
    call u64_to_dec
    mov x0, x21
    mov x1, x22
    sub x2, x20, #328    // lea rdx, [rbp - H_NUM_STR]
    mov x3, x8
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.emit_path:
    mov x0, x21
    mov x1, x22
    add x2, x19, #272    // lea rdx, [rbx + URL_PATH]
    ldr w3, [x19, #12]    // mov ecx, [rbx + URL_PATH_LEN]
    mov x4, x23
    call buf_append
    mov x22, x8

    mov x0, x21
    mov x1, x22
    adrp x2, str_http11
    add x2, x2, :lo12:str_http11
    mov w3, #17
    mov x4, x23
    call buf_append
    mov x22, x8

    mov x0, x21
    mov x1, x22
    add x2, x19, #16    // lea rdx, [rbx + URL_HOST]
    ldr w3, [x19, #8]    // mov ecx, [rbx + URL_HOST_LEN]
    mov x4, x23
    call buf_append
    mov x22, x8

    ldr w8, [x19, #4]    // mov eax, [rbx + URL_PORT]
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.chk_p80
    cmp w8, #443
    b.eq http_fetch.std_hdrs
    b http_fetch.emit_port
http_fetch.chk_p80:
    cmp w8, #80
    b.eq http_fetch.std_hdrs
http_fetch.emit_port:
    cmp x22, x23
    b.hs http_fetch.std_hdrs
    mov w14, #58
    strb w14, [x21, x22]
    add x22, x22, #1
    mov w0, w8
    sub x1, x20, #328    // lea rsi, [rbp - H_NUM_STR]
    call u64_to_dec
    mov x0, x21
    mov x1, x22
    sub x2, x20, #328    // lea rdx, [rbp - H_NUM_STR]
    mov x3, x8
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.std_hdrs:
// Emit User-Agent (unless overridden by a custom "User-Agent:" header)
    mov w24, #0    // has_custom_ua_hdr = 0
    mov w3, #0
http_fetch.chk_ua_ov:
    adrp x16, g_custom_hdr_count
    ldr w15, [x16, :lo12:g_custom_hdr_count]
    cmp w3, w15
    b.hs http_fetch.emit_ua_hdr
    mov x8, x3
    lsl x8, x8, #8
    adrp x0, g_custom_hdrs
    add x0, x0, :lo12:g_custom_hdrs
    add x0, x0, x8
    ldr w14, [x0]    // cmp dword [rdi + CHDR_LEN], 11
    cmp w14, #11
    b.lo http_fetch.chk_ua_n
    str x3, [x28, #-8]!
    add x0, x0, #4    // add rdi, CHDR_STR
    adrp x1, hdr_ua_prefix
    add x1, x1, :lo12:hdr_ua_prefix
    mov w2, #11
    call str_casecmp
    ldr x3, [x28], #8
    cbnz x8, http_fetch.chk_ua_n
    mov w24, #1
    b http_fetch.emit_ua_hdr
http_fetch.chk_ua_n:
    add w3, w3, #1
    b http_fetch.chk_ua_ov

http_fetch.emit_ua_hdr:
    cbnz w24, http_fetch.emit_std_rest
    mov x0, x21
    mov x1, x22
    adrp x2, str_ua_hdr
    add x2, x2, :lo12:str_ua_hdr
    mov w3, #14
    mov x4, x23
    call buf_append
    mov x22, x8
    adrp x2, str_default_ua
    add x2, x2, :lo12:str_default_ua
    mov w3, #43
    adrp x16, g_custom_ua_len
    ldr w14, [x16, :lo12:g_custom_ua_len]
    cbz w14, http_fetch.ua_cp
    adrp x2, g_custom_ua
    add x2, x2, :lo12:g_custom_ua
    adrp x16, g_custom_ua_len
    ldr w3, [x16, :lo12:g_custom_ua_len]
http_fetch.ua_cp:
    mov x0, x21
    mov x1, x22
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.emit_std_rest:
    mov x0, x21
    mov x1, x22
    adrp x2, str_std_hdrs_rest
    add x2, x2, :lo12:str_std_hdrs_rest
    mov w3, #125
    mov x4, x23
    call buf_append
    mov x22, x8

// If plain HTTP via HTTP proxy with auth, emit Proxy-Authorization: Basic <b64>\r\n
    sub x16, x20, #4096    // cmp dword [rbp - H_PROXY_MODE], PROXY_HTTP
    sub x16, x16, #3952
    ldr w14, [x16]
    cmp w14, #1
    b.ne http_fetch.emit_custom_hdrs
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTP
    cmp w14, #1
    b.ne http_fetch.emit_custom_hdrs
    adrp x16, g_proxy_has_auth
    ldr w14, [x16, :lo12:g_proxy_has_auth]
    cbz w14, http_fetch.emit_custom_hdrs
    mov x0, x21
    mov x1, x22
    adrp x2, str_proxy_auth_hdr
    add x2, x2, :lo12:str_proxy_auth_hdr
    mov w3, #27
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    adrp x2, g_proxy_auth_b64
    add x2, x2, :lo12:g_proxy_auth_b64
    adrp x16, g_proxy_b64_len
    ldr w3, [x16, :lo12:g_proxy_b64_len]
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.emit_custom_hdrs:
    mov w24, #0
http_fetch.ch_lp:
    adrp x16, g_custom_hdr_count
    ldr w15, [x16, :lo12:g_custom_hdr_count]
    cmp w24, w15
    b.hs http_fetch.emit_cookies
    mov x8, x24
    lsl x8, x8, #8
    adrp x2, g_custom_hdrs
    add x2, x2, :lo12:g_custom_hdrs
    add x2, x2, x8
    ldr w3, [x2]    // mov ecx, [rdx + CHDR_LEN]
    add x2, x2, #4    // add rdx, CHDR_STR
    mov x0, x21
    mov x1, x22
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8
    add w24, w24, #1
    b http_fetch.ch_lp

http_fetch.emit_cookies:
// RFC 6265 Cookie: header (includes HttpOnly, checks Domain/Path/Secure/Expires)
    mov x8, x23
    sub x8, x8, x22
    cmp x8, #32
    b.ls http_fetch.chk_post_h1
    sub x8, x8, #16
    cmp x8, #1024
    b.ls http_fetch.ck_cap_ok
    mov w8, #1024
http_fetch.ck_cap_ok:
    sub x28, x28, #16
    str x8, [x28]    // out_cap
    add x0, x19, #16    // lea rdi, [rbx + URL_HOST]
    ldr w1, [x19, #8]    // mov esi, [rbx + URL_HOST_LEN]
    add x2, x19, #272    // lea rdx, [rbx + URL_PATH]
    ldr w3, [x19, #12]    // mov ecx, [rbx + URL_PATH_LEN]
    mov w4, #2    // bit1=1 (include HttpOnly!)
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch.ck_no_s
    orr w4, w4, #0x1    // bit0=1 (is_https)
http_fetch.ck_no_s:
    add x5, x21, x22
    add x5, x5, #8
    call http_cookie_build_ex
    add x28, x28, #16
    cbz x8, http_fetch.chk_post_h1
    str x8, [x28, #-8]!
    add x0, x21, x22
    adrp x1, str_cookie_hdr
    add x1, x1, :lo12:str_cookie_hdr
    mov w2, #8
    call mem_copy
    ldr x8, [x28], #8
    add x22, x22, x8
    add x22, x22, #8
    mov x0, x21
    mov x1, x22
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.chk_post_h1:
    // cmp dword [rbp - H_CACHE_STALE], 0
    sub x16, x20, #4096
    sub x16, x16, #3936
    ldr w14, [x16]
    cbz w14, http_fetch.chk_post_hdrs
    sub x16, x20, #4096    // mov ecx, [rbp - H_CACHE_ETAG_LEN]
    sub x16, x16, #3944
    ldr w3, [x16]
    cbz w3, http_fetch.chk_post_hdrs
    mov x0, x21
    mov x1, x22
    adrp x2, str_inm_hdr
    add x2, x2, :lo12:str_inm_hdr
    mov w3, #15
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    sub x2, x20, #8192    // lea rdx, [rbp - H_CACHE_ETAG]
    sub x2, x2, #112
    sub x16, x20, #4096    // mov ecx, [rbp - H_CACHE_ETAG_LEN]
    sub x16, x16, #3944
    ldr w3, [x16]
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.chk_post_hdrs:
    ldr x14, [x20, #-56]    // cmp qword [rbp - H_METHOD], HTTP_POST
    cmp x14, #1
    b.ne http_fetch.end_hdrs
    mov x0, x21
    mov x1, x22
    adrp x2, str_post_hdrs
    add x2, x2, :lo12:str_post_hdrs
    mov w3, #65
    mov x4, x23
    call buf_append
    mov x22, x8

    ldr x0, [x20, #-72]    // mov rdi, [rbp - H_POST_LEN]
    sub x1, x20, #328    // lea rsi, [rbp - H_NUM_STR]
    call u64_to_dec
    mov x0, x21
    mov x1, x22
    sub x2, x20, #328    // lea rdx, [rbp - H_NUM_STR]
    mov x3, x8
    mov x4, x23
    call buf_append
    mov x0, x21
    mov x1, x8
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8

http_fetch.end_hdrs:
    mov x0, x21
    mov x1, x22
    adrp x2, str_crlf
    add x2, x2, :lo12:str_crlf
    mov w3, #2
    mov x4, x23
    call buf_append
    mov x22, x8

// 5. Send request headers (+ POST body if any)
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    mov w1, #0
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.send_hdrs
    sub x1, x20, #776    // lea rsi, [rbp - H_TLS]
http_fetch.send_hdrs:
    mov x2, x21
    mov x3, x22
    call http_send_all
    cmp x8, #0
    b.mi http_fetch.maybe_stale_retry

    ldr x14, [x20, #-56]    // cmp qword [rbp - H_METHOD], HTTP_POST
    cmp x14, #1
    b.ne http_fetch.recv_init
    ldr x3, [x20, #-72]    // mov rcx, [rbp - H_POST_LEN]
    cbz x3, http_fetch.recv_init
    ldr x2, [x20, #-64]    // mov rdx, [rbp - H_POST_BODY]
    cbz x2, http_fetch.recv_init
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    mov w1, #0
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.send_post
    sub x1, x20, #776    // lea rsi, [rbp - H_TLS]
http_fetch.send_post:
    call http_send_all
    cmp x8, #0
    b.mi http_fetch.maybe_stale_retry

// 6. Read HTTP response with timeout & incremental keep-alive framing
http_fetch.recv_init:
    mov w0, #0x40000    // mov edi, HTTP_INIT_CAP
    call mem_alloc_pages
    cbz x8, http_fetch.cleanup_fail
    str x8, [x20, #-160]    // mov [rbp - H_BUF_PTR], rax
    mov x14, #0x40000    // mov qword [rbp - H_BUF_CAP], HTTP_INIT_CAP
    str x14, [x20, #-168]
    str xzr, [x20, #-176]    // mov qword [rbp - H_BUF_LEN], 0
    ldrb w14, [x20, #-128]    // and byte [rbp - H_FLAGS], (HFL_REUSED | HFL_RETRY_DONE)
    and w14, w14, #0xffffff03
    strb w14, [x20, #-128]
    str wzr, [x20, #-116]    // mov dword [rbp - H_IS_CHUNKED], 0
    str wzr, [x20, #-120]    // mov dword [rbp - H_CONTENT_ENC], 0
    str wzr, [x20, #-124]    // mov dword [rbp - H_HAS_CLEN], 0
    str xzr, [x20, #-136]    // mov qword [rbp - H_CLEN], 0
    str xzr, [x20, #-144]    // mov qword [rbp - H_LOC_OFF], 0
    str xzr, [x20, #-152]    // mov qword [rbp - H_LOC_LEN], 0
    ldr x8, [x20, #-80]    // mov rax, [rbp - H_RESP]
    str wzr, [x8, #44]    // mov dword [rax + RESP_CTYPE_LEN], 0
    strb wzr, [x8, #1072]    // mov byte [rax + RESP_CTYPE], 0

http_fetch.recv_loop:
// Enforce overall request timeout if g_timeout_ms > 0
    adrp x16, g_timeout_ms
    ldr w8, [x16, :lo12:g_timeout_ms]
    cbz w8, http_fetch.no_tot_to
    str x8, [x28, #-8]!
    call sys_now_us
    ldr x3, [x28], #8
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    mov x13, #1000
    mul x3, x3, x13
    cmp x8, x3
    b.hs http_fetch.cleanup_fail
http_fetch.no_tot_to:

    ldr x21, [x20, #-160]    // mov r12, [rbp - H_BUF_PTR]
    ldr x22, [x20, #-168]    // mov r13, [rbp - H_BUF_CAP]
    ldr x23, [x20, #-176]    // mov r14, [rbp - H_BUF_LEN]

    mov x8, x22
    sub x8, x8, x23
    cmp x8, #16384
    b.hs http_fetch.do_read
    cmp x22, #4194304    // cmp r13, HTTP_MAX_CAP
    b.hs http_fetch.do_read
    lsl x24, x22, #1
    cmp x24, #4194304    // cmp r15, HTTP_MAX_CAP
    b.ls http_fetch.grow_alloc
    mov w24, #0x400000    // mov r15, HTTP_MAX_CAP
http_fetch.grow_alloc:
    mov x0, x24
    call mem_alloc_pages
    cbz x8, http_fetch.do_read
    str x8, [x28, #-8]!
    mov x0, x8
    mov x1, x21
    mov x2, x23
    call mem_copy
    mov x0, x21
    mov x1, x22
    call mem_free_pages
    ldr x8, [x28], #8
    mov x21, x8
    mov x22, x24
    str x21, [x20, #-160]    // mov [rbp - H_BUF_PTR], r12
    str x22, [x20, #-168]    // mov [rbp - H_BUF_CAP], r13

http_fetch.do_read:
    mov x2, x22
    sub x2, x2, x23
    subs x2, x2, #1
    b.le http_fetch.recv_done
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbnz w14, http_fetch.read_tls
// Poll before blocking read when timeout set
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    call http_poll_read
    cmp w8, #0
    b.mi http_fetch.cleanup_fail
    add x1, x21, x23
    mov x2, x22
    sub x2, x2, x23
    sub x2, x2, #1
http_fetch.read_tcp:
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    call sys_read
    cmn x8, #4
    b.eq http_fetch.read_tcp
    b http_fetch.read_chk
http_fetch.read_tls:
    // cmp dword [rbp - H_TLS + TLS_PT_LEN], 0
    sub x16, x20, #412
    ldr w14, [x16]
    cbnz w14, http_fetch.read_tls_go
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    call http_poll_read
    cmp w8, #0
    b.mi http_fetch.cleanup_fail
http_fetch.read_tls_go:
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    add x1, x21, x23
    mov x2, x22
    sub x2, x2, x23
    sub x2, x2, #1
    call tls_read
http_fetch.read_chk:
    cmp x8, #0
    b.gt http_fetch.read_add
    cbz x23, http_fetch.maybe_stale_retry
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
    orr w14, w14, #0x10
    strb w14, [x20, #-128]
    b http_fetch.recv_done

http_fetch.read_add:
    add x23, x23, x8
    str x23, [x20, #-176]    // mov [rbp - H_BUF_LEN], r14

    ldrb w14, [x20, #-128]    // test byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    tst w14, #0x4
    b.ne http_fetch.chk_body_complete

    mov x0, x21
    mov x1, x23
    adrp x2, str_crlf2
    add x2, x2, :lo12:str_crlf2
    mov w3, #4
    call str_find_substr
    cmp x8, #0
    b.pl http_fetch.found_crlf2
    mov x0, x21
    mov x1, x23
    adrp x2, str_lf2
    add x2, x2, :lo12:str_lf2
    mov w3, #2
    call str_find_substr
    cmp x8, #0
    b.mi http_fetch.recv_loop
    str x8, [x20, #-184]    // mov [rbp - H_HDR_END], rax
    add x8, x8, #2
    str x8, [x20, #-192]    // mov [rbp - H_BODY_OFF], rax
    b http_fetch.parse_status
http_fetch.found_crlf2:
    str x8, [x20, #-184]    // mov [rbp - H_HDR_END], rax
    add x8, x8, #4
    str x8, [x20, #-192]    // mov [rbp - H_BODY_OFF], rax

http_fetch.parse_status:
    ldr x23, [x20, #-184]    // mov r14, [rbp - H_HDR_END]
    cmp x23, #8
    b.lo http_fetch.find_sp_init
    mov x0, x21
    adrp x1, str_http10
    add x1, x1, :lo12:str_http10
    mov w2, #8
    call str_casecmp
    cbnz x8, http_fetch.find_sp_init
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
    orr w14, w14, #0x10
    strb w14, [x20, #-128]
http_fetch.find_sp_init:
    mov w3, #0
http_fetch.find_sp:
    cmp x3, x23
    b.hs http_fetch.cleanup_fail
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #10
    b.eq http_fetch.cleanup_fail
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_fetch.got_sp
    add x3, x3, #1
    b http_fetch.find_sp
http_fetch.got_sp:
    add x3, x3, #1
    add x0, x21, x3
    mov x1, x23
    sub x1, x1, x3
    sub x2, x20, #208    // lea rdx, [rbp - H_TMP_NUM]
    call dec_to_i64
    ldr w8, [x20, #-208]    // mov eax, [rbp - H_TMP_NUM]
    str w8, [x20, #-112]    // mov [rbp - H_STATUS], eax

    mov w24, #0
http_fetch.skip_first_line:
    cmp x24, x23
    b.hs http_fetch.hdrs_done_parse
    ldrb w14, [x21, x24]
    cmp w14, #10
    b.eq http_fetch.hdr_line_start
    add x24, x24, #1
    b http_fetch.skip_first_line
http_fetch.hdr_line_start:
    add x24, x24, #1

http_fetch.hdr_loop:
    cmp x24, x23
    b.hs http_fetch.hdrs_done_parse
    mov x4, x24
http_fetch.hdr_eol:
    cmp x24, x23
    b.hs http_fetch.hdr_got_eol
    ldrb w14, [x21, x24]
    cmp w14, #10
    b.eq http_fetch.hdr_got_eol
    add x24, x24, #1
    b http_fetch.hdr_eol
http_fetch.hdr_got_eol:
    mov x5, x24
    cmp x24, x23
    b.hs http_fetch.hdr_strip_cr
    add x24, x24, #1
http_fetch.hdr_strip_cr:
    cmp x5, x4
    b.ls http_fetch.hdr_loop
    add x16, x21, x5
    ldrb w14, [x16, #-1]
    cmp w14, #13
    b.ne http_fetch.hdr_find_colon
    sub x5, x5, #1
http_fetch.hdr_find_colon:
    mov x9, x4
http_fetch.colon_lp:
    cmp x9, x5
    b.hs http_fetch.hdr_loop
    ldrb w14, [x21, x9]
    cmp w14, #58
    b.eq http_fetch.got_colon
    add x9, x9, #1
    b http_fetch.colon_lp
http_fetch.got_colon:
    mov x10, x9
    sub x10, x10, x4
    add x9, x9, #1
http_fetch.val_tl:
    cmp x9, x5
    b.hs http_fetch.val_tr
    ldrb w8, [x21, x9]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_fetch.val_tl_inc
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_fetch.val_tl_inc
    b http_fetch.val_tr
http_fetch.val_tl_inc:
    add x9, x9, #1
    b http_fetch.val_tl
http_fetch.val_tr:
    cmp x5, x9
    b.ls http_fetch.val_ready
    add x16, x21, x5
    ldrb w8, [x16, #-1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq http_fetch.val_tr_dec
    and w14, w8, #0xff
    cmp w14, #9
    b.eq http_fetch.val_tr_dec
    b http_fetch.val_ready
http_fetch.val_tr_dec:
    sub x5, x5, #1
    b http_fetch.val_tr
http_fetch.val_ready:
    sub x5, x5, x9
    add x9, x21, x9
    add x4, x21, x4

    cmp x10, #8
    b.ne http_fetch.chk_ctype
    mov x0, x4
    adrp x1, hdr_location
    add x1, x1, :lo12:hdr_location
    mov w2, #8
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    mov x8, x9
    sub x8, x8, x21
    str x8, [x20, #-144]    // mov [rbp - H_LOC_OFF], rax
    str x5, [x20, #-152]    // mov [rbp - H_LOC_LEN], r9
    b http_fetch.hdr_loop

http_fetch.chk_ctype:
    cmp x10, #12
    b.ne http_fetch.chk_clen
    mov x0, x4
    adrp x1, hdr_ctype
    add x1, x1, :lo12:hdr_ctype
    mov w2, #12
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    ldr x8, [x20, #-80]    // mov rax, [rbp - H_RESP]
    cmp x5, #127    // cmp r9, CTYPE_MAX_LEN - 1
    b.lo http_fetch.ct_len_ok
    mov w5, #127    // mov r9, CTYPE_MAX_LEN - 1
http_fetch.ct_len_ok:
    add x0, x8, #1072    // lea rdi, [rax + RESP_CTYPE]
    mov x1, x9
    mov x2, x5
    stp x5, x8, [x28, #-16]!
    call mem_copy
    ldp x5, x8, [x28], #16
    add x16, x8, x5    // mov byte [rax + RESP_CTYPE + r9], 0
    strb wzr, [x16, #1072]
    str w5, [x8, #44]    // mov [rax + RESP_CTYPE_LEN], r9d
    b http_fetch.hdr_loop

http_fetch.chk_clen:
    cmp x10, #14
    b.ne http_fetch.chk_te
    mov x0, x4
    adrp x1, hdr_clen
    add x1, x1, :lo12:hdr_clen
    mov w2, #14
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    mov x0, x9
    mov x1, x5
    sub x2, x20, #208    // lea rdx, [rbp - H_TMP_NUM]
    call dec_to_i64
    cbz x8, http_fetch.hdr_loop
    ldr x8, [x20, #-208]    // mov rax, [rbp - H_TMP_NUM]
    cmp x8, #0
    b.mi http_fetch.hdr_loop
    str x8, [x20, #-136]    // mov [rbp - H_CLEN], rax
    mov w14, #1    // mov dword [rbp - H_HAS_CLEN], 1
    str w14, [x20, #-124]
    b http_fetch.hdr_loop

http_fetch.chk_te:
    cmp x10, #17
    b.ne http_fetch.chk_ce
    mov x0, x4
    adrp x1, hdr_te
    add x1, x1, :lo12:hdr_te
    mov w2, #17
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    mov x0, x9
    mov x1, x5
    adrp x2, tok_chunked
    add x2, x2, :lo12:tok_chunked
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.mi http_fetch.hdr_loop
    mov w14, #1    // mov dword [rbp - H_IS_CHUNKED], 1
    str w14, [x20, #-116]
    b http_fetch.hdr_loop

http_fetch.chk_ce:
    cmp x10, #16
    b.ne http_fetch.chk_conn
    mov x0, x4
    adrp x1, hdr_ce
    add x1, x1, :lo12:hdr_ce
    mov w2, #16
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    mov x0, x9
    mov x1, x5
    adrp x2, tok_br
    add x2, x2, :lo12:tok_br
    mov w3, #2
    stp x9, x5, [x28, #-16]!
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    cmp x8, #0
    b.mi http_fetch.chk_gzip
    mov w14, #3    // mov dword [rbp - H_CONTENT_ENC], 3
    str w14, [x20, #-120]
    b http_fetch.hdr_loop
http_fetch.chk_gzip:
    mov x0, x9
    mov x1, x5
    adrp x2, tok_gzip
    add x2, x2, :lo12:tok_gzip
    mov w3, #4
    stp x9, x5, [x28, #-16]!
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    cmp x8, #0
    b.mi http_fetch.chk_deflate
    mov w14, #1    // mov dword [rbp - H_CONTENT_ENC], 1
    str w14, [x20, #-120]
    b http_fetch.hdr_loop
http_fetch.chk_deflate:
    mov x0, x9
    mov x1, x5
    adrp x2, tok_deflate
    add x2, x2, :lo12:tok_deflate
    mov w3, #7
    call str_find_substr_ci
    cmp x8, #0
    b.mi http_fetch.hdr_loop
    mov w14, #2    // mov dword [rbp - H_CONTENT_ENC], 2
    str w14, [x20, #-120]
    b http_fetch.hdr_loop

http_fetch.chk_conn:
    cmp x10, #10
    b.ne http_fetch.chk_etag
    mov x0, x4
    adrp x1, hdr_conn
    add x1, x1, :lo12:hdr_conn
    mov w2, #10
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbnz x8, http_fetch.chk_set_cookie
    mov x0, x9
    mov x1, x5
    adrp x2, tok_close
    add x2, x2, :lo12:tok_close
    mov w3, #5
    stp x9, x5, [x28, #-16]!
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    cmp x8, #0
    b.mi http_fetch.chk_conn_ka
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_CONN_CLOSE
    orr w14, w14, #0x10
    strb w14, [x20, #-128]
    b http_fetch.hdr_loop
http_fetch.chk_conn_ka:
    mov x0, x9
    mov x1, x5
    adrp x2, tok_keepalive
    add x2, x2, :lo12:tok_keepalive
    mov w3, #10
    call str_find_substr_ci
    cmp x8, #0
    b.mi http_fetch.hdr_loop
    ldrb w14, [x20, #-128]    // and byte [rbp - H_FLAGS], ~HFL_CONN_CLOSE
    and w14, w14, #0xffffffef
    strb w14, [x20, #-128]
    b http_fetch.hdr_loop
http_fetch.chk_set_cookie:
    mov x0, x4
    adrp x1, hdr_set_cookie
    add x1, x1, :lo12:hdr_set_cookie
    mov w2, #10
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    sub x28, x28, #16
    mov x14, #1    // from_http = 1
    str x14, [x28]
    sub x0, x20, #1848    // lea rdi, [rbp - H_URL_STRUCT + URL_HOST]
    sub x16, x20, #1856    // mov esi, [rbp - H_URL_STRUCT + URL_HOST_LEN]
    ldr w1, [x16]
    sub x2, x20, #1592    // lea rdx, [rbp - H_URL_STRUCT + URL_PATH]
    sub x16, x20, #1852    // mov ecx, [rbp - H_URL_STRUCT + URL_PATH_LEN]
    ldr w3, [x16]
    mov x4, x9
    mov w5, w5
    call http_cookie_set_ex
    add x28, x28, #16
    b http_fetch.hdr_loop

http_fetch.chk_etag:
    cmp x10, #4
    b.ne http_fetch.chk_cc
    mov x0, x4
    adrp x1, hdr_etag
    add x1, x1, :lo12:hdr_etag
    mov w2, #4
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    cmp x5, #255
    b.ls http_fetch.et_ok
    mov w5, #255
http_fetch.et_ok:
    sub x0, x20, #8192    // lea rdi, [rbp - H_RESP_ETAG]
    sub x0, x0, #368
    mov x1, x9
    mov x2, x5
    str x5, [x28, #-8]!
    call mem_copy
    ldr x5, [x28], #8
    sub x0, x20, #8192    // lea rdi, [rbp - H_RESP_ETAG]
    sub x0, x0, #368
    strb wzr, [x0, x5]
    sub x16, x20, #4096    // mov [rbp - H_RESP_ETAG_LEN], r9d
    sub x16, x16, #3948
    str w5, [x16]
    b http_fetch.hdr_loop

http_fetch.chk_cc:
    cmp x10, #13
    b.ne http_fetch.hdr_loop
    mov x0, x4
    adrp x1, hdr_cc
    add x1, x1, :lo12:hdr_cc
    mov w2, #13
    stp x9, x5, [x28, #-16]!
    call str_casecmp
    ldp x9, x5, [x28], #16
    cbnz x8, http_fetch.hdr_loop
    mov x0, x9
    mov x1, x5
    adrp x2, tok_nostore
    add x2, x2, :lo12:tok_nostore
    mov w3, #8
    stp x9, x5, [x28, #-16]!
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    cmp x8, #0
    b.mi http_fetch.cc_maxage
    mov w14, #-1    // mov dword [rbp - H_CACHE_MAXAGE], -1
    sub x16, x20, #4096
    sub x16, x16, #3940
    str w14, [x16]
    b http_fetch.hdr_loop
http_fetch.cc_maxage:
    mov x0, x9
    mov x1, x5
    adrp x2, tok_maxage
    add x2, x2, :lo12:tok_maxage
    mov w3, #8
    stp x9, x5, [x28, #-16]!
    call str_find_substr_ci
    ldp x9, x5, [x28], #16
    cmp x8, #0
    b.mi http_fetch.hdr_loop
    add x0, x9, x8
    add x0, x0, #8
    mov x1, x5
    sub x1, x1, x8
    sub x1, x1, #8
    sub x2, x20, #208    // lea rdx, [rbp - H_TMP_NUM]
    call dec_to_i64
    cbz x8, http_fetch.hdr_loop
    ldr w8, [x20, #-208]    // mov eax, [rbp - H_TMP_NUM]
    cmp w8, #0
    b.mi http_fetch.hdr_loop
    sub x16, x20, #4096    // mov [rbp - H_CACHE_MAXAGE], eax
    sub x16, x16, #3940
    str w8, [x16]
    b http_fetch.hdr_loop

http_fetch.hdrs_done_parse:
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    orr w14, w14, #0x4
    strb w14, [x20, #-128]
    // cmp dword [rbp - H_IS_CHUNKED], 0
    ldr w14, [x20, #-116]
    cbnz w14, http_fetch.chk_body_complete
    // cmp dword [rbp - H_HAS_CLEN], 0
    ldr w14, [x20, #-124]
    cbnz w14, http_fetch.chk_body_complete
    ldr w8, [x20, #-112]    // mov eax, [rbp - H_STATUS]
    cmp w8, #204
    b.eq http_fetch.no_body_status
    cmp w8, #304
    b.ne http_fetch.chk_body_complete
http_fetch.no_body_status:
    mov w14, #1    // mov dword [rbp - H_HAS_CLEN], 1
    str w14, [x20, #-124]
    str xzr, [x20, #-136]    // mov qword [rbp - H_CLEN], 0

http_fetch.chk_body_complete:
    ldr x21, [x20, #-160]    // mov r12, [rbp - H_BUF_PTR]
    ldr x23, [x20, #-176]    // mov r14, [rbp - H_BUF_LEN]
    // cmp dword [rbp - H_IS_CHUNKED], 0
    ldr w14, [x20, #-116]
    cbnz w14, http_fetch.chk_chunked_done
    // cmp dword [rbp - H_HAS_CLEN], 0
    ldr w14, [x20, #-124]
    cbz w14, http_fetch.recv_loop
    ldr x8, [x20, #-192]    // mov rax, [rbp - H_BODY_OFF]
    ldr x15, [x20, #-136]    // add rax, [rbp - H_CLEN]
    add x8, x8, x15
    cmp x23, x8
    b.lo http_fetch.recv_loop
    b.hi http_fetch.body_extra
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_BODY_COMPLETE
    orr w14, w14, #0x8
    strb w14, [x20, #-128]
    b http_fetch.recv_done

http_fetch.chk_chunked_done:
    ldr x3, [x20, #-192]    // mov rcx, [rbp - H_BODY_OFF]
    add x0, x21, x3
    mov x24, x23
    sub x24, x24, x3
    mov x1, x24
    call chunked_is_complete
    cbz x8, http_fetch.recv_loop
    cmp x8, x24
    b.ne http_fetch.body_extra
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], HFL_BODY_COMPLETE
    orr w14, w14, #0x8
    strb w14, [x20, #-128]
    b http_fetch.recv_done

http_fetch.body_extra:
    ldrb w14, [x20, #-128]    // or byte [rbp - H_FLAGS], (HFL_BODY_COMPLETE | HFL_EXTRA_BYTES)
    mov w13, #40
    orr w14, w14, w13
    strb w14, [x20, #-128]
    b http_fetch.recv_done

http_fetch.maybe_stale_retry:
    ldrb w14, [x20, #-128]    // mov al, [rbp - H_FLAGS]
    bfi x8, x14, #0, #8
    and w14, w8, #0xffffff03    // and al, (HFL_REUSED | HFL_RETRY_DONE)
    bfi x8, x14, #0, #8
    and w14, w8, #0xff    // cmp al, HFL_REUSED
    cmp w14, #1
    b.ne http_fetch.cleanup_fail
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.sr_sock
    ldr w14, [x20, #-100]    // cmp dword [rbp - H_FD], 0
    cmp w14, #0
    b.lt http_fetch.sr_buf
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    call tls_close
http_fetch.sr_sock:
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    cmp w0, #0
    b.mi http_fetch.sr_buf
    call sys_close
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]
http_fetch.sr_buf:
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    cbz x0, http_fetch.sr_go
    call mem_free_pages
    str xzr, [x20, #-160]    // mov qword [rbp - H_BUF_PTR], 0
    str xzr, [x20, #-168]    // mov qword [rbp - H_BUF_CAP], 0
http_fetch.sr_go:
    str wzr, [x20, #-104]    // mov dword [rbp - H_USED_TLS], 0
    mov w14, #2    // mov dword [rbp - H_FLAGS], HFL_RETRY_DONE
    str w14, [x20, #-128]
    b http_fetch.connect_try

http_fetch.recv_done:
// Return clean HTTP/1.1 connection to thread-safe keep-alive pool (if no proxy)
    // cmp dword [rbp - H_PROXY_MODE], PROXY_NONE
    sub x16, x20, #4096
    sub x16, x16, #3952
    ldr w14, [x16]
    cbnz w14, http_fetch.close_conn
    ldrb w14, [x20, #-128]    // mov al, [rbp - H_FLAGS]
    bfi x8, x14, #0, #8
    mov w13, #-196    // and al, (HFL_HDRS_PARSED | HFL_BODY_COMPLETE | HFL_CONN_CLOSE | HFL_EXTRA_BYTES)
    and w14, w8, w13
    bfi x8, x14, #0, #8
    and w14, w8, #0xff    // cmp al, (HFL_HDRS_PARSED | HFL_BODY_COMPLETE)
    cmp w14, #12
    b.ne http_fetch.close_conn
    ldr w14, [x20, #-100]    // cmp dword [rbp - H_FD], 0
    cmp w14, #0
    b.lt http_fetch.close_conn
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.save_ka
    // cmp dword [rbp - H_TLS + TLS_PT_LEN], 0
    sub x16, x20, #412
    ldr w14, [x16]
    cbnz w14, http_fetch.close_conn

http_fetch.save_ka:
    sub x0, x20, #1864    // lea rdi, [rbp - H_URL_STRUCT]
    ldr w1, [x20, #-100]    // mov esi, [rbp - H_FD]
    mov w2, #0
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.save_ka_go
    sub x2, x20, #776    // lea rdx, [rbp - H_TLS]
http_fetch.save_ka_go:
    call ka_store_h1
    cmp w8, #0
    b.mi http_fetch.close_conn
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]
    b http_fetch.after_conn_finish

http_fetch.close_conn:
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.close_sock_only
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    call tls_close
http_fetch.close_sock_only:
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    cmp w0, #0
    b.mi http_fetch.after_conn_finish
    call sys_close
    mov w14, #-1    // mov dword [rbp - H_FD], -1
    str w14, [x20, #-100]

http_fetch.after_conn_finish:
    ldrb w14, [x20, #-128]    // test byte [rbp - H_FLAGS], HFL_HDRS_PARSED
    tst w14, #0x4
    b.eq http_fetch.cleanup_fail
    ldr x21, [x20, #-160]    // mov r12, [rbp - H_BUF_PTR]
    ldr x22, [x20, #-176]    // mov r13, [rbp - H_BUF_LEN]
    strb wzr, [x21, x22]

// 304 Not Modified revalidation
    ldr w14, [x20, #-112]    // cmp dword [rbp - H_STATUS], 304
    cmp w14, #304
    b.ne http_fetch.chk_redir_h1
    // cmp dword [rbp - H_CACHE_STALE], 0
    sub x16, x20, #4096
    sub x16, x16, #3936
    ldr w14, [x16]
    cbz w14, http_fetch.chk_redir_h1
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    cbz x0, http_fetch.reval_go
    call mem_free_pages
    str xzr, [x20, #-160]    // mov qword [rbp - H_BUF_PTR], 0
http_fetch.reval_go:
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-88]    // mov esi, [rbp - H_CUR_URL_LEN]
    ldr x2, [x20, #-80]    // mov rdx, [rbp - H_RESP]
    sub x16, x20, #4096    // mov ecx, [rbp - H_CACHE_MAXAGE]
    sub x16, x16, #3940
    ldr w3, [x16]
    cmp w3, #0
    b.pl http_fetch.reval_age_ok
    mov w3, #300
http_fetch.reval_age_ok:
    call storage_cache_revalidate
    cmp w8, #1
    b.ne http_fetch.fail
    ldr x24, [x20, #-80]    // mov r15, [rbp - H_RESP]
    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax
    mov w8, #0
    b http_fetch.ret

http_fetch.chk_redir_h1:
    ldr w8, [x20, #-112]    // mov eax, [rbp - H_STATUS]
    cmp w8, #301
    b.eq http_fetch.is_redir
    cmp w8, #302
    b.eq http_fetch.is_redir
    cmp w8, #303
    b.eq http_fetch.is_redir
    cmp w8, #307
    b.eq http_fetch.is_redir
    cmp w8, #308
    b.ne http_fetch.process_body
http_fetch.is_redir:
    // cmp qword [rbp - H_LOC_LEN], 0
    ldr x14, [x20, #-152]
    cbz x14, http_fetch.process_body
    ldr w14, [x20, #-96]    // cmp dword [rbp - H_REDIR_CNT], HTTP_MAX_REDIR
    cmp w14, #8
    b.hs http_fetch.process_body

    sub x0, x20, #1864    // lea rdi, [rbp - H_URL_STRUCT]
    ldr x1, [x20, #-160]    // mov rsi, [rbp - H_BUF_PTR]
    ldr x15, [x20, #-144]    // add rsi, [rbp - H_LOC_OFF]
    add x1, x1, x15
    ldr x2, [x20, #-152]    // mov rdx, [rbp - H_LOC_LEN]
    sub x3, x20, #3912    // lea rcx, [rbp - H_NEXT_URL]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    mov x23, x8

    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    sub x1, x20, #3912    // lea rsi, [rbp - H_NEXT_URL]
    mov x2, x23
    call mem_copy
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    strb wzr, [x0, x23]
    str x23, [x20, #-88]    // mov [rbp - H_CUR_URL_LEN], r14

    ldr w8, [x20, #-112]    // mov eax, [rbp - H_STATUS]
    cmp w8, #303
    b.hi http_fetch.redir_keep_method
    str xzr, [x20, #-56]    // mov qword [rbp - H_METHOD], HTTP_GET
    str xzr, [x20, #-64]    // mov qword [rbp - H_POST_BODY], 0
    str xzr, [x20, #-72]    // mov qword [rbp - H_POST_LEN], 0
http_fetch.redir_keep_method:
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    call mem_free_pages
    str xzr, [x20, #-160]    // mov qword [rbp - H_BUF_PTR], 0
    ldr w14, [x20, #-96]    // inc dword [rbp - H_REDIR_CNT]
    add w14, w14, #1
    str w14, [x20, #-96]
    b http_fetch.fetch_loop

http_fetch.process_body:
    ldr x21, [x20, #-160]    // mov r12, [rbp - H_BUF_PTR]
    ldr x22, [x20, #-192]    // mov r13, [rbp - H_BODY_OFF]
    ldr x23, [x20, #-176]    // mov r14, [rbp - H_BUF_LEN]

    // cmp dword [rbp - H_IS_CHUNKED], 0
    ldr w14, [x20, #-116]
    cbnz w14, http_fetch.decode_chunked

    mov x24, x23
    sub x24, x24, x22
    // cmp dword [rbp - H_HAS_CLEN], 0
    ldr w14, [x20, #-124]
    cbz w14, http_fetch.shift_plain
    ldr x8, [x20, #-136]    // mov rax, [rbp - H_CLEN]
    cmp x8, #0
    b.mi http_fetch.shift_plain
    cmp x8, x24
    b.hs http_fetch.shift_plain
    mov x24, x8
http_fetch.shift_plain:
    mov x0, x21
    add x1, x21, x22
    mov x2, x24
    call mem_copy
    str x24, [x20, #-176]    // mov [rbp - H_BUF_LEN], r15
    b http_fetch.maybe_decompress

http_fetch.decode_chunked:
    add x1, x21, x22
    add x4, x21, x23
    mov x0, x21
    mov w24, #0
http_fetch.chk_loop:
    cmp x1, x4
    b.hs http_fetch.chk_done
    mov x5, x1
http_fetch.chk_eol:
    cmp x5, x4
    b.hs http_fetch.chk_parse_sz
    ldrb w14, [x5]
    cmp w14, #10
    b.eq http_fetch.chk_parse_sz
    add x5, x5, #1
    b http_fetch.chk_eol
http_fetch.chk_parse_sz:
    stp x1, x0, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    mov x0, x1
    mov x1, x5
    sub x1, x1, x0
    sub x2, x20, #208    // lea rdx, [rbp - H_TMP_NUM]
    call hex_to_u64
    ldp x5, x4, [x28], #16
    ldp x1, x0, [x28], #16
    cbz x8, http_fetch.chk_done
    mov x1, x5
    cmp x1, x4
    b.hs http_fetch.chk_done
    add x1, x1, #1
    ldr x3, [x20, #-208]    // mov rcx, [rbp - H_TMP_NUM]
    cbz x3, http_fetch.chk_done
    mov x8, x4
    sub x8, x8, x1
    cmp x3, x8
    csel x3, x8, x3, hi
    add x24, x24, x3
    bl __rep_movsb
    cmp x1, x4
    b.hs http_fetch.chk_done
    ldrb w14, [x1]
    cmp w14, #13
    b.ne http_fetch.chk_skip_lf
    add x1, x1, #1
    cmp x1, x4
    b.hs http_fetch.chk_done
http_fetch.chk_skip_lf:
    ldrb w14, [x1]
    cmp w14, #10
    b.ne http_fetch.chk_loop
    add x1, x1, #1
    b http_fetch.chk_loop
http_fetch.chk_done:
    str x24, [x20, #-176]    // mov [rbp - H_BUF_LEN], r15

http_fetch.maybe_decompress:
    ldr x8, [x20, #-176]    // mov rax, [rbp - H_BUF_LEN]
    str x8, [x20, #-216]    // mov [rbp - H_WIRE_LEN], rax
    ldr w8, [x20, #-120]    // mov eax, [rbp - H_CONTENT_ENC]
    cbz w8, http_fetch.finish_resp
    ldr x22, [x20, #-176]    // mov r13, [rbp - H_BUF_LEN]
    cbz x22, http_fetch.finish_resp

    cmp w8, #3
    b.ne http_fetch.dec_gz_def

// Brotli (guard first-time static dictionary init with g_br_lock)
    adrp x16, g_br_primed
    ldr w14, [x16, :lo12:g_br_primed]
    cbnz w14, http_fetch.br_unlocked
    adrp x0, g_br_lock
    add x0, x0, :lo12:g_br_lock
    call spin_lock
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-176]    // mov rsi, [rbp - H_BUF_LEN]
    sub x2, x20, #4096    // lea rdx, [rbp - H_BR_PTR]
    sub x2, x2, #3920
    sub x3, x20, #200    // lea rcx, [rbp - H_DEC_LEN]
    sub x4, x20, #4096    // lea r8,  [rbp - H_BR_CAP]
    sub x4, x4, #3928
    call brotli_decompress
    mov x21, x8
    mov w14, #1
    adrp x16, g_br_primed
    str w14, [x16, :lo12:g_br_primed]
    adrp x0, g_br_lock
    add x0, x0, :lo12:g_br_lock
    call spin_unlock
    mov x8, x21
    b http_fetch.br_chk
http_fetch.br_unlocked:
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-176]    // mov rsi, [rbp - H_BUF_LEN]
    sub x2, x20, #4096    // lea rdx, [rbp - H_BR_PTR]
    sub x2, x2, #3920
    sub x3, x20, #200    // lea rcx, [rbp - H_DEC_LEN]
    sub x4, x20, #4096    // lea r8,  [rbp - H_BR_CAP]
    sub x4, x4, #3928
    call brotli_decompress
http_fetch.br_chk:
    cmp x8, #0
    b.mi http_fetch.cleanup_fail
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    call mem_free_pages
    sub x16, x20, #4096    // mov rax, [rbp - H_BR_PTR]
    sub x16, x16, #3920
    ldr x8, [x16]
    str x8, [x20, #-160]    // mov [rbp - H_BUF_PTR], rax
    sub x16, x20, #4096    // mov rax, [rbp - H_BR_CAP]
    sub x16, x16, #3928
    ldr x8, [x16]
    str x8, [x20, #-168]    // mov [rbp - H_BUF_CAP], rax
    ldr x8, [x20, #-200]    // mov rax, [rbp - H_DEC_LEN]
    str x8, [x20, #-176]    // mov [rbp - H_BUF_LEN], rax
    mov w14, #1    // mov dword [rbp - H_USED_BR], 1
    sub x16, x20, #4096
    sub x16, x16, #3932
    str w14, [x16]
    b http_fetch.finish_resp

http_fetch.dec_gz_def:
    lsl x23, x22, #3
    cmp x23, #524288
    b.hs http_fetch.dec_cap_chk
    mov w23, #0x80000
http_fetch.dec_cap_chk:
    cmp x23, #4194304    // cmp r14, HTTP_MAX_CAP
    b.ls http_fetch.dec_round
    mov w23, #0x400000    // mov r14, HTTP_MAX_CAP
http_fetch.dec_round:
    add x23, x23, #4095
    and x23, x23, #0xfffffffffffff000

http_fetch.dec_try:
    mov x0, x23
    call mem_alloc_pages
    cbz x8, http_fetch.cleanup_fail
    mov x24, x8

    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-176]    // mov rsi, [rbp - H_BUF_LEN]
    mov x2, x24
    sub x3, x23, #1
    sub x4, x20, #200    // lea r8, [rbp - H_DEC_LEN]
    ldr w14, [x20, #-120]    // cmp dword [rbp - H_CONTENT_ENC], 1
    cmp w14, #1
    b.eq http_fetch.do_gzip
    call inflate_zlib
    cmp x8, #0
    b.pl http_fetch.dec_ok
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-176]    // mov rsi, [rbp - H_BUF_LEN]
    mov x2, x24
    sub x3, x23, #1
    sub x4, x20, #200    // lea r8, [rbp - H_DEC_LEN]
    call inflate_raw
    cmp x8, #0
    b.pl http_fetch.dec_ok
    b http_fetch.dec_retry
http_fetch.do_gzip:
    call inflate_gzip
    cmp x8, #0
    b.pl http_fetch.dec_ok

http_fetch.dec_retry:
    mov x0, x24
    mov x1, x23
    call mem_free_pages
    cmp x23, #4194304    // cmp r14, HTTP_MAX_CAP
    b.hs http_fetch.cleanup_fail
    mov w23, #0x400000    // mov r14, HTTP_MAX_CAP
    b http_fetch.dec_try

http_fetch.dec_ok:
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    call mem_free_pages
    str x24, [x20, #-160]    // mov [rbp - H_BUF_PTR], r15
    str x23, [x20, #-168]    // mov [rbp - H_BUF_CAP], r14
    ldr x8, [x20, #-200]    // mov rax, [rbp - H_DEC_LEN]
    str x8, [x20, #-176]    // mov [rbp - H_BUF_LEN], rax

http_fetch.finish_resp:
    ldr x21, [x20, #-160]    // mov r12, [rbp - H_BUF_PTR]
    ldr x22, [x20, #-176]    // mov r13, [rbp - H_BUF_LEN]
    ldr x23, [x20, #-168]    // mov r14, [rbp - H_BUF_CAP]
    cmp x22, x23
    b.hs http_fetch.skip_nul
    strb wzr, [x21, x22]
http_fetch.skip_nul:
    ldr x24, [x20, #-80]    // mov r15, [rbp - H_RESP]
    ldr w8, [x20, #-112]    // mov eax, [rbp - H_STATUS]
    str w8, [x24]    // mov [r15 + RESP_STATUS], eax
    ldr w8, [x20, #-104]    // mov eax, [rbp - H_USED_TLS]
    str w8, [x24, #4]    // mov [r15 + RESP_USED_TLS], eax
    str wzr, [x24, #1280]    // mov dword [r15 + RESP_USED_H2], 0
    str wzr, [x24, #1304]    // mov dword [r15 + RESP_USED_H3], 0
    ldr w8, [x20, #-232]    // mov eax, [rbp - H_USED_PQ]
    str w8, [x24, #1308]    // mov [r15 + RESP_USED_PQ], eax
    sub x16, x20, #4096    // mov eax, [rbp - H_USED_BR]
    sub x16, x16, #3932
    ldr w8, [x16]
    str w8, [x24, #1312]    // mov [r15 + RESP_USED_BR], eax
    ldr w8, [x20, #-228]    // mov eax, [rbp - H_CERT_OK]
    str w8, [x24, #1284]    // mov [r15 + RESP_CERT_VERIFIED], eax
    ldr w8, [x20, #-220]    // mov eax, [rbp - H_DNS_US]
    str w8, [x24, #1288]    // mov [r15 + RESP_DNS_US], eax
    ldr w8, [x20, #-224]    // mov eax, [rbp - H_TLS_US]
    str w8, [x24, #1292]    // mov [r15 + RESP_TLS_US], eax
    ldr x8, [x20, #-216]    // mov rax, [rbp - H_WIRE_LEN]
    str x8, [x24, #1296]    // mov [r15 + RESP_RAW_WIRE_LEN], rax
    str x21, [x24, #8]    // mov [r15 + RESP_BODY_PTR], r12
    str x22, [x24, #16]    // mov [r15 + RESP_BODY_LEN], r13
    str x23, [x24, #24]    // mov [r15 + RESP_BODY_CAP], r14

    ldr x3, [x20, #-88]    // mov rcx, [rbp - H_CUR_URL_LEN]
    add x0, x24, #48    // lea rdi, [r15 + RESP_FINAL_URL]
    sub x1, x20, #2888    // lea rsi, [rbp - H_CUR_URL]
    mov x2, x3
    str x3, [x28, #-8]!
    call mem_copy
    ldr x3, [x28], #8
    add x16, x24, x3    // mov byte [r15 + RESP_FINAL_URL + rcx], 0
    strb wzr, [x16, #48]
    str w3, [x24, #40]    // mov [r15 + RESP_FINAL_URL_LEN], ecx

    call sys_now_us
    ldr x15, [x20, #-48]    // sub rax, [rbp - H_START_US]
    sub x8, x8, x15
    str x8, [x24, #32]    // mov [r15 + RESP_ELAPSED_US], rax

    // cmp qword [rbp - H_METHOD], HTTP_GET
    ldr x14, [x20, #-56]
    cbnz x14, http_fetch.h1_ret_ok
    ldr w14, [x24]    // cmp dword [r15 + RESP_STATUS], 200
    cmp w14, #200
    b.ne http_fetch.h1_ret_ok
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_lock
    sub x0, x20, #2888    // lea rdi, [rbp - H_CUR_URL]
    ldr w1, [x20, #-88]    // mov esi, [rbp - H_CUR_URL_LEN]
    ldr x2, [x24, #8]    // mov rdx, [r15 + RESP_BODY_PTR]
    ldr x3, [x24, #16]    // mov rcx, [r15 + RESP_BODY_LEN]
    mov w4, #0
    // cmp dword [rbp - H_RESP_ETAG_LEN], 0
    sub x16, x20, #4096
    sub x16, x16, #3948
    ldr w14, [x16]
    cbz w14, http_fetch.h1_store_go
    sub x4, x20, #8192    // lea r8, [rbp - H_RESP_ETAG]
    sub x4, x4, #368
http_fetch.h1_store_go:
    sub x16, x20, #4096    // mov r9d, [rbp - H_CACHE_MAXAGE]
    sub x16, x16, #3940
    ldr w5, [x16]
    call storage_cache_store
    adrp x0, g_storage_lock
    add x0, x0, :lo12:g_storage_lock
    call spin_unlock
http_fetch.h1_ret_ok:
    mov w8, #0
    b http_fetch.ret

http_fetch.cleanup_fail:
    ldr w14, [x20, #-236]    // cmp dword [rbp - H_H2_SLOT], 0
    cmp w14, #0
    b.lt http_fetch.cf_tls
    ldr w0, [x20, #-236]    // mov edi, [rbp - H_H2_SLOT]
    mov w1, #0
    call ka_release_h2
http_fetch.cf_tls:
    // cmp dword [rbp - H_USED_TLS], 0
    ldr w14, [x20, #-104]
    cbz w14, http_fetch.cf_sock
    ldr w14, [x20, #-100]    // cmp dword [rbp - H_FD], 0
    cmp w14, #0
    b.lt http_fetch.cf_buf
    sub x0, x20, #776    // lea rdi, [rbp - H_TLS]
    call tls_close
http_fetch.cf_sock:
    ldr w0, [x20, #-100]    // mov edi, [rbp - H_FD]
    cmp w0, #0
    b.mi http_fetch.cf_buf
    call sys_close
http_fetch.cf_buf:
    ldr x0, [x20, #-160]    // mov rdi, [rbp - H_BUF_PTR]
    ldr x1, [x20, #-168]    // mov rsi, [rbp - H_BUF_CAP]
    cbz x0, http_fetch.fail
    call mem_free_pages
http_fetch.fail:
    mov x8, #-1
http_fetch.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// http_fetch_batch_same_origin(rdi=base_url_ptr, rsi=paths_ptrs_arr,
//                              rdx=paths_lens_arr, rcx=resps_arr_ptrs, r8=count) -> rax
// ============================================================================

http_fetch_batch_same_origin:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #2632    // sub rsp, B_FRAME

    cbz x4, http_fetch_batch_same_origin.ret_zero
    cbz x0, http_fetch_batch_same_origin.ret_err
    cbz x1, http_fetch_batch_same_origin.ret_err
    cbz x2, http_fetch_batch_same_origin.ret_err
    cbz x3, http_fetch_batch_same_origin.ret_err

    cmp x4, #32
    b.ls http_fetch_batch_same_origin.cnt_ok
    mov w4, #32
http_fetch_batch_same_origin.cnt_ok:
    str x0, [x20, #-48]    // mov [rbp - B_BASE_URL], rdi
    str x1, [x20, #-56]    // mov [rbp - B_PATHS], rsi
    str x2, [x20, #-64]    // mov [rbp - B_PLENS], rdx
    str x3, [x20, #-72]    // mov [rbp - B_RESPS], rcx
    str w4, [x20, #-80]    // mov [rbp - B_COUNT], r8d
    str wzr, [x20, #-84]    // mov dword [rbp - B_OK_CNT], 0
    mov w14, #-1    // mov dword [rbp - B_H2_SLOT], -1
    str w14, [x20, #-88]

// Try to check out an IDLE same-origin H2 slot from g_ka_pool
    // cmp dword [rel g_proxy_type], PROXY_NONE
    adrp x16, g_proxy_type
    ldr w14, [x16, :lo12:g_proxy_type]
    cbnz w14, http_fetch_batch_same_origin.seq_fallback
    mov x19, x0
    ldr w14, [x19]    // cmp dword [rbx + URL_SCHEME], SCHEME_HTTPS
    cmp w14, #2
    b.ne http_fetch_batch_same_origin.seq_fallback

    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_lock
    adrp x21, g_ka_pool
    add x21, x21, :lo12:g_ka_pool
    mov w22, #0
http_fetch_batch_same_origin.find_h2:
    cmp w22, #6    // cmp r13d, KA_POOL_SLOTS
    b.hs http_fetch_batch_same_origin.h2_miss
    mov x13, #800    // imul rax, r13, KAS_SIZE
    mul x8, x22, x13
    add x23, x21, x8
    ldr w14, [x23]    // cmp dword [r14 + KAS_STATE], KAS_IDLE
    cmp w14, #1
    b.ne http_fetch_batch_same_origin.fh2_n
    ldr w14, [x23, #20]    // cmp dword [r14 + KAS_IS_H2], 1
    cmp w14, #1
    b.ne http_fetch_batch_same_origin.fh2_n
    ldr w14, [x23, #760]    // cmp dword [r14 + KAS_H2 + H2CONN_ACTIVE], 1
    cmp w14, #1
    b.ne http_fetch_batch_same_origin.fh2_n
    ldr w8, [x19, #4]    // mov eax, [rbx + URL_PORT]
    ldr w15, [x23, #8]    // cmp eax, [r14 + KAS_PORT]
    cmp w8, w15
    b.ne http_fetch_batch_same_origin.fh2_n
    add x0, x23, #32    // lea rdi, [r14 + KAS_HOST]
    ldr w1, [x23, #16]    // mov esi, [r14 + KAS_HOST_LEN]
    add x2, x19, #16    // lea rdx, [rbx + URL_HOST]
    ldr w3, [x19, #8]    // mov ecx, [rbx + URL_HOST_LEN]
    call str_eq_ci
    cbz x8, http_fetch_batch_same_origin.fh2_n
    mov w14, #2    // mov dword [r14 + KAS_STATE], KAS_BUSY_H2
    str w14, [x23]
    str w22, [x20, #-88]    // mov [rbp - B_H2_SLOT], r13d
    ldr w8, [x23, #672]    // mov eax, [r14 + KAS_TLS + TLS_USED_PQ]
    str w8, [x20, #-92]    // mov [rbp - B_USED_PQ], eax
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    b http_fetch_batch_same_origin.got_h2
http_fetch_batch_same_origin.fh2_n:
    add w22, w22, #1
    b http_fetch_batch_same_origin.find_h2
http_fetch_batch_same_origin.h2_miss:
    adrp x0, g_ka_lock
    add x0, x0, :lo12:g_ka_lock
    call spin_unlock
    b http_fetch_batch_same_origin.seq_fallback

http_fetch_batch_same_origin.got_h2:
    call sys_now_us
    str x8, [x20, #-96]    // mov [rbp - B_START_US], rax

    mov w21, #0
    ldr x22, [x20, #-56]    // mov r13, [rbp - B_PATHS]
    ldr x23, [x20, #-64]    // mov r14, [rbp - B_PLENS]
    ldr x24, [x20, #-72]    // mov r15, [rbp - B_RESPS]
http_fetch_batch_same_origin.build_reqs:
    ldr w15, [x20, #-80]    // cmp r12d, [rbp - B_COUNT]
    cmp w21, w15
    b.hs http_fetch_batch_same_origin.run_h2_batch
    mov x13, #48    // imul rcx, r12, H2REQ_SIZE
    mul x3, x21, x13
    add x2, x20, x3    // lea rdx, [rbp - B_REQS + rcx]
    sub x2, x2, #2672
    ldr x8, [x22, x21, lsl #3]
    str x8, [x2]    // mov [rdx + H2REQ_PATH_PTR], rax
    ldr w8, [x23, x21, lsl #2]
    str w8, [x2, #8]    // mov [rdx + H2REQ_PATH_LEN], eax
    str wzr, [x2, #12]    // mov dword [rdx + H2REQ_METHOD], HTTP_GET
    str xzr, [x2, #16]    // mov qword [rdx + H2REQ_BODY_PTR], 0
    str xzr, [x2, #24]    // mov qword [rdx + H2REQ_BODY_LEN], 0
    ldr x8, [x24, x21, lsl #3]
    str x8, [x2, #32]    // mov [rdx + H2REQ_RESP_PTR], rax
    str wzr, [x2, #40]    // mov dword [rdx + H2REQ_STREAM_ID], 0
    str wzr, [x2, #44]    // mov dword [rdx + H2REQ_DONE], 0
    add w21, w21, #1
    b http_fetch_batch_same_origin.build_reqs

http_fetch_batch_same_origin.run_h2_batch:
    ldr x19, [x20, #-48]    // mov rbx, [rbp - B_BASE_URL]
    ldr w8, [x20, #-88]    // mov eax, [rbp - B_H2_SLOT]
    mov x13, #800    // imul rcx, rax, KAS_SIZE
    mul x3, x8, x13
    adrp x0, g_ka_pool
    add x0, x0, :lo12:g_ka_pool
    add x0, x0, x3
    add x0, x0, #736    // add rdi, KAS_H2
    add x1, x19, #16    // lea rsi, [rbx + URL_HOST]
    ldr w2, [x19, #8]    // mov edx, [rbx + URL_HOST_LEN]
    sub x3, x20, #2672    // lea rcx, [rbp - B_REQS]
    ldr w4, [x20, #-80]    // mov r8d, [rbp - B_COUNT]
    call h2_fetch_multi
    mov x21, x8

    ldr w0, [x20, #-88]    // mov edi, [rbp - B_H2_SLOT]
    mov w14, #-1    // mov dword [rbp - B_H2_SLOT], -1
    str w14, [x20, #-88]
    mov w1, #1
    cmp x21, #0
    b.pl http_fetch_batch_same_origin.rel_h2_b
    mov w1, #0
http_fetch_batch_same_origin.rel_h2_b:
    call ka_release_h2
    cmp x21, #0
    b.mi http_fetch_batch_same_origin.seq_fallback

    call sys_now_us
    ldr x15, [x20, #-96]    // sub rax, [rbp - B_START_US]
    sub x8, x8, x15
    str x8, [x20, #-104]    // mov [rbp - B_ELAPSED_US], rax

    mov w21, #0
http_fetch_batch_same_origin.post_lp:
    ldr w15, [x20, #-80]    // cmp r12d, [rbp - B_COUNT]
    cmp w21, w15
    b.hs http_fetch_batch_same_origin.batch_done
    ldr x24, [x20, #-72]    // mov r15, [rbp - B_RESPS]
    ldr x23, [x24, x21, lsl #3]
    ldr w8, [x23]    // mov eax, [r14 + RESP_STATUS]
    cbz w8, http_fetch_batch_same_origin.retry_item
    cmp w8, #301
    b.eq http_fetch_batch_same_origin.item_redir_chk
    cmp w8, #302
    b.eq http_fetch_batch_same_origin.item_redir_chk
    cmp w8, #303
    b.eq http_fetch_batch_same_origin.item_redir_chk
    cmp w8, #307
    b.eq http_fetch_batch_same_origin.item_redir_chk
    cmp w8, #308
    b.ne http_fetch_batch_same_origin.item_ok

http_fetch_batch_same_origin.item_redir_chk:
    // cmp dword [r14 + RESP_FINAL_URL_LEN], 0
    ldr w14, [x23, #40]
    cbz w14, http_fetch_batch_same_origin.item_ok
    ldr x0, [x20, #-48]    // mov rdi, [rbp - B_BASE_URL]
    add x1, x23, #48    // lea rsi, [r14 + RESP_FINAL_URL]
    ldr w2, [x23, #40]    // mov edx, [r14 + RESP_FINAL_URL_LEN]
    sub x3, x20, #1136    // lea rcx, [rbp - B_URL_BUF]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    mov x22, x8
    mov x0, x23
    call http_response_free
    sub x0, x20, #1136    // lea rdi, [rbp - B_URL_BUF]
    mov x1, x22
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    mov x5, x23
    call http_fetch
    cmp x8, #0
    b.mi http_fetch_batch_same_origin.post_next
    ldr w14, [x20, #-84]    // inc dword [rbp - B_OK_CNT]
    add w14, w14, #1
    str w14, [x20, #-84]
    b http_fetch_batch_same_origin.post_next

http_fetch_batch_same_origin.retry_item:
    ldr x0, [x20, #-48]    // mov rdi, [rbp - B_BASE_URL]
    ldr x8, [x20, #-56]    // mov rax, [rbp - B_PATHS]
    ldr x1, [x8, x21, lsl #3]
    ldr x8, [x20, #-64]    // mov rax, [rbp - B_PLENS]
    ldr w2, [x8, x21, lsl #2]
    sub x3, x20, #1136    // lea rcx, [rbp - B_URL_BUF]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    sub x0, x20, #1136    // lea rdi, [rbp - B_URL_BUF]
    mov x1, x8
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    mov x5, x23
    call http_fetch
    cmp x8, #0
    b.mi http_fetch_batch_same_origin.post_next
    ldr w14, [x20, #-84]    // inc dword [rbp - B_OK_CNT]
    add w14, w14, #1
    str w14, [x20, #-84]
    b http_fetch_batch_same_origin.post_next

http_fetch_batch_same_origin.item_ok:
    ldr w8, [x20, #-92]    // mov eax, [rbp - B_USED_PQ]
    str w8, [x23, #1308]    // mov [r14 + RESP_USED_PQ], eax
    ldr x8, [x20, #-104]    // mov rax, [rbp - B_ELAPSED_US]
    str x8, [x23, #32]    // mov [r14 + RESP_ELAPSED_US], rax
    str wzr, [x23, #1288]    // mov dword [r14 + RESP_DNS_US], 0
    ldr x0, [x20, #-48]    // mov rdi, [rbp - B_BASE_URL]
    ldr x8, [x20, #-56]    // mov rax, [rbp - B_PATHS]
    ldr x1, [x8, x21, lsl #3]
    ldr x8, [x20, #-64]    // mov rax, [rbp - B_PLENS]
    ldr w2, [x8, x21, lsl #2]
    add x3, x23, #48    // lea rcx, [r14 + RESP_FINAL_URL]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    str w8, [x23, #40]    // mov [r14 + RESP_FINAL_URL_LEN], eax
    ldr w14, [x20, #-84]    // inc dword [rbp - B_OK_CNT]
    add w14, w14, #1
    str w14, [x20, #-84]

http_fetch_batch_same_origin.post_next:
    add w21, w21, #1
    b http_fetch_batch_same_origin.post_lp

http_fetch_batch_same_origin.seq_fallback:
    mov w21, #0
http_fetch_batch_same_origin.seq_lp:
    ldr w15, [x20, #-80]    // cmp r12d, [rbp - B_COUNT]
    cmp w21, w15
    b.hs http_fetch_batch_same_origin.batch_done
    ldr x0, [x20, #-48]    // mov rdi, [rbp - B_BASE_URL]
    ldr x8, [x20, #-56]    // mov rax, [rbp - B_PATHS]
    ldr x1, [x8, x21, lsl #3]
    ldr x8, [x20, #-64]    // mov rax, [rbp - B_PLENS]
    ldr w2, [x8, x21, lsl #2]
    sub x3, x20, #1136    // lea rcx, [rbp - B_URL_BUF]
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    mov x22, x8
    ldr x8, [x20, #-72]    // mov rax, [rbp - B_RESPS]
    ldr x5, [x8, x21, lsl #3]
    sub x0, x20, #1136    // lea rdi, [rbp - B_URL_BUF]
    mov x1, x22
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    call http_fetch
    cmp x8, #0
    b.mi http_fetch_batch_same_origin.seq_next
    ldr w14, [x20, #-84]    // inc dword [rbp - B_OK_CNT]
    add w14, w14, #1
    str w14, [x20, #-84]
http_fetch_batch_same_origin.seq_next:
    add w21, w21, #1
    b http_fetch_batch_same_origin.seq_lp

http_fetch_batch_same_origin.batch_done:
    // cmp dword [rbp - B_OK_CNT], 0
    ldr w14, [x20, #-84]
    cbz w14, http_fetch_batch_same_origin.ret_err
http_fetch_batch_same_origin.ret_zero:
    mov w8, #0
    b http_fetch_batch_same_origin.batch_ret
http_fetch_batch_same_origin.ret_err:
    mov x8, #-1
http_fetch_batch_same_origin.batch_ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// http_fetch_parallel(rdi=url_ptrs_array, rsi=resp_array, edx=count, ecx=insecure_flag) -> eax = ok_count
// Dispatches up to 64 cross-origin/same-origin URLs concurrently across the
// worker thread pool using atomic work-stealing + 6-slot keep-alive/H2 reuse!
// ============================================================================

// Worker callback invoked by threads_parallel_for(edi=start, esi=end, rdx=ctx)
http_pf_worker:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x2    // PF_CTX*

http_pf_worker.steal_lp:
    mov w8, #1
    add x16, x21, #20    // lock xadd [r12 + PF_NEXT_IDX], eax
.Lt2:
    ldaxr w14, [x16]
    add w15, w14, w8
    stlxr w13, w15, [x16]
    cbnz w13, .Lt2
    dmb ish
    mov w8, w14
    ldr w15, [x21, #16]    // cmp eax, [r12 + PF_COUNT]
    cmp w8, w15
    b.hs http_pf_worker.done
    mov w22, w8    // job_idx

    ldr x19, [x21]    // mov rbx, [r12 + PF_URLS]
    ldr x23, [x19, x22, lsl #3]    // url_cstr
    mov x13, #1344    // imul r15, r13, RESP_SIZE
    mul x24, x22, x13
    ldr x15, [x21, #8]    // add r15, [r12 + PF_RESPS]  ; &resp_array[job_idx]
    add x24, x24, x15

    cbz x23, http_pf_worker.zero_slot
    mov x0, x23
    call str_len
    cbz x8, http_pf_worker.zero_slot

    mov x0, x23
    mov x1, x8
    mov w2, #0    // mov edx, HTTP_GET
    mov w3, #0
    mov w4, #0
    mov x5, x24
    call http_fetch
    cbnz x8, http_pf_worker.steal_lp
    mov w12, #1    // lock inc dword [r12 + PF_OK_COUNT]
    add x16, x21, #24
.Lt3:
    ldaxr w14, [x16]
    add w15, w14, w12
    stlxr w13, w15, [x16]
    cbnz w13, .Lt3
    dmb ish
    b http_pf_worker.steal_lp

http_pf_worker.zero_slot:
    mov x0, x24
    mov w1, #1344    // mov esi, RESP_SIZE
    call mem_zero
    b http_pf_worker.steal_lp

http_pf_worker.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

http_fetch_parallel:
    mov w8, #0
    cbz x0, http_fetch_parallel.ret_fast
    cbz x1, http_fetch_parallel.ret_fast
    cmp w2, #0
    b.le http_fetch_parallel.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // [0..31]=PF_CTX, [32]=saved_insecure, [36]=dummy_byte

    cmp w2, #64
    b.ls http_fetch_parallel.cnt_ok
    mov w2, #64
http_fetch_parallel.cnt_ok:
    str x0, [x28]    // mov [rsp + PF_URLS], rdi
    str x1, [x28, #8]    // mov [rsp + PF_RESPS], rsi
    str w2, [x28, #16]    // mov [rsp + PF_COUNT], edx
    str wzr, [x28, #20]    // mov dword [rsp + PF_NEXT_IDX], 0
    str wzr, [x28, #24]    // mov dword [rsp + PF_OK_COUNT], 0
    mov w21, w2    // count

// Temporarily honor insecure_flag if non-zero
    adrp x16, g_tls_insecure
    ldr w8, [x16, :lo12:g_tls_insecure]
    str w8, [x28, #32]
    cbz w3, http_fetch_parallel.chk_single
    mov w14, #1
    adrp x16, g_tls_insecure
    str w14, [x16, :lo12:g_tls_insecure]

http_fetch_parallel.chk_single:
    cmp w21, #1
    b.ne http_fetch_parallel.multi
// Single URL fast path (no thread dispatch overhead)
    mov w0, #0
    mov w1, #1
    mov x2, x28
    call http_pf_worker
    b http_fetch_parallel.restore_insec

http_fetch_parallel.multi:
// Ensure worker pool is initialized (up to 4 workers + calling thread = 5 concurrent!)
    call threads_get_count
    cbnz w8, http_fetch_parallel.warm_caches
    mov w0, #4
    call threads_init

http_fetch_parallel.warm_caches:
// Pre-warm single-init global caches on main thread before spawning parallel workers!
// 1) X.509 system CA trust store (only if at least one URL uses https://, avoiding ~8ms on plain HTTP)
    mov w3, #0
http_fetch_parallel.chk_any_https:
    cmp w3, w21
    b.hs http_fetch_parallel.skip_x509_warm
    ldr x8, [x28]    // mov rax, [rsp + PF_URLS]
    ldr x2, [x8, x3, lsl #3]
    cbz x2, http_fetch_parallel.cah_next
    ldrb w14, [x2, #4]
    cmp w14, #115
    b.eq http_fetch_parallel.do_x509_warm
    ldrb w14, [x2, #4]
    cmp w14, #83
    b.eq http_fetch_parallel.do_x509_warm
http_fetch_parallel.cah_next:
    add w3, w3, #1
    b http_fetch_parallel.chk_any_https
http_fetch_parallel.do_x509_warm:
    call x509_load_trust_store
http_fetch_parallel.skip_x509_warm:
// 2) CRC-32 lookup table (avoids lazy-init race in inflate.asm)
    strb wzr, [x28, #36]
    add x0, x28, #36
    mov w1, #0
    call crc32_compute

// Dispatch across all workers + calling thread using range [0, 16) (>= 8 threshold in threads_parallel_for!)
// Each thread runs http_pf_worker and steals jobs atomically via lock xadd.
    mov w12, #1
    adrp x16, g_parallel_active
    add x16, x16, :lo12:g_parallel_active
.Lt4:
    ldaxr w14, [x16]
    add w15, w14, w12
    stlxr w13, w15, [x16]
    cbnz w13, .Lt4
    dmb ish
    mov w0, #0
    mov w1, #16
    adrp x2, http_pf_worker
    add x2, x2, :lo12:http_pf_worker
    mov x3, x28
    call threads_parallel_for
    mov w12, #1
    adrp x16, g_parallel_active
    add x16, x16, :lo12:g_parallel_active
.Lt5:
    ldaxr w14, [x16]
    sub w15, w14, w12
    stlxr w13, w15, [x16]
    cbnz w13, .Lt5
    dmb ish

http_fetch_parallel.restore_insec:
    ldr w8, [x28, #32]
    adrp x16, g_tls_insecure
    str w8, [x16, :lo12:g_tls_insecure]
    ldr w8, [x28, #24]    // mov eax, [rsp + PF_OK_COUNT]

    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
http_fetch_parallel.ret_fast:
    return

