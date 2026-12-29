// Translated from src/render/devtools.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/devtools.asm - Built-In F12 Split-Pane DevTools Drawer
// Elements DOM Inspector, Network Timing Waterfall & Interactive JS Console REPL
// Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

// ============================================================================
// Dark DevTools Color Palette (0xAARRGGBB)
// ============================================================================

// Chrome 4-layer Box-Model Overlay colors (alpha=0x70 translucent ARGB)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_wgsl_count_fn:
    .skip 8
g_wgsl_entry_fn:
    .skip 8
.balign 4
g_jit_sel_idx:
    .skip 4
g_elem_row_count:
    .skip 4
g_elem_row_nodes:
    .skip 64

.section .rodata, "a", %progbits
.balign 4
s_picker_btn:
    .ascii "[+]"
s_tab_elements:
    .ascii "Elements"
s_tab_network:
    .ascii "Network"
s_tab_console:
    .ascii "Console"
s_tab_jit:
    .ascii "JIT"
s_tab_sys:
    .ascii "Sys"
s_tab_perf:
    .ascii "Perf"
s_dom_pre:
    .ascii "DOM: "
s_nodes_mid:
    .ascii " | Reqs: "
s_attr_id:
    .ascii "id"
s_attr_class:
    .ascii "class"
s_attr_style:
    .ascii "style"
s_lt:
    .byte 0x3c
s_gt:
    .byte 0x3e
s_id_eq:
    .ascii " id=\042"
s_cls_eq:
    .ascii " class=\042"
s_quote:
    .byte 0x22

// Elements/Styles split pane strings
s_sty_hdr:
    .ascii "Styles"
s_sty_hint:
    .ascii "Click a DOM node to inspect & edit CSS"
s_sty_disp:
    .ascii "display: "
s_sty_col:
    .ascii "color: #"
s_sty_bg:
    .ascii "background: #"
s_sty_bg_tr:
    .ascii "background: transparent"
s_sty_mar:
    .ascii "margin: "
s_sty_pad:
    .ascii "padding: "
s_sty_fs:
    .ascii "font-size: "
s_sty_px:
    .ascii "px"
s_sty_edit_lbl:
    .ascii "Live CSS (Enter to apply):"
s_sty_edit_ph:
    .ascii "color: #ff6b6b; background: #1f2937"
s_bm_margin:
    .ascii "margin"
s_bm_pad:
    .ascii "pad"
s_bm_content:
    .ascii "content"
// Display enum names (fixed 12-byte slots for 0..10)
s_disp_tab:
    .ascii "none        "
    .ascii "block       "
    .ascii "inline      "
    .ascii "inline-block"
    .ascii "flex        "
    .ascii "grid        "
    .ascii "table       "
    .ascii "table-row   "
    .ascii "table-cell  "
    .ascii "inline-flex "
    .ascii "contents    "
s_disp_len:
    .byte 4, 5, 6, 12, 4, 4, 5, 9, 10, 11, 8

s_col_status:
    .ascii "Status"
s_col_proto:
    .ascii "Proto"
s_col_sec:
    .ascii "Security"
s_col_size:
    .ascii "Size"
s_col_time:
    .ascii "Time"
s_col_url:
    .ascii "URL"
s_col_wf:
    .ascii "Waterfall"
s_net_empty:
    .ascii "No network requests recorded yet."
s_dash3:
    .ascii "---"
s_proto_h3:
    .ascii "h3"
s_proto_h2:
    .ascii "h2"
s_proto_h1:
    .ascii "h1.1"
s_proto_file:
    .ascii "file"
s_sec_ok:
    .ascii "X.509 OK"
s_sec_pq:
    .ascii "PQ+X.509"
s_sec_local:
    .ascii "Local"
s_sec_insec:
    .ascii "Insecure"
s_sec_blocked:
    .ascii "BLOCKED (MV3)"
s_st_blk:
    .ascii "BLK"
s_arrow:
    .ascii "->"
s_ms_suf:
    .ascii " ms"
s_lt1_ms:
    .ascii "<1 ms"

s_con_hint:
    .ascii "// Assemblium JS Console - type JS (e.g. document.title, 2+2) and press Enter"
s_con_prompt:
    .ascii "> "
s_con_res_pre:
    .ascii "< "
s_con_err_pre:
    .ascii "! "
s_con_undef:
    .ascii "< undefined"
    .byte 10
s_con_err_fb:
    .ascii "! Error"
    .byte 10
s_nl:
    .byte 10

// JIT Inspector & Disassembler strings and tables
s_jit_hdr_l:
    .ascii "Compiled W^X Functions"
s_jit_badge:
    .ascii "PROT_READ | PROT_EXEC (W^X)"
s_jit_kind_js:
    .ascii "[JS JIT]"
s_jit_kind_wasm:
    .ascii "[WASM JIT]"
s_jit_kind_wgsl:
    .ascii "[WGSL AVX2 JIT]"
s_dbg_bp:
    .ascii "[Breakpoint]"
s_dbg_pause:
    .ascii "[Pause]"
s_dbg_resume:
    .ascii "[Resume]"
s_dbg_step:
    .ascii "[Step Over]"
s_dbg_state:
    .ascii "| State: "
s_dbg_running:
    .ascii "RUNNING"
s_dbg_paused:
    .ascii "PAUSED"
s_dbg_line:
    .ascii " | Line: "
s_dbg_bpl:
    .ascii " | BP: "

// Perf Flamegraph tab strings & 10-stage tables
s_perf_hdr:
    .ascii "Pipeline Perf Flamegraph"
s_perf_tot:
    .ascii "Total: "
s_perf_sys:
    .ascii " | Syscalls: "
s_perf_rss:
    .ascii " | VmRSS: "
s_perf_us:
    .ascii " us"
// 10 stage names (fixed 12-byte slots)
s_perf_names:
    .ascii "DNS         "
    .ascii "PQ/TLS      "
    .ascii "HTTP/2-3    "
    .ascii "Brotli/Gzip "
    .ascii "HTML Parse  "
    .ascii "CSS4 Cascade"
    .ascii "Layout      "
    .ascii "JS Exec     "
    .ascii "W^X JIT     "
    .ascii "Paint       "
s_perf_name_len:
    .byte 3, 6, 8, 11, 10, 12, 6, 7, 7, 5
.balign 4
s_perf_colors:
    .word 0xff39d353    // DNS (emerald)
    .word 0xffa371f7    // PQ/TLS (violet)
    .word 0xff58a6ff    // HTTP/2-3 (sky blue)
    .word 0xff39c5cf    // Brotli/Gzip (cyan)
    .word 0xffffa657    // HTML Parse (orange)
    .word 0xfff778ba    // CSS4 Cascade (magenta)
    .word 0xffd29922    // Layout (amber)
    .word 0xff79c0ff    // JS Exec (light blue)
    .word 0xff7ee787    // W^X JIT (lime)
    .word 0xffff7b72    // Paint (coral red)
s_jit_empty1:
    .ascii "No JIT functions compiled yet."
s_jit_empty2:
    .ascii "Run a numeric JS/WASM function or click JIT Benchmark."
s_jit_dis_pre:
    .ascii "Disassembly @ 0x"
s_jit_dis_mid:
    .ascii " ("
s_jit_dis_suf:
    .ascii " B, RX)"
s_jit_dis_idle:
    .ascii "Live x86-64 Disassembly"
s_jit_dis_wait:
    .ascii "Waiting for W^X machine code..."
s_jit_calls_pre:
    .ascii "calls:"
s_jit_us_suf:
    .ascii "us"

// Sys Tab OS Telemetry strings
s_sys_hdr_l:
    .ascii "Linux x86-64 Kernel & Runtime Telemetry"
s_sys_badge_hdr:
    .ascii "ZERO LIBC | RAW SYSCALLS"
s_sys_l0:
    .ascii "Linux Syscalls"
s_sys_l1:
    .ascii "Memory (mmap)"
s_sys_l2:
    .ascii "OS Thread Pool"
s_sys_l3:
    .ascii "W^X JIT Pages"
s_sys_l4:
    .ascii "TrueType (.ttf)"
s_sys_l_iso:
    .ascii "Site Isolation"
s_sys_l5:
    .ascii "Sandbox / LSM"
s_sys_l_dsp:
    .ascii "Display Wire"
s_sys_l6:
    .ascii "CPU SIMD/Crypto"
s_sys_b_raw:
    .ascii "RAW ABI"
s_sys_b_mmap:
    .ascii "ARENAS"
s_sys_b_thr:
    .ascii "CLONE"
s_sys_b_wx:
    .ascii "PROT_RX"
s_sys_b_act:
    .ascii "ACTIVE"
s_sys_b_fb:
    .ascii "FALLBACK"
s_sys_b_inact:
    .ascii "INACTIVE"
s_sys_b_sgl:
    .ascii "SINGLE"
s_sys_b_cr:
    .ascii "CRASHED"
s_sys_b_x11:
    .ascii "X11"
s_sys_b_wl:
    .ascii "WAYLAND"
s_sys_b_cpu:
    .ascii "CPUID"
s_sys_sc_suf:
    .ascii " syscalls (direct syscall ABI, 0 libc)"
s_sys_m_mid1:
    .ascii " arenas, "
s_sys_m_mid2:
    .ascii " KB mapped | VmRSS: "
s_sys_kb_suf:
    .ascii " KB"
s_sys_th_suf:
    .ascii " workers (raw clone + futex, 0 libpthread)"
s_sys_wx_mid:
    .ascii " pages (PROT_READ|PROT_EXEC, 0 RWX) | "
s_sys_wx_suf:
    .ascii " B emitted"
s_sys_ttf_on:
    .ascii "Bezier scanline AA | cache hits: "
s_sys_ttf_ms:
    .ascii ", misses: "
s_sys_ttf_off:
    .ascii "Embedded bitmap AA (no .ttf loaded)"
s_sys_iso_pre:
    .ascii "ACTIVE | Browser PID "
s_sys_iso_mid1:
    .ascii " -> Renderer PID "
s_sys_iso_mid2:
    .ascii " ("
s_sys_iso_mid3:
    .ascii " tabs) | memfd "
s_sys_iso_suf:
    .ascii " KB zero-copy"
s_sys_iso_off:
    .ascii "Single-Process (pass --isolate)"
s_sys_lsm_both:
    .ascii "seccomp-bpf + Landlock LSM ACTIVE (0 libseccomp)"
s_sys_lsm_only:
    .ascii "seccomp-bpf + Landlock LSM ACTIVE"
s_sys_bpf_on:
    .ascii "seccomp-bpf ACTIVE (30-syscall BPF allowlist)"
s_sys_bpf_off:
    .ascii "pass --sandbox / --isolate for seccomp-bpf + Landlock"
s_sys_dsp_x11:
    .ascii "Raw X11 (AF_UNIX, 0 libX11)"
s_sys_dsp_wl:
    .ascii "Raw Wayland (wl_shm, 0 libwayland)"
s_cpu_sse2:
    .ascii "SSE2"
s_cpu_avx2:
    .ascii "AVX2"
s_cpu_aes:
    .ascii "AES-NI"
s_cpu_pclmul:
    .ascii "PCLMULQDQ"

// Compact x86-64 + SSE2 disassembler tables
da_hex_ch:
    .ascii "0123456789abcdef"
da_reg64:
    .ascii "raxrcxrdxrbxrsprbprsirdi"
da_reg64_hi:
    .ascii "r8 r9 r10r11r12r13r14r15"
da_reg64_hi_len:
    .byte 2, 2, 3, 3, 3, 3, 3, 3
da_reg32:
    .ascii "eaxecxedxebxespebpesiedi"
da_reg32_hi:
    .ascii "r8d r9d r10dr11dr12dr13dr14dr15d"
da_reg32_hi_len:
    .byte 3, 3, 4, 4, 4, 4, 4, 4
da_reg8:
    .ascii "alcldlblahchdhbh"
da_reg8_rex:
    .ascii "al cl dl bl splbplsildil"
da_reg8_rex_len:
    .byte 2, 2, 2, 2, 3, 3, 3, 3
da_reg8_hi:
    .ascii "r8b r9b r10br11br12br13br14br15b"
da_reg8_hi_len:
    .byte 3, 3, 4, 4, 4, 4, 4, 4
da_alu_tab:
    .ascii "add or  adc sbb and sub xor cmp "
da_alu_len:
    .byte 3, 2, 3, 3, 3, 3, 3, 3
da_sh_tab:
    .ascii "rol ror rcl rcr shl shr sal sar "
da_f7_tab:
    .ascii "testtestnot neg mul imuldiv idiv"
da_f7_len:
    .byte 4, 4, 3, 3, 3, 4, 3, 4
da_cc_tab:
    .ascii "o nob aee nebea s nsp npl geleg "
da_cc_len:
    .byte 1, 2, 1, 2, 1, 2, 2, 1, 1, 2, 1, 2, 1, 2, 2, 1

da_s_push:
    .ascii "push "
da_s_pop:
    .ascii "pop "
da_s_mov:
    .ascii "mov "
da_s_movabs:
    .ascii "movabs "
da_s_movzx:
    .ascii "movzx "
da_s_movsx:
    .ascii "movsx "
da_s_lea:
    .ascii "lea "
da_s_test:
    .ascii "test "
da_s_xor:
    .ascii "xor "
da_s_imul:
    .ascii "imul "
da_s_call:
    .ascii "call "
da_s_jmp:
    .ascii "jmp "
da_s_inc:
    .ascii "inc "
da_s_dec:
    .ascii "dec "
da_s_leave:
    .ascii "leave"
da_s_ret:
    .ascii "ret"
da_s_cqo:
    .ascii "cqo"
da_s_cdq:
    .ascii "cdq"
da_s_nop:
    .ascii "nop"
da_s_set:
    .ascii "set"
da_s_cmov:
    .ascii "cmov"
da_s_db:
    .ascii "db 0x"
da_s_comma_cl:
    .ascii ", cl"
da_s_comma_sp:
    .ascii ", "
da_s_rip:
    .ascii "rip"
da_s_xmm:
    .ascii "xmm"
da_s_movsd:
    .ascii "movsd "
da_s_addsd:
    .ascii "addsd "
da_s_subsd:
    .ascii "subsd "
da_s_mulsd:
    .ascii "mulsd "
da_s_divsd:
    .ascii "divsd "
da_s_sqrtsd:
    .ascii "sqrtsd "
da_s_minsd:
    .ascii "minsd "
da_s_maxsd:
    .ascii "maxsd "
da_s_cvtsd2ss:
    .ascii "cvtsd2ss "
da_s_cvtsi2sd:
    .ascii "cvtsi2sd "
da_s_cvttsd2si:
    .ascii "cvttsd2si "
da_s_cvtsd2si:
    .ascii "cvtsd2si "
da_s_movss:
    .ascii "movss "
da_s_addss:
    .ascii "addss "
da_s_subss:
    .ascii "subss "
da_s_mulss:
    .ascii "mulss "
da_s_divss:
    .ascii "divss "
da_s_sqrtss:
    .ascii "sqrtss "
da_s_minss:
    .ascii "minss "
da_s_maxss:
    .ascii "maxss "
da_s_cvtss2sd:
    .ascii "cvtss2sd "
da_s_cvtsi2ss:
    .ascii "cvtsi2ss "
da_s_cvttss2si:
    .ascii "cvttss2si "
da_s_cvtss2si:
    .ascii "cvtss2si "
da_s_ucomisd:
    .ascii "ucomisd "
da_s_comisd:
    .ascii "comisd "
da_s_ucomiss:
    .ascii "ucomiss "
da_s_comiss:
    .ascii "comiss "
da_s_xorpd:
    .ascii "xorpd "
da_s_andpd:
    .ascii "andpd "
da_s_pxor:
    .ascii "pxor "
da_s_xorps:
    .ascii "xorps "
da_s_andps:
    .ascii "andps "
da_s_movapd:
    .ascii "movapd "
da_s_movaps:
    .ascii "movaps "
da_s_movdqa:
    .ascii "movdqa "
da_s_movd:
    .ascii "movd "
da_s_movq:
    .ascii "movq "
// AVX2 / FMA VEX mnemonics
da_s_vmovups:
    .ascii "vmovups "
da_s_vmovaps:
    .ascii "vmovaps "
da_s_vaddps:
    .ascii "vaddps "
da_s_vsubps:
    .ascii "vsubps "
da_s_vmulps:
    .ascii "vmulps "
da_s_vdivps:
    .ascii "vdivps "
da_s_vsqrtps:
    .ascii "vsqrtps "
da_s_vmaxps:
    .ascii "vmaxps "
da_s_vminps:
    .ascii "vminps "
da_s_vcmpps:
    .ascii "vcmpps "
da_s_vxorps:
    .ascii "vxorps "
da_s_vandps:
    .ascii "vandps "
da_s_vorps:
    .ascii "vorps "
da_s_vfmadd231ps:
    .ascii "vfmadd231ps "
da_s_vfmadd132ps:
    .ascii "vfmadd132ps "
da_s_vfmadd213ps:
    .ascii "vfmadd213ps "
da_s_vfmsub231ps:
    .ascii "vfmsub231ps "
da_s_vbroadcastss:
    .ascii "vbroadcastss "
da_s_vblendvps:
    .ascii "vblendvps "
da_s_vzeroupper:
    .ascii "vzeroupper"
da_s_vzeroall:
    .ascii "vzeroall"

.section .text, "ax", %progbits
.balign 16

.global devtools_paint
.global devtools_handle_click
.global devtools_handle_key
.global disasm_x64_one
.global devtools_paint_picker_overlay
.global devtools_pick_node_at
.global devtools_apply_style_edit
.global devtools_set_wgsl_jit_cb

// ============================================================================
// Internal helper: dt_append_log(rdi=state_ptr, rsi=src, edx=len)
// Safely appends bytes to BS_CONSOLE_LOG_PTR (16KB ring-trimmed buffer).
// ============================================================================
dt_append_log:
    cmp w2, #0
    b.le dt_append_log.ret_now
    add x16, x0, #3524    // mov rax, [rdi + BS_CONSOLE_LOG_PTR]
    ldr x8, [x16]
    cbz x8, dt_append_log.ret_now

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0    // state
    mov x21, x1    // src
    mov w22, w2    // len

    mov w13, #16368    // cmp r13d, DT_CONSOLE_CAP - 16
    cmp w22, w13
    b.le dt_append_log.len_ok
    mov w22, #16368    // mov r13d, DT_CONSOLE_CAP - 16
dt_append_log.len_ok:
    ldr w3, [x19, #3532]    // mov ecx, [rbx + BS_CONSOLE_LOG_LEN]
    add w8, w3, w22
    mov w13, #16380    // cmp eax, DT_CONSOLE_CAP - 4
    cmp w8, w13
    b.lt dt_append_log.do_copy

// Buffer near full: discard oldest half (find next newline after midpoint)
    add x16, x19, #3524    // mov r8, [rbx + BS_CONSOLE_LOG_PTR]
    ldr x4, [x16]
    cmp w3, #8192
    b.le dt_append_log.reset_buf
    mov w2, #8192
dt_append_log.find_nl:
    cmp w2, w3
    b.ge dt_append_log.reset_buf
    ldrb w14, [x4, x2]
    cmp w14, #10
    b.eq dt_append_log.found_nl
    add w2, w2, #1
    b dt_append_log.find_nl
dt_append_log.found_nl:
    add w2, w2, #1
    subs w3, w3, w2    // remaining len
    b.le dt_append_log.reset_buf
// Check if remaining + new fits
    add w8, w3, w22
    mov w13, #16380    // cmp eax, DT_CONSOLE_CAP - 4
    cmp w8, w13
    b.ge dt_append_log.reset_buf
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x4
    add x1, x4, x2
    mov w2, w3
    call mem_copy
    add x28, x28, #8
    ldr x3, [x28], #8
    str w3, [x19, #3532]    // mov [rbx + BS_CONSOLE_LOG_LEN], ecx
    b dt_append_log.do_copy

dt_append_log.reset_buf:
    mov w3, #0
    str wzr, [x19, #3532]    // mov dword [rbx + BS_CONSOLE_LOG_LEN], 0

dt_append_log.do_copy:
    add x16, x19, #3524    // mov rdi, [rbx + BS_CONSOLE_LOG_PTR]
    ldr x0, [x16]
    sxtw x3, w3
    add x0, x0, x3
    mov x1, x21
    mov w2, w22
    str x3, [x28, #-8]!
    sub x28, x28, #8
    call mem_copy
    add x28, x28, #8
    ldr x3, [x28], #8
    add w3, w3, w22
    str w3, [x19, #3532]    // mov [rbx + BS_CONSOLE_LOG_LEN], ecx
    add x16, x19, #3524    // mov rax, [rbx + BS_CONSOLE_LOG_PTR]
    ldr x8, [x16]
    strb wzr, [x8, x3]

    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
dt_append_log.ret_now:
    return

// ============================================================================
// Internal helper: dt_fmt_bytes(rdi=val, rsi=dst) -> rax = len
// Formats byte count compactly as <n>B, <n>K, or <n>M.
// ============================================================================
dt_fmt_bytes:
    str x19, [x28, #-8]!
    mov x19, x1
    cmp x0, #1024
    b.lo dt_fmt_bytes.fmt_b
    cmp x0, #1048576
    b.lo dt_fmt_bytes.fmt_k
    lsr x0, x0, #20
    call u64_to_dec
    mov w14, #77
    strb w14, [x19, x8]
    add x8, x8, #1
    ldr x19, [x28], #8
    return
dt_fmt_bytes.fmt_k:
    lsr x0, x0, #10
    call u64_to_dec
    mov w14, #75
    strb w14, [x19, x8]
    add x8, x8, #1
    ldr x19, [x28], #8
    return
dt_fmt_bytes.fmt_b:
    call u64_to_dec
    mov w14, #66
    strb w14, [x19, x8]
    add x8, x8, #1
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: dt_sanitize_preview(rdi=src, esi=src_len, rdx=dst, ecx=max_out) -> eax = out_len
// Trims leading whitespace and collapses control/whitespace chars into spaces.
// ============================================================================
dt_sanitize_preview:
    mov w8, #0
    cbz x0, dt_sanitize_preview.done
    cmp w1, #0
    b.le dt_sanitize_preview.done
    cmp w3, #0
    b.le dt_sanitize_preview.done

// Skip leading whitespace
    mov w4, #0
dt_sanitize_preview.skip_lead:
    cmp w4, w1
    b.ge dt_sanitize_preview.done
    ldrb w5, [x0, x4]
    and w14, w5, #0xff
    cmp w14, #32
    b.hi dt_sanitize_preview.copy_loop
    add w4, w4, #1
    b dt_sanitize_preview.skip_lead

dt_sanitize_preview.copy_loop:
    mov w9, #0    // prev_was_space = 0
dt_sanitize_preview.cl_iter:
    cmp w4, w1
    b.ge dt_sanitize_preview.trim_tail
    cmp w8, w3
    b.ge dt_sanitize_preview.trim_tail
    ldrb w5, [x0, x4]
    add w4, w4, #1
    and w14, w5, #0xff
    cmp w14, #32
    b.ls dt_sanitize_preview.is_ws
    strb w5, [x2, x8]
    add w8, w8, #1
    mov w9, #0
    b dt_sanitize_preview.cl_iter
dt_sanitize_preview.is_ws:
    cbnz w9, dt_sanitize_preview.cl_iter
    mov w14, #32
    strb w14, [x2, x8]
    add w8, w8, #1
    mov w9, #1
    b dt_sanitize_preview.cl_iter

dt_sanitize_preview.trim_tail:
    cmp w8, #0
    b.le dt_sanitize_preview.done
    add x16, x2, x8
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.ne dt_sanitize_preview.done
    sub w8, w8, #1
    b dt_sanitize_preview.trim_tail

dt_sanitize_preview.done:
    return

// ============================================================================
// Internal: dt_paint_elements(rdi=state_ptr, esi=y0)
// Renders indented DOM tree in DFS order with colored tags, id, class & text preview.
// ============================================================================
dt_paint_elements:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Frame: 2048B DFS stack (256 entries * 8B: [node_idx:4, depth:4]) + 296B locals/scratch
// Total = 2344 bytes (2344 % 16 == 8 -> 16-byte aligned after 6 pushes!)
    sub x28, x28, #2344

// Stack layout:
// [rbp - 48]        = state_ptr (qword)
// [rbp - 56]        = fb_ptr (qword)
// [rbp - 64]        = doc_ptr (qword)
// [rbp - 72]        = nodes_ptr (qword)
// [rbp - 76]        = y0 (dword)
// [rbp - 80]        = skip_lines (dword)
// [rbp - 84]        = cur_row (dword)
// [rbp - 88]        = max_rows (dword)
// [rbp - 92]        = node_count (dword)
// [rbp - 96]        = dfs_sp (dword, 0..256)
// [rbp - 104]       = attr_vp (qword)
// [rbp - 112]       = attr_vl (qword)
// [rbp - 116]       = cur_x (dword)
// [rbp - 120]       = row_y (dword)
// [rbp - 124]       = cur_depth (dword)
// [rbp - 128]       = has_inline_txt (dword)
// [rbp - 136]       = inline_txt_ptr (qword)
// [rbp - 140]       = inline_txt_len (dword)
// [rbp - 144]       = has_elem_child (dword)
// [rbp - 272]       = scratch_buf[128]
// [rbp - 280]       = split_x (dword)
// [rsp + 16 .. +2063] = dfs_stack[256 * 8]
    str x0, [x20, #-48]
    str w1, [x20, #-76]
    mov x19, x0
    add x8, x19, #256    // lea rax, [rbx + BS_FB]
    str x8, [x20, #-56]
// Compute 60% horizontal split_x = (FB_WIDTH * 3) / 5
    ldr w3, [x8, #16]    // mov ecx, [rax + FB_WIDTH]
    mov w13, #3
    mul w3, w3, w13
    mov w8, w3
    mov w2, #0
    mov w3, #5
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #260
    b.ge dt_paint_elements.sx_ok
    mov w8, #260
dt_paint_elements.sx_ok:
    sub x16, x20, #280
    str w8, [x16]

    adrp x16, g_elem_row_count
    str wzr, [x16, :lo12:g_elem_row_count]

// Clip left DOM tree cleanly to [0 .. split_x - 2)
    ldr x0, [x20, #-56]
    mov w1, #0
    ldr w2, [x20, #-76]
    add w2, w2, #30    // add edx, DT_HDR_H
    sub x16, x20, #280
    ldr w3, [x16]
    sub w3, w3, #2
    mov w4, #246    // mov r8d, DEVTOOLS_H - DT_HDR_H
    call fb_set_clip

    mov x3, x19    // lea rcx, [rbx + BS_DOC]
    str x3, [x20, #-64]
    ldr x8, [x3, #24]    // mov rax, [rcx + DOC_NODES_PTR]
    str x8, [x20, #-72]
    ldr w2, [x3, #32]    // mov edx, [rcx + DOC_NODE_COUNT]
    str w2, [x20, #-92]

    cbz x8, dt_paint_elements.done
    cmp w2, #0
    b.le dt_paint_elements.done

    ldr w8, [x19, #3500]    // mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    cmp w8, #0
    b.pl dt_paint_elements.sk_ok
    mov w8, #0
dt_paint_elements.sk_ok:
    str w8, [x20, #-80]
    str wzr, [x20, #-84]    // cur_row = 0
    mov w14, #13    // max_rows = 13 (13 * 18 = 234px)
    str w14, [x20, #-88]

// Push root node (0, depth 0)
    add x21, x28, #16    // r12 = dfs_stack base
    str wzr, [x21]    // node_idx = 0
    str wzr, [x21, #4]    // depth = 0
    mov w14, #1    // dfs_sp = 1
    str w14, [x20, #-96]

dt_paint_elements.dfs_loop:
    ldr w8, [x20, #-96]
    cmp w8, #0
    b.le dt_paint_elements.done
    ldr w3, [x20, #-84]
    ldr w15, [x20, #-88]
    cmp w3, w15
    b.ge dt_paint_elements.done

// Pop top of DFS stack
    sub w8, w8, #1
    str w8, [x20, #-96]
    add x16, x21, x8, lsl #3    // r13d = node_idx
    ldr w22, [x16]
    add x16, x21, x8, lsl #3    // r14d = depth
    ldr w23, [x16, #4]
    str w23, [x20, #-124]

    cmp w22, #0
    b.mi dt_paint_elements.dfs_loop
    ldr w15, [x20, #-92]
    cmp w22, w15
    b.ge dt_paint_elements.dfs_loop

    sxtw x24, w22
    lsl x24, x24, #7
    ldr x15, [x20, #-72]    // r15 = DomNode*
    add x24, x24, x15

// Push next_sibling first (except for root 0)
    cbz w22, dt_paint_elements.no_sib
    ldr w3, [x24, #20]    // mov ecx, [r15 + NODE_NEXT_SIBLING]
    cmp w3, #0
    b.mi dt_paint_elements.no_sib
    ldr w8, [x20, #-96]
    cmp w8, #255
    b.ge dt_paint_elements.no_sib
    add x16, x21, x8, lsl #3
    str w3, [x16]
    add x16, x21, x8, lsl #3
    str w23, [x16, #4]
    add w8, w8, #1
    str w8, [x20, #-96]
dt_paint_elements.no_sib:

    ldr w8, [x24]    // mov eax, [r15 + NODE_TYPE]
    cmp w8, #3    // cmp eax, NODE_DOCUMENT
    b.eq dt_paint_elements.node_doc
    cmp w8, #1    // cmp eax, NODE_ELEMENT
    b.eq dt_paint_elements.node_elem
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq dt_paint_elements.node_text
    b dt_paint_elements.dfs_loop

dt_paint_elements.node_doc:
    ldr w3, [x24, #12]    // mov ecx, [r15 + NODE_FIRST_CHILD]
    cmp w3, #0
    b.mi dt_paint_elements.dfs_loop
    ldr w8, [x20, #-96]
    cmp w8, #255
    b.ge dt_paint_elements.dfs_loop
    add x16, x21, x8, lsl #3
    str w3, [x16]
    add x16, x21, x8, lsl #3
    str wzr, [x16, #4]
    add w8, w8, #1
    str w8, [x20, #-96]
    b dt_paint_elements.dfs_loop

dt_paint_elements.node_text:
// Sanitize text; skip whitespace-only text nodes
    ldr x0, [x24, #24]    // mov rdi, [r15 + NODE_TEXT_PTR]
    ldr w1, [x24, #32]    // mov esi, [r15 + NODE_TEXT_LEN]
    sub x2, x20, #272
    mov w3, #64
    call dt_sanitize_preview
    cmp w8, #0
    b.le dt_paint_elements.dfs_loop

// Honor scroll skip
    ldr w14, [x20, #-80]
    cmp w14, #0
    b.le dt_paint_elements.nt_draw
    ldr w14, [x20, #-80]
    sub w14, w14, #1
    str w14, [x20, #-80]
    b dt_paint_elements.dfs_loop

dt_paint_elements.nt_draw:
    mov w4, w8    // preview len
// Record row -> node_idx mapping
    ldr w3, [x20, #-84]
    cmp w3, #16
    b.ge dt_paint_elements.nt_norec
    adrp x8, g_elem_row_nodes
    add x8, x8, :lo12:g_elem_row_nodes
    str w22, [x8, x3, lsl #2]
    add w8, w3, #1
    adrp x16, g_elem_row_count
    str w8, [x16, :lo12:g_elem_row_count]
dt_paint_elements.nt_norec:
// row_y = y0 + 34 + cur_row * 18
    ldr w8, [x20, #-84]
    mov w13, #18
    mul w8, w8, w13
    ldr w15, [x20, #-76]
    add w8, w8, w15
    add w8, w8, #34
    str w8, [x20, #-120]

// Selection highlight if r13d == BS_SELECTED_NODE
    ldr w15, [x19, #4056]    // cmp r13d, [rbx + BS_SELECTED_NODE]
    cmp w22, w15
    b.ne dt_paint_elements.nt_nosel
    str x4, [x28, #-8]!
    sub x28, x28, #8
    ldr x0, [x20, #-56]
    mov w1, #2
    ldr w2, [x20, #-120]
    sub w2, w2, #1
    sub x16, x20, #280
    ldr w3, [x16]
    sub w3, w3, #6
    mov w4, #18
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
    call fb_fill_rect
    ldr x0, [x20, #-56]
    mov w1, #2
    ldr w2, [x20, #-120]
    sub w2, w2, #1
    mov w3, #3
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect
    add x28, x28, #8
    ldr x4, [x28], #8
dt_paint_elements.nt_nosel:
    ldr w2, [x20, #-120]

// x = 12 + min(depth, 14) * 14
    mov w1, w23
    cmp w1, #14
    b.le dt_paint_elements.nt_d_ok
    mov w1, #14
dt_paint_elements.nt_d_ok:
    mov w13, #14
    mul w1, w1, w13
    add w1, w1, #12

    ldr x0, [x20, #-56]    // fb_ptr
    sub x3, x20, #272
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr w14, [x20, #-84]
    add w14, w14, #1
    str w14, [x20, #-84]
    b dt_paint_elements.dfs_loop

dt_paint_elements.node_elem:
// Inspect direct children to check if element has only text children (compact inline display)
    str wzr, [x20, #-128]    // has_inline_txt = 0
    str xzr, [x20, #-136]
    str wzr, [x20, #-140]
    str wzr, [x20, #-144]    // has_elem_child = 0

    ldr w3, [x24, #12]    // mov ecx, [r15 + NODE_FIRST_CHILD]
dt_paint_elements.chk_ch:
    cmp w3, #0
    b.mi dt_paint_elements.chk_ch_done
    ldr w15, [x20, #-92]
    cmp w3, w15
    b.ge dt_paint_elements.chk_ch_done
    sxtw x8, w3
    lsl x8, x8, #7
    ldr x15, [x20, #-72]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne dt_paint_elements.chk_ch_txt
    mov w14, #1
    str w14, [x20, #-144]
    b dt_paint_elements.chk_ch_next
dt_paint_elements.chk_ch_txt:
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne dt_paint_elements.chk_ch_next
    ldr w14, [x20, #-128]
    cbnz w14, dt_paint_elements.chk_ch_next
// Check if non-whitespace
    stp x8, x3, [x28, #-16]!
    ldr x0, [x8, #24]    // mov rdi, [rax + NODE_TEXT_PTR]
    ldr w1, [x8, #32]    // mov esi, [rax + NODE_TEXT_LEN]
    sub x2, x20, #272
    mov w3, #48
    call dt_sanitize_preview
    mov w2, w8
    ldp x8, x3, [x28], #16
    cmp w2, #0
    b.le dt_paint_elements.chk_ch_next
    mov w14, #1
    str w14, [x20, #-128]
    ldr x4, [x8, #24]    // mov r8, [rax + NODE_TEXT_PTR]
    str x4, [x20, #-136]
    ldr w4, [x8, #32]    // mov r8d, [rax + NODE_TEXT_LEN]
    str w4, [x20, #-140]
dt_paint_elements.chk_ch_next:
    ldr w3, [x8, #20]    // mov ecx, [rax + NODE_NEXT_SIBLING]
    b dt_paint_elements.chk_ch
dt_paint_elements.chk_ch_done:

// If element has child elements, push first_child at depth + 1
// (If it only had text children, we display text inline on this row!)
    ldr w14, [x20, #-144]
    cbz w14, dt_paint_elements.elem_no_push
    ldr w3, [x24, #12]    // mov ecx, [r15 + NODE_FIRST_CHILD]
    cmp w3, #0
    b.mi dt_paint_elements.elem_no_push
    ldr w8, [x20, #-96]
    cmp w8, #255
    b.ge dt_paint_elements.elem_no_push
    add x16, x21, x8, lsl #3
    str w3, [x16]
    add w2, w23, #1
    add x16, x21, x8, lsl #3
    str w2, [x16, #4]
    add w8, w8, #1
    str w8, [x20, #-96]
dt_paint_elements.elem_no_push:

// Honor scroll skip
    ldr w14, [x20, #-80]
    cmp w14, #0
    b.le dt_paint_elements.elem_draw
    ldr w14, [x20, #-80]
    sub w14, w14, #1
    str w14, [x20, #-80]
    b dt_paint_elements.dfs_loop

dt_paint_elements.elem_draw:
// Record row -> node_idx mapping
    ldr w3, [x20, #-84]
    cmp w3, #16
    b.ge dt_paint_elements.el_norec
    adrp x8, g_elem_row_nodes
    add x8, x8, :lo12:g_elem_row_nodes
    str w22, [x8, x3, lsl #2]
    add w8, w3, #1
    adrp x16, g_elem_row_count
    str w8, [x16, :lo12:g_elem_row_count]
dt_paint_elements.el_norec:
// Compute row_y and cur_x
    ldr w8, [x20, #-84]
    mov w13, #18
    mul w8, w8, w13
    ldr w15, [x20, #-76]
    add w8, w8, w15
    add w8, w8, #34
    str w8, [x20, #-120]

// Highlight bar if r13d == BS_SELECTED_NODE
    ldr w15, [x19, #4056]    // cmp r13d, [rbx + BS_SELECTED_NODE]
    cmp w22, w15
    b.ne dt_paint_elements.el_nosel
    ldr x0, [x20, #-56]
    mov w1, #2
    ldr w2, [x20, #-120]
    sub w2, w2, #1
    sub x16, x20, #280
    ldr w3, [x16]
    sub w3, w3, #6
    mov w4, #18
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
    call fb_fill_rect
    ldr x0, [x20, #-56]
    mov w1, #2
    ldr w2, [x20, #-120]
    sub w2, w2, #1
    mov w3, #3
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect
dt_paint_elements.el_nosel:

    mov w8, w23
    cmp w8, #14
    b.le dt_paint_elements.ed_ok
    mov w8, #14
dt_paint_elements.ed_ok:
    mov w13, #14
    mul w8, w8, w13
    add w8, w8, #12
    str w8, [x20, #-116]

// 1. Build "<tag" in scratch_buf
    mov w14, #60
    sub x16, x20, #272
    strb w14, [x16]
    ldr w0, [x24, #4]    // mov edi, [r15 + NODE_TAG_ID]
    cmp w0, #56    // cmp edi, TAG_UNKNOWN
    b.ne dt_paint_elements.known_tag
    ldr x1, [x24, #24]    // mov rsi, [r15 + NODE_TEXT_PTR]
    ldr w8, [x24, #32]    // mov eax, [r15 + NODE_TEXT_LEN]
    cbnz x1, dt_paint_elements.got_tname
dt_paint_elements.known_tag:
    call dom_tag_name
    mov x1, x8
    str x1, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x8
    call str_len
    add x28, x28, #8
    ldr x1, [x28], #8
dt_paint_elements.got_tname:
    cmp w8, #24
    b.le dt_paint_elements.tlen_ok
    mov w8, #24
dt_paint_elements.tlen_ok:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #271
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    add w8, w8, #1    // include '<'
    str x8, [x28, #-8]!
    sub x28, x28, #8
    ldr x0, [x20, #-56]
    ldr w1, [x20, #-116]
    ldr w2, [x20, #-120]
    sub x3, x20, #272
    mov w4, w8
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x8, [x28], #8
    lsl w8, w8, #3
    ldr w14, [x20, #-116]
    add w14, w14, w8
    str w14, [x20, #-116]

// 2. Optional id="val" in #7EE787
    str xzr, [x20, #-104]
    str xzr, [x20, #-112]
    ldr x0, [x20, #-64]
    mov w1, w22
    adrp x2, s_attr_id
    add x2, x2, :lo12:s_attr_id
    mov w3, #2
    sub x4, x20, #104
    sub x5, x20, #112
    call dom_get_attr
    cbz w8, dt_paint_elements.chk_class
    ldr x8, [x20, #-112]
    cmp x8, #0
    b.le dt_paint_elements.chk_class
    cmp x8, #24
    b.le dt_paint_elements.id_l_ok
    mov w8, #24
dt_paint_elements.id_l_ok:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #272
    adrp x1, s_id_eq
    add x1, x1, :lo12:s_id_eq
    mov w2, #5
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #267
    ldr x1, [x20, #-104]
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    mov w14, #34
    add x16, x20, x8
    sub x16, x16, #267
    strb w14, [x16]
    add w8, w8, #6
    str x8, [x28, #-8]!
    sub x28, x28, #8
    ldr x0, [x20, #-56]
    ldr w1, [x20, #-116]
    ldr w2, [x20, #-120]
    sub x3, x20, #272
    mov w4, w8
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x8, [x28], #8
    lsl w8, w8, #3
    ldr w14, [x20, #-116]
    add w14, w14, w8
    str w14, [x20, #-116]

// 3. Optional class="val" in #FFA657
dt_paint_elements.chk_class:
    str xzr, [x20, #-104]
    str xzr, [x20, #-112]
    ldr x0, [x20, #-64]
    mov w1, w22
    adrp x2, s_attr_class
    add x2, x2, :lo12:s_attr_class
    mov w3, #5
    sub x4, x20, #104
    sub x5, x20, #112
    call dom_get_attr
    cbz w8, dt_paint_elements.draw_gt
    ldr x8, [x20, #-112]
    cmp x8, #0
    b.le dt_paint_elements.draw_gt
    cmp x8, #28
    b.le dt_paint_elements.cls_l_ok
    mov w8, #28
dt_paint_elements.cls_l_ok:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #272
    adrp x1, s_cls_eq
    add x1, x1, :lo12:s_cls_eq
    mov w2, #8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #264
    ldr x1, [x20, #-104]
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    mov w14, #34
    add x16, x20, x8
    sub x16, x16, #264
    strb w14, [x16]
    add w8, w8, #9
    str x8, [x28, #-8]!
    sub x28, x28, #8
    ldr x0, [x20, #-56]
    ldr w1, [x20, #-116]
    ldr w2, [x20, #-120]
    sub x3, x20, #272
    mov w4, w8
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x8, [x28], #8
    lsl w8, w8, #3
    ldr w14, [x20, #-116]
    add w14, w14, w8
    str w14, [x20, #-116]

// 4. Draw ">" in #79C0FF
dt_paint_elements.draw_gt:
    ldr x0, [x20, #-56]
    ldr w1, [x20, #-116]
    ldr w2, [x20, #-120]
    adrp x3, s_gt
    add x3, x3, :lo12:s_gt
    mov w4, #1
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    ldr w14, [x20, #-116]
    add w14, w14, #12
    str w14, [x20, #-116]

// 5. Inline text preview (if leaf element had non-whitespace text)
    ldr w14, [x20, #-144]
    cbnz w14, dt_paint_elements.elem_next_row
    ldr w14, [x20, #-128]
    cbz w14, dt_paint_elements.elem_next_row
    ldr x0, [x20, #-136]
    ldr w1, [x20, #-140]
    sub x2, x20, #272
    mov w3, #48
    call dt_sanitize_preview
    cmp w8, #0
    b.le dt_paint_elements.elem_next_row

// Clamp to left split_x width
    sub x16, x20, #280
    ldr w2, [x16]
    ldr w15, [x20, #-116]
    sub w2, w2, w15
    sub w2, w2, #10
    asr w2, w2, #3
    cmp w2, #1
    b.lt dt_paint_elements.elem_next_row
    cmp w8, w2
    b.le dt_paint_elements.prev_ok
    mov w8, w2
dt_paint_elements.prev_ok:
    ldr x0, [x20, #-56]
    ldr w1, [x20, #-116]
    ldr w2, [x20, #-120]
    sub x3, x20, #272
    mov w4, w8
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_elements.elem_next_row:
    ldr w14, [x20, #-84]
    add w14, w14, #1
    str w14, [x20, #-84]
    b dt_paint_elements.dfs_loop

dt_paint_elements.done:
    ldr x0, [x20, #-56]
    call fb_clear_clip

// Vertical divider at split_x
    ldr x0, [x20, #-56]
    sub x16, x20, #280
    ldr w1, [x16]
    ldr w2, [x20, #-76]
    add w2, w2, #30    // add edx, DT_HDR_H
    mov w3, #1
    mov w4, #246    // mov r8d, DEVTOOLS_H - DT_HDR_H
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    call fb_fill_rect

// Paint Right 40% Styles & Live CSS Editor pane
    ldr x0, [x20, #-48]
    ldr w1, [x20, #-76]
    sub x16, x20, #280
    ldr w2, [x16]
    call dt_paint_styles_pane

    add x28, x28, #2344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: dt_paint_styles_pane(rdi=state_ptr, esi=y0, edx=split_x)
// Right 40% pane in Elements tab: computed metrics, mini box-model & live CSS editor.
// ============================================================================
dt_paint_styles_pane:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // 6 pushes + 216 + ret = 272 (16B aligned)

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = y0
// [rbp - 64]  = split_x
// [rbp - 68]  = right_w
// [rbp - 72]  = sel_idx
// [rbp - 80]  = node_ptr
// [rbp - 88]  = ext_ptr
// [rbp - 92]  = row_y
// [rbp - 224] = fmt_buf[128]
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    str w2, [x20, #-64]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, w2
    str w8, [x20, #-68]    // right_w
    cmp w8, #80
    b.lt dt_paint_styles_pane.sp_done

// Sub-header: "Styles" at (split_x + 10, y0 + 34)
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-60]
    add w2, w2, #34
    adrp x3, s_sty_hdr
    add x3, x3, :lo12:s_sty_hdr
    mov w4, #6
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Sub-header divider at y0 + 52
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #1
    ldr w2, [x20, #-60]
    add w2, w2, #52
    ldr w3, [x20, #-68]
    sub w3, w3, #1
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Validate BS_SELECTED_NODE
    ldr w22, [x19, #4056]    // mov r13d, [rbx + BS_SELECTED_NODE]
    str w22, [x20, #-72]
    cmp w22, #0
    b.mi dt_paint_styles_pane.sp_no_node
    ldr w15, [x19, #32]    // cmp r13d, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w22, w15
    b.ge dt_paint_styles_pane.sp_no_node
    ldr x8, [x19, #24]    // mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    cbz x8, dt_paint_styles_pane.sp_no_node
    sxtw x23, w22
    lsl x23, x23, #7
    add x23, x23, x8    // r14 = DomNode*
    str x23, [x20, #-80]

    mov w0, w22
    call css_get_ext
    str x8, [x20, #-88]

// Show selected tag next to "Styles" at split_x + 68
    mov w14, #60
    strb w14, [x20, #-224]
    ldr w0, [x23, #4]    // mov edi, [r14 + NODE_TAG_ID]
    call dom_tag_name
    mov x24, x8
    mov x0, x8
    call str_len
    cmp w8, #20
    b.le dt_paint_styles_pane.st_tl_ok
    mov w8, #20
dt_paint_styles_pane.st_tl_ok:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    sub x0, x20, #223
    mov x1, x24
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    mov w14, #62
    add x16, x20, x8
    strb w14, [x16, #-223]
    add w8, w8, #2
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #68
    ldr w2, [x20, #-60]
    add w2, w2, #34
    sub x3, x20, #224
    mov w4, w8
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 0 (y0 + 58): display: <name>
    ldr w8, [x20, #-60]
    add w8, w8, #58
    str w8, [x20, #-92]
    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_sty_disp
    add x1, x1, :lo12:s_sty_disp
    mov w2, #9
    call mem_copy
    add x24, x24, #9
    ldrb w8, [x23, #56]    // movzx eax, byte [r14 + NODE_STYLE_DISPLAY]
    cmp w8, #10
    b.ls dt_paint_styles_pane.dp_ok
    mov w8, #1
dt_paint_styles_pane.dp_ok:
    adrp x3, s_disp_len
    add x3, x3, :lo12:s_disp_len
    ldrb w2, [x3, x8]
    mov w13, #12
    mul w8, w8, w13
    adrp x1, s_disp_tab
    add x1, x1, :lo12:s_disp_tab
    add x1, x1, x8
    str x2, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x24
    call mem_copy
    add x28, x28, #8
    ldr x2, [x28], #8
    add x24, x24, x2
    sub x3, x20, #224
    sub x24, x24, x3
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 1 (+18): color: #RRGGBB + swatch
    ldr w14, [x20, #-92]
    add w14, w14, #18
    str w14, [x20, #-92]
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    add w2, w2, #2
    mov w3, #10
    mov w4, #10
    ldr w5, [x23, #48]    // mov r9d, [r14 + NODE_STYLE_FG]
    orr w5, w5, #0xff000000
    call fb_fill_rect
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    add w2, w2, #2
    mov w3, #10
    mov w4, #10
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_sty_col
    add x1, x1, :lo12:s_sty_col
    mov w2, #8
    call mem_copy
    ldr w0, [x23, #48]    // mov edi, [r14 + NODE_STYLE_FG]
    and w0, w0, #0xffffff
    sub x1, x20, #216
    mov w2, #6
    call u64_to_hex
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #26
    ldr w2, [x20, #-92]
    sub x3, x20, #224
    mov w4, #14
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 2 (+18): background: #RRGGBB or transparent
    ldr w14, [x20, #-92]
    add w14, w14, #18
    str w14, [x20, #-92]
    ldrb w14, [x23, #61]    // test byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq dt_paint_styles_pane.bg_trans
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    add w2, w2, #2
    mov w3, #10
    mov w4, #10
    ldr w5, [x23, #52]    // mov r9d, [r14 + NODE_STYLE_BG]
    orr w5, w5, #0xff000000
    call fb_fill_rect
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    add w2, w2, #2
    mov w3, #10
    mov w4, #10
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

    sub x0, x20, #224
    adrp x1, s_sty_bg
    add x1, x1, :lo12:s_sty_bg
    mov w2, #13
    call mem_copy
    ldr w0, [x23, #52]    // mov edi, [r14 + NODE_STYLE_BG]
    and w0, w0, #0xffffff
    sub x1, x20, #211
    mov w2, #6
    call u64_to_hex
    sub x3, x20, #224
    mov w4, #19
    ldr w1, [x20, #-64]
    add w1, w1, #26
    b dt_paint_styles_pane.bg_draw
dt_paint_styles_pane.bg_trans:
    adrp x3, s_sty_bg_tr
    add x3, x3, :lo12:s_sty_bg_tr
    mov w4, #23
    ldr w1, [x20, #-64]
    add w1, w1, #10
dt_paint_styles_pane.bg_draw:
    mov x0, x21
    ldr w2, [x20, #-92]
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 3 (+18): margin: T R B L
    ldr w14, [x20, #-92]
    add w14, w14, #18
    str w14, [x20, #-92]
    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_sty_mar
    add x1, x1, :lo12:s_sty_mar
    mov w2, #8
    call mem_copy
    add x24, x24, #8
    ldr w0, [x23, #68]    // mov edi, [r14 + NODE_STYLE_M_TOP]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #80]    // mov edi, [r14 + NODE_STYLE_M_RIGHT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #72]    // mov edi, [r14 + NODE_STYLE_M_BOT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #76]    // mov edi, [r14 + NODE_STYLE_M_LEFT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    sub x3, x20, #224
    sub x24, x24, x3
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 4 (+18): padding: T R B L
    ldr w14, [x20, #-92]
    add w14, w14, #18
    str w14, [x20, #-92]
    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_sty_pad
    add x1, x1, :lo12:s_sty_pad
    mov w2, #9
    call mem_copy
    add x24, x24, #9
    ldr w0, [x23, #84]    // mov edi, [r14 + NODE_STYLE_P_TOP]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #96]    // mov edi, [r14 + NODE_STYLE_P_RIGHT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #88]    // mov edi, [r14 + NODE_STYLE_P_BOT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    add x24, x24, #1
    ldr w0, [x23, #92]    // mov edi, [r14 + NODE_STYLE_P_LEFT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    sub x3, x20, #224
    sub x24, x24, x3
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Row 5 (+18): font-size: <N>px
    ldr w14, [x20, #-92]
    add w14, w14, #18
    str w14, [x20, #-92]
    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_sty_fs
    add x1, x1, :lo12:s_sty_fs
    mov w2, #11
    call mem_copy
    add x24, x24, #11
    mov w0, #16
    ldr x8, [x20, #-88]
    cbz x8, dt_paint_styles_pane.fs_fmt
    ldr w3, [x8, #100]    // mov ecx, [rax + CE_FONT_SIZE]
    cmp w3, #0
    b.le dt_paint_styles_pane.fs_fmt
    mov w0, w3
dt_paint_styles_pane.fs_fmt:
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #112
    strb w14, [x24]
    mov w14, #120
    strb w14, [x24, #1]
    add x24, x24, #2
    sub x3, x20, #224
    sub x24, x24, x3
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-92]
    mov w4, w24
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Mini Chrome Box-Model Diagram on right side if right_w >= 400
    ldr w14, [x20, #-68]
    cmp w14, #400
    b.lt dt_paint_styles_pane.sp_editor
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #184    // bx = FB_WIDTH - 184
    ldr w24, [x20, #-60]
    add w24, w24, #58    // by = y0 + 58

// Outer orange margin rect (172 x 108)
    mov x0, x21
    mov w1, w22
    mov w2, w24
    mov w3, #172
    mov w4, #108
    movz w5, #0x2b12
    movk w5, #0xff4a, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, w22
    mov w2, w24
    mov w3, #172
    mov w4, #108
    movz w5, #0x7e22
    movk w5, #0xffe6, lsl #16
    call fb_draw_rect_outline
    mov x0, x21
    add w1, w22, #4
    add w2, w24, #1
    adrp x3, s_bm_margin
    add x3, x3, :lo12:s_bm_margin
    mov w4, #6
    movz w5, #0x7e22
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Yellow border rect (+14, +16, 144 x 76)
    mov x0, x21
    add w1, w22, #14
    add w2, w24, #16
    mov w3, #144
    mov w4, #76
    movz w5, #0x3f0a
    movk w5, #0xff4d, lsl #16
    call fb_fill_rect
    mov x0, x21
    add w1, w22, #14
    add w2, w24, #16
    mov w3, #144
    mov w4, #76
    movz w5, #0xc40f
    movk w5, #0xfff1, lsl #16
    call fb_draw_rect_outline

// Green padding rect (+24, +24, 124 x 60)
    mov x0, x21
    add w1, w22, #24
    add w2, w24, #24
    mov w3, #124
    mov w4, #60
    movz w5, #0x4227
    movk w5, #0xff14, lsl #16
    call fb_fill_rect
    mov x0, x21
    add w1, w22, #24
    add w2, w24, #24
    mov w3, #124
    mov w4, #60
    movz w5, #0xcc71
    movk w5, #0xff2e, lsl #16
    call fb_draw_rect_outline
    mov x0, x21
    add w1, w22, #28
    add w2, w24, #25
    adrp x3, s_bm_pad
    add x3, x3, :lo12:s_bm_pad
    mov w4, #3
    movz w5, #0xcc71
    movk w5, #0xff2e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Inner blue content rect (+38, +40, 96 x 28)
    mov x0, x21
    add w1, w22, #38
    add w2, w24, #40
    mov w3, #96
    mov w4, #28
    movz w5, #0x3b59
    movk w5, #0xff15, lsl #16
    call fb_fill_rect
    mov x0, x21
    add w1, w22, #38
    add w2, w24, #40
    mov w3, #96
    mov w4, #28
    movz w5, #0x98db
    movk w5, #0xff34, lsl #16
    call fb_draw_rect_outline
    mov x0, x21
    add w1, w22, #58
    add w2, w24, #47
    adrp x3, s_bm_content
    add x3, x3, :lo12:s_bm_content
    mov w4, #7
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_styles_pane.sp_editor

dt_paint_styles_pane.sp_no_node:
    mov w4, #38
    ldr w8, [x20, #-68]
    sub w8, w8, #20
    asr w8, w8, #3
    cmp w4, w8
    b.le dt_paint_styles_pane.nh_ok
    mov w4, w8
dt_paint_styles_pane.nh_ok:
    cmp w4, #0
    b.le dt_paint_styles_pane.sp_editor
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    ldr w2, [x20, #-60]
    add w2, w2, #64
    adrp x3, s_sty_hint
    add x3, x3, :lo12:s_sty_hint
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// --- Live Inline CSS Editor Box at bottom of Styles pane ---
dt_paint_styles_pane.sp_editor:
    ldr w22, [x20, #-60]
    add w22, w22, #238    // add r13d, DEVTOOLS_H - 38  ; box_y

// Label above box
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    sub w2, w22, #18
    adrp x3, s_sty_edit_lbl
    add x3, x3, :lo12:s_sty_edit_lbl
    mov w4, #26
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Input box fill
    ldr w23, [x20, #-68]
    sub w23, w23, #20    // box_w
    cmp w23, #40
    b.lt dt_paint_styles_pane.sp_done
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    mov w2, w22
    mov w3, w23
    mov w4, #28
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Border (blue if focused)
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    // cmp dword [rbx + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x19, #4060]
    cbz w14, dt_paint_styles_pane.eb_ok
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
dt_paint_styles_pane.eb_ok:
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #10
    mov w2, w22
    mov w3, w23
    mov w4, #28
    call fb_draw_rect_outline

// Max visible chars in editor box
    mov w8, w23
    sub w8, w8, #16
    asr w8, w8, #3
    cmp w8, #4
    b.lt dt_paint_styles_pane.sp_done
    mov w24, w8    // max_chars

    ldr w4, [x19, #4064]    // mov r8d, [rbx + BS_STYLE_EDIT_LEN]
    cmp w4, #0
    b.gt dt_paint_styles_pane.ed_has_txt
    // cmp dword [rbx + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x19, #4060]
    cbnz w14, dt_paint_styles_pane.ed_caret_zero
// Placeholder
    mov w4, #35
    cmp w4, w24
    b.le dt_paint_styles_pane.ph_ok
    mov w4, w24
dt_paint_styles_pane.ph_ok:
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #16
    add w2, w22, #6
    adrp x3, s_sty_edit_ph
    add x3, x3, :lo12:s_sty_edit_ph
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_styles_pane.sp_done

dt_paint_styles_pane.ed_has_txt:
    add x3, x19, #4096    // lea rcx, [rbx + BS_STYLE_EDIT_BUF]
    add x3, x3, #32
    cmp w4, w24
    b.le dt_paint_styles_pane.el_ok
    mov w8, w4
    sub w8, w8, w24
    add x3, x3, x8
    mov w4, w24
dt_paint_styles_pane.el_ok:
    str x4, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, #16
    add w2, w22, #6
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x4, [x28], #8
    b dt_paint_styles_pane.ed_caret

dt_paint_styles_pane.ed_caret_zero:
    mov w4, #0
dt_paint_styles_pane.ed_caret:
    // cmp dword [rbx + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x19, #4060]
    cbz w14, dt_paint_styles_pane.sp_done
    mov x0, x21
    mov w1, w4
    lsl w1, w1, #3
    ldr w15, [x20, #-64]
    add w1, w1, w15
    add w1, w1, #16
    add w2, w22, #5
    mov w3, #2
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

dt_paint_styles_pane.sp_done:
    add x28, x28, #216
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// devtools_apply_style_edit(rdi=state_ptr, rsi=css_decl_ptr, edx=css_decl_len) -> eax
// Parses "prop: val; ..." declarations, applies via css_parse_inline_prop to
// BS_SELECTED_NODE, updates inline style attribute, sets DOC_DIRTY=1 & BS_NEEDS_REPAINT=1.
// Returns 1 if at least one declaration applied, 0 otherwise.
// ============================================================================
devtools_apply_style_edit:
    cbz x0, devtools_apply_style_edit.ret0
    cbz x1, devtools_apply_style_edit.ret0
    cmp w2, #0
    b.le devtools_apply_style_edit.ret0

    ldr w8, [x0, #4056]    // mov eax, [rdi + BS_SELECTED_NODE]
    cmp w8, #0
    b.mi devtools_apply_style_edit.ret0
    ldr w15, [x0, #32]    // cmp eax, [rdi + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.ge devtools_apply_style_edit.ret0
    ldr x3, [x0, #24]    // mov rcx, [rdi + BS_DOC + DOC_NODES_PTR]
    cbz x3, devtools_apply_style_edit.ret0

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
// Stack: 1024B merged style buf + 72B locals = 1096B (1096 % 16 == 8 -> aligned!)
    sub x28, x28, #1096

// [rbp - 48] = state_ptr
// [rbp - 56] = decl_ptr
// [rbp - 60] = decl_len
// [rbp - 64] = node_idx
// [rbp - 72] = node_ptr
// [rbp - 76] = applied_cnt
// [rbp - 84] = attr_vp (qword at -88)
// [rbp - 96] = attr_vl (qword)
// [rsp .. rsp+1023] = style_merge_buf[1024]
    str x0, [x20, #-48]
    str x1, [x20, #-56]
    str w2, [x20, #-60]
    str w8, [x20, #-64]
    sxtw x23, w8
    lsl x23, x23, #7
    add x23, x23, x3
    str x23, [x20, #-72]    // node_ptr
    str wzr, [x20, #-76]    // applied_cnt = 0

    mov x19, x1    // cur_ptr
    add x21, x1, x2    // end_ptr

devtools_apply_style_edit.decl_loop:
    cmp x19, x21
    b.hs devtools_apply_style_edit.decl_done

// Skip leading whitespace and ';'
devtools_apply_style_edit.skip_lead:
    cmp x19, x21
    b.hs devtools_apply_style_edit.decl_done
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #32
    b.ls devtools_apply_style_edit.sl_inc
    and w14, w8, #0xff
    cmp w14, #59
    b.eq devtools_apply_style_edit.sl_inc
    b devtools_apply_style_edit.find_semi
devtools_apply_style_edit.sl_inc:
    add x19, x19, #1
    b devtools_apply_style_edit.skip_lead

devtools_apply_style_edit.find_semi:
    mov x22, x19    // seg_start
    mov w24, #0    // colon_ptr = 0
devtools_apply_style_edit.scan_seg:
    cmp x19, x21
    b.hs devtools_apply_style_edit.got_seg
    ldrb w8, [x19]
    and w14, w8, #0xff
    cmp w14, #59
    b.eq devtools_apply_style_edit.got_seg
    and w14, w8, #0xff
    cmp w14, #58
    b.ne devtools_apply_style_edit.ss_inc
    cbnz x24, devtools_apply_style_edit.ss_inc
    mov x24, x19
devtools_apply_style_edit.ss_inc:
    add x19, x19, #1
    b devtools_apply_style_edit.scan_seg

devtools_apply_style_edit.got_seg:
// r13 = seg_start, rbx = seg_end, r15 = colon_ptr
    mov x4, x19    // seg_end
    cmp x19, x21
    b.hs devtools_apply_style_edit.chk_colon
    add x19, x19, #1    // skip ';' for next iter
devtools_apply_style_edit.chk_colon:
    cbz x24, devtools_apply_style_edit.decl_loop

// prop = [r13 .. r15), trim trailing spaces
    mov x1, x22
    mov x2, x24
    sub x2, x2, x22
devtools_apply_style_edit.trim_p:
    cmp x2, #0
    b.le devtools_apply_style_edit.decl_loop
    add x16, x1, x2
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi devtools_apply_style_edit.p_ok
    sub x2, x2, #1
    b devtools_apply_style_edit.trim_p
devtools_apply_style_edit.p_ok:

// val = [r15+1 .. r8), trim leading & trailing spaces
    add x3, x24, #1
    mov x5, x4
    sub x5, x5, x3
devtools_apply_style_edit.trim_vl:
    cmp x5, #0
    b.le devtools_apply_style_edit.decl_loop
    ldrb w14, [x3]
    cmp w14, #32
    b.hi devtools_apply_style_edit.trim_vr
    add x3, x3, #1
    sub x5, x5, #1
    b devtools_apply_style_edit.trim_vl
devtools_apply_style_edit.trim_vr:
    cmp x5, #0
    b.le devtools_apply_style_edit.decl_loop
    add x16, x3, x5
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi devtools_apply_style_edit.v_ok
    sub x5, x5, #1
    b devtools_apply_style_edit.trim_vr
devtools_apply_style_edit.v_ok:
// Call css_parse_inline_prop(node_ptr, prop_ptr, prop_len, val_ptr, val_len)
    ldr x0, [x20, #-72]
    mov x4, x5
    call css_parse_inline_prop
    ldr w14, [x20, #-76]
    add w14, w14, #1
    str w14, [x20, #-76]
    b devtools_apply_style_edit.decl_loop

devtools_apply_style_edit.decl_done:
    ldr w14, [x20, #-76]
    cbz w14, devtools_apply_style_edit.fail_pop

// Update inline "style" attribute if doc arena & attr table exist
    ldr x19, [x20, #-48]
    // cmp qword [rbx + BS_DOC + DOC_ATTRS_PTR], 0
    ldr x14, [x19, #40]
    cbz x14, devtools_apply_style_edit.mark_dirty
    // cmp qword [rbx + BS_DOC + DOC_ARENA + ARENA_BASE], 0
    ldr x14, [x19]
    cbz x14, devtools_apply_style_edit.mark_dirty

    str xzr, [x20, #-88]
    str xzr, [x20, #-96]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr w1, [x20, #-64]
    adrp x2, s_attr_style
    add x2, x2, :lo12:s_attr_style
    mov w3, #5
    sub x4, x20, #88
    sub x5, x20, #96
    call dom_get_attr

    mov w22, #0    // out_len = 0
    cbz w8, devtools_apply_style_edit.append_new
    ldr x23, [x20, #-96]
    cmp x23, #0
    b.le devtools_apply_style_edit.append_new
    cmp x23, #700
    b.le devtools_apply_style_edit.ex_ok
    mov w23, #700
devtools_apply_style_edit.ex_ok:
    mov x0, x28
    ldr x1, [x20, #-88]
    mov w2, w23
    call mem_copy
    mov w22, w23
    mov w14, #59
    strb w14, [x28, x22]
    add w22, w22, #1

devtools_apply_style_edit.append_new:
    ldr w2, [x20, #-60]
    add w8, w22, w2
    cmp w8, #1020
    b.le devtools_apply_style_edit.an_ok
    mov w2, #1020
    sub w2, w2, w22
devtools_apply_style_edit.an_ok:
    cmp w2, #0
    b.le devtools_apply_style_edit.set_attr_now
    add x0, x28, x22
    ldr x1, [x20, #-56]
    str x2, [x28, #-8]!
    sub x28, x28, #8
    call mem_copy
    add x28, x28, #8
    ldr x2, [x28], #8
    add w22, w22, w2

devtools_apply_style_edit.set_attr_now:
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr w1, [x20, #-64]
    adrp x2, s_attr_style
    add x2, x2, :lo12:s_attr_style
    mov w3, #5
    mov x4, x28
    mov w5, w22
    call dom_set_attr

devtools_apply_style_edit.mark_dirty:
    ldr x19, [x20, #-48]
    mov w14, #1    // mov dword [rbx + BS_DOC + DOC_DIRTY], 1
    str w14, [x19, #132]
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    mov w8, #1
    add x28, x28, #1096
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

devtools_apply_style_edit.fail_pop:
    mov w8, #0
    add x28, x28, #1096
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
devtools_apply_style_edit.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal: dt_paint_network(rdi=state_ptr, esi=y0)
// Renders Network request table + DNS/TLS/HTTP visual timing waterfall bars.
// ============================================================================
dt_paint_network:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #200    // 200 % 16 == 8 -> aligned after 6 pushes

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = y0
// [rbp - 64]  = track_x
// [rbp - 68]  = track_w (180)
// [rbp - 72]  = max_total_us
// [rbp - 76]  = row_idx (0..10)
// [rbp - 80]  = entry_idx
// [rbp - 84]  = entry_count
// [rbp - 88]  = row_y
// [rbp - 96]  = netlog_ptr
// [rbp - 224] = fmt_buf[128]
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #196
    cmp w8, #440
    b.ge dt_paint_network.tx_ok
    mov w8, #440
dt_paint_network.tx_ok:
    str w8, [x20, #-64]    // track_x
    mov w14, #180    // track_w
    str w14, [x20, #-68]

// Column Header Row at y0 + 34
    mov w22, w1
    add w22, w22, #34

    mov x0, x21
    mov w1, #12
    mov w2, w22
    adrp x3, s_col_status
    add x3, x3, :lo12:s_col_status
    mov w4, #6
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #72
    mov w2, w22
    adrp x3, s_col_proto
    add x3, x3, :lo12:s_col_proto
    mov w4, #5
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #128
    mov w2, w22
    adrp x3, s_col_sec
    add x3, x3, :lo12:s_col_sec
    mov w4, #8
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #236
    mov w2, w22
    adrp x3, s_col_size
    add x3, x3, :lo12:s_col_size
    mov w4, #4
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #344
    mov w2, w22
    adrp x3, s_col_time
    add x3, x3, :lo12:s_col_time
    mov w4, #4
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #418
    mov w2, w22
    adrp x3, s_col_url
    add x3, x3, :lo12:s_col_url
    mov w4, #3
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    ldr w1, [x20, #-64]
    mov w2, w22
    adrp x3, s_col_wf
    add x3, x3, :lo12:s_col_wf
    mov w4, #9
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Divider line at y0 + 52
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-60]
    add w2, w2, #52
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Check if we have any network entries
    ldr x23, [x19, #3512]    // mov r14, [rbx + BS_NETLOG_PTR]
    str x23, [x20, #-96]
    ldr w24, [x19, #3520]    // mov r15d, [rbx + BS_NETLOG_COUNT]
    cmp w24, #64    // cmp r15d, NETLOG_MAX
    b.le dt_paint_network.cnt_ok
    mov w24, #64    // mov r15d, NETLOG_MAX
dt_paint_network.cnt_ok:
    str w24, [x20, #-84]
    cbz x23, dt_paint_network.empty
    cmp w24, #0
    b.gt dt_paint_network.calc_max

dt_paint_network.empty:
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #62
    adrp x3, s_net_empty
    add x3, x3, :lo12:s_net_empty
    mov w4, #33
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_network.done

dt_paint_network.calc_max:
// Compute max_total_us (floor 1000 us) for waterfall normalization
    mov w8, #1000
    mov w3, #0
dt_paint_network.max_loop:
    cmp w3, w24
    b.ge dt_paint_network.max_done
    mov x2, x3
    lsl x2, x2, #7    // * NETLOG_ENTRY_SIZE (128)
    add x16, x23, x2    // mov r8d, [r14 + rdx + NLOG_TOTAL_US]
    ldr w4, [x16, #20]
    cmp w4, w8
    b.ls dt_paint_network.max_next
    mov w8, w4
dt_paint_network.max_next:
    add w3, w3, #1
    b dt_paint_network.max_loop
dt_paint_network.max_done:
    str w8, [x20, #-72]

// Starting entry from BS_DEVTOOLS_SCROLL
    ldr w8, [x19, #3500]    // mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    cmp w8, #0
    b.pl dt_paint_network.st_ok
    mov w8, #0
dt_paint_network.st_ok:
    str w8, [x20, #-80]
    str wzr, [x20, #-76]    // row_idx = 0

dt_paint_network.row_loop:
    ldr w8, [x20, #-76]
    cmp w8, #11
    b.ge dt_paint_network.done
    ldr w3, [x20, #-80]
    ldr w15, [x20, #-84]
    cmp w3, w15
    b.ge dt_paint_network.done

// row_y = y0 + 56 + row_idx * 19
    mov w13, #19
    mul w8, w8, w13
    ldr w15, [x20, #-60]
    add w8, w8, w15
    add w8, w8, #56
    str w8, [x20, #-88]

// Alternating subtle row tint
    ldr w14, [x20, #-76]
    tst w14, #0x1
    b.eq dt_paint_network.no_alt
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-88]
    sub w2, w2, #1
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #19
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect
dt_paint_network.no_alt:

// r15 = NetLogEntry*
    ldrsw x24, [x20, #-80]
    lsl x24, x24, #7
    ldr x15, [x20, #-96]
    add x24, x24, x15

// 1. Status (x = 12): red BLK if MV3 blocked (NLOG_CERT_OK & 4 or status == 0)
    ldr w8, [x24]    // mov eax, [r15 + NLOG_STATUS]
    ldr w14, [x24, #8]    // test dword [r15 + NLOG_CERT_OK], 4
    tst w14, #0x4
    b.ne dt_paint_network.st_blk
    cbnz w8, dt_paint_network.st_num
dt_paint_network.st_blk:
    adrp x3, s_st_blk
    add x3, x3, :lo12:s_st_blk
    mov w4, #3
    mov w5, #-33934    // mov r9d, DT_ERR_RED
    b dt_paint_network.draw_status
dt_paint_network.st_num:
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    cmp w8, #300
    b.lo dt_paint_network.st_col_ok
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    cmp w8, #400
    b.lo dt_paint_network.st_col_ok
    mov w5, #-33934    // mov r9d, DT_ERR_RED
dt_paint_network.st_col_ok:
    str x5, [x28, #-8]!
    sub x28, x28, #8
    mov w0, w8
    sub x1, x20, #224
    call u64_to_dec
    add x28, x28, #8
    ldr x5, [x28], #8
    sub x3, x20, #224
    mov w4, w8
dt_paint_network.draw_status:
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-88]
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 2. Protocol (x = 72): h3=purple/cyan badge, h2=green, h1.1=gray, file=blue
    ldr w8, [x24, #4]    // mov eax, [r15 + NLOG_PROTO]
    cmp w8, #3
    b.eq dt_paint_network.p_h3
    cmp w8, #1
    b.eq dt_paint_network.p_h2
    cmp w8, #2
    b.eq dt_paint_network.p_file
    adrp x3, s_proto_h1
    add x3, x3, :lo12:s_proto_h1
    mov w4, #4
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w9, #32    // mov r10d, LFLAG_MONO
    b dt_paint_network.draw_proto
dt_paint_network.p_h3:
// Bright purple/cyan h3 badge pill
    mov x0, x21
    mov w1, #68
    ldr w2, [x20, #-88]
    sub w2, w2, #1
    mov w3, #28
    mov w4, #17
    movz w5, #0x173b    // mov r9d, DT_PURPLE_BG
    movk w5, #0xff24, lsl #16
    call fb_fill_rect
    adrp x3, s_proto_h3
    add x3, x3, :lo12:s_proto_h3
    mov w4, #2
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    mov w9, #33    // mov r10d, LFLAG_MONO | LFLAG_BOLD
    b dt_paint_network.draw_proto
dt_paint_network.p_h2:
    adrp x3, s_proto_h2
    add x3, x3, :lo12:s_proto_h2
    mov w4, #2
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    mov w9, #33    // mov r10d, LFLAG_MONO | LFLAG_BOLD
    b dt_paint_network.draw_proto
dt_paint_network.p_file:
    adrp x3, s_proto_file
    add x3, x3, :lo12:s_proto_file
    mov w4, #4
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    mov w9, #32    // mov r10d, LFLAG_MONO
dt_paint_network.draw_proto:
    mov x0, x21
    mov w1, #72
    ldr w2, [x20, #-88]
    sub x28, x28, #16
    str x9, [x28]
    call fb_draw_text
    add x28, x28, #16

// 3. Security (x = 122): BLOCKED (MV3) red badge if (NLOG_CERT_OK & 4) or status == 0
    ldr w8, [x24, #8]    // mov eax, [r15 + NLOG_CERT_OK]
    tst w8, #0x4
    b.ne dt_paint_network.sec_blocked
    // cmp dword [r15 + NLOG_STATUS], 0
    ldr w14, [x24]
    cbz w14, dt_paint_network.sec_blocked
    ldr w14, [x24, #4]    // cmp dword [r15 + NLOG_USED_H2], 2
    cmp w14, #2
    b.eq dt_paint_network.sec_loc
    tst w8, #0x2
    b.ne dt_paint_network.sec_pq
    tst w8, #0x1
    b.ne dt_paint_network.sec_v
    adrp x3, s_sec_insec
    add x3, x3, :lo12:s_sec_insec
    mov w4, #8
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    mov w9, #32    // mov r10d, LFLAG_MONO
    b dt_paint_network.draw_sec
dt_paint_network.sec_blocked:
// Crisp red BLOCKED (MV3) pill badge
    mov x0, x21
    mov w1, #118
    ldr w2, [x20, #-88]
    sub w2, w2, #1
    mov w3, #112
    mov w4, #17
    movz w5, #0x1216    // mov r9d, DT_ERR_BG
    movk w5, #0xff3a, lsl #16
    call fb_fill_rect
    adrp x3, s_sec_blocked
    add x3, x3, :lo12:s_sec_blocked
    mov w4, #13
    mov w5, #-33934    // mov r9d, DT_ERR_RED
    mov w9, #33    // mov r10d, LFLAG_MONO | LFLAG_BOLD
    b dt_paint_network.draw_sec
dt_paint_network.sec_loc:
    adrp x3, s_sec_local
    add x3, x3, :lo12:s_sec_local
    mov w4, #5
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w9, #32    // mov r10d, LFLAG_MONO
    b dt_paint_network.draw_sec
dt_paint_network.sec_pq:
// Bright violet/cyan pill badge for Post-Quantum X25519MLKEM768 + X.509
    mov x0, x21
    mov w1, #118
    ldr w2, [x20, #-88]
    sub w2, w2, #1
    mov w3, #72
    mov w4, #17
    movz w5, #0x173b    // mov r9d, DT_PURPLE_BG
    movk w5, #0xff24, lsl #16
    call fb_fill_rect
    adrp x3, s_sec_pq
    add x3, x3, :lo12:s_sec_pq
    mov w4, #8
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    mov w9, #33    // mov r10d, LFLAG_MONO | LFLAG_BOLD
    b dt_paint_network.draw_sec
dt_paint_network.sec_v:
    adrp x3, s_sec_ok
    add x3, x3, :lo12:s_sec_ok
    mov w4, #8
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    mov w9, #32    // mov r10d, LFLAG_MONO
dt_paint_network.draw_sec:
    mov x0, x21
    mov w1, #122
    ldr w2, [x20, #-88]
    sub x28, x28, #16
    str x9, [x28]
    call fb_draw_text
    add x28, x28, #16

// 4. Size: "<wire>-><raw>" (x = 236)
    ldr w0, [x24, #24]    // mov edi, [r15 + NLOG_WIRE_BYTES]
    sub x1, x20, #224
    call dt_fmt_bytes
    mov w22, w8
    mov w14, #45
    add x16, x20, x22
    strb w14, [x16, #-224]
    mov w14, #62
    add x16, x20, x22
    strb w14, [x16, #-223]
    add w22, w22, #2
    ldr w0, [x24, #28]    // mov edi, [r15 + NLOG_BODY_BYTES]
    add x1, x20, x22
    sub x1, x1, #224
    call dt_fmt_bytes
    add w22, w22, w8

    mov x0, x21
    mov w1, #236
    ldr w2, [x20, #-88]
    sub x3, x20, #224
    mov w4, w22
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 5. Time (x = 344)
    ldr w8, [x24, #20]    // mov eax, [r15 + NLOG_TOTAL_US]
    cbz w8, dt_paint_network.t_zero
    cmp w8, #1000
    b.hs dt_paint_network.t_ms
    adrp x3, s_lt1_ms
    add x3, x3, :lo12:s_lt1_ms
    mov w4, #5
    b dt_paint_network.draw_time
dt_paint_network.t_zero:
    mov w8, #0
dt_paint_network.t_ms:
    mov w2, #0
    mov w3, #1000
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w0, w8
    sub x1, x20, #224
    call u64_to_dec
    mov w14, #32
    add x16, x20, x8
    strb w14, [x16, #-224]
    mov w14, #109
    add x16, x20, x8
    strb w14, [x16, #-223]
    mov w14, #115
    add x16, x20, x8
    strb w14, [x16, #-222]
    add w4, w8, #3
    sub x3, x20, #224
dt_paint_network.draw_time:
    mov x0, x21
    mov w1, #344
    ldr w2, [x20, #-88]
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 6. Truncated URL (x = 418 .. track_x - 12)
    ldr w8, [x20, #-64]
    sub w8, w8, #430
    asr w8, w8, #3
    cmp w8, #1
    b.lt dt_paint_network.draw_wf
    ldr w4, [x24, #32]    // mov r8d, [r15 + NLOG_URL_LEN]
    cmp w4, #91
    b.le dt_paint_network.ul_cap1
    mov w4, #91
dt_paint_network.ul_cap1:
    cmp w4, w8
    b.le dt_paint_network.ul_cap2
    mov w4, w8
dt_paint_network.ul_cap2:
    cmp w4, #0
    b.le dt_paint_network.draw_wf
    mov x0, x21
    mov w1, #418
    ldr w2, [x20, #-88]
    add x3, x24, #36    // lea rcx, [r15 + NLOG_URL]
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 7. Visual Timing Waterfall Bar (DNS=teal, TLS=purple, HTTP=blue)
dt_paint_network.draw_wf:
// Background track
    mov x0, x21
    ldr w1, [x20, #-64]
    ldr w2, [x20, #-88]
    add w2, w2, #3
    ldr w3, [x20, #-68]
    mov w4, #10
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

    ldr w22, [x20, #-64]    // cur bar x
    ldr w23, [x20, #-68]    // remaining track px (180)
    ldr w3, [x20, #-72]    // max_total_us

// DNS segment
    ldr w8, [x24, #12]    // mov eax, [r15 + NLOG_DNS_US]
    cbz w8, dt_paint_network.wf_tls
    mov x13, #180
    mul x8, x8, x13
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp w8, #2
    b.ge dt_paint_network.dns_min
    mov w8, #2
dt_paint_network.dns_min:
    cmp w8, w23
    b.le dt_paint_network.dns_cap
    mov w8, w23
dt_paint_network.dns_cap:
    cmp w8, #0
    b.le dt_paint_network.wf_tls
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    mov w1, w22
    ldr w2, [x20, #-88]
    add w2, w2, #3
    mov w3, w8
    mov w4, #10
    movz w5, #0xd353    // mov r9d, DT_WF_DNS
    movk w5, #0xff39, lsl #16
    call fb_fill_rect
    add x28, x28, #8
    ldr x8, [x28], #8
    add w22, w22, w8
    sub w23, w23, w8

dt_paint_network.wf_tls:
    ldr w3, [x20, #-72]
    ldr w8, [x24, #16]    // mov eax, [r15 + NLOG_TLS_US]
    cbz w8, dt_paint_network.wf_http
    mov x13, #180
    mul x8, x8, x13
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp w8, #2
    b.ge dt_paint_network.tls_min
    mov w8, #2
dt_paint_network.tls_min:
    cmp w8, w23
    b.le dt_paint_network.tls_cap
    mov w8, w23
dt_paint_network.tls_cap:
    cmp w8, #0
    b.le dt_paint_network.wf_http
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    mov w1, w22
    ldr w2, [x20, #-88]
    add w2, w2, #3
    mov w3, w8
    mov w4, #10
    movz w5, #0x71f7    // mov r9d, DT_WF_TLS
    movk w5, #0xffa3, lsl #16
    call fb_fill_rect
    add x28, x28, #8
    ldr x8, [x28], #8
    add w22, w22, w8
    sub w23, w23, w8

dt_paint_network.wf_http:
    ldr w3, [x20, #-72]
    ldr w8, [x24, #20]    // mov eax, [r15 + NLOG_TOTAL_US]
    ldr w2, [x24, #12]    // mov edx, [r15 + NLOG_DNS_US]
    ldr w15, [x24, #16]    // add edx, [r15 + NLOG_TLS_US]
    add w2, w2, w15
    subs w8, w8, w2
    b.pl dt_paint_network.http_pos
    mov w8, #0
dt_paint_network.http_pos:
    cbnz w8, dt_paint_network.http_scale
    // cmp dword [r15 + NLOG_TOTAL_US], 0
    ldr w14, [x24, #20]
    cbz w14, dt_paint_network.row_next
    mov w8, #3
    b dt_paint_network.http_cap
dt_paint_network.http_scale:
    mov x13, #180
    mul x8, x8, x13
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp w8, #3
    b.ge dt_paint_network.http_cap
    mov w8, #3
dt_paint_network.http_cap:
    cmp w8, w23
    b.le dt_paint_network.http_draw
    mov w8, w23
dt_paint_network.http_draw:
    cmp w8, #0
    b.le dt_paint_network.row_next
    mov x0, x21
    mov w1, w22
    ldr w2, [x20, #-88]
    add w2, w2, #3
    mov w3, w8
    mov w4, #10
    movz w5, #0xa6ff    // mov r9d, DT_WF_HTTP
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

dt_paint_network.row_next:
    ldr w14, [x20, #-76]
    add w14, w14, #1
    str w14, [x20, #-76]
    ldr w14, [x20, #-80]
    add w14, w14, #1
    str w14, [x20, #-80]
    b dt_paint_network.row_loop

dt_paint_network.done:
    add x28, x28, #200
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: dt_paint_console(rdi=state_ptr, esi=y0)
// Renders scrollable JS Console output log + interactive bottom REPL prompt.
// ============================================================================
dt_paint_console:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // 72 % 16 == 8 -> aligned after 6 pushes

// Locals:
// [rbp - 48] = state_ptr
// [rbp - 56] = fb_ptr
// [rbp - 60] = y0
// [rbp - 64] = total_lines
// [rbp - 68] = start_line
// [rbp - 72] = max_cols
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #24
    asr w8, w8, #3
    cmp w8, #8
    b.ge dt_paint_console.mc_ok
    mov w8, #8
dt_paint_console.mc_ok:
    str w8, [x20, #-72]

// Check if console log has content
    add x16, x19, #3524    // mov r13, [rbx + BS_CONSOLE_LOG_PTR]
    ldr x22, [x16]
    ldr w23, [x19, #3532]    // mov r14d, [rbx + BS_CONSOLE_LOG_LEN]
    cbz x22, dt_paint_console.show_hint
    cmp w23, #0
    b.gt dt_paint_console.count_lines

dt_paint_console.show_hint:
    mov w4, #77
    ldr w15, [x20, #-72]
    cmp w4, w15
    b.le dt_paint_console.hint_l_ok
    ldr w4, [x20, #-72]
dt_paint_console.hint_l_ok:
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #40
    adrp x3, s_con_hint
    add x3, x3, :lo12:s_con_hint
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_console.paint_prompt

dt_paint_console.count_lines:
// Count '\n'-separated lines in r13[0..r14d-1]
    mov w8, #0    // line_count = 0
    mov w3, #0    // i = 0
dt_paint_console.cnt_l:
    cmp w3, w23
    b.ge dt_paint_console.cnt_end
    ldrb w14, [x22, x3]
    cmp w14, #10
    b.ne dt_paint_console.cnt_n
    add w8, w8, #1
dt_paint_console.cnt_n:
    add w3, w3, #1
    b dt_paint_console.cnt_l
dt_paint_console.cnt_end:
// If last byte is not '\n', count partial trailing line
    add x16, x22, x23
    ldrb w14, [x16, #-1]
    cmp w14, #10
    b.eq dt_paint_console.cnt_set
    add w8, w8, #1
dt_paint_console.cnt_set:
    str w8, [x20, #-64]

// start_line = max(0, total_lines - 11 - scroll)
    sub w8, w8, #11
    ldr w15, [x19, #3500]    // sub eax, [rbx + BS_DEVTOOLS_SCROLL]
    sub w8, w8, w15
    cmp w8, #0
    b.pl dt_paint_console.sl_ok
    mov w8, #0
dt_paint_console.sl_ok:
    str w8, [x20, #-68]

// Walk lines and draw [start_line .. start_line + 11)
    mov w24, #0    // cur_line_idx = 0
    mov w3, #0    // pos = 0
    mov w2, #0    // drawn_rows = 0
dt_paint_console.line_loop:
    cmp w3, w23
    b.ge dt_paint_console.paint_prompt
    cmp w2, #11
    b.ge dt_paint_console.paint_prompt

    mov w4, w3    // line_start
dt_paint_console.scan_eol:
    cmp w3, w23
    b.ge dt_paint_console.got_eol
    ldrb w14, [x22, x3]
    cmp w14, #10
    b.eq dt_paint_console.got_eol
    add w3, w3, #1
    b dt_paint_console.scan_eol
dt_paint_console.got_eol:
    mov w5, w3
    sub w5, w5, w4    // line_len
    cmp w3, w23
    b.ge dt_paint_console.chk_draw_line
    add w3, w3, #1    // skip '\n'

dt_paint_console.chk_draw_line:
    ldr w15, [x20, #-68]
    cmp w24, w15
    b.lt dt_paint_console.next_line

// Color by prefix: '>' blue, '<' green, '!' red, else text
    movz w8, #0xedf3    // mov eax, DT_TEXT
    movk w8, #0xffe6, lsl #16
    cmp w5, #0
    b.le dt_paint_console.l_col_ok
    ldrb w9, [x22, x4]
    and w14, w9, #0xff
    cmp w14, #62
    b.ne dt_paint_console.chk_lt
    movz w8, #0xa6ff    // mov eax, DT_ACCENT
    movk w8, #0xff58, lsl #16
    b dt_paint_console.l_col_ok
dt_paint_console.chk_lt:
    and w14, w9, #0xff
    cmp w14, #60
    b.ne dt_paint_console.chk_bang
    movz w8, #0xe787    // mov eax, DT_ATTR_GREEN
    movk w8, #0xff7e, lsl #16
    b dt_paint_console.l_col_ok
dt_paint_console.chk_bang:
    and w14, w9, #0xff
    cmp w14, #33
    b.ne dt_paint_console.l_col_ok
    mov w8, #-33934    // mov eax, DT_ERR_RED
dt_paint_console.l_col_ok:
    ldr w15, [x20, #-72]
    cmp w5, w15
    b.le dt_paint_console.ll_ok
    ldr w5, [x20, #-72]
dt_paint_console.ll_ok:
    cmp w5, #0
    b.le dt_paint_console.inc_drawn

    stp x2, x3, [x28, #-16]!
    mov w9, w2
    mov w13, #18
    mul w9, w9, w13
    ldr w15, [x20, #-60]
    add w9, w9, w15
    add w9, w9, #36    // y = y0 + 36 + row * 18

    mov x0, x21
    mov w1, #12
    mov w2, w9
    add x3, x22, x4
    mov w4, w5
    mov w5, w8
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    ldp x2, x3, [x28], #16

dt_paint_console.inc_drawn:
    add w2, w2, #1
dt_paint_console.next_line:
    add w24, w24, #1
    b dt_paint_console.line_loop

// --- Interactive Prompt Bar at bottom (y0 + DEVTOOLS_H - 32, h = 32) ---
dt_paint_console.paint_prompt:
    ldr w22, [x20, #-60]
    add w22, w22, #244    // add r13d, DEVTOOLS_H - 32  ; prompt_y

    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #32
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Top 1px border (blue if focused, muted otherwise)
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    // cmp dword [rbx + BS_CONSOLE_FOCUSED], 0
    ldr w14, [x19, #3504]
    cbz w14, dt_paint_console.pb_ok
    movz w4, #0xa6ff    // mov r8d, DT_ACCENT
    movk w4, #0xff58, lsl #16
dt_paint_console.pb_ok:
    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    call fb_draw_hline

// Prompt "> "
    mov x0, x21
    mov w1, #12
    add w2, w22, #8
    adrp x3, s_con_prompt
    add x3, x3, :lo12:s_con_prompt
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Input string (tail-scrolled if wider than prompt bar)
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #44
    asr w8, w8, #3
    cmp w8, #4
    b.ge dt_paint_console.imax_ok
    mov w8, #4
dt_paint_console.imax_ok:
    add x1, x19, #3552    // lea rsi, [rbx + BS_CONSOLE_IN]
    ldr w4, [x19, #3508]    // mov r8d, [rbx + BS_CONSOLE_IN_LEN]
    cmp w4, w8
    b.le dt_paint_console.ilen_ok
    mov w3, w4
    sub w3, w3, w8
    add x1, x1, x3
    mov w4, w8
dt_paint_console.ilen_ok:
    mov w23, w4    // visible input chars
    cmp w4, #0
    b.le dt_paint_console.draw_caret

    mov x0, x21
    mov x3, x1
    mov w1, #28
    add w2, w22, #8
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_console.draw_caret:
    // cmp dword [rbx + BS_CONSOLE_FOCUSED], 0
    ldr w14, [x19, #3504]
    cbz w14, dt_paint_console.done
    mov x0, x21
    mov w1, w23
    lsl w1, w1, #3
    add w1, w1, #28
    add w2, w22, #7
    mov w3, #2
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

dt_paint_console.done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Compact Pure-ASM x86-64 Machine-Code Disassembler
// ============================================================================

// da_puts(rdi=out, rsi=src, ecx=len) -> rax=new_out (clobbers rcx, rsi, rdi)
da_puts:
    mov x8, x0
da_puts.cp:
    cbz w3, da_puts.done
    ldrb w14, [x1]
    bfi x2, x14, #0, #8
    strb w2, [x8]
    add x1, x1, #1
    add x8, x8, #1
    sub w3, w3, #1
    b da_puts.cp
da_puts.done:
    return

// da_put_hex(rdi=out, rsi=val, edx=min_digits) -> rax=new_out
da_put_hex:
    str x0, [x28, #-8]!
    mov w14, #48
    strb w14, [x0]
    mov w14, #120
    strb w14, [x0, #1]
    mov x0, x1
    ldr x1, [x28]
    add x1, x1, #2
// edx = min_digits
    call u64_to_hex
    ldr x0, [x28], #8
    add x8, x0, x8
    add x8, x8, #2
    return

// da_put_shex(rdi=out, rsi=signed_val, edx=always_plus) -> rax=new_out
da_put_shex:
    cmp x1, #0
    b.pl da_put_shex.pos
    mov w14, #45
    strb w14, [x0]
    add x0, x0, #1
    neg x1, x1
    mov w2, #1
    b da_put_hex
da_put_shex.pos:
    cbz w2, da_put_shex.no_plus
    mov w14, #43
    strb w14, [x0]
    add x0, x0, #1
da_put_shex.no_plus:
    mov w2, #1
    b da_put_hex

// da_put_reg64(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_reg64:
    and w1, w1, #0xf
    cmp w1, #8
    b.hs da_put_reg64.hi
    add w3, w1, w1, lsl #1
    adrp x1, da_reg64
    add x1, x1, :lo12:da_reg64
    add x1, x1, x3
    mov w3, #3
    b da_puts
da_put_reg64.hi:
    sub w1, w1, #8
    adrp x2, da_reg64_hi_len
    add x2, x2, :lo12:da_reg64_hi_len
    ldrb w3, [x2, x1]
    add w8, w1, w1, lsl #1
    adrp x1, da_reg64_hi
    add x1, x1, :lo12:da_reg64_hi
    add x1, x1, x8
    b da_puts

// da_put_reg32(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_reg32:
    and w1, w1, #0xf
    cmp w1, #8
    b.hs da_put_reg32.hi
    add w3, w1, w1, lsl #1
    adrp x1, da_reg32
    add x1, x1, :lo12:da_reg32
    add x1, x1, x3
    mov w3, #3
    b da_puts
da_put_reg32.hi:
    sub w1, w1, #8
    adrp x2, da_reg32_hi_len
    add x2, x2, :lo12:da_reg32_hi_len
    ldrb w3, [x2, x1]
    adrp x2, da_reg32_hi
    add x2, x2, :lo12:da_reg32_hi
    add x1, x2, x1, lsl #2
    b da_puts

// da_put_reg8(rdi=out, esi=reg 0..15, edx=has_rex) -> rax=new_out
da_put_reg8:
    and w1, w1, #0xf
    cmp w1, #8
    b.hs da_put_reg8.hi
    cbnz w2, da_put_reg8.rex_lo
    adrp x2, da_reg8
    add x2, x2, :lo12:da_reg8
    add x1, x2, x1, lsl #1
    mov w3, #2
    b da_puts
da_put_reg8.rex_lo:
    adrp x2, da_reg8_rex_len
    add x2, x2, :lo12:da_reg8_rex_len
    ldrb w3, [x2, x1]
    add w8, w1, w1, lsl #1
    adrp x1, da_reg8_rex
    add x1, x1, :lo12:da_reg8_rex
    add x1, x1, x8
    b da_puts
da_put_reg8.hi:
    sub w1, w1, #8
    adrp x2, da_reg8_hi_len
    add x2, x2, :lo12:da_reg8_hi_len
    ldrb w3, [x2, x1]
    adrp x2, da_reg8_hi
    add x2, x2, :lo12:da_reg8_hi
    add x1, x2, x1, lsl #2
    b da_puts

// da_put_gpr(rdi=out, esi=reg 0..15, edx=rex) -> rax=new_out (64-bit if REX.W else 32-bit)
da_put_gpr:
    tst w2, #0x8
    b.ne da_put_reg64
    b da_put_reg32

// da_put_xmm(rdi=out, esi=reg 0..15) -> rax=new_out
da_put_xmm:
    mov w2, #0
// da_put_vec(rdi=out, esi=reg 0..15, edx=is_ymm) -> rax=new_out
da_put_vec:
    and w1, w1, #0xf
    mov w14, #120
    bfi x8, x14, #0, #8
    cbz w2, da_put_vec.vec_x
    mov w14, #121
    bfi x8, x14, #0, #8
da_put_vec.vec_x:
    strb w8, [x0]
    mov w14, #109
    strb w14, [x0, #1]
    mov w14, #109
    strb w14, [x0, #2]
    cmp w1, #10
    b.hs da_put_vec.two
    add w14, w1, #48
    bfi x1, x14, #0, #8
    strb w1, [x0, #3]
    add x8, x0, #4
    return
da_put_vec.two:
    mov w14, #49
    strb w14, [x0, #3]
    sub w1, w1, #10
    add w14, w1, #48
    bfi x1, x14, #0, #8
    strb w1, [x0, #4]
    add x8, x0, #5
    return

// ============================================================================
// disasm_x64_one(rdi=code_base, rsi=offset, rdx=max_len, rcx=out_buf) -> rax=insn_len
// Decodes one x86-64 + SSE2 instruction at code_base+offset into NUL-terminated
// Intel syntax in out_buf (caller supplies >= 80 bytes). Never reads past max_len;
// falls back to "db 0xXX" (len=1) for any unrecognized or truncated byte.
// ============================================================================
disasm_x64_one:
    cmp x1, x2
    b.lo disasm_x64_one.start
    strb wzr, [x3]
    mov w8, #0
    return
disasm_x64_one.start:
    stp x19, x20, [x28, #-16]!
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #40    // 6 pushes + 40 + 8 ret = 96 (16-byte aligned!)

// Stack locals:
// [rsp + 0]  = dword op (primary opcode after prefixes)
// [rsp + 4]  = dword modrm_or_op2
// [rsp + 8]  = qword tmp1
// [rsp + 16] = qword tmp2
// [rsp + 24] = dword pfx (0, 0x66, 0xF2, 0xF3)
// [rsp + 28] = dword rex (0 or 0x40..0x4F)
// [rsp + 32] = dword op2 (saved for SSE/0F)
    mov x21, x0    // code_base
    mov x22, x1    // start_off
    mov x23, x2    // max_len
    mov x24, x3    // out_buf_start
    mov x19, x1    // cur_off
    mov x20, x3    // out_cur

    str wzr, [x28, #24]    // pfx = 0
    str wzr, [x28, #28]    // rex = 0

    ldrb w8, [x21, x19]
    add x19, x19, #1

// --- VEX 2-byte (0xC5) / 3-byte (0xC4) AVX2 / FMA prefix ---
    and w14, w8, #0xff
    cmp w14, #197
    b.eq disasm_x64_one.vex2
    and w14, w8, #0xff
    cmp w14, #196
    b.eq disasm_x64_one.vex3

// --- Optional SSE/operand legacy prefix: 0x66, 0xF2, 0xF3 ---
    and w14, w8, #0xff
    cmp w14, #242
    b.eq disasm_x64_one.got_pfx
    and w14, w8, #0xff
    cmp w14, #243
    b.eq disasm_x64_one.got_pfx
    and w14, w8, #0xff
    cmp w14, #102
    b.ne disasm_x64_one.chk_rex
disasm_x64_one.got_pfx:
    str w8, [x28, #24]
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1

// --- Optional REX prefix: 0x40..0x4F ---
disasm_x64_one.chk_rex:
    and w14, w8, #0xff
    cmp w14, #64
    b.lo disasm_x64_one.got_op
    and w14, w8, #0xff
    cmp w14, #79
    b.hi disasm_x64_one.got_op
    str w8, [x28, #28]
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1

disasm_x64_one.got_op:
    str w8, [x28]    // primary opcode

// If a legacy SSE prefix (66/F2/F3) was present, require 0x0F escape
    ldr w14, [x28, #24]
    cbz w14, disasm_x64_one.no_pfx_dispatch
    and w14, w8, #0xff
    cmp w14, #15
    b.ne disasm_x64_one.unknown
    b disasm_x64_one.sse_0f

disasm_x64_one.no_pfx_dispatch:
// --- 0x0F two-byte escape (with or without REX) ---
    and w14, w8, #0xff
    cmp w14, #15
    b.eq disasm_x64_one.esc_0f

// --- 0x50..0x57: push r64 (respects REX.B) ---
    and w14, w8, #0xff
    cmp w14, #80
    b.lo disasm_x64_one.chk_single
    and w14, w8, #0xff
    cmp w14, #87
    b.hi disasm_x64_one.chk_pop
    mov x0, x20
    adrp x1, da_s_push
    add x1, x1, :lo12:da_s_push
    mov w3, #5
    call da_puts
    mov x0, x8
    ldr w1, [x28]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x1
    lsl w2, w2, #3
    orr w1, w1, w2
    call da_put_reg64
    mov x20, x8
    b disasm_x64_one.finish

// --- 0x58..0x5F: pop r64 (respects REX.B) ---
disasm_x64_one.chk_pop:
    and w14, w8, #0xff
    cmp w14, #95
    b.hi disasm_x64_one.chk_single
    mov x0, x20
    adrp x1, da_s_pop
    add x1, x1, :lo12:da_s_pop
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x1
    lsl w2, w2, #3
    orr w1, w1, w2
    call da_put_reg64
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_single:
// --- 0x90: nop ---
    and w14, w8, #0xff
    cmp w14, #144
    b.ne disasm_x64_one.chk_cqo
    mov x0, x20
    adrp x1, da_s_nop
    add x1, x1, :lo12:da_s_nop
    mov w3, #3
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_cqo:
// --- 0x99: cqo (REX.W) / cdq (no REX.W) ---
    and w14, w8, #0xff
    cmp w14, #153
    b.ne disasm_x64_one.chk_ret
    mov x0, x20
    adrp x1, da_s_cdq
    add x1, x1, :lo12:da_s_cdq
    ldr w14, [x28, #28]
    tst w14, #0x8
    b.eq disasm_x64_one.cqo_put
    adrp x1, da_s_cqo
    add x1, x1, :lo12:da_s_cqo
disasm_x64_one.cqo_put:
    mov w3, #3
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_ret:
// --- 0xC3: ret ---
    and w14, w8, #0xff
    cmp w14, #195
    b.ne disasm_x64_one.chk_leave
    mov x0, x20
    adrp x1, da_s_ret
    add x1, x1, :lo12:da_s_ret
    mov w3, #3
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_leave:
// --- 0xC9: leave ---
    and w14, w8, #0xff
    cmp w14, #201
    b.ne disasm_x64_one.chk_push8
    mov x0, x20
    adrp x1, da_s_leave
    add x1, x1, :lo12:da_s_leave
    mov w3, #5
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_push8:
// --- 0x6A imm8: push imm8 ---
    and w14, w8, #0xff
    cmp w14, #106
    b.ne disasm_x64_one.chk_mov_imm
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrsb x1, [x21, x19]
    add x19, x19, #1
    str x1, [x28, #8]
    mov x0, x20
    adrp x1, da_s_push
    add x1, x1, :lo12:da_s_push
    mov w3, #5
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #0
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_mov_imm:
// --- 0xB8..0xBF: movabs r64, imm64 (if REX.W) or mov r32, imm32 ---
    and w14, w8, #0xff
    cmp w14, #184
    b.lo disasm_x64_one.chk_mov_mr
    and w14, w8, #0xff
    cmp w14, #191
    b.hi disasm_x64_one.chk_mov_mr
    ldr w14, [x28, #28]
    tst w14, #0x8
    b.ne disasm_x64_one.movabs64
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldr w8, [x21, x19]
    add x19, x19, #4
    str x8, [x28, #8]
    mov x0, x20
    adrp x1, da_s_mov
    add x1, x1, :lo12:da_s_mov
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x1
    lsl w2, w2, #3
    orr w1, w1, w2
    call da_put_reg32
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_hex
    mov x20, x8
    b disasm_x64_one.finish
disasm_x64_one.movabs64:
    add x3, x19, #8
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldr x8, [x21, x19]
    add x19, x19, #8
    str x8, [x28, #8]
    mov x0, x20
    adrp x1, da_s_movabs
    add x1, x1, :lo12:da_s_movabs
    mov w3, #7
    call da_puts
    mov x0, x8
    ldr w1, [x28]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x1
    lsl w2, w2, #3
    orr w1, w1, w2
    call da_put_reg64
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_hex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_mov_mr:
// --- 0x89 /r: mov r/m, r ---
    and w14, w8, #0xff
    cmp w14, #137
    b.ne disasm_x64_one.chk_mov_rm
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1
    str w8, [x28, #4]
    mov x0, x20
    adrp x1, da_s_mov
    add x1, x1, :lo12:da_s_mov
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_mov_rm:
// --- 0x8B /r: mov r, r/m ---
    and w14, w8, #0xff
    cmp w14, #139
    b.ne disasm_x64_one.chk_lea
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1
    str w8, [x28, #4]
    mov x0, x20
    adrp x1, da_s_mov
    add x1, x1, :lo12:da_s_mov
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_lea:
// --- 0x8D /r: lea r, m ---
    and w14, w8, #0xff
    cmp w14, #141
    b.ne disasm_x64_one.chk_test
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    mov w3, w8
    and w3, w3, #0xc0
    cmp w3, #192
    b.eq disasm_x64_one.unknown
    add x19, x19, #1
    str w8, [x28, #4]
    mov x0, x20
    adrp x1, da_s_lea
    add x1, x1, :lo12:da_s_lea
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_test:
// --- 0x85 /r: test r/m, r ---
    and w14, w8, #0xff
    cmp w14, #133
    b.ne disasm_x64_one.chk_alu_mr
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1
    str w8, [x28, #4]
    mov x0, x20
    adrp x1, da_s_test
    add x1, x1, :lo12:da_s_test
    mov w3, #5
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_alu_mr:
// --- {01,09,11,19,21,29,31,39} /r: alu r/m, r ---
    mov w3, w8
    mov w13, #199
    and w3, w3, w13
    cmp w3, #1
    b.ne disasm_x64_one.chk_alu_rm
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x3, da_alu_len
    add x3, x3, :lo12:da_alu_len
    ldrb w3, [x3, x8]
    adrp x1, da_alu_tab
    add x1, x1, :lo12:da_alu_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_alu_rm:
// --- {03,0B,13,1B,23,2B,33,3B} /r: alu r, r/m ---
    mov w3, w8
    mov w13, #199
    and w3, w3, w13
    cmp w3, #3
    b.ne disasm_x64_one.chk_alu_i8
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x3, da_alu_len
    add x3, x3, :lo12:da_alu_len
    ldrb w3, [x3, x8]
    adrp x1, da_alu_tab
    add x1, x1, :lo12:da_alu_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_alu_i8:
// --- 0x83 /reg imm8: alu r/m, imm8 ---
    and w14, w8, #0xff
    cmp w14, #131
    b.ne disasm_x64_one.chk_alu_i32
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x3, da_alu_len
    add x3, x3, :lo12:da_alu_len
    ldrb w3, [x3, x8]
    adrp x1, da_alu_tab
    add x1, x1, :lo12:da_alu_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrsb x3, [x21, x19]
    add x19, x19, #1
    str x3, [x28, #16]
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #16]
    mov w2, #0
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_alu_i32:
// --- 0x81 /reg imm32: alu r/m, imm32 ---
    and w14, w8, #0xff
    cmp w14, #129
    b.ne disasm_x64_one.chk_mov_i32
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x3, da_alu_len
    add x3, x3, :lo12:da_alu_len
    ldrb w3, [x3, x8]
    adrp x1, da_alu_tab
    add x1, x1, :lo12:da_alu_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrsw x3, [x21, x19]
    add x19, x19, #4
    str x3, [x28, #16]
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #16]
    mov w2, #0
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_mov_i32:
// --- 0xC7 /0 imm32: mov r/m, imm32 ---
    and w14, w8, #0xff
    cmp w14, #199
    b.ne disasm_x64_one.chk_f7
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    cbnz w8, disasm_x64_one.unknown
    str w2, [x28, #4]
    mov x0, x20
    adrp x1, da_s_mov
    add x1, x1, :lo12:da_s_mov
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrsw x3, [x21, x19]
    add x19, x19, #4
    str x3, [x28, #16]
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #16]
    mov w2, #0
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_f7:
// --- 0xFF /2 (call r/m64), /4 (jmp r/m64), /6 (push r/m64) ---
    and w14, w8, #0xff
    cmp w14, #255
    b.ne disasm_x64_one.chk_f7_real
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    cmp w8, #6
    b.eq disasm_x64_one.ff_push_op
    cmp w8, #2
    b.eq disasm_x64_one.ff_call_op
    b disasm_x64_one.unknown
disasm_x64_one.ff_push_op:
    mov x0, x20
    adrp x1, da_s_push
    add x1, x1, :lo12:da_s_push
    mov w3, #5
    call da_puts
    b disasm_x64_one.ff_emit_op
disasm_x64_one.ff_call_op:
    mov x0, x20
    adrp x1, da_s_call
    add x1, x1, :lo12:da_s_call
    mov w3, #5
    call da_puts
disasm_x64_one.ff_emit_op:
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_f7_real:
// --- 0xF7 /2..7: not/neg/mul/imul/div/idiv r/m ---
    and w14, w8, #0xff
    cmp w14, #247
    b.ne disasm_x64_one.chk_shift_cl
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    cmp w8, #2
    b.lo disasm_x64_one.unknown
    adrp x3, da_f7_len
    add x3, x3, :lo12:da_f7_len
    ldrb w3, [x3, x8]
    adrp x1, da_f7_tab
    add x1, x1, :lo12:da_f7_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_shift_cl:
// --- 0xD3 /reg: shl/shr/sar r/m, cl ---
    and w14, w8, #0xff
    cmp w14, #211
    b.ne disasm_x64_one.chk_shift_i8
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x1, da_sh_tab
    add x1, x1, :lo12:da_sh_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_cl
    add x1, x1, :lo12:da_s_comma_cl
    mov w3, #4
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_shift_i8:
// --- 0xC1 /reg imm8: shl/shr/sar r/m, imm8 ---
    and w14, w8, #0xff
    cmp w14, #193
    b.ne disasm_x64_one.chk_jcc8
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]
    mov w8, w2
    lsr w8, w8, #3
    and w8, w8, #0x7
    adrp x1, da_sh_tab
    add x1, x1, :lo12:da_sh_tab
    add x1, x1, x8, lsl #2
    mov x0, x20
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str x3, [x28, #16]
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr x1, [x28, #16]
    mov w2, #1
    call da_put_hex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_jcc8:
// --- 0x70..0x7F rel8: jcc rel8 ---
    and w14, w8, #0xff
    cmp w14, #112
    b.lo disasm_x64_one.chk_jmp8
    and w14, w8, #0xff
    cmp w14, #127
    b.hi disasm_x64_one.chk_jmp8
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrsb x1, [x21, x19]
    add x19, x19, #1
    str x1, [x28, #8]
    mov w14, #106
    strb w14, [x20]
    add x20, x20, #1
    ldr w8, [x28]
    and w8, w8, #0xf
    adrp x3, da_cc_len
    add x3, x3, :lo12:da_cc_len
    ldrb w3, [x3, x8]
    adrp x1, da_cc_tab
    add x1, x1, :lo12:da_cc_tab
    add x1, x1, x8, lsl #1
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_jmp8:
// --- 0xEB rel8: jmp rel8 ---
    and w14, w8, #0xff
    cmp w14, #235
    b.ne disasm_x64_one.chk_call32
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrsb x1, [x21, x19]
    add x19, x19, #1
    str x1, [x28, #8]
    mov x0, x20
    adrp x1, da_s_jmp
    add x1, x1, :lo12:da_s_jmp
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_call32:
// --- 0xE8 rel32: call rel32 ---
    and w14, w8, #0xff
    cmp w14, #232
    b.ne disasm_x64_one.chk_jmp32
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrsw x1, [x21, x19]
    add x19, x19, #4
    str x1, [x28, #8]
    mov x0, x20
    adrp x1, da_s_call
    add x1, x1, :lo12:da_s_call
    mov w3, #5
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_jmp32:
// --- 0xE9 rel32: jmp rel32 ---
    and w14, w8, #0xff
    cmp w14, #233
    b.ne disasm_x64_one.chk_ff
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrsw x1, [x21, x19]
    add x19, x19, #4
    str x1, [x28, #8]
    mov x0, x20
    adrp x1, da_s_jmp
    add x1, x1, :lo12:da_s_jmp
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.chk_ff:
// --- 0xFF /0 (inc), /1 (dec), /2 (call r/m64), /4 (jmp r/m64) ---
    and w14, w8, #0xff
    cmp w14, #255
    b.ne disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1
    str w8, [x28, #4]
    mov w3, w8
    lsr w3, w3, #3
    and w3, w3, #0x7
    cbz w3, disasm_x64_one.ff_inc
    cmp w3, #1
    b.eq disasm_x64_one.ff_dec
    cmp w3, #2
    b.eq disasm_x64_one.ff_call
    cmp w3, #4
    b.eq disasm_x64_one.ff_jmp
    b disasm_x64_one.unknown
disasm_x64_one.ff_inc:
    mov x0, x20
    adrp x1, da_s_inc
    add x1, x1, :lo12:da_s_inc
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish
disasm_x64_one.ff_dec:
    mov x0, x20
    adrp x1, da_s_dec
    add x1, x1, :lo12:da_s_dec
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish
disasm_x64_one.ff_call:
    mov x0, x20
    adrp x1, da_s_call
    add x1, x1, :lo12:da_s_call
    mov w3, #5
    call da_puts
    b disasm_x64_one.ff_rm64
disasm_x64_one.ff_jmp:
    mov x0, x20
    adrp x1, da_s_jmp
    add x1, x1, :lo12:da_s_jmp
    mov w3, #4
    call da_puts
disasm_x64_one.ff_rm64:
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    orr w2, w2, #0x8    // call/jmp r/m64 is always 64-bit
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

// ========================================================================
// 0x0F Two-Byte Escape (No 66/F2/F3 prefix; optional REX in [rsp+28])
// ========================================================================
disasm_x64_one.esc_0f:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x19, x19, #1
    str w8, [x28, #32]    // op2

// 0x0F 0x80..0x8F rel32: jcc rel32
    and w14, w8, #0xff
    cmp w14, #128
    b.lo disasm_x64_one.esc_0f_cmov
    and w14, w8, #0xff
    cmp w14, #143
    b.hi disasm_x64_one.esc_0f_setcc
    add x3, x19, #4
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrsw x1, [x21, x19]
    add x19, x19, #4
    str x1, [x28, #8]
    mov w14, #106
    strb w14, [x20]
    add x20, x20, #1
    ldr w8, [x28, #32]
    and w8, w8, #0xf
    adrp x3, da_cc_len
    add x3, x3, :lo12:da_cc_len
    ldrb w3, [x3, x8]
    adrp x1, da_cc_tab
    add x1, x1, :lo12:da_cc_tab
    add x1, x1, x8, lsl #1
    mov x0, x20
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr x1, [x28, #8]
    mov w2, #1
    call da_put_shex
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.esc_0f_cmov:
// 0x0F 0x40..0x4F /r: cmovcc r, r/m
    and w14, w8, #0xff
    cmp w14, #64
    b.lo disasm_x64_one.esc_0f_sse_np
    and w14, w8, #0xff
    cmp w14, #79
    b.hi disasm_x64_one.esc_0f_sse_np
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    mov x0, x20
    adrp x1, da_s_cmov
    add x1, x1, :lo12:da_s_cmov
    mov w3, #4
    call da_puts
    mov x0, x8
    ldr w8, [x28, #32]
    and w8, w8, #0xf
    adrp x3, da_cc_len
    add x3, x3, :lo12:da_cc_len
    ldrb w3, [x3, x8]
    adrp x1, da_cc_tab
    add x1, x1, :lo12:da_cc_tab
    add x1, x1, x8, lsl #1
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.esc_0f_sse_np:
// Unprefixed 0F SSE ops: ucomiss(2E), comiss(2F), xorps(57), andps(54), movaps(28/29)
    and w14, w8, #0xff
    cmp w14, #46
    b.eq disasm_x64_one.np_ucomiss
    and w14, w8, #0xff
    cmp w14, #47
    b.eq disasm_x64_one.np_comiss
    and w14, w8, #0xff
    cmp w14, #87
    b.eq disasm_x64_one.np_xorps
    and w14, w8, #0xff
    cmp w14, #84
    b.eq disasm_x64_one.np_andps
    and w14, w8, #0xff
    cmp w14, #40
    b.eq disasm_x64_one.np_movaps_ld
    and w14, w8, #0xff
    cmp w14, #41
    b.eq disasm_x64_one.np_movaps_st
    b disasm_x64_one.unknown
disasm_x64_one.np_ucomiss:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_ucomiss
    add x1, x1, :lo12:da_s_ucomiss
    mov w3, #8
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.np_comiss:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_comiss
    add x1, x1, :lo12:da_s_comiss
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.np_xorps:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_xorps
    add x1, x1, :lo12:da_s_xorps
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.np_andps:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_andps
    add x1, x1, :lo12:da_s_andps
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.np_movaps_ld:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_movaps
    add x1, x1, :lo12:da_s_movaps
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.np_movaps_st:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    adrp x1, da_s_movaps
    add x1, x1, :lo12:da_s_movaps
    mov w3, #7
    b disasm_x64_one.sse_fmt_rm_xmm

disasm_x64_one.esc_0f_setcc:
// 0x0F 0x90..0x9F /r (reg): setcc r8
    and w14, w8, #0xff
    cmp w14, #144
    b.lo disasm_x64_one.unknown
    and w14, w8, #0xff
    cmp w14, #159
    b.hi disasm_x64_one.esc_0f_imul
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    mov w2, w3
    and w2, w2, #0xc0
    cmp w2, #192
    b.ne disasm_x64_one.unknown
    add x19, x19, #1
    str w3, [x28, #4]
    mov x0, x20
    adrp x1, da_s_set
    add x1, x1, :lo12:da_s_set
    mov w3, #3
    call da_puts
    mov x0, x8
    ldr w8, [x28, #32]
    and w8, w8, #0xf
    adrp x3, da_cc_len
    add x3, x3, :lo12:da_cc_len
    ldrb w3, [x3, x8]
    adrp x1, da_cc_tab
    add x1, x1, :lo12:da_cc_tab
    add x1, x1, x8, lsl #1
    call da_puts
    mov w14, #32
    strb w14, [x8]
    add x0, x8, #1
    ldr w1, [x28, #4]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    call da_put_reg8
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.esc_0f_imul:
// 0x0F 0xAF /r: imul r, r/m
    and w14, w8, #0xff
    cmp w14, #175
    b.ne disasm_x64_one.esc_0f_movzx
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    add x19, x19, #1
    str w3, [x28, #4]
    mov x0, x20
    adrp x1, da_s_imul
    add x1, x1, :lo12:da_s_imul
    mov w3, #5
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.esc_0f_movzx:
// 0x0F 0xB6 /r (reg): movzx r, r8
    and w14, w8, #0xff
    cmp w14, #182
    b.eq disasm_x64_one.do_mvzx
    and w14, w8, #0xff
    cmp w14, #190
    b.ne disasm_x64_one.unknown
    adrp x1, da_s_movsx
    add x1, x1, :lo12:da_s_movsx
    b disasm_x64_one.do_mvx_go
disasm_x64_one.do_mvzx:
    adrp x1, da_s_movzx
    add x1, x1, :lo12:da_s_movzx
disasm_x64_one.do_mvx_go:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w3, [x21, x19]
    mov w2, w3
    and w2, w2, #0xc0
    cmp w2, #192
    b.ne disasm_x64_one.unknown
    add x19, x19, #1
    str w3, [x28, #4]
    mov x0, x20
    mov w3, #6
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    call da_put_reg8
    mov x20, x8
    b disasm_x64_one.finish

// ========================================================================
// SSE / SSE2 Prefixed Instructions: {F2, F3, 66} [REX] 0F <op2> <modrm>
// ========================================================================
disasm_x64_one.sse_0f:
    add x3, x19, #2
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrb w8, [x21, x19]
    add x16, x21, x19
    ldrb w2, [x16, #1]
    add x19, x19, #2
    str w8, [x28, #32]    // op2
    str w2, [x28, #4]    // modrm

    ldr w3, [x28, #24]    // pfx
    cmp w3, #242
    b.eq disasm_x64_one.sse_f2
    cmp w3, #243
    b.eq disasm_x64_one.sse_f3
    cmp w3, #102
    b.eq disasm_x64_one.sse_66
    b disasm_x64_one.unknown

disasm_x64_one.sse_f2:
    and w14, w8, #0xff
    cmp w14, #16
    b.eq disasm_x64_one.f2_movsd_ld
    and w14, w8, #0xff
    cmp w14, #17
    b.eq disasm_x64_one.f2_movsd_st
    and w14, w8, #0xff
    cmp w14, #81
    b.eq disasm_x64_one.f2_sqrtsd
    and w14, w8, #0xff
    cmp w14, #88
    b.eq disasm_x64_one.f2_addsd
    and w14, w8, #0xff
    cmp w14, #89
    b.eq disasm_x64_one.f2_mulsd
    and w14, w8, #0xff
    cmp w14, #90
    b.eq disasm_x64_one.f2_cvtsd2ss
    and w14, w8, #0xff
    cmp w14, #92
    b.eq disasm_x64_one.f2_subsd
    and w14, w8, #0xff
    cmp w14, #93
    b.eq disasm_x64_one.f2_minsd
    and w14, w8, #0xff
    cmp w14, #94
    b.eq disasm_x64_one.f2_divsd
    and w14, w8, #0xff
    cmp w14, #95
    b.eq disasm_x64_one.f2_maxsd
    and w14, w8, #0xff
    cmp w14, #42
    b.eq disasm_x64_one.f2_cvtsi2sd
    and w14, w8, #0xff
    cmp w14, #44
    b.eq disasm_x64_one.f2_cvttsd2si
    and w14, w8, #0xff
    cmp w14, #45
    b.eq disasm_x64_one.f2_cvtsd2si
    b disasm_x64_one.unknown
disasm_x64_one.f2_movsd_ld:
    adrp x1, da_s_movsd
    add x1, x1, :lo12:da_s_movsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_movsd_st:
    adrp x1, da_s_movsd
    add x1, x1, :lo12:da_s_movsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_rm_xmm
disasm_x64_one.f2_sqrtsd:
    adrp x1, da_s_sqrtsd
    add x1, x1, :lo12:da_s_sqrtsd
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_addsd:
    adrp x1, da_s_addsd
    add x1, x1, :lo12:da_s_addsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_mulsd:
    adrp x1, da_s_mulsd
    add x1, x1, :lo12:da_s_mulsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_cvtsd2ss:
    adrp x1, da_s_cvtsd2ss
    add x1, x1, :lo12:da_s_cvtsd2ss
    mov w3, #9
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_subsd:
    adrp x1, da_s_subsd
    add x1, x1, :lo12:da_s_subsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_minsd:
    adrp x1, da_s_minsd
    add x1, x1, :lo12:da_s_minsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_divsd:
    adrp x1, da_s_divsd
    add x1, x1, :lo12:da_s_divsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_maxsd:
    adrp x1, da_s_maxsd
    add x1, x1, :lo12:da_s_maxsd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f2_cvtsi2sd:
    adrp x1, da_s_cvtsi2sd
    add x1, x1, :lo12:da_s_cvtsi2sd
    mov w3, #9
    b disasm_x64_one.sse_fmt_xmm_gpr
disasm_x64_one.f2_cvttsd2si:
    adrp x1, da_s_cvttsd2si
    add x1, x1, :lo12:da_s_cvttsd2si
    mov w3, #10
    b disasm_x64_one.sse_fmt_gpr_xmm
disasm_x64_one.f2_cvtsd2si:
    adrp x1, da_s_cvtsd2si
    add x1, x1, :lo12:da_s_cvtsd2si
    mov w3, #9
    b disasm_x64_one.sse_fmt_gpr_xmm

disasm_x64_one.sse_f3:
    and w14, w8, #0xff
    cmp w14, #16
    b.eq disasm_x64_one.f3_movss_ld
    and w14, w8, #0xff
    cmp w14, #17
    b.eq disasm_x64_one.f3_movss_st
    and w14, w8, #0xff
    cmp w14, #81
    b.eq disasm_x64_one.f3_sqrtss
    and w14, w8, #0xff
    cmp w14, #88
    b.eq disasm_x64_one.f3_addss
    and w14, w8, #0xff
    cmp w14, #89
    b.eq disasm_x64_one.f3_mulss
    and w14, w8, #0xff
    cmp w14, #90
    b.eq disasm_x64_one.f3_cvtss2sd
    and w14, w8, #0xff
    cmp w14, #92
    b.eq disasm_x64_one.f3_subss
    and w14, w8, #0xff
    cmp w14, #93
    b.eq disasm_x64_one.f3_minss
    and w14, w8, #0xff
    cmp w14, #94
    b.eq disasm_x64_one.f3_divss
    and w14, w8, #0xff
    cmp w14, #95
    b.eq disasm_x64_one.f3_maxss
    and w14, w8, #0xff
    cmp w14, #42
    b.eq disasm_x64_one.f3_cvtsi2ss
    and w14, w8, #0xff
    cmp w14, #44
    b.eq disasm_x64_one.f3_cvttss2si
    and w14, w8, #0xff
    cmp w14, #45
    b.eq disasm_x64_one.f3_cvtss2si
    b disasm_x64_one.unknown
disasm_x64_one.f3_movss_ld:
    adrp x1, da_s_movss
    add x1, x1, :lo12:da_s_movss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_movss_st:
    adrp x1, da_s_movss
    add x1, x1, :lo12:da_s_movss
    mov w3, #6
    b disasm_x64_one.sse_fmt_rm_xmm
disasm_x64_one.f3_sqrtss:
    adrp x1, da_s_sqrtss
    add x1, x1, :lo12:da_s_sqrtss
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_addss:
    adrp x1, da_s_addss
    add x1, x1, :lo12:da_s_addss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_mulss:
    adrp x1, da_s_mulss
    add x1, x1, :lo12:da_s_mulss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_cvtss2sd:
    adrp x1, da_s_cvtss2sd
    add x1, x1, :lo12:da_s_cvtss2sd
    mov w3, #9
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_subss:
    adrp x1, da_s_subss
    add x1, x1, :lo12:da_s_subss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_minss:
    adrp x1, da_s_minss
    add x1, x1, :lo12:da_s_minss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_divss:
    adrp x1, da_s_divss
    add x1, x1, :lo12:da_s_divss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_maxss:
    adrp x1, da_s_maxss
    add x1, x1, :lo12:da_s_maxss
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.f3_cvtsi2ss:
    adrp x1, da_s_cvtsi2ss
    add x1, x1, :lo12:da_s_cvtsi2ss
    mov w3, #9
    b disasm_x64_one.sse_fmt_xmm_gpr
disasm_x64_one.f3_cvttss2si:
    adrp x1, da_s_cvttss2si
    add x1, x1, :lo12:da_s_cvttss2si
    mov w3, #10
    b disasm_x64_one.sse_fmt_gpr_xmm
disasm_x64_one.f3_cvtss2si:
    adrp x1, da_s_cvtss2si
    add x1, x1, :lo12:da_s_cvtss2si
    mov w3, #9
    b disasm_x64_one.sse_fmt_gpr_xmm

disasm_x64_one.sse_66:
    and w14, w8, #0xff
    cmp w14, #46
    b.eq disasm_x64_one.s66_ucomisd
    and w14, w8, #0xff
    cmp w14, #47
    b.eq disasm_x64_one.s66_comisd
    and w14, w8, #0xff
    cmp w14, #84
    b.eq disasm_x64_one.s66_andpd
    and w14, w8, #0xff
    cmp w14, #87
    b.eq disasm_x64_one.s66_xorpd
    and w14, w8, #0xff
    cmp w14, #239
    b.eq disasm_x64_one.s66_pxor
    and w14, w8, #0xff
    cmp w14, #40
    b.eq disasm_x64_one.s66_movapd_ld
    and w14, w8, #0xff
    cmp w14, #41
    b.eq disasm_x64_one.s66_movapd_st
    and w14, w8, #0xff
    cmp w14, #111
    b.eq disasm_x64_one.s66_movdqa_ld
    and w14, w8, #0xff
    cmp w14, #127
    b.eq disasm_x64_one.s66_movdqa_st
    and w14, w8, #0xff
    cmp w14, #110
    b.eq disasm_x64_one.s66_movdq_ld
    and w14, w8, #0xff
    cmp w14, #126
    b.eq disasm_x64_one.s66_movdq_st
    b disasm_x64_one.unknown
disasm_x64_one.s66_ucomisd:
    adrp x1, da_s_ucomisd
    add x1, x1, :lo12:da_s_ucomisd
    mov w3, #8
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_comisd:
    adrp x1, da_s_comisd
    add x1, x1, :lo12:da_s_comisd
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_andpd:
    adrp x1, da_s_andpd
    add x1, x1, :lo12:da_s_andpd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_xorpd:
    adrp x1, da_s_xorpd
    add x1, x1, :lo12:da_s_xorpd
    mov w3, #6
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_pxor:
    adrp x1, da_s_pxor
    add x1, x1, :lo12:da_s_pxor
    mov w3, #5
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_movapd_ld:
    adrp x1, da_s_movapd
    add x1, x1, :lo12:da_s_movapd
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_movapd_st:
    adrp x1, da_s_movapd
    add x1, x1, :lo12:da_s_movapd
    mov w3, #7
    b disasm_x64_one.sse_fmt_rm_xmm
disasm_x64_one.s66_movdqa_ld:
    adrp x1, da_s_movdqa
    add x1, x1, :lo12:da_s_movdqa
    mov w3, #7
    b disasm_x64_one.sse_fmt_xmm_rm
disasm_x64_one.s66_movdqa_st:
    adrp x1, da_s_movdqa
    add x1, x1, :lo12:da_s_movdqa
    mov w3, #7
    b disasm_x64_one.sse_fmt_rm_xmm
disasm_x64_one.s66_movdq_ld:
    adrp x1, da_s_movd
    add x1, x1, :lo12:da_s_movd
    ldr w14, [x28, #28]
    tst w14, #0x8
    b.eq disasm_x64_one.s66_mdq_l1
    adrp x1, da_s_movq
    add x1, x1, :lo12:da_s_movq
disasm_x64_one.s66_mdq_l1:
    mov w3, #5
    b disasm_x64_one.sse_fmt_xmm_gpr
disasm_x64_one.s66_movdq_st:
    adrp x1, da_s_movd
    add x1, x1, :lo12:da_s_movd
    ldr w14, [x28, #28]
    tst w14, #0x8
    b.eq disasm_x64_one.s66_mdq_s1
    adrp x1, da_s_movq
    add x1, x1, :lo12:da_s_movq
disasm_x64_one.s66_mdq_s1:
    mov w3, #5
    b disasm_x64_one.sse_fmt_gprrm_xmm

// --- Shared SSE2 operand formatters (rsi=mnem, ecx=len, [rsp+4]=modrm, [rsp+28]=rex) ---
disasm_x64_one.sse_fmt_xmm_rm:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    call da_put_xmm
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_xmm
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.sse_fmt_rm_xmm:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_xmm
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    call da_put_xmm
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.sse_fmt_xmm_gpr:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    call da_put_xmm
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.sse_fmt_gpr_xmm:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    mov w3, w2
    and w3, w3, #0x4
    lsl w3, w3, #1
    orr w1, w1, w3
    call da_put_gpr
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_xmm
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.sse_fmt_gprrm_xmm:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    call disasm_x64_one.emit_rm_gpr
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    call da_put_xmm
    mov x20, x8
    b disasm_x64_one.finish

// --- Internal ModRM r/m emitters (rdi=out, esi=modrm, edx=rex; uses r12/rbx/r14) ---
disasm_x64_one.emit_rm_gpr:
    mov w3, w1
    lsr w3, w3, #6
    and w3, w3, #0x3
    cmp w3, #3
    b.ne disasm_x64_one.emit_rm_mem
    and w1, w1, #0x7
    mov w3, w2
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    b da_put_gpr

disasm_x64_one.emit_rm_xmm:
    mov w3, #0
disasm_x64_one.emit_rm_vec:
    mov w4, w3    // save is_ymm (0=xmm, 1=ymm)
    mov w3, w1
    lsr w3, w3, #6
    and w3, w3, #0x3
    cmp w3, #3
    b.ne disasm_x64_one.emit_rm_mem
    and w1, w1, #0x7
    mov w3, w2
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    mov w2, w4
    b da_put_vec

// ========================================================================
// VEX 2-byte (0xC5) & 3-byte (0xC4) AVX2 / FMA Decoder
// Normalized state:
//   [rsp + 28] = rex (bit3=W, bit2=!R, bit1=!X, bit0=!B)
//   [rsp + 8]  = vex_v (0..15)
//   [rsp + 12] = vex_L (0=xmm, 1=ymm)
//   [rsp + 16] = vex_m (1=0F, 2=0F38, 3=0F3A)
//   [rsp + 20] = vex_pp (0=none, 1=66, 2=F3, 3=F2)
//   [rsp + 32] = vex_op
// ========================================================================
disasm_x64_one.vex2:
    add x3, x19, #2
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrb w8, [x21, x19]    // b1 = R vvvv L pp
    add x16, x21, x19    // op
    ldrb w2, [x16, #1]
    add x19, x19, #2
    str w2, [x28, #32]
    mov w14, #1    // mmmmm = 1 (0F)
    str w14, [x28, #16]
// rex = ((!R) << 2)
    mov w3, #0
    tst w8, #0x80
    b.ne disasm_x64_one.v2_r_ok
    orr w3, w3, #0x4
disasm_x64_one.v2_r_ok:
    str w3, [x28, #28]
    mov w3, w8
    lsr w3, w3, #3
    mvn w3, w3
    and w3, w3, #0xf
    str w3, [x28, #8]    // vvvv
    mov w3, w8
    lsr w3, w3, #2
    and w3, w3, #0x1
    str w3, [x28, #12]    // L
    and w8, w8, #0x3
    str w8, [x28, #20]    // pp
    b disasm_x64_one.vex_dispatch

disasm_x64_one.vex3:
    add x3, x19, #3
    cmp x3, x23
    b.hi disasm_x64_one.unknown
    ldrb w8, [x21, x19]    // b1 = R X B mmmmm
    add x16, x21, x19    // b2 = W vvvv L pp
    ldrb w2, [x16, #1]
    add x16, x21, x19    // op
    ldrb w3, [x16, #2]
    add x19, x19, #3
    str w3, [x28, #32]
    mov w3, w8
    and w3, w3, #0x1f
    str w3, [x28, #16]    // mmmmm
// Build normalized rex: bit3=W, bit2=!R, bit1=!X, bit0=!B
    mov w4, #0
    tst w8, #0x80
    b.ne disasm_x64_one.v3_r
    orr w4, w4, #0x4
disasm_x64_one.v3_r:
    tst w8, #0x40
    b.ne disasm_x64_one.v3_x
    orr w4, w4, #0x2
disasm_x64_one.v3_x:
    tst w8, #0x20
    b.ne disasm_x64_one.v3_b
    orr w4, w4, #0x1
disasm_x64_one.v3_b:
    tst w2, #0x80
    b.eq disasm_x64_one.v3_w
    orr w4, w4, #0x8
disasm_x64_one.v3_w:
    str w4, [x28, #28]
    mov w3, w2
    lsr w3, w3, #3
    mvn w3, w3
    and w3, w3, #0xf
    str w3, [x28, #8]    // vvvv
    mov w3, w2
    lsr w3, w3, #2
    and w3, w3, #0x1
    str w3, [x28, #12]    // L
    and w2, w2, #0x3
    str w2, [x28, #20]    // pp

disasm_x64_one.vex_dispatch:
    ldr w8, [x28, #32]    // op
    ldr w3, [x28, #16]    // mmmmm
    ldr w2, [x28, #20]    // pp

    cmp w3, #1
    b.eq disasm_x64_one.vex_m1
    cmp w3, #2
    b.eq disasm_x64_one.vex_m2
    cmp w3, #3
    b.eq disasm_x64_one.vex_m3
    b disasm_x64_one.unknown

disasm_x64_one.vex_m1:
// Map 0F, pp == 0 (packed single-precision AVX + vzeroupper)
    cbnz w2, disasm_x64_one.unknown
    and w14, w8, #0xff
    cmp w14, #119
    b.ne disasm_x64_one.vm1_modrm
// vzeroupper (L=0) / vzeroall (L=1) — NO ModRM!
    adrp x1, da_s_vzeroupper
    add x1, x1, :lo12:da_s_vzeroupper
    mov w3, #10
    ldr w14, [x28, #12]
    cbz w14, disasm_x64_one.vzu_put
    adrp x1, da_s_vzeroall
    add x1, x1, :lo12:da_s_vzeroall
    mov w3, #8
disasm_x64_one.vzu_put:
    mov x0, x20
    call da_puts
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.vm1_modrm:
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]    // modrm

    and w14, w8, #0xff
    cmp w14, #16
    b.eq disasm_x64_one.vx_vmovups_ld
    and w14, w8, #0xff
    cmp w14, #17
    b.eq disasm_x64_one.vx_vmovups_st
    and w14, w8, #0xff
    cmp w14, #40
    b.eq disasm_x64_one.vx_vmovaps_ld
    and w14, w8, #0xff
    cmp w14, #41
    b.eq disasm_x64_one.vx_vmovaps_st
    and w14, w8, #0xff
    cmp w14, #81
    b.eq disasm_x64_one.vx_vsqrtps
    and w14, w8, #0xff
    cmp w14, #84
    b.eq disasm_x64_one.vx_vandps
    and w14, w8, #0xff
    cmp w14, #86
    b.eq disasm_x64_one.vx_vorps
    and w14, w8, #0xff
    cmp w14, #87
    b.eq disasm_x64_one.vx_vxorps
    and w14, w8, #0xff
    cmp w14, #88
    b.eq disasm_x64_one.vx_vaddps
    and w14, w8, #0xff
    cmp w14, #89
    b.eq disasm_x64_one.vx_vmulps
    and w14, w8, #0xff
    cmp w14, #92
    b.eq disasm_x64_one.vx_vsubps
    and w14, w8, #0xff
    cmp w14, #93
    b.eq disasm_x64_one.vx_vminps
    and w14, w8, #0xff
    cmp w14, #94
    b.eq disasm_x64_one.vx_vdivps
    and w14, w8, #0xff
    cmp w14, #95
    b.eq disasm_x64_one.vx_vmaxps
    and w14, w8, #0xff
    cmp w14, #194
    b.eq disasm_x64_one.vx_vcmpps
    b disasm_x64_one.unknown

disasm_x64_one.vx_vmovups_ld:
    adrp x1, da_s_vmovups
    add x1, x1, :lo12:da_s_vmovups
    mov w3, #8
    b disasm_x64_one.vex_fmt_2op
disasm_x64_one.vx_vmovups_st:
    adrp x1, da_s_vmovups
    add x1, x1, :lo12:da_s_vmovups
    mov w3, #8
    b disasm_x64_one.vex_fmt_2op_st
disasm_x64_one.vx_vmovaps_ld:
    adrp x1, da_s_vmovaps
    add x1, x1, :lo12:da_s_vmovaps
    mov w3, #8
    b disasm_x64_one.vex_fmt_2op
disasm_x64_one.vx_vmovaps_st:
    adrp x1, da_s_vmovaps
    add x1, x1, :lo12:da_s_vmovaps
    mov w3, #8
    b disasm_x64_one.vex_fmt_2op_st
disasm_x64_one.vx_vsqrtps:
    adrp x1, da_s_vsqrtps
    add x1, x1, :lo12:da_s_vsqrtps
    mov w3, #8
    b disasm_x64_one.vex_fmt_2op
disasm_x64_one.vx_vandps:
    adrp x1, da_s_vandps
    add x1, x1, :lo12:da_s_vandps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vorps:
    adrp x1, da_s_vorps
    add x1, x1, :lo12:da_s_vorps
    mov w3, #6
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vxorps:
    adrp x1, da_s_vxorps
    add x1, x1, :lo12:da_s_vxorps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vaddps:
    adrp x1, da_s_vaddps
    add x1, x1, :lo12:da_s_vaddps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vmulps:
    adrp x1, da_s_vmulps
    add x1, x1, :lo12:da_s_vmulps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vsubps:
    adrp x1, da_s_vsubps
    add x1, x1, :lo12:da_s_vsubps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vminps:
    adrp x1, da_s_vminps
    add x1, x1, :lo12:da_s_vminps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vdivps:
    adrp x1, da_s_vdivps
    add x1, x1, :lo12:da_s_vdivps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vmaxps:
    adrp x1, da_s_vmaxps
    add x1, x1, :lo12:da_s_vmaxps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vcmpps:
    adrp x1, da_s_vcmpps
    add x1, x1, :lo12:da_s_vcmpps
    mov w3, #7
    b disasm_x64_one.vex_fmt_3op_i8

disasm_x64_one.vex_m2:
// Map 0F38, pp == 1 (66): FMA3 & vbroadcastss
    cmp w2, #1
    b.ne disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]    // modrm

    and w14, w8, #0xff
    cmp w14, #24
    b.eq disasm_x64_one.vx_vbroadcastss
    ldr w14, [x28, #28]    // W=0 for single-precision ps
    tst w14, #0x8
    b.ne disasm_x64_one.unknown
    and w14, w8, #0xff
    cmp w14, #184
    b.eq disasm_x64_one.vx_vfmadd231ps
    and w14, w8, #0xff
    cmp w14, #152
    b.eq disasm_x64_one.vx_vfmadd132ps
    and w14, w8, #0xff
    cmp w14, #168
    b.eq disasm_x64_one.vx_vfmadd213ps
    and w14, w8, #0xff
    cmp w14, #186
    b.eq disasm_x64_one.vx_vfmsub231ps
    b disasm_x64_one.unknown

disasm_x64_one.vx_vbroadcastss:
    adrp x1, da_s_vbroadcastss
    add x1, x1, :lo12:da_s_vbroadcastss
    mov w3, #13
    b disasm_x64_one.vex_fmt_bcast
disasm_x64_one.vx_vfmadd231ps:
    adrp x1, da_s_vfmadd231ps
    add x1, x1, :lo12:da_s_vfmadd231ps
    mov w3, #12
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vfmadd132ps:
    adrp x1, da_s_vfmadd132ps
    add x1, x1, :lo12:da_s_vfmadd132ps
    mov w3, #12
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vfmadd213ps:
    adrp x1, da_s_vfmadd213ps
    add x1, x1, :lo12:da_s_vfmadd213ps
    mov w3, #12
    b disasm_x64_one.vex_fmt_3op
disasm_x64_one.vx_vfmsub231ps:
    adrp x1, da_s_vfmsub231ps
    add x1, x1, :lo12:da_s_vfmsub231ps
    mov w3, #12
    b disasm_x64_one.vex_fmt_3op

disasm_x64_one.vex_m3:
// Map 0F3A, pp == 1 (66): vblendvps
    cmp w2, #1
    b.ne disasm_x64_one.unknown
    and w14, w8, #0xff
    cmp w14, #74
    b.ne disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w2, [x21, x19]
    add x19, x19, #1
    str w2, [x28, #4]    // modrm
    adrp x1, da_s_vblendvps
    add x1, x1, :lo12:da_s_vblendvps
    mov w3, #10
    b disasm_x64_one.vex_fmt_4op_reg

// --- Shared VEX operand formatters ---
// 2-op: mnem reg, r/m
disasm_x64_one.vex_fmt_2op:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]    // is_ymm
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    ldr w3, [x28, #12]
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

// 2-op store: mnem r/m, reg
disasm_x64_one.vex_fmt_2op_st:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    ldr w3, [x28, #12]
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]
    call da_put_vec
    mov x20, x8
    b disasm_x64_one.finish

// vbroadcastss: mnem ymm/xmm, xmm/m32
disasm_x64_one.vex_fmt_bcast:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    mov w3, #0    // source reg is xmm
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

// 3-op: mnem reg, vvvv, r/m
disasm_x64_one.vex_fmt_3op:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #8]    // vvvv
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    ldr w3, [x28, #12]
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    mov x20, x8
    b disasm_x64_one.finish

// 3-op + imm8: mnem reg, vvvv, r/m, imm8 (vcmpps)
disasm_x64_one.vex_fmt_3op_i8:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #8]
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    ldr w3, [x28, #12]
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w4, [x21, x19]
    add x19, x19, #1
    str x4, [x28, #-8]!
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    ldr x1, [x28], #8
    mov x0, x8
    mov w2, #1
    call da_put_hex
    mov x20, x8
    b disasm_x64_one.finish

// 4-op reg (vblendvps): mnem reg, vvvv, r/m, imm4_reg
disasm_x64_one.vex_fmt_4op_reg:
    mov x0, x20
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    lsr w1, w1, #3
    and w1, w1, #0x7
    ldr w2, [x28, #28]
    and w2, w2, #0x4
    lsl w2, w2, #1
    orr w1, w1, w2
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #8]
    ldr w2, [x28, #12]
    call da_put_vec
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    mov x0, x8
    ldr w1, [x28, #4]
    ldr w2, [x28, #28]
    ldr w3, [x28, #12]
    call disasm_x64_one.emit_rm_vec
    cbz x8, disasm_x64_one.unknown
    cmp x19, x23
    b.hs disasm_x64_one.unknown
    ldrb w4, [x21, x19]
    add x19, x19, #1
    lsr w4, w4, #4
    and w4, w4, #0xf
    str x4, [x28, #-8]!
    mov x0, x8
    adrp x1, da_s_comma_sp
    add x1, x1, :lo12:da_s_comma_sp
    mov w3, #2
    call da_puts
    ldr x1, [x28], #8
    mov x0, x8
    ldr w2, [x28, #12]
    call da_put_vec
    mov x20, x8
    b disasm_x64_one.finish

disasm_x64_one.emit_rm_mem:
// ecx = mod (0..2), esi = modrm, edx = rex
    stp x9, x5, [x28, #-16]!
    str x10, [x28, #-8]!    // 3 pushes + ret = 32B (16B aligned)
    mov w5, w3    // mod
    mov w9, w1
    and w9, w9, #0x7    // rm (0..7)
    mov w10, w2    // rex

    cmp w9, #4
    b.eq disasm_x64_one.rm_sib

// Non-SIB addressing
    cbnz w5, disasm_x64_one.rm_nonsib_disp
    cmp w9, #5
    b.eq disasm_x64_one.rm_rip_rel
    mov w14, #91
    strb w14, [x0]
    add x0, x0, #1
    mov w1, w9
    mov w3, w10
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    call da_put_reg64
    mov w14, #93
    strb w14, [x8]
    add x8, x8, #1
    b disasm_x64_one.rm_ret

disasm_x64_one.rm_rip_rel:
    add x8, x19, #4
    cmp x8, x23
    b.hi disasm_x64_one.rm_bad
    ldrsw x5, [x21, x19]
    add x19, x19, #4
    mov w14, #91
    strb w14, [x0]
    add x0, x0, #1
    adrp x1, da_s_rip
    add x1, x1, :lo12:da_s_rip
    mov w3, #3
    call da_puts
    cbz x5, disasm_x64_one.rm_close
    mov x0, x8
    mov x1, x5
    mov w2, #1
    call da_put_shex
    b disasm_x64_one.rm_close

disasm_x64_one.rm_nonsib_disp:
    cmp w5, #1
    b.ne disasm_x64_one.rm_d32
    cmp x19, x23
    b.hs disasm_x64_one.rm_bad
    ldrsb x5, [x21, x19]
    add x19, x19, #1
    b disasm_x64_one.rm_emit_base
disasm_x64_one.rm_d32:
    add x8, x19, #4
    cmp x8, x23
    b.hi disasm_x64_one.rm_bad
    ldrsw x5, [x21, x19]
    add x19, x19, #4
disasm_x64_one.rm_emit_base:
    mov w14, #91
    strb w14, [x0]
    add x0, x0, #1
    mov w1, w9
    mov w3, w10
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    call da_put_reg64
    cbz x5, disasm_x64_one.rm_close
    mov x0, x8
    mov x1, x5
    mov w2, #1
    call da_put_shex
    b disasm_x64_one.rm_close

disasm_x64_one.rm_sib:
    cmp x19, x23
    b.hs disasm_x64_one.rm_bad
    ldrb w9, [x21, x19]    // r10d = sib
    add x19, x19, #1
// mod==0 && base==5 (disp32 without base) -> fallback cleanly
    mov w8, w9
    and w8, w8, #0x7
    cbnz w5, disasm_x64_one.sib_disp
    cmp w8, #5
    b.eq disasm_x64_one.rm_bad
    mov w4, #0    // disp = 0
    b disasm_x64_one.sib_emit
disasm_x64_one.sib_disp:
    cmp w5, #1
    b.ne disasm_x64_one.sib_d32
    cmp x19, x23
    b.hs disasm_x64_one.rm_bad
    ldrsb x4, [x21, x19]
    add x19, x19, #1
    b disasm_x64_one.sib_emit
disasm_x64_one.sib_d32:
    add x8, x19, #4
    cmp x8, x23
    b.hi disasm_x64_one.rm_bad
    ldrsw x4, [x21, x19]
    add x19, x19, #4
disasm_x64_one.sib_emit:
// Save disp in r9 (r9 was mod, no longer needed!)
    mov x5, x4
    mov w14, #91
    strb w14, [x0]
    add x0, x0, #1
// Base register = (sib & 7) | ((rex & 1) << 3)
    mov w1, w9
    and w1, w1, #0x7
    mov w3, w10
    and w3, w3, #0x1
    lsl w3, w3, #3
    orr w1, w1, w3
    call da_put_reg64
// Index register = ((sib >> 3) & 7) | ((rex & 2) << 2); index==4 means no index
    mov w1, w9
    lsr w1, w1, #3
    and w1, w1, #0x7
    mov w3, w10
    and w3, w3, #0x2
    lsl w3, w3, #2
    orr w1, w1, w3
    cmp w1, #4
    b.eq disasm_x64_one.sib_chk_disp
    mov w14, #43
    strb w14, [x8]
    add x0, x8, #1
    call da_put_reg64
    mov w3, w9
    lsr w3, w3, #6
    cbz w3, disasm_x64_one.sib_chk_disp
    mov w14, #42
    strb w14, [x8]
    mov w14, #50
    bfi x2, x14, #0, #8
    cmp w3, #1
    b.eq disasm_x64_one.sib_sc
    mov w14, #52
    bfi x2, x14, #0, #8
    cmp w3, #2
    b.eq disasm_x64_one.sib_sc
    mov w14, #56
    bfi x2, x14, #0, #8
disasm_x64_one.sib_sc:
    strb w2, [x8, #1]
    add x8, x8, #2
disasm_x64_one.sib_chk_disp:
    cbz x5, disasm_x64_one.rm_close
    mov x0, x8
    mov x1, x5
    mov w2, #1
    call da_put_shex
disasm_x64_one.rm_close:
    mov w14, #93
    strb w14, [x8]
    add x8, x8, #1
disasm_x64_one.rm_ret:
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    return
disasm_x64_one.rm_bad:
    mov w8, #0
    ldp x10, x9, [x28], #16
    ldr x5, [x28], #8
    return

disasm_x64_one.unknown:
// Fallback: "db 0xXX" and consume exactly 1 byte
    mov x0, x24
    adrp x1, da_s_db
    add x1, x1, :lo12:da_s_db
    mov w3, #5
    call da_puts
    ldrb w0, [x21, x22]
    mov x1, x8
    mov w2, #2
    call u64_to_hex
    add x20, x24, #7
    add x19, x22, #1

disasm_x64_one.finish:
    strb wzr, [x20]
    mov x8, x19
    sub x8, x8, x22
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// devtools_set_wgsl_jit_cb(rdi=count_fn, rsi=entry_fn)
// Registers optional WebGPU WGSL AVX2 JIT inspection callbacks without circular deps.
// ============================================================================
devtools_set_wgsl_jit_cb:
    adrp x16, g_wgsl_count_fn
    str x0, [x16, :lo12:g_wgsl_count_fn]
    adrp x16, g_wgsl_entry_fn
    str x1, [x16, :lo12:g_wgsl_entry_fn]
    return

// Internal: dt_jit_total_count() -> eax = js_jit_count + wgsl_jit_count
dt_jit_total_count:
    str x19, [x28, #-8]!
    call js_jit_get_count
    mov w19, w8
    adrp x16, g_wgsl_count_fn
    ldr x8, [x16, :lo12:g_wgsl_count_fn]
    cbz x8, dt_jit_total_count.done
    callr x8
    add w19, w19, w8
dt_jit_total_count.done:
    mov w8, w19
    ldr x19, [x28], #8
    return

// Internal: dt_jit_get_entry(edi=idx, rsi=out_jitinfo) -> rax (0 ok, -1 err)
dt_jit_get_entry:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    mov w19, w0
    mov x21, x1
    call js_jit_get_count
    cmp w19, w8
    b.lt dt_jit_get_entry.is_js
    sub w19, w19, w8
    adrp x16, g_wgsl_entry_fn
    ldr x2, [x16, :lo12:g_wgsl_entry_fn]
    cbz x2, dt_jit_get_entry.err
    mov w0, w19
    mov x1, x21
    callr x2
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return
dt_jit_get_entry.is_js:
    mov w0, w19
    mov x1, x21
    call js_jit_get_entry
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return
dt_jit_get_entry.err:
    mov x8, #-1
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal: dt_paint_jit(rdi=state_ptr, esi=y0)
// Renders 4th DevTools tab: Compiled W^X Functions (JS/WASM/WGSL AVX2) + Disasm + Debugger Bar.
// ============================================================================
dt_paint_jit:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #392    // 392 % 16 == 8 -> 16-byte aligned!

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = y0
// [rbp - 64]  = fn_count
// [rbp - 68]  = sel_idx
// [rbp - 72]  = row_i
// [rbp - 76]  = row_y
// [rbp - 80]  = code_off
// [rbp - 84]  = insn_idx
// [rbp - 88]  = drawn_rows
// [rbp - 92]  = insn_len
// [rbp - 96]  = scroll_off
// [rbp - 160] = jitinfo (64B)
// [rbp - 224] = sel_jitinfo (64B)
// [rbp - 320] = mnem_buf (96B)
// [rbp - 432] = fmt_buf (112B)
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

// Vertical column divider at x = DT_JIT_SPLIT_X (468), stops above 28px Debugger bar
    mov x0, x21
    mov w1, #468    // mov esi, DT_JIT_SPLIT_X
    ldr w2, [x20, #-60]
    add w2, w2, #30    // add edx, DT_HDR_H
    mov w3, #1
    mov w4, #218    // mov r8d, DEVTOOLS_H - DT_HDR_H - 28
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    call fb_fill_rect

// Horizontal sub-header divider across full width at y0 + 54
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-60]
    add w2, w2, #54
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Left column header: "Compiled W^X Functions"
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_hdr_l
    add x3, x3, :lo12:s_jit_hdr_l
    mov w4, #22
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// W^X badge pill: "PROT_READ | PROT_EXEC (W^X)" in #7EE787
    mov x0, x21
    mov w1, #200
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #232
    mov w4, #18
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #208
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_badge
    add x3, x3, :lo12:s_jit_badge
    mov w4, #27
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Query live compiled JIT function count (JS + WASM + WGSL AVX2)
    call dt_jit_total_count
    str w8, [x20, #-64]
    cmp w8, #0
    b.gt dt_paint_jit.has_fns

// Empty state: left & right hints
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #68
    adrp x3, s_jit_empty1
    add x3, x3, :lo12:s_jit_empty1
    mov w4, #30
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #90
    adrp x3, s_jit_empty2
    add x3, x3, :lo12:s_jit_empty2
    mov w4, #54
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_dis_idle
    add x3, x3, :lo12:s_jit_dis_idle
    mov w4, #23
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #68
    adrp x3, s_jit_dis_wait
    add x3, x3, :lo12:s_jit_dis_wait
    mov w4, #31
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.paint_dbg_bar

dt_paint_jit.has_fns:
// Clamp selected function index to [0..fn_count-1]
    adrp x16, g_jit_sel_idx
    ldr w3, [x16, :lo12:g_jit_sel_idx]
    cmp w3, #0
    b.pl dt_paint_jit.sel_ge0
    mov w3, #0
dt_paint_jit.sel_ge0:
    cmp w3, w8
    b.lt dt_paint_jit.sel_ok
    sub w3, w8, #1
dt_paint_jit.sel_ok:
    adrp x16, g_jit_sel_idx
    str w3, [x16, :lo12:g_jit_sel_idx]
    str w3, [x20, #-68]

// --- Left Column: List up to 8 compiled functions ---
    str wzr, [x20, #-72]
dt_paint_jit.fn_loop:
    ldr w22, [x20, #-72]
    ldr w15, [x20, #-64]
    cmp w22, w15
    b.ge dt_paint_jit.paint_disasm
    cmp w22, #8
    b.ge dt_paint_jit.paint_disasm

    mov w0, w22
    sub x1, x20, #160
    call dt_jit_get_entry
    cmp x8, #0
    b.mi dt_paint_jit.fn_next

// row_y = y0 + 58 + row_i * 24
    mov w8, w22
    mov w13, #24
    mul w8, w8, w13
    ldr w15, [x20, #-60]
    add w8, w8, w15
    add w8, w8, #58
    str w8, [x20, #-76]

// Row highlight or alternating tint
    ldr w15, [x20, #-68]
    cmp w22, w15
    b.ne dt_paint_jit.fn_not_sel
    mov x0, x21
    mov w1, #4
    ldr w2, [x20, #-76]
    sub w2, w2, #2
    mov w3, #460    // mov ecx, DT_JIT_SPLIT_X - 8
    mov w4, #22
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #4
    ldr w2, [x20, #-76]
    sub w2, w2, #2
    mov w3, #3
    mov w4, #22
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect
    b dt_paint_jit.fn_draw_cols

dt_paint_jit.fn_not_sel:
    tst w22, #0x1
    b.eq dt_paint_jit.fn_draw_cols
    mov x0, x21
    mov w1, #4
    ldr w2, [x20, #-76]
    sub w2, w2, #2
    mov w3, #460    // mov ecx, DT_JIT_SPLIT_X - 8
    mov w4, #22
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

dt_paint_jit.fn_draw_cols:
// 0. Kind badge pill at x = 8: [JS JIT], [WASM JIT], or [WGSL AVX2 JIT]
    ldr w8, [x20, #-116]    // mov eax, [rbp - 160 + JITINFO_KIND]
    cmp w8, #2    // cmp eax, JITKIND_WGSL
    b.eq dt_paint_jit.fn_kind_wgsl
    cmp w8, #1    // cmp eax, JITKIND_WASM
    b.eq dt_paint_jit.fn_kind_wasm
    mov x0, x21
    mov w1, #8
    ldr w2, [x20, #-76]
    sub w2, w2, #1
    mov w3, #126
    mov w4, #17
    movz w5, #0x2a33    // mov r9d, DT_CYAN_BG
    movk w5, #0xff10, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    ldr w2, [x20, #-76]
    adrp x3, s_jit_kind_js
    add x3, x3, :lo12:s_jit_kind_js
    mov w4, #8
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.fn_name

dt_paint_jit.fn_kind_wgsl:
    mov x0, x21
    mov w1, #8
    ldr w2, [x20, #-76]
    sub w2, w2, #1
    mov w3, #126
    mov w4, #17
    movz w5, #0x173b    // mov r9d, DT_PURPLE_BG
    movk w5, #0xff24, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, #8
    ldr w2, [x20, #-76]
    sub w2, w2, #1
    mov w3, #126
    mov w4, #17
    movz w5, #0x78ba    // mov r9d, DT_MAGENTA
    movk w5, #0xfff7, lsl #16
    call fb_draw_rect_outline

    mov x0, x21
    mov w1, #11
    ldr w2, [x20, #-76]
    adrp x3, s_jit_kind_wgsl
    add x3, x3, :lo12:s_jit_kind_wgsl
    mov w4, #15
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.fn_name

dt_paint_jit.fn_kind_wasm:
    mov x0, x21
    mov w1, #8
    ldr w2, [x20, #-76]
    sub w2, w2, #1
    mov w3, #126
    mov w4, #17
    movz w5, #0x1626    // mov r9d, DT_MAGENTA_BG
    movk w5, #0xff2b, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    ldr w2, [x20, #-76]
    adrp x3, s_jit_kind_wasm
    add x3, x3, :lo12:s_jit_kind_wasm
    mov w4, #10
    movz w5, #0x78ba    // mov r9d, DT_MAGENTA
    movk w5, #0xfff7, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 1. Function name at x = 140 (#79C0FF, max 10 chars)
dt_paint_jit.fn_name:
    ldr x3, [x20, #-160]    // mov rcx, [rbp - 160 + JITINFO_NAME_PTR]
    ldr w4, [x20, #-152]    // mov r8d, [rbp - 160 + JITINFO_NAME_LEN]
    cbz x3, dt_paint_jit.fn_addr
    cmp w4, #0
    b.le dt_paint_jit.fn_addr
    cmp w4, #10
    b.le dt_paint_jit.fn_nlen_ok
    mov w4, #10
dt_paint_jit.fn_nlen_ok:
    mov w8, #32    // mov eax, LFLAG_MONO
    ldr w15, [x20, #-68]
    cmp w22, w15
    b.ne dt_paint_jit.fn_nfl_ok
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
dt_paint_jit.fn_nfl_ok:
    mov x0, x21
    mov w1, #140
    ldr w2, [x20, #-76]
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

// 2. mmap address "0x<12-hex>" at x = 224 (#D2A8FF)
dt_paint_jit.fn_addr:
    mov w14, #48
    sub x16, x20, #432
    strb w14, [x16]
    mov w14, #120
    sub x16, x20, #431
    strb w14, [x16]
    ldr x0, [x20, #-144]    // mov rdi, [rbp - 160 + JITINFO_CODE_PTR]
    sub x1, x20, #430
    mov w2, #12
    call u64_to_hex
    add w4, w8, #2
    cmp w4, #14
    b.le dt_paint_jit.fn_alen_ok
    mov w4, #14
dt_paint_jit.fn_alen_ok:
    mov x0, x21
    mov w1, #224
    ldr w2, [x20, #-76]
    sub x3, x20, #432
    movz w5, #0xa8ff    // mov r9d, DT_FILE_PURPLE
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 3. Byte size "<N>B" at x = 340 (#FFA657)
    ldr w0, [x20, #-148]    // mov edi, [rbp - 160 + JITINFO_CODE_SIZE]
    sub x1, x20, #432
    call u64_to_dec
    mov w14, #66
    add x16, x20, x8
    sub x16, x16, #432
    strb w14, [x16]
    add w4, w8, #1
    mov x0, x21
    mov w1, #340
    ldr w2, [x20, #-76]
    sub x3, x20, #432
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 4. Call count "c:<N>" at x = 382 (#E6EDF3)
    mov w14, #99
    sub x16, x20, #432
    strb w14, [x16]
    mov w14, #58
    sub x16, x20, #431
    strb w14, [x16]
    ldr x0, [x20, #-136]    // mov rdi, [rbp - 160 + JITINFO_CALL_COUNT]
    sub x1, x20, #430
    call u64_to_dec
    add w4, w8, #2
    cmp w4, #5
    b.le dt_paint_jit.fn_clen_ok
    mov w4, #5
dt_paint_jit.fn_clen_ok:
    mov x0, x21
    mov w1, #382
    ldr w2, [x20, #-76]
    sub x3, x20, #432
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 5. Timing "<us>us" at x = 424 (#7EE787)
    ldr x0, [x20, #-128]    // mov rdi, [rbp - 160 + JITINFO_LAST_US]
    sub x1, x20, #432
    call u64_to_dec
    mov w14, #117
    add x16, x20, x8
    sub x16, x16, #432
    strb w14, [x16]
    mov w14, #115
    add x16, x20, x8
    sub x16, x16, #431
    strb w14, [x16]
    add w4, w8, #2
    cmp w4, #5
    b.le dt_paint_jit.fn_tlen_ok
    mov w4, #5
dt_paint_jit.fn_tlen_ok:
    mov x0, x21
    mov w1, #424
    ldr w2, [x20, #-76]
    sub x3, x20, #432
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_jit.fn_next:
    ldr w14, [x20, #-72]
    add w14, w14, #1
    str w14, [x20, #-72]
    b dt_paint_jit.fn_loop

// ========================================================================
// Right Column: Live x86-64 + SSE2 + AVX2/FMA Machine-Code Disassembler
// ========================================================================
dt_paint_jit.paint_disasm:
    ldr w0, [x20, #-68]
    sub x1, x20, #224
    call dt_jit_get_entry
    cmp x8, #0
    b.mi dt_paint_jit.paint_dbg_bar

// Kind badge pill in disassembly header at x = DT_JIT_SPLIT_X + 8
    ldr w8, [x20, #-180]    // mov eax, [rbp - 224 + JITINFO_KIND]
    cmp w8, #2    // cmp eax, JITKIND_WGSL
    b.eq dt_paint_jit.dh_wgsl_badge
    cmp w8, #1    // cmp eax, JITKIND_WASM
    b.eq dt_paint_jit.dh_wasm_badge
    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #126
    mov w4, #18
    movz w5, #0x2a33    // mov r9d, DT_CYAN_BG
    movk w5, #0xff10, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #482    // mov esi, DT_JIT_SPLIT_X + 14
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_kind_js
    add x3, x3, :lo12:s_jit_kind_js
    mov w4, #8
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.dh_build_hdr

dt_paint_jit.dh_wgsl_badge:
    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #126
    mov w4, #18
    movz w5, #0x173b    // mov r9d, DT_PURPLE_BG
    movk w5, #0xff24, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #126
    mov w4, #18
    movz w5, #0x78ba    // mov r9d, DT_MAGENTA
    movk w5, #0xfff7, lsl #16
    call fb_draw_rect_outline

    mov x0, x21
    mov w1, #479    // mov esi, DT_JIT_SPLIT_X + 11
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_kind_wgsl
    add x3, x3, :lo12:s_jit_kind_wgsl
    mov w4, #15
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.dh_build_hdr

dt_paint_jit.dh_wasm_badge:
    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #126
    mov w4, #18
    movz w5, #0x1626    // mov r9d, DT_MAGENTA_BG
    movk w5, #0xff2b, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #482    // mov esi, DT_JIT_SPLIT_X + 14
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_jit_kind_wasm
    add x3, x3, :lo12:s_jit_kind_wasm
    mov w4, #10
    movz w5, #0x78ba    // mov r9d, DT_MAGENTA
    movk w5, #0xfff7, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Build header: "Disassembly @ 0x<addr> (<N> B, RX)"
dt_paint_jit.dh_build_hdr:
    sub x24, x20, #432
    mov x0, x24
    adrp x1, s_jit_dis_pre
    add x1, x1, :lo12:s_jit_dis_pre
    mov w2, #16
    call mem_copy
    add x24, x24, #16

    ldr x0, [x20, #-208]    // mov rdi, [rbp - 224 + JITINFO_CODE_PTR]
    mov x1, x24
    mov w2, #12
    call u64_to_hex
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_jit_dis_mid
    add x1, x1, :lo12:s_jit_dis_mid
    mov w2, #2
    call mem_copy
    add x24, x24, #2

    ldr w0, [x20, #-212]    // mov edi, [rbp - 224 + JITINFO_CODE_SIZE]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_jit_dis_suf
    add x1, x1, :lo12:s_jit_dis_suf
    mov w2, #7
    call mem_copy
    add x24, x24, #7

    sub x3, x20, #432
    sub x24, x24, x3    // header len

// Clamp header to available right-column width (starts at DT_JIT_SPLIT_X + 140)
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #616    // sub eax, DT_JIT_SPLIT_X + 148
    asr w8, w8, #3
    cmp w8, #8
    b.lt dt_paint_jit.paint_dbg_bar
    cmp w24, w8
    b.le dt_paint_jit.dh_len_ok
    mov w24, w8
dt_paint_jit.dh_len_ok:
    mov x0, x21
    mov w1, #608    // mov esi, DT_JIT_SPLIT_X + 140
    ldr w2, [x20, #-60]
    add w2, w2, #35
    sub x3, x20, #432
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Validate live RX code pointer & size
    ldr x22, [x20, #-208]    // mov r13, [rbp - 224 + JITINFO_CODE_PTR]
    ldr w23, [x20, #-212]    // mov r14d, [rbp - 224 + JITINFO_CODE_SIZE]
    cbz x22, dt_paint_jit.paint_dbg_bar
    cmp w23, #0
    b.le dt_paint_jit.paint_dbg_bar
    cmp w23, #4096
    b.le dt_paint_jit.csz_ok
    mov w23, #4096
dt_paint_jit.csz_ok:

    ldr w8, [x19, #3500]    // mov eax, [rbx + BS_DEVTOOLS_SCROLL]
    cmp w8, #0
    b.pl dt_paint_jit.sc_ok
    mov w8, #0
dt_paint_jit.sc_ok:
    str w8, [x20, #-96]    // scroll_off
    str wzr, [x20, #-80]    // code_off = 0
    str wzr, [x20, #-84]    // insn_idx = 0
    str wzr, [x20, #-88]    // drawn_rows = 0

dt_paint_jit.dis_loop:
    ldr w8, [x20, #-88]
    cmp w8, #10    // 10 rows * 18px = 180px (leaves 28px bottom Debugger bar)
    b.ge dt_paint_jit.paint_dbg_bar
    ldr w1, [x20, #-80]
    cmp w1, w23
    b.ge dt_paint_jit.paint_dbg_bar

// Decode one instruction straight from live PROT_RX memory!
    mov x0, x22
    mov w2, w23
    sub x3, x20, #320
    call disasm_x64_one
    cmp w8, #0
    b.le dt_paint_jit.paint_dbg_bar
    str w8, [x20, #-92]    // insn_len

// Honor vertical scroll offset
    ldr w3, [x20, #-84]
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.lt dt_paint_jit.dis_advance

// row_y = y0 + 58 + drawn_rows * 18
    ldr w8, [x20, #-88]
    mov w13, #18
    mul w8, w8, w13
    ldr w15, [x20, #-60]
    add w8, w8, w15
    add w8, w8, #58
    str w8, [x20, #-76]

// Subtle alternating row tint
    ldr w14, [x20, #-88]
    tst w14, #0x1
    b.eq dt_paint_jit.dis_no_alt
    mov x0, x21
    mov w1, #470    // mov esi, DT_JIT_SPLIT_X + 2
    ldr w2, [x20, #-76]
    sub w2, w2, #1
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    sub w3, w3, #470    // sub ecx, DT_JIT_SPLIT_X + 2
    mov w4, #18
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect
dt_paint_jit.dis_no_alt:

// 1. Offset "+0000:" at x = DT_JIT_SPLIT_X + 8 (#6E7681)
    mov w14, #43
    sub x16, x20, #432
    strb w14, [x16]
    ldr w0, [x20, #-80]
    sub x1, x20, #431
    mov w2, #4
    call u64_to_hex
    mov w14, #58
    sub x16, x20, #427
    strb w14, [x16]
    mov x0, x21
    mov w1, #476    // mov esi, DT_JIT_SPLIT_X + 8
    ldr w2, [x20, #-76]
    sub x3, x20, #432
    mov w4, #6
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 2. Raw hex bytes at x = DT_JIT_SPLIT_X + 66 (#FFA657), up to 8 bytes
    sub x0, x20, #432
    adrp x9, da_hex_ch
    add x9, x9, :lo12:da_hex_ch
    ldr w3, [x20, #-92]    // insn_len
    mov w10, #0    // trunc_flag = 0
    cmp w3, #8
    b.le dt_paint_jit.hb_cnt_ok
    mov w3, #7
    mov w10, #1
dt_paint_jit.hb_cnt_ok:
    ldr w4, [x20, #-80]    // start code_off
    mov w5, #0    // i = 0
dt_paint_jit.hb_loop:
    cmp w5, w3
    b.ge dt_paint_jit.hb_end
    add w8, w4, w5
    ldrb w2, [x22, x8]
    mov w8, w2
    lsr w8, w8, #4
    ldrb w14, [x9, x8]
    bfi x8, x14, #0, #8
    strb w8, [x0]
    and w2, w2, #0xf
    ldrb w14, [x9, x2]
    bfi x2, x14, #0, #8
    strb w2, [x0, #1]
    mov w14, #32
    strb w14, [x0, #2]
    add x0, x0, #3
    add w5, w5, #1
    b dt_paint_jit.hb_loop
dt_paint_jit.hb_end:
    cbz w10, dt_paint_jit.hb_len
    mov w14, #46
    strb w14, [x0]
    mov w14, #46
    strb w14, [x0, #1]
    add x0, x0, #2
dt_paint_jit.hb_len:
    sub x3, x20, #432
    sub x0, x0, x3
    mov w4, w0
    mov x0, x21
    mov w1, #534    // mov esi, DT_JIT_SPLIT_X + 66
    ldr w2, [x20, #-76]
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 3. Decoded mnemonic (split at first space: opcode #7EE787 bold, operands #E6EDF3)
    sub x0, x20, #320
    call str_len
    mov w24, w8    // total mnem len
    cmp w24, #0
    b.le dt_paint_jit.dis_row_inc

// Find first space in mnem_buf
    mov w3, #0
dt_paint_jit.find_sp:
    cmp w3, w24
    b.ge dt_paint_jit.sp_done
    add x16, x20, x3
    sub x16, x16, #320
    ldrb w14, [x16]
    cmp w14, #32
    b.eq dt_paint_jit.sp_done
    add w3, w3, #1
    b dt_paint_jit.find_sp
dt_paint_jit.sp_done:
// Draw opcode part [0..ecx) in #7EE787
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    mov w1, #736    // mov esi, DT_JIT_SPLIT_X + 268
    ldr w2, [x20, #-76]
    sub x3, x20, #320
    ldr w4, [x28, #8]
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x3, [x28], #8

// Draw operands part [ecx..r15d) in #E6EDF3 if present
    cmp w3, w24
    b.ge dt_paint_jit.dis_row_inc
    mov w4, w24
    sub w4, w4, w3
// Clamp to right edge
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    mov w1, w3
    lsl w1, w1, #3
    add w1, w1, #736    // add esi, DT_JIT_SPLIT_X + 268  ; operand x
    sub w8, w8, w1
    sub w8, w8, #12
    asr w8, w8, #3
    cmp w8, #1
    b.lt dt_paint_jit.dis_row_inc
    cmp w4, w8
    b.le dt_paint_jit.op_len_ok
    mov w4, w8
dt_paint_jit.op_len_ok:
    mov x0, x21
    ldr w2, [x20, #-76]
    sub x8, x20, #320
    add x8, x8, x3
    mov x3, x8
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_jit.dis_row_inc:
    ldr w14, [x20, #-88]
    add w14, w14, #1
    str w14, [x20, #-88]
dt_paint_jit.dis_advance:
    ldr w8, [x20, #-92]
    ldr w14, [x20, #-80]
    add w14, w14, w8
    str w14, [x20, #-80]
    ldr w14, [x20, #-84]
    add w14, w14, #1
    str w14, [x20, #-84]
    b dt_paint_jit.dis_loop

// ========================================================================
// Compact Interactive Debugger Control Bar (bottom 28px of JIT tab)
// ========================================================================
dt_paint_jit.paint_dbg_bar:
    ldr w22, [x20, #-60]
    add w22, w22, #248    // add r13d, DEVTOOLS_H - 28  ; dbg_y

    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #28
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Button 1: [Breakpoint] (x=12..120, y=dbg_y+4, w=108, h=20)
    movz w5, #0x1117    // mov r9d, DT_BG
    movk w5, #0xff0d, lsl #16
    // cmp dword [rbx + BS_DBG_BP_LINE], 0
    ldr w14, [x19, #4120]
    cbz w14, dt_paint_jit.bp_bg_ok
    movz w5, #0x1216    // mov r9d, DT_ERR_BG
    movk w5, #0xff3a, lsl #16
dt_paint_jit.bp_bg_ok:
    mov x0, x21
    mov w1, #12
    add w2, w22, #4
    mov w3, #108
    mov w4, #20
    call fb_fill_rect
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    // cmp dword [rbx + BS_DBG_BP_LINE], 0
    ldr w14, [x19, #4120]
    cbz w14, dt_paint_jit.bp_tx_ok
    mov w5, #-33934    // mov r9d, DT_ERR_RED
dt_paint_jit.bp_tx_ok:
    mov x0, x21
    mov w1, #18
    add w2, w22, #6
    adrp x3, s_dbg_bp
    add x3, x3, :lo12:s_dbg_bp
    mov w4, #12
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Button 2: [Pause] / [Resume] (x=128..224, w=96, h=20)
    // cmp dword [rbx + BS_DBG_PAUSED], 0
    ldr w14, [x19, #4112]
    cbnz w14, dt_paint_jit.dbg_btn_res
    mov x0, x21
    mov w1, #128
    add w2, w22, #4
    mov w3, #96
    mov w4, #20
    movz w5, #0x2210    // mov r9d, DT_WARN_BG
    movk w5, #0xff2e, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, #148
    add w2, w22, #6
    adrp x3, s_dbg_pause
    add x3, x3, :lo12:s_dbg_pause
    mov w4, #7
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_jit.dbg_btn_step

dt_paint_jit.dbg_btn_res:
    mov x0, x21
    mov w1, #128
    add w2, w22, #4
    mov w3, #96
    mov w4, #20
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, #144
    add w2, w22, #6
    adrp x3, s_dbg_resume
    add x3, x3, :lo12:s_dbg_resume
    mov w4, #8
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_jit.dbg_btn_step:
// Button 3: [Step Over] (x=232..336, w=104, h=20)
    mov x0, x21
    mov w1, #232
    add w2, w22, #4
    mov w3, #104
    mov w4, #20
    movz w5, #0x2a33    // mov r9d, DT_CYAN_BG
    movk w5, #0xff10, lsl #16
    call fb_fill_rect
    mov x0, x21
    mov w1, #240
    add w2, w22, #6
    adrp x3, s_dbg_step
    add x3, x3, :lo12:s_dbg_step
    mov w4, #11
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Status readout: "| State: RUNNING/PAUSED | Line: N | BP: M"
    sub x24, x20, #432
    mov x0, x24
    adrp x1, s_dbg_state
    add x1, x1, :lo12:s_dbg_state
    mov w2, #9
    call mem_copy
    add x24, x24, #9
    // cmp dword [rbx + BS_DBG_PAUSED], 0
    ldr w14, [x19, #4112]
    cbnz w14, dt_paint_jit.st_p
    mov x0, x24
    adrp x1, s_dbg_running
    add x1, x1, :lo12:s_dbg_running
    mov w2, #7
    call mem_copy
    add x24, x24, #7
    movz w23, #0xe787    // mov r14d, DT_ATTR_GREEN
    movk w23, #0xff7e, lsl #16
    b dt_paint_jit.st_line
dt_paint_jit.st_p:
    mov x0, x24
    adrp x1, s_dbg_paused
    add x1, x1, :lo12:s_dbg_paused
    mov w2, #6
    call mem_copy
    add x24, x24, #6
    movz w23, #0x9922    // mov r14d, DT_WARN_YELLOW
    movk w23, #0xffd2, lsl #16
dt_paint_jit.st_line:
    mov x0, x24
    adrp x1, s_dbg_line
    add x1, x1, :lo12:s_dbg_line
    mov w2, #9
    call mem_copy
    add x24, x24, #9
    ldr w0, [x19, #4116]    // mov edi, [rbx + BS_DBG_LINE]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_dbg_bpl
    add x1, x1, :lo12:s_dbg_bpl
    mov w2, #7
    call mem_copy
    add x24, x24, #7
    ldr w0, [x19, #4120]    // mov edi, [rbx + BS_DBG_BP_LINE]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    sub x3, x20, #432
    sub x24, x24, x3
    mov x0, x21
    mov w1, #348
    add w2, w22, #6
    mov w4, w24
    mov w5, w23
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_jit.done:
    add x28, x28, #392
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: dt_paint_sys(rdi=state_ptr, esi=y0)
// Renders 5th DevTools sub-tab: Live Linux Kernel & Runtime Telemetry Dashboard.
// ============================================================================
dt_paint_sys:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #328    // 6 pushes + 328 + ret = 384 (16-byte aligned!)

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = y0
// [rbp - 64]  = row_y
// [rbp - 72]  = stat_a (qword)
// [rbp - 80]  = stat_b (qword)
// [rbp - 84]  = cpu_flags (dword: bit0=SSE2, bit1=AVX2, bit2=AES-NI, bit3=PCLMULQDQ)
// [rbp - 88]  = max_val_cols
// [rbp - 96]  = iso_pid (qword)
// [rbp - 104] = iso_crashed (qword)
// [rbp - 112] = iso_memfd (qword)
// [rbp - 120] = iso_landlock (qword)
// [rbp - 128] = iso_active (qword)
// [rbp - 136] = browser_pid (qword)
// [rbp - 328] = fmt_buf[192]
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #264
    asr w8, w8, #3
    cmp w8, #8
    b.ge dt_paint_sys.mc_ok
    mov w8, #8
dt_paint_sys.mc_ok:
    str w8, [x20, #-88]

// Query Chrome Multi-Process Site Isolation & Browser PID upfront
    str xzr, [x20, #-96]
    str xzr, [x20, #-104]
    str xzr, [x20, #-112]
    str xzr, [x20, #-120]
    ldr w0, [x19, #3540]    // mov edi, [rbx + BS_ACTIVE_TAB]
    sub x1, x20, #96
    sub x2, x20, #104
    sub x3, x20, #112
    sub x4, x20, #120
    call iso_get_info
    str x8, [x20, #-128]
    call sys_getpid
    str x8, [x20, #-136]

// Sub-header row at y0 + 35
    mov x0, x21
    mov w1, #14
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_sys_hdr_l
    add x3, x3, :lo12:s_sys_hdr_l
    mov w4, #39
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Sub-header right pill badge: "ZERO LIBC | RAW SYSCALLS"
    mov x0, x21
    mov w1, #340
    ldr w2, [x20, #-60]
    add w2, w2, #34
    mov w3, #208
    mov w4, #18
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #348
    ldr w2, [x20, #-60]
    add w2, w2, #35
    adrp x3, s_sys_badge_hdr
    add x3, x3, :lo12:s_sys_badge_hdr
    mov w4, #24
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Horizontal divider at y0 + 54
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-60]
    add w2, w2, #54
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// ========================================================================
// Row 0: Linux Syscalls (y0 + 58)
// ========================================================================
    ldr w22, [x20, #-60]
    add w22, w22, #58
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l0
    add x3, x3, :lo12:s_sys_l0
    mov w4, #14
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #168
    mov w2, w22
    adrp x3, s_sys_b_raw
    add x3, x3, :lo12:s_sys_b_raw
    mov w4, #7
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    sub x24, x20, #328
    adrp x16, g_sys_syscall_count
    ldr x0, [x16, :lo12:g_sys_syscall_count]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_sc_suf
    add x1, x1, :lo12:s_sys_sc_suf
    mov w2, #38
    call mem_copy
    add x24, x24, #38
    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r0_len_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r0_len_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 1: Memory (mmap Arenas) (y0 + 82)
// ========================================================================
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #0
    sub w2, w22, #3
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #23
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l1
    add x3, x3, :lo12:s_sys_l1
    mov w4, #13
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #172
    mov w2, w22
    adrp x3, s_sys_b_mmap
    add x3, x3, :lo12:s_sys_b_mmap
    mov w4, #6
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    sub x24, x20, #328
    adrp x16, g_mem_mmap_count
    ldr x0, [x16, :lo12:g_mem_mmap_count]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_m_mid1
    add x1, x1, :lo12:s_sys_m_mid1
    mov w2, #9
    call mem_copy
    add x24, x24, #9
    adrp x16, g_mem_mmap_bytes
    ldr x0, [x16, :lo12:g_mem_mmap_bytes]
    lsr x0, x0, #10    // bytes -> KB
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_m_mid2
    add x1, x1, :lo12:s_sys_m_mid2
    mov w2, #20
    call mem_copy
    add x24, x24, #20
    ldr x0, [x19, #1648]    // mov rdi, [rbx + BS_RSS_KB]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_kb_suf
    add x1, x1, :lo12:s_sys_kb_suf
    mov w2, #3
    call mem_copy
    add x24, x24, #3
    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r1_len_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r1_len_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 2: OS Thread Pool (y0 + 106)
// ========================================================================
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l2
    add x3, x3, :lo12:s_sys_l2
    mov w4, #14
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2a33    // mov r9d, DT_CYAN_BG
    movk w5, #0xff10, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #176
    mov w2, w22
    adrp x3, s_sys_b_thr
    add x3, x3, :lo12:s_sys_b_thr
    mov w4, #5
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    call threads_get_count
    mov w0, w8
    sub x24, x20, #328
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_th_suf
    add x1, x1, :lo12:s_sys_th_suf
    mov w2, #42
    call mem_copy
    add x24, x24, #42
    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r2_len_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r2_len_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 3: W^X JIT Pages (y0 + 130)
// ========================================================================
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #0
    sub w2, w22, #3
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #23
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l3
    add x3, x3, :lo12:s_sys_l3
    mov w4, #13
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #168
    mov w2, w22
    adrp x3, s_sys_b_wx
    add x3, x3, :lo12:s_sys_b_wx
    mov w4, #7
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    str xzr, [x20, #-72]
    str xzr, [x20, #-80]
    sub x0, x20, #72
    sub x1, x20, #80
    call js_jit_get_page_stats

    sub x24, x20, #328
    ldr x0, [x20, #-72]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_wx_mid
    add x1, x1, :lo12:s_sys_wx_mid
    mov w2, #38
    call mem_copy
    add x24, x24, #38
    ldr x0, [x20, #-80]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_wx_suf
    add x1, x1, :lo12:s_sys_wx_suf
    mov w2, #10
    call mem_copy
    add x24, x24, #10
    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r3_len_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r3_len_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 4: TrueType (.ttf) Engine (y0 + 154)
// ========================================================================
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l4
    add x3, x3, :lo12:s_sys_l4
    mov w4, #15
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    call ttf_is_active
    cbz w8, dt_paint_sys.ttf_fallback

// Active TrueType engine
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #172
    mov w2, w22
    adrp x3, s_sys_b_act
    add x3, x3, :lo12:s_sys_b_act
    mov w4, #6
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    str xzr, [x20, #-72]
    str xzr, [x20, #-80]
    sub x0, x20, #72
    sub x1, x20, #80
    call ttf_get_cache_stats

    sub x24, x20, #328
    mov x0, x24
    adrp x1, s_sys_ttf_on
    add x1, x1, :lo12:s_sys_ttf_on
    mov w2, #33
    call mem_copy
    add x24, x24, #33
    ldr x0, [x20, #-72]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov x0, x24
    adrp x1, s_sys_ttf_ms
    add x1, x1, :lo12:s_sys_ttf_ms
    mov w2, #10
    call mem_copy
    add x24, x24, #10
    ldr x0, [x20, #-80]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r4_on_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r4_on_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_sys.row5_iso

dt_paint_sys.ttf_fallback:
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2210    // mov r9d, DT_WARN_BG
    movk w5, #0xff2e, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #164
    mov w2, w22
    adrp x3, s_sys_b_fb
    add x3, x3, :lo12:s_sys_b_fb
    mov w4, #8
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov w4, #35
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.r4_off_ok
    ldr w4, [x20, #-88]
dt_paint_sys.r4_off_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    adrp x3, s_sys_ttf_off
    add x3, x3, :lo12:s_sys_ttf_off
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 5: Site Isolation (Chrome Multi-Process + memfd) (y0 + 178)
// ========================================================================
dt_paint_sys.row5_iso:
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #0
    sub w2, w22, #3
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #23
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l_iso
    add x3, x3, :lo12:s_sys_l_iso
    mov w4, #14
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr x8, [x20, #-128]    // iso_active count
    cmp x8, #0
    b.gt dt_paint_sys.iso_on
    // cmp dword [rbx + BS_ISOLATION_ACTIVE], 0
    ldr w14, [x19, #3976]
    cbnz w14, dt_paint_sys.iso_on

// Single-process mode
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2210    // mov r9d, DT_WARN_BG
    movk w5, #0xff2e, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #172
    mov w2, w22
    adrp x3, s_sys_b_sgl
    add x3, x3, :lo12:s_sys_b_sgl
    mov w4, #6
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov w4, #31
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.iso_off_ok
    ldr w4, [x20, #-88]
dt_paint_sys.iso_off_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    adrp x3, s_sys_iso_off
    add x3, x3, :lo12:s_sys_iso_off
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_sys.row6_bpf

dt_paint_sys.iso_on:
// Check crashed flag
    ldr w8, [x20, #-104]
    ldr w15, [x19, #3984]    // or eax, [rbx + BS_RENDERER_CRASHED]
    orr w8, w8, w15
    cbnz w8, dt_paint_sys.iso_crashed

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #172
    mov w2, w22
    adrp x3, s_sys_b_act
    add x3, x3, :lo12:s_sys_b_act
    mov w4, #6
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_sys.iso_fmt

dt_paint_sys.iso_crashed:
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x1626    // mov r9d, DT_MAGENTA_BG
    movk w5, #0xff2b, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #168
    mov w2, w22
    adrp x3, s_sys_b_cr
    add x3, x3, :lo12:s_sys_b_cr
    mov w4, #7
    mov w5, #-33934    // mov r9d, DT_ERR_RED
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

dt_paint_sys.iso_fmt:
// "ACTIVE | Browser PID <B> -> Renderer PID <R> (<N> tabs) | memfd <KB> KB zero-copy"
    sub x24, x20, #328
    mov x0, x24
    adrp x1, s_sys_iso_pre
    add x1, x1, :lo12:s_sys_iso_pre
    mov w2, #21
    call mem_copy
    add x24, x24, #21

    ldr x0, [x20, #-136]    // browser_pid
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_sys_iso_mid1
    add x1, x1, :lo12:s_sys_iso_mid1
    mov w2, #17
    call mem_copy
    add x24, x24, #17

    ldr w0, [x20, #-96]    // iso_pid
    cbnz w0, dt_paint_sys.iso_pid_ok
    ldr w0, [x19, #3980]    // mov edi, [rbx + BS_RENDERER_PID]
dt_paint_sys.iso_pid_ok:
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_sys_iso_mid2
    add x1, x1, :lo12:s_sys_iso_mid2
    mov w2, #2
    call mem_copy
    add x24, x24, #2

    ldr x0, [x20, #-128]    // active_count
    cmp x0, #0
    b.gt dt_paint_sys.iso_cnt_ok
    ldr w0, [x19, #3536]    // mov edi, [rbx + BS_TAB_COUNT]
dt_paint_sys.iso_cnt_ok:
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_sys_iso_mid3
    add x1, x1, :lo12:s_sys_iso_mid3
    mov w2, #15
    call mem_copy
    add x24, x24, #15

    ldr x0, [x20, #-112]    // iso_memfd bytes
    cbnz x0, dt_paint_sys.iso_mfd_ok
    ldr x0, [x19, #4000]    // mov rdi, [rbx + BS_MEMFD_BYTES]
dt_paint_sys.iso_mfd_ok:
    lsr x0, x0, #10    // KB
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_sys_iso_suf
    add x1, x1, :lo12:s_sys_iso_suf
    mov w2, #13
    call mem_copy
    add x24, x24, #13

    sub x3, x20, #328
    sub x24, x24, x3
    ldr w15, [x20, #-88]
    cmp w24, w15
    b.le dt_paint_sys.r5_iso_ok
    ldr w24, [x20, #-88]
dt_paint_sys.r5_iso_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    sub x3, x20, #328
    mov w4, w24
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 6: Sandbox / LSM (seccomp-bpf + Landlock LSM) (y0 + 202)
// ========================================================================
dt_paint_sys.row6_bpf:
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l5
    add x3, x3, :lo12:s_sys_l5
    mov w4, #13
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr w8, [x19, #3988]    // mov eax, [rbx + BS_LANDLOCK_ACTIVE]
    ldr w15, [x20, #-120]    // iso_landlock
    orr w8, w8, w15
    adrp x16, g_sys_sandbox_active
    ldr w3, [x16, :lo12:g_sys_sandbox_active]
    ldr w15, [x19, #3812]    // or ecx, [rbx + BS_SANDBOX_ACTIVE]
    orr w3, w3, w15
    mov w2, w8
    orr w2, w2, w3
    cbz w2, dt_paint_sys.bpf_off

    stp x3, x8, [x28, #-16]!
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #172
    mov w2, w22
    adrp x3, s_sys_b_act
    add x3, x3, :lo12:s_sys_b_act
    mov w4, #6
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    ldp x3, x8, [x28], #16

    cbz w8, dt_paint_sys.bpf_only
    cbz w3, dt_paint_sys.lsm_only
    adrp x3, s_sys_lsm_both
    add x3, x3, :lo12:s_sys_lsm_both
    mov w4, #48
    b dt_paint_sys.r6_draw
dt_paint_sys.lsm_only:
    adrp x3, s_sys_lsm_only
    add x3, x3, :lo12:s_sys_lsm_only
    mov w4, #33
    b dt_paint_sys.r6_draw
dt_paint_sys.bpf_only:
    adrp x3, s_sys_bpf_on
    add x3, x3, :lo12:s_sys_bpf_on
    mov w4, #45
dt_paint_sys.r6_draw:
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.r6_on_ok
    ldr w4, [x20, #-88]
dt_paint_sys.r6_on_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_sys.row7_dsp

dt_paint_sys.bpf_off:
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2210    // mov r9d, DT_WARN_BG
    movk w5, #0xff2e, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #164
    mov w2, w22
    adrp x3, s_sys_b_inact
    add x3, x3, :lo12:s_sys_b_inact
    mov w4, #8
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov w4, #53
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.r6_off_ok
    ldr w4, [x20, #-88]
dt_paint_sys.r6_off_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    adrp x3, s_sys_bpf_off
    add x3, x3, :lo12:s_sys_bpf_off
    movz w5, #0x9922    // mov r9d, DT_WARN_YELLOW
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 7: Display Wire (Raw X11 / Raw Wayland) (y0 + 226)
// ========================================================================
dt_paint_sys.row7_dsp:
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #0
    sub w2, w22, #3
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #23
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l_dsp
    add x3, x3, :lo12:s_sys_l_dsp
    mov w4, #12
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr w14, [x19, #3992]    // cmp dword [rbx + BS_DISPLAY_BACKEND], 1
    cmp w14, #1
    b.eq dt_paint_sys.dsp_wl

// Raw X11 backend
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #184
    mov w2, w22
    adrp x3, s_sys_b_x11
    add x3, x3, :lo12:s_sys_b_x11
    mov w4, #3
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov w4, #27
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.dsp_x11_ok
    ldr w4, [x20, #-88]
dt_paint_sys.dsp_x11_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    adrp x3, s_sys_dsp_x11
    add x3, x3, :lo12:s_sys_dsp_x11
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    b dt_paint_sys.row8_cpu

dt_paint_sys.dsp_wl:
// Raw Wayland backend
    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x2a33    // mov r9d, DT_CYAN_BG
    movk w5, #0xff10, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #168
    mov w2, w22
    adrp x3, s_sys_b_wl
    add x3, x3, :lo12:s_sys_b_wl
    mov w4, #7
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov w4, #34
    ldr w15, [x20, #-88]
    cmp w4, w15
    b.le dt_paint_sys.dsp_wl_ok
    ldr w4, [x20, #-88]
dt_paint_sys.dsp_wl_ok:
    mov x0, x21
    mov w1, #252
    mov w2, w22
    adrp x3, s_sys_dsp_wl
    add x3, x3, :lo12:s_sys_dsp_wl
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// ========================================================================
// Row 8: CPU Hardware SIMD / Crypto (live cpuid) (y0 + 250)
// ========================================================================
dt_paint_sys.row8_cpu:
    add w22, w22, #24
    str w22, [x20, #-64]

    mov x0, x21
    mov w1, #14
    mov w2, w22
    adrp x3, s_sys_l6
    add x3, x3, :lo12:s_sys_l6
    mov w4, #15
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    mov x0, x21
    mov w1, #156
    sub w2, w22, #1
    mov w3, #82
    mov w4, #17
    movz w5, #0x173b    // mov r9d, DT_PURPLE_BG
    movk w5, #0xff24, lsl #16
    call fb_fill_rect

    mov x0, x21
    mov w1, #176
    mov w2, w22
    adrp x3, s_sys_b_cpu
    add x3, x3, :lo12:s_sys_b_cpu
    mov w4, #5
    movz w5, #0xa8ff    // mov r9d, DT_FILE_PURPLE
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Live CPUID feature detection (preserve rbx!)
    str x19, [x28, #-8]!
    mov w23, #0    // bit0=SSE2, bit1=AVX2, bit2=AES-NI, bit3=PCLMULQDQ
    mov w8, #0
    bl __cpuid
    mov w24, w8    // max standard leaf
    cmp w24, #1
    b.lo dt_paint_sys.cpu_done
    mov w8, #1
    mov w3, #0
    bl __cpuid
    tst w2, #0x4000000    // SSE2
    b.eq dt_paint_sys.no_sse2
    orr w23, w23, #0x1
dt_paint_sys.no_sse2:
    tst w3, #0x2000000    // AES-NI
    b.eq dt_paint_sys.no_aes
    orr w23, w23, #0x4
dt_paint_sys.no_aes:
    tst w3, #0x2    // PCLMULQDQ
    b.eq dt_paint_sys.no_pclmul
    orr w23, w23, #0x8
dt_paint_sys.no_pclmul:
    cmp w24, #7
    b.lo dt_paint_sys.cpu_done
    mov w8, #7
    mov w3, #0
    bl __cpuid
    tst w19, #0x20    // AVX2
    b.eq dt_paint_sys.cpu_done
    orr w23, w23, #0x2
dt_paint_sys.cpu_done:
    ldr x19, [x28], #8
    str w23, [x20, #-84]

// Pill 1: SSE2 (x = 252, w = 54)
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    ldr w14, [x20, #-84]
    tst w14, #0x1
    b.eq dt_paint_sys.p_sse2_bg
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
dt_paint_sys.p_sse2_bg:
    mov x0, x21
    mov w1, #252
    sub w2, w22, #1
    mov w3, #54
    mov w4, #17
    call fb_fill_rect
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    mov w8, #32    // mov eax, LFLAG_MONO
    ldr w14, [x20, #-84]
    tst w14, #0x1
    b.eq dt_paint_sys.p_sse2_tx
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
dt_paint_sys.p_sse2_tx:
    mov x0, x21
    mov w1, #263
    mov w2, w22
    adrp x3, s_cpu_sse2
    add x3, x3, :lo12:s_cpu_sse2
    mov w4, #4
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

// Pill 2: AVX2 (x = 316, w = 54)
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    ldr w14, [x20, #-84]
    tst w14, #0x2
    b.eq dt_paint_sys.p_avx2_bg
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
dt_paint_sys.p_avx2_bg:
    mov x0, x21
    mov w1, #316
    sub w2, w22, #1
    mov w3, #54
    mov w4, #17
    call fb_fill_rect
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    mov w8, #32    // mov eax, LFLAG_MONO
    ldr w14, [x20, #-84]
    tst w14, #0x2
    b.eq dt_paint_sys.p_avx2_tx
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
dt_paint_sys.p_avx2_tx:
    mov x0, x21
    mov w1, #327
    mov w2, w22
    adrp x3, s_cpu_avx2
    add x3, x3, :lo12:s_cpu_avx2
    mov w4, #4
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

// Pill 3: AES-NI (x = 380, w = 70)
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    ldr w14, [x20, #-84]
    tst w14, #0x4
    b.eq dt_paint_sys.p_aes_bg
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
dt_paint_sys.p_aes_bg:
    mov x0, x21
    mov w1, #380
    sub w2, w22, #1
    mov w3, #70
    mov w4, #17
    call fb_fill_rect
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    mov w8, #32    // mov eax, LFLAG_MONO
    ldr w14, [x20, #-84]
    tst w14, #0x4
    b.eq dt_paint_sys.p_aes_tx
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
dt_paint_sys.p_aes_tx:
    mov x0, x21
    mov w1, #391
    mov w2, w22
    adrp x3, s_cpu_aes
    add x3, x3, :lo12:s_cpu_aes
    mov w4, #6
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

// Pill 4: PCLMULQDQ (x = 460, w = 94)
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    ldr w14, [x20, #-84]
    tst w14, #0x8
    b.eq dt_paint_sys.p_pcl_bg
    movz w5, #0x261e    // mov r9d, DT_BADGE_BG
    movk w5, #0xff12, lsl #16
dt_paint_sys.p_pcl_bg:
    mov x0, x21
    mov w1, #460
    sub w2, w22, #1
    mov w3, #94
    mov w4, #17
    call fb_fill_rect
    movz w5, #0x7681    // mov r9d, DT_DIM
    movk w5, #0xff6e, lsl #16
    mov w8, #32    // mov eax, LFLAG_MONO
    ldr w14, [x20, #-84]
    tst w14, #0x8
    b.eq dt_paint_sys.p_pcl_tx
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
dt_paint_sys.p_pcl_tx:
    mov x0, x21
    mov w1, #471
    mov w2, w22
    adrp x3, s_cpu_pclmul
    add x3, x3, :lo12:s_cpu_pclmul
    mov w4, #9
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

    add x28, x28, #328
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal: dt_paint_perf(rdi=state_ptr, esi=y0)
// Renders 6th DevTools sub-tab: Live 10-Stage Chrome-Style Perf Flamegraph,
// Total Pipeline Time, Live Linux Syscall Count & Live VmRSS.
// ============================================================================
dt_paint_perf:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #216    // 6 pushes + 216 + ret = 272 (16B aligned)

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = y0
// [rbp - 64]  = track_x (132)
// [rbp - 68]  = track_w
// [rbp - 76]  = total_us (qword)
// [rbp - 84]  = cum_us (qword)
// [rbp - 88]  = stage_idx (0..9)
// [rbp - 92]  = row_y
// [rbp - 224] = fmt_buf[128]
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    mov w14, #132
    str w14, [x20, #-64]
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, #260
    cmp w8, #120
    b.ge dt_paint_perf.tw_ok
    mov w8, #120
dt_paint_perf.tw_ok:
    str w8, [x20, #-68]

// Sum all 10 stage durations (BS_PERF_DNS_US .. BS_PERF_PAINT_US)
    mov w8, #0
    mov w3, #0
dt_paint_perf.sum_loop:
    cmp w3, #10
    b.ge dt_paint_perf.sum_done
    add x16, x19, x3, lsl #2    // mov edx, [rbx + BS_PERF_DNS_US + rcx * 4]
    ldr w2, [x16, #4072]
    add x8, x8, x2
    add w3, w3, #1
    b dt_paint_perf.sum_loop
dt_paint_perf.sum_done:
    str x8, [x20, #-76]    // real total_us (may be 0)

// Sub-header left: "Pipeline Perf Flamegraph"
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-60]
    add w2, w2, #34
    adrp x3, s_perf_hdr
    add x3, x3, :lo12:s_perf_hdr
    mov w4, #24
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Sub-header right summary: "Total: <T> us | Syscalls: <S> | VmRSS: <R> KB"
    sub x24, x20, #224
    mov x0, x24
    adrp x1, s_perf_tot
    add x1, x1, :lo12:s_perf_tot
    mov w2, #7
    call mem_copy
    add x24, x24, #7

    ldr x0, [x20, #-76]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_perf_us
    add x1, x1, :lo12:s_perf_us
    mov w2, #3
    call mem_copy
    add x24, x24, #3

    mov x0, x24
    adrp x1, s_perf_sys
    add x1, x1, :lo12:s_perf_sys
    mov w2, #13
    call mem_copy
    add x24, x24, #13

    adrp x16, g_sys_syscall_count
    ldr x0, [x16, :lo12:g_sys_syscall_count]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_perf_rss
    add x1, x1, :lo12:s_perf_rss
    mov w2, #10
    call mem_copy
    add x24, x24, #10

    ldr x0, [x19, #1648]    // mov rdi, [rbx + BS_RSS_KB]
    cbnz x0, dt_paint_perf.rss_ok
    call sys_get_rss_kb
    mov x0, x8
dt_paint_perf.rss_ok:
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_sys_kb_suf
    add x1, x1, :lo12:s_sys_kb_suf
    mov w2, #3
    call mem_copy
    add x24, x24, #3

    sub x3, x20, #224
    sub x24, x24, x3    // len
    mov w8, w24
    lsl w8, w8, #3
    ldr w1, [x21, #16]    // mov esi, [r12 + FB_WIDTH]
    sub w1, w1, w8
    sub w1, w1, #14
    cmp w1, #220
    b.ge dt_paint_perf.sum_x_ok
    mov w1, #220
dt_paint_perf.sum_x_ok:
    mov x0, x21
    ldr w2, [x20, #-60]
    add w2, w2, #34
    sub x3, x20, #224
    mov w4, w24
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Divider at y0 + 52
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-60]
    add w2, w2, #52
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Draw 10 horizontal flamegraph bars (row_y = y0 + 56 + i * 21)
    str xzr, [x20, #-84]    // cum_us = 0
    str wzr, [x20, #-88]    // stage_idx = 0

dt_paint_perf.stage_loop:
    ldr w22, [x20, #-88]
    cmp w22, #10
    b.ge dt_paint_perf.perf_done

    mov w8, w22
    mov w13, #21
    mul w8, w8, w13
    ldr w15, [x20, #-60]
    add w8, w8, w15
    add w8, w8, #56
    str w8, [x20, #-92]    // row_y

// Alternating subtle row tint
    tst w22, #0x1
    b.eq dt_paint_perf.p_no_alt
    mov x0, x21
    mov w1, #0
    sub w2, w8, #2
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #20
    movz w5, #0x1720    // mov r9d, DT_ROW_ALT
    movk w5, #0xff12, lsl #16
    call fb_fill_rect
dt_paint_perf.p_no_alt:

// Stage label at x = 12
    adrp x3, s_perf_name_len
    add x3, x3, :lo12:s_perf_name_len
    ldrb w4, [x3, x22]
    mov w8, w22
    mov w13, #12
    mul w8, w8, w13
    adrp x3, s_perf_names
    add x3, x3, :lo12:s_perf_names
    add x3, x3, x8
    mov x0, x21
    mov w1, #12
    ldr w2, [x20, #-92]
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Background bar track
    mov x0, x21
    ldr w1, [x20, #-64]
    ldr w2, [x20, #-92]
    add w2, w2, #1
    ldr w3, [x20, #-68]
    mov w4, #14
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Duration in us for this stage
    add x16, x19, x22, lsl #2    // mov r14d, [rbx + BS_PERF_DNS_US + r13 * 4]
    ldr w23, [x16, #4072]
    cbz w23, dt_paint_perf.p_fmt_dur

// Compute proportional flamegraph bar position & width
    ldr x3, [x20, #-76]
    cbnz x3, dt_paint_perf.p_tot_nz
    mov w3, #1
dt_paint_perf.p_tot_nz:
    ldrsw x24, [x20, #-68]    // track_w

// bar_x_off = (cum_us * track_w) / total_us
    ldr x8, [x20, #-84]
    mul x8, x24, x8
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    mov w4, w8    // x_off
    cmp w4, w24
    b.lt dt_paint_perf.px_ok
    sub w4, w24, #4
dt_paint_perf.px_ok:

// bar_w = max(4, (dur_us * track_w) / total_us)
    mov w8, w23
    mul x8, x24, x8
    mov w2, #0
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    cmp w8, #4
    b.ge dt_paint_perf.pw_min
    mov w8, #4
dt_paint_perf.pw_min:
// Clamp x_off + bar_w <= track_w
    mov w2, w24
    sub w2, w2, w4
    cmp w8, w2
    b.le dt_paint_perf.pw_ok
    mov w8, w2
dt_paint_perf.pw_ok:
    cmp w8, #0
    b.le dt_paint_perf.p_adv_cum

// Draw colored flamegraph bar
    adrp x3, s_perf_colors
    add x3, x3, :lo12:s_perf_colors
    ldr w5, [x3, x22, lsl #2]
    mov x0, x21
    ldr w1, [x20, #-64]
    add w1, w1, w4
    ldr w2, [x20, #-92]
    add w2, w2, #1
    mov w3, w8
    mov w4, #14
    call fb_fill_rect

dt_paint_perf.p_adv_cum:
    mov w8, w23
    ldr x14, [x20, #-84]
    add x14, x14, x8
    str x14, [x20, #-84]

// Format exact duration on right: "<N> us" or "<ms>.<d> ms"
dt_paint_perf.p_fmt_dur:
    sub x24, x20, #224
    cmp w23, #1000
    b.hs dt_paint_perf.p_dur_ms
    mov w0, w23
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    mov w14, #32
    strb w14, [x24]
    mov w14, #117
    strb w14, [x24, #1]
    mov w14, #115
    strb w14, [x24, #2]
    add x24, x24, #3
    b dt_paint_perf.p_draw_dur
dt_paint_perf.p_dur_ms:
    mov w8, w23
    mov w2, #0
    mov w3, #1000
    mov w15, w3    // eax = ms, edx = rem_us (0..999)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str x2, [x28, #-8]!
    sub x28, x28, #8
    mov w0, w8
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8
    add x28, x28, #8
    ldr x8, [x28], #8    // rem_us
    mov w2, #0
    mov w3, #100
    mov w15, w3    // eax = tenths (0..9)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w14, #46
    strb w14, [x24]
    add w14, w8, #48
    bfi x8, x14, #0, #8
    strb w8, [x24, #1]
    mov w14, #32
    strb w14, [x24, #2]
    mov w14, #109
    strb w14, [x24, #3]
    mov w14, #115
    strb w14, [x24, #4]
    add x24, x24, #5

dt_paint_perf.p_draw_dur:
    sub x3, x20, #224
    sub x24, x24, x3
    mov x0, x21
    ldr w1, [x20, #-64]
    ldr w15, [x20, #-68]
    add w1, w1, w15
    add w1, w1, #10
    ldr w2, [x20, #-92]
    mov w4, w24
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    cbz w23, dt_paint_perf.p_d_col
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
dt_paint_perf.p_d_col:
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr w14, [x20, #-88]
    add w14, w14, #1
    str w14, [x20, #-88]
    b dt_paint_perf.stage_loop

dt_paint_perf.perf_done:
    add x28, x28, #216
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// devtools_pick_node_at(rdi=state_ptr, esi=win_x, edx=win_y, ecx=vp_y0) -> eax
// Hit-tests the smallest-area LayoutItem containing (win_x, doc_y) and returns
// its DOM node_idx (or -1 if none).
// ============================================================================
devtools_pick_node_at:
    cbz x0, devtools_pick_node_at.none
    cmp w2, w3
    b.lt devtools_pick_node_at.none

    ldr x4, [x0, #288]    // mov r8, [rdi + BS_LAYOUT + LAY_ITEMS_PTR]
    ldr w5, [x0, #296]    // mov r9d, [rdi + BS_LAYOUT + LAY_ITEM_COUNT]
    cbz x4, devtools_pick_node_at.none
    cmp w5, #0
    b.le devtools_pick_node_at.none

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!

// doc_y = win_y - vp_y0 + BS_SCROLL_Y
    mov w9, w2
    sub w9, w9, w3
    ldr w15, [x0, #1584]    // add r10d, [rdi + BS_SCROLL_Y]
    add w9, w9, w15

    ldr w10, [x0, #32]    // mov r11d, [rdi + BS_DOC + DOC_NODE_COUNT]
    mov w8, #-1    // best_node = -1
    mov x19, #0x7fffffffffffffff    // best_area
    mov w21, #0    // i = 0

devtools_pick_node_at.scan:
    cmp w21, w5
    b.ge devtools_pick_node_at.done
    sxtw x2, w21
    lsl x2, x2, #6    // * LITEM_SIZE (64)
    add x22, x4, x2

    ldr w3, [x22, #48]    // mov ecx, [r13 + LITEM_NODE_IDX]
    cmp w3, #0
    b.mi devtools_pick_node_at.next
    cmp w3, w10
    b.ge devtools_pick_node_at.next

    ldr w2, [x22, #12]    // mov edx, [r13 + LITEM_W]
    cmp w2, #0
    b.le devtools_pick_node_at.next
    ldr w3, [x22, #16]    // mov ecx, [r13 + LITEM_H]
    cmp w3, #0
    b.le devtools_pick_node_at.next

// Check X containment: LITEM_X <= win_x < LITEM_X + LITEM_W
    ldr w15, [x22, #4]    // cmp esi, [r13 + LITEM_X]
    cmp w1, w15
    b.lt devtools_pick_node_at.next
    ldr w0, [x22, #4]    // mov edi, [r13 + LITEM_X]
    add w0, w0, w2
    cmp w1, w0
    b.ge devtools_pick_node_at.next

// Check Y containment: LITEM_Y <= doc_y < LITEM_Y + LITEM_H
    ldr w15, [x22, #8]    // cmp r10d, [r13 + LITEM_Y]
    cmp w9, w15
    b.lt devtools_pick_node_at.next
    ldr w0, [x22, #8]    // mov edi, [r13 + LITEM_Y]
    add w0, w0, w3
    cmp w9, w0
    b.ge devtools_pick_node_at.next

// area = w * h; prefer smallest area (<= so deeper/later wins ties)
    sxtw x2, w2
    sxtw x3, w3
    mul x2, x3, x2
    cmp x2, x19
    b.hi devtools_pick_node_at.next
    mov x19, x2
    ldr w8, [x22, #48]    // mov eax, [r13 + LITEM_NODE_IDX]

devtools_pick_node_at.next:
    add w21, w21, #1
    b devtools_pick_node_at.scan

devtools_pick_node_at.done:
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
devtools_pick_node_at.none:
    mov w8, #-1
    return

// ============================================================================
// Internal: dt_fill_band(rdi=fb_ptr, rsi=outer4_ptr, rdx=inner4_ptr, ecx=color)
// Fills the 4 non-overlapping strips between outer [x,y,w,h] and inner [x,y,w,h]
// so alpha-blended box-model layers never double-blend over inner layers.
// ============================================================================
dt_fill_band:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #24    // 6 pushes + 24 + ret = 80 (16B aligned)

    mov x19, x0    // fb
    mov x21, x1    // outer ptr
    mov x22, x2    // inner ptr
    mov w23, w3    // color

    ldr w8, [x21, #8]    // ow
    cmp w8, #0
    b.le dt_fill_band.fb_done
    ldr w3, [x21, #12]    // oh
    cmp w3, #0
    b.le dt_fill_band.fb_done

// If inner rect is empty (iw<=0 || ih<=0), fill full outer rect
    ldr w14, [x22, #8]
    cmp w14, #0
    b.le dt_fill_band.fill_full
    ldr w14, [x22, #12]
    cmp w14, #0
    b.le dt_fill_band.fill_full

// Top strip: (ox, oy, ow, iy - oy)
    ldr w4, [x22, #4]
    ldr w15, [x21, #4]
    subs w4, w4, w15
    b.le dt_fill_band.chk_bot
    mov x0, x19
    ldr w1, [x21]
    ldr w2, [x21, #4]
    ldr w3, [x21, #8]
    mov w5, w23
    call fb_fill_rect

dt_fill_band.chk_bot:
// Bottom strip: (ox, iy + ih, ow, (oy + oh) - (iy + ih))
    ldr w2, [x22, #4]
    ldr w15, [x22, #12]    // iy2
    add w2, w2, w15
    ldr w4, [x21, #4]
    ldr w15, [x21, #12]    // oy2
    add w4, w4, w15
    subs w4, w4, w2
    b.le dt_fill_band.chk_left
    mov x0, x19
    ldr w1, [x21]
    ldr w3, [x21, #8]
    mov w5, w23
    call fb_fill_rect

dt_fill_band.chk_left:
// Left strip: (ox, iy, ix - ox, ih)
    ldr w3, [x22]
    ldr w15, [x21]
    subs w3, w3, w15
    b.le dt_fill_band.chk_right
    mov x0, x19
    ldr w1, [x21]
    ldr w2, [x22, #4]
    ldr w4, [x22, #12]
    mov w5, w23
    call fb_fill_rect

dt_fill_band.chk_right:
// Right strip: (ix + iw, iy, (ox + ow) - (ix + iw), ih)
    ldr w1, [x22]
    ldr w15, [x22, #8]    // ix2
    add w1, w1, w15
    ldr w3, [x21]
    ldr w15, [x21, #8]    // ox2
    add w3, w3, w15
    subs w3, w3, w1
    b.le dt_fill_band.fb_done
    mov x0, x19
    ldr w2, [x22, #4]
    ldr w4, [x22, #12]
    mov w5, w23
    call fb_fill_rect
    b dt_fill_band.fb_done

dt_fill_band.fill_full:
    mov x0, x19
    ldr w1, [x21]
    ldr w2, [x21, #4]
    ldr w3, [x21, #8]
    ldr w4, [x21, #12]
    mov w5, w23
    call fb_fill_rect

dt_fill_band.fb_done:
    add x28, x28, #24
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// devtools_paint_picker_overlay(rdi=state_ptr, esi=vp_y0, edx=vp_h)
// Paints Chrome's 4-layer translucent box-model overlay (Orange margin, Yellow
// border, Green padding, Blue content) + floating dark <tag>#id.class WxH tooltip.
// ============================================================================
devtools_paint_picker_overlay:
    cbz x0, devtools_paint_picker_overlay.po_ret
    // cmp dword [rdi + BS_PICKER_ACTIVE], 0
    ldr w14, [x0, #4048]
    cbz w14, devtools_paint_picker_overlay.po_ret
    ldr w8, [x0, #4052]    // mov eax, [rdi + BS_PICKER_NODE]
    cmp w8, #0
    b.mi devtools_paint_picker_overlay.po_ret
    ldr w15, [x0, #32]    // cmp eax, [rdi + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.ge devtools_paint_picker_overlay.po_ret
    cmp w2, #0
    b.le devtools_paint_picker_overlay.po_ret

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #344    // 6 pushes + 344 + ret = 400 (16B aligned)

// Stack layout:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = fb_ptr
// [rbp - 60]  = vp_y0
// [rbp - 64]  = vp_h
// [rbp - 68]  = node_idx
// [rbp - 76]  = node_ptr
// [rbp - 84]  = attr_vp
// [rbp - 92]  = attr_vl
// [rbp - 112] = margin_rect[4 dwords]
// [rbp - 128] = border_rect[4 dwords]
// [rbp - 144] = pad_rect[4 dwords]
// [rbp - 160] = content_rect[4 dwords]
// [rbp - 176] = bt, br, bb, bl (4 dwords)
// [rbp - 320] = tip_buf[144]
    str x0, [x20, #-48]
    str w1, [x20, #-60]
    str w2, [x20, #-64]
    str w8, [x20, #-68]
    mov x19, x0
    add x21, x19, #256    // lea r12, [rbx + BS_FB]
    str x21, [x20, #-56]

    ldr x4, [x19, #288]    // mov r8, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    ldr w5, [x19, #296]    // mov r9d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]
    cbz x4, devtools_paint_picker_overlay.po_done
    cmp w5, #0
    b.le devtools_paint_picker_overlay.po_done

// Union bounding rect of all LayoutItems belonging to node_idx
    mov w9, #0x7fffffff    // min_x
    mov w10, #0x7fffffff    // min_y
    mov w22, #0x80000000    // max_x
    mov w23, #0x80000000    // max_y
    mov w24, #0    // found = 0
    mov w3, #0    // i = 0
devtools_paint_picker_overlay.po_find:
    cmp w3, w5
    b.ge devtools_paint_picker_overlay.po_find_done
    sxtw x2, w3
    lsl x2, x2, #6
    add x16, x4, x2    // cmp [r8 + rdx + LITEM_NODE_IDX], eax
    ldr w14, [x16, #48]
    cmp w14, w8
    b.ne devtools_paint_picker_overlay.po_f_next
    add x16, x4, x2    // cmp dword [r8 + rdx + LITEM_W], 0
    ldr w14, [x16, #12]
    cmp w14, #0
    b.le devtools_paint_picker_overlay.po_f_next
    add x16, x4, x2    // cmp dword [r8 + rdx + LITEM_H], 0
    ldr w14, [x16, #16]
    cmp w14, #0
    b.le devtools_paint_picker_overlay.po_f_next
    mov w24, #1
    add x16, x4, x2    // mov edi, [r8 + rdx + LITEM_X]
    ldr w0, [x16, #4]
    cmp w0, w9
    csel w9, w0, w9, lt
    add x16, x4, x2    // add edi, [r8 + rdx + LITEM_W]
    ldr w15, [x16, #12]
    add w0, w0, w15
    cmp w0, w22
    csel w22, w0, w22, gt
    add x16, x4, x2    // mov edi, [r8 + rdx + LITEM_Y]
    ldr w0, [x16, #8]
    cmp w0, w10
    csel w10, w0, w10, lt
    add x16, x4, x2    // add edi, [r8 + rdx + LITEM_H]
    ldr w15, [x16, #16]
    add w0, w0, w15
    cmp w0, w23
    csel w23, w0, w23, gt
devtools_paint_picker_overlay.po_f_next:
    add w3, w3, #1
    b devtools_paint_picker_overlay.po_find

devtools_paint_picker_overlay.po_find_done:
    cbz w24, devtools_paint_picker_overlay.po_done

// Convert doc coords -> screen coords for border_rect
    ldr w15, [x19, #1584]    // sub r11d, [rbx + BS_SCROLL_Y]
    sub w10, w10, w15
    ldr w15, [x20, #-60]    // sy = min_y - scroll_y + vp_y0
    add w10, w10, w15
    sub w22, w22, w9    // bw
    sub w23, w23, w10
    ldr w15, [x19, #1584]    // sub r14d, [rbx + BS_SCROLL_Y]
    sub w23, w23, w15
    ldr w15, [x20, #-60]    // bh = max_y - min_y (wait: recalc cleanly!)
    add w23, w23, w15
// Let's recompute bh = (max_y - scroll + vp_y0) - sy = exact!
// Actually compute sy_end = max_y - scroll + vp_y0, then bh = sy_end - sy:
// Restore from original: above did r14d -= r11d; r14d -= scroll; r14d += vp_y0
// Wait: r11d = min_y - scroll + vp_y0, so max_y - (min_y - scroll + vp_y0) - scroll + vp_y0 = max_y - min_y!
// Double check: (max_y - min_y + scroll - vp_y0) - scroll + vp_y0 = max_y - min_y! Exact!
    cmp w22, #0
    b.le devtools_paint_picker_overlay.po_done
    cmp w23, #0
    b.le devtools_paint_picker_overlay.po_done

    str w9, [x20, #-128]    // border.x
    str w10, [x20, #-124]    // border.y
    str w22, [x20, #-120]    // border.w
    str w23, [x20, #-116]    // border.h

// Fetch DomNode* & CssExt*
    ldr x8, [x19, #24]    // mov rax, [rbx + BS_DOC + DOC_NODES_PTR]
    cbz x8, devtools_paint_picker_overlay.po_done
    ldrsw x24, [x20, #-68]
    lsl x24, x24, #7
    add x24, x24, x8
    str x24, [x20, #-76]

// Extract border widths (bt, br, bb, bl) from css_get_ext or SFLAG_HAS_BORDER
    ldr w0, [x20, #-68]
    call css_get_ext
    mov w4, #0    // bt
    mov w5, #0    // br
    mov w9, #0    // bb
    mov w10, #0    // bl
    cbz x8, devtools_paint_picker_overlay.chk_bdr_flag
    ldr w4, [x8, #108]    // mov r8d, [rax + CE_BT_W]
    ldr w5, [x8, #112]    // mov r9d, [rax + CE_BR_W]
    ldr w9, [x8, #116]    // mov r10d, [rax + CE_BB_W]
    ldr w10, [x8, #120]    // mov r11d, [rax + CE_BL_W]
    mov w3, w4
    orr w3, w3, w5
    orr w3, w3, w9
    orr w3, w3, w10
    cmp w3, #0
    b.ne devtools_paint_picker_overlay.bdr_ok
    ldr w3, [x8, #8]    // mov ecx, [rax + CE_BORDER_W]
    cmp w3, #0
    b.le devtools_paint_picker_overlay.chk_bdr_flag
    mov w4, w3
    mov w5, w3
    mov w9, w3
    mov w10, w3
    b devtools_paint_picker_overlay.bdr_ok
devtools_paint_picker_overlay.chk_bdr_flag:
    ldrb w14, [x24, #61]    // test byte [r15 + NODE_STYLE_FLAGS], SFLAG_HAS_BORDER
    tst w14, #0x8
    b.eq devtools_paint_picker_overlay.bdr_ok
    mov w4, #1
    mov w5, #1
    mov w9, #1
    mov w10, #1
devtools_paint_picker_overlay.bdr_ok:
    str w4, [x20, #-176]    // bt
    str w5, [x20, #-172]    // br
    str w9, [x20, #-168]    // bb
    str w10, [x20, #-164]    // bl

// Compute margin_rect from border_rect + clamped margins
    ldr w8, [x24, #68]    // mov eax, [r15 + NODE_STYLE_M_TOP]
    cmp w8, #0
    b.pl devtools_paint_picker_overlay.mt_ok
    mov w8, #0
devtools_paint_picker_overlay.mt_ok:
    ldr w3, [x24, #72]    // mov ecx, [r15 + NODE_STYLE_M_BOT]
    cmp w3, #0
    b.pl devtools_paint_picker_overlay.mb_ok
    mov w3, #0
devtools_paint_picker_overlay.mb_ok:
    ldr w2, [x24, #76]    // mov edx, [r15 + NODE_STYLE_M_LEFT]
    cmp w2, #0
    b.pl devtools_paint_picker_overlay.ml_ok
    mov w2, #0
devtools_paint_picker_overlay.ml_ok:
    ldr w1, [x24, #80]    // mov esi, [r15 + NODE_STYLE_M_RIGHT]
    cmp w1, #0
    b.pl devtools_paint_picker_overlay.mr_ok
    mov w1, #0
devtools_paint_picker_overlay.mr_ok:
    ldr w0, [x20, #-128]
    sub w0, w0, w2
    str w0, [x20, #-112]    // margin.x
    ldr w0, [x20, #-124]
    sub w0, w0, w8
    str w0, [x20, #-108]    // margin.y
    ldr w0, [x20, #-120]
    add w0, w0, w2
    add w0, w0, w1
    str w0, [x20, #-104]    // margin.w
    ldr w0, [x20, #-116]
    add w0, w0, w8
    add w0, w0, w3
    str w0, [x20, #-100]    // margin.h

// Compute pad_rect = border_rect inset by (bt, br, bb, bl)
    ldr w8, [x20, #-128]
    ldr w15, [x20, #-164]    // + bl
    add w8, w8, w15
    str w8, [x20, #-144]
    ldr w8, [x20, #-124]
    ldr w15, [x20, #-176]    // + bt
    add w8, w8, w15
    str w8, [x20, #-140]
    ldr w8, [x20, #-120]
    ldr w15, [x20, #-164]
    sub w8, w8, w15
    ldr w15, [x20, #-172]
    subs w8, w8, w15
    b.pl devtools_paint_picker_overlay.pw_ok
    mov w8, #0
devtools_paint_picker_overlay.pw_ok:
    str w8, [x20, #-136]
    ldr w8, [x20, #-116]
    ldr w15, [x20, #-176]
    sub w8, w8, w15
    ldr w15, [x20, #-168]
    subs w8, w8, w15
    b.pl devtools_paint_picker_overlay.ph_ok
    mov w8, #0
devtools_paint_picker_overlay.ph_ok:
    str w8, [x20, #-132]

// Compute content_rect = pad_rect inset by (pt, pr, pb, pl)
    ldr w8, [x24, #84]    // mov eax, [r15 + NODE_STYLE_P_TOP]
    cmp w8, #0
    b.pl devtools_paint_picker_overlay.pt_ok
    mov w8, #0
devtools_paint_picker_overlay.pt_ok:
    ldr w3, [x24, #88]    // mov ecx, [r15 + NODE_STYLE_P_BOT]
    cmp w3, #0
    b.pl devtools_paint_picker_overlay.pb_ok
    mov w3, #0
devtools_paint_picker_overlay.pb_ok:
    ldr w2, [x24, #92]    // mov edx, [r15 + NODE_STYLE_P_LEFT]
    cmp w2, #0
    b.pl devtools_paint_picker_overlay.pl_ok
    mov w2, #0
devtools_paint_picker_overlay.pl_ok:
    ldr w1, [x24, #96]    // mov esi, [r15 + NODE_STYLE_P_RIGHT]
    cmp w1, #0
    b.pl devtools_paint_picker_overlay.pr_ok
    mov w1, #0
devtools_paint_picker_overlay.pr_ok:
    ldr w0, [x20, #-144]
    add w0, w0, w2
    str w0, [x20, #-160]
    ldr w0, [x20, #-140]
    add w0, w0, w8
    str w0, [x20, #-156]
    ldr w0, [x20, #-136]
    sub w0, w0, w2
    subs w0, w0, w1
    b.pl devtools_paint_picker_overlay.cw_ok
    mov w0, #0
devtools_paint_picker_overlay.cw_ok:
    str w0, [x20, #-152]
    ldr w0, [x20, #-132]
    sub w0, w0, w8
    subs w0, w0, w3
    b.pl devtools_paint_picker_overlay.ch_ok
    mov w0, #0
devtools_paint_picker_overlay.ch_ok:
    str w0, [x20, #-148]

// Clip strictly to viewport [0..FB_WIDTH, vp_y0..vp_y0+vp_h]
    mov x0, x21
    mov w1, #0
    ldr w2, [x20, #-60]
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    ldr w4, [x20, #-64]
    call fb_set_clip

// Layer 1: Orange margin band
    mov x0, x21
    sub x1, x20, #112
    sub x2, x20, #128
    movz w3, #0x7e22    // mov ecx, DT_BM_MARGIN
    movk w3, #0x70e6, lsl #16
    call dt_fill_band

// Layer 2: Yellow border band
    mov x0, x21
    sub x1, x20, #128
    sub x2, x20, #144
    movz w3, #0xc40f    // mov ecx, DT_BM_BORDER
    movk w3, #0x70f1, lsl #16
    call dt_fill_band

// Layer 3: Green padding band
    mov x0, x21
    sub x1, x20, #144
    sub x2, x20, #160
    movz w3, #0xcc71    // mov ecx, DT_BM_PAD
    movk w3, #0x702e, lsl #16
    call dt_fill_band

// Layer 4: Blue inner content box
    mov x0, x21
    ldr w1, [x20, #-160]
    ldr w2, [x20, #-156]
    ldr w3, [x20, #-152]
    ldr w4, [x20, #-148]
    movz w5, #0x98db    // mov r9d, DT_BM_CONTENT
    movk w5, #0x7034, lsl #16
    call fb_fill_rect

// --- Build floating tooltip string: "<tag>#id.class  WxH" ---
    sub x23, x20, #320    // write cursor
    ldr x24, [x20, #-76]
    ldr w0, [x24, #4]    // mov edi, [r15 + NODE_TAG_ID]
    call dom_tag_name
    mov x22, x8
    mov x0, x8
    call str_len
    cmp w8, #20
    b.le devtools_paint_picker_overlay.tt_tl_ok
    mov w8, #20
devtools_paint_picker_overlay.tt_tl_ok:
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x23
    mov x1, x22
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    add x23, x23, x8

// Optional #id
    str xzr, [x20, #-84]
    str xzr, [x20, #-92]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr w1, [x20, #-68]
    adrp x2, s_attr_id
    add x2, x2, :lo12:s_attr_id
    mov w3, #2
    sub x4, x20, #84
    sub x5, x20, #92
    call dom_get_attr
    cbz w8, devtools_paint_picker_overlay.tt_cls
    ldr x8, [x20, #-92]
    cmp x8, #0
    b.le devtools_paint_picker_overlay.tt_cls
    cmp x8, #24
    b.le devtools_paint_picker_overlay.tt_idl_ok
    mov w8, #24
devtools_paint_picker_overlay.tt_idl_ok:
    mov w14, #35
    strb w14, [x23]
    add x23, x23, #1
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x23
    ldr x1, [x20, #-84]
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    add x23, x23, x8

// Optional .class
devtools_paint_picker_overlay.tt_cls:
    str xzr, [x20, #-84]
    str xzr, [x20, #-92]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    ldr w1, [x20, #-68]
    adrp x2, s_attr_class
    add x2, x2, :lo12:s_attr_class
    mov w3, #5
    sub x4, x20, #84
    sub x5, x20, #92
    call dom_get_attr
    cbz w8, devtools_paint_picker_overlay.tt_dim
    ldr x8, [x20, #-92]
    cmp x8, #0
    b.le devtools_paint_picker_overlay.tt_dim
    cmp x8, #24
    b.le devtools_paint_picker_overlay.tt_cl_ok
    mov w8, #24
devtools_paint_picker_overlay.tt_cl_ok:
    mov w14, #46
    strb w14, [x23]
    add x23, x23, #1
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x23
    ldr x1, [x20, #-84]
    mov w2, w8
    call mem_copy
    add x28, x28, #8
    ldr x8, [x28], #8
    add x23, x23, x8

// "  WxH"
devtools_paint_picker_overlay.tt_dim:
    mov w14, #32
    strb w14, [x23]
    mov w14, #32
    strb w14, [x23, #1]
    add x23, x23, #2
    ldr w0, [x20, #-120]
    mov x1, x23
    call u64_to_dec
    add x23, x23, x8
    mov w14, #120
    strb w14, [x23]
    add x23, x23, #1
    ldr w0, [x20, #-116]
    mov x1, x23
    call u64_to_dec
    add x23, x23, x8

    sub x3, x20, #320
    sub x23, x23, x3    // tip_len
    mov w22, w23
    lsl w22, w22, #3
    add w22, w22, #16    // tip_w = len * 8 + 16

// Position tooltip above margin box, or below if clipped at top
    ldr w9, [x20, #-128]    // tip_x = border.x
    ldr w8, [x21, #16]    // mov eax, [r12 + FB_WIDTH]
    sub w8, w8, w22
    sub w8, w8, #4
    cmp w9, w8
    b.le devtools_paint_picker_overlay.tx_r_ok
    mov w9, w8
devtools_paint_picker_overlay.tx_r_ok:
    cmp w9, #4
    b.ge devtools_paint_picker_overlay.tx_l_ok
    mov w9, #4
devtools_paint_picker_overlay.tx_l_ok:

    ldr w10, [x20, #-108]    // margin.y
    sub w10, w10, #26
    ldr w8, [x20, #-60]
    add w8, w8, #4
    cmp w10, w8
    b.ge devtools_paint_picker_overlay.ty_ok
    ldr w10, [x20, #-108]
    ldr w15, [x20, #-100]
    add w10, w10, w15
    add w10, w10, #4
    ldr w8, [x20, #-60]
    ldr w15, [x20, #-64]
    add w8, w8, w15
    sub w8, w8, #26
    cmp w10, w8
    b.le devtools_paint_picker_overlay.ty_ok
    mov w10, w8
devtools_paint_picker_overlay.ty_ok:

// Draw floating dark tooltip (#161B22) + #30363D border + crisp text
    stp x10, x9, [x28, #-16]!
    mov x0, x21
    mov w1, w9
    mov w2, w10
    mov w3, w22
    mov w4, #22
    movz w5, #0x1b22    // mov r9d, DT_TIP_BG
    movk w5, #0xf216, lsl #16
    call fb_fill_rect

    mov x0, x21
    ldr w1, [x28, #8]
    ldr w2, [x28]
    mov w3, w22
    mov w4, #22
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    call fb_draw_rect_outline

    mov x0, x21
    ldr w1, [x28, #8]
    add w1, w1, #8
    ldr w2, [x28]
    add w2, w2, #4
    sub x3, x20, #320
    mov w4, w23
    movz w5, #0xc0ff    // mov r9d, DT_TAG_BLUE
    movk w5, #0xff79, lsl #16
    sub x28, x28, #16
    mov x14, #33    // mov qword [rsp], LFLAG_MONO | LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    ldp x10, x9, [x28], #16

    mov x0, x21
    call fb_clear_clip

devtools_paint_picker_overlay.po_done:
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
devtools_paint_picker_overlay.po_ret:
    return

// ============================================================================
// devtools_paint(rdi=state_ptr)
// Paints the full F12 split-pane DevTools drawer (picker + 6 sub-tabs + active pane).
// ============================================================================
devtools_paint:
    // cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x0, #3492]
    cbz w14, devtools_paint.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // 120 % 16 == 8 -> aligned after 6 pushes

// Locals:
// [rbp - 48]  = y0 (dword)
// [rbp - 56]  = cur_ptr (qword)
// [rbp - 152] = hdr_buf[96]
    mov x19, x0    // state_ptr
    add x21, x19, #256    // lea r12, [rbx + BS_FB]  ; fb_ptr

    ldr w22, [x21, #20]    // mov r13d, [r12 + FB_HEIGHT]
    sub w22, w22, #302    // sub r13d, CHROME_BOT_H + DEVTOOLS_H
    cmp w22, #74    // cmp r13d, CHROME_HEADER_H
    b.ge devtools_paint.y0_ok
    mov w22, #74    // mov r13d, CHROME_HEADER_H
devtools_paint.y0_ok:
    str w22, [x20, #-48]

// 1. Pane dark background
    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #276    // mov r8d, DEVTOOLS_H
    movz w5, #0x1117    // mov r9d, DT_BG
    movk w5, #0xff0d, lsl #16
    call fb_fill_rect

// 2. 2px blue top splitter bar
    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

// 3. Sub-tab header bar (y0 + 2 .. y0 + 30)
    mov x0, x21
    mov w1, #0
    add w2, w22, #2
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #28
    movz w5, #0x1b22    // mov r9d, DT_HDR_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Header bottom 1px border
    mov x0, x21
    mov w1, #0
    add w2, w22, #29
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, DT_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// 4. Far-left Inspect Picker toggle button [+] (x=8..34) + 6 sub-tabs
    movz w5, #0x1117    // mov r9d, DT_BG
    movk w5, #0xff0d, lsl #16
    // cmp dword [rbx + BS_PICKER_ACTIVE], 0
    ldr w14, [x19, #4048]
    cbz w14, devtools_paint.pk_bg_ok
    movz w5, #0x2d42    // mov r9d, DT_SEL_BG
    movk w5, #0xff1c, lsl #16
devtools_paint.pk_bg_ok:
    mov x0, x21
    mov w1, #8
    add w2, w22, #5
    mov w3, #28
    mov w4, #20
    call fb_fill_rect
    movz w5, #0x363d    // mov r9d, DT_BORDER
    movk w5, #0xff30, lsl #16
    // cmp dword [rbx + BS_PICKER_ACTIVE], 0
    ldr w14, [x19, #4048]
    cbz w14, devtools_paint.pk_bd_ok
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
devtools_paint.pk_bd_ok:
    mov x0, x21
    mov w1, #8
    add w2, w22, #5
    mov w3, #28
    mov w4, #20
    call fb_draw_rect_outline
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #32    // mov eax, LFLAG_MONO
    // cmp dword [rbx + BS_PICKER_ACTIVE], 0
    ldr w14, [x19, #4048]
    cbz w14, devtools_paint.pk_tx_ok
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    orr w8, w8, #0x1    // or eax, LFLAG_BOLD
devtools_paint.pk_tx_ok:
    mov x0, x21
    mov w1, #10
    add w2, w22, #8
    adrp x3, s_picker_btn
    add x3, x3, :lo12:s_picker_btn
    mov w4, #3
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16

    ldr w23, [x19, #3496]    // mov r14d, [rbx + BS_DEVTOOLS_TAB]

// --- Tab 0: Elements (x=40..124) ---
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    // cmp r14d, DTAB_ELEMENTS
    cbnz w23, devtools_paint.t0_draw
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t0_draw:
    mov x0, x21
    mov w1, #50
    add w2, w22, #8
    adrp x3, s_tab_elements
    add x3, x3, :lo12:s_tab_elements
    mov w4, #8
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    // cmp r14d, DTAB_ELEMENTS
    cbnz w23, devtools_paint.t1
    mov x0, x21
    mov w1, #40
    add w2, w22, #28
    mov w3, #84
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

// --- Tab 1: Network (x=128..206) ---
devtools_paint.t1:
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    cmp w23, #1    // cmp r14d, DTAB_NETWORK
    b.ne devtools_paint.t1_draw
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t1_draw:
    mov x0, x21
    mov w1, #139
    add w2, w22, #8
    adrp x3, s_tab_network
    add x3, x3, :lo12:s_tab_network
    mov w4, #7
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    cmp w23, #1    // cmp r14d, DTAB_NETWORK
    b.ne devtools_paint.t2
    mov x0, x21
    mov w1, #128
    add w2, w22, #28
    mov w3, #78
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

// --- Tab 2: Console (x=210..288) ---
devtools_paint.t2:
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    cmp w23, #2    // cmp r14d, DTAB_CONSOLE
    b.ne devtools_paint.t2_draw
    movz w5, #0xedf3    // mov r9d, DT_TEXT
    movk w5, #0xffe6, lsl #16
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t2_draw:
    mov x0, x21
    mov w1, #221
    add w2, w22, #8
    adrp x3, s_tab_console
    add x3, x3, :lo12:s_tab_console
    mov w4, #7
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    cmp w23, #2    // cmp r14d, DTAB_CONSOLE
    b.ne devtools_paint.t3
    mov x0, x21
    mov w1, #210
    add w2, w22, #28
    mov w3, #78
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, DT_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

// --- Tab 3: JIT (x=292..344) ---
devtools_paint.t3:
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    cmp w23, #3    // cmp r14d, DTAB_JIT
    b.ne devtools_paint.t3_draw
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t3_draw:
    mov x0, x21
    mov w1, #306
    add w2, w22, #8
    adrp x3, s_tab_jit
    add x3, x3, :lo12:s_tab_jit
    mov w4, #3
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    cmp w23, #3    // cmp r14d, DTAB_JIT
    b.ne devtools_paint.t4
    mov x0, x21
    mov w1, #292
    add w2, w22, #28
    mov w3, #52
    mov w4, #2
    movz w5, #0xe787    // mov r9d, DT_ATTR_GREEN
    movk w5, #0xff7e, lsl #16
    call fb_fill_rect

// --- Tab 4: Sys (x=348..400) ---
devtools_paint.t4:
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    cmp w23, #4    // cmp r14d, DTAB_SYS
    b.ne devtools_paint.t4_draw
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t4_draw:
    mov x0, x21
    mov w1, #362
    add w2, w22, #8
    adrp x3, s_tab_sys
    add x3, x3, :lo12:s_tab_sys
    mov w4, #3
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    cmp w23, #4    // cmp r14d, DTAB_SYS
    b.ne devtools_paint.t5
    mov x0, x21
    mov w1, #348
    add w2, w22, #28
    mov w3, #52
    mov w4, #2
    movz w5, #0xc5cf    // mov r9d, DT_CYAN
    movk w5, #0xff39, lsl #16
    call fb_fill_rect

// --- Tab 5: Perf (x=404..464) ---
devtools_paint.t5:
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    mov w8, #0
    cmp w23, #5    // cmp r14d, DTAB_PERF
    b.ne devtools_paint.t5_draw
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    mov w8, #1    // mov eax, LFLAG_BOLD
devtools_paint.t5_draw:
    mov x0, x21
    mov w1, #418
    add w2, w22, #8
    adrp x3, s_tab_perf
    add x3, x3, :lo12:s_tab_perf
    mov w4, #4
    sub x28, x28, #16
    str x8, [x28]
    call fb_draw_text
    add x28, x28, #16
    cmp w23, #5    // cmp r14d, DTAB_PERF
    b.ne devtools_paint.hdr_summary
    mov x0, x21
    mov w1, #404
    add w2, w22, #28
    mov w3, #60
    mov w4, #2
    mov w5, #-22953    // mov r9d, DT_ATTR_ORANGE
    call fb_fill_rect

// 5. Right-side live summary: "DOM: <N> | Reqs: <M>"
devtools_paint.hdr_summary:
    sub x24, x20, #152    // write cursor
    mov x0, x24
    adrp x1, s_dom_pre
    add x1, x1, :lo12:s_dom_pre
    mov w2, #5
    call mem_copy
    add x24, x24, #5

    ldr w0, [x19, #32]    // mov edi, [rbx + BS_DOC + DOC_NODE_COUNT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    mov x0, x24
    adrp x1, s_nodes_mid
    add x1, x1, :lo12:s_nodes_mid
    mov w2, #9
    call mem_copy
    add x24, x24, #9

    ldr w0, [x19, #3520]    // mov edi, [rbx + BS_NETLOG_COUNT]
    mov x1, x24
    call u64_to_dec
    add x24, x24, x8

    sub x3, x20, #152
    sub x24, x24, x3    // total summary len

// Measure summary width in fixed-width monospace (8px/char, immune to TTF metrics)
    mov w8, w24
    lsl w8, w8, #3    // text_w = len * 8
    ldr w1, [x21, #16]    // mov esi, [r12 + FB_WIDTH]
    sub w1, w1, w8
    sub w1, w1, #18    // 18px right margin -> never clips at right edge
    cmp w1, #472
    b.lt devtools_paint.dispatch_tab

    mov x0, x21
    add w2, w22, #8
    sub x3, x20, #152
    mov w4, w24
    movz w5, #0x949e    // mov r9d, DT_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// 6. Dispatch active DevTools sub-tab
devtools_paint.dispatch_tab:
    mov x0, x19
    mov w1, w22
    cmp w23, #1    // cmp r14d, DTAB_NETWORK
    b.eq devtools_paint.call_net
    cmp w23, #2    // cmp r14d, DTAB_CONSOLE
    b.eq devtools_paint.call_con
    cmp w23, #3    // cmp r14d, DTAB_JIT
    b.eq devtools_paint.call_jit
    cmp w23, #4    // cmp r14d, DTAB_SYS
    b.eq devtools_paint.call_sys
    cmp w23, #5    // cmp r14d, DTAB_PERF
    b.eq devtools_paint.call_perf
    call dt_paint_elements
    b devtools_paint.done
devtools_paint.call_net:
    call dt_paint_network
    b devtools_paint.done
devtools_paint.call_con:
    call dt_paint_console
    b devtools_paint.done
devtools_paint.call_jit:
    call dt_paint_jit
    b devtools_paint.done
devtools_paint.call_sys:
    call dt_paint_sys
    b devtools_paint.done
devtools_paint.call_perf:
    call dt_paint_perf

devtools_paint.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
devtools_paint.ret_now:
    return

// ============================================================================
// devtools_handle_click(rdi=state_ptr, rsi=mouse_x, rdx=mouse_y) -> rax (1 handled, 0 outside)
// ============================================================================
devtools_handle_click:
    // cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x0, #3492]
    cbz w14, devtools_handle_click.outside

    ldr w8, [x0, #276]    // mov eax, [rdi + BS_FB + FB_HEIGHT]
    sub w8, w8, #26    // sub eax, CHROME_BOT_H  ; y1
    mov w3, w8
    sub w3, w3, #276    // sub ecx, DEVTOOLS_H  ; y0
    cmp w3, #74    // cmp ecx, CHROME_HEADER_H
    b.ge devtools_handle_click.y0_ok
    mov w3, #74    // mov ecx, CHROME_HEADER_H
devtools_handle_click.y0_ok:
    cmp w2, w3
    b.lt devtools_handle_click.outside
    cmp w2, w8
    b.ge devtools_handle_click.outside

// Inside DevTools pane: clear page/URL focus
    str wzr, [x0, #1592]    // mov dword [rdi + BS_URL_FOCUSED], 0
    mov w14, #-1    // mov dword [rdi + BS_FOCUSED_NODE], -1
    str w14, [x0, #1588]

// Check header sub-tab & picker clicks (y0 .. y0 + 30)
    add w4, w3, #30    // lea r8d, [ecx + DT_HDR_H]
    cmp w2, w4
    b.ge devtools_handle_click.body_click

// Far-left [+] Inspect Picker toggle (8..36)
    cmp w1, #8
    b.lt devtools_handle_click.handled
    cmp w1, #36
    b.ge devtools_handle_click.chk_t0
    ldr w14, [x0, #4048]    // xor dword [rdi + BS_PICKER_ACTIVE], 1
    eor w14, w14, #0x1
    str w14, [x0, #4048]
    // cmp dword [rdi + BS_PICKER_ACTIVE], 0
    ldr w14, [x0, #4048]
    cbnz w14, devtools_handle_click.handled
    mov w14, #-1    // mov dword [rdi + BS_PICKER_NODE], -1
    str w14, [x0, #4052]
    b devtools_handle_click.handled

devtools_handle_click.chk_t0:
// Tab 0: Elements (40..124)
    cmp w1, #40
    b.lt devtools_handle_click.handled
    cmp w1, #124
    b.ge devtools_handle_click.chk_t1
    str wzr, [x0, #3496]    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.chk_t1:
// Tab 1: Network (128..206)
    cmp w1, #128
    b.lt devtools_handle_click.handled
    cmp w1, #206
    b.ge devtools_handle_click.chk_t2
    mov w14, #1    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_NETWORK
    str w14, [x0, #3496]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.chk_t2:
// Tab 2: Console (210..288)
    cmp w1, #210
    b.lt devtools_handle_click.handled
    cmp w1, #288
    b.ge devtools_handle_click.chk_t3
    mov w14, #2    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    str w14, [x0, #3496]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    mov w14, #1    // mov dword [rdi + BS_CONSOLE_FOCUSED], 1
    str w14, [x0, #3504]
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.chk_t3:
// Tab 3: JIT (292..344)
    cmp w1, #292
    b.lt devtools_handle_click.handled
    cmp w1, #344
    b.ge devtools_handle_click.chk_t4
    mov w14, #3    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    str w14, [x0, #3496]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.chk_t4:
// Tab 4: Sys (348..400)
    cmp w1, #348
    b.lt devtools_handle_click.handled
    cmp w1, #400
    b.ge devtools_handle_click.chk_t5
    mov w14, #4    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_SYS
    str w14, [x0, #3496]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.chk_t5:
// Tab 5: Perf (404..464)
    cmp w1, #404
    b.lt devtools_handle_click.handled
    cmp w1, #464
    b.ge devtools_handle_click.handled
    mov w14, #5    // mov dword [rdi + BS_DEVTOOLS_TAB], DTAB_PERF
    str w14, [x0, #3496]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.body_click:
    ldr w14, [x0, #3496]    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    cmp w14, #2
    b.eq devtools_handle_click.focus_con
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    ldr w14, [x0, #3496]
    cbz w14, devtools_handle_click.elem_click
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x0, #3496]    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    cmp w14, #3
    b.ne devtools_handle_click.handled

// --- JIT Tab: Bottom 28px Debugger Control Bar ---
    add w4, w3, #248    // lea r8d, [ecx + DEVTOOLS_H - 28]
    cmp w2, w4
    b.lt devtools_handle_click.jit_row_click
// Button 1: [Breakpoint] (12..120)
    cmp w1, #12
    b.lt devtools_handle_click.handled
    cmp w1, #120
    b.ge devtools_handle_click.dbg_chk_pause
    // cmp dword [rdi + BS_DBG_BP_LINE], 0
    ldr w14, [x0, #4120]
    cbnz w14, devtools_handle_click.dbg_bp_clr
    ldr w8, [x0, #4116]    // mov eax, [rdi + BS_DBG_LINE]
    cbnz w8, devtools_handle_click.dbg_bp_set
    mov w8, #1
devtools_handle_click.dbg_bp_set:
    str w8, [x0, #4120]    // mov [rdi + BS_DBG_BP_LINE], eax
    b devtools_handle_click.handled
devtools_handle_click.dbg_bp_clr:
    str wzr, [x0, #4120]    // mov dword [rdi + BS_DBG_BP_LINE], 0
    b devtools_handle_click.handled

devtools_handle_click.dbg_chk_pause:
// Button 2: [Pause/Resume] (128..224)
    cmp w1, #128
    b.lt devtools_handle_click.handled
    cmp w1, #224
    b.ge devtools_handle_click.dbg_chk_step
    ldr w14, [x0, #4112]    // xor dword [rdi + BS_DBG_PAUSED], 1
    eor w14, w14, #0x1
    str w14, [x0, #4112]
    b devtools_handle_click.handled

devtools_handle_click.dbg_chk_step:
// Button 3: [Step Over] (232..336)
    cmp w1, #232
    b.lt devtools_handle_click.handled
    cmp w1, #336
    b.ge devtools_handle_click.handled
    ldr w14, [x0, #4124]    // inc dword [rdi + BS_DBG_STEP_COUNT]
    add w14, w14, #1
    str w14, [x0, #4124]
    ldr w14, [x0, #4116]    // inc dword [rdi + BS_DBG_LINE]
    add w14, w14, #1
    str w14, [x0, #4116]
    mov w14, #1    // mov dword [rdi + BS_DBG_PAUSED], 1
    str w14, [x0, #4112]
    b devtools_handle_click.handled

devtools_handle_click.jit_row_click:
// Left column function row selection (x < DT_JIT_SPLIT_X, y >= y0 + 56)
    cmp w1, #468    // cmp esi, DT_JIT_SPLIT_X
    b.ge devtools_handle_click.handled
    add w4, w3, #56
    cmp w2, w4
    b.lt devtools_handle_click.handled
    mov w8, w2
    sub w8, w8, w4
    mov w2, #0
    mov w5, #24
    mov w15, w5    // eax = clicked row index (0..7)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #8
    b.hs devtools_handle_click.handled
    stp x8, x0, [x28, #-16]!
    sub x28, x28, #8
    call dt_jit_total_count
    add x28, x28, #8
    ldr x3, [x28], #8    // clicked row
    ldr x0, [x28], #8    // state_ptr
    cmp w3, w8
    b.ge devtools_handle_click.handled
    adrp x16, g_jit_sel_idx
    str w3, [x16, :lo12:g_jit_sel_idx]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    b devtools_handle_click.handled

devtools_handle_click.elem_click:
// Compute split_x = max(260, (FB_WIDTH * 3) / 5)
    str x2, [x28, #-8]!
    ldr w8, [x0, #272]    // mov eax, [rdi + BS_FB + FB_WIDTH]
    mov w13, #3
    mul w8, w8, w13
    mov w2, #0
    mov w5, #5
    mov w15, w5
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    cmp w8, #260
    b.ge devtools_handle_click.esx_ok
    mov w8, #260
devtools_handle_click.esx_ok:
    cmp w1, w8
    b.ge devtools_handle_click.elem_right_click
// Left 60% DOM tree row click -> select BS_SELECTED_NODE
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    add w4, w3, #34
    cmp w2, w4
    b.lt devtools_handle_click.handled
    mov w8, w2
    sub w8, w8, w4
    mov w2, #0
    mov w5, #18
    mov w15, w5
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    adrp x16, g_elem_row_count
    ldr w15, [x16, :lo12:g_elem_row_count]
    cmp w8, w15
    b.hs devtools_handle_click.handled
    adrp x5, g_elem_row_nodes
    add x5, x5, :lo12:g_elem_row_nodes
    ldr w8, [x5, x8, lsl #2]
    str w8, [x0, #4056]    // mov [rdi + BS_SELECTED_NODE], eax
    b devtools_handle_click.handled

devtools_handle_click.elem_right_click:
// Right 40% Styles pane: clicking bottom CSS editor input focuses it
    add w4, w3, #230    // lea r8d, [ecx + DEVTOOLS_H - 46]
    cmp w2, w4
    b.lt devtools_handle_click.elem_unfocus
    mov w14, #1    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 1
    str w14, [x0, #4060]
    b devtools_handle_click.handled
devtools_handle_click.elem_unfocus:
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    b devtools_handle_click.handled

devtools_handle_click.focus_con:
    mov w14, #1    // mov dword [rdi + BS_CONSOLE_FOCUSED], 1
    str w14, [x0, #3504]
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0

devtools_handle_click.handled:
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_click.outside:
    mov w8, #0
    return

// ============================================================================
// devtools_handle_key(rdi=state_ptr, rsi=key, rdx=mods) -> rax (1 handled, 0 ignored)
// Handles Console REPL typing, Backspace, Enter (js_eval + live DOM repaint), Escape.
// ============================================================================
devtools_handle_key:
    // cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x0, #3492]
    cbz w14, devtools_handle_key.not_handled
    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_ELEMENTS
    ldr w14, [x0, #3496]
    cbz w14, devtools_handle_key.elem_keys
    ldr w14, [x0, #3496]    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_JIT
    cmp w14, #3
    b.eq devtools_handle_key.jit_keys
    ldr w14, [x0, #3496]    // cmp dword [rdi + BS_DEVTOOLS_TAB], DTAB_CONSOLE
    cmp w14, #2
    b.ne devtools_handle_key.not_handled
    // cmp dword [rdi + BS_CONSOLE_FOCUSED], 0
    ldr w14, [x0, #3504]
    cbz w14, devtools_handle_key.not_handled
    b devtools_handle_key.con_keys

devtools_handle_key.elem_keys:
    // cmp dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    ldr w14, [x0, #4060]
    cbz w14, devtools_handle_key.not_handled
    tst w2, #0x2    // test edx, MOD_CTRL
    b.ne devtools_handle_key.not_handled
    cmp w1, #32
    b.lo devtools_handle_key.ek_special
    cmp w1, #126
    b.hi devtools_handle_key.ek_special
    ldr w8, [x0, #4064]    // mov eax, [rdi + BS_STYLE_EDIT_LEN]
    cmp w8, #254
    b.hs devtools_handle_key.ret_handled
    add x16, x0, x8    // mov [rdi + BS_STYLE_EDIT_BUF + rax], sil
    add x16, x16, #4096
    strb w1, [x16, #32]
    add w8, w8, #1
    str w8, [x0, #4064]    // mov [rdi + BS_STYLE_EDIT_LEN], eax
    add x16, x0, x8    // mov byte [rdi + BS_STYLE_EDIT_BUF + rax], 0
    add x16, x16, #4096
    strb wzr, [x16, #32]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return
devtools_handle_key.ek_special:
    cmp w1, #257    // cmp esi, UIKEY_BACKSPACE
    b.eq devtools_handle_key.ek_bs
    cmp w1, #259    // cmp esi, UIKEY_ESCAPE
    b.eq devtools_handle_key.ek_esc
    cmp w1, #258    // cmp esi, UIKEY_ENTER
    b.eq devtools_handle_key.ek_enter
    b devtools_handle_key.not_handled
devtools_handle_key.ek_bs:
    ldr w8, [x0, #4064]    // mov eax, [rdi + BS_STYLE_EDIT_LEN]
    cmp w8, #0
    b.le devtools_handle_key.ret_handled
    sub w8, w8, #1
    str w8, [x0, #4064]    // mov [rdi + BS_STYLE_EDIT_LEN], eax
    add x16, x0, x8    // mov byte [rdi + BS_STYLE_EDIT_BUF + rax], 0
    add x16, x16, #4096
    strb wzr, [x16, #32]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return
devtools_handle_key.ek_esc:
    str wzr, [x0, #4060]    // mov dword [rdi + BS_STYLE_EDIT_FOCUSED], 0
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return
devtools_handle_key.ek_enter:
    str x19, [x28, #-8]!
    mov x19, x0
    add x1, x19, #4096    // lea rsi, [rbx + BS_STYLE_EDIT_BUF]
    add x1, x1, #32
    ldr w2, [x19, #4064]    // mov edx, [rbx + BS_STYLE_EDIT_LEN]
    call devtools_apply_style_edit
    cbz w8, devtools_handle_key.ek_ent_done
// Re-layout immediately if layout buffer is initialized
    // cmp qword [rbx + BS_LAYOUT + LAY_ITEMS_PTR], 0
    ldr x14, [x19, #288]
    cbz x14, devtools_handle_key.ek_ent_done
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov x0, x19
    call layout_build
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0
devtools_handle_key.ek_ent_done:
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    ldr x19, [x28], #8
    mov w8, #1
    return

devtools_handle_key.jit_keys:
// Up/Down cycles selected compiled JIT function; PgUp/PgDn scrolls disassembly
    tst w2, #0x2    // test edx, MOD_CTRL
    b.ne devtools_handle_key.not_handled
    cmp w1, #261    // cmp esi, UIKEY_UP
    b.eq devtools_handle_key.jit_up
    cmp w1, #262    // cmp esi, UIKEY_DOWN
    b.eq devtools_handle_key.jit_down
    cmp w1, #265    // cmp esi, UIKEY_PGUP
    b.eq devtools_handle_key.jit_pgup
    cmp w1, #266    // cmp esi, UIKEY_PGDN
    b.eq devtools_handle_key.jit_pgdn
    b devtools_handle_key.not_handled
devtools_handle_key.jit_up:
    adrp x16, g_jit_sel_idx
    ldr w8, [x16, :lo12:g_jit_sel_idx]
    cmp w8, #0
    b.le devtools_handle_key.jit_handled
    sub w8, w8, #1
    adrp x16, g_jit_sel_idx
    str w8, [x16, :lo12:g_jit_sel_idx]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    b devtools_handle_key.jit_handled
devtools_handle_key.jit_down:
    str x0, [x28, #-8]!
    call dt_jit_total_count
    ldr x0, [x28], #8
    adrp x16, g_jit_sel_idx
    ldr w3, [x16, :lo12:g_jit_sel_idx]
    add w3, w3, #1
    cmp w3, w8
    b.ge devtools_handle_key.jit_handled
    adrp x16, g_jit_sel_idx
    str w3, [x16, :lo12:g_jit_sel_idx]
    str wzr, [x0, #3500]    // mov dword [rdi + BS_DEVTOOLS_SCROLL], 0
    b devtools_handle_key.jit_handled
devtools_handle_key.jit_pgup:
    ldr w8, [x0, #3500]    // mov eax, [rdi + BS_DEVTOOLS_SCROLL]
    subs w8, w8, #6
    b.pl devtools_handle_key.jit_sc_set
    mov w8, #0
    b devtools_handle_key.jit_sc_set
devtools_handle_key.jit_pgdn:
    ldr w8, [x0, #3500]    // mov eax, [rdi + BS_DEVTOOLS_SCROLL]
    add w8, w8, #6
devtools_handle_key.jit_sc_set:
    str w8, [x0, #3500]    // mov [rdi + BS_DEVTOOLS_SCROLL], eax
devtools_handle_key.jit_handled:
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.con_keys:

// Ignore Ctrl+key combos so global shortcuts (Ctrl+Q, Ctrl+T, etc.) still work
    tst w2, #0x2    // test edx, MOD_CTRL
    b.ne devtools_handle_key.not_handled

// Printable ASCII 0x20..0x7E
    cmp w1, #32
    b.lo devtools_handle_key.chk_special
    cmp w1, #126
    b.hi devtools_handle_key.chk_special

    ldr w8, [x0, #3508]    // mov eax, [rdi + BS_CONSOLE_IN_LEN]
    cmp w8, #254
    b.hs devtools_handle_key.ret_handled
    add x16, x0, x8    // mov [rdi + BS_CONSOLE_IN + rax], sil
    strb w1, [x16, #3552]
    add w8, w8, #1
    str w8, [x0, #3508]    // mov [rdi + BS_CONSOLE_IN_LEN], eax
    add x16, x0, x8    // mov byte [rdi + BS_CONSOLE_IN + rax], 0
    strb wzr, [x16, #3552]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.chk_special:
    cmp w1, #257    // cmp esi, UIKEY_BACKSPACE
    b.eq devtools_handle_key.do_bs
    cmp w1, #259    // cmp esi, UIKEY_ESCAPE
    b.eq devtools_handle_key.do_esc
    cmp w1, #261    // cmp esi, UIKEY_UP
    b.eq devtools_handle_key.do_up
    cmp w1, #262    // cmp esi, UIKEY_DOWN
    b.eq devtools_handle_key.do_down
    cmp w1, #258    // cmp esi, UIKEY_ENTER
    b.eq devtools_handle_key.do_enter
    b devtools_handle_key.not_handled

devtools_handle_key.do_bs:
    ldr w8, [x0, #3508]    // mov eax, [rdi + BS_CONSOLE_IN_LEN]
    cmp w8, #0
    b.le devtools_handle_key.ret_handled
    sub w8, w8, #1
    str w8, [x0, #3508]    // mov [rdi + BS_CONSOLE_IN_LEN], eax
    add x16, x0, x8    // mov byte [rdi + BS_CONSOLE_IN + rax], 0
    strb wzr, [x16, #3552]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.do_esc:
    str wzr, [x0, #3504]    // mov dword [rdi + BS_CONSOLE_FOCUSED], 0
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.do_up:
    ldr w14, [x0, #3500]    // inc dword [rdi + BS_DEVTOOLS_SCROLL]
    add w14, w14, #1
    str w14, [x0, #3500]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.do_down:
    ldr w14, [x0, #3500]    // cmp dword [rdi + BS_DEVTOOLS_SCROLL], 0
    cmp w14, #0
    b.le devtools_handle_key.ret_handled
    ldr w14, [x0, #3500]    // dec dword [rdi + BS_DEVTOOLS_SCROLL]
    sub w14, w14, #1
    str w14, [x0, #3500]
    mov w14, #1    // mov dword [rdi + BS_NEEDS_REPAINT], 1
    str w14, [x0, #1604]
    mov w8, #1
    return

devtools_handle_key.do_enter:
    stp x21, x19, [x28, #-16]!
// 2 pushes + ret = 24 bytes -> sub rsp, 536 makes 560 (16-byte aligned!)
// [rsp..rsp+511] = res_buf[512], [rsp+512] = res_len (qword)
    sub x28, x28, #536

    mov x19, x0
    str wzr, [x19, #3500]    // mov dword [rbx + BS_DEVTOOLS_SCROLL], 0
    ldr w21, [x19, #3508]    // mov r12d, [rbx + BS_CONSOLE_IN_LEN]
    cmp w21, #0
    b.le devtools_handle_key.enter_done

// 1. Append "> " + input + "\n" to console log
    mov x0, x19
    adrp x1, s_con_prompt
    add x1, x1, :lo12:s_con_prompt
    mov w2, #2
    call dt_append_log

    mov x0, x19
    add x1, x19, #3552    // lea rsi, [rbx + BS_CONSOLE_IN]
    mov w2, w21
    call dt_append_log

    mov x0, x19
    adrp x1, s_nl
    add x1, x1, :lo12:s_nl
    mov w2, #1
    call dt_append_log

// 2. Evaluate JS via js_eval(doc, code, len, res_buf, 512, &res_len)
    str xzr, [x28, #512]
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    add x1, x19, #3552    // lea rsi, [rbx + BS_CONSOLE_IN]
    mov w2, w21
    mov x3, x28
    mov w4, #512
    add x5, x28, #512
    call js_eval

    ldr x21, [x28, #512]    // res_len
    cmp x8, #0
    b.mi devtools_handle_key.eval_err

// Success
    cmp x21, #0
    b.le devtools_handle_key.eval_undef
    mov x0, x19
    adrp x1, s_con_res_pre
    add x1, x1, :lo12:s_con_res_pre
    mov w2, #2
    call dt_append_log

    mov x0, x19
    mov x1, x28
    mov w2, w21
    call dt_append_log

    mov x0, x19
    adrp x1, s_nl
    add x1, x1, :lo12:s_nl
    mov w2, #1
    call dt_append_log
    b devtools_handle_key.chk_dirty

devtools_handle_key.eval_undef:
    mov x0, x19
    adrp x1, s_con_undef
    add x1, x1, :lo12:s_con_undef
    mov w2, #12
    call dt_append_log
    b devtools_handle_key.chk_dirty

devtools_handle_key.eval_err:
    cmp x21, #0
    b.le devtools_handle_key.eval_err_fb
    mov x0, x19
    adrp x1, s_con_err_pre
    add x1, x1, :lo12:s_con_err_pre
    mov w2, #2
    call dt_append_log

    mov x0, x19
    mov x1, x28
    mov w2, w21
    call dt_append_log

    mov x0, x19
    adrp x1, s_nl
    add x1, x1, :lo12:s_nl
    mov w2, #1
    call dt_append_log
    b devtools_handle_key.chk_dirty

devtools_handle_key.eval_err_fb:
    mov x0, x19
    adrp x1, s_con_err_fb
    add x1, x1, :lo12:s_con_err_fb
    mov w2, #8
    call dt_append_log

// 3. If JS mutated DOM/style, restyle & relayout immediately!
devtools_handle_key.chk_dirty:
    // cmp dword [rbx + BS_DOC + DOC_DIRTY], 0
    ldr w14, [x19, #132]
    cbz w14, devtools_handle_key.clear_in
    mov x0, x19    // lea rdi, [rbx + BS_DOC]
    call css_apply_document
    mov x0, x19
    call layout_build
    str wzr, [x19, #132]    // mov dword [rbx + BS_DOC + DOC_DIRTY], 0

devtools_handle_key.clear_in:
    str wzr, [x19, #3508]    // mov dword [rbx + BS_CONSOLE_IN_LEN], 0
    strb wzr, [x19, #3552]    // mov byte [rbx + BS_CONSOLE_IN], 0

devtools_handle_key.enter_done:
    mov w14, #1    // mov dword [rbx + BS_NEEDS_REPAINT], 1
    str w14, [x19, #1604]
    add x28, x28, #536
    ldp x21, x19, [x28], #16
devtools_handle_key.ret_handled:
    mov w8, #1
    return

devtools_handle_key.not_handled:
    mov w8, #0
    return
