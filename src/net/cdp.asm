; src/net/cdp.asm - Chrome DevTools Protocol (CDP) + RFC 6455 WebSocket + SHA-1 + Base64
; Assemblium - 100% Pure x86-64 Assembly Web Browser

%include "syscall.inc"
%include "abi.inc"

; Buffer layout inside the 256 KB CDP_IO_BUF
%define CDP_IO_SIZE         262144
%define CDP_RX_OFF          0
%define CDP_RX_CAP          65536
%define CDP_TX_OFF          65536
%define CDP_TX_CAP          131072
%define CDP_TMP_OFF         196608
%define CDP_TMP_CAP         65536

%define MSG_NOSIGNAL        0x4000

; Syscall, memory, and string helpers
extern sys_socket, sys_setsockopt, sys_bind, sys_listen, sys_accept
extern sys_close, sys_poll, sys_read, sys_sendto, sys_read_full
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern str_len, str_eq, str_casecmp, str_find_substr, str_find_substr_ci
extern u64_to_dec, i64_to_dec, dec_to_i64, hex_to_u64

; Browser / DOM / JS / Render externs
extern browser_navigate
extern dom_query_selector, dom_query_selector_all, dom_get_outer_html
extern js_eval
extern css_apply_document, layout_build, layout_paint
extern png_encode

section .rodata

b64_table:      db "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
hex_digits_lc:  db "0123456789abcdef"

ws_guid:        db "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
ws_guid_len     equ $ - ws_guid

hdr_crlfcrlf:   db 13, 10, 13, 10
hdr_ws_key:     db "sec-websocket-key:"
hdr_ws_key_len  equ $ - hdr_ws_key
hdr_upgrade:    db "upgrade:"
hdr_upgrade_len equ $ - hdr_upgrade

req_json_ver:   db "GET /json/version"
req_json_ver_l  equ $ - req_json_ver
req_json_list:  db "GET /json/list"
req_json_list_l equ $ - req_json_list
req_json_root:  db "GET /json"
req_json_root_l equ $ - req_json_root

http_101_pre:   db "HTTP/1.1 101 Switching Protocols", 13, 10
                db "Upgrade: websocket", 13, 10
                db "Connection: Upgrade", 13, 10
                db "Sec-WebSocket-Accept: ", 0
http_crlfcrlf:  db 13, 10, 13, 10, 0

http_200_pre:   db "HTTP/1.1 200 OK", 13, 10
                db "Content-Type: application/json", 13, 10
                db "Content-Length: ", 0
http_200_mid:   db 13, 10, "Connection: close", 13, 10, 13, 10, 0

http_404_resp:  db "HTTP/1.1 404 Not Found", 13, 10
                db "Content-Length: 0", 13, 10
                db "Connection: close", 13, 10, 13, 10
http_404_len    equ $ - http_404_resp

; /json/version fragments
j_ver_pre:      db '{"Browser":"Assemblium/0.1","Protocol-Version":"1.3",'
                db '"User-Agent":"Assemblium/0.1 (Linux x86_64; Pure ASM)",'
                db '"V8-Version":"Assemblium-MiniJS/0.1",'
                db '"webSocketDebuggerUrl":"ws://127.0.0.1:', 0
j_ws_suf:       db '/devtools/page/1"}', 0

; /json/list fragments
j_list_pre:     db '[{"description":"","devtoolsFrontendUrl":"","id":"1","title":"', 0
j_list_mid1:    db '","type":"page","url":"', 0
j_list_mid2:    db '","webSocketDebuggerUrl":"ws://127.0.0.1:', 0
j_list_suf:     db '/devtools/page/1"}]', 0

; JSON-RPC keys
k_id:           db "id"
k_method:       db "method"
k_params:       db "params"
k_url:          db "url"
k_selector:     db "selector"
k_nodeId:       db "nodeId"
k_expression:   db "expression"

; CDP method names
m_browser_ver:  db "Browser.getVersion"
m_browser_ver_l equ $ - m_browser_ver
m_get_targets:  db "Target.getTargets"
m_get_targets_l equ $ - m_get_targets
m_attach_tgt:   db "Target.attachToTarget"
m_attach_tgt_l  equ $ - m_attach_tgt
m_page_enable:  db "Page.enable"
m_page_enable_l equ $ - m_page_enable
m_page_nav:     db "Page.navigate"
m_page_nav_l    equ $ - m_page_nav
m_page_shot:    db "Page.captureScreenshot"
m_page_shot_l   equ $ - m_page_shot
m_dom_doc:      db "DOM.getDocument"
m_dom_doc_l     equ $ - m_dom_doc
m_dom_qs:       db "DOM.querySelector"
m_dom_qs_l      equ $ - m_dom_qs
m_dom_qsa:      db "DOM.querySelectorAll"
m_dom_qsa_l     equ $ - m_dom_qsa
m_dom_outer:    db "DOM.getOuterHTML"
m_dom_outer_l   equ $ - m_dom_outer
m_rt_eval:      db "Runtime.evaluate"
m_rt_eval_l     equ $ - m_rt_eval

; CDP JSON response fragments
r_id_pre:       db '{"id":', 0
r_browser_ver:  db ',"result":{"protocolVersion":"1.3","product":"Assemblium/0.1",'
                db '"revision":"pure-asm","userAgent":"Assemblium/0.1 (Linux x86_64; Pure ASM)",'
                db '"jsVersion":"Assemblium-MiniJS/0.1"}}', 0
r_targets_pre:  db ',"result":{"targetInfos":[{"targetId":"1","type":"page","title":"', 0
r_targets_mid:  db '","url":"', 0
r_targets_suf:  db '","attached":true}]}}', 0
r_attach_tgt:   db ',"result":{"sessionId":"sess-1"}}', 0
r_empty_res:    db ',"result":{}}', 0
r_nav_res:      db ',"result":{"frameId":"1"}}', 0
r_shot_pre:     db ',"result":{"data":"', 0
r_shot_suf:     db '"}}', 0
r_shot_err:     db ',"error":{"code":-32000,"message":"Screenshot failed"}}', 0
r_doc_pre:      db ',"result":{"root":{"nodeId":1,"backendNodeId":1,"nodeType":9,'
                db '"nodeName":"#document","localName":"","nodeValue":"","childNodeCount":', 0
r_doc_suf:      db '}}}', 0
r_qs_pre:       db ',"result":{"nodeId":', 0
r_qs_suf:       db '}}', 0
r_qsa_pre:      db ',"result":{"nodeIds":[', 0
r_qsa_suf:      db ']}}', 0
r_outer_pre:    db ',"result":{"outerHTML":"', 0
r_outer_suf:    db '"}}', 0
r_eval_ok_pre:  db ',"result":{"result":{"type":"string","value":"', 0
r_eval_ok_suf:  db '"}}}', 0
r_eval_ex_pre:  db ',"result":{"exceptionDetails":{"text":"', 0
r_eval_ex_suf:  db '"}}}', 0
r_eval_def_err: db "Evaluation error"
r_eval_def_err_l equ $ - r_eval_def_err
r_err_notfound: db ',"error":{"code":-32601,"message":"Method not found"}}', 0

section .text

global sha1_oneshot
global base64_encode
global cdp_init, cdp_close, cdp_serve_once

; ============================================================================
; 1. FIPS 180-4 SHA-1
; ============================================================================

; ----------------------------------------------------------------------------
; sha1_compress(rdi=state20_ptr, rsi=block64_ptr)
; Compresses one 64-byte big-endian block into 5x32-bit state at rdi.
; ----------------------------------------------------------------------------
sha1_compress:
    push rbx
    push r12
    sub rsp, 320                ; W[80] (80 * 4 bytes)

    ; Load W[0..15] from big-endian block
    xor ecx, ecx
.load_w:
    mov eax, [rsi + rcx*4]
    bswap eax
    mov [rsp + rcx*4], eax
    inc ecx
    cmp ecx, 16
    jb .load_w

    ; Expand W[16..79]
.exp_w:
    mov eax, [rsp + rcx*4 - 12] ; W[t-3]
    xor eax, [rsp + rcx*4 - 32] ; W[t-8]
    xor eax, [rsp + rcx*4 - 56] ; W[t-14]
    xor eax, [rsp + rcx*4 - 64] ; W[t-16]
    rol eax, 1
    mov [rsp + rcx*4], eax
    inc ecx
    cmp ecx, 80
    jb .exp_w

    ; a=r8d, b=r9d, c=r10d, d=r11d, e=r12d
    mov r8d,  [rdi + 0]
    mov r9d,  [rdi + 4]
    mov r10d, [rdi + 8]
    mov r11d, [rdi + 12]
    mov r12d, [rdi + 16]

    xor ecx, ecx
.round:
    cmp ecx, 20
    jb .r0
    cmp ecx, 40
    jb .r1
    cmp ecx, 60
    jb .r2
    ; Rounds 60..79: f = b ^ c ^ d, k = 0xCA62C1D6
    mov eax, r9d
    xor eax, r10d
    xor eax, r11d
    mov edx, 0xCA62C1D6
    jmp .mix
.r0:
    ; Rounds 0..19: f = ((c ^ d) & b) ^ d, k = 0x5A827999
    mov eax, r10d
    xor eax, r11d
    and eax, r9d
    xor eax, r11d
    mov edx, 0x5A827999
    jmp .mix
.r1:
    ; Rounds 20..39: f = b ^ c ^ d, k = 0x6ED9EBA1
    mov eax, r9d
    xor eax, r10d
    xor eax, r11d
    mov edx, 0x6ED9EBA1
    jmp .mix
.r2:
    ; Rounds 40..59: f = (b & c) | (d & (b | c)), k = 0x8F1BBCDC
    mov eax, r9d
    or  eax, r10d
    and eax, r11d
    mov ebx, r9d
    and ebx, r10d
    or  eax, ebx
    mov edx, 0x8F1BBCDC
.mix:
    mov ebx, r8d
    rol ebx, 5
    add eax, ebx
    add eax, r12d
    add eax, edx
    add eax, [rsp + rcx*4]

    mov r12d, r11d              ; e = d
    mov r11d, r10d              ; d = c
    mov r10d, r9d               ; c = rol32(b, 30)
    rol r10d, 30
    mov r9d, r8d                ; b = a
    mov r8d, eax                ; a = temp

    inc ecx
    cmp ecx, 80
    jb .round

    add [rdi + 0],  r8d
    add [rdi + 4],  r9d
    add [rdi + 8],  r10d
    add [rdi + 12], r11d
    add [rdi + 16], r12d

    add rsp, 320
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; sha1_oneshot(rdi=data, rsi=len, rdx=out20)
; Standard FIPS 180-4 SHA-1 hashing, outputs 20 bytes big-endian.
; ----------------------------------------------------------------------------
sha1_oneshot:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 96                 ; [rsp..rsp+19]=state, [rsp+32..rsp+95]=block64

    mov r12, rdi                ; data
    mov r13, rsi                ; rem len
    mov r14, rdx                ; out20
    mov r15, rsi                ; original len (for bit length)

    ; Initialize H0..H4
    mov dword [rsp + 0],  0x67452301
    mov dword [rsp + 4],  0xEFCDAB89
    mov dword [rsp + 8],  0x98BADCFE
    mov dword [rsp + 12], 0x10325476
    mov dword [rsp + 16], 0xC3D2E1F0

    ; Process full 64-byte blocks directly
.full_blocks:
    cmp r13, 64
    jb .pad
    mov rdi, rsp
    mov rsi, r12
    call sha1_compress
    add r12, 64
    sub r13, 64
    jmp .full_blocks

.pad:
    ; Zero 64-byte scratch block
    lea rdi, [rsp + 32]
    mov esi, 64
    call mem_zero

    ; Copy remaining bytes (0..63)
    test r13, r13
    jz .put_80
    lea rdi, [rsp + 32]
    mov rsi, r12
    mov rdx, r13
    call mem_copy
.put_80:
    mov byte [rsp + 32 + r13], 0x80

    ; If rem >= 56, compress this block and start a fresh block for length
    cmp r13, 56
    jb .write_len
    mov rdi, rsp
    lea rsi, [rsp + 32]
    call sha1_compress
    lea rdi, [rsp + 32]
    mov esi, 64
    call mem_zero

.write_len:
    mov rax, r15
    shl rax, 3                  ; bit length = len * 8
    bswap rax
    mov [rsp + 32 + 56], rax

    mov rdi, rsp
    lea rsi, [rsp + 32]
    call sha1_compress

    ; Emit 20 bytes big-endian
    xor ecx, ecx
.out_loop:
    mov eax, [rsp + rcx*4]
    bswap eax
    mov [r14 + rcx*4], eax
    inc ecx
    cmp ecx, 5
    jb .out_loop

    add rsp, 96
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; 2. RFC 4648 Base64 Encoder
; ============================================================================

; ----------------------------------------------------------------------------
; base64_encode(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = encoded_len
; NUL-terminates dst if space permits.
; ----------------------------------------------------------------------------
base64_encode:
    push rbx
    lea r9, [rel b64_table]
    xor r8, r8                  ; out_pos = 0
    xor r10, r10                ; in_pos = 0

.triples:
    lea rax, [r10 + 3]
    cmp rax, rsi
    ja .tail
    lea rax, [r8 + 4]
    cmp rax, rcx
    ja .done

    movzx eax, byte [rdi + r10]
    shl eax, 16
    movzx ebx, byte [rdi + r10 + 1]
    shl ebx, 8
    or  eax, ebx
    movzx ebx, byte [rdi + r10 + 2]
    or  eax, ebx

    mov ebx, eax
    shr ebx, 18
    and ebx, 63
    mov bl, [r9 + rbx]
    mov [rdx + r8], bl

    mov ebx, eax
    shr ebx, 12
    and ebx, 63
    mov bl, [r9 + rbx]
    mov [rdx + r8 + 1], bl

    mov ebx, eax
    shr ebx, 6
    and ebx, 63
    mov bl, [r9 + rbx]
    mov [rdx + r8 + 2], bl

    and eax, 63
    mov al, [r9 + rax]
    mov [rdx + r8 + 3], al

    add r10, 3
    add r8, 4
    jmp .triples

.tail:
    mov r11, rsi
    sub r11, r10                ; remaining = 0, 1, or 2
    test r11, r11
    jz .done
    lea rax, [r8 + 4]
    cmp rax, rcx
    ja .done

    cmp r11, 1
    jne .rem2

    ; 1 remaining byte
    movzx eax, byte [rdi + r10]
    mov ebx, eax
    shr ebx, 2
    mov bl, [r9 + rbx]
    mov [rdx + r8], bl
    and eax, 3
    shl eax, 4
    mov al, [r9 + rax]
    mov [rdx + r8 + 1], al
    mov byte [rdx + r8 + 2], '='
    mov byte [rdx + r8 + 3], '='
    add r8, 4
    jmp .done

.rem2:
    ; 2 remaining bytes
    movzx eax, byte [rdi + r10]
    shl eax, 8
    movzx ebx, byte [rdi + r10 + 1]
    or  eax, ebx

    mov ebx, eax
    shr ebx, 10
    and ebx, 63
    mov bl, [r9 + rbx]
    mov [rdx + r8], bl

    mov ebx, eax
    shr ebx, 4
    and ebx, 63
    mov bl, [r9 + rbx]
    mov [rdx + r8 + 1], bl

    and eax, 15
    shl eax, 2
    mov al, [r9 + rax]
    mov [rdx + r8 + 2], al
    mov byte [rdx + r8 + 3], '='
    add r8, 4

.done:
    cmp r8, rcx
    jae .no_nul
    mov byte [rdx + r8], 0
.no_nul:
    mov rax, r8
    pop rbx
    ret

; ============================================================================
; 3. Socket, Buffer & JSON Helpers
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_send_all(rdi=fd, rsi=buf, rdx=len) -> rax = 0 ok, -1 err
; Uses sys_sendto with MSG_NOSIGNAL to avoid SIGPIPE on abrupt peer close.
; ----------------------------------------------------------------------------
cdp_send_all:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
.loop:
    test r13, r13
    jz .ok
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov ecx, MSG_NOSIGNAL
    xor r8d, r8d
    xor r9d, r9d
    call sys_sendto
    cmp rax, -EINTR
    je .loop
    cmp rax, -EAGAIN
    je .loop
    test rax, rax
    jle .err
    add r12, rax
    sub r13, rax
    jmp .loop
.ok:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; buf_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=len) -> rax = new_pos
; ----------------------------------------------------------------------------
buf_append:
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
    lea rdi, [rdi + rsi]
    mov rsi, rcx
    mov rdx, r8
    call mem_copy
    pop r8
    pop rsi
    lea rax, [rsi + r8]
    ret
.done:
    mov rax, rsi
    ret

; ----------------------------------------------------------------------------
; buf_append_cstr(rdi=dst, rsi=pos, rdx=cap, rcx=cstr) -> rax = new_pos
; ----------------------------------------------------------------------------
buf_append_cstr:
    push rdi
    push rsi
    push rdx
    push rcx
    mov rdi, rcx
    call str_len
    mov r8, rax
    pop rcx
    pop rdx
    pop rsi
    pop rdi
    jmp buf_append

; ----------------------------------------------------------------------------
; buf_append_i64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
; ----------------------------------------------------------------------------
buf_append_i64:
    push rbx
    push r12
    push r13
    sub rsp, 32
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rcx
    mov rsi, rsp
    call i64_to_dec
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    mov rcx, rsp
    mov r8, rax
    call buf_append
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; buf_append_u64(rdi=dst, rsi=pos, rdx=cap, rcx=val) -> rax = new_pos
; ----------------------------------------------------------------------------
buf_append_u64:
    push rbx
    push r12
    push r13
    sub rsp, 32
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
    call buf_append
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; json_escape_append(rdi=dst, rsi=pos, rdx=cap, rcx=src, r8=src_len) -> rax = new_pos
; Escapes JSON string content without surrounding quotes.
; ----------------------------------------------------------------------------
json_escape_append:
    test rcx, rcx
    jz .ret_pos
    test r8, r8
    jz .ret_pos
    push rbx
    lea r11, [rel hex_digits_lc]
    xor r9, r9                  ; i = 0
.loop:
    cmp r9, r8
    jae .done
    movzx eax, byte [rcx + r9]
    cmp al, '"'
    je .esc_simple
    cmp al, '\'
    je .esc_simple
    cmp al, 10
    je .esc_n
    cmp al, 13
    je .esc_r
    cmp al, 9
    je .esc_t
    cmp al, 8
    je .esc_b
    cmp al, 12
    je .esc_f
    cmp al, 0x20
    jb .esc_ctrl
    ; Ordinary byte
    cmp rsi, rdx
    jae .done
    mov [rdi + rsi], al
    inc rsi
    jmp .next
.esc_n:
    mov al, 'n'
    jmp .esc_simple
.esc_r:
    mov al, 'r'
    jmp .esc_simple
.esc_t:
    mov al, 't'
    jmp .esc_simple
.esc_b:
    mov al, 'b'
    jmp .esc_simple
.esc_f:
    mov al, 'f'
.esc_simple:
    lea r10, [rsi + 2]
    cmp r10, rdx
    ja .done
    mov byte [rdi + rsi], '\'
    mov [rdi + rsi + 1], al
    add rsi, 2
    jmp .next
.esc_ctrl:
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
; json_skip_ws(rdi=buf, rsi=len, rdx=pos) -> rax = new_pos
; ----------------------------------------------------------------------------
json_skip_ws:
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
; json_skip_str(rdi=buf, rsi=len, rdx=pos) -> rax = pos after closing '"'
; Assumes buf[pos] == '"'.
; ----------------------------------------------------------------------------
json_skip_str:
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
; json_skip_value(rdi=buf, rsi=len, rdx=pos) -> rax = pos after value
; ----------------------------------------------------------------------------
json_skip_value:
    call json_skip_ws
    cmp rax, rsi
    jae .done
    movzx ecx, byte [rdi + rax]
    cmp cl, '"'
    jne .chk_nest
    mov rdx, rax
    jmp json_skip_str
.chk_nest:
    cmp cl, '{'
    je .nested
    cmp cl, '['
    je .nested
    ; Primitive token (number, true, false, null)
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
    mov r8d, 1                  ; depth = 1
    inc rax
.nloop:
    cmp rax, rsi
    jae .done
    test r8d, r8d
    jz .done
    movzx ecx, byte [rdi + rax]
    cmp cl, '"'
    jne .n_not_str
    push r8
    mov rdx, rax
    call json_skip_str
    pop r8
    jmp .nloop
.n_not_str:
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
; json_find_key_in_obj(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> rax = value offset or -1
; Only matches top-level keys of the JSON object starting at obj.
; ----------------------------------------------------------------------------
json_find_key_in_obj:
    test rdi, rdi
    jz .nf_early
    test rsi, rsi
    jz .nf_early
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; obj
    mov r12, rsi                ; len
    mov r13, rdx                ; key
    mov r14, rcx                ; key_len

    xor edx, edx
    call json_skip_ws
    cmp rax, r12
    jae .not_found
    cmp byte [rbx + rax], '{'
    jne .not_found
    inc rax                     ; skip '{'

.pair:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call json_skip_ws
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

    ; Parse key bounds
    lea r15, [rax + 1]          ; key start
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call json_skip_str
    mov r8, rax
    sub r8, r15
    dec r8                      ; key content length (excluding closing '"')

    ; Expect ':'
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    push r8
    call json_skip_ws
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
    call json_skip_ws
    pop r8
    cmp rax, r12
    jae .not_found

    ; Compare key with target
    push rax                    ; save value offset
    lea rdi, [rbx + r15]
    mov rsi, r8
    mov rdx, r13
    mov rcx, r14
    call str_eq
    test rax, rax
    pop rax
    jnz .found

    ; Skip non-matching value
    mov rdi, rbx
    mov rsi, r12
    mov rdx, rax
    call json_skip_value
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
; json_parse_string(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap) -> rax = decoded_len or -1
; Decodes a JSON string literal, handling \", \\, \/, \n, \r, \t, \b, \f, \uXXXX.
; ----------------------------------------------------------------------------
json_parse_string:
    test rdi, rdi
    jz .fail_early
    test rcx, rcx
    jz .fail_early
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi                ; src
    mov r12, rsi                ; src_len
    mov r13, rdx                ; dst
    lea r14, [rcx - 1]          ; max writable bytes (reserve 1 for NUL)

    xor edx, edx
    call json_skip_ws
    cmp rax, r12
    jae .fail
    cmp byte [rbx + rax], '"'
    jne .fail
    inc rax                     ; skip opening '"'
    mov r15, rax                ; in_pos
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
    ; '"', '\', '/', or other -> emit literally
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
    ; Parse 4 hex digits
    push r8
    sub rsp, 16
    lea rdi, [rbx + r15]
    mov esi, 4
    mov rdx, rsp
    call hex_to_u64
    mov eax, [rsp]
    add rsp, 16
    pop r8
    add r15, 4
    ; Encode BMP codepoint as UTF-8
    cmp eax, 0x80
    jb .emit1
    cmp eax, 0x800
    jb .utf8_2
    lea rcx, [r8 + 3]
    cmp rcx, r14
    ja .loop
    mov ecx, eax
    shr ecx, 12
    or  ecx, 0xE0
    mov [r13 + r8], cl
    mov ecx, eax
    shr ecx, 6
    and ecx, 0x3F
    or  ecx, 0x80
    mov [r13 + r8 + 1], cl
    and eax, 0x3F
    or  eax, 0x80
    mov [r13 + r8 + 2], al
    add r8, 3
    jmp .loop
.utf8_2:
    lea rcx, [r8 + 2]
    cmp rcx, r14
    ja .loop
    mov ecx, eax
    shr ecx, 6
    or  ecx, 0xC0
    mov [r13 + r8], cl
    and eax, 0x3F
    or  eax, 0x80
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
; 4. RFC 6455 WebSocket Frame Writer
; ============================================================================

; ----------------------------------------------------------------------------
; ws_send_frame(rdi=fd, rsi=first_byte, rdx=payload, rcx=len) -> rax = 0 ok, -1 err
; Server frames are unmasked; supports 7-bit, 16-bit (126), and 64-bit (127) lengths.
; ----------------------------------------------------------------------------
ws_send_frame:
    push rbx
    push r12
    push r13
    sub rsp, 16                 ; frame header buffer (max 10 bytes)
    mov rbx, rdi                ; fd
    mov r12, rdx                ; payload
    mov r13, rcx                ; len

    mov [rsp], sil              ; FIN | opcode
    cmp r13, 126
    jb .len7
    cmp r13, 65536
    jb .len16

    ; 64-bit extended length (127 + BE64)
    mov byte [rsp + 1], 127
    mov rax, r13
    bswap rax
    mov [rsp + 2], rax
    mov edx, 10
    jmp .send_hdr

.len16:
    ; 16-bit extended length (126 + BE16)
    mov byte [rsp + 1], 126
    mov eax, r13d
    xchg al, ah
    mov [rsp + 2], ax
    mov edx, 4
    jmp .send_hdr

.len7:
    mov [rsp + 1], r13b
    mov edx, 2

.send_hdr:
    mov rdi, rbx
    mov rsi, rsp
    call cdp_send_all
    test rax, rax
    js .err

    test r13, r13
    jz .ok
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call cdp_send_all
    test rax, rax
    js .err
.ok:
    xor eax, eax
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; ws_send_text(rdi=fd, rsi=ptr, rdx=len) -> rax = 0 ok, -1 err
; ----------------------------------------------------------------------------
ws_send_text:
    mov rcx, rdx
    mov rdx, rsi
    mov esi, 0x81               ; FIN=1, opcode=Text(1)
    jmp ws_send_frame

; ============================================================================
; 5. CDP Server Lifecycle
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_init(rdi=cdp_ptr, rsi=port) -> rax = 0 ok, -1 err
; Binds strictly to 127.0.0.1:port with SO_REUSEADDR=1, allocates 256 KB IO buf.
; ----------------------------------------------------------------------------
cdp_init:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; [rsp..rsp+15]=sockaddr_in, [rsp+16]=optval

    mov rbx, rdi                ; cdp_ptr
    mov r12d, esi               ; port

    ; Zero & initialize defaults
    mov rdi, rbx
    mov esi, CDP_SIZE
    call mem_zero
    mov dword [rbx + CDP_LISTEN_FD], -1
    mov dword [rbx + CDP_CLIENT_FD], -1
    mov [rbx + CDP_PORT], r12d

    ; Allocate 256 KB IO buffer
    mov edi, CDP_IO_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + CDP_IO_BUF], rax
    mov qword [rbx + CDP_IO_CAP], CDP_IO_SIZE

    ; Create TCP socket
    mov edi, AF_INET
    mov esi, SOCK_STREAM
    xor edx, edx
    call sys_socket
    test rax, rax
    js .fail_buf
    mov r13d, eax               ; listen_fd

    ; setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &1, 4)
    mov dword [rsp + 16], 1
    mov edi, r13d
    mov esi, SOL_SOCKET
    mov edx, SO_REUSEADDR
    lea rcx, [rsp + 16]
    mov r8d, 4
    call sys_setsockopt

    ; sockaddr_in for 127.0.0.1:port
    mov qword [rsp], 0
    mov qword [rsp + 8], 0
    mov word [rsp], AF_INET
    mov eax, r12d
    xchg al, ah                 ; htons(port)
    mov [rsp + 2], ax
    mov dword [rsp + 4], 0x0100007F ; 127.0.0.1 strictly

    mov edi, r13d
    mov rsi, rsp
    mov edx, 16
    call sys_bind
    test rax, rax
    js .fail_fd

    mov edi, r13d
    mov esi, 16
    call sys_listen
    test rax, rax
    js .fail_fd

    mov [rbx + CDP_LISTEN_FD], r13d
    xor eax, eax
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

.fail_fd:
    mov edi, r13d
    call sys_close
.fail_buf:
    mov rdi, [rbx + CDP_IO_BUF]
    mov rsi, [rbx + CDP_IO_CAP]
    call mem_free_pages
    mov qword [rbx + CDP_IO_BUF], 0
    mov qword [rbx + CDP_IO_CAP], 0
.fail:
    mov rax, -1
    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_close(rdi=cdp_ptr)
; ----------------------------------------------------------------------------
cdp_close:
    push rbx
    mov rbx, rdi
    mov eax, [rbx + CDP_CLIENT_FD]
    test eax, eax
    js .no_client
    mov edi, eax
    call sys_close
    mov dword [rbx + CDP_CLIENT_FD], -1
    mov dword [rbx + CDP_IS_WS], 0
.no_client:
    mov eax, [rbx + CDP_LISTEN_FD]
    test eax, eax
    js .no_listen
    mov edi, eax
    call sys_close
    mov dword [rbx + CDP_LISTEN_FD], -1
.no_listen:
    mov rdi, [rbx + CDP_IO_BUF]
    test rdi, rdi
    jz .done
    mov rsi, [rbx + CDP_IO_CAP]
    call mem_free_pages
    mov qword [rbx + CDP_IO_BUF], 0
    mov qword [rbx + CDP_IO_CAP], 0
.done:
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_drop_client(rdi=cdp_ptr) - closes active WebSocket client cleanly
; ----------------------------------------------------------------------------
cdp_drop_client:
    push rbx
    mov rbx, rdi
    mov eax, [rbx + CDP_CLIENT_FD]
    test eax, eax
    js .done
    mov edi, eax
    call sys_close
    mov dword [rbx + CDP_CLIENT_FD], -1
    mov dword [rbx + CDP_IS_WS], 0
.done:
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_serve_once(rdi=cdp_ptr, rsi=state_ptr, rdx=timeout_ms) -> rax = 1 if active, 0 idle
; ----------------------------------------------------------------------------
cdp_serve_once:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 24                 ; [rsp..rsp+15]=pollfd[2]

    mov rbx, rdi                ; cdp_ptr
    mov r12, rsi                ; state_ptr

    mov eax, [rbx + CDP_LISTEN_FD]
    test eax, eax
    js .idle

    ; pollfd[0] = listen_fd
    mov [rsp + 0], eax
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov esi, 1                  ; nfds = 1

    ; pollfd[1] = client_fd if active
    mov r13d, [rbx + CDP_CLIENT_FD]
    test r13d, r13d
    js .do_poll
    mov [rsp + 8], r13d
    mov word [rsp + 12], POLLIN
    mov word [rsp + 14], 0
    mov esi, 2                  ; nfds = 2

.do_poll:
    mov rdi, rsp
    ; rdx already holds timeout_ms
    call sys_poll
    test rax, rax
    jle .idle

    xor r14d, r14d              ; handled = 0

    ; 1. Handle incoming connection on listen_fd
    test word [rsp + 6], POLLIN
    jz .chk_client
    mov edi, [rbx + CDP_LISTEN_FD]
    xor esi, esi
    xor edx, edx
    call sys_accept
    test rax, rax
    js .chk_client
    mov rdi, rbx
    mov rsi, r12
    mov edx, eax                ; new_fd
    call cdp_handle_new_conn
    mov r14d, 1

.chk_client:
    ; 2. Handle incoming WebSocket frame on existing client_fd (if unchanged)
    test r13d, r13d
    js .ret_handled
    cmp r13d, [rbx + CDP_CLIENT_FD]
    jne .ret_handled
    movzx eax, word [rsp + 14]
    test eax, POLLIN
    jnz .ws_read
    test eax, (POLLERR | POLLHUP)
    jz .ret_handled
    mov rdi, rbx
    call cdp_drop_client
    mov r14d, 1
    jmp .ret_handled

.ws_read:
    mov rdi, rbx
    mov rsi, r12
    call cdp_handle_ws_frame
    mov r14d, 1

.ret_handled:
    mov eax, r14d
    add rsp, 24
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.idle:
    xor eax, eax
    add rsp, 24
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; 6. HTTP Endpoints & WebSocket Upgrade Handshake
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_send_http_json(rdi=fd, rsi=tx_buf, rdx=body_ptr, rcx=body_len)
; Formats HTTP/1.1 200 OK JSON response headers and sends header + body.
; ----------------------------------------------------------------------------
cdp_send_http_json:
    push rbx
    push r12
    push r13
    sub rsp, 128                ; header scratch buffer
    mov rbx, rdi                ; fd
    mov r12, rdx                ; body_ptr
    mov r13, rcx                ; body_len

    mov rdi, rsp
    xor esi, esi
    mov edx, 128
    lea rcx, [rel http_200_pre]
    call buf_append_cstr

    mov rdi, rsp
    mov rsi, rax
    mov edx, 128
    mov rcx, r13
    call buf_append_u64

    mov rdi, rsp
    mov rsi, rax
    mov edx, 128
    lea rcx, [rel http_200_mid]
    call buf_append_cstr

    mov rdi, rbx
    mov rsi, rsp
    mov rdx, rax
    call cdp_send_all
    test rax, rax
    js .done

    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call cdp_send_all
.done:
    add rsp, 128
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_handle_new_conn(rdi=cdp_ptr, rsi=state_ptr, edx=new_fd)
; Reads HTTP request headers. Answers /json/version & /json/list and closes
; temp fd without disturbing an active WebSocket session. Upgrades WS requests
; and stores new_fd as CDP_CLIENT_FD.
; ----------------------------------------------------------------------------
cdp_handle_new_conn:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256                ; [0..7]=pollfd, [16..175]=ws_concat, [176..195]=sha1, [200..247]=b64

    mov rbx, rdi                ; cdp_ptr
    mov r12, rsi                ; state_ptr
    mov r13d, edx               ; new_fd

    mov r14, [rbx + CDP_IO_BUF] ; RX_BUF = CDP_IO_BUF + 0
    xor r15, r15                ; total_read = 0

    ; Read HTTP request headers up to 16 KB until "\r\n\r\n"
.read_hdr:
    cmp r15, 16380
    jae .parse_req
    mov [rsp + 0], r13d
    mov word [rsp + 4], POLLIN
    mov word [rsp + 6], 0
    mov rdi, rsp
    mov esi, 1
    mov edx, 2000               ; 2s timeout
    call sys_poll
    test rax, rax
    jle .close_temp

    mov edi, r13d
    lea rsi, [r14 + r15]
    mov edx, 16380
    sub rdx, r15
    call sys_read
    cmp rax, -EINTR
    je .read_hdr
    test rax, rax
    jle .parse_req
    add r15, rax
    mov byte [r14 + r15], 0

    ; Check for end of headers "\r\n\r\n"
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel hdr_crlfcrlf]
    mov ecx, 4
    call str_find_substr
    test rax, rax
    js .read_hdr

.parse_req:
    test r15, r15
    jz .close_temp

    ; Check for WebSocket upgrade ("Sec-WebSocket-Key:")
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel hdr_ws_key]
    mov ecx, hdr_ws_key_len
    call str_find_substr_ci
    test rax, rax
    jns .do_ws_upgrade

    ; Check GET /json/version
    cmp r15, req_json_ver_l + 1
    jb .chk_list
    mov rdi, r14
    lea rsi, [rel req_json_ver]
    mov edx, req_json_ver_l
    call str_casecmp
    test rax, rax
    jnz .chk_list
    movzx eax, byte [r14 + req_json_ver_l]
    cmp al, ' '
    je .serve_version
    cmp al, '?'
    je .serve_version

.chk_list:
    ; Check GET /json/list
    cmp r15, req_json_list_l + 1
    jb .chk_json_root
    mov rdi, r14
    lea rsi, [rel req_json_list]
    mov edx, req_json_list_l
    call str_casecmp
    test rax, rax
    jnz .chk_json_root
    movzx eax, byte [r14 + req_json_list_l]
    cmp al, ' '
    je .serve_list
    cmp al, '?'
    je .serve_list

.chk_json_root:
    ; Check GET /json (followed by ' ', '?', or '/')
    cmp r15, req_json_root_l + 1
    jb .serve_404
    mov rdi, r14
    lea rsi, [rel req_json_root]
    mov edx, req_json_root_l
    call str_casecmp
    test rax, rax
    jnz .serve_404
    movzx eax, byte [r14 + req_json_root_l]
    cmp al, ' '
    je .serve_list
    cmp al, '?'
    je .serve_list
    cmp al, '/'
    je .serve_list

.serve_404:
    mov edi, r13d
    lea rsi, [rel http_404_resp]
    mov edx, http_404_len
    call cdp_send_all
    jmp .close_temp

.serve_version:
    ; Build /json/version in TX_BUF
    mov r14, [rbx + CDP_IO_BUF]
    add r14, CDP_TX_OFF
    mov rdi, r14
    xor esi, esi
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_ver_pre]
    call buf_append_cstr
    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, [rbx + CDP_PORT]
    call buf_append_u64
    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_ws_suf]
    call buf_append_cstr

    mov edi, r13d
    mov rsi, r14
    mov rdx, r14
    mov rcx, rax
    call cdp_send_http_json
    jmp .close_temp

.serve_list:
    ; Build /json/list in TX_BUF
    mov r14, [rbx + CDP_IO_BUF]
    add r14, CDP_TX_OFF
    mov rdi, r14
    xor esi, esi
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_list_pre]
    call buf_append_cstr

    ; Escaped title
    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call json_escape_append

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_list_mid1]
    call buf_append_cstr

    ; Escaped URL
    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [r12 + BS_URL_BUF]
    mov r8d, [r12 + BS_URL_LEN]
    call json_escape_append

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_list_mid2]
    call buf_append_cstr

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, [rbx + CDP_PORT]
    call buf_append_u64

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel j_list_suf]
    call buf_append_cstr

    mov edi, r13d
    mov rsi, r14
    mov rdx, r14
    mov rcx, rax
    call cdp_send_http_json
    jmp .close_temp

.do_ws_upgrade:
    ; rax = offset of "Sec-WebSocket-Key:"
    add rax, hdr_ws_key_len
    ; Skip spaces/tabs
.ws_ws:
    cmp rax, r15
    jae .close_temp
    movzx ecx, byte [r14 + rax]
    cmp cl, ' '
    je .ws_ws_inc
    cmp cl, 9
    je .ws_ws_inc
    jmp .ws_key_start
.ws_ws_inc:
    inc rax
    jmp .ws_ws
.ws_key_start:
    mov r8, rax                 ; key start offset
.ws_key_end:
    cmp rax, r15
    jae .ws_key_done
    movzx ecx, byte [r14 + rax]
    cmp cl, 13
    je .ws_key_done
    cmp cl, 10
    je .ws_key_done
    cmp cl, ' '
    je .ws_key_done
    cmp cl, 9
    je .ws_key_done
    inc rax
    jmp .ws_key_end
.ws_key_done:
    sub rax, r8                 ; key_len
    test rax, rax
    jz .close_temp
    cmp rax, 120
    ja .close_temp

    ; Concatenate key + RFC 6455 GUID into [rsp+16]
    push rax
    lea rdi, [rsp + 24]         ; +8 due to push
    lea rsi, [r14 + r8]
    mov rdx, rax
    call mem_copy
    pop rax

    push rax
    lea rdi, [rsp + 24 + rax]
    lea rsi, [rel ws_guid]
    mov edx, ws_guid_len
    call mem_copy
    pop rax
    add rax, ws_guid_len

    ; SHA-1 -> [rsp+176]
    lea rdi, [rsp + 16]
    mov rsi, rax
    lea rdx, [rsp + 176]
    call sha1_oneshot

    ; Base64 -> [rsp+200]
    lea rdi, [rsp + 176]
    mov esi, 20
    lea rdx, [rsp + 200]
    mov ecx, 48
    call base64_encode
    mov r8, rax                 ; b64_len

    ; Format 101 Switching Protocols into TX_BUF
    mov r14, [rbx + CDP_IO_BUF]
    add r14, CDP_TX_OFF
    push r8
    mov rdi, r14
    xor esi, esi
    mov edx, CDP_TX_CAP
    lea rcx, [rel http_101_pre]
    call buf_append_cstr
    pop r8

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rsp + 200]
    call buf_append

    mov rdi, r14
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel http_crlfcrlf]
    call buf_append_cstr

    mov edi, r13d
    mov rsi, r14
    mov rdx, rax
    call cdp_send_all
    test rax, rax
    js .close_temp

    ; Replace any previous WS client with this new one
    mov rdi, rbx
    call cdp_drop_client
    mov [rbx + CDP_CLIENT_FD], r13d
    mov dword [rbx + CDP_IS_WS], 1
    jmp .done

.close_temp:
    mov edi, r13d
    call sys_close
.done:
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; 7. RFC 6455 WebSocket Frame Reader
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_handle_ws_frame(rdi=cdp_ptr, rsi=state_ptr)
; Reads one RFC 6455 frame from CDP_CLIENT_FD, unmasks if masked, handles
; Close (0x8), Ping (0x9), and Text (0x1 -> CDP JSON-RPC dispatch).
; ----------------------------------------------------------------------------
cdp_handle_ws_frame:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; [0..1]=hdr, [4..11]=extlen, [12..15]=mask4

    mov rbx, rdi                ; cdp_ptr
    mov r12, rsi                ; state_ptr
    mov r13d, [rbx + CDP_CLIENT_FD]

    ; Read 2-byte header
    mov edi, r13d
    mov rsi, rsp
    mov edx, 2
    call sys_read_full
    cmp rax, 2
    jne .drop

    movzx r14d, byte [rsp]      ; byte0: fin|opcode
    and r14d, 0x0F              ; opcode
    movzx eax, byte [rsp + 1]   ; byte1: mask|len7
    mov r15d, eax
    shr r15d, 7                 ; masked flag (0 or 1)
    and eax, 0x7F               ; len7

    cmp eax, 126
    je .ext16
    cmp eax, 127
    je .ext64
    mov r8, rax                 ; payload_len
    jmp .read_mask

.ext16:
    mov edi, r13d
    lea rsi, [rsp + 4]
    mov edx, 2
    call sys_read_full
    cmp rax, 2
    jne .drop
    movzx eax, word [rsp + 4]
    xchg al, ah
    mov r8, rax
    jmp .read_mask

.ext64:
    mov edi, r13d
    lea rsi, [rsp + 4]
    mov edx, 8
    call sys_read_full
    cmp rax, 8
    jne .drop
    mov r8, [rsp + 4]
    bswap r8

.read_mask:
    push r8                     ; save payload_len
    test r15d, r15d
    jz .read_payload
    mov edi, r13d
    lea rsi, [rsp + 20]         ; rsp+12 + 8 (due to push r8)
    mov edx, 4
    call sys_read_full
    cmp rax, 4
    jne .drop_pop

.read_payload:
    pop r8                      ; payload_len
    cmp r8, CDP_RX_CAP - 1
    ja .drop

    mov r9, [rbx + CDP_IO_BUF]  ; RX_BUF
    test r8, r8
    jz .unmask_done

    push r8
    push r9
    mov edi, r13d
    mov rsi, r9
    mov rdx, r8
    call sys_read_full
    pop r9
    pop r8
    cmp rax, r8
    jne .drop

    ; Unmask in-place if masked
    test r15d, r15d
    jz .unmask_done
    xor rcx, rcx
.unmask:
    cmp rcx, r8
    jae .unmask_done
    mov rax, rcx
    and eax, 3
    mov al, [rsp + 12 + rax]
    xor [r9 + rcx], al
    inc rcx
    jmp .unmask

.unmask_done:
    mov byte [r9 + r8], 0

    ; Dispatch opcode
    cmp r14d, 0x8               ; Close
    je .op_close
    cmp r14d, 0x9               ; Ping
    je .op_ping
    cmp r14d, 0x1               ; Text
    je .op_text
    jmp .done

.op_close:
    mov word [rsp], 0x0088      ; FIN|Close (0x88), len=0 (0x00)
    mov edi, r13d
    mov rsi, rsp
    mov edx, 2
    call cdp_send_all
    jmp .drop

.op_ping:
    mov edi, r13d
    mov esi, 0x8A               ; FIN|Pong
    mov rdx, r9
    mov rcx, r8
    call ws_send_frame
    test rax, rax
    js .drop
    jmp .done

.op_text:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r9                 ; payload
    mov rcx, r8                 ; payload_len
    call cdp_dispatch_json
    jmp .done

.drop_pop:
    pop r8
.drop:
    mov rdi, rbx
    call cdp_drop_client
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; 8. CDP JSON-RPC Dispatcher
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_dispatch_json(rdi=cdp_ptr, rsi=state_ptr, rdx=json, rcx=json_len)
; Parses id, method, params and executes the corresponding CDP command.
; ----------------------------------------------------------------------------
cdp_dispatch_json:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Local stack layout (160 bytes, 16-byte aligned with 5 pushes + ret):
    ;   [rsp + 0]   qword: cmd_id
    ;   [rsp + 8]   qword: params_ptr
    ;   [rsp + 16]  qword: params_len
    ;   [rsp + 24]  qword: method_len
    ;   [rsp + 32]  qword: tmp_val0 (res_len / png_ptr)
    ;   [rsp + 40]  qword: tmp_val1 (png_len)
    ;   [rsp + 48]  qword: tmp_val2 (png_alloc)
    ;   [rsp + 56]  qword: tmp_val3 (b64_buf)
    ;   [rsp + 64]  qword: tmp_val4 (b64_cap)
    ;   [rsp + 72]  qword: tx_buf
    ;   [rsp + 80]  80 bytes: method_buf
    sub rsp, 160

    mov rbx, rdi                ; cdp_ptr
    mov r12, rsi                ; state_ptr
    mov r13, rdx                ; json
    mov r14, rcx                ; json_len

    mov qword [rsp + 0], 0      ; default id = 0
    mov qword [rsp + 8], 0      ; params_ptr = 0
    mov qword [rsp + 16], 0     ; params_len = 0
    mov qword [rsp + 24], 0     ; method_len = 0

    mov rax, [rbx + CDP_IO_BUF]
    add rax, CDP_TX_OFF
    mov [rsp + 72], rax         ; tx_buf

    ; 1. Extract "id"
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_id]
    mov ecx, 2
    call json_find_key_in_obj
    test rax, rax
    js .find_method
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 0]
    call dec_to_i64

.find_method:
    ; 2. Extract "method"
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_method]
    mov ecx, 6
    call json_find_key_in_obj
    test rax, rax
    js .done
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 80]
    mov ecx, 80
    call json_parse_string
    test rax, rax
    js .done
    mov [rsp + 24], rax         ; method_len

    ; 3. Locate "params" object (optional)
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_params]
    mov ecx, 6
    call json_find_key_in_obj
    test rax, rax
    js .begin_resp
    lea rcx, [r13 + rax]
    mov [rsp + 8], rcx          ; params_ptr
    mov rcx, r14
    sub rcx, rax
    mov [rsp + 16], rcx         ; params_len

.begin_resp:
    ; Start standard TX_BUF response prefix: '{"id":<ID>'
    mov rdi, [rsp + 72]
    xor esi, esi
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_id_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [rsp + 0]
    call buf_append_i64
    mov r15, rax                ; r15 = tx_pos

    ; Match method name
    ; 1) Browser.getVersion
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_browser_ver]
    mov ecx, m_browser_ver_l
    call str_eq
    test rax, rax
    jnz .h_browser_ver

    ; 2) Target.getTargets
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_get_targets]
    mov ecx, m_get_targets_l
    call str_eq
    test rax, rax
    jnz .h_get_targets

    ; 3) Target.attachToTarget
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_attach_tgt]
    mov ecx, m_attach_tgt_l
    call str_eq
    test rax, rax
    jnz .h_attach_tgt

    ; 4) Page.enable
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_enable]
    mov ecx, m_page_enable_l
    call str_eq
    test rax, rax
    jnz .h_page_enable

    ; 5) Page.navigate
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_nav]
    mov ecx, m_page_nav_l
    call str_eq
    test rax, rax
    jnz .h_page_nav

    ; 6) Page.captureScreenshot
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_shot]
    mov ecx, m_page_shot_l
    call str_eq
    test rax, rax
    jnz .h_page_shot

    ; 7) DOM.getDocument
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_doc]
    mov ecx, m_dom_doc_l
    call str_eq
    test rax, rax
    jnz .h_dom_doc

    ; 8) DOM.querySelector
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_qs]
    mov ecx, m_dom_qs_l
    call str_eq
    test rax, rax
    jnz .h_dom_qs

    ; 9) DOM.querySelectorAll
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_qsa]
    mov ecx, m_dom_qsa_l
    call str_eq
    test rax, rax
    jnz .h_dom_qsa

    ; 10) DOM.getOuterHTML
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_outer]
    mov ecx, m_dom_outer_l
    call str_eq
    test rax, rax
    jnz .h_dom_outer

    ; 11) Runtime.evaluate
    lea rdi, [rsp + 80]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_rt_eval]
    mov ecx, m_rt_eval_l
    call str_eq
    test rax, rax
    jnz .h_rt_eval

    ; 12) Unknown method -> -32601
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_err_notfound]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 1: Browser.getVersion ---
.h_browser_ver:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_browser_ver]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 2: Target.getTargets ---
.h_get_targets:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    call json_escape_append
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_mid]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [r12 + BS_URL_BUF]
    mov r8d, [r12 + BS_URL_LEN]
    call json_escape_append
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 3: Target.attachToTarget ---
.h_attach_tgt:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_attach_tgt]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 4: Page.enable ---
.h_page_enable:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_empty_res]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 5: Page.navigate ---
.h_page_nav:
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_url]
    mov ecx, 3
    call json_find_key_in_obj
    test rax, rax
    js .nav_reply
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; url buffer
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, URL_MAX_LEN
    call json_parse_string
    test rax, rax
    jle .nav_reply
    mov rdi, r12                ; state_ptr
    mov rsi, r13                ; url_ptr
    mov rdx, rax                ; url_len
    call browser_navigate
.nav_reply:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_nav_res]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 6: Page.captureScreenshot ---
.h_page_shot:
    ; Repaint without chrome (draw_chrome = 0)
    mov rdi, r12
    xor esi, esi
    call layout_paint

    mov qword [rsp + 32], 0     ; png_ptr
    mov qword [rsp + 40], 0     ; png_len
    mov qword [rsp + 48], 0     ; png_alloc

    mov rdi, [r12 + BS_FB + FB_PIXELS]
    test rdi, rdi
    jz .shot_fail
    mov esi, [r12 + BS_FB + FB_WIDTH]
    mov edx, [r12 + BS_FB + FB_HEIGHT]
    mov ecx, [r12 + BS_FB + FB_STRIDE]
    test esi, esi
    jz .shot_fail
    test edx, edx
    jz .shot_fail
    lea r8, [rsp + 32]          ; &png_ptr
    lea r9, [rsp + 40]          ; &png_len
    lea rax, [rsp + 48]         ; &png_alloc
    sub rsp, 16                 ; 7th arg at [rsp] -> [rsp+8] in callee; keeps 16B align
    mov [rsp], rax
    call png_encode
    add rsp, 16

    test rax, rax
    jnz .shot_fail_png
    mov r13, [rsp + 32]         ; png_ptr
    mov r14, [rsp + 40]         ; png_len
    test r13, r13
    jz .shot_fail_png
    test r14, r14
    jz .shot_fail_png

    ; Allocate Base64 + JSON response buffer: (png_len * 4 / 3) + 256
    mov rax, r14
    add rax, 2
    xor edx, edx
    mov rcx, 3
    div rcx
    shl rax, 2
    add rax, 256
    mov [rsp + 64], rax         ; b64_cap
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .shot_fail_png
    mov [rsp + 56], rax         ; b64_buf

    ; Build '{"id":ID,"result":{"data":"' + base64 + '"}}'
    mov rdi, rax
    xor esi, esi
    mov rdx, [rsp + 64]
    lea rcx, [rel r_id_pre]
    call buf_append_cstr
    mov rdi, [rsp + 56]
    mov rsi, rax
    mov rdx, [rsp + 64]
    mov rcx, [rsp + 0]
    call buf_append_i64
    mov rdi, [rsp + 56]
    mov rsi, rax
    mov rdx, [rsp + 64]
    lea rcx, [rel r_shot_pre]
    call buf_append_cstr
    mov r15, rax                ; current pos in b64_buf

    mov rdi, r13                ; png_ptr
    mov rsi, r14                ; png_len
    mov rdx, [rsp + 56]
    add rdx, r15                ; dst
    mov rcx, [rsp + 64]
    sub rcx, r15
    sub rcx, 16                 ; leave room for suffix
    call base64_encode
    add r15, rax

    mov rdi, [rsp + 56]
    mov rsi, r15
    mov rdx, [rsp + 64]
    lea rcx, [rel r_shot_suf]
    call buf_append_cstr
    mov r15, rax

    ; Send via WebSocket (uses 64-bit extended length when >= 65536)
    mov edi, [rbx + CDP_CLIENT_FD]
    mov rsi, [rsp + 56]
    mov rdx, r15
    call ws_send_text
    test rax, rax
    jns .shot_free
    mov rdi, rbx
    call cdp_drop_client
.shot_free:

    ; Free Base64 buffer and PNG buffer
    mov rdi, [rsp + 56]
    mov rsi, [rsp + 64]
    call mem_free_pages
    mov rdi, [rsp + 32]
    mov rsi, [rsp + 48]
    call mem_free_pages
    jmp .done

.shot_fail_png:
    mov rdi, [rsp + 32]
    test rdi, rdi
    jz .shot_fail
    mov rsi, [rsp + 48]
    call mem_free_pages
.shot_fail:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_shot_err]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 7: DOM.getDocument ---
.h_dom_doc:
    ; Count direct children of root node 0
    xor r13d, r13d              ; child_count = 0
    mov rax, [r12 + BS_DOC + DOC_NODES_PTR]
    test rax, rax
    jz .doc_emit
    mov ecx, [r12 + BS_DOC + DOC_NODE_COUNT]
    test ecx, ecx
    jz .doc_emit
    mov edx, [rax + NODE_FIRST_CHILD]
.doc_cnt_loop:
    test edx, edx
    js .doc_emit
    cmp edx, ecx
    jae .doc_emit
    cmp r13d, ecx
    jae .doc_emit
    inc r13d
    mov r8, rdx
    shl r8, 7                   ; * NODE_SIZE (128)
    mov edx, [rax + r8 + NODE_NEXT_SIBLING]
    jmp .doc_cnt_loop

.doc_emit:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_doc_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_doc_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 8: DOM.querySelector ---
.h_dom_qs:
    xor r13d, r13d              ; default nodeId = 0
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_selector]
    mov ecx, 8
    call json_find_key_in_obj
    test rax, rax
    js .qs_emit
    mov r14, [rbx + CDP_IO_BUF]
    add r14, CDP_TMP_OFF
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r14
    mov ecx, 4096
    call json_parse_string
    test rax, rax
    jle .qs_emit

    lea rdi, [r12 + BS_DOC]
    mov rsi, r14
    mov rdx, rax
    call dom_query_selector
    test rax, rax
    js .qs_emit
    lea r13d, [eax + 1]         ; nodeId = idx + 1

.qs_emit:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_qs_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_qs_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 9: DOM.querySelectorAll ---
.h_dom_qsa:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_qsa_pre]
    call buf_append_cstr
    mov r15, rax

    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_selector]
    mov ecx, 8
    call json_find_key_in_obj
    test rax, rax
    js .qsa_close

    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; selector buf (4 KB)
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, 4096
    call json_parse_string
    test rax, rax
    jle .qsa_close

    lea r14, [r13 + 4096]       ; out_dword_arr (up to 1024 dwords)
    lea rdi, [r12 + BS_DOC]
    mov rsi, r13
    mov rdx, rax
    mov rcx, r14
    mov r8d, 1024
    call dom_query_selector_all
    test rax, rax
    jle .qsa_close
    cmp rax, 1024
    jbe .qsa_cnt_ok
    mov eax, 1024
.qsa_cnt_ok:
    mov r13, rax                ; count
    xor r8, r8                  ; i = 0
.qsa_loop:
    cmp r8, r13
    jae .qsa_close
    test r8, r8
    jz .qsa_no_comma
    mov rdi, [rsp + 72]
    cmp r15, CDP_TX_CAP
    jae .qsa_close
    mov byte [rdi + r15], ','
    inc r15
.qsa_no_comma:
    push r8
    mov ecx, [r14 + r8*4]
    inc ecx                     ; nodeId = idx + 1
    mov rdi, [rsp + 80]         ; [rsp+72] + 8
    mov rsi, r15
    mov edx, CDP_TX_CAP
    call buf_append_u64
    mov r15, rax
    pop r8
    inc r8
    jmp .qsa_loop

.qsa_close:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_qsa_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 10: DOM.getOuterHTML ---
.h_dom_outer:
    mov qword [rsp + 32], 1     ; default nodeId = 1 -> node_idx = 0
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_nodeId]
    mov ecx, 6
    call json_find_key_in_obj
    test rax, rax
    js .outer_call
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    lea rdx, [rsp + 32]
    call dec_to_i64

.outer_call:
    mov rsi, [rsp + 32]
    dec rsi                     ; node_idx = nodeId - 1
    test rsi, rsi
    jns .outer_idx_ok
    xor esi, esi
.outer_idx_ok:
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF
    lea rdi, [r12 + BS_DOC]
    mov rdx, r13
    mov ecx, CDP_TMP_CAP - 1
    call dom_get_outer_html
    test rax, rax
    jns .outer_len_ok
    xor eax, eax
.outer_len_ok:
    cmp rax, CDP_TMP_CAP - 1
    jbe .outer_emit
    mov eax, CDP_TMP_CAP - 1
.outer_emit:
    mov r14, rax                ; html_len
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_outer_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, r13
    mov r8, r14
    call json_escape_append
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_outer_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Method 11: Runtime.evaluate ---
.h_rt_eval:
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; expr_buf (32 KB)
    lea r14, [r13 + 32768]      ; res_buf  (32 KB)
    mov qword [rsp + 32], 0     ; res_len = 0
    xor eax, eax                ; expr_len = 0

    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_expression]
    mov ecx, 10
    call json_find_key_in_obj
    test rax, rax
    js .eval_run
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, 32767
    call json_parse_string
    test rax, rax
    jns .eval_run
    xor eax, eax

.eval_run:
    lea rdi, [r12 + BS_DOC]
    mov rsi, r13                ; code_ptr
    mov rdx, rax                ; code_len
    mov rcx, r14                ; out_res_buf
    mov r8d, 32767              ; out_res_cap
    lea r9, [rsp + 32]          ; &res_len
    call js_eval
    mov [rsp + 40], rax         ; save js_eval status

    ; If JS mutated the DOM/styles, re-apply CSS & rebuild layout
    cmp dword [r12 + BS_DOC + DOC_DIRTY], 0
    je .eval_reply
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0

.eval_reply:
    mov rax, [rsp + 40]
    test rax, rax
    js .eval_exc

    ; Success: {"id":ID,"result":{"result":{"type":"string","value":"..."}}}
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_eval_ok_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, r14
    mov r8, [rsp + 32]
    call json_escape_append
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_eval_ok_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_exc:
    ; Exception: {"id":ID,"result":{"exceptionDetails":{"text":"..."}}}
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_eval_ex_pre]
    call buf_append_cstr
    mov rcx, r14
    mov r8, [rsp + 32]
    test r8, r8
    jnz .eval_exc_esc
    lea rcx, [rel r_eval_def_err]
    mov r8d, r_eval_def_err_l
.eval_exc_esc:
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    call json_escape_append
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_eval_ex_suf]
    call buf_append_cstr
    mov r15, rax

.send_tx:
    mov edi, [rbx + CDP_CLIENT_FD]
    mov rsi, [rsp + 72]
    mov rdx, r15
    call ws_send_text
    test rax, rax
    jns .done
    mov rdi, rbx
    call cdp_drop_client

.done:
    add rsp, 160
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
