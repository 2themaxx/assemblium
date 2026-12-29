// Translated from src/net/serve.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/serve.asm - Pure x86-64 Assembly Warm HTTP/1.1 JSON API Server (assemblium serve)
// Binds strictly to 127.0.0.1:<port> with SO_REUSEADDR & TCP_NODELAY.
// Zero C, zero libc, zero external libraries. System V AMD64 ABI.
//
// Export:
//   serve_run_loop(rdi=bs_ptr, esi=port, edx=workers) -> eax = 0 ok, -1 err
//
// Endpoints:
//   GET  /health
//   POST /v1/fetch
//   POST /v1/markdown
//   POST /v1/screenshot
//   POST /v1/a11y
//   POST /v1/extract

// 2 MB demand-paged workspace layout (allocated once per serve_run_loop)

.section .rodata, "a", %progbits
.balign 4

srv_hex_lc:
    .ascii "0123456789abcdef"
srv_crlf2:
    .byte 13, 10, 13, 10
srv_hdr_clen:
    .ascii "content-length:"

// Startup stderr notice
srv_msg_listen:
    .ascii "Assemblium serve listening on http://127.0.0.1:"
    .byte 0
srv_msg_nl:
    .byte 10

// Routes
rt_get_health:
    .ascii "GET /health"
rt_post_fetch:
    .ascii "POST /v1/fetch"
rt_post_md:
    .ascii "POST /v1/markdown"
rt_post_shot:
    .ascii "POST /v1/screenshot"
rt_post_a11y:
    .ascii "POST /v1/a11y"
rt_post_extract:
    .ascii "POST /v1/extract"

// JSON request keys
k_url:
    .ascii "url"
k_proxy:
    .ascii "proxy"
k_headers:
    .ascii "headers"
k_block_assets:
    .ascii "block_assets"
k_wait_for:
    .ascii "wait_for"
k_main_only:
    .ascii "main_only"
k_som:
    .ascii "som"
k_select:
    .ascii "select"
k_width:
    .ascii "width"
k_height:
    .ascii "height"

// HTTP status & headers
http_200_hdr:
    .ascii "HTTP/1.1 200 OK"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10
    .ascii "Content-Length: "
    .byte 0
http_400_resp:
    .ascii "HTTP/1.1 400 Bad Request"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10
    .ascii "Content-Length: 27"
    .byte 13, 10, 13, 10
    .ascii "{\042error\042:\042missing url key\042}"
http_404_resp:
    .ascii "HTTP/1.1 404 Not Found"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10
    .ascii "Content-Length: 21"
    .byte 13, 10, 13, 10
    .ascii "{\042error\042:\042not found\042}"
http_502_resp:
    .ascii "HTTP/1.1 502 Bad Gateway"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10
    .ascii "Content-Length: 29"
    .byte 13, 10, 13, 10
    .ascii "{\042error\042:\042navigation failed\042}"

http_health_resp:
    .ascii "HTTP/1.1 200 OK"
    .byte 13, 10
    .ascii "Content-Type: application/json"
    .byte 13, 10
    .ascii "Connection: close"
    .byte 13, 10
    .ascii "Content-Length: 56"
    .byte 13, 10, 13, 10
    .ascii "{\042status\042:\042ok\042,\042version\042:\0420.10.1\042,\042engine\042:\042assemblium\042}"

// JSON response fragments
j_url_open:
    .ascii "{\042url\042:\042"
    .byte 0
j_final_url:
    .ascii "\042,\042final_url\042:\042"
    .byte 0
j_status:
    .ascii "\042,\042status\042:"
    .byte 0
j_title_after_num:
    .ascii ",\042title\042:\042"
    .byte 0
j_title_after_str:
    .ascii "\042,\042title\042:\042"
    .byte 0
j_html_len:
    .ascii "\042,\042html_len\042:"
    .byte 0
j_timing_ms:
    .ascii ",\042timing_ms\042:"
    .byte 0
j_markdown:
    .ascii "\042,\042markdown\042:\042"
    .byte 0
j_width:
    .ascii "\042,\042width\042:"
    .byte 0
j_height:
    .ascii ",\042height\042:"
    .byte 0
j_png_b64:
    .ascii ",\042png_base64\042:\042"
    .byte 0
j_a11y:
    .ascii "\042,\042a11y\042:\042"
    .byte 0
j_refs:
    .ascii "\042,\042refs\042:"
    .byte 0
j_select:
    .ascii "\042,\042select\042:\042"
    .byte 0
j_main_only:
    .ascii "\042,\042main_only\042:"
    .byte 0
j_text:
    .ascii ",\042text\042:\042"
    .byte 0
j_q_timing:
    .ascii "\042,\042timing_ms\042:"
    .byte 0
j_true:
    .ascii "true"
    .byte 0
j_false:
    .ascii "false"
    .byte 0
j_close_brace:
    .byte 0x7d, 0
s_crlf2_nul:
    .byte 13, 10, 13, 10, 0

.section .text, "ax", %progbits
.balign 16

.global serve_run_loop

// ============================================================================
// 1. Socket, Buffer & JSON Helpers
// ============================================================================

// srv_send_all(edi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
srv_send_all:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov w19, w0
    mov x21, x1
    mov x22, x2
srv_send_all.lp:
    cbz x22, srv_send_all.ok
    mov w0, w19
    mov x1, x21
    mov x2, x22
    mov w3, #16384    // mov ecx, MSG_NOSIGNAL
    mov w4, #0
    mov w5, #0
    call sys_sendto
    cmn x8, #4
    b.eq srv_send_all.lp
    cmn x8, #11
    b.eq srv_send_all.lp
    cmp x8, #0
    b.le srv_send_all.err
    add x21, x21, x8
    sub x22, x22, x8
    b srv_send_all.lp
srv_send_all.ok:
    mov w8, #0
    b srv_send_all.ret
srv_send_all.err:
    mov x8, #-1
srv_send_all.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// srv_buf_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax = new_pos
srv_buf_append:
    cmp x1, x2
    b.hs srv_buf_append.done
    mov x8, x2
    sub x8, x8, x1
    cmp x4, x8
    b.ls srv_buf_append.cp
    mov x4, x8
srv_buf_append.cp:
    cbz x4, srv_buf_append.done
    stp x4, x1, [x28, #-16]!
    sub x28, x28, #8
    add x0, x0, x1
    mov x1, x3
    mov x2, x4
    call mem_copy
    add x28, x28, #8
    ldp x4, x1, [x28], #16
    add x8, x1, x4
    return
srv_buf_append.done:
    mov x8, x1
    return

// srv_buf_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax = new_pos
srv_buf_cstr:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    sub x28, x28, #8
    mov x0, x3
    call str_len
    add x28, x28, #8
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    mov x4, x8
    b srv_buf_append

// srv_buf_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
srv_buf_u64:
    stp x1, x0, [x28, #-16]!
    str x2, [x28, #-8]!
    sub x28, x28, #40    // [0..31]=dec_buf + align
    mov x0, x3
    mov x1, x28
    call u64_to_dec
    mov x4, x8
    mov x3, x28
    ldr x2, [x28, #40]
    ldr x1, [x28, #48]
    ldr x0, [x28, #56]
    call srv_buf_append
    add x28, x28, #40
    add x28, x28, #24    // discard saved rdx, rsi, rdi
    return

// srv_json_escape(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=slen) -> rax = new_pos
srv_json_escape:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x8, x1    // pos
    mov w5, #0    // i = 0
    adrp x21, srv_hex_lc
    add x21, x21, :lo12:srv_hex_lc
srv_json_escape.lp:
    cmp x5, x4
    b.hs srv_json_escape.done
    ldrb w9, [x3, x5]
    and w14, w9, #0xff
    cmp w14, #34
    b.eq srv_json_escape.esc_ch
    and w14, w9, #0xff
    cmp w14, #92
    b.eq srv_json_escape.esc_ch
    and w14, w9, #0xff
    cmp w14, #10
    b.eq srv_json_escape.esc_n
    and w14, w9, #0xff
    cmp w14, #13
    b.eq srv_json_escape.esc_r
    and w14, w9, #0xff
    cmp w14, #9
    b.eq srv_json_escape.esc_t
    and w14, w9, #0xff
    cmp w14, #32
    b.lo srv_json_escape.esc_u
    add x10, x8, #1
    cmp x10, x2
    b.hs srv_json_escape.done
    strb w9, [x0, x8]
    add x8, x8, #1
    b srv_json_escape.next
srv_json_escape.esc_ch:
    bfi x22, x9, #0, #8
    b srv_json_escape.emit_2
srv_json_escape.esc_n:
    mov w14, #110
    bfi x22, x14, #0, #8
    b srv_json_escape.emit_2
srv_json_escape.esc_r:
    mov w14, #114
    bfi x22, x14, #0, #8
    b srv_json_escape.emit_2
srv_json_escape.esc_t:
    mov w14, #116
    bfi x22, x14, #0, #8
srv_json_escape.emit_2:
    add x10, x8, #2
    cmp x10, x2
    b.hs srv_json_escape.done
    mov w14, #92
    strb w14, [x0, x8]
    add x16, x0, x8
    strb w22, [x16, #1]
    add x8, x8, #2
    b srv_json_escape.next
srv_json_escape.esc_u:
    add x10, x8, #6
    cmp x10, x2
    b.hs srv_json_escape.done
    movz w14, #0x755c
    movk w14, #0x3030, lsl #16
    str w14, [x0, x8]
    mov w19, w9
    lsr w19, w19, #4
    ldrb w14, [x21, x19]
    bfi x19, x14, #0, #8
    add x16, x0, x8
    strb w19, [x16, #4]
    and w9, w9, #0xf
    ldrb w14, [x21, x9]
    bfi x19, x14, #0, #8
    add x16, x0, x8
    strb w19, [x16, #5]
    add x8, x8, #6
srv_json_escape.next:
    add x5, x5, #1
    b srv_json_escape.lp
srv_json_escape.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// srv_find_key(rdi=json, rsi=jlen, rdx=key, ecx=klen) -> rax = offset of value start, or -1
// Properly skips string values and finds top-level or nested "key": <val>
srv_find_key:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov w4, #0    // i = 0
srv_find_key.scan:
    cmp x4, x1
    b.hs srv_find_key.not_found
    ldrb w14, [x0, x4]
    cmp w14, #34
    b.ne srv_find_key.inc_scan
// String starts at r8 + 1
    add x5, x4, #1
    mov x9, x5
srv_find_key.str_end:
    cmp x9, x1
    b.hs srv_find_key.not_found
    ldrb w8, [x0, x9]
    and w14, w8, #0xff
    cmp w14, #92
    b.eq srv_find_key.esc_skip
    and w14, w8, #0xff
    cmp w14, #34
    b.eq srv_find_key.got_str
    add x9, x9, #1
    b srv_find_key.str_end
srv_find_key.esc_skip:
    add x9, x9, #2
    b srv_find_key.str_end
srv_find_key.got_str:
// Key candidate is [r9 .. r10), next pos after '"' is r10 + 1
    mov x10, x9
    sub x10, x10, x5    // cand_len
    add x4, x9, #1
// Skip whitespace after closing '"'
srv_find_key.ws1:
    cmp x4, x1
    b.hs srv_find_key.not_found
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq srv_find_key.ws1_n
    and w14, w8, #0xff
    cmp w14, #9
    b.eq srv_find_key.ws1_n
    and w14, w8, #0xff
    cmp w14, #10
    b.eq srv_find_key.ws1_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq srv_find_key.ws1_n
    b srv_find_key.chk_colon
srv_find_key.ws1_n:
    add x4, x4, #1
    b srv_find_key.ws1
srv_find_key.chk_colon:
    ldrb w14, [x0, x4]
    cmp w14, #58
    b.ne srv_find_key.scan    // this string was a value, not a key!
// It IS a key! Compare length & bytes
    mov w8, w3
    cmp x10, x8
    b.ne srv_find_key.inc_scan
    add x22, x0, x5
    mov w21, #0
srv_find_key.k_cmp:
    cmp w21, w3
    b.hs srv_find_key.k_matched
    ldrb w14, [x22, x21]
    bfi x19, x14, #0, #8
    and w14, w19, #0xff
    ldrb w15, [x2, x21]
    cmp w14, w15
    b.ne srv_find_key.inc_scan
    add w21, w21, #1
    b srv_find_key.k_cmp
srv_find_key.k_matched:
    add x4, x4, #1    // skip ':'
srv_find_key.ws2:
    cmp x4, x1
    b.hs srv_find_key.not_found
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq srv_find_key.ws2_n
    and w14, w8, #0xff
    cmp w14, #9
    b.eq srv_find_key.ws2_n
    and w14, w8, #0xff
    cmp w14, #10
    b.eq srv_find_key.ws2_n
    and w14, w8, #0xff
    cmp w14, #13
    b.eq srv_find_key.ws2_n
    mov x8, x4
    b srv_find_key.ret
srv_find_key.ws2_n:
    add x4, x4, #1
    b srv_find_key.ws2
srv_find_key.inc_scan:
    add x4, x4, #1
    b srv_find_key.scan
srv_find_key.not_found:
    mov x8, #-1
srv_find_key.ret:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// srv_parse_string(rdi=src, rsi=slen, rdx=dst, ecx=dcap) -> rax = decoded_len or -1
// Decodes JSON string literal starting at '"' into dst (NUL-terminated).
srv_parse_string:
    cbz x1, srv_parse_string.err
    ldrb w14, [x0]
    cmp w14, #34
    b.ne srv_parse_string.err
    cbz w3, srv_parse_string.err
    sub w3, w3, #1    // reserve NUL
    mov w4, #1    // src pos (after opening '"')
    mov w5, #0    // dst pos
srv_parse_string.lp:
    cmp x4, x1
    b.hs srv_parse_string.err
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq srv_parse_string.done
    and w14, w8, #0xff
    cmp w14, #92
    b.ne srv_parse_string.emit
    add x4, x4, #1
    cmp x4, x1
    b.hs srv_parse_string.err
    ldrb w8, [x0, x4]
    and w14, w8, #0xff
    cmp w14, #110
    b.eq srv_parse_string.c_n
    and w14, w8, #0xff
    cmp w14, #114
    b.eq srv_parse_string.c_r
    and w14, w8, #0xff
    cmp w14, #116
    b.eq srv_parse_string.c_t
    and w14, w8, #0xff
    cmp w14, #117
    b.eq srv_parse_string.c_u
    b srv_parse_string.emit
srv_parse_string.c_n:
    mov w8, #10
    b srv_parse_string.emit
srv_parse_string.c_r:
    mov w8, #13
    b srv_parse_string.emit
srv_parse_string.c_t:
    mov w8, #9
    b srv_parse_string.emit
srv_parse_string.c_u:
// Parse 4 hex digits \uXXXX -> low byte if < 128, else '?'
    add x9, x4, #4
    cmp x9, x1
    b.hs srv_parse_string.err
    mov w8, #0
    mov w10, #4
srv_parse_string.uh_lp:
    add x4, x4, #1
    ldrb w9, [x0, x4]
    lsl w8, w8, #4
    and w14, w9, #0xff
    cmp w14, #48
    b.lo srv_parse_string.uh_n
    and w14, w9, #0xff
    cmp w14, #57
    b.ls srv_parse_string.uh_d
    orr w14, w9, #0x20
    bfi x9, x14, #0, #8
    and w14, w9, #0xff
    cmp w14, #97
    b.lo srv_parse_string.uh_n
    and w14, w9, #0xff
    cmp w14, #102
    b.hi srv_parse_string.uh_n
    sub w9, w9, #87
    orr w8, w8, w9
    b srv_parse_string.uh_n
srv_parse_string.uh_d:
    sub w9, w9, #48
    orr w8, w8, w9
srv_parse_string.uh_n:
    subs w10, w10, #1
    b.ne srv_parse_string.uh_lp
    cmp w8, #128
    b.lo srv_parse_string.emit
    mov w8, #63
srv_parse_string.emit:
    cmp w5, w3
    b.hs srv_parse_string.skip_st
    strb w8, [x2, x5]
    add w5, w5, #1
srv_parse_string.skip_st:
    add x4, x4, #1
    b srv_parse_string.lp
srv_parse_string.done:
    strb wzr, [x2, x5]
    mov w8, w5
    return
srv_parse_string.err:
    mov x8, #-1
    return

// srv_parse_bool(rdi=src, rsi=slen) -> eax = 1 if "true", 0 otherwise
srv_parse_bool:
    mov w8, #0
    cmp x1, #4
    b.lo srv_parse_bool.ret
    ldr w14, [x0]
    movz w13, #0x7274
    movk w13, #0x6575, lsl #16
    cmp w14, w13
    b.ne srv_parse_bool.ret
    mov w8, #1
srv_parse_bool.ret:
    return

// srv_apply_headers_array(rdi=src, rsi=slen, rdx=tmp_buf) -> eax = count added
// Parses JSON string array ["H1: V1", ...] and calls http_add_header for each.
srv_apply_headers_array:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x21, x0
    mov x22, x1
    mov x23, x2    // tmp_buf (4 KB)
    mov w24, #0    // added count

    cbz x22, srv_apply_headers_array.done
    ldrb w14, [x21]
    cmp w14, #91
    b.ne srv_apply_headers_array.done
    mov w19, #1    // pos after '['
srv_apply_headers_array.lp:
    cmp x19, x22
    b.hs srv_apply_headers_array.done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #93
    b.eq srv_apply_headers_array.done
    and w14, w8, #0xff
    cmp w14, #34
    b.eq srv_apply_headers_array.parse_item
    add x19, x19, #1
    b srv_apply_headers_array.lp
srv_apply_headers_array.parse_item:
    add x0, x21, x19
    mov x1, x22
    sub x1, x1, x19
    mov x2, x23
    mov w3, #255
    call srv_parse_string
    cmp x8, #0
    b.mi srv_apply_headers_array.done
    cbz x8, srv_apply_headers_array.skip_str
    mov x0, x23
    call http_add_header
    cbnz w8, srv_apply_headers_array.skip_str
    add w24, w24, #1
srv_apply_headers_array.skip_str:
// Advance rbx past closing '"' of string
    add x19, x19, #1
srv_apply_headers_array.adv:
    cmp x19, x22
    b.hs srv_apply_headers_array.done
    ldrb w8, [x21, x19]
    and w14, w8, #0xff
    cmp w14, #92
    b.eq srv_apply_headers_array.adv_esc
    and w14, w8, #0xff
    cmp w14, #34
    b.eq srv_apply_headers_array.adv_end
    add x19, x19, #1
    b srv_apply_headers_array.adv
srv_apply_headers_array.adv_esc:
    add x19, x19, #2
    b srv_apply_headers_array.adv
srv_apply_headers_array.adv_end:
    add x19, x19, #1
    b srv_apply_headers_array.lp
srv_apply_headers_array.done:
    mov w8, w24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// srv_send_json_200(edi=client_fd, rsi=work_ptr, rdx=json_ptr, rcx=json_len)
// Wraps json_ptr[0..json_len) with HTTP/1.1 200 OK headers and sends to client_fd.
srv_send_json_200:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #152    // [0..127]=hdr_buf + align
    mov w19, w0    // fd
    mov x21, x2    // json_ptr
    mov x22, x3    // json_len

    mov x0, x28
    mov w1, #0
    mov w2, #128
    adrp x3, http_200_hdr
    add x3, x3, :lo12:http_200_hdr
    call srv_buf_cstr
    mov x0, x28
    mov x1, x8
    mov w2, #128
    mov x3, x22
    call srv_buf_u64
    mov x0, x28
    mov x1, x8
    mov w2, #128
    adrp x3, s_crlf2_nul
    add x3, x3, :lo12:s_crlf2_nul
    call srv_buf_cstr
    mov x23, x8    // hdr_len

    mov w0, w19
    mov x1, x28
    mov x2, x23
    call srv_send_all
    cmp x8, #0
    b.mi srv_send_json_200.done
    mov w0, w19
    mov x1, x21
    mov x2, x22
    call srv_send_all
srv_send_json_200.done:
    add x28, x28, #152
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// 2. Shared Request Preparation & Navigation Helper
// ============================================================================
// srv_prep_and_navigate(rdi=bs_ptr, rsi=work_ptr, rdx=body_ptr, rcx=body_len,
//                       r8=out_url_len_ptr, r9=out_timing_ms_ptr) -> rax:
//   0  = navigated ok (url in work+SRV_URL_OFF, *out_url_len_ptr set, *out_timing_ms_ptr set)
//   -1 = missing/invalid url (caller should return 400)
//   -2 = browser_navigate failed (caller should return 502)

srv_prep_and_navigate:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #96

    str x0, [x28]    // mov [rsp + PN_BS], rdi
    str x1, [x28, #8]    // mov [rsp + PN_WORK], rsi
    str x2, [x28, #16]    // mov [rsp + PN_BODY], rdx
    str x3, [x28, #24]    // mov [rsp + PN_BLEN], rcx
    str x4, [x28, #32]    // mov [rsp + PN_ULEN_PTR], r8
    str x5, [x28, #40]    // mov [rsp + PN_TMS_PTR], r9
    str wzr, [x28, #72]    // mov dword [rsp + PN_DID_PROXY], 0
    str wzr, [x28, #76]    // mov dword [rsp + PN_DID_HDRS], 0

// Save BS_BLOCK_FLAGS and BS_WAIT_SEL_PTR
    ldr w8, [x0, #4392]    // mov eax, [rdi + BS_BLOCK_FLAGS]
    str w8, [x28, #56]    // mov [rsp + PN_SAVED_BLK], eax
    ldr x8, [x0, #4424]    // mov rax, [rdi + BS_WAIT_SEL_PTR]
    str x8, [x28, #64]    // mov [rsp + PN_SAVED_WAIT], rax

// 1. Required "url"
    mov x0, x2
    mov x1, x3
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call srv_find_key
    cmp x8, #0
    b.mi srv_prep_and_navigate.err_400
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    sub x1, x1, x8
    ldr x2, [x28, #8]    // mov rdx, [rsp + PN_WORK]
    add x2, x2, #131072    // add rdx, SRV_URL_OFF
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call srv_parse_string
    cmp x8, #0
    b.le srv_prep_and_navigate.err_400
    str x8, [x28, #80]    // mov [rsp + PN_URL_LEN], rax
    ldr x3, [x28, #32]    // mov rcx, [rsp + PN_ULEN_PTR]
    str x8, [x3]

// 2. Optional "proxy"
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    adrp x2, k_proxy
    add x2, x2, :lo12:k_proxy
    mov w3, #5
    call srv_find_key
    cmp x8, #0
    b.mi srv_prep_and_navigate.chk_headers
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    sub x1, x1, x8
    ldr x2, [x28, #8]    // mov rdx, [rsp + PN_WORK]
    add x2, x2, #135168    // add rdx, SRV_PRX_OFF
    mov w3, #1024
    call srv_parse_string
    cmp x8, #0
    b.le srv_prep_and_navigate.chk_headers
    ldr x0, [x28, #8]    // mov rdi, [rsp + PN_WORK]
    add x0, x0, #135168    // add rdi, SRV_PRX_OFF
    call http_set_proxy
    cbnz w8, srv_prep_and_navigate.chk_headers
    mov w14, #1    // mov dword [rsp + PN_DID_PROXY], 1
    str w14, [x28, #72]

srv_prep_and_navigate.chk_headers:
// 3. Optional "headers": ["Name: Value", ...]
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    adrp x2, k_headers
    add x2, x2, :lo12:k_headers
    mov w3, #7
    call srv_find_key
    cmp x8, #0
    b.mi srv_prep_and_navigate.chk_block
    sub x28, x28, #8
    str x8, [x28, #-8]!
    call http_clear_custom_headers
    ldr x8, [x28], #8
    add x28, x28, #8
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    sub x1, x1, x8
    ldr x2, [x28, #8]    // mov rdx, [rsp + PN_WORK]
    add x2, x2, #143360    // add rdx, SRV_HDR_OFF
    call srv_apply_headers_array
    mov w14, #1    // mov dword [rsp + PN_DID_HDRS], 1
    str w14, [x28, #76]

srv_prep_and_navigate.chk_block:
// 4. Optional "block_assets": bool
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    adrp x2, k_block_assets
    add x2, x2, :lo12:k_block_assets
    mov w3, #12
    call srv_find_key
    cmp x8, #0
    b.mi srv_prep_and_navigate.chk_wait_for
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    sub x1, x1, x8
    call srv_parse_bool
    ldr x3, [x28]    // mov rcx, [rsp + PN_BS]
    str wzr, [x3, #4392]    // mov dword [rcx + BS_BLOCK_FLAGS], 0
    cbz w8, srv_prep_and_navigate.chk_wait_for
    mov w14, #15    // mov dword [rcx + BS_BLOCK_FLAGS], BS_BLOCK_ALL
    str w14, [x3, #4392]

srv_prep_and_navigate.chk_wait_for:
// 5. Optional "wait_for": "<css>"
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    adrp x2, k_wait_for
    add x2, x2, :lo12:k_wait_for
    mov w3, #8
    call srv_find_key
    cmp x8, #0
    b.mi srv_prep_and_navigate.do_nav
    ldr x0, [x28, #16]    // mov rdi, [rsp + PN_BODY]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + PN_BLEN]
    sub x1, x1, x8
    ldr x2, [x28, #8]    // mov rdx, [rsp + PN_WORK]
    add x2, x2, #139264    // add rdx, SRV_SEL_OFF
    mov w3, #1024
    call srv_parse_string
    cmp x8, #0
    b.le srv_prep_and_navigate.do_nav
    ldr x3, [x28]    // mov rcx, [rsp + PN_BS]
    ldr x2, [x28, #8]    // mov rdx, [rsp + PN_WORK]
    add x2, x2, #139264    // add rdx, SRV_SEL_OFF
    str x2, [x3, #4424]    // mov [rcx + BS_WAIT_SEL_PTR], rdx

srv_prep_and_navigate.do_nav:
    call sys_now_us
    str x8, [x28, #48]    // mov [rsp + PN_T0], rax

    ldr x0, [x28]    // mov rdi, [rsp + PN_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + PN_WORK]
    add x1, x1, #131072    // add rsi, SRV_URL_OFF
    ldr x2, [x28, #80]    // mov rdx, [rsp + PN_URL_LEN]
    call browser_navigate
    mov x21, x8    // nav_rc

    call sys_now_us
    ldr x15, [x28, #48]    // sub rax, [rsp + PN_T0]
    sub x8, x8, x15
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    ldr x3, [x28, #40]    // mov rcx, [rsp + PN_TMS_PTR]
    str x8, [x3]

// Restore per-request overrides cleanly
    ldr x3, [x28]    // mov rcx, [rsp + PN_BS]
    ldr w8, [x28, #56]    // mov eax, [rsp + PN_SAVED_BLK]
    str w8, [x3, #4392]    // mov [rcx + BS_BLOCK_FLAGS], eax
    ldr x8, [x28, #64]    // mov rax, [rsp + PN_SAVED_WAIT]
    str x8, [x3, #4424]    // mov [rcx + BS_WAIT_SEL_PTR], rax

    // cmp dword [rsp + PN_DID_PROXY], 0
    ldr w14, [x28, #72]
    cbz w14, srv_prep_and_navigate.rst_hdrs
    mov w0, #0
    call http_set_proxy
srv_prep_and_navigate.rst_hdrs:
    // cmp dword [rsp + PN_DID_HDRS], 0
    ldr w14, [x28, #76]
    cbz w14, srv_prep_and_navigate.chk_rc
    call http_clear_custom_headers

srv_prep_and_navigate.chk_rc:
    cmp x21, #0
    b.mi srv_prep_and_navigate.err_502
    mov w8, #0
    b srv_prep_and_navigate.ret
srv_prep_and_navigate.err_400:
    mov x8, #-1
    b srv_prep_and_navigate.ret
srv_prep_and_navigate.err_502:
    mov x8, #-2
srv_prep_and_navigate.ret:
    add x28, x28, #96
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 3. HTTP Request Handler
// ============================================================================
// srv_handle_client(rdi=bs_ptr, rsi=work_ptr, edx=client_fd)

srv_handle_client:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #144

    str x0, [x28]    // mov [rsp + HC_BS], rdi
    str x1, [x28, #8]    // mov [rsp + HC_WORK], rsi
    str w2, [x28, #16]    // mov [rsp + HC_FD], edx
    str xzr, [x28, #24]    // mov qword [rsp + HC_RX_LEN], 0

    mov x21, x1    // rx_buf = work + 0
    mov w22, #0    // rx_len = 0
    mov x23, #-1    // body_off (-1 until headers parsed)
    mov w24, #0    // expected content_length

srv_handle_client.rx_loop:
// Poll up to 5000 ms for client data
    ldr w8, [x28, #16]    // mov eax, [rsp + HC_FD]
    str w8, [x28, #120]    // mov [rsp + HC_POLLFD], eax
    mov w14, #1    // mov word [rsp + HC_POLLFD + 4], POLLIN
    strh w14, [x28, #124]
    strh wzr, [x28, #126]    // mov word [rsp + HC_POLLFD + 6], 0
    add x0, x28, #120    // lea rdi, [rsp + HC_POLLFD]
    mov w1, #1
    mov w2, #5000
    call sys_poll
    cmn x8, #4
    b.eq srv_handle_client.rx_loop
    cmp x8, #0
    b.le srv_handle_client.done

    mov w2, #0x1ffff    // mov edx, SRV_RX_CAP - 1
    subs x2, x2, x22
    b.le srv_handle_client.rx_ready
    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    add x1, x21, x22
    call sys_read
    cmn x8, #4
    b.eq srv_handle_client.rx_loop
    cmp x8, #0
    b.le srv_handle_client.rx_ready
    add x22, x22, x8
    strb wzr, [x21, x22]

    cmp x23, #0
    b.ge srv_handle_client.chk_clen_done

// Search for "\r\n\r\n"
    mov x0, x21
    mov x1, x22
    adrp x2, srv_crlf2
    add x2, x2, :lo12:srv_crlf2
    mov w3, #4
    call str_find_substr
    cmp x8, #0
    b.mi srv_handle_client.rx_loop
    add x23, x8, #4    // body_off

// Parse Content-Length if present in headers [0..rax)
    mov x0, x21
    mov x1, x8
    adrp x2, srv_hdr_clen
    add x2, x2, :lo12:srv_hdr_clen
    mov w3, #15
    call str_find_substr_ci
    cmp x8, #0
    b.mi srv_handle_client.rx_ready    // no Content-Length -> done reading!
    add x0, x21, x8
    add x0, x0, #15
    mov x1, x23
    sub x1, x1, x8
    sub x1, x1, #15
srv_handle_client.cl_ws:
    cbz x1, srv_handle_client.rx_ready
    ldrb w14, [x0]
    cmp w14, #32
    b.eq srv_handle_client.cl_wsi
    ldrb w14, [x0]
    cmp w14, #9
    b.eq srv_handle_client.cl_wsi
    b srv_handle_client.cl_num
srv_handle_client.cl_wsi:
    add x0, x0, #1
    sub x1, x1, #1
    b srv_handle_client.cl_ws
srv_handle_client.cl_num:
    add x2, x28, #80    // lea rdx, [rsp + HC_TMP0]
    call dec_to_i64
    cbz x8, srv_handle_client.rx_ready
    ldr x24, [x28, #80]    // mov r15, [rsp + HC_TMP0]
    cmp x24, #0
    b.mi srv_handle_client.rx_ready

srv_handle_client.chk_clen_done:
    add x8, x23, x24
    cmp x22, x8
    b.lo srv_handle_client.rx_loop

srv_handle_client.rx_ready:
    cbz x22, srv_handle_client.done
    cmp x23, #0
    b.lt srv_handle_client.done
    str x22, [x28, #24]    // mov [rsp + HC_RX_LEN], r13
    add x8, x21, x23
    str x8, [x28, #32]    // mov [rsp + HC_BODY_PTR], rax
    mov x8, x22
    sub x8, x8, x23
    str x8, [x28, #40]    // mov [rsp + HC_BODY_LEN], rax

// Route dispatch by request-line prefix
// 1. GET /health
    cmp x22, #11
    b.lo srv_handle_client.send_404
    mov x0, x21
    adrp x1, rt_get_health
    add x1, x1, :lo12:rt_get_health
    mov w2, #11
    call str_casecmp
    cbnz x8, srv_handle_client.chk_fetch
    ldrb w14, [x21, #11]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #32
    b.eq srv_handle_client.ep_health
    and w14, w8, #0xff
    cmp w14, #63
    b.eq srv_handle_client.ep_health

srv_handle_client.chk_fetch:
// 2. POST /v1/fetch
    cmp x22, #14
    b.lo srv_handle_client.chk_md
    mov x0, x21
    adrp x1, rt_post_fetch
    add x1, x1, :lo12:rt_post_fetch
    mov w2, #14
    call str_casecmp
    cbnz x8, srv_handle_client.chk_md
    ldrb w14, [x21, #14]
    cmp w14, #32
    b.eq srv_handle_client.ep_fetch

srv_handle_client.chk_md:
// 3. POST /v1/markdown
    cmp x22, #17
    b.lo srv_handle_client.chk_shot
    mov x0, x21
    adrp x1, rt_post_md
    add x1, x1, :lo12:rt_post_md
    mov w2, #17
    call str_casecmp
    cbnz x8, srv_handle_client.chk_shot
    ldrb w14, [x21, #17]
    cmp w14, #32
    b.eq srv_handle_client.ep_markdown

srv_handle_client.chk_shot:
// 4. POST /v1/screenshot
    cmp x22, #19
    b.lo srv_handle_client.chk_a11y
    mov x0, x21
    adrp x1, rt_post_shot
    add x1, x1, :lo12:rt_post_shot
    mov w2, #19
    call str_casecmp
    cbnz x8, srv_handle_client.chk_a11y
    ldrb w14, [x21, #19]
    cmp w14, #32
    b.eq srv_handle_client.ep_screenshot

srv_handle_client.chk_a11y:
// 5. POST /v1/a11y
    cmp x22, #13
    b.lo srv_handle_client.chk_extract
    mov x0, x21
    adrp x1, rt_post_a11y
    add x1, x1, :lo12:rt_post_a11y
    mov w2, #13
    call str_casecmp
    cbnz x8, srv_handle_client.chk_extract
    ldrb w14, [x21, #13]
    cmp w14, #32
    b.eq srv_handle_client.ep_a11y

srv_handle_client.chk_extract:
// 6. POST /v1/extract
    cmp x22, #16
    b.lo srv_handle_client.send_404
    mov x0, x21
    adrp x1, rt_post_extract
    add x1, x1, :lo12:rt_post_extract
    mov w2, #16
    call str_casecmp
    cbnz x8, srv_handle_client.send_404
    ldrb w14, [x21, #16]
    cmp w14, #32
    b.eq srv_handle_client.ep_extract

srv_handle_client.send_404:
    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    adrp x1, http_404_resp
    add x1, x1, :lo12:http_404_resp
    mov w2, #118
    call srv_send_all
    b srv_handle_client.done

srv_handle_client.send_400:
    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    adrp x1, http_400_resp
    add x1, x1, :lo12:http_400_resp
    mov w2, #126
    call srv_send_all
    b srv_handle_client.done

srv_handle_client.send_502:
    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    adrp x1, http_502_resp
    add x1, x1, :lo12:http_502_resp
    mov w2, #128
    call srv_send_all
    b srv_handle_client.done

// ----------------------------------------------------------------------------
// GET /health
// ----------------------------------------------------------------------------
srv_handle_client.ep_health:
    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    adrp x1, http_health_resp
    add x1, x1, :lo12:http_health_resp
    mov w2, #146
    call srv_send_all
    b srv_handle_client.done

// ----------------------------------------------------------------------------
// POST /v1/fetch
// ----------------------------------------------------------------------------
srv_handle_client.ep_fetch:
    ldr x0, [x28]    // mov rdi, [rsp + HC_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    ldr x2, [x28, #32]    // mov rdx, [rsp + HC_BODY_PTR]
    ldr x3, [x28, #40]    // mov rcx, [rsp + HC_BODY_LEN]
    add x4, x28, #48    // lea r8, [rsp + HC_URL_LEN]
    add x5, x28, #56    // lea r9, [rsp + HC_TIMING_MS]
    call srv_prep_and_navigate
    cmn x8, #1
    b.eq srv_handle_client.send_400
    cmn x8, #2
    b.eq srv_handle_client.send_502

    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    ldr x21, [x28, #8]    // mov r12, [rsp + HC_WORK]
    add x21, x21, #671744    // add r12, SRV_TX_OFF
    movz w23, #0x8000    // mov r14d, SRV_TX_CAP
    movk w23, #0x15, lsl #16

// {"url":"...","final_url":"...","status":N,"title":"...","html_len":N,"timing_ms":N}
    mov x0, x21
    mov w1, #0
    mov x2, x23
    adrp x3, j_url_open
    add x3, x3, :lo12:j_url_open
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #131072    // add rcx, SRV_URL_OFF
    ldr x4, [x28, #48]    // mov r8, [rsp + HC_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_final_url
    add x3, x3, :lo12:j_final_url
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    add x3, x19, #1672    // lea rcx, [rbx + BS_URL_BUF]
    ldr w4, [x19, #1596]    // mov r8d, [rbx + BS_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_status
    add x3, x3, :lo12:j_status
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr w3, [x19, #1612]    // mov ecx, [rbx + BS_HTTP_STATUS]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_title_after_num
    add x3, x3, :lo12:j_title_after_num
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x19, #64]    // mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    cbnz x3, srv_handle_client.f_t_esc
    mov w4, #0
srv_handle_client.f_t_esc:
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_html_len
    add x3, x3, :lo12:j_html_len
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr w3, [x19, #128]    // mov ecx, [rbx + BS_DOC + DOC_RAW_HTML_LEN]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_timing_ms
    add x3, x3, :lo12:j_timing_ms
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #56]    // mov rcx, [rsp + HC_TIMING_MS]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_close_brace
    add x3, x3, :lo12:j_close_brace
    call srv_buf_cstr
    mov x3, x8

    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    mov x2, x21
    call srv_send_json_200
    b srv_handle_client.done

// ----------------------------------------------------------------------------
// POST /v1/markdown (supports "main_only": true/false)
// ----------------------------------------------------------------------------
srv_handle_client.ep_markdown:
    str xzr, [x28, #64]    // mov qword [rsp + HC_FLAG0], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_main_only
    add x2, x2, :lo12:k_main_only
    mov w3, #9
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.md_nav
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    call srv_parse_bool
    str x8, [x28, #64]    // mov [rsp + HC_FLAG0], rax

srv_handle_client.md_nav:
    ldr x0, [x28]    // mov rdi, [rsp + HC_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    ldr x2, [x28, #32]    // mov rdx, [rsp + HC_BODY_PTR]
    ldr x3, [x28, #40]    // mov rcx, [rsp + HC_BODY_LEN]
    add x4, x28, #48    // lea r8, [rsp + HC_URL_LEN]
    add x5, x28, #56    // lea r9, [rsp + HC_TIMING_MS]
    call srv_prep_and_navigate
    cmn x8, #1
    b.eq srv_handle_client.send_400
    cmn x8, #2
    b.eq srv_handle_client.send_502

    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    ldr x22, [x28, #8]    // mov r13, [rsp + HC_WORK]
    add x22, x22, #147456    // add r13, SRV_CAP_OFF
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x22
    mov w2, #0x80000    // mov edx, SRV_CAP_CAP
    ldr w3, [x28, #64]    // mov ecx, [rsp + HC_FLAG0]
    call cli_render_markdown_ex
    mov x24, x8    // md_len

    ldr x21, [x28, #8]    // mov r12, [rsp + HC_WORK]
    add x21, x21, #671744    // add r12, SRV_TX_OFF
    movz w23, #0x8000    // mov r14d, SRV_TX_CAP
    movk w23, #0x15, lsl #16

// {"url":"...","title":"...","markdown":"...","timing_ms":N}
    mov x0, x21
    mov w1, #0
    mov x2, x23
    adrp x3, j_url_open
    add x3, x3, :lo12:j_url_open
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #131072    // add rcx, SRV_URL_OFF
    ldr x4, [x28, #48]    // mov r8, [rsp + HC_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_title_after_str
    add x3, x3, :lo12:j_title_after_str
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x19, #64]    // mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    cbnz x3, srv_handle_client.md_t_esc
    mov w4, #0
srv_handle_client.md_t_esc:
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_markdown
    add x3, x3, :lo12:j_markdown
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    mov x3, x22
    mov x4, x24
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_q_timing
    add x3, x3, :lo12:j_q_timing
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #56]    // mov rcx, [rsp + HC_TIMING_MS]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_close_brace
    add x3, x3, :lo12:j_close_brace
    call srv_buf_cstr
    mov x3, x8

    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    mov x2, x21
    call srv_send_json_200
    b srv_handle_client.done

// ----------------------------------------------------------------------------
// POST /v1/screenshot (supports "som": true/false, optional "width"/"height")
// ----------------------------------------------------------------------------
srv_handle_client.ep_screenshot:
    str xzr, [x28, #64]    // mov qword [rsp + HC_FLAG0], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_som
    add x2, x2, :lo12:k_som
    mov w3, #3
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.shot_wh
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    call srv_parse_bool
    str x8, [x28, #64]    // mov [rsp + HC_FLAG0], rax

srv_handle_client.shot_wh:
    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    ldr w8, [x19, #272]    // mov eax, [rbx + BS_FB + FB_WIDTH]
    cbnz w8, srv_handle_client.w_init
    mov w8, #1280    // mov eax, ASSEMBLIUM_DEFAULT_W
srv_handle_client.w_init:
    str x8, [x28, #80]    // mov [rsp + HC_TMP0], rax  ; target w
    ldr w8, [x19, #276]    // mov eax, [rbx + BS_FB + FB_HEIGHT]
    cbnz w8, srv_handle_client.h_init
    mov w8, #800    // mov eax, ASSEMBLIUM_DEFAULT_H
srv_handle_client.h_init:
    str x8, [x28, #88]    // mov [rsp + HC_TMP1], rax  ; target h

    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_width
    add x2, x2, :lo12:k_width
    mov w3, #5
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.shot_chk_h
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + HC_TMP2]
    call dec_to_i64
    cbz x8, srv_handle_client.shot_chk_h
    ldr x8, [x28, #96]    // mov rax, [rsp + HC_TMP2]
    cmp x8, #320
    b.lt srv_handle_client.shot_chk_h
    cmp x8, #2560
    b.gt srv_handle_client.shot_chk_h
    str x8, [x28, #80]    // mov [rsp + HC_TMP0], rax

srv_handle_client.shot_chk_h:
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_height
    add x2, x2, :lo12:k_height
    mov w3, #6
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.shot_resize
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + HC_TMP2]
    call dec_to_i64
    cbz x8, srv_handle_client.shot_resize
    ldr x8, [x28, #96]    // mov rax, [rsp + HC_TMP2]
    cmp x8, #240
    b.lt srv_handle_client.shot_resize
    cmp x8, #1600
    b.gt srv_handle_client.shot_resize
    str x8, [x28, #88]    // mov [rsp + HC_TMP1], rax

srv_handle_client.shot_resize:
    add x0, x19, #256    // lea rdi, [rbx + BS_FB]
    ldr w1, [x28, #80]    // mov esi, [rsp + HC_TMP0]
    ldr w2, [x28, #88]    // mov edx, [rsp + HC_TMP1]
    call fb_resize

    ldr x0, [x28]    // mov rdi, [rsp + HC_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    ldr x2, [x28, #32]    // mov rdx, [rsp + HC_BODY_PTR]
    ldr x3, [x28, #40]    // mov rcx, [rsp + HC_BODY_LEN]
    add x4, x28, #48    // lea r8, [rsp + HC_URL_LEN]
    add x5, x28, #56    // lea r9, [rsp + HC_TIMING_MS]
    call srv_prep_and_navigate
    cmn x8, #1
    b.eq srv_handle_client.send_400
    cmn x8, #2
    b.eq srv_handle_client.send_502

    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    mov x0, x19
    call layout_build
    mov x0, x19
    mov w1, #0    // draw_chrome = 0
    call layout_paint

// Optional Set-of-Mark badges overlay
    // cmp qword [rsp + HC_FLAG0], 0
    ldr x14, [x28, #64]
    cbz x14, srv_handle_client.shot_encode
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x19, #288    // lea rsi, [rbx + BS_LAYOUT]
    call a11y_build
    add x0, x19, #256    // lea rdi, [rbx + BS_FB]
    mov w1, #0    // scroll_y = 0
    call a11y_paint_som

srv_handle_client.shot_encode:
    str xzr, [x28, #80]    // mov qword [rsp + HC_TMP0], 0  ; png_ptr
    str xzr, [x28, #88]    // mov qword [rsp + HC_TMP1], 0  ; png_len
    str xzr, [x28, #96]    // mov qword [rsp + HC_TMP2], 0  ; png_alloc
    ldr x0, [x19, #256]    // mov rdi, [rbx + BS_FB + FB_PIXELS]
    cbz x0, srv_handle_client.send_502
    ldr w1, [x19, #272]    // mov esi, [rbx + BS_FB + FB_WIDTH]
    ldr w2, [x19, #276]    // mov edx, [rbx + BS_FB + FB_HEIGHT]
    ldr w3, [x19, #280]    // mov ecx, [rbx + BS_FB + FB_STRIDE]
    add x4, x28, #80    // lea r8, [rsp + HC_TMP0]
    add x5, x28, #88    // lea r9, [rsp + HC_TMP1]
    add x8, x28, #96    // lea rax, [rsp + HC_TMP2]
    sub x28, x28, #16
    str x8, [x28]
    call png_encode
    add x28, x28, #16
    cbnz x8, srv_handle_client.shot_fail_free
    ldr x22, [x28, #80]    // mov r13, [rsp + HC_TMP0]  ; png_ptr
    ldr x23, [x28, #88]    // mov r14, [rsp + HC_TMP1]  ; png_len
    cbz x22, srv_handle_client.shot_fail_free

// Dynamically allocate JSON+Base64 buffer: ((png_len+2)/3)*4 + 2048
    mov x8, x23
    add x8, x8, #2
    mov w2, #0
    mov w3, #3
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    lsl x8, x8, #2
    add x8, x8, #2048
    str x8, [x28, #112]    // mov [rsp + HC_TMP4], rax  ; b64_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, srv_handle_client.shot_fail_free
    str x8, [x28, #104]    // mov [rsp + HC_TMP3], rax  ; json_buf
    mov x21, x8
    ldr x24, [x28, #112]    // mov r15, [rsp + HC_TMP4]  ; cap

// {"url":"...","width":W,"height":H,"png_base64":"...","timing_ms":N}
    mov x0, x21
    mov w1, #0
    mov x2, x24
    adrp x3, j_url_open
    add x3, x3, :lo12:j_url_open
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x24
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #131072    // add rcx, SRV_URL_OFF
    ldr x4, [x28, #48]    // mov r8, [rsp + HC_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x24
    adrp x3, j_width
    add x3, x3, :lo12:j_width
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x24
    ldr w3, [x19, #272]    // mov ecx, [rbx + BS_FB + FB_WIDTH]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x24
    adrp x3, j_height
    add x3, x3, :lo12:j_height
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x24
    ldr w3, [x19, #276]    // mov ecx, [rbx + BS_FB + FB_HEIGHT]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x24
    adrp x3, j_png_b64
    add x3, x3, :lo12:j_png_b64
    call srv_buf_cstr
    mov x19, x8    // pos

    mov x0, x22    // png_ptr
    mov x1, x23    // png_len
    add x2, x21, x19
    mov x3, x24
    sub x3, x3, x19
    sub x3, x3, #64
    call base64_encode
    add x19, x19, x8

    mov x0, x21
    mov x1, x19
    mov x2, x24
    adrp x3, j_q_timing
    add x3, x3, :lo12:j_q_timing
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x24
    ldr x3, [x28, #56]    // mov rcx, [rsp + HC_TIMING_MS]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x24
    adrp x3, j_close_brace
    add x3, x3, :lo12:j_close_brace
    call srv_buf_cstr
    mov x3, x8

    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    mov x2, x21
    call srv_send_json_200

    ldr x0, [x28, #104]    // mov rdi, [rsp + HC_TMP3]
    ldr x1, [x28, #112]    // mov rsi, [rsp + HC_TMP4]
    call mem_free_pages
    ldr x0, [x28, #80]    // mov rdi, [rsp + HC_TMP0]
    ldr x1, [x28, #96]    // mov rsi, [rsp + HC_TMP2]
    call mem_free_pages
    b srv_handle_client.done

srv_handle_client.shot_fail_free:
    ldr x0, [x28, #80]    // mov rdi, [rsp + HC_TMP0]
    cbz x0, srv_handle_client.send_502
    ldr x1, [x28, #96]    // mov rsi, [rsp + HC_TMP2]
    call mem_free_pages
    b srv_handle_client.send_502

// ----------------------------------------------------------------------------
// POST /v1/a11y
// ----------------------------------------------------------------------------
srv_handle_client.ep_a11y:
    ldr x0, [x28]    // mov rdi, [rsp + HC_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    ldr x2, [x28, #32]    // mov rdx, [rsp + HC_BODY_PTR]
    ldr x3, [x28, #40]    // mov rcx, [rsp + HC_BODY_LEN]
    add x4, x28, #48    // lea r8, [rsp + HC_URL_LEN]
    add x5, x28, #56    // lea r9, [rsp + HC_TIMING_MS]
    call srv_prep_and_navigate
    cmn x8, #1
    b.eq srv_handle_client.send_400
    cmn x8, #2
    b.eq srv_handle_client.send_502

    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    mov x0, x19
    call layout_build
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x19, #288    // lea rsi, [rbx + BS_LAYOUT]
    call a11y_build
    str x8, [x28, #80]    // mov [rsp + HC_TMP0], rax  ; refs count

    ldr x22, [x28, #8]    // mov r13, [rsp + HC_WORK]
    add x22, x22, #147456    // add r13, SRV_CAP_OFF
    mov x0, x22
    mov w1, #0x80000    // mov esi, SRV_CAP_CAP
    call a11y_format_text
    mov w24, w8    // a11y_len

    ldr x21, [x28, #8]    // mov r12, [rsp + HC_WORK]
    add x21, x21, #671744    // add r12, SRV_TX_OFF
    movz w23, #0x8000    // mov r14d, SRV_TX_CAP
    movk w23, #0x15, lsl #16

// {"url":"...","title":"...","a11y":"...","refs":N}
    mov x0, x21
    mov w1, #0
    mov x2, x23
    adrp x3, j_url_open
    add x3, x3, :lo12:j_url_open
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #131072    // add rcx, SRV_URL_OFF
    ldr x4, [x28, #48]    // mov r8, [rsp + HC_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_title_after_str
    add x3, x3, :lo12:j_title_after_str
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x19, #64]    // mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    cbnz x3, srv_handle_client.a11y_t_esc
    mov w4, #0
srv_handle_client.a11y_t_esc:
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_a11y
    add x3, x3, :lo12:j_a11y
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    mov x3, x22
    mov x4, x24
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_refs
    add x3, x3, :lo12:j_refs
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #80]    // mov rcx, [rsp + HC_TMP0]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_close_brace
    add x3, x3, :lo12:j_close_brace
    call srv_buf_cstr
    mov x3, x8

    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    mov x2, x21
    call srv_send_json_200
    b srv_handle_client.done

// ----------------------------------------------------------------------------
// POST /v1/extract (supports "select":"<css>" and "main_only":bool)
// ----------------------------------------------------------------------------
srv_handle_client.ep_extract:
    str xzr, [x28, #64]    // mov qword [rsp + HC_FLAG0], 0
    str xzr, [x28, #72]    // mov qword [rsp + HC_SEL_LEN], 0

    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_main_only
    add x2, x2, :lo12:k_main_only
    mov w3, #9
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.ext_nav
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    call srv_parse_bool
    str x8, [x28, #64]    // mov [rsp + HC_FLAG0], rax

srv_handle_client.ext_nav:
    ldr x0, [x28]    // mov rdi, [rsp + HC_BS]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    ldr x2, [x28, #32]    // mov rdx, [rsp + HC_BODY_PTR]
    ldr x3, [x28, #40]    // mov rcx, [rsp + HC_BODY_LEN]
    add x4, x28, #48    // lea r8, [rsp + HC_URL_LEN]
    add x5, x28, #56    // lea r9, [rsp + HC_TIMING_MS]
    call srv_prep_and_navigate
    cmn x8, #1
    b.eq srv_handle_client.send_400
    cmn x8, #2
    b.eq srv_handle_client.send_502

// Parse "select" AFTER navigate (since srv_prep_and_navigate may use SRV_SEL_OFF for wait_for!)
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    adrp x2, k_select
    add x2, x2, :lo12:k_select
    mov w3, #6
    call srv_find_key
    cmp x8, #0
    b.mi srv_handle_client.ext_run_md
    ldr x0, [x28, #32]    // mov rdi, [rsp + HC_BODY_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + HC_BODY_LEN]
    sub x1, x1, x8
    ldr x2, [x28, #8]    // mov rdx, [rsp + HC_WORK]
    add x2, x2, #139264    // add rdx, SRV_SEL_OFF
    mov w3, #1024
    call srv_parse_string
    cmp x8, #0
    b.le srv_handle_client.ext_run_md
    str x8, [x28, #72]    // mov [rsp + HC_SEL_LEN], rax

    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    ldr x22, [x28, #8]    // mov r13, [rsp + HC_WORK]
    add x22, x22, #147456    // add r13, SRV_CAP_OFF
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    add x1, x1, #139264    // add rsi, SRV_SEL_OFF
    mov x2, x22
    mov w3, #0x80000    // mov ecx, SRV_CAP_CAP
    call cli_render_select
    mov x24, x8
    b srv_handle_client.ext_emit

srv_handle_client.ext_run_md:
    ldr x19, [x28]    // mov rbx, [rsp + HC_BS]
    ldr x22, [x28, #8]    // mov r13, [rsp + HC_WORK]
    add x22, x22, #147456    // add r13, SRV_CAP_OFF
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x22
    mov w2, #0x80000    // mov edx, SRV_CAP_CAP
    ldr w3, [x28, #64]    // mov ecx, [rsp + HC_FLAG0]
    call cli_render_markdown_ex
    mov x24, x8

srv_handle_client.ext_emit:
    ldr x21, [x28, #8]    // mov r12, [rsp + HC_WORK]
    add x21, x21, #671744    // add r12, SRV_TX_OFF
    movz w23, #0x8000    // mov r14d, SRV_TX_CAP
    movk w23, #0x15, lsl #16

// {"url":"...","title":"...","select":"...","main_only":bool,"text":"...","timing_ms":N}
    mov x0, x21
    mov w1, #0
    mov x2, x23
    adrp x3, j_url_open
    add x3, x3, :lo12:j_url_open
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #131072    // add rcx, SRV_URL_OFF
    ldr x4, [x28, #48]    // mov r8, [rsp + HC_URL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_title_after_str
    add x3, x3, :lo12:j_title_after_str
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x19, #64]    // mov r8d, [rbx + BS_DOC + DOC_TITLE_LEN]
    cbnz x3, srv_handle_client.ext_t_esc
    mov w4, #0
srv_handle_client.ext_t_esc:
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_select
    add x3, x3, :lo12:j_select
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #8]    // mov rcx, [rsp + HC_WORK]
    add x3, x3, #139264    // add rcx, SRV_SEL_OFF
    ldr x4, [x28, #72]    // mov r8, [rsp + HC_SEL_LEN]
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_main_only
    add x3, x3, :lo12:j_main_only
    call srv_buf_cstr
    adrp x3, j_false
    add x3, x3, :lo12:j_false
    // cmp qword [rsp + HC_FLAG0], 0
    ldr x14, [x28, #64]
    cbz x14, srv_handle_client.ext_mo_emit
    adrp x3, j_true
    add x3, x3, :lo12:j_true
srv_handle_client.ext_mo_emit:
    mov x0, x21
    mov x1, x8
    mov x2, x23
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_text
    add x3, x3, :lo12:j_text
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    mov x3, x22
    mov x4, x24
    call srv_json_escape
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_q_timing
    add x3, x3, :lo12:j_q_timing
    call srv_buf_cstr
    mov x0, x21
    mov x1, x8
    mov x2, x23
    ldr x3, [x28, #56]    // mov rcx, [rsp + HC_TIMING_MS]
    call srv_buf_u64
    mov x0, x21
    mov x1, x8
    mov x2, x23
    adrp x3, j_close_brace
    add x3, x3, :lo12:j_close_brace
    call srv_buf_cstr
    mov x3, x8

    ldr w0, [x28, #16]    // mov edi, [rsp + HC_FD]
    ldr x1, [x28, #8]    // mov rsi, [rsp + HC_WORK]
    mov x2, x21
    call srv_send_json_200

srv_handle_client.done:
    add x28, x28, #144
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 4. Public Entry Point: serve_run_loop(rdi=bs_ptr, esi=port, edx=workers) -> eax
// ============================================================================
serve_run_loop:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // [0..15]=sockaddr, [16]=optval, [24..87]=banner_buf (64B), [88]=port

    mov x21, x0    // bs_ptr
    cmp w1, #0
    b.gt serve_run_loop.port_ok
    mov w1, #9333    // default port
serve_run_loop.port_ok:
    mov w22, w1    // port

// Allocate 2 MB workspace
    mov w0, #0x200000    // mov edi, SRV_WORK_SIZE
    call mem_alloc_pages
    cbz x8, serve_run_loop.err
    mov x23, x8    // work_ptr

// Create TCP listen socket on 127.0.0.1:<port>
    mov w0, #2    // mov edi, AF_INET
    mov w1, #1    // mov esi, SOCK_STREAM
    mov w2, #0
    call sys_socket
    cmp x8, #0
    b.mi serve_run_loop.err_free
    mov w24, w8    // listen_fd

// SO_REUSEADDR = 1
    mov w14, #1
    str w14, [x28, #16]
    mov w0, w24
    mov w1, #1    // mov esi, SOL_SOCKET
    mov w2, #2    // mov edx, SO_REUSEADDR
    add x3, x28, #16
    mov w4, #4
    call sys_setsockopt

// Bind strictly to 127.0.0.1:<port>
    mov w14, #2    // mov word [rsp + 0], AF_INET
    strh w14, [x28]
    mov w8, w22
    rev16 w14, w8    // htons(port)
    bfi x8, x14, #0, #16
    strh w8, [x28, #2]
    movz w14, #0x7f    // 127.0.0.1
    movk w14, #0x100, lsl #16
    str w14, [x28, #4]
    str xzr, [x28, #8]

    mov w0, w24
    mov x1, x28
    mov w2, #16
    call sys_bind
    cmp x8, #0
    b.mi serve_run_loop.err_close

    mov w0, w24
    mov w1, #32    // backlog = 32
    call sys_listen
    cmp x8, #0
    b.mi serve_run_loop.err_close

// Print clean startup message to STDERR_FD
    add x0, x28, #24
    mov w1, #0
    mov w2, #63
    adrp x3, srv_msg_listen
    add x3, x3, :lo12:srv_msg_listen
    call srv_buf_cstr
    add x0, x28, #24
    mov x1, x8
    mov w2, #63
    mov w3, w22
    call srv_buf_u64
    mov w14, #10
    add x16, x28, x8
    strb w14, [x16, #24]
    add x8, x8, #1
    mov w0, #2    // mov edi, STDERR_FD
    add x1, x28, #24
    mov x2, x8
    call sys_write_all

serve_run_loop.accept_loop:
    mov w0, w24
    mov w1, #0
    mov w2, #0
    call sys_accept
    cmn x8, #4
    b.eq serve_run_loop.accept_loop
    cmp x8, #0
    b.mi serve_run_loop.accept_loop
    mov w19, w8    // client_fd

// Enable TCP_NODELAY on accepted socket
    mov w14, #1
    str w14, [x28, #16]
    mov w0, w19
    mov w1, #6    // mov esi, IPPROTO_TCP
    mov w2, #1    // mov edx, TCP_NODELAY
    add x3, x28, #16
    mov w4, #4
    call sys_setsockopt

    mov x0, x21    // bs_ptr
    mov x1, x23    // work_ptr
    mov w2, w19    // client_fd
    call srv_handle_client

    mov w0, w19
    call sys_close
    b serve_run_loop.accept_loop

serve_run_loop.err_close:
    mov w0, w24
    call sys_close
serve_run_loop.err_free:
    mov x0, x23
    mov w1, #0x200000    // mov rsi, SRV_WORK_SIZE
    call mem_free_pages
serve_run_loop.err:
    mov w8, #-1
    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

