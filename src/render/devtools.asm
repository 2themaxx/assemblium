; src/render/devtools.asm - Built-In F12 Split-Pane DevTools Drawer
; Elements DOM Inspector, Network Timing Waterfall & Interactive JS Console REPL
; Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

%include "abi.inc"

extern fb_fill_rect, fb_fill_rounded_rect_r, fb_draw_hline, fb_draw_text
extern font_measure_text
extern mem_copy, mem_zero, str_len, u64_to_dec
extern dom_tag_name, dom_get_attr
extern css_apply_document
extern js_eval
extern layout_build

; ============================================================================
; Dark DevTools Color Palette (0xAARRGGBB)
; ============================================================================
%define DT_BG               0xFF0D1117
%define DT_HDR_BG           0xFF161B22
%define DT_ROW_ALT          0xFF121720
%define DT_BORDER           0xFF30363D
%define DT_ACCENT           0xFF58A6FF
%define DT_TEXT             0xFFE6EDF3
%define DT_MUTED            0xFF8B949E
%define DT_DIM              0xFF6E7681
%define DT_TAG_BLUE         0xFF79C0FF
%define DT_ATTR_GREEN       0xFF7EE787
%define DT_ATTR_ORANGE      0xFFFFA657
%define DT_ERR_RED          0xFFFF7B72
%define DT_WARN_YELLOW      0xFFD29922
%define DT_FILE_PURPLE      0xFFD2A8FF
%define DT_WF_DNS           0xFF39D353
%define DT_WF_TLS           0xFFA371F7
%define DT_WF_HTTP          0xFF58A6FF

%define DT_HDR_H            30
%define DT_CONSOLE_CAP      16384

section .rodata
s_tab_elements:     db "Elements"
s_tab_network:      db "Network"
s_tab_console:      db "Console"
s_dom_pre:          db "DOM: "
s_nodes_mid:        db " nodes | Reqs: "
s_attr_id:          db "id"
s_attr_class:       db "class"
s_lt:               db "<"
s_gt:               db ">"
s_id_eq:            db ' id="'
s_cls_eq:           db ' class="'
s_quote:            db '"'

s_col_status:       db "Status"
s_col_proto:        db "Proto"
s_col_sec:          db "Security"
s_col_size:         db "Size"
s_col_time:         db "Time"
s_col_url:          db "URL"
s_col_wf:           db "Waterfall"
s_net_empty:        db "No network requests recorded yet."
s_dash3:            db "---"
s_proto_h2:         db "h2"
s_proto_h1:         db "h1.1"
s_proto_file:       db "file"
s_sec_ok:           db "X.509 OK"
s_sec_local:        db "Local"
s_sec_insec:        db "Insecure"
s_arrow:            db "->"
s_ms_suf:           db " ms"
s_lt1_ms:           db "<1 ms"

s_con_hint:         db "// Assemblium JS Console - type JS (e.g. document.title, 2+2) and press Enter"
s_con_prompt:       db "> "
s_con_res_pre:      db "< "
s_con_err_pre:      db "! "
s_con_undef:        db "< undefined", 10
s_con_err_fb:       db "! Error", 10
s_nl:               db 10

section .text

global devtools_paint, devtools_handle_click, devtools_handle_key

; ============================================================================
; Internal helper: dt_append_log(rdi=state_ptr, rsi=src, edx=len)
; Safely appends bytes to BS_CONSOLE_LOG_PTR (16KB ring-trimmed buffer).
; ============================================================================
dt_append_log:
    test edx, edx
    jle .ret_now
    mov rax, [rdi + BS_CONSOLE_LOG_PTR]
    test rax, rax
    jz .ret_now

    push rbx
    push r12
    push r13
    mov rbx, rdi                ; state
    mov r12, rsi                ; src
    mov r13d, edx               ; len

    cmp r13d, DT_CONSOLE_CAP - 16
    jle .len_ok
    mov r13d, DT_CONSOLE_CAP - 16
.len_ok:
    mov ecx, [rbx + BS_CONSOLE_LOG_LEN]
    lea eax, [ecx + r13d]
    cmp eax, DT_CONSOLE_CAP - 4
    jl .do_copy

    ; Buffer near full: discard oldest half (find next newline after midpoint)
    mov r8, [rbx + BS_CONSOLE_LOG_PTR]
    cmp ecx, 8192
    jle .reset_buf
    mov edx, 8192
.find_nl:
    cmp edx, ecx
    jge .reset_buf
    cmp byte [r8 + rdx], 10
    je .found_nl
    inc edx
    jmp .find_nl
.found_nl:
    inc edx
    sub ecx, edx                ; remaining len
    jle .reset_buf
    ; Check if remaining + new fits
    lea eax, [ecx + r13d]
    cmp eax, DT_CONSOLE_CAP - 4
    jge .reset_buf
    push rcx
    sub rsp, 8
    mov rdi, r8
    lea rsi, [r8 + rdx]
    mov edx, ecx
    call mem_copy
    add rsp, 8
    pop rcx
    mov [rbx + BS_CONSOLE_LOG_LEN], ecx
    jmp .do_copy

.reset_buf:
    xor ecx, ecx
    mov dword [rbx + BS_CONSOLE_LOG_LEN], 0

.do_copy:
    mov rdi, [rbx + BS_CONSOLE_LOG_PTR]
    movsxd rcx, ecx
    add rdi, rcx
    mov rsi, r12
    mov edx, r13d
    push rcx
    sub rsp, 8
    call mem_copy
    add rsp, 8
    pop rcx
    add ecx, r13d
    mov [rbx + BS_CONSOLE_LOG_LEN], ecx
    mov rax, [rbx + BS_CONSOLE_LOG_PTR]
    mov byte [rax + rcx], 0

    pop r13
    pop r12
    pop rbx
.ret_now:
    ret

; ============================================================================
; Internal helper: dt_fmt_bytes(rdi=val, rsi=dst) -> rax = len
; Formats byte count compactly as <n>B, <n>K, or <n>M.
; ============================================================================
dt_fmt_bytes:
    push rbx
    mov rbx, rsi
    cmp rdi, 1024
    jb .fmt_b
    cmp rdi, 1048576
    jb .fmt_k
    shr rdi, 20
    call u64_to_dec
    mov byte [rbx + rax], 'M'
    inc rax
    pop rbx
    ret
.fmt_k:
    shr rdi, 10
    call u64_to_dec
    mov byte [rbx + rax], 'K'
    inc rax
    pop rbx
    ret
.fmt_b:
    call u64_to_dec
    mov byte [rbx + rax], 'B'
    inc rax
    pop rbx
    ret

; ============================================================================
; Internal helper: dt_sanitize_preview(rdi=src, esi=src_len, rdx=dst, ecx=max_out) -> eax = out_len
; Trims leading whitespace and collapses control/whitespace chars into spaces.
; ============================================================================
dt_sanitize_preview:
    xor eax, eax
    test rdi, rdi
    jz .done
    test esi, esi
    jle .done
    test ecx, ecx
    jle .done

    ; Skip leading whitespace
    xor r8d, r8d
.skip_lead:
    cmp r8d, esi
    jge .done
    movzx r9d, byte [rdi + r8]
    cmp r9b, ' '
    ja .copy_loop
    inc r8d
    jmp .skip_lead

.copy_loop:
    xor r10d, r10d              ; prev_was_space = 0
.cl_iter:
    cmp r8d, esi
    jge .trim_tail
    cmp eax, ecx
    jge .trim_tail
    movzx r9d, byte [rdi + r8]
    inc r8d
    cmp r9b, ' '
    jbe .is_ws
    mov [rdx + rax], r9b
    inc eax
    xor r10d, r10d
    jmp .cl_iter
.is_ws:
    test r10d, r10d
    jnz .cl_iter
    mov byte [rdx + rax], ' '
    inc eax
    mov r10d, 1
    jmp .cl_iter

.trim_tail:
    test eax, eax
    jle .done
    cmp byte [rdx + rax - 1], ' '
    jne .done
    dec eax
    jmp .trim_tail

.done:
    ret

; ============================================================================
; Internal: dt_paint_elements(rdi=state_ptr, esi=y0)
; Renders indented DOM tree in DFS order with colored tags, id, class & text preview.
; ============================================================================
dt_paint_elements:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    ; Frame: 2048B DFS stack (256 entries * 8B: [node_idx:4, depth:4]) + 248B locals/scratch
    ; Total = 2296 bytes (2296 % 16 == 8 -> 16-byte aligned after 6 pushes!)
    sub rsp, 2296

    ; Stack layout:
    ; [rbp - 48]        = state_ptr (qword)
    ; [rbp - 56]        = fb_ptr (qword)
    ; [rbp - 64]        = doc_ptr (qword)
    ; [rbp - 72]        = nodes_ptr (qword)
    ; [rbp - 76]        = y0 (dword)
    ; [rbp - 80]        = skip_lines (dword)
    ; [rbp - 84]        = cur_row (dword)
    ; [rbp - 88]        = max_rows (dword)
    ; [rbp - 92]        = node_count (dword)
    ; [rbp - 96]        = dfs_sp (dword, 0..256)
    ; [rbp - 104]       = attr_vp (qword)
    ; [rbp - 112]       = attr_vl (qword)
    ; [rbp - 116]       = cur_x (dword)
    ; [rbp - 120]       = row_y (dword)
    ; [rbp - 124]       = cur_depth (dword)
    ; [rbp - 128]       = has_inline_txt (dword)
    ; [rbp - 136]       = inline_txt_ptr (qword)
    ; [rbp - 140]       = inline_txt_len (dword)
    ; [rbp - 144]       = has_elem_child (dword)
    ; [rbp - 272]       = scratch_buf[128]
    ; [rbp - 2320]      = dfs_stack[256 * 8]  (rsp + 16 .. rsp + 2063)
    mov [rbp - 48], rdi
    mov [rbp - 76], esi
    mov rbx, rdi
    lea rax, [rbx + BS_FB]
    mov [rbp - 56], rax
    lea rcx, [rbx + BS_DOC]
    mov [rbp - 64], rcx
    mov rax, [rcx + DOC_NODES_PTR]
    mov [rbp - 72], rax
    mov edx, [rcx + DOC_NODE_COUNT]
    mov [rbp - 92], edx

    test rax, rax
    jz .done
    test edx, edx
    jle .done

    mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    test eax, eax
    jns .sk_ok
    xor eax, eax
.sk_ok:
    mov [rbp - 80], eax
    mov dword [rbp - 84], 0     ; cur_row = 0
    mov dword [rbp - 88], 13    ; max_rows = 13 (13 * 18 = 234px)

    ; Push root node (0, depth 0)
    lea r12, [rsp + 16]         ; r12 = dfs_stack base
    mov dword [r12], 0          ; node_idx = 0
    mov dword [r12 + 4], 0      ; depth = 0
    mov dword [rbp - 96], 1     ; dfs_sp = 1

.dfs_loop:
    mov eax, [rbp - 96]
    test eax, eax
    jle .done
    mov ecx, [rbp - 84]
    cmp ecx, [rbp - 88]
    jge .done

    ; Pop top of DFS stack
    dec eax
    mov [rbp - 96], eax
    mov r13d, [r12 + rax * 8]       ; r13d = node_idx
    mov r14d, [r12 + rax * 8 + 4]   ; r14d = depth
    mov [rbp - 124], r14d

    test r13d, r13d
    js .dfs_loop
    cmp r13d, [rbp - 92]
    jge .dfs_loop

    movsxd r15, r13d
    shl r15, 7
    add r15, [rbp - 72]             ; r15 = DomNode*

    ; Push next_sibling first (except for root 0)
    test r13d, r13d
    jz .no_sib
    mov ecx, [r15 + NODE_NEXT_SIBLING]
    test ecx, ecx
    js .no_sib
    mov eax, [rbp - 96]
    cmp eax, 255
    jge .no_sib
    mov [r12 + rax * 8], ecx
    mov [r12 + rax * 8 + 4], r14d
    inc eax
    mov [rbp - 96], eax
.no_sib:

    mov eax, [r15 + NODE_TYPE]
    cmp eax, NODE_DOCUMENT
    je .node_doc
    cmp eax, NODE_ELEMENT
    je .node_elem
    cmp eax, NODE_TEXT
    je .node_text
    jmp .dfs_loop

.node_doc:
    mov ecx, [r15 + NODE_FIRST_CHILD]
    test ecx, ecx
    js .dfs_loop
    mov eax, [rbp - 96]
    cmp eax, 255
    jge .dfs_loop
    mov [r12 + rax * 8], ecx
    mov dword [r12 + rax * 8 + 4], 0
    inc eax
    mov [rbp - 96], eax
    jmp .dfs_loop

.node_text:
    ; Sanitize text; skip whitespace-only text nodes
    mov rdi, [r15 + NODE_TEXT_PTR]
    mov esi, [r15 + NODE_TEXT_LEN]
    lea rdx, [rbp - 272]
    mov ecx, 64
    call dt_sanitize_preview
    test eax, eax
    jle .dfs_loop

    ; Honor scroll skip
    cmp dword [rbp - 80], 0
    jle .nt_draw
    dec dword [rbp - 80]
    jmp .dfs_loop

.nt_draw:
    mov r8d, eax                ; preview len
    ; row_y = y0 + 34 + cur_row * 18
    mov eax, [rbp - 84]
    imul eax, 18
    add eax, [rbp - 76]
    add eax, 34
    mov edx, eax

    ; x = 12 + min(depth, 14) * 14
    mov esi, r14d
    cmp esi, 14
    jle .nt_d_ok
    mov esi, 14
.nt_d_ok:
    imul esi, 14
    add esi, 12

    mov rdi, [rbp - 56]         ; fb_ptr
    lea rcx, [rbp - 272]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    inc dword [rbp - 84]
    jmp .dfs_loop

.node_elem:
    ; Inspect direct children to check if element has only text children (compact inline display)
    mov dword [rbp - 128], 0    ; has_inline_txt = 0
    mov qword [rbp - 136], 0
    mov dword [rbp - 140], 0
    mov dword [rbp - 144], 0    ; has_elem_child = 0

    mov ecx, [r15 + NODE_FIRST_CHILD]
.chk_ch:
    test ecx, ecx
    js .chk_ch_done
    cmp ecx, [rbp - 92]
    jge .chk_ch_done
    movsxd rax, ecx
    shl rax, 7
    add rax, [rbp - 72]
    cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    jne .chk_ch_txt
    mov dword [rbp - 144], 1
    jmp .chk_ch_next
.chk_ch_txt:
    cmp dword [rax + NODE_TYPE], NODE_TEXT
    jne .chk_ch_next
    cmp dword [rbp - 128], 0
    jne .chk_ch_next
    ; Check if non-whitespace
    push rcx
    push rax
    mov rdi, [rax + NODE_TEXT_PTR]
    mov esi, [rax + NODE_TEXT_LEN]
    lea rdx, [rbp - 272]
    mov ecx, 48
    call dt_sanitize_preview
    mov edx, eax
    pop rax
    pop rcx
    test edx, edx
    jle .chk_ch_next
    mov dword [rbp - 128], 1
    mov r8, [rax + NODE_TEXT_PTR]
    mov [rbp - 136], r8
    mov r8d, [rax + NODE_TEXT_LEN]
    mov [rbp - 140], r8d
.chk_ch_next:
    mov ecx, [rax + NODE_NEXT_SIBLING]
    jmp .chk_ch
.chk_ch_done:

    ; If element has child elements, push first_child at depth + 1
    ; (If it only had text children, we display text inline on this row!)
    cmp dword [rbp - 144], 0
    je .elem_no_push
    mov ecx, [r15 + NODE_FIRST_CHILD]
    test ecx, ecx
    js .elem_no_push
    mov eax, [rbp - 96]
    cmp eax, 255
    jge .elem_no_push
    mov [r12 + rax * 8], ecx
    lea edx, [r14d + 1]
    mov [r12 + rax * 8 + 4], edx
    inc eax
    mov [rbp - 96], eax
.elem_no_push:

    ; Honor scroll skip
    cmp dword [rbp - 80], 0
    jle .elem_draw
    dec dword [rbp - 80]
    jmp .dfs_loop

.elem_draw:
    ; Compute row_y and cur_x
    mov eax, [rbp - 84]
    imul eax, 18
    add eax, [rbp - 76]
    add eax, 34
    mov [rbp - 120], eax

    mov eax, r14d
    cmp eax, 14
    jle .ed_ok
    mov eax, 14
.ed_ok:
    imul eax, 14
    add eax, 12
    mov [rbp - 116], eax

    ; 1. Build "<tag" in scratch_buf
    mov byte [rbp - 272], '<'
    mov edi, [r15 + NODE_TAG_ID]
    cmp edi, TAG_UNKNOWN
    jne .known_tag
    mov rsi, [r15 + NODE_TEXT_PTR]
    mov eax, [r15 + NODE_TEXT_LEN]
    test rsi, rsi
    jnz .got_tname
.known_tag:
    call dom_tag_name
    mov rsi, rax
    push rsi
    sub rsp, 8
    mov rdi, rax
    call str_len
    add rsp, 8
    pop rsi
.got_tname:
    cmp eax, 24
    jle .tlen_ok
    mov eax, 24
.tlen_ok:
    push rax
    sub rsp, 8
    lea rdi, [rbp - 271]
    mov edx, eax
    call mem_copy
    add rsp, 8
    pop rax
    inc eax                     ; include '<'
    push rax
    sub rsp, 8
    mov rdi, [rbp - 56]
    mov esi, [rbp - 116]
    mov edx, [rbp - 120]
    lea rcx, [rbp - 272]
    mov r8d, eax
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    add rsp, 8
    pop rax
    shl eax, 3
    add [rbp - 116], eax

    ; 2. Optional id="val" in #7EE787
    mov qword [rbp - 104], 0
    mov qword [rbp - 112], 0
    mov rdi, [rbp - 64]
    mov esi, r13d
    lea rdx, [rel s_attr_id]
    mov ecx, 2
    lea r8, [rbp - 104]
    lea r9, [rbp - 112]
    call dom_get_attr
    test eax, eax
    jz .chk_class
    mov rax, [rbp - 112]
    test rax, rax
    jle .chk_class
    cmp rax, 24
    jle .id_l_ok
    mov rax, 24
.id_l_ok:
    push rax
    sub rsp, 8
    lea rdi, [rbp - 272]
    lea rsi, [rel s_id_eq]
    mov edx, 5
    call mem_copy
    add rsp, 8
    pop rax
    push rax
    sub rsp, 8
    lea rdi, [rbp - 272 + 5]
    mov rsi, [rbp - 104]
    mov edx, eax
    call mem_copy
    add rsp, 8
    pop rax
    mov byte [rbp - 272 + 5 + rax], '"'
    add eax, 6
    push rax
    sub rsp, 8
    mov rdi, [rbp - 56]
    mov esi, [rbp - 116]
    mov edx, [rbp - 120]
    lea rcx, [rbp - 272]
    mov r8d, eax
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    add rsp, 8
    pop rax
    shl eax, 3
    add [rbp - 116], eax

    ; 3. Optional class="val" in #FFA657
.chk_class:
    mov qword [rbp - 104], 0
    mov qword [rbp - 112], 0
    mov rdi, [rbp - 64]
    mov esi, r13d
    lea rdx, [rel s_attr_class]
    mov ecx, 5
    lea r8, [rbp - 104]
    lea r9, [rbp - 112]
    call dom_get_attr
    test eax, eax
    jz .draw_gt
    mov rax, [rbp - 112]
    test rax, rax
    jle .draw_gt
    cmp rax, 28
    jle .cls_l_ok
    mov rax, 28
.cls_l_ok:
    push rax
    sub rsp, 8
    lea rdi, [rbp - 272]
    lea rsi, [rel s_cls_eq]
    mov edx, 8
    call mem_copy
    add rsp, 8
    pop rax
    push rax
    sub rsp, 8
    lea rdi, [rbp - 272 + 8]
    mov rsi, [rbp - 104]
    mov edx, eax
    call mem_copy
    add rsp, 8
    pop rax
    mov byte [rbp - 272 + 8 + rax], '"'
    add eax, 9
    push rax
    sub rsp, 8
    mov rdi, [rbp - 56]
    mov esi, [rbp - 116]
    mov edx, [rbp - 120]
    lea rcx, [rbp - 272]
    mov r8d, eax
    mov r9d, DT_ATTR_ORANGE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    add rsp, 8
    pop rax
    shl eax, 3
    add [rbp - 116], eax

    ; 4. Draw ">" in #79C0FF
.draw_gt:
    mov rdi, [rbp - 56]
    mov esi, [rbp - 116]
    mov edx, [rbp - 120]
    lea rcx, [rel s_gt]
    mov r8d, 1
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    add dword [rbp - 116], 12

    ; 5. Inline text preview (if leaf element had non-whitespace text)
    cmp dword [rbp - 144], 0
    jne .elem_next_row
    cmp dword [rbp - 128], 0
    je .elem_next_row
    mov rdi, [rbp - 136]
    mov esi, [rbp - 140]
    lea rdx, [rbp - 272]
    mov ecx, 48
    call dt_sanitize_preview
    test eax, eax
    jle .elem_next_row

    ; Clamp to available viewport width
    mov rcx, [rbp - 56]
    mov edx, [rcx + FB_WIDTH]
    sub edx, [rbp - 116]
    sub edx, 12
    sar edx, 3
    cmp edx, 1
    jl .elem_next_row
    cmp eax, edx
    jle .prev_ok
    mov eax, edx
.prev_ok:
    mov rdi, [rbp - 56]
    mov esi, [rbp - 116]
    mov edx, [rbp - 120]
    lea rcx, [rbp - 272]
    mov r8d, eax
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

.elem_next_row:
    inc dword [rbp - 84]
    jmp .dfs_loop

.done:
    add rsp, 2296
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: dt_paint_network(rdi=state_ptr, esi=y0)
; Renders Network request table + DNS/TLS/HTTP visual timing waterfall bars.
; ============================================================================
dt_paint_network:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 200                ; 200 % 16 == 8 -> aligned after 6 pushes

    ; Locals:
    ; [rbp - 48]  = state_ptr
    ; [rbp - 56]  = fb_ptr
    ; [rbp - 60]  = y0
    ; [rbp - 64]  = track_x
    ; [rbp - 68]  = track_w (180)
    ; [rbp - 72]  = max_total_us
    ; [rbp - 76]  = row_idx (0..10)
    ; [rbp - 80]  = entry_idx
    ; [rbp - 84]  = entry_count
    ; [rbp - 88]  = row_y
    ; [rbp - 96]  = netlog_ptr
    ; [rbp - 224] = fmt_buf[128]
    mov [rbp - 48], rdi
    mov [rbp - 60], esi
    mov rbx, rdi
    lea r12, [rbx + BS_FB]
    mov [rbp - 56], r12

    mov eax, [r12 + FB_WIDTH]
    sub eax, 196
    cmp eax, 440
    jge .tx_ok
    mov eax, 440
.tx_ok:
    mov [rbp - 64], eax         ; track_x
    mov dword [rbp - 68], 180   ; track_w

    ; Column Header Row at y0 + 34
    mov r13d, esi
    add r13d, 34

    mov rdi, r12
    mov esi, 12
    mov edx, r13d
    lea rcx, [rel s_col_status]
    mov r8d, 6
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 72
    mov edx, r13d
    lea rcx, [rel s_col_proto]
    mov r8d, 5
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 128
    mov edx, r13d
    lea rcx, [rel s_col_sec]
    mov r8d, 8
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 216
    mov edx, r13d
    lea rcx, [rel s_col_size]
    mov r8d, 4
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 332
    mov edx, r13d
    lea rcx, [rel s_col_time]
    mov r8d, 4
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 412
    mov edx, r13d
    lea rcx, [rel s_col_url]
    mov r8d, 3
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, [rbp - 64]
    mov edx, r13d
    lea rcx, [rel s_col_wf]
    mov r8d, 9
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Divider line at y0 + 52
    mov rdi, r12
    xor esi, esi
    mov edx, [rbp - 60]
    add edx, 52
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, DT_BORDER
    call fb_draw_hline

    ; Check if we have any network entries
    mov r14, [rbx + BS_NETLOG_PTR]
    mov [rbp - 96], r14
    mov r15d, [rbx + BS_NETLOG_COUNT]
    cmp r15d, NETLOG_MAX
    jle .cnt_ok
    mov r15d, NETLOG_MAX
.cnt_ok:
    mov [rbp - 84], r15d
    test r14, r14
    jz .empty
    test r15d, r15d
    jg .calc_max

.empty:
    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 60]
    add edx, 62
    lea rcx, [rel s_net_empty]
    mov r8d, 33
    mov r9d, DT_DIM
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .done

.calc_max:
    ; Compute max_total_us (floor 1000 us) for waterfall normalization
    mov eax, 1000
    xor ecx, ecx
.max_loop:
    cmp ecx, r15d
    jge .max_done
    mov rdx, rcx
    shl rdx, 7                  ; * NETLOG_ENTRY_SIZE (128)
    mov r8d, [r14 + rdx + NLOG_TOTAL_US]
    cmp r8d, eax
    jbe .max_next
    mov eax, r8d
.max_next:
    inc ecx
    jmp .max_loop
.max_done:
    mov [rbp - 72], eax

    ; Starting entry from BS_DEVTOOLS_SCROLL
    mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    test eax, eax
    jns .st_ok
    xor eax, eax
.st_ok:
    mov [rbp - 80], eax
    mov dword [rbp - 76], 0     ; row_idx = 0

.row_loop:
    mov eax, [rbp - 76]
    cmp eax, 11
    jge .done
    mov ecx, [rbp - 80]
    cmp ecx, [rbp - 84]
    jge .done

    ; row_y = y0 + 56 + row_idx * 19
    imul eax, 19
    add eax, [rbp - 60]
    add eax, 56
    mov [rbp - 88], eax

    ; Alternating subtle row tint
    test dword [rbp - 76], 1
    jz .no_alt
    mov rdi, r12
    xor esi, esi
    mov edx, [rbp - 88]
    sub edx, 1
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 19
    mov r9d, DT_ROW_ALT
    call fb_fill_rect
.no_alt:

    ; r15 = NetLogEntry*
    movsxd r15, dword [rbp - 80]
    shl r15, 7
    add r15, [rbp - 96]

    ; 1. Status (x = 12)
    mov eax, [r15 + NLOG_STATUS]
    test eax, eax
    jnz .st_num
    lea rcx, [rel s_dash3]
    mov r8d, 3
    mov r9d, DT_MUTED
    jmp .draw_status
.st_num:
    mov r9d, DT_ATTR_GREEN
    cmp eax, 300
    jb .st_col_ok
    mov r9d, DT_WARN_YELLOW
    cmp eax, 400
    jb .st_col_ok
    mov r9d, DT_ERR_RED
.st_col_ok:
    push r9
    sub rsp, 8
    mov edi, eax
    lea rsi, [rbp - 224]
    call u64_to_dec
    add rsp, 8
    pop r9
    lea rcx, [rbp - 224]
    mov r8d, eax
.draw_status:
    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 88]
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; 2. Protocol (x = 72)
    mov eax, [r15 + NLOG_USED_H2]
    cmp eax, 1
    je .p_h2
    cmp eax, 2
    je .p_file
    lea rcx, [rel s_proto_h1]
    mov r8d, 4
    mov r9d, DT_MUTED
    jmp .draw_proto
.p_h2:
    lea rcx, [rel s_proto_h2]
    mov r8d, 2
    mov r9d, DT_ACCENT
    jmp .draw_proto
.p_file:
    lea rcx, [rel s_proto_file]
    mov r8d, 4
    mov r9d, DT_FILE_PURPLE
.draw_proto:
    mov rdi, r12
    mov esi, 72
    mov edx, [rbp - 88]
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 3. Security (x = 128)
    cmp dword [r15 + NLOG_USED_H2], 2
    je .sec_loc
    cmp dword [r15 + NLOG_CERT_OK], 0
    jne .sec_v
    lea rcx, [rel s_sec_insec]
    mov r8d, 8
    mov r9d, DT_WARN_YELLOW
    jmp .draw_sec
.sec_loc:
    lea rcx, [rel s_sec_local]
    mov r8d, 5
    mov r9d, DT_MUTED
    jmp .draw_sec
.sec_v:
    lea rcx, [rel s_sec_ok]
    mov r8d, 8
    mov r9d, DT_ATTR_GREEN
.draw_sec:
    mov rdi, r12
    mov esi, 128
    mov edx, [rbp - 88]
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 4. Size: "<wire>-><raw>" (x = 216)
    mov edi, [r15 + NLOG_WIRE_BYTES]
    lea rsi, [rbp - 224]
    call dt_fmt_bytes
    mov r13d, eax
    mov byte [rbp - 224 + r13], '-'
    mov byte [rbp - 224 + r13 + 1], '>'
    add r13d, 2
    mov edi, [r15 + NLOG_BODY_BYTES]
    lea rsi, [rbp - 224 + r13]
    call dt_fmt_bytes
    add r13d, eax

    mov rdi, r12
    mov esi, 216
    mov edx, [rbp - 88]
    lea rcx, [rbp - 224]
    mov r8d, r13d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 5. Time (x = 332)
    mov eax, [r15 + NLOG_TOTAL_US]
    test eax, eax
    jz .t_zero
    cmp eax, 1000
    jae .t_ms
    lea rcx, [rel s_lt1_ms]
    mov r8d, 5
    jmp .draw_time
.t_zero:
    xor eax, eax
.t_ms:
    xor edx, edx
    mov ecx, 1000
    div ecx
    mov edi, eax
    lea rsi, [rbp - 224]
    call u64_to_dec
    mov byte [rbp - 224 + rax], ' '
    mov byte [rbp - 224 + rax + 1], 'm'
    mov byte [rbp - 224 + rax + 2], 's'
    lea r8d, [eax + 3]
    lea rcx, [rbp - 224]
.draw_time:
    mov rdi, r12
    mov esi, 332
    mov edx, [rbp - 88]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 6. Truncated URL (x = 412 .. track_x - 12)
    mov eax, [rbp - 64]
    sub eax, 424
    sar eax, 3
    cmp eax, 1
    jl .draw_wf
    mov r8d, [r15 + NLOG_URL_LEN]
    cmp r8d, 91
    jle .ul_cap1
    mov r8d, 91
.ul_cap1:
    cmp r8d, eax
    jle .ul_cap2
    mov r8d, eax
.ul_cap2:
    test r8d, r8d
    jle .draw_wf
    mov rdi, r12
    mov esi, 412
    mov edx, [rbp - 88]
    lea rcx, [r15 + NLOG_URL]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 7. Visual Timing Waterfall Bar (DNS=teal, TLS=purple, HTTP=blue)
.draw_wf:
    ; Background track
    mov rdi, r12
    mov esi, [rbp - 64]
    mov edx, [rbp - 88]
    add edx, 3
    mov ecx, [rbp - 68]
    mov r8d, 10
    mov r9d, DT_HDR_BG
    call fb_fill_rect

    mov r13d, [rbp - 64]        ; cur bar x
    mov r14d, [rbp - 68]        ; remaining track px (180)
    mov ecx, [rbp - 72]         ; max_total_us

    ; DNS segment
    mov eax, [r15 + NLOG_DNS_US]
    test eax, eax
    jz .wf_tls
    imul rax, 180
    xor edx, edx
    div rcx
    cmp eax, 2
    jge .dns_min
    mov eax, 2
.dns_min:
    cmp eax, r14d
    jle .dns_cap
    mov eax, r14d
.dns_cap:
    test eax, eax
    jle .wf_tls
    push rax
    sub rsp, 8
    mov rdi, r12
    mov esi, r13d
    mov edx, [rbp - 88]
    add edx, 3
    mov ecx, eax
    mov r8d, 10
    mov r9d, DT_WF_DNS
    call fb_fill_rect
    add rsp, 8
    pop rax
    add r13d, eax
    sub r14d, eax

.wf_tls:
    mov ecx, [rbp - 72]
    mov eax, [r15 + NLOG_TLS_US]
    test eax, eax
    jz .wf_http
    imul rax, 180
    xor edx, edx
    div rcx
    cmp eax, 2
    jge .tls_min
    mov eax, 2
.tls_min:
    cmp eax, r14d
    jle .tls_cap
    mov eax, r14d
.tls_cap:
    test eax, eax
    jle .wf_http
    push rax
    sub rsp, 8
    mov rdi, r12
    mov esi, r13d
    mov edx, [rbp - 88]
    add edx, 3
    mov ecx, eax
    mov r8d, 10
    mov r9d, DT_WF_TLS
    call fb_fill_rect
    add rsp, 8
    pop rax
    add r13d, eax
    sub r14d, eax

.wf_http:
    mov ecx, [rbp - 72]
    mov eax, [r15 + NLOG_TOTAL_US]
    mov edx, [r15 + NLOG_DNS_US]
    add edx, [r15 + NLOG_TLS_US]
    sub eax, edx
    jns .http_pos
    xor eax, eax
.http_pos:
    test eax, eax
    jnz .http_scale
    cmp dword [r15 + NLOG_TOTAL_US], 0
    je .row_next
    mov eax, 3
    jmp .http_cap
.http_scale:
    imul rax, 180
    xor edx, edx
    div rcx
    cmp eax, 3
    jge .http_cap
    mov eax, 3
.http_cap:
    cmp eax, r14d
    jle .http_draw
    mov eax, r14d
.http_draw:
    test eax, eax
    jle .row_next
    mov rdi, r12
    mov esi, r13d
    mov edx, [rbp - 88]
    add edx, 3
    mov ecx, eax
    mov r8d, 10
    mov r9d, DT_WF_HTTP
    call fb_fill_rect

.row_next:
    inc dword [rbp - 76]
    inc dword [rbp - 80]
    jmp .row_loop

.done:
    add rsp, 200
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: dt_paint_console(rdi=state_ptr, esi=y0)
; Renders scrollable JS Console output log + interactive bottom REPL prompt.
; ============================================================================
dt_paint_console:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; 72 % 16 == 8 -> aligned after 6 pushes

    ; Locals:
    ; [rbp - 48] = state_ptr
    ; [rbp - 56] = fb_ptr
    ; [rbp - 60] = y0
    ; [rbp - 64] = total_lines
    ; [rbp - 68] = start_line
    ; [rbp - 72] = max_cols
    mov [rbp - 48], rdi
    mov [rbp - 60], esi
    mov rbx, rdi
    lea r12, [rbx + BS_FB]
    mov [rbp - 56], r12

    mov eax, [r12 + FB_WIDTH]
    sub eax, 24
    sar eax, 3
    cmp eax, 8
    jge .mc_ok
    mov eax, 8
.mc_ok:
    mov [rbp - 72], eax

    ; Check if console log has content
    mov r13, [rbx + BS_CONSOLE_LOG_PTR]
    mov r14d, [rbx + BS_CONSOLE_LOG_LEN]
    test r13, r13
    jz .show_hint
    test r14d, r14d
    jg .count_lines

.show_hint:
    mov r8d, 77
    cmp r8d, [rbp - 72]
    jle .hint_l_ok
    mov r8d, [rbp - 72]
.hint_l_ok:
    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 60]
    add edx, 40
    lea rcx, [rel s_con_hint]
    mov r9d, DT_DIM
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .paint_prompt

.count_lines:
    ; Count '\n'-separated lines in r13[0..r14d-1]
    xor eax, eax                ; line_count = 0
    xor ecx, ecx                ; i = 0
.cnt_l:
    cmp ecx, r14d
    jge .cnt_end
    cmp byte [r13 + rcx], 10
    jne .cnt_n
    inc eax
.cnt_n:
    inc ecx
    jmp .cnt_l
.cnt_end:
    ; If last byte is not '\n', count partial trailing line
    cmp byte [r13 + r14 - 1], 10
    je .cnt_set
    inc eax
.cnt_set:
    mov [rbp - 64], eax

    ; start_line = max(0, total_lines - 11 - scroll)
    sub eax, 11
    sub eax, [rbx + BS_DEVTOOLS_SCROLL]
    test eax, eax
    jns .sl_ok
    xor eax, eax
.sl_ok:
    mov [rbp - 68], eax

    ; Walk lines and draw [start_line .. start_line + 11)
    xor r15d, r15d              ; cur_line_idx = 0
    xor ecx, ecx                ; pos = 0
    xor edx, edx                ; drawn_rows = 0
.line_loop:
    cmp ecx, r14d
    jge .paint_prompt
    cmp edx, 11
    jge .paint_prompt

    mov r8d, ecx                ; line_start
.scan_eol:
    cmp ecx, r14d
    jge .got_eol
    cmp byte [r13 + rcx], 10
    je .got_eol
    inc ecx
    jmp .scan_eol
.got_eol:
    mov r9d, ecx
    sub r9d, r8d                ; line_len
    cmp ecx, r14d
    jge .chk_draw_line
    inc ecx                     ; skip '\n'

.chk_draw_line:
    cmp r15d, [rbp - 68]
    jl .next_line

    ; Color by prefix: '>' blue, '<' green, '!' red, else text
    mov eax, DT_TEXT
    test r9d, r9d
    jle .l_col_ok
    movzx r10d, byte [r13 + r8]
    cmp r10b, '>'
    jne .chk_lt
    mov eax, DT_ACCENT
    jmp .l_col_ok
.chk_lt:
    cmp r10b, '<'
    jne .chk_bang
    mov eax, DT_ATTR_GREEN
    jmp .l_col_ok
.chk_bang:
    cmp r10b, '!'
    jne .l_col_ok
    mov eax, DT_ERR_RED
.l_col_ok:
    cmp r9d, [rbp - 72]
    jle .ll_ok
    mov r9d, [rbp - 72]
.ll_ok:
    test r9d, r9d
    jle .inc_drawn

    push rcx
    push rdx
    mov r10d, edx
    imul r10d, 18
    add r10d, [rbp - 60]
    add r10d, 36                ; y = y0 + 36 + row * 18

    mov rdi, r12
    mov esi, 12
    mov edx, r10d
    lea rcx, [r13 + r8]
    mov r8d, r9d
    mov r9d, eax
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    pop rdx
    pop rcx

.inc_drawn:
    inc edx
.next_line:
    inc r15d
    jmp .line_loop

    ; --- Interactive Prompt Bar at bottom (y0 + DEVTOOLS_H - 32, h = 32) ---
.paint_prompt:
    mov r13d, [rbp - 60]
    add r13d, DEVTOOLS_H - 32   ; prompt_y

    mov rdi, r12
    xor esi, esi
    mov edx, r13d
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 32
    mov r9d, DT_HDR_BG
    call fb_fill_rect

    ; Top 1px border (blue if focused, muted otherwise)
    mov r8d, DT_BORDER
    cmp dword [rbx + BS_CONSOLE_FOCUSED], 0
    je .pb_ok
    mov r8d, DT_ACCENT
.pb_ok:
    mov rdi, r12
    xor esi, esi
    mov edx, r13d
    mov ecx, [r12 + FB_WIDTH]
    call fb_draw_hline

    ; Prompt "> "
    mov rdi, r12
    mov esi, 12
    lea edx, [r13d + 8]
    lea rcx, [rel s_con_prompt]
    mov r8d, 2
    mov r9d, DT_ACCENT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Input string (tail-scrolled if wider than prompt bar)
    mov eax, [r12 + FB_WIDTH]
    sub eax, 44
    sar eax, 3
    cmp eax, 4
    jge .imax_ok
    mov eax, 4
.imax_ok:
    lea rsi, [rbx + BS_CONSOLE_IN]
    mov r8d, [rbx + BS_CONSOLE_IN_LEN]
    cmp r8d, eax
    jle .ilen_ok
    mov ecx, r8d
    sub ecx, eax
    add rsi, rcx
    mov r8d, eax
.ilen_ok:
    mov r14d, r8d               ; visible input chars
    test r8d, r8d
    jle .draw_caret

    mov rdi, r12
    mov rcx, rsi
    mov esi, 28
    lea edx, [r13d + 8]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

.draw_caret:
    cmp dword [rbx + BS_CONSOLE_FOCUSED], 0
    je .done
    mov rdi, r12
    mov esi, r14d
    shl esi, 3
    add esi, 28
    lea edx, [r13d + 7]
    mov ecx, 2
    mov r8d, 18
    mov r9d, DT_ACCENT
    call fb_fill_rect

.done:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; devtools_paint(rdi=state_ptr)
; Paints the full F12 split-pane DevTools drawer (header, sub-tabs, active pane).
; ============================================================================
devtools_paint:
    cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    je .ret_now

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120                ; 120 % 16 == 8 -> aligned after 6 pushes

    ; Locals:
    ; [rbp - 48]  = y0 (dword)
    ; [rbp - 56]  = cur_ptr (qword)
    ; [rbp - 152] = hdr_buf[96]
    mov rbx, rdi                ; state_ptr
    lea r12, [rbx + BS_FB]      ; fb_ptr

    mov r13d, [r12 + FB_HEIGHT]
    sub r13d, CHROME_BOT_H + DEVTOOLS_H
    cmp r13d, CHROME_HEADER_H
    jge .y0_ok
    mov r13d, CHROME_HEADER_H
.y0_ok:
    mov [rbp - 48], r13d

    ; 1. Pane dark background
    mov rdi, r12
    xor esi, esi
    mov edx, r13d
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, DEVTOOLS_H
    mov r9d, DT_BG
    call fb_fill_rect

    ; 2. 2px blue top splitter bar
    mov rdi, r12
    xor esi, esi
    mov edx, r13d
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 2
    mov r9d, DT_ACCENT
    call fb_fill_rect

    ; 3. Sub-tab header bar (y0 + 2 .. y0 + 30)
    mov rdi, r12
    xor esi, esi
    lea edx, [r13d + 2]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 28
    mov r9d, DT_HDR_BG
    call fb_fill_rect

    ; Header bottom 1px border
    mov rdi, r12
    xor esi, esi
    lea edx, [r13d + 29]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, DT_BORDER
    call fb_draw_hline

    ; 4. Sub-tabs: Elements (12..100), Network (108..196), Console (204..292)
    mov r14d, [rbx + BS_DEVTOOLS_TAB]

    ; --- Tab 0: Elements ---
    mov r9d, DT_MUTED
    xor eax, eax
    cmp r14d, DTAB_ELEMENTS
    jne .t0_draw
    mov r9d, DT_TEXT
    mov eax, LFLAG_BOLD
.t0_draw:
    mov rdi, r12
    mov esi, 24
    lea edx, [r13d + 8]
    lea rcx, [rel s_tab_elements]
    mov r8d, 8
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16
    cmp r14d, DTAB_ELEMENTS
    jne .t1
    mov rdi, r12
    mov esi, 12
    lea edx, [r13d + 28]
    mov ecx, 88
    mov r8d, 2
    mov r9d, DT_ACCENT
    call fb_fill_rect

    ; --- Tab 1: Network ---
.t1:
    mov r9d, DT_MUTED
    xor eax, eax
    cmp r14d, DTAB_NETWORK
    jne .t1_draw
    mov r9d, DT_TEXT
    mov eax, LFLAG_BOLD
.t1_draw:
    mov rdi, r12
    mov esi, 124
    lea edx, [r13d + 8]
    lea rcx, [rel s_tab_network]
    mov r8d, 7
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16
    cmp r14d, DTAB_NETWORK
    jne .t2
    mov rdi, r12
    mov esi, 108
    lea edx, [r13d + 28]
    mov ecx, 88
    mov r8d, 2
    mov r9d, DT_ACCENT
    call fb_fill_rect

    ; --- Tab 2: Console ---
.t2:
    mov r9d, DT_MUTED
    xor eax, eax
    cmp r14d, DTAB_CONSOLE
    jne .t2_draw
    mov r9d, DT_TEXT
    mov eax, LFLAG_BOLD
.t2_draw:
    mov rdi, r12
    mov esi, 220
    lea edx, [r13d + 8]
    lea rcx, [rel s_tab_console]
    mov r8d, 7
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16
    cmp r14d, DTAB_CONSOLE
    jne .hdr_summary
    mov rdi, r12
    mov esi, 204
    lea edx, [r13d + 28]
    mov ecx, 88
    mov r8d, 2
    mov r9d, DT_ACCENT
    call fb_fill_rect

    ; 5. Right-side live summary: "DOM: <N> nodes | Reqs: <M>"
.hdr_summary:
    lea r15, [rbp - 152]        ; write cursor
    mov rdi, r15
    lea rsi, [rel s_dom_pre]
    mov edx, 5
    call mem_copy
    add r15, 5

    mov edi, [rbx + BS_DOC + DOC_NODE_COUNT]
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_nodes_mid]
    mov edx, 15
    call mem_copy
    add r15, 15

    mov edi, [rbx + BS_NETLOG_COUNT]
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    lea rcx, [rbp - 152]
    sub r15, rcx                ; total summary len

    ; Measure summary width proportionally
    lea rdi, [rbp - 152]
    mov esi, r15d
    xor edx, edx
    call font_measure_text
    mov esi, [r12 + FB_WIDTH]
    sub esi, eax
    sub esi, 14
    cmp esi, 304
    jl .dispatch_tab

    mov rdi, r12
    lea edx, [r13d + 8]
    lea rcx, [rbp - 152]
    mov r8d, r15d
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], 0
    call fb_draw_text
    add rsp, 16

    ; 6. Dispatch active DevTools sub-tab
.dispatch_tab:
    mov rdi, rbx
    mov esi, r13d
    cmp r14d, DTAB_NETWORK
    je .call_net
    cmp r14d, DTAB_CONSOLE
    je .call_con
    call dt_paint_elements
    jmp .done
.call_net:
    call dt_paint_network
    jmp .done
.call_con:
    call dt_paint_console

.done:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_now:
    ret

; ============================================================================
; devtools_handle_click(rdi=state_ptr, rsi=mouse_x, rdx=mouse_y) -> rax (1 handled, 0 outside)
; ============================================================================
devtools_handle_click:
    cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    je .outside

    mov eax, [rdi + BS_FB + FB_HEIGHT]
    sub eax, CHROME_BOT_H       ; y1
    mov ecx, eax
    sub ecx, DEVTOOLS_H         ; y0
    cmp ecx, CHROME_HEADER_H
    jge .y0_ok
    mov ecx, CHROME_HEADER_H
.y0_ok:
    cmp edx, ecx
    jl .outside
    cmp edx, eax
    jge .outside

    ; Inside DevTools pane: clear page/URL focus
    mov dword [rdi + BS_URL_FOCUSED], 0
    mov dword [rdi + BS_FOCUSED_NODE], -1

    ; Check header sub-tab clicks (y0 .. y0 + 30)
    lea r8d, [ecx + DT_HDR_H]
    cmp edx, r8d
    jge .body_click

    ; Tab 0: Elements (12..100)
    cmp esi, 12
    jl .handled
    cmp esi, 100
    jge .chk_t1
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    jmp .handled

.chk_t1:
    ; Tab 1: Network (108..196)
    cmp esi, 108
    jl .handled
    cmp esi, 196
    jge .chk_t2
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_NETWORK
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    jmp .handled

.chk_t2:
    ; Tab 2: Console (204..292)
    cmp esi, 204
    jl .handled
    cmp esi, 292
    jge .handled
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 1
    jmp .handled

.body_click:
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    jne .unfocus_con
    mov dword [rdi + BS_CONSOLE_FOCUSED], 1
    jmp .handled
.unfocus_con:
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0

.handled:
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.outside:
    xor eax, eax
    ret

; ============================================================================
; devtools_handle_key(rdi=state_ptr, rsi=key, rdx=mods) -> rax (1 handled, 0 ignored)
; Handles Console REPL typing, Backspace, Enter (js_eval + live DOM repaint), Escape.
; ============================================================================
devtools_handle_key:
    cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    je .not_handled
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    jne .not_handled
    cmp dword [rdi + BS_CONSOLE_FOCUSED], 0
    je .not_handled

    ; Ignore Ctrl+key combos so global shortcuts (Ctrl+Q, Ctrl+T, etc.) still work
    test edx, MOD_CTRL
    jnz .not_handled

    ; Printable ASCII 0x20..0x7E
    cmp esi, 0x20
    jb .chk_special
    cmp esi, 0x7E
    ja .chk_special

    mov eax, [rdi + BS_CONSOLE_IN_LEN]
    cmp eax, 254
    jae .ret_handled
    mov [rdi + BS_CONSOLE_IN + rax], sil
    inc eax
    mov [rdi + BS_CONSOLE_IN_LEN], eax
    mov byte [rdi + BS_CONSOLE_IN + rax], 0
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.chk_special:
    cmp esi, UIKEY_BACKSPACE
    je .do_bs
    cmp esi, UIKEY_ESCAPE
    je .do_esc
    cmp esi, UIKEY_UP
    je .do_up
    cmp esi, UIKEY_DOWN
    je .do_down
    cmp esi, UIKEY_ENTER
    je .do_enter
    jmp .not_handled

.do_bs:
    mov eax, [rdi + BS_CONSOLE_IN_LEN]
    test eax, eax
    jle .ret_handled
    dec eax
    mov [rdi + BS_CONSOLE_IN_LEN], eax
    mov byte [rdi + BS_CONSOLE_IN + rax], 0
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.do_esc:
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.do_up:
    inc dword [rdi + BS_DEVTOOLS_SCROLL]
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.do_down:
    cmp dword [rdi + BS_DEVTOOLS_SCROLL], 0
    jle .ret_handled
    dec dword [rdi + BS_DEVTOOLS_SCROLL]
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.do_enter:
    push rbx
    push r12
    ; 2 pushes + ret = 24 bytes -> sub rsp, 536 makes 560 (16-byte aligned!)
    ; [rsp..rsp+511] = res_buf[512], [rsp+512] = res_len (qword)
    sub rsp, 536

    mov rbx, rdi
    mov dword [rbx + BS_DEVTOOLS_SCROLL], 0
    mov r12d, [rbx + BS_CONSOLE_IN_LEN]
    test r12d, r12d
    jle .enter_done

    ; 1. Append "> " + input + "\n" to console log
    mov rdi, rbx
    lea rsi, [rel s_con_prompt]
    mov edx, 2
    call dt_append_log

    mov rdi, rbx
    lea rsi, [rbx + BS_CONSOLE_IN]
    mov edx, r12d
    call dt_append_log

    mov rdi, rbx
    lea rsi, [rel s_nl]
    mov edx, 1
    call dt_append_log

    ; 2. Evaluate JS via js_eval(doc, code, len, res_buf, 512, &res_len)
    mov qword [rsp + 512], 0
    lea rdi, [rbx + BS_DOC]
    lea rsi, [rbx + BS_CONSOLE_IN]
    mov edx, r12d
    mov rcx, rsp
    mov r8d, 512
    lea r9, [rsp + 512]
    call js_eval

    mov r12, [rsp + 512]        ; res_len
    test rax, rax
    js .eval_err

    ; Success
    test r12, r12
    jle .eval_undef
    mov rdi, rbx
    lea rsi, [rel s_con_res_pre]
    mov edx, 2
    call dt_append_log

    mov rdi, rbx
    mov rsi, rsp
    mov edx, r12d
    call dt_append_log

    mov rdi, rbx
    lea rsi, [rel s_nl]
    mov edx, 1
    call dt_append_log
    jmp .chk_dirty

.eval_undef:
    mov rdi, rbx
    lea rsi, [rel s_con_undef]
    mov edx, 12
    call dt_append_log
    jmp .chk_dirty

.eval_err:
    test r12, r12
    jle .eval_err_fb
    mov rdi, rbx
    lea rsi, [rel s_con_err_pre]
    mov edx, 2
    call dt_append_log

    mov rdi, rbx
    mov rsi, rsp
    mov edx, r12d
    call dt_append_log

    mov rdi, rbx
    lea rsi, [rel s_nl]
    mov edx, 1
    call dt_append_log
    jmp .chk_dirty

.eval_err_fb:
    mov rdi, rbx
    lea rsi, [rel s_con_err_fb]
    mov edx, 8
    call dt_append_log

    ; 3. If JS mutated DOM/style, restyle & relayout immediately!
.chk_dirty:
    cmp dword [rbx + BS_DOC + DOC_DIRTY], 0
    je .clear_in
    lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov rdi, rbx
    call layout_build
    mov dword [rbx + BS_DOC + DOC_DIRTY], 0

.clear_in:
    mov dword [rbx + BS_CONSOLE_IN_LEN], 0
    mov byte [rbx + BS_CONSOLE_IN], 0

.enter_done:
    mov dword [rbx + BS_NEEDS_REPAINT], 1
    add rsp, 536
    pop r12
    pop rbx
.ret_handled:
    mov eax, 1
    ret

.not_handled:
    xor eax, eax
    ret
