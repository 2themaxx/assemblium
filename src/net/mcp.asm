; src/net/mcp.asm - Pure x86-64 Model Context Protocol (MCP) Server over stdio (--mcp)
; Zero C, zero libc, zero external libraries. Newline-delimited JSON-RPC 2.0.

%include "syscall.inc"
%include "abi.inc"

; 1 MB demand-paged workspace layout (allocated once in mcp_serve_loop, freed on EOF)
%define MCP_WORK_SIZE       1048576
%define MCP_RX_OFF          0           ; 64 KB stdin read buffer
%define MCP_RX_CAP          65536
%define MCP_LINE_OFF        65536       ; 64 KB extracted single request line
%define MCP_LINE_CAP        65536
%define MCP_URL_OFF         131072      ; 4 KB decoded URL buffer
%define MCP_URL_CAP         4096
%define MCP_EXPR_OFF        135168      ; 32 KB decoded JS expression buffer
%define MCP_EXPR_CAP        32768
%define MCP_RES_OFF         167936      ; 28 KB JS eval output buffer
%define MCP_RES_CAP         28672
%define MCP_CAP_OFF         196608      ; 256 KB memfd capture buffer (markdown / links)
%define MCP_CAP_CAP         262144
%define MCP_TX_OFF          458752      ; 576 KB JSON-RPC response buffer
%define MCP_TX_CAP          589824

extern sys_read, sys_write_all, sys_close
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len, str_eq, str_eq_ci, u64_to_dec, dec_to_i64
extern browser_navigate
extern cli_render_markdown, cli_render_links
extern fb_resize, layout_build, layout_paint
extern png_encode, base64_encode
extern js_eval, css_apply_document

section .rodata

mcp_hex_lc:         db "0123456789abcdef"
mcp_memfd_name:     db "mcp", 0

; JSON keys
k_id:               db "id"
k_method:           db "method"
k_params:           db "params"
k_name:             db "name"
k_arguments:        db "arguments"
k_url:              db "url"
k_width:            db "width"
k_height:           db "height"
k_expression:       db "expression"

; MCP method names
m_initialize:       db "initialize"
m_initialize_l      equ $ - m_initialize
m_ping:             db "ping"
m_ping_l            equ $ - m_ping
m_tools_list:       db "tools/list"
m_tools_list_l      equ $ - m_tools_list
m_tools_call:       db "tools/call"
m_tools_call_l      equ $ - m_tools_call
m_notif_pre:        db "notifications/"
m_notif_pre_l       equ $ - m_notif_pre

; MCP tool names
t_fetch:            db "assemblium_fetch"
t_fetch_l           equ $ - t_fetch
t_links:            db "assemblium_links"
t_links_l           equ $ - t_links
t_screenshot:       db "assemblium_screenshot"
t_screenshot_l      equ $ - t_screenshot
t_eval:             db "assemblium_eval"
t_eval_l            equ $ - t_eval

; JSON-RPC 2.0 response fragments (all strictly single-line; caller appends '\n')
j_rpc_pre:          db '{"jsonrpc":"2.0","id":', 0
j_init_res:         db ',"result":{"protocolVersion":"2024-11-05","capabilities":{"tools":{}},"serverInfo":{"name":"assemblium","version":"0.8.0"}}}', 0
j_ping_res:         db ',"result":{}}', 0

j_tools_list_res:
    db ',"result":{"tools":['
    db '{"name":"assemblium_fetch",'
    db '"description":"Fetch a URL over pure-ASM TLS 1.3 + X.509 + HTTP/2 and return Markdown with title and HTTP/TLS metadata",'
    db '"inputSchema":{"type":"object","properties":{"url":{"type":"string","description":"URL to fetch"}},"required":["url"]}},'
    db '{"name":"assemblium_links",'
    db '"description":"Fetch a URL and extract all resolved hyperlinks",'
    db '"inputSchema":{"type":"object","properties":{"url":{"type":"string","description":"URL to fetch"}},"required":["url"]}},'
    db '{"name":"assemblium_screenshot",'
    db '"description":"Render a URL in Assemblium', "'", 's pure-ASM software framebuffer and return a Base64 PNG image",'
    db '"inputSchema":{"type":"object","properties":{"url":{"type":"string","description":"URL to render"},'
    db '"width":{"type":"integer","description":"Viewport width (320-2560)"},'
    db '"height":{"type":"integer","description":"Viewport height (240-1600)"}},"required":["url"]}},'
    db '{"name":"assemblium_eval",'
    db '"description":"Load a URL and evaluate a JavaScript expression in Assemblium', "'", 's pure-ASM JS + W^X x86-64 JIT engine",'
    db '"inputSchema":{"type":"object","properties":{"url":{"type":"string","description":"URL to load"},'
    db '"expression":{"type":"string","description":"JavaScript expression to evaluate"}},"required":["url","expression"]}}'
    db ']}}', 0

j_txt_pre:          db ',"result":{"content":[{"type":"text","text":"', 0
j_err_txt_pre:      db ',"result":{"isError":true,"content":[{"type":"text","text":"', 0
j_txt_suf:          db '"}]}}', 0
j_img_pre:          db ',"result":{"content":[{"type":"image","data":"', 0
j_img_suf:          db '","mimeType":"image/png"}]}}', 0

j_fetch_err:        db ',"result":{"isError":true,"content":[{"type":"text","text":"Failed to fetch URL"}]}}', 0
j_shot_err:         db ',"result":{"isError":true,"content":[{"type":"text","text":"Screenshot failed"}]}}', 0
j_eval_def_err:     db "Evaluation error"
j_eval_def_err_l    equ $ - j_eval_def_err

j_err_method:       db ',"error":{"code":-32601,"message":"Method not found"}}', 0
j_err_tool:         db ',"error":{"code":-32602,"message":"Unknown tool"}}', 0
j_err_req:          db ',"error":{"code":-32600,"message":"Invalid Request"}}', 0

; Fetch header metadata fragments (JSON-escaped \n inside string literal)
hdr_title:          db "Title: ", 0
hdr_url:            db "\nURL: ", 0
hdr_status:         db "\nStatus: ", 0
hdr_proto_h2:       db "\nProtocol: HTTP/2\nTLS 1.3: ", 0
hdr_proto_h1:       db "\nProtocol: HTTP/1.1\nTLS 1.3: ", 0
hdr_tls_verified:   db "yes (X.509 verified)\n\n", 0
hdr_tls_unver:      db "yes (unverified)\n\n", 0
hdr_tls_no:         db "no\n\n", 0

section .text

global mcp_serve_loop

; ============================================================================
; 1. Buffer & JSON Helpers
; ============================================================================

; ----------------------------------------------------------------------------
; mcp_buf_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax = new_pos
; ----------------------------------------------------------------------------
mcp_buf_append:
    cmp rsi, rdx
    jae .done
    mov rax, rdx
    sub rax, rsi
    cmp r8, rax
    jbe .copy
    mov r8, rax
.copy:
    test r8, r8
    jz .done
    push rsi
    push r8
    sub rsp, 8
    lea rdi, [rdi + rsi]
    mov rsi, rcx
    mov rdx, r8
    call mem_copy
    add rsp, 8
    pop r8
    pop rsi
    lea rax, [rsi + r8]
    ret
.done:
    mov rax, rsi
    ret

; ----------------------------------------------------------------------------
; mcp_buf_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax = new_pos
; ----------------------------------------------------------------------------
mcp_buf_cstr:
    push rdi
    push rsi
    push rdx
    push rcx
    sub rsp, 8                  ; 4 pushes + ret = 40B -> +8 = 48B (16B aligned)
    mov rdi, rcx
    call str_len
    mov r8, rax
    add rsp, 8
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    jmp mcp_buf_append

; ----------------------------------------------------------------------------
; mcp_buf_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
; ----------------------------------------------------------------------------
mcp_buf_u64:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; 3 pushes + ret = 32B -> +32 = 64B (16B aligned)
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rcx
    mov rsi, rsp
    call u64_to_dec
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, rsp
    mov r8, rax
    call mcp_buf_append
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; mcp_json_escape(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=src_len) -> rax = new_pos
; Escapes JSON string bytes so stdout responses never contain raw newlines/quotes.
; ----------------------------------------------------------------------------
mcp_json_escape:
    test rcx, rcx
    jz .ret_pos
    test r8, r8
    jz .ret_pos
    push rbx
    lea r11, [rel mcp_hex_lc]
    xor r9, r9
.loop:
    cmp r9, r8
    jae .done
    movzx eax, byte [rcx + r9]
    cmp al, '"'
    je .esc2
    cmp al, '\'
    je .esc2
    cmp al, 10
    je .en
    cmp al, 13
    je .er
    cmp al, 9
    je .et
    cmp al, 8
    je .eb
    cmp al, 12
    je .ef
    cmp al, 0x20
    jb .ectrl
    cmp rsi, rdx
    jae .done
    mov [rdi + rsi], al
    inc rsi
    jmp .next
.en:
    mov al, 'n'
    jmp .esc2
.er:
    mov al, 'r'
    jmp .esc2
.et:
    mov al, 't'
    jmp .esc2
.eb:
    mov al, 'b'
    jmp .esc2
.ef:
    mov al, 'f'
.esc2:
    lea r10, [rsi + 2]
    cmp r10, rdx
    ja .done
    mov byte [rdi + rsi], '\'
    mov [rdi + rsi + 1], al
    add rsi, 2
    jmp .next
.ectrl:
    lea r10, [rsi + 6]
    cmp r10, rdx
    ja .done
    mov byte [rdi + rsi], '\'
    mov byte [rdi + rsi + 1], 'u'
    mov byte [rdi + rsi + 2], '0'
    mov byte [rdi + rsi + 3], '0'
    mov ebx, eax
    shr ebx, 4
    and ebx, 15
    mov bl, [r11 + rbx]
    mov [rdi + rsi + 4], bl
    and eax, 15
    mov al, [r11 + rax]
    mov [rdi + rsi + 5], al
    add rsi, 6
.next:
    inc r9
    jmp .loop
.done:
    pop rbx
.ret_pos:
    mov rax, rsi
    ret

; ----------------------------------------------------------------------------
; mcp_skip_ws(rdi=buf, rsi=len, rdx=pos) -> rax = new_pos
; ----------------------------------------------------------------------------
mcp_skip_ws:
    mov rax, rdx
.loop:
    cmp rax, rsi
    jae .done
    movzx ecx, byte [rdi + rax]
    cmp cl, ' '
    je .inc
    cmp cl, 9
    je .inc
    cmp cl, 10
    je .inc
    cmp cl, 13
    je .inc
    ret
.inc:
    inc rax
    jmp .loop
.done:
    ret

; ----------------------------------------------------------------------------
; mcp_skip_str(rdi=buf, rsi=len, rdx=pos) -> rax = pos after closing '"'
; ----------------------------------------------------------------------------
mcp_skip_str:
    lea rax, [rdx + 1]
.loop:
    cmp rax, rsi
    jae .done
    movzx ecx, byte [rdi + rax]
    cmp cl, '\'
    je .esc
    cmp cl, '"'
    je .end_q
    inc rax
    jmp .loop
.esc:
    add rax, 2
    cmp rax, rsi
    jbe .loop
    mov rax, rsi
    ret
.end_q:
    inc rax
.done:
    ret

; ----------------------------------------------------------------------------
; mcp_skip_value(rdi=buf, rsi=len, rdx=pos) -> rax = pos after value
; ----------------------------------------------------------------------------
mcp_skip_value:
    call mcp_skip_ws
    cmp rax, rsi
    jae .done
    movzx ecx, byte [rdi + rax]
    cmp cl, '"'
    jne .chk_nest
    mov rdx, rax
    jmp mcp_skip_str
.chk_nest:
    cmp cl, '{'
    je .nested
    cmp cl, '['
    je .nested
.prim:
    cmp rax, rsi
    jae .done
    movzx ecx, byte [rdi + rax]
    cmp cl, ','
    je .done
    cmp cl, '}'
    je .done
    cmp cl, ']'
    je .done
    cmp cl, ' '
    je .done
    cmp cl, 9
    je .done
    cmp cl, 10
    je .done
    cmp cl, 13
    je .done
    inc rax
    jmp .prim
.nested:
    mov r8d, 1
    inc rax
.nloop:
    cmp rax, rsi
    jae .done
    test r8d, r8d
    jz .done
    movzx ecx, byte [rdi + rax]
    cmp cl, '"'
    jne .n_other
    push r8
    mov rdx, rax
    call mcp_skip_str
    pop r8
    jmp .nloop
.n_other:
    cmp cl, '{'
    je .n_inc
    cmp cl, '['
    je .n_inc
    cmp cl, '}'
    je .n_dec
    cmp cl, ']'
    je .n_dec
    inc rax
    jmp .nloop
.n_inc:
    inc r8d
    inc rax
    jmp .nloop
.n_dec:
    dec r8d
    inc rax
    jmp .nloop
.done:
    ret

; ----------------------------------------------------------------------------
; mcp_find_key(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> rax = val offset or -1
; Matches top-level keys of the JSON object at obj.
; ----------------------------------------------------------------------------
mcp_find_key:
    test rdi, rdi
    jz .nf_early
    test rsi, rsi
    jz .nf_early
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 5 pushes + ret = 48B (16B aligned)
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx

    xor edx, edx
    call mcp_skip_ws
    cmp rax, r12
    jae .not_found
    cmp byte [rbx + rax], '{'
    jne .not_found
    inc rax

.pair:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call mcp_skip_ws
    cmp rax, r12
    jae .not_found
    movzx ecx, byte [rbx + rax]
    cmp cl, ','
    jne .chk_end
    inc rax
    jmp .pair
.chk_end:
    cmp cl, '}'
    je .not_found
    cmp cl, '"'
    jne .not_found

    lea r15, [rax + 1]          ; key start
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call mcp_skip_str
    mov r8, rax
    sub r8, r15
    dec r8                      ; key content len

    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    push r8
    sub rsp, 8
    call mcp_skip_ws
    add rsp, 8
    pop r8
    cmp rax, r12
    jae .not_found
    cmp byte [rbx + rax], ':'
    jne .not_found
    inc rax

    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    push r8
    sub rsp, 8
    call mcp_skip_ws
    add rsp, 8
    pop r8
    cmp rax, r12
    jae .not_found

    push rax
    sub rsp, 8
    lea rdi, [rbx + r15]
    mov rsi, r8
    mov rdx, r13
    mov rcx, r14
    call str_eq
    mov edx, eax
    add rsp, 8
    pop rax
    test edx, edx
    jnz .found

    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call mcp_skip_value
    jmp .pair

.found:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.not_found:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.nf_early:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; mcp_parse_string(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = len or -1
; Decodes a JSON string literal: \", \\, \/, \n, \r, \t, \b, \f, \uXXXX.
; ----------------------------------------------------------------------------
mcp_parse_string:
    test rdi, rdi
    jz .fail_early
    test rcx, rcx
    jz .fail_early
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 16B aligned
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    lea r14, [rcx - 1]          ; reserve 1 byte for NUL

    xor edx, edx
    call mcp_skip_ws
    cmp rax, r12
    jae .fail
    cmp byte [rbx + rax], '"'
    jne .fail
    inc rax
    mov r15, rax
    xor r8, r8                  ; out_pos

.loop:
    cmp r15, r12
    jae .finish
    movzx eax, byte [rbx + r15]
    inc r15
    cmp al, '"'
    je .finish
    cmp al, '\'
    je .esc
    cmp r8, r14
    jae .loop
    mov [r13 + r8], al
    inc r8
    jmp .loop

.esc:
    cmp r15, r12
    jae .finish
    movzx eax, byte [rbx + r15]
    inc r15
    cmp al, 'n'
    je .e_n
    cmp al, 'r'
    je .e_r
    cmp al, 't'
    je .e_t
    cmp al, 'b'
    je .e_b
    cmp al, 'f'
    je .e_f
    cmp al, 'u'
    je .e_u
    ; '"', '\', '/' -> emit literally
    jmp .emit1
.e_n:
    mov al, 10
    jmp .emit1
.e_r:
    mov al, 13
    jmp .emit1
.e_t:
    mov al, 9
    jmp .emit1
.e_b:
    mov al, 8
    jmp .emit1
.e_f:
    mov al, 12
.emit1:
    cmp r8, r14
    jae .loop
    mov [r13 + r8], al
    inc r8
    jmp .loop

.e_u:
    lea rax, [r15 + 4]
    cmp rax, r12
    ja .loop
    ; Inline 4-hex-digit decoder -> eax = BMP codepoint
    lea r9, [rbx + r15]
    xor eax, eax
    xor ecx, ecx
.hex_loop:
    movzx edx, byte [r9 + rcx]
    shl eax, 4
    cmp dl, '0'
    jb .hex_next
    cmp dl, '9'
    jbe .hex_dig
    or dl, 0x20                 ; fold ASCII A-F -> a-f
    cmp dl, 'a'
    jb .hex_next
    cmp dl, 'f'
    ja .hex_next
    sub edx, 'a' - 10
    jmp .hex_add
.hex_dig:
    sub edx, '0'
.hex_add:
    or eax, edx
.hex_next:
    inc ecx
    cmp ecx, 4
    jb .hex_loop
    add r15, 4

    cmp eax, 0x80
    jb .emit1
    cmp eax, 0x800
    jb .utf8_2
    lea rcx, [r8 + 3]
    cmp rcx, r14
    ja .loop
    mov ecx, eax
    shr ecx, 12
    or ecx, 0xE0
    mov [r13 + r8], cl
    mov ecx, eax
    shr ecx, 6
    and ecx, 0x3F
    or ecx, 0x80
    mov [r13 + r8 + 1], cl
    and eax, 0x3F
    or eax, 0x80
    mov [r13 + r8 + 2], al
    add r8, 3
    jmp .loop
.utf8_2:
    lea rcx, [r8 + 2]
    cmp rcx, r14
    ja .loop
    mov ecx, eax
    shr ecx, 6
    or ecx, 0xC0
    mov [r13 + r8], cl
    and eax, 0x3F
    or eax, 0x80
    mov [r13 + r8 + 1], al
    add r8, 2
    jmp .loop

.finish:
    mov byte [r13 + r8], 0
    mov rax, r8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.fail_early:
    mov rax, -1
    ret

; ============================================================================
; 2. Anonymous memfd Capture Helper
; ============================================================================

; ----------------------------------------------------------------------------
; mcp_capture_memfd(rdi=doc_ptr, rsi=render_fn, rdx=dst_buf, rcx=dst_cap) -> rax = len
; Captures cli_render_markdown / cli_render_links output via memfd_create + lseek.
; ----------------------------------------------------------------------------
mcp_capture_memfd:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                  ; 6 pushes + ret = 56B -> +8 = 64B (16B aligned)

    mov rbx, rdi                ; doc_ptr
    mov r13, rsi                ; render_fn
    mov rbp, rdx                ; dst_buf
    mov r14, rcx                ; dst_cap

    lea rdi, [rel mcp_memfd_name]
    xor esi, esi                ; flags = 0
    mov eax, SYS_memfd_create
    syscall
    test rax, rax
    js .fail
    mov r12, rax                ; memfd

    mov rdi, rbx
    mov rsi, r12
    call r13                    ; render_fn(doc_ptr, memfd)

    ; lseek(memfd, 0, SEEK_SET)
    mov rdi, r12
    xor esi, esi
    xor edx, edx
    mov eax, SYS_lseek
    syscall

    ; Read captured bytes back into dst_buf
    xor r15, r15                ; total = 0
.rd_loop:
    cmp r15, r14
    jae .rd_done
    mov rdi, r12
    lea rsi, [rbp + r15]
    mov rdx, r14
    sub rdx, r15
    call sys_read
    cmp rax, -EINTR
    je .rd_loop
    test rax, rax
    jle .rd_done
    add r15, rax
    jmp .rd_loop

.rd_done:
    mov rdi, r12
    call sys_close
    mov rax, r15
    jmp .ret

.fail:
    xor eax, eax
.ret:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; 3. JSON-RPC 2.0 Request Dispatcher
; ============================================================================

; Stack layout for mcp_dispatch_line (5 pushes -> 16B aligned; sub rsp, 384):
;   [rsp + 0]    qword: id_len
;   [rsp + 8]    qword: method_len
;   [rsp + 16]   qword: params_ptr
;   [rsp + 24]   qword: params_len
;   [rsp + 32]   qword: args_ptr
;   [rsp + 40]   qword: args_len
;   [rsp + 48]   qword: tx_buf (work + MCP_TX_OFF)
;   [rsp + 56]   qword: tmp0 (res_len / png_ptr / new_w)
;   [rsp + 64]   qword: tmp1 (eval_rc / png_len / new_h)
;   [rsp + 72]   qword: tmp2 (png_alloc)
;   [rsp + 80]   qword: tmp3 (b64_buf)
;   [rsp + 88]   qword: tmp4 (b64_cap)
;   [rsp + 96]   qword: scratch_i64
;   [rsp + 104]  qword: work_ptr
;   [rsp + 112]  qword: line_ptr
;   [rsp + 120]  qword: line_len
;   [rsp + 128]  128 bytes: id_buf (raw JSON token of "id")
;   [rsp + 256]  64 bytes:  method_buf
;   [rsp + 320]  64 bytes:  tool_name_buf
%define DL_ID_LEN       0
%define DL_METH_LEN     8
%define DL_PAR_PTR      16
%define DL_PAR_LEN      24
%define DL_ARGS_PTR     32
%define DL_ARGS_LEN     40
%define DL_TX_BUF       48
%define DL_TMP0         56
%define DL_TMP1         64
%define DL_TMP2         72
%define DL_TMP3         80
%define DL_TMP4         88
%define DL_I64          96
%define DL_WORK         104
%define DL_LINE         112
%define DL_LINE_LEN     120
%define DL_ID_BUF       128
%define DL_METH_BUF     256
%define DL_TOOL_BUF     320
%define DL_FRAME        384

; ----------------------------------------------------------------------------
; mcp_dispatch_line(rdi=state_ptr, rsi=work_ptr, rdx=line_ptr, rcx=line_len)
; Parses one JSON-RPC 2.0 request line and writes a single-line JSON reply to stdout.
; ----------------------------------------------------------------------------
mcp_dispatch_line:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, DL_FRAME

    mov r12, rdi                ; r12 = state_ptr
    mov [rsp + DL_WORK], rsi    ; work_ptr
    mov [rsp + DL_LINE], rdx    ; line_ptr
    mov [rsp + DL_LINE_LEN], rcx
    lea rax, [rsi + MCP_TX_OFF]
    mov [rsp + DL_TX_BUF], rax

    ; Skip blank / whitespace-only lines
    mov rdi, rdx
    mov rsi, rcx
    xor edx, edx
    call mcp_skip_ws
    cmp rax, [rsp + DL_LINE_LEN]
    jae .done
    mov rdx, [rsp + DL_LINE]
    cmp byte [rdx + rax], '{'
    jne .done

    ; 1. Extract raw JSON token of "id" (if absent -> notification -> NO output!)
    mov rdi, [rsp + DL_LINE]
    mov rsi, [rsp + DL_LINE_LEN]
    lea rdx, [rel k_id]
    mov ecx, 2
    call mcp_find_key
    test rax, rax
    js .done                    ; notification: no reply!
    mov r13, rax                ; id_start

    mov rdi, [rsp + DL_LINE]
    mov rsi, [rsp + DL_LINE_LEN]
    mov rdx, r13
    call mcp_skip_value
    sub rax, r13                ; id_len
    test rax, rax
    jz .done
    cmp rax, 128
    ja .done
    mov [rsp + DL_ID_LEN], rax

    lea rdi, [rsp + DL_ID_BUF]
    mov rsi, [rsp + DL_LINE]
    add rsi, r13
    mov rdx, rax
    call mem_copy

    ; 2. Start standard JSON-RPC 2.0 prefix in tx_buf: '{"jsonrpc":"2.0","id":<ID>'
    mov rdi, [rsp + DL_TX_BUF]
    xor esi, esi
    mov edx, MCP_TX_CAP
    lea rcx, [rel j_rpc_pre]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    lea rcx, [rsp + DL_ID_BUF]
    mov r8, [rsp + DL_ID_LEN]
    call mcp_buf_append
    mov r15, rax                ; r15 = tx_pos

    ; 3. Extract "method"
    mov rdi, [rsp + DL_LINE]
    mov rsi, [rsp + DL_LINE_LEN]
    lea rdx, [rel k_method]
    mov ecx, 6
    call mcp_find_key
    test rax, rax
    js .err_invalid_req

    mov rdi, [rsp + DL_LINE]
    add rdi, rax
    mov rsi, [rsp + DL_LINE_LEN]
    sub rsi, rax
    lea rdx, [rsp + DL_METH_BUF]
    mov ecx, 64
    call mcp_parse_string
    test rax, rax
    js .err_invalid_req
    mov [rsp + DL_METH_LEN], rax

    ; Silently ignore any notifications/* method
    cmp rax, m_notif_pre_l
    jb .find_params
    lea rdi, [rsp + DL_METH_BUF]
    mov esi, m_notif_pre_l
    lea rdx, [rel m_notif_pre]
    mov ecx, m_notif_pre_l
    call str_eq
    test rax, rax
    jnz .done

.find_params:
    ; 4. Locate optional "params" object
    mov qword [rsp + DL_PAR_PTR], 0
    mov qword [rsp + DL_PAR_LEN], 0
    mov rdi, [rsp + DL_LINE]
    mov rsi, [rsp + DL_LINE_LEN]
    lea rdx, [rel k_params]
    mov ecx, 6
    call mcp_find_key
    test rax, rax
    js .dispatch_method
    mov r13, rax                ; params start offset
    mov rdi, [rsp + DL_LINE]
    mov rsi, [rsp + DL_LINE_LEN]
    mov rdx, r13
    call mcp_skip_value
    sub rax, r13
    mov rcx, [rsp + DL_LINE]
    add rcx, r13
    mov [rsp + DL_PAR_PTR], rcx
    mov [rsp + DL_PAR_LEN], rax

.dispatch_method:
    ; Method 1: initialize
    lea rdi, [rsp + DL_METH_BUF]
    mov rsi, [rsp + DL_METH_LEN]
    lea rdx, [rel m_initialize]
    mov ecx, m_initialize_l
    call str_eq
    test rax, rax
    jnz .h_initialize

    ; Method 2: ping
    lea rdi, [rsp + DL_METH_BUF]
    mov rsi, [rsp + DL_METH_LEN]
    lea rdx, [rel m_ping]
    mov ecx, m_ping_l
    call str_eq
    test rax, rax
    jnz .h_ping

    ; Method 3: tools/list
    lea rdi, [rsp + DL_METH_BUF]
    mov rsi, [rsp + DL_METH_LEN]
    lea rdx, [rel m_tools_list]
    mov ecx, m_tools_list_l
    call str_eq
    test rax, rax
    jnz .h_tools_list

    ; Method 4: tools/call
    lea rdi, [rsp + DL_METH_BUF]
    mov rsi, [rsp + DL_METH_LEN]
    lea rdx, [rel m_tools_call]
    mov ecx, m_tools_call_l
    call str_eq
    test rax, rax
    jnz .h_tools_call

    ; Unknown method -> -32601
    lea rcx, [rel j_err_method]
    jmp .append_and_send

.err_invalid_req:
    lea rcx, [rel j_err_req]
    jmp .append_and_send

; --- initialize ---
.h_initialize:
    lea rcx, [rel j_init_res]
    jmp .append_and_send

; --- ping ---
.h_ping:
    lea rcx, [rel j_ping_res]
    jmp .append_and_send

; --- tools/list ---
.h_tools_list:
    lea rcx, [rel j_tools_list_res]
    jmp .append_and_send

; --- tools/call ---
.h_tools_call:
    mov rdi, [rsp + DL_PAR_PTR]
    mov rsi, [rsp + DL_PAR_LEN]
    lea rdx, [rel k_name]
    mov ecx, 4
    call mcp_find_key
    test rax, rax
    js .err_unknown_tool

    mov rdi, [rsp + DL_PAR_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_PAR_LEN]
    sub rsi, rax
    lea rdx, [rsp + DL_TOOL_BUF]
    mov ecx, 64
    call mcp_parse_string
    test rax, rax
    jle .err_unknown_tool
    mov r14, rax                ; r14 = tool_name_len

    ; Locate params.arguments (optional object)
    mov qword [rsp + DL_ARGS_PTR], 0
    mov qword [rsp + DL_ARGS_LEN], 0
    mov rdi, [rsp + DL_PAR_PTR]
    mov rsi, [rsp + DL_PAR_LEN]
    lea rdx, [rel k_arguments]
    mov ecx, 9
    call mcp_find_key
    test rax, rax
    js .match_tool
    mov r13, rax
    mov rdi, [rsp + DL_PAR_PTR]
    mov rsi, [rsp + DL_PAR_LEN]
    mov rdx, r13
    call mcp_skip_value
    sub rax, r13
    mov rcx, [rsp + DL_PAR_PTR]
    add rcx, r13
    mov [rsp + DL_ARGS_PTR], rcx
    mov [rsp + DL_ARGS_LEN], rax

.match_tool:
    ; Tool 1: assemblium_fetch
    lea rdi, [rsp + DL_TOOL_BUF]
    mov rsi, r14
    lea rdx, [rel t_fetch]
    mov ecx, t_fetch_l
    call str_eq
    test rax, rax
    jnz .tool_fetch

    ; Tool 2: assemblium_links
    lea rdi, [rsp + DL_TOOL_BUF]
    mov rsi, r14
    lea rdx, [rel t_links]
    mov ecx, t_links_l
    call str_eq
    test rax, rax
    jnz .tool_links

    ; Tool 3: assemblium_screenshot
    lea rdi, [rsp + DL_TOOL_BUF]
    mov rsi, r14
    lea rdx, [rel t_screenshot]
    mov ecx, t_screenshot_l
    call str_eq
    test rax, rax
    jnz .tool_screenshot

    ; Tool 4: assemblium_eval
    lea rdi, [rsp + DL_TOOL_BUF]
    mov rsi, r14
    lea rdx, [rel t_eval]
    mov ecx, t_eval_l
    call str_eq
    test rax, rax
    jnz .tool_eval

.err_unknown_tool:
    lea rcx, [rel j_err_tool]
    jmp .append_and_send

; ============================================================================
; Tool 1: assemblium_fetch
; ============================================================================
.tool_fetch:
    ; Parse arguments.url -> url_buf
    mov rbx, [rsp + DL_WORK]
    add rbx, MCP_URL_OFF
    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_url]
    mov ecx, 3
    call mcp_find_key
    test rax, rax
    js .fetch_failed
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    mov rdx, rbx
    mov ecx, URL_MAX_LEN
    call mcp_parse_string
    test rax, rax
    jle .fetch_failed

    ; Navigate
    mov rdi, r12
    mov rsi, rbx
    mov rdx, rax
    call browser_navigate
    test rax, rax
    js .fetch_failed

    ; Capture cli_render_markdown via memfd
    mov r13, [rsp + DL_WORK]
    add r13, MCP_CAP_OFF
    lea rdi, [r12 + BS_DOC]
    lea rsi, [rel cli_render_markdown]
    mov rdx, r13
    mov ecx, MCP_CAP_CAP
    call mcp_capture_memfd
    mov r14, rax                ; r14 = captured markdown length

    ; Emit JSON text envelope + metadata header + escaped markdown
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel j_txt_pre]
    call mcp_buf_cstr
    mov r15, rax

    ; "Title: <title>"
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel hdr_title]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call mcp_json_escape
    mov r15, rax

    ; "\nURL: <final_url>"
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel hdr_url]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    lea rcx, [r12 + BS_URL_BUF]
    mov r8d, [r12 + BS_URL_LEN]
    call mcp_json_escape
    mov r15, rax

    ; "\nStatus: <status>"
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel hdr_status]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    mov ecx, [r12 + BS_HTTP_STATUS]
    call mcp_buf_u64
    mov r15, rax

    ; "\nProtocol: HTTP/2|HTTP/1.1\nTLS 1.3: "
    lea rcx, [rel hdr_proto_h1]
    cmp dword [r12 + BS_USED_H2], 0
    je .proto_ok
    lea rcx, [rel hdr_proto_h2]
.proto_ok:
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    call mcp_buf_cstr
    mov r15, rax

    ; TLS 1.3 status + "\n\n"
    lea rcx, [rel hdr_tls_no]
    cmp dword [r12 + BS_USED_TLS], 0
    je .tls_ok
    lea rcx, [rel hdr_tls_unver]
    cmp dword [r12 + BS_CERT_VERIFIED], 0
    je .tls_ok
    lea rcx, [rel hdr_tls_verified]
.tls_ok:
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    call mcp_buf_cstr
    mov r15, rax

    ; Escaped Markdown body
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    mov rcx, r13
    mov r8, r14
    call mcp_json_escape
    mov r15, rax

    lea rcx, [rel j_txt_suf]
    jmp .append_and_send

.fetch_failed:
    lea rcx, [rel j_fetch_err]
    jmp .append_and_send

; ============================================================================
; Tool 2: assemblium_links
; ============================================================================
.tool_links:
    mov rbx, [rsp + DL_WORK]
    add rbx, MCP_URL_OFF
    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_url]
    mov ecx, 3
    call mcp_find_key
    test rax, rax
    js .fetch_failed
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    mov rdx, rbx
    mov ecx, URL_MAX_LEN
    call mcp_parse_string
    test rax, rax
    jle .fetch_failed

    mov rdi, r12
    mov rsi, rbx
    mov rdx, rax
    call browser_navigate
    test rax, rax
    js .fetch_failed

    ; Capture cli_render_links via memfd
    mov r13, [rsp + DL_WORK]
    add r13, MCP_CAP_OFF
    lea rdi, [r12 + BS_DOC]
    lea rsi, [rel cli_render_links]
    mov rdx, r13
    mov ecx, MCP_CAP_CAP
    call mcp_capture_memfd
    mov r14, rax

    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel j_txt_pre]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    mov rcx, r13
    mov r8, r14
    call mcp_json_escape
    mov r15, rax

    lea rcx, [rel j_txt_suf]
    jmp .append_and_send

; ============================================================================
; Tool 3: assemblium_screenshot
; ============================================================================
.tool_screenshot:
    mov rbx, [rsp + DL_WORK]
    add rbx, MCP_URL_OFF
    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_url]
    mov ecx, 3
    call mcp_find_key
    test rax, rax
    js .fetch_failed
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    mov rdx, rbx
    mov ecx, URL_MAX_LEN
    call mcp_parse_string
    test rax, rax
    jle .fetch_failed
    mov r14, rax                ; save url_len

    ; Check optional width (320..2560) and height (240..1600)
    mov eax, [r12 + BS_FB + FB_WIDTH]
    mov [rsp + DL_TMP0], rax    ; new_w
    mov eax, [r12 + BS_FB + FB_HEIGHT]
    mov [rsp + DL_TMP1], rax    ; new_h

    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_width]
    mov ecx, 5
    call mcp_find_key
    test rax, rax
    js .shot_chk_h
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    lea rdx, [rsp + DL_I64]
    call dec_to_i64
    test rax, rax
    jz .shot_chk_h
    mov rax, [rsp + DL_I64]
    cmp rax, 320
    jl .shot_chk_h
    cmp rax, 2560
    jg .shot_chk_h
    mov [rsp + DL_TMP0], rax

.shot_chk_h:
    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_height]
    mov ecx, 6
    call mcp_find_key
    test rax, rax
    js .shot_resize
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    lea rdx, [rsp + DL_I64]
    call dec_to_i64
    test rax, rax
    jz .shot_resize
    mov rax, [rsp + DL_I64]
    cmp rax, 240
    jl .shot_resize
    cmp rax, 1600
    jg .shot_resize
    mov [rsp + DL_TMP1], rax

.shot_resize:
    mov esi, [rsp + DL_TMP0]
    mov edx, [rsp + DL_TMP1]
    cmp esi, [r12 + BS_FB + FB_WIDTH]
    jne .do_fb_resize
    cmp edx, [r12 + BS_FB + FB_HEIGHT]
    je .shot_nav
.do_fb_resize:
    lea rdi, [r12 + BS_FB]
    call fb_resize

.shot_nav:
    mov rdi, r12
    mov rsi, rbx                ; url_buf
    mov rdx, r14                ; url_len
    call browser_navigate
    test rax, rax
    js .fetch_failed

    ; Build layout for current viewport and paint without GUI chrome (draw_chrome=0)
    mov rdi, r12
    call layout_build
    mov rdi, r12
    xor esi, esi
    call layout_paint

    ; Encode software framebuffer to PNG
    mov qword [rsp + DL_TMP0], 0    ; png_ptr
    mov qword [rsp + DL_TMP1], 0    ; png_len
    mov qword [rsp + DL_TMP2], 0    ; png_alloc

    mov rdi, [r12 + BS_FB + FB_PIXELS]
    test rdi, rdi
    jz .shot_failed
    mov esi, [r12 + BS_FB + FB_WIDTH]
    mov edx, [r12 + BS_FB + FB_HEIGHT]
    mov ecx, [r12 + BS_FB + FB_STRIDE]
    test esi, esi
    jz .shot_failed
    test edx, edx
    jz .shot_failed
    lea r8, [rsp + DL_TMP0]
    lea r9, [rsp + DL_TMP1]
    lea rax, [rsp + DL_TMP2]
    sub rsp, 16                 ; 7th arg at [rsp] -> [rsp+8] in callee; keeps 16B align
    mov [rsp], rax
    call png_encode
    add rsp, 16

    test rax, rax
    jnz .shot_free_png_fail
    mov r13, [rsp + DL_TMP0]    ; png_ptr
    mov r14, [rsp + DL_TMP1]    ; png_len
    test r13, r13
    jz .shot_free_png_fail
    test r14, r14
    jz .shot_free_png_fail

    ; Dynamically allocate Base64 + JSON envelope: ((png_len + 2) / 3) * 4 + 512
    mov rax, r14
    add rax, 2
    xor edx, edx
    mov rcx, 3
    div rcx
    shl rax, 2
    add rax, 512
    mov [rsp + DL_TMP4], rax    ; b64_cap
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .shot_free_png_fail
    mov [rsp + DL_TMP3], rax    ; b64_buf

    ; Assemble '{"jsonrpc":"2.0","id":<ID>,"result":{"content":[{"type":"image","data":"<B64>","mimeType":"image/png"}]}}\n'
    mov rdi, rax
    xor esi, esi
    mov rdx, [rsp + DL_TMP4]
    lea rcx, [rel j_rpc_pre]
    call mcp_buf_cstr

    mov rdi, [rsp + DL_TMP3]
    mov rsi, rax
    mov rdx, [rsp + DL_TMP4]
    lea rcx, [rsp + DL_ID_BUF]
    mov r8, [rsp + DL_ID_LEN]
    call mcp_buf_append

    mov rdi, [rsp + DL_TMP3]
    mov rsi, rax
    mov rdx, [rsp + DL_TMP4]
    lea rcx, [rel j_img_pre]
    call mcp_buf_cstr
    mov r15, rax

    mov rdi, r13                ; png_ptr
    mov rsi, r14                ; png_len
    mov rdx, [rsp + DL_TMP3]
    add rdx, r15                ; dst
    mov rcx, [rsp + DL_TMP4]
    sub rcx, r15
    sub rcx, 64
    call base64_encode
    add r15, rax

    mov rdi, [rsp + DL_TMP3]
    mov rsi, r15
    mov rdx, [rsp + DL_TMP4]
    lea rcx, [rel j_img_suf]
    call mcp_buf_cstr
    mov r15, rax

    ; Append single terminating '\n'
    mov rdi, [rsp + DL_TMP3]
    mov byte [rdi + r15], 10
    inc r15

    ; Write single-line response to STDOUT_FD
    mov edi, STDOUT_FD
    mov rsi, [rsp + DL_TMP3]
    mov rdx, r15
    call sys_write_all

    ; Free Base64 and PNG allocations cleanly
    mov rdi, [rsp + DL_TMP3]
    mov rsi, [rsp + DL_TMP4]
    call mem_free_pages
    mov rdi, [rsp + DL_TMP0]
    mov rsi, [rsp + DL_TMP2]
    call mem_free_pages
    jmp .done

.shot_free_png_fail:
    mov rdi, [rsp + DL_TMP0]
    test rdi, rdi
    jz .shot_failed
    mov rsi, [rsp + DL_TMP2]
    call mem_free_pages
.shot_failed:
    lea rcx, [rel j_shot_err]
    jmp .append_and_send

; ============================================================================
; Tool 4: assemblium_eval
; ============================================================================
.tool_eval:
    ; Navigate only if arguments.url is present and non-empty
    mov rbx, [rsp + DL_WORK]
    add rbx, MCP_URL_OFF
    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_url]
    mov ecx, 3
    call mcp_find_key
    test rax, rax
    js .eval_parse_expr
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    mov rdx, rbx
    mov ecx, URL_MAX_LEN
    call mcp_parse_string
    test rax, rax
    jle .eval_parse_expr

    mov rdi, r12
    mov rsi, rbx
    mov rdx, rax
    call browser_navigate
    test rax, rax
    js .fetch_failed

.eval_parse_expr:
    mov r13, [rsp + DL_WORK]
    add r13, MCP_EXPR_OFF       ; expr_buf
    mov r14, [rsp + DL_WORK]
    add r14, MCP_RES_OFF        ; res_buf
    mov qword [rsp + DL_TMP0], 0    ; res_len = 0
    xor eax, eax                ; expr_len = 0

    mov rdi, [rsp + DL_ARGS_PTR]
    mov rsi, [rsp + DL_ARGS_LEN]
    lea rdx, [rel k_expression]
    mov ecx, 10
    call mcp_find_key
    test rax, rax
    js .eval_run
    mov rdi, [rsp + DL_ARGS_PTR]
    add rdi, rax
    mov rsi, [rsp + DL_ARGS_LEN]
    sub rsi, rax
    mov rdx, r13
    mov ecx, MCP_EXPR_CAP - 1
    call mcp_parse_string
    test rax, rax
    jns .eval_run
    xor eax, eax

.eval_run:
    lea rdi, [r12 + BS_DOC]
    mov rsi, r13                ; code_ptr
    mov rdx, rax                ; code_len
    mov rcx, r14                ; out_buf
    mov r8d, MCP_RES_CAP - 1    ; out_cap
    lea r9, [rsp + DL_TMP0]     ; &res_len
    call js_eval
    mov [rsp + DL_TMP1], rax    ; save eval_rc

    ; If JS mutated the DOM/styles, re-apply CSS & rebuild layout
    cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    je .eval_reply
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0

.eval_reply:
    mov rax, [rsp + DL_TMP1]
    test rax, rax
    js .eval_is_err

    ; Success
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel j_txt_pre]
    call mcp_buf_cstr
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    mov rcx, r14
    mov r8, [rsp + DL_TMP0]
    call mcp_json_escape
    mov r15, rax
    lea rcx, [rel j_txt_suf]
    jmp .append_and_send

.eval_is_err:
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP
    lea rcx, [rel j_err_txt_pre]
    call mcp_buf_cstr
    mov rcx, r14
    mov r8, [rsp + DL_TMP0]
    test r8, r8
    jnz .eval_err_esc
    lea rcx, [rel j_eval_def_err]
    mov r8d, j_eval_def_err_l
.eval_err_esc:
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, rax
    mov edx, MCP_TX_CAP
    call mcp_json_escape
    mov r15, rax
    lea rcx, [rel j_txt_suf]

.append_and_send:
    mov rdi, [rsp + DL_TX_BUF]
    mov rsi, r15
    mov edx, MCP_TX_CAP - 1     ; leave 1 byte for '\n'
    call mcp_buf_cstr
    mov r15, rax
    mov rdi, [rsp + DL_TX_BUF]
    mov byte [rdi + r15], 10    ; terminating '\n'
    inc r15
    mov edi, STDOUT_FD
    mov rsi, [rsp + DL_TX_BUF]
    mov rdx, r15
    call sys_write_all

.done:
    add rsp, DL_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; 4. Public Entry Point: mcp_serve_loop(rdi=state_ptr) -> rax = 0 on clean EOF
; ============================================================================
mcp_serve_loop:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                  ; 6 pushes + ret = 56B -> +8 = 64B (16B aligned)

    mov r12, rdi                ; r12 = state_ptr

    mov edi, MCP_WORK_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .oom
    mov r13, rax                ; r13 = work_ptr (rx_buf at offset 0)
    xor r14, r14                ; r14 = rx_len (unread bytes in rx_buf)

.scan_nl:
    ; Scan rx_buf[0 .. r14-1] for '\n'
    xor rbx, rbx
.nl_loop:
    cmp rbx, r14
    jae .need_read
    cmp byte [r13 + rbx], 10
    je .found_nl
    inc rbx
    jmp .nl_loop

.found_nl:
    ; Extract line [0 .. rbx-1], stripping optional trailing '\r'
    mov r15, rbx                ; line_len
    test r15, r15
    jz .copy_line
    cmp byte [r13 + r15 - 1], 13
    jne .copy_line
    dec r15

.copy_line:
    lea rbp, [r13 + MCP_LINE_OFF]
    test r15, r15
    jz .nul_line
    mov rdi, rbp
    mov rsi, r13
    mov rdx, r15
    call mem_copy
.nul_line:
    mov byte [rbp + r15], 0

    ; Shift remaining unread bytes down to rx_buf[0] (dst < src -> forward rep movsb is overlap-safe)
    lea rcx, [rbx + 1]          ; consumed bytes (including '\n')
    mov rax, r14
    sub rax, rcx                ; rem = rx_len - (rbx + 1)
    mov r14, rax
    test rax, rax
    jz .dispatch
    mov rdi, r13
    lea rsi, [r13 + rcx]
    mov rcx, rax
    cld
    rep movsb

.dispatch:
    test r15, r15
    jz .scan_nl
    mov rdi, r12                ; state_ptr
    mov rsi, r13                ; work_ptr
    mov rdx, rbp                ; line_ptr
    mov rcx, r15                ; line_len
    call mcp_dispatch_line
    jmp .scan_nl

.need_read:
    ; If line filled 64 KB without a newline, discard overflow and continue
    cmp r14, MCP_RX_CAP - 1
    jb .do_read
    xor r14, r14

.do_read:
    mov edi, STDIN_FD
    lea rsi, [r13 + r14]
    mov rdx, MCP_RX_CAP - 1
    sub rdx, r14
    call sys_read
    cmp rax, -EINTR
    je .do_read
    test rax, rax
    js .eof_cleanup
    jz .eof_flush
    add r14, rax
    jmp .scan_nl

.eof_flush:
    ; Process any trailing unterminated line before clean EOF exit
    test r14, r14
    jz .eof_cleanup
    mov r15, r14
    cmp byte [r13 + r15 - 1], 13
    jne .eof_copy
    dec r15
.eof_copy:
    test r15, r15
    jz .eof_cleanup
    lea rbp, [r13 + MCP_LINE_OFF]
    mov rdi, rbp
    mov rsi, r13
    mov rdx, r15
    call mem_copy
    mov byte [rbp + r15], 0
    mov rdi, r12
    mov rsi, r13
    mov rdx, rbp
    mov rcx, r15
    call mcp_dispatch_line

.eof_cleanup:
    mov rdi, r13
    mov rsi, MCP_WORK_SIZE
    call mem_free_pages
    xor eax, eax
    jmp .ret

.oom:
    mov rax, -1
.ret:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
