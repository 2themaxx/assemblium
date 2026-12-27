; src/render/devtools.asm - Built-In F12 Split-Pane DevTools Drawer
; Elements DOM Inspector, Network Timing Waterfall & Interactive JS Console REPL
; Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

%include "abi.inc"

extern fb_fill_rect, fb_fill_rounded_rect_r, fb_draw_hline, fb_draw_text
extern font_measure_text
extern mem_copy, mem_zero, str_len, u64_to_dec, u64_to_hex
extern dom_tag_name, dom_get_attr
extern css_apply_document
extern js_eval
extern js_jit_get_count, js_jit_get_entry, js_jit_get_page_stats
extern g_sys_syscall_count, g_sys_sandbox_active
extern g_mem_mmap_count, g_mem_mmap_bytes
extern threads_get_count
extern ttf_is_active, ttf_get_cache_stats
extern layout_build
extern iso_get_info, sys_getpid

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
%define DT_CYAN             0xFF39C5CF
%define DT_MAGENTA          0xFFF778BA
%define DT_WF_DNS           0xFF39D353
%define DT_WF_TLS           0xFFA371F7
%define DT_WF_HTTP          0xFF58A6FF
%define DT_SEL_BG           0xFF1C2D42
%define DT_BADGE_BG         0xFF12261E
%define DT_CYAN_BG          0xFF102A33
%define DT_MAGENTA_BG       0xFF2B1626
%define DT_WARN_BG          0xFF2E2210
%define DT_PURPLE_BG        0xFF24173B

%define DT_HDR_H            30
%define DT_CONSOLE_CAP      16384
%define DT_JIT_SPLIT_X      468

section .bss
align 4
g_jit_sel_idx:      resd 1

section .rodata
s_tab_elements:     db "Elements"
s_tab_network:      db "Network"
s_tab_console:      db "Console"
s_tab_jit:          db "JIT"
s_tab_sys:          db "Sys"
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
s_proto_h3:         db "h3"
s_proto_h2:         db "h2"
s_proto_h1:         db "h1.1"
s_proto_file:       db "file"
s_sec_ok:           db "X.509 OK"
s_sec_pq:           db "PQ+X.509"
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

; JIT Inspector & Disassembler strings and tables
s_jit_hdr_l:        db "Compiled W^X Functions"
s_jit_badge:        db "PROT_READ | PROT_EXEC (W^X)"
s_jit_kind_js:      db "[JS JIT]"
s_jit_kind_wasm:    db "[WASM JIT]"
s_jit_empty1:       db "No JIT functions compiled yet."
s_jit_empty2:       db "Run a numeric JS/WASM function or click JIT Benchmark."
s_jit_dis_pre:      db "Disassembly @ 0x"
s_jit_dis_mid:      db " ("
s_jit_dis_suf:      db " B, RX)"
s_jit_dis_idle:     db "Live x86-64 Disassembly"
s_jit_dis_wait:     db "Waiting for W^X machine code..."
s_jit_calls_pre:    db "calls:"
s_jit_us_suf:       db "us"

; Sys Tab OS Telemetry strings
s_sys_hdr_l:        db "Linux x86-64 Kernel & Runtime Telemetry"
s_sys_badge_hdr:    db "ZERO LIBC | RAW SYSCALLS"
s_sys_l0:           db "Linux Syscalls"
s_sys_l1:           db "Memory (mmap)"
s_sys_l2:           db "OS Thread Pool"
s_sys_l3:           db "W^X JIT Pages"
s_sys_l4:           db "TrueType (.ttf)"
s_sys_l_iso:        db "Site Isolation"
s_sys_l5:           db "Sandbox / LSM"
s_sys_l_dsp:        db "Display Wire"
s_sys_l6:           db "CPU SIMD/Crypto"
s_sys_b_raw:        db "RAW ABI"
s_sys_b_mmap:       db "ARENAS"
s_sys_b_thr:        db "CLONE"
s_sys_b_wx:         db "PROT_RX"
s_sys_b_act:        db "ACTIVE"
s_sys_b_fb:         db "FALLBACK"
s_sys_b_inact:      db "INACTIVE"
s_sys_b_sgl:        db "SINGLE"
s_sys_b_cr:         db "CRASHED"
s_sys_b_x11:        db "X11"
s_sys_b_wl:         db "WAYLAND"
s_sys_b_cpu:        db "CPUID"
s_sys_sc_suf:       db " syscalls (direct syscall ABI, 0 libc)"
s_sys_m_mid1:       db " arenas, "
s_sys_m_mid2:       db " KB mapped | VmRSS: "
s_sys_kb_suf:       db " KB"
s_sys_th_suf:       db " workers (raw clone + futex, 0 libpthread)"
s_sys_wx_mid:       db " pages (PROT_READ|PROT_EXEC, 0 RWX) | "
s_sys_wx_suf:       db " B emitted"
s_sys_ttf_on:       db "Bezier scanline AA | cache hits: "
s_sys_ttf_ms:       db ", misses: "
s_sys_ttf_off:      db "Embedded bitmap AA (no .ttf loaded)"
s_sys_iso_pre:      db "ACTIVE | Browser PID "
s_sys_iso_mid1:     db " -> Renderer PID "
s_sys_iso_mid2:     db " ("
s_sys_iso_mid3:     db " tabs) | memfd "
s_sys_iso_suf:      db " KB zero-copy"
s_sys_iso_off:      db "Single-Process (pass --isolate)"
s_sys_lsm_both:     db "seccomp-bpf + Landlock LSM ACTIVE (0 libseccomp)"
s_sys_lsm_only:     db "seccomp-bpf + Landlock LSM ACTIVE"
s_sys_bpf_on:       db "seccomp-bpf ACTIVE (30-syscall BPF allowlist)"
s_sys_bpf_off:      db "pass --sandbox / --isolate for seccomp-bpf + Landlock"
s_sys_dsp_x11:      db "Raw X11 (AF_UNIX, 0 libX11)"
s_sys_dsp_wl:       db "Raw Wayland (wl_shm, 0 libwayland)"
s_cpu_sse2:         db "SSE2"
s_cpu_avx2:         db "AVX2"
s_cpu_aes:          db "AES-NI"
s_cpu_pclmul:       db "PCLMULQDQ"

; Compact x86-64 + SSE2 disassembler tables
da_hex_ch:          db "0123456789abcdef"
da_reg64:           db "raxrcxrdxrbxrsprbprsirdi"
da_reg64_hi:        db "r8 r9 r10r11r12r13r14r15"
da_reg64_hi_len:    db 2, 2, 3, 3, 3, 3, 3, 3
da_reg32:           db "eaxecxedxebxespebpesiedi"
da_reg32_hi:        db "r8d r9d r10dr11dr12dr13dr14dr15d"
da_reg32_hi_len:    db 3, 3, 4, 4, 4, 4, 4, 4
da_reg8:            db "alcldlblahchdhbh"
da_reg8_rex:        db "al cl dl bl splbplsildil"
da_reg8_rex_len:    db 2, 2, 2, 2, 3, 3, 3, 3
da_reg8_hi:         db "r8b r9b r10br11br12br13br14br15b"
da_reg8_hi_len:     db 3, 3, 4, 4, 4, 4, 4, 4
da_alu_tab:         db "add or  adc sbb and sub xor cmp "
da_alu_len:         db 3, 2, 3, 3, 3, 3, 3, 3
da_sh_tab:          db "rol ror rcl rcr shl shr sal sar "
da_f7_tab:          db "testtestnot neg mul imuldiv idiv"
da_f7_len:          db 4, 4, 3, 3, 3, 4, 3, 4
da_cc_tab:          db "o nob aee nebea s nsp npl geleg "
da_cc_len:          db 1, 2, 1, 2, 1, 2, 2, 1, 1, 2, 1, 2, 1, 2, 2, 1

da_s_push:          db "push "
da_s_pop:           db "pop "
da_s_mov:           db "mov "
da_s_movabs:        db "movabs "
da_s_movzx:         db "movzx "
da_s_movsx:         db "movsx "
da_s_lea:           db "lea "
da_s_test:          db "test "
da_s_xor:           db "xor "
da_s_imul:          db "imul "
da_s_call:          db "call "
da_s_jmp:           db "jmp "
da_s_inc:           db "inc "
da_s_dec:           db "dec "
da_s_leave:         db "leave"
da_s_ret:           db "ret"
da_s_cqo:           db "cqo"
da_s_cdq:           db "cdq"
da_s_nop:           db "nop"
da_s_set:           db "set"
da_s_cmov:          db "cmov"
da_s_db:            db "db 0x"
da_s_comma_cl:      db ", cl"
da_s_comma_sp:      db ", "
da_s_rip:           db "rip"
da_s_xmm:           db "xmm"
da_s_movsd:         db "movsd "
da_s_addsd:         db "addsd "
da_s_subsd:         db "subsd "
da_s_mulsd:         db "mulsd "
da_s_divsd:         db "divsd "
da_s_sqrtsd:        db "sqrtsd "
da_s_minsd:         db "minsd "
da_s_maxsd:         db "maxsd "
da_s_cvtsd2ss:      db "cvtsd2ss "
da_s_cvtsi2sd:      db "cvtsi2sd "
da_s_cvttsd2si:     db "cvttsd2si "
da_s_cvtsd2si:      db "cvtsd2si "
da_s_movss:         db "movss "
da_s_addss:         db "addss "
da_s_subss:         db "subss "
da_s_mulss:         db "mulss "
da_s_divss:         db "divss "
da_s_sqrtss:        db "sqrtss "
da_s_minss:         db "minss "
da_s_maxss:         db "maxss "
da_s_cvtss2sd:      db "cvtss2sd "
da_s_cvtsi2ss:      db "cvtsi2ss "
da_s_cvttss2si:     db "cvttss2si "
da_s_cvtss2si:      db "cvtss2si "
da_s_ucomisd:       db "ucomisd "
da_s_comisd:        db "comisd "
da_s_ucomiss:       db "ucomiss "
da_s_comiss:        db "comiss "
da_s_xorpd:         db "xorpd "
da_s_andpd:         db "andpd "
da_s_pxor:          db "pxor "
da_s_xorps:         db "xorps "
da_s_andps:         db "andps "
da_s_movapd:        db "movapd "
da_s_movaps:        db "movaps "
da_s_movdqa:        db "movdqa "
da_s_movd:          db "movd "
da_s_movq:          db "movq "

section .text

global devtools_paint, devtools_handle_click, devtools_handle_key, disasm_x64_one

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

    ; 2. Protocol (x = 72): h3=purple/cyan badge, h2=green, h1.1=gray, file=blue
    mov eax, [r15 + NLOG_PROTO]
    cmp eax, 3
    je .p_h3
    cmp eax, 1
    je .p_h2
    cmp eax, 2
    je .p_file
    lea rcx, [rel s_proto_h1]
    mov r8d, 4
    mov r9d, DT_MUTED
    mov r10d, LFLAG_MONO
    jmp .draw_proto
.p_h3:
    ; Bright purple/cyan h3 badge pill
    mov rdi, r12
    mov esi, 68
    mov edx, [rbp - 88]
    sub edx, 1
    mov ecx, 28
    mov r8d, 17
    mov r9d, DT_PURPLE_BG
    call fb_fill_rect
    lea rcx, [rel s_proto_h3]
    mov r8d, 2
    mov r9d, DT_CYAN
    mov r10d, LFLAG_MONO | LFLAG_BOLD
    jmp .draw_proto
.p_h2:
    lea rcx, [rel s_proto_h2]
    mov r8d, 2
    mov r9d, DT_ATTR_GREEN
    mov r10d, LFLAG_MONO | LFLAG_BOLD
    jmp .draw_proto
.p_file:
    lea rcx, [rel s_proto_file]
    mov r8d, 4
    mov r9d, DT_ACCENT
    mov r10d, LFLAG_MONO
.draw_proto:
    mov rdi, r12
    mov esi, 72
    mov edx, [rbp - 88]
    sub rsp, 16
    mov [rsp], r10
    call fb_draw_text
    add rsp, 16

    ; 3. Security (x = 128): PQ+X.509 violet/cyan badge (bit1), X.509 OK green (bit0), Local, Insecure
    cmp dword [r15 + NLOG_USED_H2], 2
    je .sec_loc
    mov eax, [r15 + NLOG_CERT_OK]
    test eax, 2
    jnz .sec_pq
    test eax, 1
    jnz .sec_v
    lea rcx, [rel s_sec_insec]
    mov r8d, 8
    mov r9d, DT_WARN_YELLOW
    mov r10d, LFLAG_MONO
    jmp .draw_sec
.sec_loc:
    lea rcx, [rel s_sec_local]
    mov r8d, 5
    mov r9d, DT_MUTED
    mov r10d, LFLAG_MONO
    jmp .draw_sec
.sec_pq:
    ; Bright violet/cyan pill badge for Post-Quantum X25519MLKEM768 + X.509
    mov rdi, r12
    mov esi, 124
    mov edx, [rbp - 88]
    sub edx, 1
    mov ecx, 72
    mov r8d, 17
    mov r9d, DT_PURPLE_BG
    call fb_fill_rect
    lea rcx, [rel s_sec_pq]
    mov r8d, 8
    mov r9d, DT_CYAN
    mov r10d, LFLAG_MONO | LFLAG_BOLD
    jmp .draw_sec
.sec_v:
    lea rcx, [rel s_sec_ok]
    mov r8d, 8
    mov r9d, DT_ATTR_GREEN
    mov r10d, LFLAG_MONO
.draw_sec:
    mov rdi, r12
    mov esi, 128
    mov edx, [rbp - 88]
    sub rsp, 16
    mov [rsp], r10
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
; Compact Pure-ASM x86-64 Machine-Code Disassembler
; ============================================================================

; da_puts(rdi=out, rsi=src, ecx=len) -> rax=new_out (clobbers rcx, rsi, rdi)
da_puts:
    mov rax, rdi
.cp:
    test ecx, ecx
    jz .done
    mov dl, [rsi]
    mov [rax], dl
    inc rsi
    inc rax
    dec ecx
    jmp .cp
.done:
    ret

; da_put_hex(rdi=out, rsi=val, edx=min_digits) -> rax=new_out
da_put_hex:
    push rdi
    mov byte [rdi], '0'
    mov byte [rdi + 1], 'x'
    mov rdi, rsi
    mov rsi, [rsp]
    add rsi, 2
    ; edx = min_digits
    call u64_to_hex
    pop rdi
    lea rax, [rdi + rax + 2]
    ret

; da_put_shex(rdi=out, rsi=signed_val, edx=always_plus) -> rax=new_out
da_put_shex:
    test rsi, rsi
    jns .pos
    mov byte [rdi], '-'
    inc rdi
    neg rsi
    mov edx, 1
    jmp da_put_hex
.pos:
    test edx, edx
    jz .no_plus
    mov byte [rdi], '+'
    inc rdi
.no_plus:
    mov edx, 1
    jmp da_put_hex

; da_put_reg64(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_reg64:
    and esi, 15
    cmp esi, 8
    jae .hi
    lea ecx, [esi + esi * 2]
    lea rsi, [rel da_reg64]
    add rsi, rcx
    mov ecx, 3
    jmp da_puts
.hi:
    sub esi, 8
    lea rdx, [rel da_reg64_hi_len]
    movzx ecx, byte [rdx + rsi]
    lea eax, [esi + esi * 2]
    lea rsi, [rel da_reg64_hi]
    add rsi, rax
    jmp da_puts

; da_put_reg32(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_reg32:
    and esi, 15
    cmp esi, 8
    jae .hi
    lea ecx, [esi + esi * 2]
    lea rsi, [rel da_reg32]
    add rsi, rcx
    mov ecx, 3
    jmp da_puts
.hi:
    sub esi, 8
    lea rdx, [rel da_reg32_hi_len]
    movzx ecx, byte [rdx + rsi]
    lea rdx, [rel da_reg32_hi]
    lea rsi, [rdx + rsi * 4]
    jmp da_puts

; da_put_reg8(rdi=out, esi=reg 0..15, edx=has_rex) -> rax=new_out
da_put_reg8:
    and esi, 15
    cmp esi, 8
    jae .hi
    test edx, edx
    jnz .rex_lo
    lea rdx, [rel da_reg8]
    lea rsi, [rdx + rsi * 2]
    mov ecx, 2
    jmp da_puts
.rex_lo:
    lea rdx, [rel da_reg8_rex_len]
    movzx ecx, byte [rdx + rsi]
    lea eax, [esi + esi * 2]
    lea rsi, [rel da_reg8_rex]
    add rsi, rax
    jmp da_puts
.hi:
    sub esi, 8
    lea rdx, [rel da_reg8_hi_len]
    movzx ecx, byte [rdx + rsi]
    lea rdx, [rel da_reg8_hi]
    lea rsi, [rdx + rsi * 4]
    jmp da_puts

; da_put_gpr(rdi=out, esi=reg 0..15, edx=rex) -> rax=new_out (64-bit if REX.W else 32-bit)
da_put_gpr:
    test edx, 8
    jnz da_put_reg64
    jmp da_put_reg32

; da_put_xmm(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_xmm:
    and esi, 15
    mov byte [rdi], 'x'
    mov byte [rdi + 1], 'm'
    mov byte [rdi + 2], 'm'
    cmp esi, 10
    jae .two
    add sil, '0'
    mov [rdi + 3], sil
    lea rax, [rdi + 4]
    ret
.two:
    mov byte [rdi + 3], '1'
    sub esi, 10
    add sil, '0'
    mov [rdi + 4], sil
    lea rax, [rdi + 5]
    ret

; ============================================================================
; disasm_x64_one(rdi=code_base, rsi=offset, rdx=max_len, rcx=out_buf) -> rax=insn_len
; Decodes one x86-64 + SSE2 instruction at code_base+offset into NUL-terminated
; Intel syntax in out_buf (caller supplies >= 80 bytes). Never reads past max_len;
; falls back to "db 0xXX" (len=1) for any unrecognized or truncated byte.
; ============================================================================
disasm_x64_one:
    cmp rsi, rdx
    jb .start
    mov byte [rcx], 0
    xor eax, eax
    ret
.start:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; 6 pushes + 40 + 8 ret = 96 (16-byte aligned!)

    ; Stack locals:
    ; [rsp + 0]  = dword op (primary opcode after prefixes)
    ; [rsp + 4]  = dword modrm_or_op2
    ; [rsp + 8]  = qword tmp1
    ; [rsp + 16] = qword tmp2
    ; [rsp + 24] = dword pfx (0, 0x66, 0xF2, 0xF3)
    ; [rsp + 28] = dword rex (0 or 0x40..0x4F)
    ; [rsp + 32] = dword op2 (saved for SSE/0F)
    mov r12, rdi                ; code_base
    mov r13, rsi                ; start_off
    mov r14, rdx                ; max_len
    mov r15, rcx                ; out_buf_start
    mov rbx, rsi                ; cur_off
    mov rbp, rcx                ; out_cur

    mov dword [rsp + 24], 0     ; pfx = 0
    mov dword [rsp + 28], 0     ; rex = 0

    movzx eax, byte [r12 + rbx]
    inc rbx

    ; --- Optional SSE/operand legacy prefix: 0x66, 0xF2, 0xF3 ---
    cmp al, 0xF2
    je .got_pfx
    cmp al, 0xF3
    je .got_pfx
    cmp al, 0x66
    jne .chk_rex
.got_pfx:
    mov [rsp + 24], eax
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx

    ; --- Optional REX prefix: 0x40..0x4F ---
.chk_rex:
    cmp al, 0x40
    jb .got_op
    cmp al, 0x4F
    ja .got_op
    mov [rsp + 28], eax
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx

.got_op:
    mov [rsp], eax              ; primary opcode

    ; If a legacy SSE prefix (66/F2/F3) was present, require 0x0F escape
    cmp dword [rsp + 24], 0
    je .no_pfx_dispatch
    cmp al, 0x0F
    jne .unknown
    jmp .sse_0f

.no_pfx_dispatch:
    ; --- 0x0F two-byte escape (with or without REX) ---
    cmp al, 0x0F
    je .esc_0f

    ; --- 0x50..0x57: push r64 (respects REX.B) ---
    cmp al, 0x50
    jb .chk_single
    cmp al, 0x57
    ja .chk_pop
    mov rdi, rbp
    lea rsi, [rel da_s_push]
    mov ecx, 5
    call da_puts
    mov rdi, rax
    mov esi, [rsp]
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 1
    shl edx, 3
    or esi, edx
    call da_put_reg64
    mov rbp, rax
    jmp .finish

    ; --- 0x58..0x5F: pop r64 (respects REX.B) ---
.chk_pop:
    cmp al, 0x5F
    ja .chk_single
    mov rdi, rbp
    lea rsi, [rel da_s_pop]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp]
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 1
    shl edx, 3
    or esi, edx
    call da_put_reg64
    mov rbp, rax
    jmp .finish

.chk_single:
    ; --- 0x90: nop ---
    cmp al, 0x90
    jne .chk_cqo
    mov rdi, rbp
    lea rsi, [rel da_s_nop]
    mov ecx, 3
    call da_puts
    mov rbp, rax
    jmp .finish

.chk_cqo:
    ; --- 0x99: cqo (REX.W) / cdq (no REX.W) ---
    cmp al, 0x99
    jne .chk_ret
    mov rdi, rbp
    lea rsi, [rel da_s_cdq]
    test dword [rsp + 28], 8
    jz .cqo_put
    lea rsi, [rel da_s_cqo]
.cqo_put:
    mov ecx, 3
    call da_puts
    mov rbp, rax
    jmp .finish

.chk_ret:
    ; --- 0xC3: ret ---
    cmp al, 0xC3
    jne .chk_leave
    mov rdi, rbp
    lea rsi, [rel da_s_ret]
    mov ecx, 3
    call da_puts
    mov rbp, rax
    jmp .finish

.chk_leave:
    ; --- 0xC9: leave ---
    cmp al, 0xC9
    jne .chk_push8
    mov rdi, rbp
    lea rsi, [rel da_s_leave]
    mov ecx, 5
    call da_puts
    mov rbp, rax
    jmp .finish

.chk_push8:
    ; --- 0x6A imm8: push imm8 ---
    cmp al, 0x6A
    jne .chk_mov_imm
    cmp rbx, r14
    jae .unknown
    movsx rsi, byte [r12 + rbx]
    inc rbx
    mov [rsp + 8], rsi
    mov rdi, rbp
    lea rsi, [rel da_s_push]
    mov ecx, 5
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    xor edx, edx
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_mov_imm:
    ; --- 0xB8..0xBF: movabs r64, imm64 (if REX.W) or mov r32, imm32 ---
    cmp al, 0xB8
    jb .chk_mov_mr
    cmp al, 0xBF
    ja .chk_mov_mr
    test dword [rsp + 28], 8
    jnz .movabs64
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    mov eax, [r12 + rbx]
    add rbx, 4
    mov [rsp + 8], rax
    mov rdi, rbp
    lea rsi, [rel da_s_mov]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp]
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 1
    shl edx, 3
    or esi, edx
    call da_put_reg32
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_hex
    mov rbp, rax
    jmp .finish
.movabs64:
    lea rcx, [rbx + 8]
    cmp rcx, r14
    ja .unknown
    mov rax, [r12 + rbx]
    add rbx, 8
    mov [rsp + 8], rax
    mov rdi, rbp
    lea rsi, [rel da_s_movabs]
    mov ecx, 7
    call da_puts
    mov rdi, rax
    mov esi, [rsp]
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 1
    shl edx, 3
    or esi, edx
    call da_put_reg64
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_hex
    mov rbp, rax
    jmp .finish

.chk_mov_mr:
    ; --- 0x89 /r: mov r/m, r ---
    cmp al, 0x89
    jne .chk_mov_rm
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], eax
    mov rdi, rbp
    lea rsi, [rel da_s_mov]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rbp, rax
    jmp .finish

.chk_mov_rm:
    ; --- 0x8B /r: mov r, r/m ---
    cmp al, 0x8B
    jne .chk_lea
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], eax
    mov rdi, rbp
    lea rsi, [rel da_s_mov]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.chk_lea:
    ; --- 0x8D /r: lea r, m ---
    cmp al, 0x8D
    jne .chk_test
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    mov ecx, eax
    and ecx, 0xC0
    cmp ecx, 0xC0
    je .unknown
    inc rbx
    mov [rsp + 4], eax
    mov rdi, rbp
    lea rsi, [rel da_s_lea]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.chk_test:
    ; --- 0x85 /r: test r/m, r ---
    cmp al, 0x85
    jne .chk_alu_mr
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], eax
    mov rdi, rbp
    lea rsi, [rel da_s_test]
    mov ecx, 5
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rbp, rax
    jmp .finish

.chk_alu_mr:
    ; --- {01,09,11,19,21,29,31,39} /r: alu r/m, r ---
    mov ecx, eax
    and ecx, 0xC7
    cmp ecx, 0x01
    jne .chk_alu_rm
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    shr eax, 3
    and eax, 7
    lea rcx, [rel da_alu_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_alu_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rbp, rax
    jmp .finish

.chk_alu_rm:
    ; --- {03,0B,13,1B,23,2B,33,3B} /r: alu r, r/m ---
    mov ecx, eax
    and ecx, 0xC7
    cmp ecx, 0x03
    jne .chk_alu_i8
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    shr eax, 3
    and eax, 7
    lea rcx, [rel da_alu_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_alu_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.chk_alu_i8:
    ; --- 0x83 /reg imm8: alu r/m, imm8 ---
    cmp al, 0x83
    jne .chk_alu_i32
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    lea rcx, [rel da_alu_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_alu_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    cmp rbx, r14
    jae .unknown
    movsx rcx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 16], rcx
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 16]
    xor edx, edx
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_alu_i32:
    ; --- 0x81 /reg imm32: alu r/m, imm32 ---
    cmp al, 0x81
    jne .chk_mov_i32
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    lea rcx, [rel da_alu_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_alu_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    movsxd rcx, dword [r12 + rbx]
    add rbx, 4
    mov [rsp + 16], rcx
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 16]
    xor edx, edx
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_mov_i32:
    ; --- 0xC7 /0 imm32: mov r/m, imm32 ---
    cmp al, 0xC7
    jne .chk_f7
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov eax, edx
    shr eax, 3
    and eax, 7
    test eax, eax
    jnz .unknown
    mov [rsp + 4], edx
    mov rdi, rbp
    lea rsi, [rel da_s_mov]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    movsxd rcx, dword [r12 + rbx]
    add rbx, 4
    mov [rsp + 16], rcx
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 16]
    xor edx, edx
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_f7:
    ; --- 0xFF /2 (call r/m64), /4 (jmp r/m64), /6 (push r/m64) ---
    cmp al, 0xFF
    jne .chk_f7_real
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    cmp eax, 6
    je .ff_push_op
    cmp eax, 2
    je .ff_call_op
    jmp .unknown
.ff_push_op:
    mov rdi, rbp
    lea rsi, [rel da_s_push]
    mov ecx, 5
    call da_puts
    jmp .ff_emit_op
.ff_call_op:
    mov rdi, rbp
    lea rsi, [rel da_s_call]
    mov ecx, 5
    call da_puts
.ff_emit_op:
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.chk_f7_real:
    ; --- 0xF7 /2..7: not/neg/mul/imul/div/idiv r/m ---
    cmp al, 0xF7
    jne .chk_shift_cl
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    cmp eax, 2
    jb .unknown
    lea rcx, [rel da_f7_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_f7_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.chk_shift_cl:
    ; --- 0xD3 /reg: shl/shr/sar r/m, cl ---
    cmp al, 0xD3
    jne .chk_shift_i8
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    lea rsi, [rel da_sh_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_cl]
    mov ecx, 4
    call da_puts
    mov rbp, rax
    jmp .finish

.chk_shift_i8:
    ; --- 0xC1 /reg imm8: shl/shr/sar r/m, imm8 ---
    cmp al, 0xC1
    jne .chk_jcc8
    cmp rbx, r14
    jae .unknown
    movzx edx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], edx
    mov eax, edx
    shr eax, 3
    and eax, 7
    lea rsi, [rel da_sh_tab]
    lea rsi, [rsi + rax * 4]
    mov rdi, rbp
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    cmp rbx, r14
    jae .unknown
    movzx rcx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 16], rcx
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 16]
    mov edx, 1
    call da_put_hex
    mov rbp, rax
    jmp .finish

.chk_jcc8:
    ; --- 0x70..0x7F rel8: jcc rel8 ---
    cmp al, 0x70
    jb .chk_jmp8
    cmp al, 0x7F
    ja .chk_jmp8
    cmp rbx, r14
    jae .unknown
    movsx rsi, byte [r12 + rbx]
    inc rbx
    mov [rsp + 8], rsi
    mov byte [rbp], 'j'
    inc rbp
    mov eax, [rsp]
    and eax, 0x0F
    lea rcx, [rel da_cc_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_cc_tab]
    lea rsi, [rsi + rax * 2]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_jmp8:
    ; --- 0xEB rel8: jmp rel8 ---
    cmp al, 0xEB
    jne .chk_call32
    cmp rbx, r14
    jae .unknown
    movsx rsi, byte [r12 + rbx]
    inc rbx
    mov [rsp + 8], rsi
    mov rdi, rbp
    lea rsi, [rel da_s_jmp]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_call32:
    ; --- 0xE8 rel32: call rel32 ---
    cmp al, 0xE8
    jne .chk_jmp32
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    movsxd rsi, dword [r12 + rbx]
    add rbx, 4
    mov [rsp + 8], rsi
    mov rdi, rbp
    lea rsi, [rel da_s_call]
    mov ecx, 5
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_jmp32:
    ; --- 0xE9 rel32: jmp rel32 ---
    cmp al, 0xE9
    jne .chk_ff
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    movsxd rsi, dword [r12 + rbx]
    add rbx, 4
    mov [rsp + 8], rsi
    mov rdi, rbp
    lea rsi, [rel da_s_jmp]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_shex
    mov rbp, rax
    jmp .finish

.chk_ff:
    ; --- 0xFF /0 (inc), /1 (dec), /2 (call r/m64), /4 (jmp r/m64) ---
    cmp al, 0xFF
    jne .unknown
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], eax
    mov ecx, eax
    shr ecx, 3
    and ecx, 7
    cmp ecx, 0
    je .ff_inc
    cmp ecx, 1
    je .ff_dec
    cmp ecx, 2
    je .ff_call
    cmp ecx, 4
    je .ff_jmp
    jmp .unknown
.ff_inc:
    mov rdi, rbp
    lea rsi, [rel da_s_inc]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish
.ff_dec:
    mov rdi, rbp
    lea rsi, [rel da_s_dec]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish
.ff_call:
    mov rdi, rbp
    lea rsi, [rel da_s_call]
    mov ecx, 5
    call da_puts
    jmp .ff_rm64
.ff_jmp:
    mov rdi, rbp
    lea rsi, [rel da_s_jmp]
    mov ecx, 4
    call da_puts
.ff_rm64:
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    or edx, 8                   ; call/jmp r/m64 is always 64-bit
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

    ; ========================================================================
    ; 0x0F Two-Byte Escape (No 66/F2/F3 prefix; optional REX in [rsp+28])
    ; ========================================================================
.esc_0f:
    cmp rbx, r14
    jae .unknown
    movzx eax, byte [r12 + rbx]
    inc rbx
    mov [rsp + 32], eax         ; op2

    ; 0x0F 0x80..0x8F rel32: jcc rel32
    cmp al, 0x80
    jb .esc_0f_cmov
    cmp al, 0x8F
    ja .esc_0f_setcc
    lea rcx, [rbx + 4]
    cmp rcx, r14
    ja .unknown
    movsxd rsi, dword [r12 + rbx]
    add rbx, 4
    mov [rsp + 8], rsi
    mov byte [rbp], 'j'
    inc rbp
    mov eax, [rsp + 32]
    and eax, 0x0F
    lea rcx, [rel da_cc_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_cc_tab]
    lea rsi, [rsi + rax * 2]
    mov rdi, rbp
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov rsi, [rsp + 8]
    mov edx, 1
    call da_put_shex
    mov rbp, rax
    jmp .finish

.esc_0f_cmov:
    ; 0x0F 0x40..0x4F /r: cmovcc r, r/m
    cmp al, 0x40
    jb .esc_0f_sse_np
    cmp al, 0x4F
    ja .esc_0f_sse_np
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    mov rdi, rbp
    lea rsi, [rel da_s_cmov]
    mov ecx, 4
    call da_puts
    mov rdi, rax
    mov eax, [rsp + 32]
    and eax, 0x0F
    lea rcx, [rel da_cc_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_cc_tab]
    lea rsi, [rsi + rax * 2]
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.esc_0f_sse_np:
    ; Unprefixed 0F SSE ops: ucomiss(2E), comiss(2F), xorps(57), andps(54), movaps(28/29)
    cmp al, 0x2E
    je .np_ucomiss
    cmp al, 0x2F
    je .np_comiss
    cmp al, 0x57
    je .np_xorps
    cmp al, 0x54
    je .np_andps
    cmp al, 0x28
    je .np_movaps_ld
    cmp al, 0x29
    je .np_movaps_st
    jmp .unknown
.np_ucomiss:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_ucomiss]
    mov ecx, 8
    jmp .sse_fmt_xmm_rm
.np_comiss:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_comiss]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.np_xorps:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_xorps]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.np_andps:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_andps]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.np_movaps_ld:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_movaps]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.np_movaps_st:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    lea rsi, [rel da_s_movaps]
    mov ecx, 7
    jmp .sse_fmt_rm_xmm

.esc_0f_setcc:
    ; 0x0F 0x90..0x9F /r (reg): setcc r8
    cmp al, 0x90
    jb .unknown
    cmp al, 0x9F
    ja .esc_0f_imul
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0xC0
    jne .unknown
    inc rbx
    mov [rsp + 4], ecx
    mov rdi, rbp
    lea rsi, [rel da_s_set]
    mov ecx, 3
    call da_puts
    mov rdi, rax
    mov eax, [rsp + 32]
    and eax, 0x0F
    lea rcx, [rel da_cc_len]
    movzx ecx, byte [rcx + rax]
    lea rsi, [rel da_cc_tab]
    lea rsi, [rsi + rax * 2]
    call da_puts
    mov byte [rax], ' '
    lea rdi, [rax + 1]
    mov esi, [rsp + 4]
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    call da_put_reg8
    mov rbp, rax
    jmp .finish

.esc_0f_imul:
    ; 0x0F 0xAF /r: imul r, r/m
    cmp al, 0xAF
    jne .esc_0f_movzx
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    inc rbx
    mov [rsp + 4], ecx
    mov rdi, rbp
    lea rsi, [rel da_s_imul]
    mov ecx, 5
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.esc_0f_movzx:
    ; 0x0F 0xB6 /r (reg): movzx r, r8
    cmp al, 0xB6
    je .do_mvzx
    cmp al, 0xBE
    jne .unknown
    lea rsi, [rel da_s_movsx]
    jmp .do_mvx_go
.do_mvzx:
    lea rsi, [rel da_s_movzx]
.do_mvx_go:
    cmp rbx, r14
    jae .unknown
    movzx ecx, byte [r12 + rbx]
    mov edx, ecx
    and edx, 0xC0
    cmp edx, 0xC0
    jne .unknown
    inc rbx
    mov [rsp + 4], ecx
    mov rdi, rbp
    mov ecx, 6
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    call da_put_reg8
    mov rbp, rax
    jmp .finish

    ; ========================================================================
    ; SSE / SSE2 Prefixed Instructions: {F2, F3, 66} [REX] 0F <op2> <modrm>
    ; ========================================================================
.sse_0f:
    lea rcx, [rbx + 2]
    cmp rcx, r14
    ja .unknown
    movzx eax, byte [r12 + rbx]
    movzx edx, byte [r12 + rbx + 1]
    add rbx, 2
    mov [rsp + 32], eax         ; op2
    mov [rsp + 4], edx          ; modrm

    mov ecx, [rsp + 24]         ; pfx
    cmp ecx, 0xF2
    je .sse_f2
    cmp ecx, 0xF3
    je .sse_f3
    cmp ecx, 0x66
    je .sse_66
    jmp .unknown

.sse_f2:
    cmp al, 0x10
    je .f2_movsd_ld
    cmp al, 0x11
    je .f2_movsd_st
    cmp al, 0x51
    je .f2_sqrtsd
    cmp al, 0x58
    je .f2_addsd
    cmp al, 0x59
    je .f2_mulsd
    cmp al, 0x5A
    je .f2_cvtsd2ss
    cmp al, 0x5C
    je .f2_subsd
    cmp al, 0x5D
    je .f2_minsd
    cmp al, 0x5E
    je .f2_divsd
    cmp al, 0x5F
    je .f2_maxsd
    cmp al, 0x2A
    je .f2_cvtsi2sd
    cmp al, 0x2C
    je .f2_cvttsd2si
    cmp al, 0x2D
    je .f2_cvtsd2si
    jmp .unknown
.f2_movsd_ld:
    lea rsi, [rel da_s_movsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_movsd_st:
    lea rsi, [rel da_s_movsd]
    mov ecx, 6
    jmp .sse_fmt_rm_xmm
.f2_sqrtsd:
    lea rsi, [rel da_s_sqrtsd]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.f2_addsd:
    lea rsi, [rel da_s_addsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_mulsd:
    lea rsi, [rel da_s_mulsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_cvtsd2ss:
    lea rsi, [rel da_s_cvtsd2ss]
    mov ecx, 9
    jmp .sse_fmt_xmm_rm
.f2_subsd:
    lea rsi, [rel da_s_subsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_minsd:
    lea rsi, [rel da_s_minsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_divsd:
    lea rsi, [rel da_s_divsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_maxsd:
    lea rsi, [rel da_s_maxsd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f2_cvtsi2sd:
    lea rsi, [rel da_s_cvtsi2sd]
    mov ecx, 9
    jmp .sse_fmt_xmm_gpr
.f2_cvttsd2si:
    lea rsi, [rel da_s_cvttsd2si]
    mov ecx, 10
    jmp .sse_fmt_gpr_xmm
.f2_cvtsd2si:
    lea rsi, [rel da_s_cvtsd2si]
    mov ecx, 9
    jmp .sse_fmt_gpr_xmm

.sse_f3:
    cmp al, 0x10
    je .f3_movss_ld
    cmp al, 0x11
    je .f3_movss_st
    cmp al, 0x51
    je .f3_sqrtss
    cmp al, 0x58
    je .f3_addss
    cmp al, 0x59
    je .f3_mulss
    cmp al, 0x5A
    je .f3_cvtss2sd
    cmp al, 0x5C
    je .f3_subss
    cmp al, 0x5D
    je .f3_minss
    cmp al, 0x5E
    je .f3_divss
    cmp al, 0x5F
    je .f3_maxss
    cmp al, 0x2A
    je .f3_cvtsi2ss
    cmp al, 0x2C
    je .f3_cvttss2si
    cmp al, 0x2D
    je .f3_cvtss2si
    jmp .unknown
.f3_movss_ld:
    lea rsi, [rel da_s_movss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_movss_st:
    lea rsi, [rel da_s_movss]
    mov ecx, 6
    jmp .sse_fmt_rm_xmm
.f3_sqrtss:
    lea rsi, [rel da_s_sqrtss]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.f3_addss:
    lea rsi, [rel da_s_addss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_mulss:
    lea rsi, [rel da_s_mulss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_cvtss2sd:
    lea rsi, [rel da_s_cvtss2sd]
    mov ecx, 9
    jmp .sse_fmt_xmm_rm
.f3_subss:
    lea rsi, [rel da_s_subss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_minss:
    lea rsi, [rel da_s_minss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_divss:
    lea rsi, [rel da_s_divss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_maxss:
    lea rsi, [rel da_s_maxss]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.f3_cvtsi2ss:
    lea rsi, [rel da_s_cvtsi2ss]
    mov ecx, 9
    jmp .sse_fmt_xmm_gpr
.f3_cvttss2si:
    lea rsi, [rel da_s_cvttss2si]
    mov ecx, 10
    jmp .sse_fmt_gpr_xmm
.f3_cvtss2si:
    lea rsi, [rel da_s_cvtss2si]
    mov ecx, 9
    jmp .sse_fmt_gpr_xmm

.sse_66:
    cmp al, 0x2E
    je .s66_ucomisd
    cmp al, 0x2F
    je .s66_comisd
    cmp al, 0x54
    je .s66_andpd
    cmp al, 0x57
    je .s66_xorpd
    cmp al, 0xEF
    je .s66_pxor
    cmp al, 0x28
    je .s66_movapd_ld
    cmp al, 0x29
    je .s66_movapd_st
    cmp al, 0x6F
    je .s66_movdqa_ld
    cmp al, 0x7F
    je .s66_movdqa_st
    cmp al, 0x6E
    je .s66_movdq_ld
    cmp al, 0x7E
    je .s66_movdq_st
    jmp .unknown
.s66_ucomisd:
    lea rsi, [rel da_s_ucomisd]
    mov ecx, 8
    jmp .sse_fmt_xmm_rm
.s66_comisd:
    lea rsi, [rel da_s_comisd]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.s66_andpd:
    lea rsi, [rel da_s_andpd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.s66_xorpd:
    lea rsi, [rel da_s_xorpd]
    mov ecx, 6
    jmp .sse_fmt_xmm_rm
.s66_pxor:
    lea rsi, [rel da_s_pxor]
    mov ecx, 5
    jmp .sse_fmt_xmm_rm
.s66_movapd_ld:
    lea rsi, [rel da_s_movapd]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.s66_movapd_st:
    lea rsi, [rel da_s_movapd]
    mov ecx, 7
    jmp .sse_fmt_rm_xmm
.s66_movdqa_ld:
    lea rsi, [rel da_s_movdqa]
    mov ecx, 7
    jmp .sse_fmt_xmm_rm
.s66_movdqa_st:
    lea rsi, [rel da_s_movdqa]
    mov ecx, 7
    jmp .sse_fmt_rm_xmm
.s66_movdq_ld:
    lea rsi, [rel da_s_movd]
    test dword [rsp + 28], 8
    jz .s66_mdq_l1
    lea rsi, [rel da_s_movq]
.s66_mdq_l1:
    mov ecx, 5
    jmp .sse_fmt_xmm_gpr
.s66_movdq_st:
    lea rsi, [rel da_s_movd]
    test dword [rsp + 28], 8
    jz .s66_mdq_s1
    lea rsi, [rel da_s_movq]
.s66_mdq_s1:
    mov ecx, 5
    jmp .sse_fmt_gprrm_xmm

    ; --- Shared SSE2 operand formatters (rsi=mnem, ecx=len, [rsp+4]=modrm, [rsp+28]=rex) ---
.sse_fmt_xmm_rm:
    mov rdi, rbp
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 4
    shl edx, 1
    or esi, edx
    call da_put_xmm
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_xmm
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.sse_fmt_rm_xmm:
    mov rdi, rbp
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_xmm
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 4
    shl edx, 1
    or esi, edx
    call da_put_xmm
    mov rbp, rax
    jmp .finish

.sse_fmt_xmm_gpr:
    mov rdi, rbp
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 4
    shl edx, 1
    or esi, edx
    call da_put_xmm
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.sse_fmt_gpr_xmm:
    mov rdi, rbp
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    mov ecx, edx
    and ecx, 4
    shl ecx, 1
    or esi, ecx
    call da_put_gpr
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_xmm
    test rax, rax
    jz .unknown
    mov rbp, rax
    jmp .finish

.sse_fmt_gprrm_xmm:
    mov rdi, rbp
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    mov edx, [rsp + 28]
    call .emit_rm_gpr
    test rax, rax
    jz .unknown
    mov rdi, rax
    lea rsi, [rel da_s_comma_sp]
    mov ecx, 2
    call da_puts
    mov rdi, rax
    mov esi, [rsp + 4]
    shr esi, 3
    and esi, 7
    mov edx, [rsp + 28]
    and edx, 4
    shl edx, 1
    or esi, edx
    call da_put_xmm
    mov rbp, rax
    jmp .finish

    ; --- Internal ModRM r/m emitters (rdi=out, esi=modrm, edx=rex; uses r12/rbx/r14) ---
.emit_rm_gpr:
    mov ecx, esi
    shr ecx, 6
    and ecx, 3
    cmp ecx, 3
    jne .emit_rm_mem
    and esi, 7
    mov ecx, edx
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    jmp da_put_gpr

.emit_rm_xmm:
    mov ecx, esi
    shr ecx, 6
    and ecx, 3
    cmp ecx, 3
    jne .emit_rm_mem
    and esi, 7
    mov ecx, edx
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    jmp da_put_xmm

.emit_rm_mem:
    ; ecx = mod (0..2), esi = modrm, edx = rex
    push r9
    push r10
    push r11                    ; 3 pushes + ret = 32B (16B aligned)
    mov r9d, ecx                ; mod
    mov r10d, esi
    and r10d, 7                 ; rm (0..7)
    mov r11d, edx               ; rex

    cmp r10d, 4
    je .rm_sib

    ; Non-SIB addressing
    cmp r9d, 0
    jne .rm_nonsib_disp
    cmp r10d, 5
    je .rm_rip_rel
    mov byte [rdi], '['
    inc rdi
    mov esi, r10d
    mov ecx, r11d
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    call da_put_reg64
    mov byte [rax], ']'
    inc rax
    jmp .rm_ret

.rm_rip_rel:
    lea rax, [rbx + 4]
    cmp rax, r14
    ja .rm_bad
    movsxd r9, dword [r12 + rbx]
    add rbx, 4
    mov byte [rdi], '['
    inc rdi
    lea rsi, [rel da_s_rip]
    mov ecx, 3
    call da_puts
    test r9, r9
    jz .rm_close
    mov rdi, rax
    mov rsi, r9
    mov edx, 1
    call da_put_shex
    jmp .rm_close

.rm_nonsib_disp:
    cmp r9d, 1
    jne .rm_d32
    cmp rbx, r14
    jae .rm_bad
    movsx r9, byte [r12 + rbx]
    inc rbx
    jmp .rm_emit_base
.rm_d32:
    lea rax, [rbx + 4]
    cmp rax, r14
    ja .rm_bad
    movsxd r9, dword [r12 + rbx]
    add rbx, 4
.rm_emit_base:
    mov byte [rdi], '['
    inc rdi
    mov esi, r10d
    mov ecx, r11d
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    call da_put_reg64
    test r9, r9
    jz .rm_close
    mov rdi, rax
    mov rsi, r9
    mov edx, 1
    call da_put_shex
    jmp .rm_close

.rm_sib:
    cmp rbx, r14
    jae .rm_bad
    movzx r10d, byte [r12 + rbx]    ; r10d = sib
    inc rbx
    ; mod==0 && base==5 (disp32 without base) -> fallback cleanly
    mov eax, r10d
    and eax, 7
    cmp r9d, 0
    jne .sib_disp
    cmp eax, 5
    je .rm_bad
    xor r8d, r8d                    ; disp = 0
    jmp .sib_emit
.sib_disp:
    cmp r9d, 1
    jne .sib_d32
    cmp rbx, r14
    jae .rm_bad
    movsx r8, byte [r12 + rbx]
    inc rbx
    jmp .sib_emit
.sib_d32:
    lea rax, [rbx + 4]
    cmp rax, r14
    ja .rm_bad
    movsxd r8, dword [r12 + rbx]
    add rbx, 4
.sib_emit:
    ; Save disp in r9 (r9 was mod, no longer needed!)
    mov r9, r8
    mov byte [rdi], '['
    inc rdi
    ; Base register = (sib & 7) | ((rex & 1) << 3)
    mov esi, r10d
    and esi, 7
    mov ecx, r11d
    and ecx, 1
    shl ecx, 3
    or esi, ecx
    call da_put_reg64
    ; Index register = ((sib >> 3) & 7) | ((rex & 2) << 2); index==4 means no index
    mov esi, r10d
    shr esi, 3
    and esi, 7
    mov ecx, r11d
    and ecx, 2
    shl ecx, 2
    or esi, ecx
    cmp esi, 4
    je .sib_chk_disp
    mov byte [rax], '+'
    lea rdi, [rax + 1]
    call da_put_reg64
    mov ecx, r10d
    shr ecx, 6
    test ecx, ecx
    jz .sib_chk_disp
    mov byte [rax], '*'
    mov dl, '2'
    cmp ecx, 1
    je .sib_sc
    mov dl, '4'
    cmp ecx, 2
    je .sib_sc
    mov dl, '8'
.sib_sc:
    mov [rax + 1], dl
    add rax, 2
.sib_chk_disp:
    test r9, r9
    jz .rm_close
    mov rdi, rax
    mov rsi, r9
    mov edx, 1
    call da_put_shex
.rm_close:
    mov byte [rax], ']'
    inc rax
.rm_ret:
    pop r11
    pop r10
    pop r9
    ret
.rm_bad:
    xor eax, eax
    pop r11
    pop r10
    pop r9
    ret

.unknown:
    ; Fallback: "db 0xXX" and consume exactly 1 byte
    mov rdi, r15
    lea rsi, [rel da_s_db]
    mov ecx, 5
    call da_puts
    movzx edi, byte [r12 + r13]
    mov rsi, rax
    mov edx, 2
    call u64_to_hex
    lea rbp, [r15 + 7]
    lea rbx, [r13 + 1]

.finish:
    mov byte [rbp], 0
    mov rax, rbx
    sub rax, r13
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: dt_paint_jit(rdi=state_ptr, esi=y0)
; Renders 4th DevTools tab: Compiled W^X Functions list + Live x86-64 Disassembler.
; ============================================================================
dt_paint_jit:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 392                ; 392 % 16 == 8 -> 16-byte aligned!

    ; Locals:
    ; [rbp - 48]  = state_ptr
    ; [rbp - 56]  = fb_ptr
    ; [rbp - 60]  = y0
    ; [rbp - 64]  = fn_count
    ; [rbp - 68]  = sel_idx
    ; [rbp - 72]  = row_i
    ; [rbp - 76]  = row_y
    ; [rbp - 80]  = code_off
    ; [rbp - 84]  = insn_idx
    ; [rbp - 88]  = drawn_rows
    ; [rbp - 92]  = insn_len
    ; [rbp - 96]  = scroll_off
    ; [rbp - 160] = jitinfo (64B)
    ; [rbp - 224] = sel_jitinfo (64B)
    ; [rbp - 320] = mnem_buf (96B)
    ; [rbp - 432] = fmt_buf (112B)
    mov [rbp - 48], rdi
    mov [rbp - 60], esi
    mov rbx, rdi
    lea r12, [rbx + BS_FB]
    mov [rbp - 56], r12

    ; Vertical column divider at x = DT_JIT_SPLIT_X (468)
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X
    mov edx, [rbp - 60]
    add edx, DT_HDR_H
    mov ecx, 1
    mov r8d, DEVTOOLS_H - DT_HDR_H
    mov r9d, DT_BORDER
    call fb_fill_rect

    ; Horizontal sub-header divider across full width at y0 + 54
    mov rdi, r12
    xor esi, esi
    mov edx, [rbp - 60]
    add edx, 54
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, DT_BORDER
    call fb_draw_hline

    ; Left column header: "Compiled W^X Functions"
    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_jit_hdr_l]
    mov r8d, 22
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; W^X badge pill: "PROT_READ | PROT_EXEC (W^X)" in #7EE787
    mov rdi, r12
    mov esi, 200
    mov edx, [rbp - 60]
    add edx, 34
    mov ecx, 232
    mov r8d, 18
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 208
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_jit_badge]
    mov r8d, 27
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; Query live compiled JIT function count
    call js_jit_get_count
    mov [rbp - 64], eax
    test eax, eax
    jg .has_fns

    ; Empty state: left & right hints
    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 60]
    add edx, 68
    lea rcx, [rel s_jit_empty1]
    mov r8d, 30
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 60]
    add edx, 90
    lea rcx, [rel s_jit_empty2]
    mov r8d, 54
    mov r9d, DT_DIM
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 8
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_jit_dis_idle]
    mov r8d, 23
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 8
    mov edx, [rbp - 60]
    add edx, 68
    lea rcx, [rel s_jit_dis_wait]
    mov r8d, 31
    mov r9d, DT_DIM
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .done

.has_fns:
    ; Clamp selected function index to [0..fn_count-1]
    mov ecx, [rel g_jit_sel_idx]
    test ecx, ecx
    jns .sel_ge0
    xor ecx, ecx
.sel_ge0:
    cmp ecx, eax
    jl .sel_ok
    lea ecx, [eax - 1]
.sel_ok:
    mov [rel g_jit_sel_idx], ecx
    mov [rbp - 68], ecx

    ; --- Left Column: List up to 9 compiled functions ---
    mov dword [rbp - 72], 0
.fn_loop:
    mov r13d, [rbp - 72]
    cmp r13d, [rbp - 64]
    jge .paint_disasm
    cmp r13d, 9
    jge .paint_disasm

    mov edi, r13d
    lea rsi, [rbp - 160]
    call js_jit_get_entry
    test rax, rax
    js .fn_next

    ; row_y = y0 + 58 + row_i * 24
    mov eax, r13d
    imul eax, 24
    add eax, [rbp - 60]
    add eax, 58
    mov [rbp - 76], eax

    ; Row highlight or alternating tint
    cmp r13d, [rbp - 68]
    jne .fn_not_sel
    mov rdi, r12
    mov esi, 4
    mov edx, [rbp - 76]
    sub edx, 2
    mov ecx, DT_JIT_SPLIT_X - 8
    mov r8d, 22
    mov r9d, DT_SEL_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 4
    mov edx, [rbp - 76]
    sub edx, 2
    mov ecx, 3
    mov r8d, 22
    mov r9d, DT_ACCENT
    call fb_fill_rect
    jmp .fn_draw_cols

.fn_not_sel:
    test r13d, 1
    jz .fn_draw_cols
    mov rdi, r12
    mov esi, 4
    mov edx, [rbp - 76]
    sub edx, 2
    mov ecx, DT_JIT_SPLIT_X - 8
    mov r8d, 22
    mov r9d, DT_ROW_ALT
    call fb_fill_rect

.fn_draw_cols:
    ; 0. Kind badge pill at x = 10: [JS JIT] (cyan) or [WASM JIT] (magenta)
    cmp dword [rbp - 160 + JITINFO_KIND], JITKIND_WASM
    je .fn_kind_wasm
    mov rdi, r12
    mov esi, 10
    mov edx, [rbp - 76]
    sub edx, 1
    mov ecx, 84
    mov r8d, 17
    mov r9d, DT_CYAN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 14
    mov edx, [rbp - 76]
    lea rcx, [rel s_jit_kind_js]
    mov r8d, 8
    mov r9d, DT_CYAN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    jmp .fn_name

.fn_kind_wasm:
    mov rdi, r12
    mov esi, 10
    mov edx, [rbp - 76]
    sub edx, 1
    mov ecx, 84
    mov r8d, 17
    mov r9d, DT_MAGENTA_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 12
    mov edx, [rbp - 76]
    lea rcx, [rel s_jit_kind_wasm]
    mov r8d, 10
    mov r9d, DT_MAGENTA
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; 1. Function name at x = 98 (#79C0FF, max 12 chars)
.fn_name:
    mov rcx, [rbp - 160 + JITINFO_NAME_PTR]
    mov r8d, [rbp - 160 + JITINFO_NAME_LEN]
    test rcx, rcx
    jz .fn_addr
    test r8d, r8d
    jle .fn_addr
    cmp r8d, 12
    jle .fn_nlen_ok
    mov r8d, 12
.fn_nlen_ok:
    mov eax, LFLAG_MONO
    cmp r13d, [rbp - 68]
    jne .fn_nfl_ok
    or eax, LFLAG_BOLD
.fn_nfl_ok:
    mov rdi, r12
    mov esi, 98
    mov edx, [rbp - 76]
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16

    ; 2. mmap address "0x<12-hex>" at x = 198 (#D2A8FF)
.fn_addr:
    mov byte [rbp - 432], '0'
    mov byte [rbp - 432 + 1], 'x'
    mov rdi, [rbp - 160 + JITINFO_CODE_PTR]
    lea rsi, [rbp - 432 + 2]
    mov edx, 12
    call u64_to_hex
    lea r8d, [eax + 2]
    cmp r8d, 14
    jle .fn_alen_ok
    mov r8d, 14
.fn_alen_ok:
    mov rdi, r12
    mov esi, 198
    mov edx, [rbp - 76]
    lea rcx, [rbp - 432]
    mov r9d, DT_FILE_PURPLE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 3. Byte size "<N>B" at x = 316 (#FFA657)
    mov edi, [rbp - 160 + JITINFO_CODE_SIZE]
    lea rsi, [rbp - 432]
    call u64_to_dec
    mov byte [rbp - 432 + rax], 'B'
    lea r8d, [eax + 1]
    mov rdi, r12
    mov esi, 316
    mov edx, [rbp - 76]
    lea rcx, [rbp - 432]
    mov r9d, DT_ATTR_ORANGE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 4. Call count "c:<N>" at x = 364 (#E6EDF3)
    mov byte [rbp - 432], 'c'
    mov byte [rbp - 432 + 1], ':'
    mov rdi, [rbp - 160 + JITINFO_CALL_COUNT]
    lea rsi, [rbp - 432 + 2]
    call u64_to_dec
    lea r8d, [eax + 2]
    cmp r8d, 6
    jle .fn_clen_ok
    mov r8d, 6
.fn_clen_ok:
    mov rdi, r12
    mov esi, 364
    mov edx, [rbp - 76]
    lea rcx, [rbp - 432]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 5. Timing "<us>us" at x = 416 (#7EE787)
    mov rdi, [rbp - 160 + JITINFO_LAST_US]
    lea rsi, [rbp - 432]
    call u64_to_dec
    mov byte [rbp - 432 + rax], 'u'
    mov byte [rbp - 432 + rax + 1], 's'
    lea r8d, [eax + 2]
    cmp r8d, 6
    jle .fn_tlen_ok
    mov r8d, 6
.fn_tlen_ok:
    mov rdi, r12
    mov esi, 416
    mov edx, [rbp - 76]
    lea rcx, [rbp - 432]
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

.fn_next:
    inc dword [rbp - 72]
    jmp .fn_loop

    ; ========================================================================
    ; Right Column: Live x86-64 + SSE2 Machine-Code Disassembler
    ; ========================================================================
.paint_disasm:
    mov edi, [rbp - 68]
    lea rsi, [rbp - 224]
    call js_jit_get_entry
    test rax, rax
    js .done

    ; Kind badge pill in disassembly header at x = DT_JIT_SPLIT_X + 8
    cmp dword [rbp - 224 + JITINFO_KIND], JITKIND_WASM
    je .dh_wasm_badge
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 8
    mov edx, [rbp - 60]
    add edx, 34
    mov ecx, 84
    mov r8d, 18
    mov r9d, DT_CYAN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 12
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_jit_kind_js]
    mov r8d, 8
    mov r9d, DT_CYAN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    jmp .dh_build_hdr

.dh_wasm_badge:
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 8
    mov edx, [rbp - 60]
    add edx, 34
    mov ecx, 84
    mov r8d, 18
    mov r9d, DT_MAGENTA_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 10
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_jit_kind_wasm]
    mov r8d, 10
    mov r9d, DT_MAGENTA
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Build header: "Disassembly @ 0x<addr> (<N> B, RX)"
.dh_build_hdr:
    lea r15, [rbp - 432]
    mov rdi, r15
    lea rsi, [rel s_jit_dis_pre]
    mov edx, 16
    call mem_copy
    add r15, 16

    mov rdi, [rbp - 224 + JITINFO_CODE_PTR]
    mov rsi, r15
    mov edx, 12
    call u64_to_hex
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_jit_dis_mid]
    mov edx, 2
    call mem_copy
    add r15, 2

    mov edi, [rbp - 224 + JITINFO_CODE_SIZE]
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_jit_dis_suf]
    mov edx, 7
    call mem_copy
    add r15, 7

    lea rcx, [rbp - 432]
    sub r15, rcx                ; header len

    ; Clamp header to available right-column width (starts at DT_JIT_SPLIT_X + 98)
    mov eax, [r12 + FB_WIDTH]
    sub eax, DT_JIT_SPLIT_X + 108
    sar eax, 3
    cmp eax, 8
    jl .done
    cmp r15d, eax
    jle .dh_len_ok
    mov r15d, eax
.dh_len_ok:
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 98
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rbp - 432]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Validate live RX code pointer & size
    mov r13, [rbp - 224 + JITINFO_CODE_PTR]
    mov r14d, [rbp - 224 + JITINFO_CODE_SIZE]
    test r13, r13
    jz .done
    test r14d, r14d
    jle .done
    cmp r14d, 4096
    jle .csz_ok
    mov r14d, 4096
.csz_ok:

    mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    test eax, eax
    jns .sc_ok
    xor eax, eax
.sc_ok:
    mov [rbp - 96], eax         ; scroll_off
    mov dword [rbp - 80], 0     ; code_off = 0
    mov dword [rbp - 84], 0     ; insn_idx = 0
    mov dword [rbp - 88], 0     ; drawn_rows = 0

.dis_loop:
    mov eax, [rbp - 88]
    cmp eax, 12                 ; 12 rows * 18px = 216px (y0+58 .. y0+274)
    jge .done
    mov esi, [rbp - 80]
    cmp esi, r14d
    jge .done

    ; Decode one instruction straight from live PROT_RX memory!
    mov rdi, r13
    mov edx, r14d
    lea rcx, [rbp - 320]
    call disasm_x64_one
    test eax, eax
    jle .done
    mov [rbp - 92], eax         ; insn_len

    ; Honor vertical scroll offset
    mov ecx, [rbp - 84]
    cmp ecx, [rbp - 96]
    jl .dis_advance

    ; row_y = y0 + 58 + drawn_rows * 18
    mov eax, [rbp - 88]
    imul eax, 18
    add eax, [rbp - 60]
    add eax, 58
    mov [rbp - 76], eax

    ; Subtle alternating row tint
    test dword [rbp - 88], 1
    jz .dis_no_alt
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 2
    mov edx, [rbp - 76]
    sub edx, 1
    mov ecx, [r12 + FB_WIDTH]
    sub ecx, DT_JIT_SPLIT_X + 2
    mov r8d, 18
    mov r9d, DT_ROW_ALT
    call fb_fill_rect
.dis_no_alt:

    ; 1. Offset "+0000:" at x = DT_JIT_SPLIT_X + 8 (#6E7681)
    mov byte [rbp - 432], '+'
    mov edi, [rbp - 80]
    lea rsi, [rbp - 432 + 1]
    mov edx, 4
    call u64_to_hex
    mov byte [rbp - 432 + 5], ':'
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 8
    mov edx, [rbp - 76]
    lea rcx, [rbp - 432]
    mov r8d, 6
    mov r9d, DT_DIM
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 2. Raw hex bytes at x = DT_JIT_SPLIT_X + 66 (#FFA657), up to 8 bytes
    lea rdi, [rbp - 432]
    lea r10, [rel da_hex_ch]
    mov ecx, [rbp - 92]         ; insn_len
    xor r11d, r11d              ; trunc_flag = 0
    cmp ecx, 8
    jle .hb_cnt_ok
    mov ecx, 7
    mov r11d, 1
.hb_cnt_ok:
    mov r8d, [rbp - 80]         ; start code_off
    xor r9d, r9d                ; i = 0
.hb_loop:
    cmp r9d, ecx
    jge .hb_end
    lea eax, [r8d + r9d]
    movzx edx, byte [r13 + rax]
    mov eax, edx
    shr eax, 4
    mov al, [r10 + rax]
    mov [rdi], al
    and edx, 0x0F
    mov dl, [r10 + rdx]
    mov [rdi + 1], dl
    mov byte [rdi + 2], ' '
    add rdi, 3
    inc r9d
    jmp .hb_loop
.hb_end:
    test r11d, r11d
    jz .hb_len
    mov byte [rdi], '.'
    mov byte [rdi + 1], '.'
    add rdi, 2
.hb_len:
    lea rcx, [rbp - 432]
    sub rdi, rcx
    mov r8d, edi
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 66
    mov edx, [rbp - 76]
    mov r9d, DT_ATTR_ORANGE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; 3. Decoded mnemonic (split at first space: opcode #7EE787 bold, operands #E6EDF3)
    lea rdi, [rbp - 320]
    call str_len
    mov r15d, eax               ; total mnem len
    test r15d, r15d
    jle .dis_row_inc

    ; Find first space in mnem_buf
    xor ecx, ecx
.find_sp:
    cmp ecx, r15d
    jge .sp_done
    cmp byte [rbp - 320 + rcx], ' '
    je .sp_done
    inc ecx
    jmp .find_sp
.sp_done:
    ; Draw opcode part [0..ecx) in #7EE787
    push rcx
    sub rsp, 8
    mov rdi, r12
    mov esi, DT_JIT_SPLIT_X + 268
    mov edx, [rbp - 76]
    lea rcx, [rbp - 320]
    mov r8d, [rsp + 8]
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    add rsp, 8
    pop rcx

    ; Draw operands part [ecx..r15d) in #E6EDF3 if present
    cmp ecx, r15d
    jge .dis_row_inc
    mov r8d, r15d
    sub r8d, ecx
    ; Clamp to right edge
    mov eax, [r12 + FB_WIDTH]
    mov esi, ecx
    shl esi, 3
    add esi, DT_JIT_SPLIT_X + 268   ; operand x
    sub eax, esi
    sub eax, 12
    sar eax, 3
    cmp eax, 1
    jl .dis_row_inc
    cmp r8d, eax
    jle .op_len_ok
    mov r8d, eax
.op_len_ok:
    mov rdi, r12
    mov edx, [rbp - 76]
    lea rax, [rbp - 320]
    add rax, rcx
    mov rcx, rax
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

.dis_row_inc:
    inc dword [rbp - 88]
.dis_advance:
    mov eax, [rbp - 92]
    add [rbp - 80], eax
    inc dword [rbp - 84]
    jmp .dis_loop

.done:
    add rsp, 392
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: dt_paint_sys(rdi=state_ptr, esi=y0)
; Renders 5th DevTools sub-tab: Live Linux Kernel & Runtime Telemetry Dashboard.
; ============================================================================
dt_paint_sys:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 328                ; 6 pushes + 328 + ret = 384 (16-byte aligned!)

    ; Locals:
    ; [rbp - 48]  = state_ptr
    ; [rbp - 56]  = fb_ptr
    ; [rbp - 60]  = y0
    ; [rbp - 64]  = row_y
    ; [rbp - 72]  = stat_a (qword)
    ; [rbp - 80]  = stat_b (qword)
    ; [rbp - 84]  = cpu_flags (dword: bit0=SSE2, bit1=AVX2, bit2=AES-NI, bit3=PCLMULQDQ)
    ; [rbp - 88]  = max_val_cols
    ; [rbp - 96]  = iso_pid (qword)
    ; [rbp - 104] = iso_crashed (qword)
    ; [rbp - 112] = iso_memfd (qword)
    ; [rbp - 120] = iso_landlock (qword)
    ; [rbp - 128] = iso_active (qword)
    ; [rbp - 136] = browser_pid (qword)
    ; [rbp - 328] = fmt_buf[192]
    mov [rbp - 48], rdi
    mov [rbp - 60], esi
    mov rbx, rdi
    lea r12, [rbx + BS_FB]
    mov [rbp - 56], r12

    mov eax, [r12 + FB_WIDTH]
    sub eax, 264
    sar eax, 3
    cmp eax, 8
    jge .mc_ok
    mov eax, 8
.mc_ok:
    mov [rbp - 88], eax

    ; Query Chrome Multi-Process Site Isolation & Browser PID upfront
    mov qword [rbp - 96], 0
    mov qword [rbp - 104], 0
    mov qword [rbp - 112], 0
    mov qword [rbp - 120], 0
    mov edi, [rbx + BS_ACTIVE_TAB]
    lea rsi, [rbp - 96]
    lea rdx, [rbp - 104]
    lea rcx, [rbp - 112]
    lea r8, [rbp - 120]
    call iso_get_info
    mov [rbp - 128], rax
    call sys_getpid
    mov [rbp - 136], rax

    ; Sub-header row at y0 + 35
    mov rdi, r12
    mov esi, 14
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_sys_hdr_l]
    mov r8d, 39
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Sub-header right pill badge: "ZERO LIBC | RAW SYSCALLS"
    mov rdi, r12
    mov esi, 340
    mov edx, [rbp - 60]
    add edx, 34
    mov ecx, 208
    mov r8d, 18
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 348
    mov edx, [rbp - 60]
    add edx, 35
    lea rcx, [rel s_sys_badge_hdr]
    mov r8d, 24
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; Horizontal divider at y0 + 54
    mov rdi, r12
    xor esi, esi
    mov edx, [rbp - 60]
    add edx, 54
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, DT_BORDER
    call fb_draw_hline

    ; ========================================================================
    ; Row 0: Linux Syscalls (y0 + 58)
    ; ========================================================================
    mov r13d, [rbp - 60]
    add r13d, 58
    mov [rbp - 64], r13d

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l0]
    mov r8d, 14
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 168
    mov edx, r13d
    lea rcx, [rel s_sys_b_raw]
    mov r8d, 7
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    lea r15, [rbp - 328]
    mov rdi, [rel g_sys_syscall_count]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_sc_suf]
    mov edx, 38
    call mem_copy
    add r15, 38
    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r0_len_ok
    mov r15d, [rbp - 88]
.r0_len_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 1: Memory (mmap Arenas) (y0 + 82)
    ; ========================================================================
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    xor esi, esi
    lea edx, [r13d - 3]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 23
    mov r9d, DT_ROW_ALT
    call fb_fill_rect

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l1]
    mov r8d, 13
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_SEL_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 172
    mov edx, r13d
    lea rcx, [rel s_sys_b_mmap]
    mov r8d, 6
    mov r9d, DT_ACCENT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    lea r15, [rbp - 328]
    mov rdi, [rel g_mem_mmap_count]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_m_mid1]
    mov edx, 9
    call mem_copy
    add r15, 9
    mov rdi, [rel g_mem_mmap_bytes]
    shr rdi, 10                 ; bytes -> KB
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_m_mid2]
    mov edx, 20
    call mem_copy
    add r15, 20
    mov rdi, [rbx + BS_RSS_KB]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_kb_suf]
    mov edx, 3
    call mem_copy
    add r15, 3
    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r1_len_ok
    mov r15d, [rbp - 88]
.r1_len_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 2: OS Thread Pool (y0 + 106)
    ; ========================================================================
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l2]
    mov r8d, 14
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_CYAN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 176
    mov edx, r13d
    lea rcx, [rel s_sys_b_thr]
    mov r8d, 5
    mov r9d, DT_CYAN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    call threads_get_count
    mov edi, eax
    lea r15, [rbp - 328]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_th_suf]
    mov edx, 42
    call mem_copy
    add r15, 42
    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r2_len_ok
    mov r15d, [rbp - 88]
.r2_len_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 3: W^X JIT Pages (y0 + 130)
    ; ========================================================================
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    xor esi, esi
    lea edx, [r13d - 3]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 23
    mov r9d, DT_ROW_ALT
    call fb_fill_rect

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l3]
    mov r8d, 13
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 168
    mov edx, r13d
    lea rcx, [rel s_sys_b_wx]
    mov r8d, 7
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov qword [rbp - 72], 0
    mov qword [rbp - 80], 0
    lea rdi, [rbp - 72]
    lea rsi, [rbp - 80]
    call js_jit_get_page_stats

    lea r15, [rbp - 328]
    mov rdi, [rbp - 72]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_wx_mid]
    mov edx, 38
    call mem_copy
    add r15, 38
    mov rdi, [rbp - 80]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_wx_suf]
    mov edx, 10
    call mem_copy
    add r15, 10
    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r3_len_ok
    mov r15d, [rbp - 88]
.r3_len_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 4: TrueType (.ttf) Engine (y0 + 154)
    ; ========================================================================
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l4]
    mov r8d, 15
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    call ttf_is_active
    test eax, eax
    jz .ttf_fallback

    ; Active TrueType engine
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 172
    mov edx, r13d
    lea rcx, [rel s_sys_b_act]
    mov r8d, 6
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov qword [rbp - 72], 0
    mov qword [rbp - 80], 0
    lea rdi, [rbp - 72]
    lea rsi, [rbp - 80]
    call ttf_get_cache_stats

    lea r15, [rbp - 328]
    mov rdi, r15
    lea rsi, [rel s_sys_ttf_on]
    mov edx, 33
    call mem_copy
    add r15, 33
    mov rdi, [rbp - 72]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    mov rdi, r15
    lea rsi, [rel s_sys_ttf_ms]
    mov edx, 10
    call mem_copy
    add r15, 10
    mov rdi, [rbp - 80]
    mov rsi, r15
    call u64_to_dec
    add r15, rax
    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r4_on_ok
    mov r15d, [rbp - 88]
.r4_on_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .row5_iso

.ttf_fallback:
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_WARN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 164
    mov edx, r13d
    lea rcx, [rel s_sys_b_fb]
    mov r8d, 8
    mov r9d, DT_WARN_YELLOW
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov r8d, 35
    cmp r8d, [rbp - 88]
    jle .r4_off_ok
    mov r8d, [rbp - 88]
.r4_off_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rel s_sys_ttf_off]
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 5: Site Isolation (Chrome Multi-Process + memfd) (y0 + 178)
    ; ========================================================================
.row5_iso:
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    xor esi, esi
    lea edx, [r13d - 3]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 23
    mov r9d, DT_ROW_ALT
    call fb_fill_rect

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l_iso]
    mov r8d, 14
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rax, [rbp - 128]        ; iso_active count
    test rax, rax
    jg .iso_on
    cmp dword [rbx + BS_ISOLATION_ACTIVE], 0
    jne .iso_on

    ; Single-process mode
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_WARN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 172
    mov edx, r13d
    lea rcx, [rel s_sys_b_sgl]
    mov r8d, 6
    mov r9d, DT_WARN_YELLOW
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov r8d, 31
    cmp r8d, [rbp - 88]
    jle .iso_off_ok
    mov r8d, [rbp - 88]
.iso_off_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rel s_sys_iso_off]
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .row6_bpf

.iso_on:
    ; Check crashed flag
    mov eax, [rbp - 104]
    or eax, [rbx + BS_RENDERER_CRASHED]
    test eax, eax
    jnz .iso_crashed

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 172
    mov edx, r13d
    lea rcx, [rel s_sys_b_act]
    mov r8d, 6
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    jmp .iso_fmt

.iso_crashed:
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_MAGENTA_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 168
    mov edx, r13d
    lea rcx, [rel s_sys_b_cr]
    mov r8d, 7
    mov r9d, DT_ERR_RED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

.iso_fmt:
    ; "ACTIVE | Browser PID <B> -> Renderer PID <R> (<N> tabs) | memfd <KB> KB zero-copy"
    lea r15, [rbp - 328]
    mov rdi, r15
    lea rsi, [rel s_sys_iso_pre]
    mov edx, 21
    call mem_copy
    add r15, 21

    mov rdi, [rbp - 136]        ; browser_pid
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_sys_iso_mid1]
    mov edx, 17
    call mem_copy
    add r15, 17

    mov edi, [rbp - 96]         ; iso_pid
    test edi, edi
    jnz .iso_pid_ok
    mov edi, [rbx + BS_RENDERER_PID]
.iso_pid_ok:
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_sys_iso_mid2]
    mov edx, 2
    call mem_copy
    add r15, 2

    mov rdi, [rbp - 128]        ; active_count
    test rdi, rdi
    jg .iso_cnt_ok
    mov edi, [rbx + BS_TAB_COUNT]
.iso_cnt_ok:
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_sys_iso_mid3]
    mov edx, 15
    call mem_copy
    add r15, 15

    mov rdi, [rbp - 112]        ; iso_memfd bytes
    test rdi, rdi
    jnz .iso_mfd_ok
    mov rdi, [rbx + BS_MEMFD_BYTES]
.iso_mfd_ok:
    shr rdi, 10                 ; KB
    mov rsi, r15
    call u64_to_dec
    add r15, rax

    mov rdi, r15
    lea rsi, [rel s_sys_iso_suf]
    mov edx, 13
    call mem_copy
    add r15, 13

    lea rcx, [rbp - 328]
    sub r15, rcx
    cmp r15d, [rbp - 88]
    jle .r5_iso_ok
    mov r15d, [rbp - 88]
.r5_iso_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rbp - 328]
    mov r8d, r15d
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 6: Sandbox / LSM (seccomp-bpf + Landlock LSM) (y0 + 202)
    ; ========================================================================
.row6_bpf:
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l5]
    mov r8d, 13
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov eax, [rbx + BS_LANDLOCK_ACTIVE]
    or eax, [rbp - 120]         ; iso_landlock
    mov ecx, [rel g_sys_sandbox_active]
    or ecx, [rbx + BS_SANDBOX_ACTIVE]
    mov edx, eax
    or edx, ecx
    test edx, edx
    jz .bpf_off

    push rax
    push rcx
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_BADGE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 172
    mov edx, r13d
    lea rcx, [rel s_sys_b_act]
    mov r8d, 6
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    pop rcx
    pop rax

    test eax, eax
    jz .bpf_only
    test ecx, ecx
    jz .lsm_only
    lea rcx, [rel s_sys_lsm_both]
    mov r8d, 48
    jmp .r6_draw
.lsm_only:
    lea rcx, [rel s_sys_lsm_only]
    mov r8d, 33
    jmp .r6_draw
.bpf_only:
    lea rcx, [rel s_sys_bpf_on]
    mov r8d, 45
.r6_draw:
    cmp r8d, [rbp - 88]
    jle .r6_on_ok
    mov r8d, [rbp - 88]
.r6_on_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    mov r9d, DT_ATTR_GREEN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .row7_dsp

.bpf_off:
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_WARN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 164
    mov edx, r13d
    lea rcx, [rel s_sys_b_inact]
    mov r8d, 8
    mov r9d, DT_WARN_YELLOW
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov r8d, 53
    cmp r8d, [rbp - 88]
    jle .r6_off_ok
    mov r8d, [rbp - 88]
.r6_off_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rel s_sys_bpf_off]
    mov r9d, DT_WARN_YELLOW
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 7: Display Wire (Raw X11 / Raw Wayland) (y0 + 226)
    ; ========================================================================
.row7_dsp:
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    xor esi, esi
    lea edx, [r13d - 3]
    mov ecx, [r12 + FB_WIDTH]
    mov r8d, 23
    mov r9d, DT_ROW_ALT
    call fb_fill_rect

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l_dsp]
    mov r8d, 12
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    cmp dword [rbx + BS_DISPLAY_BACKEND], 1
    je .dsp_wl

    ; Raw X11 backend
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_SEL_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 184
    mov edx, r13d
    lea rcx, [rel s_sys_b_x11]
    mov r8d, 3
    mov r9d, DT_ACCENT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov r8d, 27
    cmp r8d, [rbp - 88]
    jle .dsp_x11_ok
    mov r8d, [rbp - 88]
.dsp_x11_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rel s_sys_dsp_x11]
    mov r9d, DT_TEXT
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    jmp .row8_cpu

.dsp_wl:
    ; Raw Wayland backend
    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_CYAN_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 168
    mov edx, r13d
    lea rcx, [rel s_sys_b_wl]
    mov r8d, 7
    mov r9d, DT_CYAN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov r8d, 34
    cmp r8d, [rbp - 88]
    jle .dsp_wl_ok
    mov r8d, [rbp - 88]
.dsp_wl_ok:
    mov rdi, r12
    mov esi, 252
    mov edx, r13d
    lea rcx, [rel s_sys_dsp_wl]
    mov r9d, DT_CYAN
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16

    ; ========================================================================
    ; Row 8: CPU Hardware SIMD / Crypto (live cpuid) (y0 + 250)
    ; ========================================================================
.row8_cpu:
    add r13d, 24
    mov [rbp - 64], r13d

    mov rdi, r12
    mov esi, 14
    mov edx, r13d
    lea rcx, [rel s_sys_l6]
    mov r8d, 15
    mov r9d, DT_TAG_BLUE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    mov rdi, r12
    mov esi, 156
    lea edx, [r13d - 1]
    mov ecx, 82
    mov r8d, 17
    mov r9d, DT_PURPLE_BG
    call fb_fill_rect

    mov rdi, r12
    mov esi, 176
    mov edx, r13d
    lea rcx, [rel s_sys_b_cpu]
    mov r8d, 5
    mov r9d, DT_FILE_PURPLE
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    call fb_draw_text
    add rsp, 16

    ; Live CPUID feature detection (preserve rbx!)
    push rbx
    xor r14d, r14d              ; bit0=SSE2, bit1=AVX2, bit2=AES-NI, bit3=PCLMULQDQ
    xor eax, eax
    cpuid
    mov r15d, eax               ; max standard leaf
    cmp r15d, 1
    jb .cpu_done
    mov eax, 1
    xor ecx, ecx
    cpuid
    test edx, (1 << 26)         ; SSE2
    jz .no_sse2
    or r14d, 1
.no_sse2:
    test ecx, (1 << 25)         ; AES-NI
    jz .no_aes
    or r14d, 4
.no_aes:
    test ecx, (1 << 1)          ; PCLMULQDQ
    jz .no_pclmul
    or r14d, 8
.no_pclmul:
    cmp r15d, 7
    jb .cpu_done
    mov eax, 7
    xor ecx, ecx
    cpuid
    test ebx, (1 << 5)          ; AVX2
    jz .cpu_done
    or r14d, 2
.cpu_done:
    pop rbx
    mov [rbp - 84], r14d

    ; Pill 1: SSE2 (x = 252, w = 54)
    mov r9d, DT_HDR_BG
    test dword [rbp - 84], 1
    jz .p_sse2_bg
    mov r9d, DT_BADGE_BG
.p_sse2_bg:
    mov rdi, r12
    mov esi, 252
    lea edx, [r13d - 1]
    mov ecx, 54
    mov r8d, 17
    call fb_fill_rect
    mov r9d, DT_DIM
    mov eax, LFLAG_MONO
    test dword [rbp - 84], 1
    jz .p_sse2_tx
    mov r9d, DT_ATTR_GREEN
    or eax, LFLAG_BOLD
.p_sse2_tx:
    mov rdi, r12
    mov esi, 263
    mov edx, r13d
    lea rcx, [rel s_cpu_sse2]
    mov r8d, 4
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16

    ; Pill 2: AVX2 (x = 316, w = 54)
    mov r9d, DT_HDR_BG
    test dword [rbp - 84], 2
    jz .p_avx2_bg
    mov r9d, DT_BADGE_BG
.p_avx2_bg:
    mov rdi, r12
    mov esi, 316
    lea edx, [r13d - 1]
    mov ecx, 54
    mov r8d, 17
    call fb_fill_rect
    mov r9d, DT_DIM
    mov eax, LFLAG_MONO
    test dword [rbp - 84], 2
    jz .p_avx2_tx
    mov r9d, DT_ATTR_GREEN
    or eax, LFLAG_BOLD
.p_avx2_tx:
    mov rdi, r12
    mov esi, 327
    mov edx, r13d
    lea rcx, [rel s_cpu_avx2]
    mov r8d, 4
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16

    ; Pill 3: AES-NI (x = 380, w = 70)
    mov r9d, DT_HDR_BG
    test dword [rbp - 84], 4
    jz .p_aes_bg
    mov r9d, DT_BADGE_BG
.p_aes_bg:
    mov rdi, r12
    mov esi, 380
    lea edx, [r13d - 1]
    mov ecx, 70
    mov r8d, 17
    call fb_fill_rect
    mov r9d, DT_DIM
    mov eax, LFLAG_MONO
    test dword [rbp - 84], 4
    jz .p_aes_tx
    mov r9d, DT_ATTR_GREEN
    or eax, LFLAG_BOLD
.p_aes_tx:
    mov rdi, r12
    mov esi, 391
    mov edx, r13d
    lea rcx, [rel s_cpu_aes]
    mov r8d, 6
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16

    ; Pill 4: PCLMULQDQ (x = 460, w = 94)
    mov r9d, DT_HDR_BG
    test dword [rbp - 84], 8
    jz .p_pcl_bg
    mov r9d, DT_BADGE_BG
.p_pcl_bg:
    mov rdi, r12
    mov esi, 460
    lea edx, [r13d - 1]
    mov ecx, 94
    mov r8d, 17
    call fb_fill_rect
    mov r9d, DT_DIM
    mov eax, LFLAG_MONO
    test dword [rbp - 84], 8
    jz .p_pcl_tx
    mov r9d, DT_ATTR_GREEN
    or eax, LFLAG_BOLD
.p_pcl_tx:
    mov rdi, r12
    mov esi, 471
    mov edx, r13d
    lea rcx, [rel s_cpu_pclmul]
    mov r8d, 9
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16

    add rsp, 328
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
    jne .t3
    mov rdi, r12
    mov esi, 204
    lea edx, [r13d + 28]
    mov ecx, 88
    mov r8d, 2
    mov r9d, DT_ACCENT
    call fb_fill_rect

    ; --- Tab 3: JIT (x=296..364) ---
.t3:
    mov r9d, DT_MUTED
    xor eax, eax
    cmp r14d, DTAB_JIT
    jne .t3_draw
    mov r9d, DT_ATTR_GREEN
    mov eax, LFLAG_BOLD
.t3_draw:
    mov rdi, r12
    mov esi, 318
    lea edx, [r13d + 8]
    lea rcx, [rel s_tab_jit]
    mov r8d, 3
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16
    cmp r14d, DTAB_JIT
    jne .t4
    mov rdi, r12
    mov esi, 296
    lea edx, [r13d + 28]
    mov ecx, 68
    mov r8d, 2
    mov r9d, DT_ATTR_GREEN
    call fb_fill_rect

    ; --- Tab 4: Sys (x=368..436) ---
.t4:
    mov r9d, DT_MUTED
    xor eax, eax
    cmp r14d, DTAB_SYS
    jne .t4_draw
    mov r9d, DT_CYAN
    mov eax, LFLAG_BOLD
.t4_draw:
    mov rdi, r12
    mov esi, 390
    lea edx, [r13d + 8]
    lea rcx, [rel s_tab_sys]
    mov r8d, 3
    sub rsp, 16
    mov [rsp], rax
    call fb_draw_text
    add rsp, 16
    cmp r14d, DTAB_SYS
    jne .hdr_summary
    mov rdi, r12
    mov esi, 368
    lea edx, [r13d + 28]
    mov ecx, 68
    mov r8d, 2
    mov r9d, DT_CYAN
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

    ; Measure summary width in fixed-width monospace (8px/char, immune to TTF metrics)
    mov eax, r15d
    shl eax, 3                  ; text_w = len * 8
    mov esi, [r12 + FB_WIDTH]
    sub esi, eax
    sub esi, 18                 ; 18px right margin -> never clips at right edge
    cmp esi, 444
    jl .dispatch_tab

    mov rdi, r12
    lea edx, [r13d + 8]
    lea rcx, [rbp - 152]
    mov r8d, r15d
    mov r9d, DT_MUTED
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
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
    cmp r14d, DTAB_JIT
    je .call_jit
    cmp r14d, DTAB_SYS
    je .call_sys
    call dt_paint_elements
    jmp .done
.call_net:
    call dt_paint_network
    jmp .done
.call_con:
    call dt_paint_console
    jmp .done
.call_jit:
    call dt_paint_jit
    jmp .done
.call_sys:
    call dt_paint_sys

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
    jge .chk_t3
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 1
    jmp .handled

.chk_t3:
    ; Tab 3: JIT (296..364)
    cmp esi, 296
    jl .handled
    cmp esi, 364
    jge .chk_t4
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    jmp .handled

.chk_t4:
    ; Tab 4: Sys (368..436)
    cmp esi, 368
    jl .handled
    cmp esi, 436
    jge .handled
    mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_SYS
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    jmp .handled

.body_click:
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    je .focus_con
    mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    jne .handled
    ; Left column function row selection (x < DT_JIT_SPLIT_X, y >= y0 + 56)
    cmp esi, DT_JIT_SPLIT_X
    jge .handled
    lea r8d, [ecx + 56]
    cmp edx, r8d
    jl .handled
    mov eax, edx
    sub eax, r8d
    xor edx, edx
    mov r9d, 24
    div r9d                     ; eax = clicked row index (0..8)
    cmp eax, 9
    jae .handled
    push rdi
    push rax
    sub rsp, 8
    call js_jit_get_count
    add rsp, 8
    pop rcx                     ; clicked row
    pop rdi                     ; state_ptr
    cmp ecx, eax
    jge .handled
    mov [rel g_jit_sel_idx], ecx
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    jmp .handled

.focus_con:
    mov dword [rdi + BS_CONSOLE_FOCUSED], 1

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
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    je .jit_keys
    cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    jne .not_handled
    cmp dword [rdi + BS_CONSOLE_FOCUSED], 0
    je .not_handled
    jmp .con_keys

.jit_keys:
    ; Up/Down cycles selected compiled JIT function; PgUp/PgDn scrolls disassembly
    test edx, MOD_CTRL
    jnz .not_handled
    cmp esi, UIKEY_UP
    je .jit_up
    cmp esi, UIKEY_DOWN
    je .jit_down
    cmp esi, UIKEY_PGUP
    je .jit_pgup
    cmp esi, UIKEY_PGDN
    je .jit_pgdn
    jmp .not_handled
.jit_up:
    mov eax, [rel g_jit_sel_idx]
    test eax, eax
    jle .jit_handled
    dec eax
    mov [rel g_jit_sel_idx], eax
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    jmp .jit_handled
.jit_down:
    push rdi
    call js_jit_get_count
    pop rdi
    mov ecx, [rel g_jit_sel_idx]
    inc ecx
    cmp ecx, eax
    jge .jit_handled
    mov [rel g_jit_sel_idx], ecx
    mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    jmp .jit_handled
.jit_pgup:
    mov eax, [rdi + BS_DEVTOOLS_SCROLL]
    sub eax, 6
    jns .jit_sc_set
    xor eax, eax
    jmp .jit_sc_set
.jit_pgdn:
    mov eax, [rdi + BS_DEVTOOLS_SCROLL]
    add eax, 6
.jit_sc_set:
    mov [rdi + BS_DEVTOOLS_SCROLL], eax
.jit_handled:
    mov dword [rdi + BS_NEEDS_REPAINT], 1
    mov eax, 1
    ret

.con_keys:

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
