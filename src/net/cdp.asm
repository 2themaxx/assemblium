; src/net/cdp.asm - Chrome DevTools Protocol (CDP) + RFC 6455 WebSocket + SHA-1 + Base64
; Assemblium - 100% Pure x86-64 Assembly Web Browser

%include "syscall.inc"
%include "abi.inc"

; Buffer layout inside the 2 MB demand-paged CDP_IO_BUF
%define CDP_IO_SIZE         2097152
%define CDP_RX_OFF          0
%define CDP_RX_CAP          1048576     ; 1 MB RX (handles large Playwright scripts)
%define CDP_TX_OFF          1048576
%define CDP_TX_CAP          524288      ; 512 KB TX
%define CDP_TMP_OFF         1572864
%define CDP_TMP_CAP         393216      ; 384 KB TMP (expr/inner/res 128 KB each)
%define CDP_EVT_OFF         1966080
%define CDP_EVT_CAP         131072      ; 128 KB dedicated CDP event buffer

; Local fields stored in reserved tail of CdpState (offsets 32..63 of CDP_SIZE=64)
%define CDP_NEXT_CTX_ID     32          ; dword: monotonically increasing context id
%define CDP_NEXT_LOADER     36          ; dword: monotonically increasing loader id
%define CDP_IS_BROWSER      40          ; dword: 1 if connected via /devtools/browser/*
%define CDP_EVENTS_ENABLED  44          ; dword: 1 if lifecycle/runtime events active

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
extern devtools_apply_style_edit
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
j_ver_pre:      db '{"Browser":"Assemblium/0.9.1","Protocol-Version":"1.3",'
                db '"User-Agent":"Assemblium/0.9 (x86_64; Pure ASM)",'
                db '"V8-Version":"0.9.1-asm",'
                db '"webSocketDebuggerUrl":"ws://127.0.0.1:', 0
j_ver_ws_suf:   db '/devtools/browser/1"}', 0

; /json/list fragments
j_list_pre:     db '[{"description":"","devtoolsFrontendUrl":"","id":"PAGE1","title":"', 0
j_list_mid1:    db '","type":"page","url":"', 0
j_list_mid2:    db '","webSocketDebuggerUrl":"ws://127.0.0.1:', 0
j_list_suf:     db '/devtools/page/1"}]', 0

s_dev_browser:  db "/devtools/browser"
s_dev_browser_l equ $ - s_dev_browser
s_def_title:    db "Assemblium"
s_def_title_l   equ $ - s_def_title
s_about_blank:  db "about:blank"
s_about_blank_l equ $ - s_about_blank

; JSON-RPC keys
k_id:           db "id"
k_method:       db "method"
k_params:       db "params"
k_sessionId:    db "sessionId"
k_url:          db "url"
k_selector:     db "selector"
k_nodeId:       db "nodeId"
k_expression:   db "expression"
k_fn_decl:      db "functionDeclaration"
k_ret_by_val:   db "returnByValue"
k_world_name:   db "worldName"
k_edits:        db "edits"
k_text:         db "text"

; CDP method names
m_browser_ver:  db "Browser.getVersion"
m_browser_ver_l equ $ - m_browser_ver
m_browser_ctxs: db "Browser.getBrowserContexts"
m_browser_ctxs_l equ $ - m_browser_ctxs
m_set_auto_att: db "Target.setAutoAttach"
m_set_auto_att_l equ $ - m_set_auto_att
m_set_discover: db "Target.setDiscoverTargets"
m_set_discover_l equ $ - m_set_discover
m_get_targets:  db "Target.getTargets"
m_get_targets_l equ $ - m_get_targets
m_get_tgt_info: db "Target.getTargetInfo"
m_get_tgt_info_l equ $ - m_get_tgt_info
m_attach_tgt:   db "Target.attachToTarget"
m_attach_tgt_l  equ $ - m_attach_tgt
m_page_enable:  db "Page.enable"
m_page_enable_l equ $ - m_page_enable
m_page_ftree:   db "Page.getFrameTree"
m_page_ftree_l  equ $ - m_page_ftree
m_page_lce:     db "Page.setLifecycleEventsEnabled"
m_page_lce_l    equ $ - m_page_lce
m_page_addscr:  db "Page.addScriptToEvaluateOnNewDocument"
m_page_addscr_l equ $ - m_page_addscr
m_page_isow:    db "Page.createIsolatedWorld"
m_page_isow_l   equ $ - m_page_isow
m_page_metrics: db "Page.getLayoutMetrics"
m_page_metrics_l equ $ - m_page_metrics
m_page_nav:     db "Page.navigate"
m_page_nav_l    equ $ - m_page_nav
m_page_shot:    db "Page.captureScreenshot"
m_page_shot_l   equ $ - m_page_shot
m_rt_enable:    db "Runtime.enable"
m_rt_enable_l   equ $ - m_rt_enable
m_rt_eval:      db "Runtime.evaluate"
m_rt_eval_l     equ $ - m_rt_eval
m_rt_callfn:    db "Runtime.callFunctionOn"
m_rt_callfn_l   equ $ - m_rt_callfn
m_dom_doc:      db "DOM.getDocument"
m_dom_doc_l     equ $ - m_dom_doc
m_dom_qs:       db "DOM.querySelector"
m_dom_qs_l      equ $ - m_dom_qs
m_dom_qsa:      db "DOM.querySelectorAll"
m_dom_qsa_l     equ $ - m_dom_qsa
m_dom_outer:    db "DOM.getOuterHTML"
m_dom_outer_l   equ $ - m_dom_outer
m_css_set_txt:  db "CSS.setStyleTexts"
m_css_set_txt_l equ $ - m_css_set_txt

; Playwright expression pattern detectors
p_commonjs:     db "__commonJS"
p_commonjs_l    equ $ - p_commonjs
p_util_eval:    db "utilityScript.evaluate("
p_util_eval_l   equ $ - p_util_eval
p_inner_width:  db "window.innerWidth"
p_inner_width_l equ $ - p_inner_width
p_h_result:     db "=> h.result"
p_h_result_l    equ $ - p_h_result
p_prep_shot:    db "inPagePrepareForScreenshots"
p_prep_shot_l   equ $ - p_prep_shot
p_fonts_ready:  db "document.fonts.ready"
p_fonts_ready_l equ $ - p_fonts_ready
p_cleanup_shot: db "__pwCleanupScreenshot"
p_cleanup_shot_l equ $ - p_cleanup_shot
p_doc_title:    db "document.title"
p_doc_title_l   equ $ - p_doc_title
p_arrow:        db "=>"
p_function:     db "function"
p_return:       db "return"
p_true:         db "true"
p_false:        db "false"
p_null:         db "null"
p_undefined:    db "undefined"

; CDP JSON response & event fragments
r_id_pre:       db '{"id":', 0
r_sid_mid:      db ',"sessionId":"', 0
r_quote:        db '"', 0
r_browser_ver:  db ',"result":{"protocolVersion":"1.3","product":"Assemblium/0.9.1",'
                db '"revision":"v0.9.1","userAgent":"Assemblium/0.9 (x86_64; Pure ASM)",'
                db '"jsVersion":"0.9.1-asm"}}', 0
r_browser_ctxs: db ',"result":{"browserContextIds":[]}}', 0
r_targets_pre:  db ',"result":{"targetInfos":[{"targetId":"PAGE1","type":"page","title":"', 0
r_tgt_info_pre: db ',"result":{"targetInfo":{"targetId":"PAGE1","type":"page","title":"', 0
r_targets_mid:  db '","url":"', 0
r_targets_suf:  db '","attached":true,"canAccessOpener":false,"browserContextId":"DEFAULT"}]}}', 0
r_tgt_info_suf: db '","attached":true,"canAccessOpener":false,"browserContextId":"DEFAULT"}}}', 0
r_attach_tgt:   db ',"result":{"sessionId":"S1"}}', 0
r_empty_res:    db ',"result":{}}', 0
r_addscr_res:   db ',"result":{"identifier":"1"}}', 0
r_isow_pre:     db ',"result":{"executionContextId":', 0
r_isow_suf:     db '}}', 0
r_ftree_pre:    db ',"result":{"frameTree":{"frame":{"id":"1","loaderId":"L1","url":"', 0
r_ftree_suf:    db '","domainAndRegistry":"","securityOrigin":"http://127.0.0.1",'
                db '"mimeType":"text/html","adFrameStatus":{"adFrameType":"none"},'
                db '"secureContextType":"Secure","crossOriginIsolatedContextType":"NotIsolated",'
                db '"gatedAPIFeatures":[]}}}}', 0
r_nav_pre:      db ',"result":{"frameId":"1","loaderId":"L', 0
r_nav_suf:      db '"}}', 0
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
r_css_styles:   db ',"result":{"styles":[]}}', 0

; Typed RemoteObject fragments
r_res_wrap_pre: db ',"result":{"result":', 0
r_res_wrap_suf: db '}}', 0
r_val_str_pre:  db '{"type":"string","value":"', 0
r_val_str_suf:  db '"}', 0
r_val_num_pre:  db '{"type":"number","value":', 0
r_val_num_suf:  db '}', 0
r_val_true:     db '{"type":"boolean","value":true}', 0
r_val_false:    db '{"type":"boolean","value":false}', 0
r_val_null:     db '{"type":"object","subtype":"null","value":null}', 0
r_val_undef:    db '{"type":"undefined"}', 0
r_val_util:     db ',"result":{"result":{"type":"object","objectId":"util-1"}}}', 0
r_val_vp:       db ',"result":{"result":{"type":"object","objectId":"vp-1"}}}', 0
r_val_obj:      db ',"result":{"result":{"type":"object","objectId":"obj-1"}}}', 0
r_val_undef_res: db ',"result":{"result":{"type":"undefined"}}}', 0
r_vp_json_p1:   db ',"result":{"result":{"type":"string","value":"{\"width\":', 0
r_vp_json_p2:   db ',\"height\":', 0
r_vp_json_p3:   db '}"}}}', 0
r_eval_ex_pre:  db ',"result":{"exceptionDetails":{"text":"', 0
r_eval_ex_suf:  db '"}}}', 0
r_eval_def_err: db "Evaluation error"
r_eval_def_err_l equ $ - r_eval_def_err

; Page.getLayoutMetrics fragments
r_met_p1:       db ',"result":{"layoutViewport":{"pageX":0,"pageY":0,"clientWidth":', 0
r_met_p2:       db ',"clientHeight":', 0
r_met_p3:       db '},"visualViewport":{"offsetX":0,"offsetY":0,"pageX":0,"pageY":0,"clientWidth":', 0
r_met_p4:       db ',"clientHeight":', 0
r_met_p5:       db ',"scale":1,"zoom":1},"contentSize":{"x":0,"y":0,"width":', 0
r_met_p6:       db ',"height":', 0
r_met_p7:       db '},"cssLayoutViewport":{"pageX":0,"pageY":0,"clientWidth":', 0
r_met_p8:       db ',"clientHeight":', 0
r_met_p9:       db '},"cssVisualViewport":{"offsetX":0,"offsetY":0,"pageX":0,"pageY":0,"clientWidth":', 0
r_met_p10:      db ',"clientHeight":', 0
r_met_p11:      db ',"scale":1,"zoom":1},"cssContentSize":{"x":0,"y":0,"width":', 0
r_met_p12:      db ',"height":', 0
r_met_p13:      db '}}}', 0

; CDP Event fragments
e_meth_pre:     db '{"method":"', 0
e_params_mid:   db '","params":', 0
e_params_sid:   db ',"params":', 0
e_close_obj:    db '}', 0

ev_attached:    db "Target.attachedToTarget", 0
ev_tgt_created: db "Target.targetCreated", 0
ev_exec_ctx:    db "Runtime.executionContextCreated", 0
ev_f_start:     db "Page.frameStartedLoading", 0
ev_f_nav:       db "Page.frameNavigated", 0
ev_dcl:         db "Page.domContentEventFired", 0
ev_load:        db "Page.loadEventFired", 0
ev_lifecycle:   db "Page.lifecycleEvent", 0
ev_f_stop:      db "Page.frameStoppedLoading", 0

ep_att_p1:      db '{"sessionId":"S1","targetInfo":{"targetId":"PAGE1","type":"page","title":"', 0
ep_att_p2:      db '","url":"', 0
ep_att_p3:      db '","attached":true,"canAccessOpener":false,"browserContextId":"DEFAULT"},"waitingForDebugger":false}', 0
ep_tc_p1:       db '{"targetInfo":{"targetId":"PAGE1","type":"page","title":"', 0
ep_tc_p3:       db '","attached":true,"canAccessOpener":false,"browserContextId":"DEFAULT"}}', 0

ep_ctx_p1:      db '{"context":{"id":', 0
ep_ctx_p2:      db ',"origin":"http://127.0.0.1","name":"', 0
ep_ctx_p3:      db '","uniqueId":"', 0
ep_ctx_p4_def:  db '.1","auxData":{"isDefault":true,"type":"default","frameId":"1"}}}', 0
ep_ctx_p4_iso:  db '.1","auxData":{"isDefault":false,"type":"isolated","frameId":"1"}}}', 0

ep_f_frame1:    db '{"frameId":"1"}', 0
ep_fnav_p1:     db '{"frame":{"id":"1","loaderId":"L', 0
ep_fnav_p2:     db '","url":"', 0
ep_fnav_p3:     db '","mimeType":"text/html","securityOrigin":"http://127.0.0.1"}}', 0
ep_ts_dcl:      db '{"timestamp":1.0}', 0
ep_ts_load:     db '{"timestamp":1.1}', 0
ep_lc_dcl_p1:   db '{"frameId":"1","loaderId":"L', 0
ep_lc_dcl_p2:   db '","name":"DOMContentLoaded","timestamp":1.0}', 0
ep_lc_load_p2:  db '","name":"load","timestamp":1.1}', 0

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

    ; setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &1, 4) to prevent Nagle+Delayed-ACK stalls
    mov dword [rsp + 16], 1
    mov edi, r13d
    mov esi, IPPROTO_TCP
    mov edx, TCP_NODELAY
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
    mov r14d, eax               ; save accepted new_fd
    mov dword [rsp + 16], 1     ; reuse 4 bytes of stack scratch for optval=1
    mov edi, r14d
    mov esi, IPPROTO_TCP
    mov edx, TCP_NODELAY
    lea rcx, [rsp + 16]
    mov r8d, 4
    call sys_setsockopt
    mov rdi, rbx
    mov rsi, r12
    mov edx, r14d               ; new_fd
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

    ; Check GET /json/version (allow ' ', '?', or '/' — Playwright fetches /json/version/)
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
    cmp al, '/'
    je .serve_version

.chk_list:
    ; Check GET /json/list (allow ' ', '?', or '/')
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
    cmp al, '/'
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
    lea rcx, [rel j_ver_ws_suf]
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

    ; Detect whether upgrade path is /devtools/browser/* before overwriting r14
    push rax
    sub rsp, 8                  ; keep 16-byte stack alignment for call
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel s_dev_browser]
    mov ecx, s_dev_browser_l
    call str_find_substr
    mov dword [rsp + 24], 0     ; [rsp+8] before push+sub = is_browser flag
    test rax, rax
    js .ws_not_browser
    mov dword [rsp + 24], 1
.ws_not_browser:
    add rsp, 8
    pop rax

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
    mov dword [rbx + CDP_NEXT_CTX_ID], 0
    mov dword [rbx + CDP_NEXT_LOADER], 1
    mov eax, [rsp + 8]
    mov [rbx + CDP_IS_BROWSER], eax
    mov [rbx + CDP_EVENTS_ENABLED], eax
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
; 8. CDP JSON-RPC & Playwright Compatibility Helpers + Dispatcher
; ============================================================================

; ----------------------------------------------------------------------------
; cdp_json_bool_true(rdi=obj, rsi=len, rdx=key, rcx=key_len) -> eax = 1 if true else 0
; ----------------------------------------------------------------------------
cdp_json_bool_true:
    test rdi, rdi
    jz .no_early
    test rsi, rsi
    jz .no_early
    push rbx
    push r12
    push r13                    ; 3 pushes + ret = 32B (16B aligned)
    mov rbx, rdi
    mov r12, rsi
    call json_find_key_in_obj
    test rax, rax
    js .no
    lea rcx, [rax + 4]
    cmp rcx, r12
    ja .no
    cmp dword [rbx + rax], 0x65757274   ; "true"
    jne .no
    mov eax, 1
    pop r13
    pop r12
    pop rbx
    ret
.no:
    pop r13
    pop r12
    pop rbx
.no_early:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; cdp_is_json_number(rdi=ptr, rsi=len) -> eax = 1 if valid JSON number, else 0
; ----------------------------------------------------------------------------
cdp_is_json_number:
    test rdi, rdi
    jz .no
    test rsi, rsi
    jz .no
    xor ecx, ecx
    cmp byte [rdi], '-'
    jne .int_part
    inc rcx
    cmp rcx, rsi
    jae .no
.int_part:
    movzx eax, byte [rdi + rcx]
    cmp al, '0'
    je .zero_lead
    cmp al, '1'
    jb .no
    cmp al, '9'
    ja .no
    inc rcx
.int_digits:
    cmp rcx, rsi
    jae .yes
    movzx eax, byte [rdi + rcx]
    cmp al, '0'
    jb .chk_dot
    cmp al, '9'
    ja .chk_dot
    inc rcx
    jmp .int_digits
.zero_lead:
    inc rcx
    cmp rcx, rsi
    jae .yes
    movzx eax, byte [rdi + rcx]
    cmp al, '0'
    jb .chk_dot
    cmp al, '9'
    jbe .no                     ; leading zero followed by digit is invalid JSON
.chk_dot:
    cmp al, '.'
    jne .no
    inc rcx
    cmp rcx, rsi
    jae .no                     ; trailing dot without fraction digits
    movzx eax, byte [rdi + rcx]
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .no
    inc rcx
.frac_digits:
    cmp rcx, rsi
    jae .yes
    movzx eax, byte [rdi + rcx]
    cmp al, '0'
    jb .no
    cmp al, '9'
    ja .no
    inc rcx
    jmp .frac_digits
.yes:
    mov eax, 1
    ret
.no:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; cdp_append_typed_result(rdi=dst, rsi=pos, rdx=cap, rcx=val_ptr, r8=val_len, r9d=force_str)
; -> rax = new_pos. Appends RemoteObject JSON {"type":...,"value":...}.
; ----------------------------------------------------------------------------
cdp_append_typed_result:
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 5 pushes + ret = 48B (16B aligned)
    mov rbx, rdi                ; dst
    mov r12, rsi                ; pos
    mov r13, rdx                ; cap
    mov r14, rcx                ; val_ptr
    mov r15, r8                 ; val_len

    test r9d, r9d
    jnz .as_string

    ; Check "undefined"
    cmp r15, 9
    jne .chk_true
    mov rdi, r14
    mov rsi, 9
    lea rdx, [rel p_undefined]
    mov ecx, 9
    call str_eq
    test rax, rax
    jz .chk_true
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_undef]
    call buf_append_cstr
    jmp .ret

.chk_true:
    cmp r15, 4
    jne .chk_false
    mov rdi, r14
    mov rsi, 4
    lea rdx, [rel p_true]
    mov ecx, 4
    call str_eq
    test rax, rax
    jz .chk_null
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_true]
    call buf_append_cstr
    jmp .ret

.chk_null:
    mov rdi, r14
    mov rsi, 4
    lea rdx, [rel p_null]
    mov ecx, 4
    call str_eq
    test rax, rax
    jz .chk_num
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_null]
    call buf_append_cstr
    jmp .ret

.chk_false:
    cmp r15, 5
    jne .chk_num
    mov rdi, r14
    mov rsi, 5
    lea rdx, [rel p_false]
    mov ecx, 5
    call str_eq
    test rax, rax
    jz .chk_num
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_false]
    call buf_append_cstr
    jmp .ret

.chk_num:
    mov rdi, r14
    mov rsi, r15
    call cdp_is_json_number
    test eax, eax
    jz .as_string
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_num_pre]
    call buf_append_cstr
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    mov rcx, r14
    mov r8, r15
    call buf_append
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel r_val_num_suf]
    call buf_append_cstr
    jmp .ret

.as_string:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rel r_val_str_pre]
    call buf_append_cstr
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    mov rcx, r14
    mov r8, r15
    call json_escape_append
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    lea rcx, [rel r_val_str_suf]
    call buf_append_cstr

.ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_get_cur_title(rdi=state_ptr, rsi=out_len_ptr) -> rax = title_ptr
; ----------------------------------------------------------------------------
cdp_get_cur_title:
    mov rax, [rdi + BS_DOC + DOC_TITLE_PTR]
    mov ecx, [rdi + BS_DOC + DOC_TITLE_LEN]
    test rax, rax
    jz .def
    test ecx, ecx
    jle .def
    mov [rsi], rcx
    ret
.def:
    lea rax, [rel s_def_title]
    mov qword [rsi], s_def_title_l
    ret

; ----------------------------------------------------------------------------
; cdp_get_cur_url(rdi=state_ptr, rsi=out_len_ptr) -> rax = url_ptr
; ----------------------------------------------------------------------------
cdp_get_cur_url:
    mov ecx, [rdi + BS_URL_LEN]
    test ecx, ecx
    jle .def
    lea rax, [rdi + BS_URL_BUF]
    mov [rsi], rcx
    ret
.def:
    lea rax, [rel s_about_blank]
    mov qword [rsi], s_about_blank_l
    ret

; ----------------------------------------------------------------------------
; cdp_begin_reply(rdi=dst, rsi=cap, rdx=cmd_id, rcx=sid_ptr, r8=sid_len) -> rax = pos
; Writes '{"id":<cmd_id>' and optional ',"sessionId":"<sid>"'.
; ----------------------------------------------------------------------------
cdp_begin_reply:
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; 16B aligned
    mov rbx, rdi                ; dst
    mov r12, rsi                ; cap
    mov r13, rdx                ; cmd_id
    mov r14, rcx                ; sid_ptr
    mov r15, r8                 ; sid_len

    mov rdi, rbx
    xor esi, esi
    mov rdx, r12
    lea rcx, [rel r_id_pre]
    call buf_append_cstr

    mov rdi, rbx
    mov rsi, rax
    mov rdx, r12
    mov rcx, r13
    call buf_append_i64

    test r15, r15
    jle .done
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r12
    lea rcx, [rel r_sid_mid]
    call buf_append_cstr

    mov rdi, rbx
    mov rsi, rax
    mov rdx, r12
    mov rcx, r14
    mov r8, r15
    call json_escape_append

    mov rdi, rbx
    mov rsi, rax
    mov rdx, r12
    lea rcx, [rel r_quote]
    call buf_append_cstr
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_send_event_raw(rdi=cdp_ptr, rsi=method_cstr, rdx=params_ptr, rcx=params_len,
;                    r8=sid_ptr, r9=sid_len)
; Builds {"method":"<method>"(,"sessionId":"<sid>"),"params":<params>} in EVT_BUF
; and sends over CDP_CLIENT_FD. Does not touch TX_BUF or TMP_BUF.
; ----------------------------------------------------------------------------
cdp_send_event_raw:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32                 ; 5 pushes + 32 + ret = 80B (16B aligned)
    mov rbx, rdi                ; cdp_ptr
    mov [rsp + 0], rdx          ; params_ptr
    mov [rsp + 8], rcx          ; params_len
    mov [rsp + 16], r8          ; sid_ptr
    mov [rsp + 24], r9          ; sid_len
    mov r13, rsi                ; method_cstr

    mov r12, [rbx + CDP_IO_BUF]
    add r12, CDP_EVT_OFF        ; evt_buf

    mov rdi, r12
    xor esi, esi
    mov edx, CDP_EVT_CAP
    lea rcx, [rel e_meth_pre]
    call buf_append_cstr

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    mov rcx, r13
    call buf_append_cstr

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    lea rcx, [rel r_quote]
    call buf_append_cstr

    cmp qword [rsp + 24], 0
    jle .no_sid
    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    lea rcx, [rel r_sid_mid]
    call buf_append_cstr

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    mov rcx, [rsp + 16]
    mov r8, [rsp + 24]
    call json_escape_append

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    lea rcx, [rel r_quote]
    call buf_append_cstr

.no_sid:
    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    lea rcx, [rel e_params_sid]
    call buf_append_cstr

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    mov rcx, [rsp + 0]
    mov r8, [rsp + 8]
    call buf_append

    mov rdi, r12
    mov rsi, rax
    mov edx, CDP_EVT_CAP
    lea rcx, [rel e_close_obj]
    call buf_append_cstr

    mov edi, [rbx + CDP_CLIENT_FD]
    mov rsi, r12
    mov rdx, rax
    call ws_send_text

    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_emit_exec_ctx(rdi=cdp_ptr, rsi=ctx_id, rdx=world_ptr, rcx=world_len,
;                   r8d=is_default, r9=sid_cstr_or_null)
; Emits Runtime.executionContextCreated event.
; ----------------------------------------------------------------------------
cdp_emit_exec_ctx:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 544                ; [0..511]=params_buf, [512]=ctx_id, [520]=world_ptr, [528]=world_len, [536]=is_def
    mov rbx, rdi                ; cdp_ptr
    mov [rsp + 512], rsi        ; ctx_id
    mov [rsp + 520], rdx        ; world_ptr
    mov [rsp + 528], rcx        ; world_len
    mov [rsp + 536], r8         ; is_default
    mov r14, r9                 ; sid_cstr

    mov rdi, rsp
    xor esi, esi
    mov edx, 512
    lea rcx, [rel ep_ctx_p1]
    call buf_append_cstr

    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    mov rcx, [rsp + 512]
    call buf_append_u64

    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    lea rcx, [rel ep_ctx_p2]
    call buf_append_cstr

    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    mov rcx, [rsp + 520]
    mov r8, [rsp + 528]
    call json_escape_append

    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    lea rcx, [rel ep_ctx_p3]
    call buf_append_cstr

    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    mov rcx, [rsp + 512]
    call buf_append_u64

    lea rcx, [rel ep_ctx_p4_iso]
    cmp qword [rsp + 536], 0
    je .ctx_tail
    lea rcx, [rel ep_ctx_p4_def]
.ctx_tail:
    mov rdi, rsp
    mov rsi, rax
    mov edx, 512
    call buf_append_cstr
    mov r12, rax                ; params_len

    xor r15d, r15d              ; sid_len = 0
    test r14, r14
    jz .send_ctx
    mov rdi, r14
    call str_len
    mov r15, rax
.send_ctx:
    mov rdi, rbx
    lea rsi, [rel ev_exec_ctx]
    mov rdx, rsp
    mov rcx, r12
    mov r8, r14
    mov r9, r15
    call cdp_send_event_raw

    add rsp, 544
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; cdp_dispatch_json(rdi=cdp_ptr, rsi=state_ptr, rdx=json, rcx=json_len)
; Parses id, sessionId, method, params and executes the corresponding CDP command.
; ----------------------------------------------------------------------------
cdp_dispatch_json:
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Local stack layout (288 bytes, 16-byte aligned with 5 pushes + ret):
    ;   [rsp + 0]   qword: cmd_id
    ;   [rsp + 8]   qword: params_ptr
    ;   [rsp + 16]  qword: params_len
    ;   [rsp + 24]  qword: method_len
    ;   [rsp + 32]  qword: tmp_val0 (res_len / png_ptr / expr_ptr)
    ;   [rsp + 40]  qword: tmp_val1 (eval_rc / png_len / expr_len)
    ;   [rsp + 48]  qword: tmp_val2 (png_alloc / rbv_flag)
    ;   [rsp + 56]  qword: tmp_val3 (b64_buf / force_str)
    ;   [rsp + 64]  qword: tmp_val4 (b64_cap / loader_id)
    ;   [rsp + 72]  qword: tx_buf
    ;   [rsp + 80]  qword: sid_len
    ;   [rsp + 88]  qword: tmp_val5 (ctx_id / scratch)
    ;   [rsp + 96]  64 bytes: sid_buf (NUL-terminated)
    ;   [rsp + 160] 96 bytes: method_buf
    ;   [rsp + 256] 32 bytes: scratch_buf
    sub rsp, 288

    mov rbx, rdi                ; cdp_ptr
    mov r12, rsi                ; state_ptr
    mov r13, rdx                ; json
    mov r14, rcx                ; json_len

    mov qword [rsp + 0], 0      ; default id = 0
    mov qword [rsp + 8], 0      ; params_ptr = 0
    mov qword [rsp + 16], 0     ; params_len = 0
    mov qword [rsp + 24], 0     ; method_len = 0
    mov qword [rsp + 80], 0     ; sid_len = 0
    mov byte [rsp + 96], 0      ; sid_buf[0] = 0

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
    js .find_sid
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 0]
    call dec_to_i64

.find_sid:
    ; 2. Extract optional "sessionId"
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_sessionId]
    mov ecx, 9
    call json_find_key_in_obj
    test rax, rax
    js .find_method
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 96]
    mov ecx, 64
    call json_parse_string
    test rax, rax
    jle .find_method
    mov [rsp + 80], rax         ; sid_len
    mov dword [rbx + CDP_EVENTS_ENABLED], 1

.find_method:
    ; 3. Extract "method"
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
    lea rdx, [rsp + 160]
    mov ecx, 96
    call json_parse_string
    test rax, rax
    js .done
    mov [rsp + 24], rax         ; method_len

    ; 4. Locate "params" object (optional)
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
    ; Start standard TX_BUF response prefix: '{"id":<ID>(,"sessionId":"<sid>")'
    mov rdi, [rsp + 72]
    mov rsi, CDP_TX_CAP
    mov rdx, [rsp + 0]
    lea rcx, [rsp + 96]
    mov r8, [rsp + 80]
    call cdp_begin_reply
    mov r15, rax                ; r15 = tx_pos

    ; Match method name
    ; 1) Browser.getVersion
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_browser_ver]
    mov ecx, m_browser_ver_l
    call str_eq
    test rax, rax
    jnz .h_browser_ver

    ; 2) Browser.getBrowserContexts
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_browser_ctxs]
    mov ecx, m_browser_ctxs_l
    call str_eq
    test rax, rax
    jnz .h_browser_ctxs

    ; 3) Target.setAutoAttach
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_set_auto_att]
    mov ecx, m_set_auto_att_l
    call str_eq
    test rax, rax
    jnz .h_set_auto_att

    ; 4) Target.setDiscoverTargets
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_set_discover]
    mov ecx, m_set_discover_l
    call str_eq
    test rax, rax
    jnz .h_set_discover

    ; 5) Target.getTargets
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_get_targets]
    mov ecx, m_get_targets_l
    call str_eq
    test rax, rax
    jnz .h_get_targets

    ; 6) Target.getTargetInfo
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_get_tgt_info]
    mov ecx, m_get_tgt_info_l
    call str_eq
    test rax, rax
    jnz .h_get_tgt_info

    ; 7) Target.attachToTarget
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_attach_tgt]
    mov ecx, m_attach_tgt_l
    call str_eq
    test rax, rax
    jnz .h_attach_tgt

    ; 8) Page.enable
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_enable]
    mov ecx, m_page_enable_l
    call str_eq
    test rax, rax
    jnz .h_empty_ok

    ; 9) Page.getFrameTree
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_ftree]
    mov ecx, m_page_ftree_l
    call str_eq
    test rax, rax
    jnz .h_page_ftree

    ; 10) Page.setLifecycleEventsEnabled
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_lce]
    mov ecx, m_page_lce_l
    call str_eq
    test rax, rax
    jnz .h_page_lce

    ; 11) Page.addScriptToEvaluateOnNewDocument
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_addscr]
    mov ecx, m_page_addscr_l
    call str_eq
    test rax, rax
    jnz .h_page_addscr

    ; 12) Page.createIsolatedWorld
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_isow]
    mov ecx, m_page_isow_l
    call str_eq
    test rax, rax
    jnz .h_page_isow

    ; 13) Page.getLayoutMetrics
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_metrics]
    mov ecx, m_page_metrics_l
    call str_eq
    test rax, rax
    jnz .h_page_metrics

    ; 14) Page.navigate
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_nav]
    mov ecx, m_page_nav_l
    call str_eq
    test rax, rax
    jnz .h_page_nav

    ; 15) Page.captureScreenshot
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_page_shot]
    mov ecx, m_page_shot_l
    call str_eq
    test rax, rax
    jnz .h_page_shot

    ; 16) Runtime.enable
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_rt_enable]
    mov ecx, m_rt_enable_l
    call str_eq
    test rax, rax
    jnz .h_rt_enable

    ; 17) Runtime.evaluate
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_rt_eval]
    mov ecx, m_rt_eval_l
    call str_eq
    test rax, rax
    jnz .h_rt_eval

    ; 18) Runtime.callFunctionOn
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_rt_callfn]
    mov ecx, m_rt_callfn_l
    call str_eq
    test rax, rax
    jnz .h_rt_callfn

    ; 19) DOM.getDocument
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_doc]
    mov ecx, m_dom_doc_l
    call str_eq
    test rax, rax
    jnz .h_dom_doc

    ; 20) DOM.querySelector
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_qs]
    mov ecx, m_dom_qs_l
    call str_eq
    test rax, rax
    jnz .h_dom_qs

    ; 21) DOM.querySelectorAll
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_qsa]
    mov ecx, m_dom_qsa_l
    call str_eq
    test rax, rax
    jnz .h_dom_qsa

    ; 22) DOM.getOuterHTML
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_dom_outer]
    mov ecx, m_dom_outer_l
    call str_eq
    test rax, rax
    jnz .h_dom_outer

    ; 22b) CSS.setStyleTexts
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_css_set_txt]
    mov ecx, m_css_set_txt_l
    call str_eq
    test rax, rax
    jnz .h_css_set_txt

    ; 23) Graceful fallback for Playwright setup/teardown commands -> {"result":{}}
.h_empty_ok:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_empty_res]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Browser.getVersion ---
.h_browser_ver:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_browser_ver]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Browser.getBrowserContexts ---
.h_browser_ctxs:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_browser_ctxs]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Target.setAutoAttach ---
.h_set_auto_att:
    mov dword [rbx + CDP_EVENTS_ENABLED], 1
    ; Only attach PAGE1 on browser-level call (no incoming sessionId)
    cmp qword [rsp + 80], 0
    jne .h_empty_ok

    ; Build Target.attachedToTarget params in TMP_BUF
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF
    mov rdi, r13
    xor esi, esi
    mov edx, 4096
    lea rcx, [rel ep_att_p1]
    call buf_append_cstr
    mov r14, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_title
    mov rdi, r13
    mov rsi, r14
    mov edx, 4096
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_att_p2]
    call buf_append_cstr
    mov r14, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, r13
    mov rsi, r14
    mov edx, 4096
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_att_p3]
    call buf_append_cstr

    mov rdi, rbx
    lea rsi, [rel ev_attached]
    mov rdx, r13
    mov rcx, rax
    xor r8d, r8d
    xor r9d, r9d
    call cdp_send_event_raw
    jmp .h_empty_ok

; --- Target.setDiscoverTargets ---
.h_set_discover:
    mov dword [rbx + CDP_EVENTS_ENABLED], 1
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF
    mov rdi, r13
    xor esi, esi
    mov edx, 4096
    lea rcx, [rel ep_tc_p1]
    call buf_append_cstr
    mov r14, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_title
    mov rdi, r13
    mov rsi, r14
    mov edx, 4096
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_att_p2]
    call buf_append_cstr
    mov r14, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, r13
    mov rsi, r14
    mov edx, 4096
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_tc_p3]
    call buf_append_cstr

    mov rdi, rbx
    lea rsi, [rel ev_tgt_created]
    mov rdx, r13
    mov rcx, rax
    xor r8d, r8d
    xor r9d, r9d
    call cdp_send_event_raw
    jmp .h_empty_ok

; --- Target.getTargets ---
.h_get_targets:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_pre]
    call buf_append_cstr
    mov r15, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_title
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_mid]
    call buf_append_cstr
    mov r15, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Target.getTargetInfo ---
.h_get_tgt_info:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_tgt_info_pre]
    call buf_append_cstr
    mov r15, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_title
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_targets_mid]
    call buf_append_cstr
    mov r15, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_tgt_info_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Target.attachToTarget ---
.h_attach_tgt:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_attach_tgt]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Page.getFrameTree ---
.h_page_ftree:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_ftree_pre]
    call buf_append_cstr
    mov r15, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_ftree_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Page.setLifecycleEventsEnabled ---
.h_page_lce:
    mov dword [rbx + CDP_EVENTS_ENABLED], 1
    jmp .h_empty_ok

; --- Page.addScriptToEvaluateOnNewDocument ---
.h_page_addscr:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_addscr_res]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Page.createIsolatedWorld ---
.h_page_isow:
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; worldName buf
    mov byte [r13], 0
    xor r14d, r14d              ; worldName len = 0

    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_world_name]
    mov ecx, 9
    call json_find_key_in_obj
    test rax, rax
    js .isow_emit
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, 256
    call json_parse_string
    test rax, rax
    js .isow_emit
    mov r14, rax

.isow_emit:
    inc dword [rbx + CDP_NEXT_CTX_ID]
    mov eax, [rbx + CDP_NEXT_CTX_ID]
    mov [rsp + 88], rax

    mov rdi, rbx
    mov rsi, rax                ; ctx_id
    mov rdx, r13                ; worldName
    mov rcx, r14                ; worldName len
    xor r8d, r8d                ; isDefault = false
    lea r9, [rsp + 96]          ; sid_buf
    call cdp_emit_exec_ctx

    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_isow_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [rsp + 88]
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_isow_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Page.getLayoutMetrics ---
.h_page_metrics:
    mov r13d, [r12 + BS_FB + FB_WIDTH]
    test r13d, r13d
    jg .met_w_ok
    mov r13d, 800
.met_w_ok:
    mov r14d, [r12 + BS_FB + FB_HEIGHT]
    test r14d, r14d
    jg .met_h_ok
    mov r14d, 600
.met_h_ok:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p1]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p2]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p3]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p4]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p5]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p6]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p7]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p8]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p9]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p10]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p11]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r13d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p12]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov ecx, r14d
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_met_p13]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Runtime.enable ---
.h_rt_enable:
    mov dword [rbx + CDP_EVENTS_ENABLED], 1
    inc dword [rbx + CDP_NEXT_CTX_ID]
    mov esi, [rbx + CDP_NEXT_CTX_ID]
    mov rdi, rbx
    xor edx, edx                ; worldName = ""
    xor ecx, ecx
    mov r8d, 1                  ; isDefault = true
    lea r9, [rsp + 96]          ; sid_buf
    call cdp_emit_exec_ctx
    jmp .h_empty_ok

; --- Page.navigate ---
.h_page_nav:
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_url]
    mov ecx, 3
    call json_find_key_in_obj
    test rax, rax
    js .nav_after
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
    jle .nav_after
    mov rdi, r12                ; state_ptr
    mov rsi, r13                ; url_ptr
    mov rdx, rax                ; url_len
    call browser_navigate

.nav_after:
    inc dword [rbx + CDP_NEXT_LOADER]
    mov eax, [rbx + CDP_NEXT_LOADER]
    mov [rsp + 64], rax         ; loader_num

    ; Only emit CDP navigation lifecycle events if events are active (Playwright / session)
    cmp dword [rbx + CDP_EVENTS_ENABLED], 0
    je .nav_reply

    ; 1. Page.frameStartedLoading
    mov rdi, rbx
    lea rsi, [rel ev_f_start]
    lea rdx, [rel ep_f_frame1]
    mov ecx, 15
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 2. Page.frameNavigated
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF
    mov rdi, r13
    xor esi, esi
    mov edx, 4096
    lea rcx, [rel ep_fnav_p1]
    call buf_append_cstr
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    mov rcx, [rsp + 64]
    call buf_append_u64
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_fnav_p2]
    call buf_append_cstr
    mov r14, rax

    mov rdi, r12
    lea rsi, [rsp + 88]
    call cdp_get_cur_url
    mov rdi, r13
    mov rsi, r14
    mov edx, 4096
    mov rcx, rax
    mov r8, [rsp + 88]
    call json_escape_append

    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_fnav_p3]
    call buf_append_cstr

    mov rdi, rbx
    lea rsi, [rel ev_f_nav]
    mov rdx, r13
    mov rcx, rax
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 3. Runtime.executionContextCreated (new default world for navigated document)
    inc dword [rbx + CDP_NEXT_CTX_ID]
    mov esi, [rbx + CDP_NEXT_CTX_ID]
    mov rdi, rbx
    xor edx, edx
    xor ecx, ecx
    mov r8d, 1
    lea r9, [rsp + 96]
    call cdp_emit_exec_ctx

    ; 4. Page.domContentEventFired
    mov rdi, rbx
    lea rsi, [rel ev_dcl]
    lea rdx, [rel ep_ts_dcl]
    mov ecx, 17
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 5. Page.loadEventFired
    mov rdi, rbx
    lea rsi, [rel ev_load]
    lea rdx, [rel ep_ts_load]
    mov ecx, 17
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 6. Page.lifecycleEvent (DOMContentLoaded)
    mov rdi, r13
    xor esi, esi
    mov edx, 4096
    lea rcx, [rel ep_lc_dcl_p1]
    call buf_append_cstr
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    mov rcx, [rsp + 64]
    call buf_append_u64
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_lc_dcl_p2]
    call buf_append_cstr
    mov rdi, rbx
    lea rsi, [rel ev_lifecycle]
    mov rdx, r13
    mov rcx, rax
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 7. Page.lifecycleEvent (load)
    mov rdi, r13
    xor esi, esi
    mov edx, 4096
    lea rcx, [rel ep_lc_dcl_p1]
    call buf_append_cstr
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    mov rcx, [rsp + 64]
    call buf_append_u64
    mov rdi, r13
    mov rsi, rax
    mov edx, 4096
    lea rcx, [rel ep_lc_load_p2]
    call buf_append_cstr
    mov rdi, rbx
    lea rsi, [rel ev_lifecycle]
    mov rdx, r13
    mov rcx, rax
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

    ; 8. Page.frameStoppedLoading
    mov rdi, rbx
    lea rsi, [rel ev_f_stop]
    lea rdx, [rel ep_f_frame1]
    mov ecx, 15
    lea r8, [rsp + 96]
    mov r9, [rsp + 80]
    call cdp_send_event_raw

.nav_reply:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_nav_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [rsp + 64]
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_nav_suf]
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

    ; Build '{"id":ID(,"sessionId":"<sid>"),"result":{"data":"' + base64 + '"}}'
    mov rdi, [rsp + 56]
    mov rsi, [rsp + 64]
    mov rdx, [rsp + 0]
    lea rcx, [rsp + 96]
    mov r8, [rsp + 80]
    call cdp_begin_reply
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

; --- Method 22b: CSS.setStyleTexts ---
.h_css_set_txt:
    mov qword [rsp + 32], -1    ; optional nodeId
    ; Check top-level "nodeId" in params
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_nodeId]
    mov ecx, 6
    call json_find_key_in_obj
    test rax, rax
    js .cst_find_edit
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    lea rdx, [rsp + 32]
    call dec_to_i64

.cst_find_edit:
    ; Look for "edits":[{...}] first, else fall back to top-level params
    mov r13, [rsp + 8]          ; search_obj = params
    mov r14, [rsp + 16]         ; search_len = params_len
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_edits]
    mov ecx, 5
    call json_find_key_in_obj
    test rax, rax
    js .cst_get_text
    add r13, rax
    sub r14, rax
    test r14, r14
    jz .cst_fb_params
    cmp byte [r13], '['
    jne .cst_fb_params
    inc r13
    dec r14
    ; Skip whitespace until '{'
.cst_ws:
    test r14, r14
    jz .cst_fb_params
    movzx eax, byte [r13]
    cmp al, '{'
    je .cst_in_edit
    cmp al, ' '
    ja .cst_fb_params
    inc r13
    dec r14
    jmp .cst_ws
.cst_in_edit:
    ; Also check "nodeId" inside edits[0] if not set at top level
    cmp qword [rsp + 32], 0
    jg .cst_get_text
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_nodeId]
    mov ecx, 6
    call json_find_key_in_obj
    test rax, rax
    js .cst_get_text
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    lea rdx, [rsp + 32]
    call dec_to_i64
    jmp .cst_get_text
.cst_fb_params:
    mov r13, [rsp + 8]
    mov r14, [rsp + 16]

.cst_get_text:
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_text]
    mov ecx, 4
    call json_find_key_in_obj
    test rax, rax
    jns .cst_parse_txt
    ; Fallback to top-level params if we searched edits[0] and missed
    cmp r13, [rsp + 8]
    je .cst_reply
    mov r13, [rsp + 8]
    mov r14, [rsp + 16]
    mov rdi, r13
    mov rsi, r14
    lea rdx, [rel k_text]
    mov ecx, 4
    call json_find_key_in_obj
    test rax, rax
    js .cst_reply

.cst_parse_txt:
    lea rdi, [r13 + rax]
    mov rsi, r14
    sub rsi, rax
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF
    mov rdx, r13
    mov ecx, 4096
    call json_parse_string
    test rax, rax
    jle .cst_reply
    mov r14, rax                ; text_len

    ; Resolve target node into BS_SELECTED_NODE
    mov rax, [rsp + 32]
    cmp rax, 1
    jl .cst_def_node
    dec rax                     ; node_idx = nodeId - 1
    cmp eax, [r12 + BS_DOC + DOC_NODE_COUNT]
    jae .cst_def_node
    mov [r12 + BS_SELECTED_NODE], eax
    jmp .cst_apply
.cst_def_node:
    cmp dword [r12 + BS_SELECTED_NODE], 0
    jge .cst_apply
    mov eax, [r12 + BS_DOC + DOC_BODY_NODE]
    test eax, eax
    jns .cst_set_sel
    xor eax, eax
.cst_set_sel:
    mov [r12 + BS_SELECTED_NODE], eax

.cst_apply:
    mov rdi, r12
    mov rsi, r13
    mov edx, r14d
    call devtools_apply_style_edit
    lea rdi, [r12 + BS_DOC]
    call css_apply_document
    mov rdi, r12
    call layout_build
    mov dword [r12 + BS_NEEDS_REPAINT], 1
    mov dword [r12 + BS_DOC + DOC_DIRTY], 0

.cst_reply:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_css_styles]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

; --- Runtime.evaluate ---
.h_rt_eval:
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; expr_buf (128 KB)
    lea r14, [r13 + 262144]     ; res_buf  (128 KB)
    mov qword [rsp + 32], 0     ; res_len = 0
    mov qword [rsp + 48], 0     ; rbv = 0
    mov qword [rsp + 56], 0     ; force_str = 0

    ; Check returnByValue
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_ret_by_val]
    mov ecx, 13
    call cdp_json_bool_true
    mov [rsp + 48], rax

    xor eax, eax                ; expr_len = 0
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_expression]
    mov ecx, 10
    call json_find_key_in_obj
    test rax, rax
    js .eval_got_expr
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, 131071
    call json_parse_string
    test rax, rax
    jns .eval_got_expr
    xor eax, eax

.eval_got_expr:
    mov [rsp + 40], rax         ; expr_len

    ; Detect Playwright utility/injected script injection (not returnByValue)
    cmp qword [rsp + 48], 0
    jne .eval_check_title
    cmp rax, 2048
    ja .eval_ret_util
    mov rsi, rax
    cmp rsi, 512
    jbe .eval_scan_ok
    mov esi, 512
.eval_scan_ok:
    mov rdi, r13
    lea rdx, [rel p_commonjs]
    mov ecx, p_commonjs_l
    call str_find_substr
    test rax, rax
    jns .eval_ret_util
    jmp .eval_check_title

.eval_ret_util:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_val_util]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_check_title:
    ; Direct fast-path for document.title (always string type)
    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_doc_title]
    mov ecx, p_doc_title_l
    call str_eq
    test rax, rax
    jnz .eval_emit_doc_title

    ; When returnByValue is NOT set (e.g. legacy CDP callers), force string type
    cmp qword [rsp + 48], 0
    jne .eval_run_js
    mov qword [rsp + 56], 1     ; force_str = 1
    jmp .eval_run_js

; --- Runtime.callFunctionOn ---
.h_rt_callfn:
    mov r13, [rbx + CDP_IO_BUF]
    add r13, CDP_TMP_OFF        ; raw_buf   (128 KB)
    lea r14, [r13 + 262144]     ; res_buf   (128 KB)
    mov qword [rsp + 32], 0     ; res_len = 0
    mov qword [rsp + 48], 0     ; rbv = 0
    mov qword [rsp + 56], 0     ; force_str = 0

    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_ret_by_val]
    mov ecx, 13
    call cdp_json_bool_true
    mov [rsp + 48], rax

    xor eax, eax
    mov rdi, [rsp + 8]
    mov rsi, [rsp + 16]
    lea rdx, [rel k_fn_decl]
    mov ecx, 19
    call json_find_key_in_obj
    test rax, rax
    js .cfn_undef
    mov rdi, [rsp + 8]
    add rdi, rax
    mov rsi, [rsp + 16]
    sub rsi, rax
    mov rdx, r13
    mov ecx, 131071
    call json_parse_string
    test rax, rax
    jle .cfn_undef
    mov [rsp + 40], rax         ; raw_len

    ; 1. Check Playwright screenshot viewport probe (window.innerWidth in raw functionDeclaration)
    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_inner_width]
    mov ecx, p_inner_width_l
    call str_find_substr
    test rax, rax
    js .cfn_unwrap_util
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_val_vp]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.cfn_unwrap_util:
    ; 2. If Playwright wrapped expression in utilityScript.evaluate(..., "<INNER>", ...), decode <INNER>
    mov rsi, [rsp + 40]
    cmp rsi, 256
    jbe .cfn_u_lim
    mov esi, 256
.cfn_u_lim:
    mov rdi, r13
    lea rdx, [rel p_util_eval]
    mov ecx, p_util_eval_l
    call str_find_substr
    test rax, rax
    js .cfn_check_special
    add rax, p_util_eval_l
    mov rcx, [rsp + 40]
.cfn_find_q:
    cmp rax, rcx
    jae .cfn_check_special
    cmp byte [r13 + rax], '"'
    je .cfn_parse_inner
    inc rax
    jmp .cfn_find_q
.cfn_parse_inner:
    lea rdx, [r13 + 131072]     ; inner_buf (128 KB)
    lea rdi, [r13 + rax]
    mov rsi, rcx
    sub rsi, rax
    mov ecx, 131071
    call json_parse_string
    test rax, rax
    js .cfn_check_special
    lea r13, [r13 + 131072]     ; switch expr_ptr to inner_buf
    mov [rsp + 40], rax         ; expr_len

.cfn_check_special:
    ; 3. Check Playwright "(h) => h.result" (returns JSON string of live viewport W x H)
    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_h_result]
    mov ecx, p_h_result_l
    call str_find_substr
    test rax, rax
    js .cfn_chk_prep
    mov eax, [r12 + BS_FB + FB_WIDTH]
    test eax, eax
    jg .vp_w_ok
    mov eax, 800
.vp_w_ok:
    mov [rsp + 88], rax
    mov eax, [r12 + BS_FB + FB_HEIGHT]
    test eax, eax
    jg .vp_h_ok
    mov eax, 600
.vp_h_ok:
    mov [rsp + 64], rax
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_vp_json_p1]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [rsp + 88]
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_vp_json_p2]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [rsp + 64]
    call buf_append_u64
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_vp_json_p3]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.cfn_chk_prep:
    ; 4. Check Playwright screenshot prep/fonts/cleanup helpers -> undefined
    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_prep_shot]
    mov ecx, p_prep_shot_l
    call str_find_substr
    test rax, rax
    jns .cfn_undef

    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_fonts_ready]
    mov ecx, p_fonts_ready_l
    call str_find_substr
    test rax, rax
    jns .cfn_undef

    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_cleanup_shot]
    mov ecx, p_cleanup_shot_l
    call str_find_substr
    test rax, rax
    jns .cfn_undef

    ; 5. Strip outer whitespace, arrow "() => ", "function() ", "{ return ...; }"
    mov rcx, [rsp + 40]
.cfn_ltrim1:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13]
    cmp al, ' '
    je .cfn_lt1_inc
    cmp al, 9
    je .cfn_lt1_inc
    cmp al, 10
    je .cfn_lt1_inc
    cmp al, 13
    je .cfn_lt1_inc
    jmp .cfn_rtrim1
.cfn_lt1_inc:
    inc r13
    dec rcx
    jmp .cfn_ltrim1

.cfn_rtrim1:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13 + rcx - 1]
    cmp al, ' '
    je .cfn_rt1_dec
    cmp al, 9
    je .cfn_rt1_dec
    cmp al, 10
    je .cfn_rt1_dec
    cmp al, 13
    je .cfn_rt1_dec
    jmp .cfn_strip_arrow
.cfn_rt1_dec:
    dec rcx
    jmp .cfn_rtrim1

.cfn_strip_arrow:
    mov [rsp + 40], rcx
    ; Check "(...) => " within first 32 bytes
    cmp byte [r13], '('
    jne .cfn_chk_func
    mov rsi, rcx
    cmp rsi, 32
    jbe .cfn_ar_lim
    mov esi, 32
.cfn_ar_lim:
    mov rdi, r13
    lea rdx, [rel p_arrow]
    mov ecx, 2
    call str_find_substr
    test rax, rax
    js .cfn_chk_brace
    add rax, 2
    add r13, rax
    sub [rsp + 40], rax
    jmp .cfn_ltrim2

.cfn_chk_func:
    cmp qword [rsp + 40], 8
    jb .cfn_chk_brace
    mov rdi, r13
    mov rsi, 8
    lea rdx, [rel p_function]
    mov ecx, 8
    call str_eq
    test rax, rax
    jz .cfn_chk_brace
    ; Advance to first '{'
    mov rcx, [rsp + 40]
    xor eax, eax
.cfn_find_lb:
    cmp rax, rcx
    jae .cfn_chk_brace
    cmp byte [r13 + rax], '{'
    je .cfn_at_lb
    inc rax
    jmp .cfn_find_lb
.cfn_at_lb:
    add r13, rax
    sub [rsp + 40], rax

.cfn_ltrim2:
    mov rcx, [rsp + 40]
.cfn_lt2:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13]
    cmp al, ' '
    je .cfn_lt2_inc
    cmp al, 9
    je .cfn_lt2_inc
    cmp al, 10
    je .cfn_lt2_inc
    cmp al, 13
    je .cfn_lt2_inc
    mov [rsp + 40], rcx
    jmp .cfn_chk_brace
.cfn_lt2_inc:
    inc r13
    dec rcx
    jmp .cfn_lt2

.cfn_chk_brace:
    mov rcx, [rsp + 40]
    cmp rcx, 2
    jb .cfn_chk_title
    cmp byte [r13], '{'
    jne .cfn_chk_title
    cmp byte [r13 + rcx - 1], '}'
    jne .cfn_chk_title
    inc r13
    sub rcx, 2
    ; Trim inner whitespace
.cfn_blt:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13]
    cmp al, ' '
    je .cfn_blt_i
    cmp al, 9
    je .cfn_blt_i
    cmp al, 10
    je .cfn_blt_i
    cmp al, 13
    je .cfn_blt_i
    jmp .cfn_brt
.cfn_blt_i:
    inc r13
    dec rcx
    jmp .cfn_blt
.cfn_brt:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13 + rcx - 1]
    cmp al, ' '
    je .cfn_brt_d
    cmp al, 9
    je .cfn_brt_d
    cmp al, 10
    je .cfn_brt_d
    cmp al, 13
    je .cfn_brt_d
    cmp al, ';'
    je .cfn_brt_d
    jmp .cfn_strip_ret
.cfn_brt_d:
    dec rcx
    jmp .cfn_brt
.cfn_strip_ret:
    mov [rsp + 40], rcx
    cmp rcx, 7
    jb .cfn_chk_title
    mov rdi, r13
    mov rsi, 6
    lea rdx, [rel p_return]
    mov ecx, 6
    call str_eq
    test rax, rax
    jz .cfn_chk_title
    movzx eax, byte [r13 + 6]
    cmp al, ' '
    je .cfn_do_ret
    cmp al, 9
    je .cfn_do_ret
    cmp al, 10
    jne .cfn_chk_title
.cfn_do_ret:
    add r13, 7
    sub qword [rsp + 40], 7
    mov rcx, [rsp + 40]
.cfn_rlt:
    test rcx, rcx
    jz .cfn_undef
    movzx eax, byte [r13]
    cmp al, ' '
    je .cfn_rlt_i
    cmp al, 9
    je .cfn_rlt_i
    mov [rsp + 40], rcx
    jmp .cfn_chk_title
.cfn_rlt_i:
    inc r13
    dec rcx
    jmp .cfn_rlt

.cfn_chk_title:
    ; Check exact "document.title"
    mov rdi, r13
    mov rsi, [rsp + 40]
    lea rdx, [rel p_doc_title]
    mov ecx, p_doc_title_l
    call str_eq
    test rax, rax
    jnz .eval_emit_doc_title
    jmp .eval_run_js

.cfn_undef:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_val_undef_res]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_emit_doc_title:
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_res_wrap_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, [r12 + BS_DOC + DOC_TITLE_PTR]
    mov r8d, [r12 + BS_DOC + DOC_TITLE_LEN]
    mov r9d, 1                  ; always string type for document.title
    call cdp_append_typed_result
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_res_wrap_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_run_js:
    lea rdi, [r12 + BS_DOC]
    mov rsi, r13                ; code_ptr
    mov rdx, [rsp + 40]         ; code_len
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

    ; Success: {"id":ID(,"sessionId":...),"result":{"result":<typed RemoteObject>}}
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_res_wrap_pre]
    call buf_append_cstr
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    mov rcx, r14
    mov r8, [rsp + 32]
    mov r9d, [rsp + 56]         ; force_str (1 for legacy non-rbv Runtime.evaluate)
    call cdp_append_typed_result
    mov rdi, [rsp + 72]
    mov rsi, rax
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_res_wrap_suf]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_exc:
    ; If callFunctionOn with returnByValue=false (Playwright internal probe), return generic handle
    cmp qword [rsp + 48], 0
    jne .eval_exc_emit
    lea rdi, [rsp + 160]
    mov rsi, [rsp + 24]
    lea rdx, [rel m_rt_callfn]
    mov ecx, m_rt_callfn_l
    call str_eq
    test rax, rax
    jz .eval_exc_emit
    mov rdi, [rsp + 72]
    mov rsi, r15
    mov edx, CDP_TX_CAP
    lea rcx, [rel r_val_obj]
    call buf_append_cstr
    mov r15, rax
    jmp .send_tx

.eval_exc_emit:
    ; Exception: {"id":ID(,"sessionId":...),"result":{"exceptionDetails":{"text":"..."}}}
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
    add rsp, 288
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
