// Translated from src/net/mcp.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/mcp.asm - Pure x86-64 Model Context Protocol (MCP) Server over stdio (--mcp)
// Zero C, zero libc, zero external libraries. Newline-delimited JSON-RPC 2.0.

// 1 MB demand-paged workspace layout (allocated once in mcp_serve_loop, freed on EOF)

.section .rodata, "a", %progbits
.balign 4

mcp_hex_lc:
    .ascii "0123456789abcdef"
mcp_memfd_name:
    .ascii "mcp"
    .byte 0

// JSON keys
k_id:
    .ascii "id"
k_method:
    .ascii "method"
k_params:
    .ascii "params"
k_name:
    .ascii "name"
k_arguments:
    .ascii "arguments"
k_url:
    .ascii "url"
k_width:
    .ascii "width"
k_height:
    .ascii "height"
k_expression:
    .ascii "expression"
k_som:
    .ascii "som"
k_ref:
    .ascii "ref"
k_selector:
    .ascii "selector"
k_text:
    .ascii "text"
k_submit:
    .ascii "submit"
k_delta_y:
    .ascii "delta_y"
k_direction:
    .ascii "direction"
k_timeout_ms:
    .ascii "timeout_ms"
k_action:
    .ascii "action"

// Attribute & keyword literals
a_href:
    .ascii "href"
a_type:
    .ascii "type"
a_value:
    .ascii "value"
a_checked:
    .ascii "checked"
a_oninput:
    .ascii "oninput"
a_onchange:
    .ascii "onchange"
a_id:
    .ascii "id"
v_checkbox:
    .ascii "checkbox"
v_radio:
    .ascii "radio"
v_submit:
    .ascii "submit"
v_button:
    .ascii "button"
v_down:
    .ascii "down"
v_up:
    .ascii "up"
v_top:
    .ascii "top"
v_bottom:
    .ascii "bottom"
v_back:
    .ascii "back"
v_forward:
    .ascii "forward"
js_ev_pre:
    .ascii "var _e=document.getElementById(\042"
    .byte 0
js_ev_suf:
    .ascii "\042);if(_e&&_e.dispatchEvent){_e.dispatchEvent(new Event(\042input\042,{bubbles:true}));_e.dispatchEvent(new Event(\042change\042,{bubbles:true}));}"
    .byte 0

// MCP method names
m_initialize:
    .ascii "initialize"
m_ping:
    .ascii "ping"
m_tools_list:
    .ascii "tools/list"
m_tools_call:
    .ascii "tools/call"
m_notif_pre:
    .ascii "notifications/"

// MCP tool names (10 stateful agent tools)
t_fetch:
    .ascii "assemblium_fetch"
t_links:
    .ascii "assemblium_links"
t_screenshot:
    .ascii "assemblium_screenshot"
t_eval:
    .ascii "assemblium_eval"
t_snapshot:
    .ascii "assemblium_snapshot"
t_click:
    .ascii "assemblium_click"
t_type:
    .ascii "assemblium_type"
t_scroll:
    .ascii "assemblium_scroll"
t_wait:
    .ascii "assemblium_wait"
t_navigate:
    .ascii "assemblium_navigate"

// JSON-RPC 2.0 response fragments (all strictly single-line; caller appends '\n')
j_rpc_pre:
    .ascii "{\042jsonrpc\042:\0422.0\042,\042id\042:"
    .byte 0
j_init_res:
    .ascii ",\042result\042:{\042protocolVersion\042:\0422024-11-05\042,\042capabilities\042:{\042tools\042:{}},\042serverInfo\042:{\042name\042:\042assemblium\042,\042version\042:\0420.10.1\042}}}"
    .byte 0
j_ping_res:
    .ascii ",\042result\042:{}}"
    .byte 0

j_tools_list_res:
    .ascii ",\042result\042:{\042tools\042:["
    .ascii "{\042name\042:\042assemblium_fetch\042,\042description\042:\042Fetch URL and return Markdown with metadata\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042}},\042required\042:[\042url\042]}},"
    .ascii "{\042name\042:\042assemblium_links\042,\042description\042:\042Fetch URL and extract resolved hyperlinks\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042}},\042required\042:[\042url\042]}},"
    .ascii "{\042name\042:\042assemblium_screenshot\042,\042description\042:\042Render page/URL to Base64 PNG with optional Set-of-Mark\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042},\042width\042:{\042type\042:\042integer\042},\042height\042:{\042type\042:\042integer\042},\042som\042:{\042type\042:\042boolean\042}},\042required\042:[]}},"
    .ascii "{\042name\042:\042assemblium_eval\042,\042description\042:\042Evaluate JS expression in active page or URL\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042},\042expression\042:{\042type\042:\042string\042}},\042required\042:[\042expression\042]}},"
    .ascii "{\042name\042:\042assemblium_snapshot\042,\042description\042:\042Return compact interactive a11y ref tree [e1]..[eN]\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042}},\042required\042:[]}},"
    .ascii "{\042name\042:\042assemblium_click\042,\042description\042:\042Click element by ref or CSS selector\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042ref\042:{\042type\042:\042string\042},\042selector\042:{\042type\042:\042string\042}},\042required\042:[]}},"
    .ascii "{\042name\042:\042assemblium_type\042,\042description\042:\042Type text into input by ref or selector\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042ref\042:{\042type\042:\042string\042},\042selector\042:{\042type\042:\042string\042},\042text\042:{\042type\042:\042string\042},\042submit\042:{\042type\042:\042boolean\042}},\042required\042:[\042text\042]}},"
    .ascii "{\042name\042:\042assemblium_scroll\042,\042description\042:\042Scroll active page vertically\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042delta_y\042:{\042type\042:\042integer\042},\042direction\042:{\042type\042:\042string\042}},\042required\042:[]}},"
    .ascii "{\042name\042:\042assemblium_wait\042,\042description\042:\042Wait for selector or text while ticking JS timers\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042selector\042:{\042type\042:\042string\042},\042text\042:{\042type\042:\042string\042},\042timeout_ms\042:{\042type\042:\042integer\042}},\042required\042:[]}},"
    .ascii "{\042name\042:\042assemblium_navigate\042,\042description\042:\042Navigate to URL or history back/forward\042,"
    .ascii "\042inputSchema\042:{\042type\042:\042object\042,\042properties\042:{\042url\042:{\042type\042:\042string\042},\042action\042:{\042type\042:\042string\042}},\042required\042:[]}}"
    .ascii "]}}"
    .byte 0

j_txt_pre:
    .ascii ",\042result\042:{\042content\042:[{\042type\042:\042text\042,\042text\042:\042"
    .byte 0
j_err_txt_pre:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042"
    .byte 0
j_txt_suf:
    .ascii "\042}]}}"
    .byte 0
j_img_pre:
    .ascii ",\042result\042:{\042content\042:[{\042type\042:\042image\042,\042data\042:\042"
    .byte 0
j_img_suf:
    .ascii "\042,\042mimeType\042:\042image/png\042}]}}"
    .byte 0

j_fetch_err:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042Failed to fetch URL\042}]}}"
    .byte 0
j_shot_err:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042Screenshot failed\042}]}}"
    .byte 0
j_notfound_err:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042Element not found\042}]}}"
    .byte 0
j_wait_err:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042Wait timed out\042}]}}"
    .byte 0
j_hist_err:
    .ascii ",\042result\042:{\042isError\042:true,\042content\042:[{\042type\042:\042text\042,\042text\042:\042No history entry\042}]}}"
    .byte 0
j_eval_def_err:
    .ascii "Evaluation error"

j_err_method:
    .ascii ",\042error\042:{\042code\042:-32601,\042message\042:\042Method not found\042}}"
    .byte 0
j_err_tool:
    .ascii ",\042error\042:{\042code\042:-32602,\042message\042:\042Unknown tool\042}}"
    .byte 0
j_err_req:
    .ascii ",\042error\042:{\042code\042:-32600,\042message\042:\042Invalid Request\042}}"
    .byte 0

// Fetch / agent response fragments (JSON-escaped inside string literal)
hdr_title:
    .ascii "Title: "
    .byte 0
hdr_url:
    .ascii "\134nURL: "
    .byte 0
hdr_status:
    .ascii "\134nStatus: "
    .byte 0
hdr_nl2:
    .ascii "\134n\134n"
    .byte 0
hdr_proto_h2:
    .ascii "\134nProtocol: HTTP/2\134nTLS 1.3: "
    .byte 0
hdr_proto_h1:
    .ascii "\134nProtocol: HTTP/1.1\134nTLS 1.3: "
    .byte 0
hdr_tls_verified:
    .ascii "yes (X.509 verified)\134n\134n"
    .byte 0
hdr_tls_unver:
    .ascii "yes (unverified)\134n\134n"
    .byte 0
hdr_tls_no:
    .ascii "no\134n\134n"
    .byte 0
s_typed_ok:
    .ascii "Typed OK"
    .byte 0
s_wait_ok:
    .ascii "OK"
    .byte 0
s_scr_p1:
    .ascii "{\134\042scroll_y\134\042:"
    .byte 0
s_scr_p2:
    .ascii ",\134\042content_height\134\042:"
    .byte 0
s_scr_p3:
    .byte 0x7d, 0
s_nav_p1:
    .ascii "{\134\042url\134\042:\134\042"
    .byte 0
s_nav_p2:
    .ascii "\134\042,\134\042title\134\042:\134\042"
    .byte 0
s_nav_p3:
    .ascii "\134\042,\134\042status\134\042:"
    .byte 0
s_nav_p4:
    .byte 0x7d, 0

.section .text, "ax", %progbits
.balign 16

.global mcp_serve_loop

// ============================================================================
// 1. Buffer & JSON Helpers
// ============================================================================

// ----------------------------------------------------------------------------
// mcp_buf_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax = new_pos
// ----------------------------------------------------------------------------
mcp_buf_append:
    cmp x1, x2
    b.hs mcp_buf_append.done
    mov x8, x2
    sub x8, x8, x1
    cmp x4, x8
    b.ls mcp_buf_append.copy
    mov x4, x8
mcp_buf_append.copy:
    cbz x4, mcp_buf_append.done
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
mcp_buf_append.done:
    mov x8, x1
    return

// ----------------------------------------------------------------------------
// mcp_buf_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax = new_pos
// ----------------------------------------------------------------------------
mcp_buf_cstr:
    stp x1, x0, [x28, #-16]!
    stp x3, x2, [x28, #-16]!
    sub x28, x28, #8    // 4 pushes + ret = 40B -> +8 = 48B (16B aligned)
    mov x0, x3
    call str_len
    mov x4, x8
    add x28, x28, #8
    ldp x3, x2, [x28], #16
    ldp x1, x0, [x28], #16
    b mcp_buf_append

// ----------------------------------------------------------------------------
// mcp_buf_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
// ----------------------------------------------------------------------------
mcp_buf_u64:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // 3 pushes + ret = 32B -> +32 = 64B (16B aligned)
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x0, x3
    mov x1, x28
    call u64_to_dec
    mov x0, x19
    mov x1, x21
    mov x2, x22
    mov x3, x28
    mov x4, x8
    call mcp_buf_append
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// mcp_json_escape(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=src_len) -> rax = new_pos
// Escapes JSON string bytes so stdout responses never contain raw newlines/quotes.
// ----------------------------------------------------------------------------
mcp_json_escape:
    cbz x3, mcp_json_escape.ret_pos
    cbz x4, mcp_json_escape.ret_pos
    str x19, [x28, #-8]!
    adrp x10, mcp_hex_lc
    add x10, x10, :lo12:mcp_hex_lc
    mov w5, #0
mcp_json_escape.loop:
    cmp x5, x4
    b.hs mcp_json_escape.done
    ldrb w8, [x3, x5]
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mcp_json_escape.esc2
    and w14, w8, #0xff
    cmp w14, #92
    b.eq mcp_json_escape.esc2
    and w14, w8, #0xff
    cmp w14, #10
    b.eq mcp_json_escape.en
    and w14, w8, #0xff
    cmp w14, #13
    b.eq mcp_json_escape.er
    and w14, w8, #0xff
    cmp w14, #9
    b.eq mcp_json_escape.et
    and w14, w8, #0xff
    cmp w14, #8
    b.eq mcp_json_escape.eb
    and w14, w8, #0xff
    cmp w14, #12
    b.eq mcp_json_escape.ef
    and w14, w8, #0xff
    cmp w14, #32
    b.lo mcp_json_escape.ectrl
    cmp x1, x2
    b.hs mcp_json_escape.done
    strb w8, [x0, x1]
    add x1, x1, #1
    b mcp_json_escape.next
mcp_json_escape.en:
    mov w14, #110
    bfi x8, x14, #0, #8
    b mcp_json_escape.esc2
mcp_json_escape.er:
    mov w14, #114
    bfi x8, x14, #0, #8
    b mcp_json_escape.esc2
mcp_json_escape.et:
    mov w14, #116
    bfi x8, x14, #0, #8
    b mcp_json_escape.esc2
mcp_json_escape.eb:
    mov w14, #98
    bfi x8, x14, #0, #8
    b mcp_json_escape.esc2
mcp_json_escape.ef:
    mov w14, #102
    bfi x8, x14, #0, #8
mcp_json_escape.esc2:
    add x9, x1, #2
    cmp x9, x2
    b.hi mcp_json_escape.done
    mov w14, #92
    strb w14, [x0, x1]
    add x16, x0, x1
    strb w8, [x16, #1]
    add x1, x1, #2
    b mcp_json_escape.next
mcp_json_escape.ectrl:
    add x9, x1, #6
    cmp x9, x2
    b.hi mcp_json_escape.done
    mov w14, #92
    strb w14, [x0, x1]
    mov w14, #117
    add x16, x0, x1
    strb w14, [x16, #1]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #2]
    mov w14, #48
    add x16, x0, x1
    strb w14, [x16, #3]
    mov w19, w8
    lsr w19, w19, #4
    and w19, w19, #0xf
    ldrb w14, [x10, x19]
    bfi x19, x14, #0, #8
    add x16, x0, x1
    strb w19, [x16, #4]
    and w8, w8, #0xf
    ldrb w14, [x10, x8]
    bfi x8, x14, #0, #8
    add x16, x0, x1
    strb w8, [x16, #5]
    add x1, x1, #6
mcp_json_escape.next:
    add x5, x5, #1
    b mcp_json_escape.loop
mcp_json_escape.done:
    ldr x19, [x28], #8
mcp_json_escape.ret_pos:
    mov x8, x1
    return

// ----------------------------------------------------------------------------
// mcp_skip_ws(rdi=buf, rsi=len, rdx=pos) -> rax = new_pos
// ----------------------------------------------------------------------------
mcp_skip_ws:
    mov x8, x2
mcp_skip_ws.loop:
    cmp x8, x1
    b.hs mcp_skip_ws.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #32
    b.eq mcp_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #9
    b.eq mcp_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #10
    b.eq mcp_skip_ws.inc
    and w14, w3, #0xff
    cmp w14, #13
    b.eq mcp_skip_ws.inc
    return
mcp_skip_ws.inc:
    add x8, x8, #1
    b mcp_skip_ws.loop
mcp_skip_ws.done:
    return

// ----------------------------------------------------------------------------
// mcp_skip_str(rdi=buf, rsi=len, rdx=pos) -> rax = pos after closing '"'
// ----------------------------------------------------------------------------
mcp_skip_str:
    add x8, x2, #1
mcp_skip_str.loop:
    cmp x8, x1
    b.hs mcp_skip_str.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #92
    b.eq mcp_skip_str.esc
    and w14, w3, #0xff
    cmp w14, #34
    b.eq mcp_skip_str.end_q
    add x8, x8, #1
    b mcp_skip_str.loop
mcp_skip_str.esc:
    add x8, x8, #2
    cmp x8, x1
    b.ls mcp_skip_str.loop
    mov x8, x1
    return
mcp_skip_str.end_q:
    add x8, x8, #1
mcp_skip_str.done:
    return

// ----------------------------------------------------------------------------
// mcp_skip_value(rdi=buf, rsi=len, rdx=pos) -> rax = pos after value
// ----------------------------------------------------------------------------
mcp_skip_value:
    call mcp_skip_ws
    cmp x8, x1
    b.hs mcp_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #34
    b.ne mcp_skip_value.chk_nest
    mov x2, x8
    b mcp_skip_str
mcp_skip_value.chk_nest:
    and w14, w3, #0xff
    cmp w14, #123
    b.eq mcp_skip_value.nested
    and w14, w3, #0xff
    cmp w14, #91
    b.eq mcp_skip_value.nested
mcp_skip_value.prim:
    cmp x8, x1
    b.hs mcp_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #44
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #125
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #93
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #32
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #9
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #10
    b.eq mcp_skip_value.done
    and w14, w3, #0xff
    cmp w14, #13
    b.eq mcp_skip_value.done
    add x8, x8, #1
    b mcp_skip_value.prim
mcp_skip_value.nested:
    mov w4, #1
    add x8, x8, #1
mcp_skip_value.nloop:
    cmp x8, x1
    b.hs mcp_skip_value.done
    cbz w4, mcp_skip_value.done
    ldrb w3, [x0, x8]
    and w14, w3, #0xff
    cmp w14, #34
    b.ne mcp_skip_value.n_other
    str x4, [x28, #-8]!
    mov x2, x8
    call mcp_skip_str
    ldr x4, [x28], #8
    b mcp_skip_value.nloop
mcp_skip_value.n_other:
    and w14, w3, #0xff
    cmp w14, #123
    b.eq mcp_skip_value.n_inc
    and w14, w3, #0xff
    cmp w14, #91
    b.eq mcp_skip_value.n_inc
    and w14, w3, #0xff
    cmp w14, #125
    b.eq mcp_skip_value.n_dec
    and w14, w3, #0xff
    cmp w14, #93
    b.eq mcp_skip_value.n_dec
    add x8, x8, #1
    b mcp_skip_value.nloop
mcp_skip_value.n_inc:
    add w4, w4, #1
    add x8, x8, #1
    b mcp_skip_value.nloop
mcp_skip_value.n_dec:
    sub w4, w4, #1
    add x8, x8, #1
    b mcp_skip_value.nloop
mcp_skip_value.done:
    return

// ----------------------------------------------------------------------------
// mcp_find_key(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> rax = val offset or -1
// Matches top-level keys of the JSON object at obj.
// ----------------------------------------------------------------------------
mcp_find_key:
    cbz x0, mcp_find_key.nf_early
    cbz x1, mcp_find_key.nf_early
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 5 pushes + ret = 48B (16B aligned)
    mov x19, x0
    mov x21, x1
    mov x22, x2
    mov x23, x3

    mov w2, #0
    call mcp_skip_ws
    cmp x8, x21
    b.hs mcp_find_key.not_found
    ldrb w14, [x19, x8]
    cmp w14, #123
    b.ne mcp_find_key.not_found
    add x8, x8, #1

mcp_find_key.pair:
    mov x0, x19
    mov x1, x21
    mov x2, x8
    call mcp_skip_ws
    cmp x8, x21
    b.hs mcp_find_key.not_found
    ldrb w3, [x19, x8]
    and w14, w3, #0xff
    cmp w14, #44
    b.ne mcp_find_key.chk_end
    add x8, x8, #1
    b mcp_find_key.pair
mcp_find_key.chk_end:
    and w14, w3, #0xff
    cmp w14, #125
    b.eq mcp_find_key.not_found
    and w14, w3, #0xff
    cmp w14, #34
    b.ne mcp_find_key.not_found

    add x24, x8, #1    // key start
    mov x0, x19
    mov x1, x21
    mov x2, x8
    call mcp_skip_str
    mov x4, x8
    sub x4, x4, x24
    sub x4, x4, #1    // key content len

    mov x0, x19
    mov x1, x21
    mov x2, x8
    str x4, [x28, #-8]!
    sub x28, x28, #8
    call mcp_skip_ws
    add x28, x28, #8
    ldr x4, [x28], #8
    cmp x8, x21
    b.hs mcp_find_key.not_found
    ldrb w14, [x19, x8]
    cmp w14, #58
    b.ne mcp_find_key.not_found
    add x8, x8, #1

    mov x0, x19
    mov x1, x21
    mov x2, x8
    str x4, [x28, #-8]!
    sub x28, x28, #8
    call mcp_skip_ws
    add x28, x28, #8
    ldr x4, [x28], #8
    cmp x8, x21
    b.hs mcp_find_key.not_found

    str x8, [x28, #-8]!
    sub x28, x28, #8
    add x0, x19, x24
    mov x1, x4
    mov x2, x22
    mov x3, x23
    call str_eq
    mov w2, w8
    add x28, x28, #8
    ldr x8, [x28], #8
    cbnz w2, mcp_find_key.found

    mov x0, x19
    mov x1, x21
    mov x2, x8
    call mcp_skip_value
    b mcp_find_key.pair

mcp_find_key.found:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
mcp_find_key.not_found:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
mcp_find_key.nf_early:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// mcp_parse_string(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = len or -1
// Decodes a JSON string literal: \", \\, \/, \n, \r, \t, \b, \f, \uXXXX.
// ----------------------------------------------------------------------------
mcp_parse_string:
    cbz x0, mcp_parse_string.fail_early
    cbz x3, mcp_parse_string.fail_early
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!    // 16B aligned
    mov x19, x0
    mov x21, x1
    mov x22, x2
    sub x23, x3, #1    // reserve 1 byte for NUL

    mov w2, #0
    call mcp_skip_ws
    cmp x8, x21
    b.hs mcp_parse_string.fail
    ldrb w14, [x19, x8]
    cmp w14, #34
    b.ne mcp_parse_string.fail
    add x8, x8, #1
    mov x24, x8
    mov w4, #0    // out_pos

mcp_parse_string.loop:
    cmp x24, x21
    b.hs mcp_parse_string.finish
    ldrb w8, [x19, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #34
    b.eq mcp_parse_string.finish
    and w14, w8, #0xff
    cmp w14, #92
    b.eq mcp_parse_string.esc
    cmp x4, x23
    b.hs mcp_parse_string.loop
    strb w8, [x22, x4]
    add x4, x4, #1
    b mcp_parse_string.loop

mcp_parse_string.esc:
    cmp x24, x21
    b.hs mcp_parse_string.finish
    ldrb w8, [x19, x24]
    add x24, x24, #1
    and w14, w8, #0xff
    cmp w14, #110
    b.eq mcp_parse_string.e_n
    and w14, w8, #0xff
    cmp w14, #114
    b.eq mcp_parse_string.e_r
    and w14, w8, #0xff
    cmp w14, #116
    b.eq mcp_parse_string.e_t
    and w14, w8, #0xff
    cmp w14, #98
    b.eq mcp_parse_string.e_b
    and w14, w8, #0xff
    cmp w14, #102
    b.eq mcp_parse_string.e_f
    and w14, w8, #0xff
    cmp w14, #117
    b.eq mcp_parse_string.e_u
// '"', '\', '/' -> emit literally
    b mcp_parse_string.emit1
mcp_parse_string.e_n:
    mov w14, #10
    bfi x8, x14, #0, #8
    b mcp_parse_string.emit1
mcp_parse_string.e_r:
    mov w14, #13
    bfi x8, x14, #0, #8
    b mcp_parse_string.emit1
mcp_parse_string.e_t:
    mov w14, #9
    bfi x8, x14, #0, #8
    b mcp_parse_string.emit1
mcp_parse_string.e_b:
    mov w14, #8
    bfi x8, x14, #0, #8
    b mcp_parse_string.emit1
mcp_parse_string.e_f:
    mov w14, #12
    bfi x8, x14, #0, #8
mcp_parse_string.emit1:
    cmp x4, x23
    b.hs mcp_parse_string.loop
    strb w8, [x22, x4]
    add x4, x4, #1
    b mcp_parse_string.loop

mcp_parse_string.e_u:
    add x8, x24, #4
    cmp x8, x21
    b.hi mcp_parse_string.loop
// Inline 4-hex-digit decoder -> eax = BMP codepoint
    add x5, x19, x24
    mov w8, #0
    mov w3, #0
mcp_parse_string.hex_loop:
    ldrb w2, [x5, x3]
    lsl w8, w8, #4
    and w14, w2, #0xff
    cmp w14, #48
    b.lo mcp_parse_string.hex_next
    and w14, w2, #0xff
    cmp w14, #57
    b.ls mcp_parse_string.hex_dig
    orr w14, w2, #0x20    // fold ASCII A-F -> a-f
    bfi x2, x14, #0, #8
    and w14, w2, #0xff
    cmp w14, #97
    b.lo mcp_parse_string.hex_next
    and w14, w2, #0xff
    cmp w14, #102
    b.hi mcp_parse_string.hex_next
    sub w2, w2, #87
    b mcp_parse_string.hex_add
mcp_parse_string.hex_dig:
    sub w2, w2, #48
mcp_parse_string.hex_add:
    orr w8, w8, w2
mcp_parse_string.hex_next:
    add w3, w3, #1
    cmp w3, #4
    b.lo mcp_parse_string.hex_loop
    add x24, x24, #4

    cmp w8, #128
    b.lo mcp_parse_string.emit1
    cmp w8, #2048
    b.lo mcp_parse_string.utf8_2
    add x3, x4, #3
    cmp x3, x23
    b.hi mcp_parse_string.loop
    mov w3, w8
    lsr w3, w3, #12
    orr w3, w3, #0xe0
    strb w3, [x22, x4]
    mov w3, w8
    lsr w3, w3, #6
    and w3, w3, #0x3f
    orr w3, w3, #0x80
    add x16, x22, x4
    strb w3, [x16, #1]
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x22, x4
    strb w8, [x16, #2]
    add x4, x4, #3
    b mcp_parse_string.loop
mcp_parse_string.utf8_2:
    add x3, x4, #2
    cmp x3, x23
    b.hi mcp_parse_string.loop
    mov w3, w8
    lsr w3, w3, #6
    orr w3, w3, #0xc0
    strb w3, [x22, x4]
    and w8, w8, #0x3f
    orr w8, w8, #0x80
    add x16, x22, x4
    strb w8, [x16, #1]
    add x4, x4, #2
    b mcp_parse_string.loop

mcp_parse_string.finish:
    strb wzr, [x22, x4]
    mov x8, x4
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
mcp_parse_string.fail:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
mcp_parse_string.fail_early:
    mov x8, #-1
    return

// ============================================================================
// 2. Anonymous memfd Capture Helper
// ============================================================================

// ----------------------------------------------------------------------------
// mcp_capture_memfd(rdi=doc_ptr, rsi=render_fn, rdx=dst_buf, rcx=dst_cap) -> rax = len
// Captures cli_render_markdown / cli_render_links output via memfd_create + lseek.
// ----------------------------------------------------------------------------
mcp_capture_memfd:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8    // 6 pushes + ret = 56B -> +8 = 64B (16B aligned)

    mov x19, x0    // doc_ptr
    mov x22, x1    // render_fn
    mov x20, x2    // dst_buf
    mov x23, x3    // dst_cap

    adrp x0, mcp_memfd_name
    add x0, x0, :lo12:mcp_memfd_name
    mov w1, #0    // flags = 0
    call sys_memfd_create
    cmp x8, #0
    b.mi mcp_capture_memfd.fail
    mov x21, x8    // memfd

    mov x0, x19
    mov x1, x21
    callr x22    // render_fn(doc_ptr, memfd)

// lseek(memfd, 0, SEEK_SET)
    mov x0, x21
    mov w1, #0
    mov w2, #0
    call sys_lseek

// Read captured bytes back into dst_buf
    mov w24, #0    // total = 0
mcp_capture_memfd.rd_loop:
    cmp x24, x23
    b.hs mcp_capture_memfd.rd_done
    mov x0, x21
    add x1, x20, x24
    mov x2, x23
    sub x2, x2, x24
    call sys_read
    cmn x8, #4
    b.eq mcp_capture_memfd.rd_loop
    cmp x8, #0
    b.le mcp_capture_memfd.rd_done
    add x24, x24, x8
    b mcp_capture_memfd.rd_loop

mcp_capture_memfd.rd_done:
    mov x0, x21
    call sys_close
    mov x8, x24
    b mcp_capture_memfd.ret

mcp_capture_memfd.fail:
    mov w8, #0
mcp_capture_memfd.ret:
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// 3. JSON-RPC 2.0 Request Dispatcher
// ============================================================================

// Stack layout for mcp_dispatch_line (5 pushes -> 16B aligned; sub rsp, 384):
//   [rsp + 0]    qword: id_len
//   [rsp + 8]    qword: method_len
//   [rsp + 16]   qword: params_ptr
//   [rsp + 24]   qword: params_len
//   [rsp + 32]   qword: args_ptr
//   [rsp + 40]   qword: args_len
//   [rsp + 48]   qword: tx_buf (work + MCP_TX_OFF)
//   [rsp + 56]   qword: tmp0 (res_len / png_ptr / new_w)
//   [rsp + 64]   qword: tmp1 (eval_rc / png_len / new_h)
//   [rsp + 72]   qword: tmp2 (png_alloc)
//   [rsp + 80]   qword: tmp3 (b64_buf)
//   [rsp + 88]   qword: tmp4 (b64_cap)
//   [rsp + 96]   qword: scratch_i64
//   [rsp + 104]  qword: work_ptr
//   [rsp + 112]  qword: line_ptr
//   [rsp + 120]  qword: line_len
//   [rsp + 128]  128 bytes: id_buf (raw JSON token of "id")
//   [rsp + 256]  64 bytes:  method_buf
//   [rsp + 320]  64 bytes:  tool_name_buf

// ----------------------------------------------------------------------------
// mcp_dispatch_line(rdi=state_ptr, rsi=work_ptr, rdx=line_ptr, rcx=line_len)
// Parses one JSON-RPC 2.0 request line and writes a single-line JSON reply to stdout.
// ----------------------------------------------------------------------------
mcp_dispatch_line:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #384    // sub rsp, DL_FRAME

    mov x21, x0    // r12 = state_ptr
    str x1, [x28, #104]    // mov [rsp + DL_WORK], rsi  ; work_ptr
    str x2, [x28, #112]    // mov [rsp + DL_LINE], rdx  ; line_ptr
    str x3, [x28, #120]    // mov [rsp + DL_LINE_LEN], rcx
    add x8, x1, #458752    // lea rax, [rsi + MCP_TX_OFF]
    str x8, [x28, #48]    // mov [rsp + DL_TX_BUF], rax

// Skip blank / whitespace-only lines
    mov x0, x2
    mov x1, x3
    mov w2, #0
    call mcp_skip_ws
    ldr x15, [x28, #120]    // cmp rax, [rsp + DL_LINE_LEN]
    cmp x8, x15
    b.hs mcp_dispatch_line.done
    ldr x2, [x28, #112]    // mov rdx, [rsp + DL_LINE]
    ldrb w14, [x2, x8]
    cmp w14, #123
    b.ne mcp_dispatch_line.done

// 1. Extract raw JSON token of "id" (if absent -> notification -> NO output!)
    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    adrp x2, k_id
    add x2, x2, :lo12:k_id
    mov w3, #2
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.done    // notification: no reply!
    mov x22, x8    // id_start

    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    mov x2, x22
    call mcp_skip_value
    sub x8, x8, x22    // id_len
    cbz x8, mcp_dispatch_line.done
    cmp x8, #128
    b.hi mcp_dispatch_line.done
    str x8, [x28]    // mov [rsp + DL_ID_LEN], rax

    add x0, x28, #128    // lea rdi, [rsp + DL_ID_BUF]
    ldr x1, [x28, #112]    // mov rsi, [rsp + DL_LINE]
    add x1, x1, x22
    mov x2, x8
    call mem_copy

// 2. Start standard JSON-RPC 2.0 prefix in tx_buf: '{"jsonrpc":"2.0","id":<ID>'
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov w1, #0
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_rpc_pre
    add x3, x3, :lo12:j_rpc_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    add x3, x28, #128    // lea rcx, [rsp + DL_ID_BUF]
    ldr x4, [x28]    // mov r8, [rsp + DL_ID_LEN]
    call mcp_buf_append
    mov x24, x8    // r15 = tx_pos

// 3. Extract "method"
    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    adrp x2, k_method
    add x2, x2, :lo12:k_method
    mov w3, #6
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.err_invalid_req

    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    add x0, x0, x8
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    sub x1, x1, x8
    add x2, x28, #256    // lea rdx, [rsp + DL_METH_BUF]
    mov w3, #64
    call mcp_parse_string
    cmp x8, #0
    b.mi mcp_dispatch_line.err_invalid_req
    str x8, [x28, #8]    // mov [rsp + DL_METH_LEN], rax

// Silently ignore any notifications/* method
    cmp x8, #14
    b.lo mcp_dispatch_line.find_params
    add x0, x28, #256    // lea rdi, [rsp + DL_METH_BUF]
    mov w1, #14
    adrp x2, m_notif_pre
    add x2, x2, :lo12:m_notif_pre
    mov w3, #14
    call str_eq
    cbnz x8, mcp_dispatch_line.done

mcp_dispatch_line.find_params:
// 4. Locate optional "params" object
    str xzr, [x28, #16]    // mov qword [rsp + DL_PAR_PTR], 0
    str xzr, [x28, #24]    // mov qword [rsp + DL_PAR_LEN], 0
    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    adrp x2, k_params
    add x2, x2, :lo12:k_params
    mov w3, #6
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.dispatch_method
    mov x22, x8    // params start offset
    ldr x0, [x28, #112]    // mov rdi, [rsp + DL_LINE]
    ldr x1, [x28, #120]    // mov rsi, [rsp + DL_LINE_LEN]
    mov x2, x22
    call mcp_skip_value
    sub x8, x8, x22
    ldr x3, [x28, #112]    // mov rcx, [rsp + DL_LINE]
    add x3, x3, x22
    str x3, [x28, #16]    // mov [rsp + DL_PAR_PTR], rcx
    str x8, [x28, #24]    // mov [rsp + DL_PAR_LEN], rax

mcp_dispatch_line.dispatch_method:
// Method 1: initialize
    add x0, x28, #256    // lea rdi, [rsp + DL_METH_BUF]
    ldr x1, [x28, #8]    // mov rsi, [rsp + DL_METH_LEN]
    adrp x2, m_initialize
    add x2, x2, :lo12:m_initialize
    mov w3, #10
    call str_eq
    cbnz x8, mcp_dispatch_line.h_initialize

// Method 2: ping
    add x0, x28, #256    // lea rdi, [rsp + DL_METH_BUF]
    ldr x1, [x28, #8]    // mov rsi, [rsp + DL_METH_LEN]
    adrp x2, m_ping
    add x2, x2, :lo12:m_ping
    mov w3, #4
    call str_eq
    cbnz x8, mcp_dispatch_line.h_ping

// Method 3: tools/list
    add x0, x28, #256    // lea rdi, [rsp + DL_METH_BUF]
    ldr x1, [x28, #8]    // mov rsi, [rsp + DL_METH_LEN]
    adrp x2, m_tools_list
    add x2, x2, :lo12:m_tools_list
    mov w3, #10
    call str_eq
    cbnz x8, mcp_dispatch_line.h_tools_list

// Method 4: tools/call
    add x0, x28, #256    // lea rdi, [rsp + DL_METH_BUF]
    ldr x1, [x28, #8]    // mov rsi, [rsp + DL_METH_LEN]
    adrp x2, m_tools_call
    add x2, x2, :lo12:m_tools_call
    mov w3, #10
    call str_eq
    cbnz x8, mcp_dispatch_line.h_tools_call

// Unknown method -> -32601
    adrp x3, j_err_method
    add x3, x3, :lo12:j_err_method
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.err_invalid_req:
    adrp x3, j_err_req
    add x3, x3, :lo12:j_err_req
    b mcp_dispatch_line.append_and_send

// --- initialize ---
mcp_dispatch_line.h_initialize:
    adrp x3, j_init_res
    add x3, x3, :lo12:j_init_res
    b mcp_dispatch_line.append_and_send

// --- ping ---
mcp_dispatch_line.h_ping:
    adrp x3, j_ping_res
    add x3, x3, :lo12:j_ping_res
    b mcp_dispatch_line.append_and_send

// --- tools/list ---
mcp_dispatch_line.h_tools_list:
    adrp x3, j_tools_list_res
    add x3, x3, :lo12:j_tools_list_res
    b mcp_dispatch_line.append_and_send

// --- tools/call ---
mcp_dispatch_line.h_tools_call:
    ldr x0, [x28, #16]    // mov rdi, [rsp + DL_PAR_PTR]
    ldr x1, [x28, #24]    // mov rsi, [rsp + DL_PAR_LEN]
    adrp x2, k_name
    add x2, x2, :lo12:k_name
    mov w3, #4
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.err_unknown_tool

    ldr x0, [x28, #16]    // mov rdi, [rsp + DL_PAR_PTR]
    add x0, x0, x8
    ldr x1, [x28, #24]    // mov rsi, [rsp + DL_PAR_LEN]
    sub x1, x1, x8
    add x2, x28, #320    // lea rdx, [rsp + DL_TOOL_BUF]
    mov w3, #64
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_dispatch_line.err_unknown_tool
    mov x23, x8    // r14 = tool_name_len

// Locate params.arguments (optional object)
    str xzr, [x28, #32]    // mov qword [rsp + DL_ARGS_PTR], 0
    str xzr, [x28, #40]    // mov qword [rsp + DL_ARGS_LEN], 0
    ldr x0, [x28, #16]    // mov rdi, [rsp + DL_PAR_PTR]
    ldr x1, [x28, #24]    // mov rsi, [rsp + DL_PAR_LEN]
    adrp x2, k_arguments
    add x2, x2, :lo12:k_arguments
    mov w3, #9
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.match_tool
    mov x22, x8
    ldr x0, [x28, #16]    // mov rdi, [rsp + DL_PAR_PTR]
    ldr x1, [x28, #24]    // mov rsi, [rsp + DL_PAR_LEN]
    mov x2, x22
    call mcp_skip_value
    sub x8, x8, x22
    ldr x3, [x28, #16]    // mov rcx, [rsp + DL_PAR_PTR]
    add x3, x3, x22
    str x3, [x28, #32]    // mov [rsp + DL_ARGS_PTR], rcx
    str x8, [x28, #40]    // mov [rsp + DL_ARGS_LEN], rax

mcp_dispatch_line.match_tool:
// Tool 1: assemblium_fetch
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_fetch
    add x2, x2, :lo12:t_fetch
    mov w3, #16
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_fetch

// Tool 2: assemblium_links
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_links
    add x2, x2, :lo12:t_links
    mov w3, #16
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_links

// Tool 3: assemblium_screenshot
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_screenshot
    add x2, x2, :lo12:t_screenshot
    mov w3, #21
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_screenshot

// Tool 4: assemblium_eval
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_eval
    add x2, x2, :lo12:t_eval
    mov w3, #15
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_eval

// Tool 5: assemblium_snapshot
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_snapshot
    add x2, x2, :lo12:t_snapshot
    mov w3, #19
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_snapshot

// Tool 6: assemblium_click
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_click
    add x2, x2, :lo12:t_click
    mov w3, #16
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_click

// Tool 7: assemblium_type
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_type
    add x2, x2, :lo12:t_type
    mov w3, #15
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_type

// Tool 8: assemblium_scroll
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_scroll
    add x2, x2, :lo12:t_scroll
    mov w3, #17
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_scroll

// Tool 9: assemblium_wait
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_wait
    add x2, x2, :lo12:t_wait
    mov w3, #15
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_wait

// Tool 10: assemblium_navigate
    add x0, x28, #320    // lea rdi, [rsp + DL_TOOL_BUF]
    mov x1, x23
    adrp x2, t_navigate
    add x2, x2, :lo12:t_navigate
    mov w3, #19
    call str_eq
    cbnz x8, mcp_dispatch_line.tool_navigate

mcp_dispatch_line.err_unknown_tool:
    adrp x3, j_err_tool
    add x3, x3, :lo12:j_err_tool
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 1: assemblium_fetch
// ============================================================================
mcp_dispatch_line.tool_fetch:
// Parse arguments.url -> url_buf
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    mov x2, x19
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_dispatch_line.fetch_failed

// Navigate
    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

// Capture cli_render_markdown via memfd
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #196608    // add r13, MCP_CAP_OFF
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    adrp x1, cli_render_markdown
    add x1, x1, :lo12:cli_render_markdown
    mov x2, x22
    mov w3, #0x40000    // mov ecx, MCP_CAP_CAP
    call mcp_capture_memfd
    mov x23, x8    // r14 = captured markdown length

// Emit JSON text envelope + metadata header + escaped markdown
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    mov x24, x8

// "Title: <title>"
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_title
    add x3, x3, :lo12:hdr_title
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr x3, [x21, #56]    // mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x21, #64]    // mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call mcp_json_escape
    mov x24, x8

// "\nURL: <final_url>"
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_url
    add x3, x3, :lo12:hdr_url
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    add x3, x21, #1672    // lea rcx, [r12 + BS_URL_BUF]
    ldr w4, [x21, #1596]    // mov r8d, [r12 + BS_URL_LEN]
    call mcp_json_escape
    mov x24, x8

// "\nStatus: <status>"
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_status
    add x3, x3, :lo12:hdr_status
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr w3, [x21, #1612]    // mov ecx, [r12 + BS_HTTP_STATUS]
    call mcp_buf_u64
    mov x24, x8

// "\nProtocol: HTTP/2|HTTP/1.1\nTLS 1.3: "
    adrp x3, hdr_proto_h1
    add x3, x3, :lo12:hdr_proto_h1
    // cmp dword [r12 + BS_USED_H2], 0
    ldr w14, [x21, #3480]
    cbz w14, mcp_dispatch_line.proto_ok
    adrp x3, hdr_proto_h2
    add x3, x3, :lo12:hdr_proto_h2
mcp_dispatch_line.proto_ok:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    call mcp_buf_cstr
    mov x24, x8

// TLS 1.3 status + "\n\n"
    adrp x3, hdr_tls_no
    add x3, x3, :lo12:hdr_tls_no
    // cmp dword [r12 + BS_USED_TLS], 0
    ldr w14, [x21, #1608]
    cbz w14, mcp_dispatch_line.tls_ok
    adrp x3, hdr_tls_unver
    add x3, x3, :lo12:hdr_tls_unver
    // cmp dword [r12 + BS_CERT_VERIFIED], 0
    ldr w14, [x21, #3484]
    cbz w14, mcp_dispatch_line.tls_ok
    adrp x3, hdr_tls_verified
    add x3, x3, :lo12:hdr_tls_verified
mcp_dispatch_line.tls_ok:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    call mcp_buf_cstr
    mov x24, x8

// Escaped Markdown body
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov x3, x22
    mov x4, x23
    call mcp_json_escape
    mov x24, x8

    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.fetch_failed:
    adrp x3, j_fetch_err
    add x3, x3, :lo12:j_fetch_err
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 2: assemblium_links
// ============================================================================
mcp_dispatch_line.tool_links:
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    mov x2, x19
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_dispatch_line.fetch_failed

    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

// Capture cli_render_links via memfd
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #196608    // add r13, MCP_CAP_OFF
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    adrp x1, cli_render_links
    add x1, x1, :lo12:cli_render_links
    mov x2, x22
    mov w3, #0x40000    // mov ecx, MCP_CAP_CAP
    call mcp_capture_memfd
    mov x23, x8

    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov x3, x22
    mov x4, x23
    call mcp_json_escape
    mov x24, x8

    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 3: assemblium_screenshot (optional url, width, height, som)
// ============================================================================
mcp_dispatch_line.tool_screenshot:
// Optional arguments.url -> url_buf (if omitted, screenshot current stateful page!)
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    mov w23, #0    // url_len = 0 (no nav)
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.shot_chk_som
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    mov x2, x19
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_dispatch_line.shot_chk_som
    mov x23, x8    // save url_len

mcp_dispatch_line.shot_chk_som:
// Check optional "som": true -> store in [rsp + DL_TMP2]
    str xzr, [x28, #72]    // mov qword [rsp + DL_TMP2], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_som
    add x2, x2, :lo12:k_som
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.shot_dims
    ldr x3, [x28, #32]    // mov rcx, [rsp + DL_ARGS_PTR]
    ldrb w14, [x3, x8]
    cmp w14, #116
    b.ne mcp_dispatch_line.shot_dims
    mov x14, #1    // mov qword [rsp + DL_TMP2], 1
    str x14, [x28, #72]

mcp_dispatch_line.shot_dims:
// Check optional width (320..2560) and height (240..1600)
    ldr w8, [x21, #272]    // mov eax, [r12 + BS_FB + FB_WIDTH]
    str x8, [x28, #56]    // mov [rsp + DL_TMP0], rax  ; new_w
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    str x8, [x28, #64]    // mov [rsp + DL_TMP1], rax  ; new_h

    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_width
    add x2, x2, :lo12:k_width
    mov w3, #5
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.shot_chk_h
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + DL_I64]
    call dec_to_i64
    cbz x8, mcp_dispatch_line.shot_chk_h
    ldr x8, [x28, #96]    // mov rax, [rsp + DL_I64]
    cmp x8, #320
    b.lt mcp_dispatch_line.shot_chk_h
    cmp x8, #2560
    b.gt mcp_dispatch_line.shot_chk_h
    str x8, [x28, #56]    // mov [rsp + DL_TMP0], rax

mcp_dispatch_line.shot_chk_h:
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_height
    add x2, x2, :lo12:k_height
    mov w3, #6
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.shot_resize
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + DL_I64]
    call dec_to_i64
    cbz x8, mcp_dispatch_line.shot_resize
    ldr x8, [x28, #96]    // mov rax, [rsp + DL_I64]
    cmp x8, #240
    b.lt mcp_dispatch_line.shot_resize
    cmp x8, #1600
    b.gt mcp_dispatch_line.shot_resize
    str x8, [x28, #64]    // mov [rsp + DL_TMP1], rax

mcp_dispatch_line.shot_resize:
    ldr w1, [x28, #56]    // mov esi, [rsp + DL_TMP0]
    ldr w2, [x28, #64]    // mov edx, [rsp + DL_TMP1]
    ldr w15, [x21, #272]    // cmp esi, [r12 + BS_FB + FB_WIDTH]
    cmp w1, w15
    b.ne mcp_dispatch_line.do_fb_resize
    ldr w15, [x21, #276]    // cmp edx, [r12 + BS_FB + FB_HEIGHT]
    cmp w2, w15
    b.eq mcp_dispatch_line.shot_nav
mcp_dispatch_line.do_fb_resize:
    add x0, x21, #256    // lea rdi, [r12 + BS_FB]
    call fb_resize

mcp_dispatch_line.shot_nav:
    cbz x23, mcp_dispatch_line.shot_paint
    mov x0, x21
    mov x1, x19    // url_buf
    mov x2, x23    // url_len
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

mcp_dispatch_line.shot_paint:
// Build layout for current viewport and paint without GUI chrome (draw_chrome=0)
    mov x0, x21
    call layout_build
    mov x0, x21
    mov w1, #0
    call layout_paint

// Optional Set-of-Mark visual grounding overlay
    // cmp qword [rsp + DL_TMP2], 0
    ldr x14, [x28, #72]
    cbz x14, mcp_dispatch_line.shot_encode
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    add x1, x21, #288    // lea rsi, [r12 + BS_LAYOUT]
    call a11y_build
    add x0, x21, #256    // lea rdi, [r12 + BS_FB]
    ldr w1, [x21, #1584]    // mov esi, [r12 + BS_SCROLL_Y]
    call a11y_paint_som

mcp_dispatch_line.shot_encode:
// Encode software framebuffer to PNG
    str xzr, [x28, #56]    // mov qword [rsp + DL_TMP0], 0  ; png_ptr
    str xzr, [x28, #64]    // mov qword [rsp + DL_TMP1], 0  ; png_len
    str xzr, [x28, #72]    // mov qword [rsp + DL_TMP2], 0  ; png_alloc

    ldr x0, [x21, #256]    // mov rdi, [r12 + BS_FB + FB_PIXELS]
    cbz x0, mcp_dispatch_line.shot_failed
    ldr w1, [x21, #272]    // mov esi, [r12 + BS_FB + FB_WIDTH]
    ldr w2, [x21, #276]    // mov edx, [r12 + BS_FB + FB_HEIGHT]
    ldr w3, [x21, #280]    // mov ecx, [r12 + BS_FB + FB_STRIDE]
    cbz w1, mcp_dispatch_line.shot_failed
    cbz w2, mcp_dispatch_line.shot_failed
    add x4, x28, #56    // lea r8, [rsp + DL_TMP0]
    add x5, x28, #64    // lea r9, [rsp + DL_TMP1]
    add x8, x28, #72    // lea rax, [rsp + DL_TMP2]
    sub x28, x28, #16    // 7th arg at [rsp] -> [rsp+8] in callee; keeps 16B align
    str x8, [x28]
    call png_encode
    add x28, x28, #16

    cbnz x8, mcp_dispatch_line.shot_free_png_fail
    ldr x22, [x28, #56]    // mov r13, [rsp + DL_TMP0]  ; png_ptr
    ldr x23, [x28, #64]    // mov r14, [rsp + DL_TMP1]  ; png_len
    cbz x22, mcp_dispatch_line.shot_free_png_fail
    cbz x23, mcp_dispatch_line.shot_free_png_fail

// Dynamically allocate Base64 + JSON envelope: ((png_len + 2) / 3) * 4 + 512
    mov x8, x23
    add x8, x8, #2
    mov w2, #0
    mov w3, #3
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    lsl x8, x8, #2
    add x8, x8, #512
    str x8, [x28, #88]    // mov [rsp + DL_TMP4], rax  ; b64_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, mcp_dispatch_line.shot_free_png_fail
    str x8, [x28, #80]    // mov [rsp + DL_TMP3], rax  ; b64_buf

// Assemble '{"jsonrpc":"2.0","id":<ID>,"result":{"content":[{"type":"image","data":"<B64>","mimeType":"image/png"}]}}\n'
    mov x0, x8
    mov w1, #0
    ldr x2, [x28, #88]    // mov rdx, [rsp + DL_TMP4]
    adrp x3, j_rpc_pre
    add x3, x3, :lo12:j_rpc_pre
    call mcp_buf_cstr

    ldr x0, [x28, #80]    // mov rdi, [rsp + DL_TMP3]
    mov x1, x8
    ldr x2, [x28, #88]    // mov rdx, [rsp + DL_TMP4]
    add x3, x28, #128    // lea rcx, [rsp + DL_ID_BUF]
    ldr x4, [x28]    // mov r8, [rsp + DL_ID_LEN]
    call mcp_buf_append

    ldr x0, [x28, #80]    // mov rdi, [rsp + DL_TMP3]
    mov x1, x8
    ldr x2, [x28, #88]    // mov rdx, [rsp + DL_TMP4]
    adrp x3, j_img_pre
    add x3, x3, :lo12:j_img_pre
    call mcp_buf_cstr
    mov x24, x8

    mov x0, x22    // png_ptr
    mov x1, x23    // png_len
    ldr x2, [x28, #80]    // mov rdx, [rsp + DL_TMP3]
    add x2, x2, x24    // dst
    ldr x3, [x28, #88]    // mov rcx, [rsp + DL_TMP4]
    sub x3, x3, x24
    sub x3, x3, #64
    call base64_encode
    add x24, x24, x8

    ldr x0, [x28, #80]    // mov rdi, [rsp + DL_TMP3]
    mov x1, x24
    ldr x2, [x28, #88]    // mov rdx, [rsp + DL_TMP4]
    adrp x3, j_img_suf
    add x3, x3, :lo12:j_img_suf
    call mcp_buf_cstr
    mov x24, x8

// Append single terminating '\n'
    ldr x0, [x28, #80]    // mov rdi, [rsp + DL_TMP3]
    mov w14, #10
    strb w14, [x0, x24]
    add x24, x24, #1

// Write single-line response to STDOUT_FD
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28, #80]    // mov rsi, [rsp + DL_TMP3]
    mov x2, x24
    call sys_write_all

// Free Base64 and PNG allocations cleanly
    ldr x0, [x28, #80]    // mov rdi, [rsp + DL_TMP3]
    ldr x1, [x28, #88]    // mov rsi, [rsp + DL_TMP4]
    call mem_free_pages
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    ldr x1, [x28, #72]    // mov rsi, [rsp + DL_TMP2]
    call mem_free_pages
    b mcp_dispatch_line.done

mcp_dispatch_line.shot_free_png_fail:
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    cbz x0, mcp_dispatch_line.shot_failed
    ldr x1, [x28, #72]    // mov rsi, [rsp + DL_TMP2]
    call mem_free_pages
mcp_dispatch_line.shot_failed:
    adrp x3, j_shot_err
    add x3, x3, :lo12:j_shot_err
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 4: assemblium_eval
// ============================================================================
mcp_dispatch_line.tool_eval:
// Navigate only if arguments.url is present and non-empty
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.eval_parse_expr
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    mov x2, x19
    mov w3, #1024    // mov ecx, URL_MAX_LEN
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_dispatch_line.eval_parse_expr

    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

mcp_dispatch_line.eval_parse_expr:
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #135168    // add r13, MCP_EXPR_OFF  ; expr_buf
    ldr x23, [x28, #104]    // mov r14, [rsp + DL_WORK]
    add x23, x23, #167936    // add r14, MCP_RES_OFF  ; res_buf
    str xzr, [x28, #56]    // mov qword [rsp + DL_TMP0], 0  ; res_len = 0
    mov w8, #0    // expr_len = 0

    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_expression
    add x2, x2, :lo12:k_expression
    mov w3, #10
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.eval_run
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    mov x2, x22
    mov w3, #32767    // mov ecx, MCP_EXPR_CAP - 1
    call mcp_parse_string
    cmp x8, #0
    b.pl mcp_dispatch_line.eval_run
    mov w8, #0

mcp_dispatch_line.eval_run:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x22    // code_ptr
    mov x2, x8    // code_len
    mov x3, x23    // out_buf
    mov w4, #28671    // mov r8d, MCP_RES_CAP - 1  ; out_cap
    add x5, x28, #56    // lea r9, [rsp + DL_TMP0]  ; &res_len
    call js_eval
    str x8, [x28, #64]    // mov [rsp + DL_TMP1], rax  ; save eval_rc

// If JS mutated the DOM/styles, re-apply CSS & rebuild layout
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, mcp_dispatch_line.eval_reply
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov x0, x21
    call layout_build
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0

mcp_dispatch_line.eval_reply:
    ldr x8, [x28, #64]    // mov rax, [rsp + DL_TMP1]
    cmp x8, #0
    b.mi mcp_dispatch_line.eval_is_err

// Success
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov x3, x23
    ldr x4, [x28, #56]    // mov r8, [rsp + DL_TMP0]
    call mcp_json_escape
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.eval_is_err:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_err_txt_pre
    add x3, x3, :lo12:j_err_txt_pre
    call mcp_buf_cstr
    mov x3, x23
    ldr x4, [x28, #56]    // mov r8, [rsp + DL_TMP0]
    cbnz x4, mcp_dispatch_line.eval_err_esc
    adrp x3, j_eval_def_err
    add x3, x3, :lo12:j_eval_def_err
    mov w4, #16
mcp_dispatch_line.eval_err_esc:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    call mcp_json_escape
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 5: assemblium_snapshot (optional url)
// ============================================================================
mcp_dispatch_line.tool_snapshot:
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    mov x4, x19
    mov w5, #1024    // mov r9d, URL_MAX_LEN
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.snap_build
    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

mcp_dispatch_line.snap_build:
    // cmp dword [r12 + BS_DOC + DOC_NODE_COUNT], 0
    ldr w14, [x21, #32]
    cbz w14, mcp_dispatch_line.snap_fmt
    mov x0, x21
    call layout_build
mcp_dispatch_line.snap_fmt:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    add x1, x21, #288    // lea rsi, [r12 + BS_LAYOUT]
    call a11y_build
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #196608    // add r13, MCP_CAP_OFF
    mov x0, x22
    mov w1, #0x40000    // mov esi, MCP_CAP_CAP
    call a11y_format_text
    mov w23, w8

    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov x3, x22
    mov x4, x23
    call mcp_json_escape
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 6: assemblium_click (ref or selector)
// ============================================================================
mcp_dispatch_line.tool_click:
    mov x0, x21
    ldr x1, [x28, #32]    // mov rsi, [rsp + DL_ARGS_PTR]
    ldr x2, [x28, #40]    // mov rdx, [rsp + DL_ARGS_LEN]
    ldr x3, [x28, #104]    // mov rcx, [rsp + DL_WORK]
    add x3, x3, #131072    // add rcx, MCP_URL_OFF
    call mcp_resolve_target
    cmp w8, #0
    b.mi mcp_dispatch_line.notfound_err
    mov w23, w8    // target node_idx

// Inspect target node tag
    ldr x8, [x21, #24]    // mov rax, [r12 + BS_DOC + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x16, x8, x3    // mov ebx, [rax + rcx + NODE_TAG_ID]
    ldr w19, [x16, #4]

    cmp w19, #39    // cmp ebx, TAG_INPUT
    b.eq mcp_dispatch_line.clk_input
    cmp w19, #53    // cmp ebx, TAG_TEXTAREA
    b.eq mcp_dispatch_line.clk_focus
    cmp w19, #52    // cmp ebx, TAG_SELECT
    b.eq mcp_dispatch_line.clk_focus
    cmp w19, #21    // cmp ebx, TAG_A
    b.eq mcp_dispatch_line.clk_link
    cmp w19, #40    // cmp ebx, TAG_BUTTON
    b.eq mcp_dispatch_line.clk_button
// Generic clickable element
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call js_trigger_click
    b mcp_dispatch_line.clk_finish

mcp_dispatch_line.clk_input:
// Check type attribute for checkbox / radio / submit / button
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    adrp x2, a_type
    add x2, x2, :lo12:a_type
    mov w3, #4
    add x4, x28, #56    // lea r8, [rsp + DL_TMP0]
    add x5, x28, #64    // lea r9, [rsp + DL_TMP1]
    call dom_get_attr
    cbz w8, mcp_dispatch_line.clk_focus
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_checkbox
    add x2, x2, :lo12:v_checkbox
    mov w3, #8
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.clk_toggle
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_radio
    add x2, x2, :lo12:v_radio
    mov w3, #5
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.clk_toggle
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_submit
    add x2, x2, :lo12:v_submit
    mov w3, #6
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.clk_button
    ldr x0, [x28, #56]    // mov rdi, [rsp + DL_TMP0]
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_button
    add x2, x2, :lo12:v_button
    mov w3, #6
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.clk_button
    b mcp_dispatch_line.clk_focus

mcp_dispatch_line.clk_toggle:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call mcp_toggle_checked
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call js_trigger_click
    b mcp_dispatch_line.clk_finish

mcp_dispatch_line.clk_focus:
    str w23, [x21, #1588]    // mov [r12 + BS_FOCUSED_NODE], r14d
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call js_trigger_click
    b mcp_dispatch_line.clk_finish

mcp_dispatch_line.clk_button:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call js_trigger_click
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbnz w14, mcp_dispatch_line.clk_finish
    mov x0, x21
    mov w1, w23
    call browser_submit_form
    b mcp_dispatch_line.clk_finish

mcp_dispatch_line.clk_link:
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    call js_trigger_click
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbnz w14, mcp_dispatch_line.clk_finish
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    adrp x2, a_href
    add x2, x2, :lo12:a_href
    mov w3, #4
    add x4, x28, #56    // lea r8, [rsp + DL_TMP0]
    add x5, x28, #64    // lea r9, [rsp + DL_TMP1]
    call dom_get_attr
    cbz w8, mcp_dispatch_line.clk_finish
    // cmp qword [rsp + DL_TMP1], 0
    ldr x14, [x28, #64]
    cbz x14, mcp_dispatch_line.clk_finish
    ldr x8, [x28, #56]    // mov rax, [rsp + DL_TMP0]
    ldrb w14, [x8]
    cmp w14, #35
    b.eq mcp_dispatch_line.clk_finish
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    add x0, x21, #496    // lea rdi, [r12 + BS_CUR_URL]
    ldr x1, [x28, #56]    // mov rsi, [rsp + DL_TMP0]
    ldr x2, [x28, #64]    // mov rdx, [rsp + DL_TMP1]
    mov x3, x19
    mov w4, #1024    // mov r8d, URL_MAX_LEN
    call url_resolve
    cmp x8, #0
    b.le mcp_dispatch_line.clk_finish
    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate

mcp_dispatch_line.clk_finish:
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, mcp_dispatch_line.clk_relayout
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
mcp_dispatch_line.clk_relayout:
    mov x0, x21
    call layout_build
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    add x1, x21, #288    // lea rsi, [r12 + BS_LAYOUT]
    call a11y_build
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #196608    // add r13, MCP_CAP_OFF
    mov x0, x22
    mov w1, #0x40000    // mov esi, MCP_CAP_CAP
    call a11y_format_text
    mov w23, w8

// Emit "Title: ...\nURL: ...\n\n<snapshot>"
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_title
    add x3, x3, :lo12:hdr_title
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr x3, [x21, #56]    // mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x21, #64]    // mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call mcp_json_escape
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_url
    add x3, x3, :lo12:hdr_url
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    add x3, x21, #1672    // lea rcx, [r12 + BS_URL_BUF]
    ldr w4, [x21, #1596]    // mov r8d, [r12 + BS_URL_LEN]
    call mcp_json_escape
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_nl2
    add x3, x3, :lo12:hdr_nl2
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov x3, x22
    mov x4, x23
    call mcp_json_escape
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 7: assemblium_type (ref or selector, text, optional submit)
// ============================================================================
mcp_dispatch_line.tool_type:
    mov x0, x21
    ldr x1, [x28, #32]    // mov rsi, [rsp + DL_ARGS_PTR]
    ldr x2, [x28, #40]    // mov rdx, [rsp + DL_ARGS_LEN]
    ldr x3, [x28, #104]    // mov rcx, [rsp + DL_WORK]
    add x3, x3, #131072    // add rcx, MCP_URL_OFF
    call mcp_resolve_target
    cmp w8, #0
    b.pl mcp_dispatch_line.type_have_node
    ldr w8, [x21, #1588]    // mov eax, [r12 + BS_FOCUSED_NODE]
    cmp w8, #0
    b.mi mcp_dispatch_line.notfound_err
mcp_dispatch_line.type_have_node:
    mov w23, w8    // target node_idx

// Parse text -> MCP_EXPR_OFF
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #135168    // add r13, MCP_EXPR_OFF
    strb wzr, [x22]
    mov w19, #0    // text_len = 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    mov x4, x22
    mov w5, #251
    call mcp_arg_str
    cmp x8, #0
    b.mi mcp_dispatch_line.type_write
    mov x19, x8

mcp_dispatch_line.type_write:
// Ensure NODE_INPUT_BUF is allocated (256 bytes in DOC_ARENA)
    ldr x8, [x21, #24]    // mov rax, [r12 + BS_DOC + DOC_NODES_PTR]
    sxtw x3, w23
    lsl x3, x3, #7
    add x2, x8, x3
    ldr x0, [x2, #108]    // mov rdi, [rdx + NODE_INPUT_BUF]
    cbnz x0, mcp_dispatch_line.type_copy
    str x2, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21    // lea rdi, [r12 + BS_DOC + DOC_ARENA]
    mov w1, #256
    call arena_alloc
    add x28, x28, #8
    ldr x2, [x28], #8
    cbz x8, mcp_dispatch_line.notfound_err
    str x8, [x2, #108]    // mov [rdx + NODE_INPUT_BUF], rax
    mov x0, x8
mcp_dispatch_line.type_copy:
    cmp x19, #250
    b.ls mcp_dispatch_line.type_len_ok
    mov w19, #250
mcp_dispatch_line.type_len_ok:
    stp x0, x2, [x28, #-16]!
    mov x1, x22
    mov x2, x19
    call mem_copy
    ldp x0, x2, [x28], #16
    strb wzr, [x0, x19]
    str w19, [x2, #116]    // mov [rdx + NODE_INPUT_LEN], ebx
    str w23, [x21, #1588]    // mov [r12 + BS_FOCUSED_NODE], r14d

// Sync "value" attribute so JS/a11y see typed text
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, w23
    adrp x2, a_value
    add x2, x2, :lo12:a_value
    mov w3, #5
    mov x4, x22
    mov x5, x19
    call dom_set_attr

// Dispatch oninput / onchange handlers & DOM events
    mov x0, x21
    mov w1, w23
    ldr x2, [x28, #104]    // mov rdx, [rsp + DL_WORK]
    add x2, x2, #167936    // add rdx, MCP_RES_OFF
    call mcp_fire_input_events

// Check optional "submit": true
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_submit
    add x2, x2, :lo12:k_submit
    mov w3, #6
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.type_finish
    ldr x3, [x28, #32]    // mov rcx, [rsp + DL_ARGS_PTR]
    ldrb w14, [x3, x8]
    cmp w14, #116
    b.ne mcp_dispatch_line.type_finish
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov w1, #258    // mov esi, UIKEY_ENTER
    mov w2, #1
    call js_dispatch_key
    mov x0, x21
    mov w1, w23
    call browser_submit_form

mcp_dispatch_line.type_finish:
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, mcp_dispatch_line.type_relayout
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0
mcp_dispatch_line.type_relayout:
    mov x0, x21
    call layout_build

    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_typed_ok
    add x3, x3, :lo12:s_typed_ok
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, hdr_url
    add x3, x3, :lo12:hdr_url
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    add x3, x21, #1672    // lea rcx, [r12 + BS_URL_BUF]
    ldr w4, [x21, #1596]    // mov r8d, [r12 + BS_URL_LEN]
    call mcp_json_escape
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 8: assemblium_scroll (delta_y or direction: down|up|top|bottom)
// ============================================================================
mcp_dispatch_line.tool_scroll:
// Compute max_scroll = max(0, LAY_CONTENT_H - FB_HEIGHT)
    ldr w22, [x21, #320]    // mov r13d, [r12 + BS_LAYOUT + LAY_CONTENT_H]
    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub w22, w22, w8
    cmp w22, #0
    b.pl mcp_dispatch_line.scr_max_ok
    mov w22, #0
mcp_dispatch_line.scr_max_ok:
    ldr w23, [x21, #1584]    // mov r14d, [r12 + BS_SCROLL_Y]

// Check optional delta_y
    str xzr, [x28, #56]    // mov qword [rsp + DL_TMP0], 0  ; has_delta = 0
    str xzr, [x28, #96]    // mov qword [rsp + DL_I64], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_delta_y
    add x2, x2, :lo12:k_delta_y
    mov w3, #7
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.scr_chk_dir
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + DL_I64]
    call dec_to_i64
    cbz x8, mcp_dispatch_line.scr_chk_dir
    mov x14, #1    // mov qword [rsp + DL_TMP0], 1
    str x14, [x28, #56]

mcp_dispatch_line.scr_chk_dir:
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_direction
    add x2, x2, :lo12:k_direction
    mov w3, #9
    mov x4, x19
    mov w5, #32
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.scr_apply_delta
    str x8, [x28, #64]    // mov [rsp + DL_TMP1], rax  ; dir_len

    mov x0, x19
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_top
    add x2, x2, :lo12:v_top
    mov w3, #3
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.scr_top

    mov x0, x19
    ldr x1, [x28, #64]    // mov rsi, [rsp + DL_TMP1]
    adrp x2, v_bottom
    add x2, x2, :lo12:v_bottom
    mov w3, #6
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.scr_bottom

    ldr w8, [x21, #276]    // mov eax, [r12 + BS_FB + FB_HEIGHT]
    sub w8, w8, #80
    cmp w8, #200
    b.ge mcp_dispatch_line.scr_step_ok
    mov w8, #400
mcp_dispatch_line.scr_step_ok:
    // cmp qword [rsp + DL_TMP0], 0
    ldr x14, [x28, #56]
    cbz x14, mcp_dispatch_line.scr_dir_du
    ldr w8, [x28, #96]    // mov eax, [rsp + DL_I64]
mcp_dispatch_line.scr_dir_du:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x19
    ldr x1, [x28, #80]    // mov rsi, [rsp + DL_TMP1 + 16]
    adrp x2, v_up
    add x2, x2, :lo12:v_up
    mov w3, #2
    call str_eq_ci
    add x28, x28, #8
    ldr x3, [x28], #8
    cbnz w8, mcp_dispatch_line.scr_sub
    add w23, w23, w3
    b mcp_dispatch_line.scr_clamp
mcp_dispatch_line.scr_sub:
    sub w23, w23, w3
    b mcp_dispatch_line.scr_clamp
mcp_dispatch_line.scr_top:
    mov w23, #0
    b mcp_dispatch_line.scr_clamp
mcp_dispatch_line.scr_bottom:
    mov w23, w22
    b mcp_dispatch_line.scr_clamp

mcp_dispatch_line.scr_apply_delta:
    ldr w15, [x28, #96]    // add r14d, [rsp + DL_I64]
    add w23, w23, w15

mcp_dispatch_line.scr_clamp:
    cmp w23, #0
    b.pl mcp_dispatch_line.scr_lo_ok
    mov w23, #0
mcp_dispatch_line.scr_lo_ok:
    cmp w23, w22
    b.le mcp_dispatch_line.scr_hi_ok
    mov w23, w22
mcp_dispatch_line.scr_hi_ok:
    str w23, [x21, #1584]    // mov [r12 + BS_SCROLL_Y], r14d

    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_scr_p1
    add x3, x3, :lo12:s_scr_p1
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    mov w3, w23
    call mcp_buf_u64
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_scr_p2
    add x3, x3, :lo12:s_scr_p2
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr w3, [x21, #320]    // mov ecx, [r12 + BS_LAYOUT + LAY_CONTENT_H]
    call mcp_buf_u64
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_scr_p3
    add x3, x3, :lo12:s_scr_p3
    call mcp_buf_cstr
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 9: assemblium_wait (selector, text, timeout_ms)
// ============================================================================
mcp_dispatch_line.tool_wait:
// Parse optional selector -> MCP_URL_OFF (len in DL_TMP0)
    str xzr, [x28, #56]    // mov qword [rsp + DL_TMP0], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_selector
    add x2, x2, :lo12:k_selector
    mov w3, #8
    ldr x4, [x28, #104]    // mov r8, [rsp + DL_WORK]
    add x4, x4, #131072    // add r8, MCP_URL_OFF
    mov w5, #1024
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.wait_parse_txt
    str x8, [x28, #56]    // mov [rsp + DL_TMP0], rax

mcp_dispatch_line.wait_parse_txt:
// Parse optional text -> MCP_EXPR_OFF (len in DL_TMP1)
    str xzr, [x28, #64]    // mov qword [rsp + DL_TMP1], 0
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_text
    add x2, x2, :lo12:k_text
    mov w3, #4
    ldr x4, [x28, #104]    // mov r8, [rsp + DL_WORK]
    add x4, x4, #135168    // add r8, MCP_EXPR_OFF
    mov w5, #1024
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.wait_parse_to
    str x8, [x28, #64]    // mov [rsp + DL_TMP1], rax

mcp_dispatch_line.wait_parse_to:
// Optional timeout_ms (default 2000, max 30000) -> DL_TMP2
    mov x14, #2000    // mov qword [rsp + DL_TMP2], 2000
    str x14, [x28, #72]
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_timeout_ms
    add x2, x2, :lo12:k_timeout_ms
    mov w3, #10
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_dispatch_line.wait_start
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    add x0, x0, x8
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    sub x1, x1, x8
    add x2, x28, #96    // lea rdx, [rsp + DL_I64]
    call dec_to_i64
    cbz x8, mcp_dispatch_line.wait_start
    ldr x8, [x28, #96]    // mov rax, [rsp + DL_I64]
    cmp x8, #0
    b.mi mcp_dispatch_line.wait_start
    mov x13, #30000
    cmp x8, x13
    b.le mcp_dispatch_line.wait_set_to
    mov w8, #30000
mcp_dispatch_line.wait_set_to:
    str x8, [x28, #72]    // mov [rsp + DL_TMP2], rax

mcp_dispatch_line.wait_start:
    call sys_now_us
    str x8, [x28, #80]    // mov [rsp + DL_TMP3], rax  ; start_us

mcp_dispatch_line.wait_loop:
// Check selector condition if provided
    // cmp qword [rsp + DL_TMP0], 0
    ldr x14, [x28, #56]
    cbz x14, mcp_dispatch_line.wait_chk_txt
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    ldr x1, [x28, #104]    // mov rsi, [rsp + DL_WORK]
    add x1, x1, #131072    // add rsi, MCP_URL_OFF
    ldr x2, [x28, #56]    // mov rdx, [rsp + DL_TMP0]
    call dom_query_selector
    cmp x8, #0
    b.mi mcp_dispatch_line.wait_not_met

mcp_dispatch_line.wait_chk_txt:
    // cmp qword [rsp + DL_TMP1], 0
    ldr x14, [x28, #64]
    cbz x14, mcp_dispatch_line.wait_met
    ldr x22, [x28, #104]    // mov r13, [rsp + DL_WORK]
    add x22, x22, #196608    // add r13, MCP_CAP_OFF
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    ldr w1, [x21, #68]    // mov esi, [r12 + BS_DOC + DOC_BODY_NODE]
    cmp w1, #0
    b.pl mcp_dispatch_line.wait_gt
    mov w1, #0
mcp_dispatch_line.wait_gt:
    mov x2, x22
    mov w3, #0x40000    // mov ecx, MCP_CAP_CAP
    call dom_get_text_content
    mov x0, x22
    mov x1, x8
    ldr x2, [x28, #104]    // mov rdx, [rsp + DL_WORK]
    add x2, x2, #135168    // add rdx, MCP_EXPR_OFF
    ldr x3, [x28, #64]    // mov rcx, [rsp + DL_TMP1]
    call str_find_substr
    cmp x8, #0
    b.mi mcp_dispatch_line.wait_not_met

mcp_dispatch_line.wait_met:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_wait_ok
    add x3, x3, :lo12:s_wait_ok
    call mcp_buf_cstr
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.wait_not_met:
    call sys_now_us
    mov x22, x8    // now_us
    ldr x15, [x28, #80]    // sub rax, [rsp + DL_TMP3]
    sub x8, x8, x15
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3    // elapsed_ms
    msub x2, x12, x3, x8
    mov x8, x12
    ldr x15, [x28, #72]    // cmp rax, [rsp + DL_TMP2]
    cmp x8, x15
    b.hs mcp_dispatch_line.wait_timeout

// Tick JS timers
    mov x8, x22
    mov w2, #0
    mov w3, #1000
    udiv x12, x8, x3    // now_ms
    msub x2, x12, x3, x8
    mov x8, x12
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    mov x1, x8
    call js_tick_timers
    // cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x21, #132]
    cbz w14, mcp_dispatch_line.wait_sleep
    mov x0, x21    // lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov x0, x21
    call layout_build
    str wzr, [x21, #132]    // mov dword [r12 + BS_DOC + DOC_DIRTY], 0

mcp_dispatch_line.wait_sleep:
// Sleep 15 ms via sys_nanosleep
    sub x28, x28, #16
    str xzr, [x28]
    movz x14, #0xe1c0
    movk x14, #0xe4, lsl #16
    str x14, [x28, #8]
    mov x0, x28
    mov w1, #0
    call sys_nanosleep
    add x28, x28, #16
    b mcp_dispatch_line.wait_loop

mcp_dispatch_line.wait_timeout:
    adrp x3, j_wait_err
    add x3, x3, :lo12:j_wait_err
    b mcp_dispatch_line.append_and_send

// ============================================================================
// Tool 10: assemblium_navigate (url OR action: back|forward)
// ============================================================================
mcp_dispatch_line.tool_navigate:
    ldr x19, [x28, #104]    // mov rbx, [rsp + DL_WORK]
    add x19, x19, #131072    // add rbx, MCP_URL_OFF

// Check optional "action": "back" | "forward"
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_action
    add x2, x2, :lo12:k_action
    mov w3, #6
    mov x4, x19
    mov w5, #32
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.nav_url
    mov x23, x8

    mov x0, x19
    mov x1, x23
    adrp x2, v_back
    add x2, x2, :lo12:v_back
    mov w3, #4
    call str_eq_ci
    cbnz w8, mcp_dispatch_line.nav_back

    mov x0, x19
    mov x1, x23
    adrp x2, v_forward
    add x2, x2, :lo12:v_forward
    mov w3, #7
    call str_eq_ci
    cbz w8, mcp_dispatch_line.nav_url
    mov w22, #1    // delta = +1
    b mcp_dispatch_line.nav_hist
mcp_dispatch_line.nav_back:
    mov w22, #-1    // delta = -1
mcp_dispatch_line.nav_hist:
    ldr x8, [x21, #1664]    // mov rax, [r12 + BS_HIST_BUF]
    cbz x8, mcp_dispatch_line.hist_err
    ldr w3, [x21, #1656]    // mov ecx, [r12 + BS_HIST_POS]
    add w3, w3, w22
    cmp w3, #0
    b.mi mcp_dispatch_line.hist_err
    ldr w15, [x21, #1660]    // cmp ecx, [r12 + BS_HIST_COUNT]
    cmp w3, w15
    b.ge mcp_dispatch_line.hist_err
    str x3, [x28, #56]    // mov [rsp + DL_TMP0], rcx  ; new_pos
    ldr w2, [x21, #1660]    // mov edx, [r12 + BS_HIST_COUNT]
    str x2, [x28, #64]    // mov [rsp + DL_TMP1], rdx  ; saved_count
    str x8, [x28, #72]    // mov [rsp + DL_TMP2], rax  ; saved_hist_buf

// Copy target history URL to url_buf
    lsl x3, x3, #10    // imul rcx, URL_MAX_LEN
    add x8, x8, x3
    mov x0, x8
    str x8, [x28, #-8]!
    sub x28, x28, #8
    call str_len
    add x28, x28, #8
    ldr x1, [x28], #8
    mov x23, x8    // url_len
    mov x0, x19
    mov x2, x23
    call mem_copy
    strb wzr, [x19, x23]

// Navigate without clobbering history stack (temporarily hide BS_HIST_BUF)
    str xzr, [x21, #1664]    // mov qword [r12 + BS_HIST_BUF], 0
    mov x0, x21
    mov x1, x19
    mov x2, x23
    call browser_navigate
    ldr x3, [x28, #72]    // mov rcx, [rsp + DL_TMP2]
    str x3, [x21, #1664]    // mov [r12 + BS_HIST_BUF], rcx
    ldr w3, [x28, #56]    // mov ecx, [rsp + DL_TMP0]
    str w3, [x21, #1656]    // mov [r12 + BS_HIST_POS], ecx
    ldr w3, [x28, #64]    // mov ecx, [rsp + DL_TMP1]
    str w3, [x21, #1660]    // mov [r12 + BS_HIST_COUNT], ecx
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed
    b mcp_dispatch_line.nav_ok

mcp_dispatch_line.nav_url:
    ldr x0, [x28, #32]    // mov rdi, [rsp + DL_ARGS_PTR]
    ldr x1, [x28, #40]    // mov rsi, [rsp + DL_ARGS_LEN]
    adrp x2, k_url
    add x2, x2, :lo12:k_url
    mov w3, #3
    mov x4, x19
    mov w5, #1024    // mov r9d, URL_MAX_LEN
    call mcp_arg_str
    cmp x8, #0
    b.le mcp_dispatch_line.fetch_failed
    mov x0, x21
    mov x1, x19
    mov x2, x8
    call browser_navigate
    cmp x8, #0
    b.mi mcp_dispatch_line.fetch_failed

mcp_dispatch_line.nav_ok:
    mov x0, x21
    call layout_build

// Return JSON text {"url":"...","title":"...","status":200}
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, j_txt_pre
    add x3, x3, :lo12:j_txt_pre
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_nav_p1
    add x3, x3, :lo12:s_nav_p1
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    add x3, x21, #1672    // lea rcx, [r12 + BS_URL_BUF]
    ldr w4, [x21, #1596]    // mov r8d, [r12 + BS_URL_LEN]
    call mcp_json_escape
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_nav_p2
    add x3, x3, :lo12:s_nav_p2
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr x3, [x21, #56]    // mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    ldr w4, [x21, #64]    // mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call mcp_json_escape
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_nav_p3
    add x3, x3, :lo12:s_nav_p3
    call mcp_buf_cstr
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    ldr w3, [x21, #1612]    // mov ecx, [r12 + BS_HTTP_STATUS]
    call mcp_buf_u64
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x8
    movz w2, #0x9, lsl #16    // mov edx, MCP_TX_CAP
    adrp x3, s_nav_p4
    add x3, x3, :lo12:s_nav_p4
    call mcp_buf_cstr
    mov x24, x8
    adrp x3, j_txt_suf
    add x3, x3, :lo12:j_txt_suf
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.notfound_err:
    adrp x3, j_notfound_err
    add x3, x3, :lo12:j_notfound_err
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.hist_err:
    adrp x3, j_hist_err
    add x3, x3, :lo12:j_hist_err
    b mcp_dispatch_line.append_and_send

mcp_dispatch_line.append_and_send:
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov x1, x24
    movn w2, #0xfff7, lsl #16    // mov edx, MCP_TX_CAP - 1  ; leave 1 byte for '\n'
    call mcp_buf_cstr
    mov x24, x8
    ldr x0, [x28, #48]    // mov rdi, [rsp + DL_TX_BUF]
    mov w14, #10    // terminating '\n'
    strb w14, [x0, x24]
    add x24, x24, #1
    mov w0, #1    // mov edi, STDOUT_FD
    ldr x1, [x28, #48]    // mov rsi, [rsp + DL_TX_BUF]
    mov x2, x24
    call sys_write_all

mcp_dispatch_line.done:
    add x28, x28, #384    // add rsp, DL_FRAME
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// 4. Public Entry Point: mcp_serve_loop(rdi=state_ptr) -> rax = 0 on clean EOF
// ============================================================================
mcp_serve_loop:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8    // 6 pushes + ret = 56B -> +8 = 64B (16B aligned)

    mov x21, x0    // r12 = state_ptr

    mov w0, #0x100000    // mov edi, MCP_WORK_SIZE
    call mem_alloc_pages
    cbz x8, mcp_serve_loop.oom
    mov x22, x8    // r13 = work_ptr (rx_buf at offset 0)
    mov w23, #0    // r14 = rx_len (unread bytes in rx_buf)

mcp_serve_loop.scan_nl:
// Scan rx_buf[0 .. r14-1] for '\n'
    mov w19, #0
mcp_serve_loop.nl_loop:
    cmp x19, x23
    b.hs mcp_serve_loop.need_read
    ldrb w14, [x22, x19]
    cmp w14, #10
    b.eq mcp_serve_loop.found_nl
    add x19, x19, #1
    b mcp_serve_loop.nl_loop

mcp_serve_loop.found_nl:
// Extract line [0 .. rbx-1], stripping optional trailing '\r'
    mov x24, x19    // line_len
    cbz x24, mcp_serve_loop.copy_line
    add x16, x22, x24
    ldrb w14, [x16, #-1]
    cmp w14, #13
    b.ne mcp_serve_loop.copy_line
    sub x24, x24, #1

mcp_serve_loop.copy_line:
    add x20, x22, #65536    // lea rbp, [r13 + MCP_LINE_OFF]
    cbz x24, mcp_serve_loop.nul_line
    mov x0, x20
    mov x1, x22
    mov x2, x24
    call mem_copy
mcp_serve_loop.nul_line:
    strb wzr, [x20, x24]

// Shift remaining unread bytes down to rx_buf[0] (dst < src -> forward rep movsb is overlap-safe)
    add x3, x19, #1    // consumed bytes (including '\n')
    mov x8, x23
    sub x8, x8, x3    // rem = rx_len - (rbx + 1)
    mov x23, x8
    cbz x8, mcp_serve_loop.dispatch
    mov x0, x22
    add x1, x22, x3
    mov x3, x8
    bl __rep_movsb

mcp_serve_loop.dispatch:
    cbz x24, mcp_serve_loop.scan_nl
    mov x0, x21    // state_ptr
    mov x1, x22    // work_ptr
    mov x2, x20    // line_ptr
    mov x3, x24    // line_len
    call mcp_dispatch_line
    b mcp_serve_loop.scan_nl

mcp_serve_loop.need_read:
// If line filled 64 KB without a newline, discard overflow and continue
    mov x13, #65535    // cmp r14, MCP_RX_CAP - 1
    cmp x23, x13
    b.lo mcp_serve_loop.do_read
    mov w23, #0

mcp_serve_loop.do_read:
    mov w0, #0    // mov edi, STDIN_FD
    add x1, x22, x23
    mov w2, #65535    // mov rdx, MCP_RX_CAP - 1
    sub x2, x2, x23
    call sys_read
    cmn x8, #4
    b.eq mcp_serve_loop.do_read
    cmp x8, #0
    b.mi mcp_serve_loop.eof_cleanup
    b.eq mcp_serve_loop.eof_flush
    add x23, x23, x8
    b mcp_serve_loop.scan_nl

mcp_serve_loop.eof_flush:
// Process any trailing unterminated line before clean EOF exit
    cbz x23, mcp_serve_loop.eof_cleanup
    mov x24, x23
    add x16, x22, x24
    ldrb w14, [x16, #-1]
    cmp w14, #13
    b.ne mcp_serve_loop.eof_copy
    sub x24, x24, #1
mcp_serve_loop.eof_copy:
    cbz x24, mcp_serve_loop.eof_cleanup
    add x20, x22, #65536    // lea rbp, [r13 + MCP_LINE_OFF]
    mov x0, x20
    mov x1, x22
    mov x2, x24
    call mem_copy
    strb wzr, [x20, x24]
    mov x0, x21
    mov x1, x22
    mov x2, x20
    mov x3, x24
    call mcp_dispatch_line

mcp_serve_loop.eof_cleanup:
    mov x0, x22
    mov w1, #0x100000    // mov rsi, MCP_WORK_SIZE
    call mem_free_pages
    mov w8, #0
    b mcp_serve_loop.ret

mcp_serve_loop.oom:
    mov x8, #-1
mcp_serve_loop.ret:
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// 5. Stateful Agent Helpers (arg parser, ref/selector lookup, checkbox, events)
// ============================================================================

// mcp_arg_str(rdi=args, rsi=alen, rdx=key, ecx=klen, r8=dst, r9d=cap) -> rax=len or -1
mcp_arg_str:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0
    mov x21, x1
    mov x22, x4
    mov w23, w5
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_arg_str.fail
    add x0, x19, x8
    mov x1, x21
    sub x1, x1, x8
    mov x2, x22
    mov w3, w23
    call mcp_parse_string
    b mcp_arg_str.ret
mcp_arg_str.fail:
    mov x8, #-1
mcp_arg_str.ret:
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// mcp_resolve_target(rdi=state_ptr, rsi=args_ptr, rdx=args_len, rcx=tmp_buf) -> eax=node_idx or -1
mcp_resolve_target:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #24    // [0]=ref_i64, [8]=out_node_idx
    mov x19, x0    // state_ptr
    mov x21, x1    // args_ptr
    mov x22, x2    // args_len
    mov x23, x3    // tmp_buf

// 1. Try "ref" (string "e3"/"3" OR integer 3)
    mov x0, x21
    mov x1, x22
    adrp x2, k_ref
    add x2, x2, :lo12:k_ref
    mov w3, #3
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_resolve_target.try_sel
    ldrb w14, [x21, x8]
    cmp w14, #34
    b.ne mcp_resolve_target.ref_num
    add x0, x21, x8
    mov x1, x22
    sub x1, x1, x8
    mov x2, x23
    mov w3, #64
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_resolve_target.try_sel
    mov x0, x23
    mov x1, x8
    ldrb w3, [x0]
    and w14, w3, #0xff
    cmp w14, #101
    b.eq mcp_resolve_target.skip_e
    and w14, w3, #0xff
    cmp w14, #69
    b.ne mcp_resolve_target.parse_ref_str
mcp_resolve_target.skip_e:
    add x0, x0, #1
    sub x1, x1, #1
mcp_resolve_target.parse_ref_str:
    mov x2, x28
    call dec_to_i64
    cbz x8, mcp_resolve_target.try_sel
    b mcp_resolve_target.do_lookup
mcp_resolve_target.ref_num:
    add x0, x21, x8
    mov x1, x22
    sub x1, x1, x8
    mov x2, x28
    call dec_to_i64
    cbz x8, mcp_resolve_target.try_sel
mcp_resolve_target.do_lookup:
    ldr w0, [x28]
    add x1, x28, #8
    mov w2, #0
    call a11y_lookup_ref
    cbnz w8, mcp_resolve_target.ret_node
// Rebuild a11y table once in case snapshot wasn't called yet
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x19, #288    // lea rsi, [rbx + BS_LAYOUT]
    call a11y_build
    ldr w0, [x28]
    add x1, x28, #8
    mov w2, #0
    call a11y_lookup_ref
    cbz w8, mcp_resolve_target.try_sel
mcp_resolve_target.ret_node:
    ldr w8, [x28, #8]
    b mcp_resolve_target.done

mcp_resolve_target.try_sel:
    mov x0, x21
    mov x1, x22
    adrp x2, k_selector
    add x2, x2, :lo12:k_selector
    mov w3, #8
    call mcp_find_key
    cmp x8, #0
    b.mi mcp_resolve_target.not_found
    add x0, x21, x8
    mov x1, x22
    sub x1, x1, x8
    mov x2, x23
    mov w3, #1024
    call mcp_parse_string
    cmp x8, #0
    b.le mcp_resolve_target.not_found
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x23
    mov x2, x8
    call dom_query_selector
    b mcp_resolve_target.done

mcp_resolve_target.not_found:
    mov w8, #-1
mcp_resolve_target.done:
    add x28, x28, #24
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// mcp_toggle_checked(rdi=doc_ptr, esi=node_idx)
// Unlinks "checked" attribute if present, else adds checked="true".
mcp_toggle_checked:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    sub x28, x28, #8
    mov x19, x0    // doc
    mov w21, w1    // node_idx
    ldr x8, [x19, #24]    // mov rax, [rbx + DOC_NODES_PTR]
    sxtw x3, w21
    lsl x3, x3, #7
    add x22, x8, x3    // lea r13, [rax + rcx + NODE_FIRST_ATTR]  ; prev_ptr = &node->first_attr
    add x22, x22, #40
mcp_toggle_checked.lp:
    ldr w23, [x22]
    cmp w23, #0
    b.mi mcp_toggle_checked.add_checked
    ldr x8, [x19, #40]    // mov rax, [rbx + DOC_ATTRS_PTR]
    sxtw x3, w23
    lsl x3, x3, #5
    add x8, x8, x3
    str x8, [x28, #-8]!
    ldr x0, [x8]    // mov rdi, [rax + ATTR_NAME_PTR]
    ldr w1, [x8, #8]    // mov esi, [rax + ATTR_NAME_LEN]
    adrp x2, a_checked
    add x2, x2, :lo12:a_checked
    mov w3, #7
    call str_eq_ci
    ldr x3, [x28], #8
    cbnz w8, mcp_toggle_checked.unlink
    add x22, x3, #12    // lea r13, [rcx + ATTR_NEXT]
    b mcp_toggle_checked.lp
mcp_toggle_checked.unlink:
    ldr w8, [x3, #12]    // mov eax, [rcx + ATTR_NEXT]
    str w8, [x22]
    b mcp_toggle_checked.done
mcp_toggle_checked.add_checked:
    mov x0, x19
    mov w1, w21
    adrp x2, a_checked
    add x2, x2, :lo12:a_checked
    mov w3, #7
    adrp x4, a_checked
    add x4, x4, :lo12:a_checked
    mov w5, #7
    call dom_set_attr
mcp_toggle_checked.done:
    add x28, x28, #8
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// mcp_fire_input_events(rdi=state_ptr, esi=node_idx, rdx=scratch_buf)
// Evaluates oninput/onchange attributes and dispatches input/change DOM events.
mcp_fire_input_events:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // [0]=vp, [8]=vl
    mov x19, x0    // state
    mov w21, w1    // node_idx
    mov x22, x2    // scratch_buf

// 1. Inline oninput attribute
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    adrp x2, a_oninput
    add x2, x2, :lo12:a_oninput
    mov w3, #7
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, mcp_fire_input_events.chk_onchange
    ldr x14, [x28, #8]
    cbz x14, mcp_fire_input_events.chk_onchange
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval

mcp_fire_input_events.chk_onchange:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    adrp x2, a_onchange
    add x2, x2, :lo12:a_onchange
    mov w3, #8
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, mcp_fire_input_events.chk_id_ev
    ldr x14, [x28, #8]
    cbz x14, mcp_fire_input_events.chk_id_ev
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr x1, [x28]
    ldr x2, [x28, #8]
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval

mcp_fire_input_events.chk_id_ev:
// 2. If element has an id, dispatch standard input + change Events via JS
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov w1, w21
    adrp x2, a_id
    add x2, x2, :lo12:a_id
    mov w3, #2
    mov x4, x28
    add x5, x28, #8
    call dom_get_attr
    cbz w8, mcp_fire_input_events.done
    ldr x14, [x28, #8]
    cbz x14, mcp_fire_input_events.done
    mov x0, x22
    mov w1, #0
    mov w2, #512
    adrp x3, js_ev_pre
    add x3, x3, :lo12:js_ev_pre
    call mcp_buf_cstr
    mov x0, x22
    mov x1, x8
    mov w2, #512
    ldr x3, [x28]
    ldr x4, [x28, #8]
    call mcp_json_escape
    mov x0, x22
    mov x1, x8
    mov w2, #512
    adrp x3, js_ev_suf
    add x3, x3, :lo12:js_ev_suf
    call mcp_buf_cstr
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    mov x1, x22
    mov x2, x8
    mov w3, #0
    mov w4, #0
    mov w5, #0
    call js_eval

mcp_fire_input_events.done:
    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

