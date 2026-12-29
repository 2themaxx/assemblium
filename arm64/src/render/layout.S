// Translated from src/render/layout.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/layout.asm - DOM Box/Inline Layout, Painting, Browser Chrome & Telemetry Bar
// Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

// fb_draw_text_styled / fb_measure_text_styled style_flags

// Note: CE_* and CEEF_* (CE_SIZE = 320) are defined in include/abi.inc!

// CE_POS_MASK bits (matching src/dom/css.asm)

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_flt_left_w:
    .skip 4
g_flt_left_end_y:
    .skip 4
g_flt_right_w:
    .skip 4
g_flt_right_end_y:
    .skip 4
g_paint_page_bg:
    .skip 4
g_tbl_col_cnt:
    .skip 4
g_tbl_col_spec:
    .skip 48    // CE_WIDTH of visible <th>/<td> in table's first row (0=auto, >0=px, <0=-pct*100)

// ============================================================================
// Color Palette (0xAARRGGBB)
// ============================================================================

// Dark Chrome Palette

// ============================================================================
// Layout Context Struct (on stack during layout_build, 128 bytes)
// ============================================================================

.section .rodata, "a", %progbits
.balign 4
str_space:
    .byte 0x20
str_src:
    .ascii "src"
str_data:
    .ascii "data"
str_data_img_pfx:
    .ascii "data:image/"
adam7_x0:
    .word 0, 4, 0, 2, 0, 1, 0
adam7_y0:
    .word 0, 0, 4, 0, 2, 0, 1
adam7_dx:
    .word 8, 8, 4, 4, 2, 2, 1
adam7_dy:
    .word 8, 8, 8, 4, 4, 2, 2
str_type:
    .ascii "type"
str_hidden:
    .ascii "hidden"
str_checkbox:
    .ascii "checkbox"
str_radio:
    .ascii "radio"
str_submit:
    .ascii "submit"
str_button:
    .ascii "button"
str_reset:
    .ascii "reset"
str_open:
    .ascii "open"
str_v_caret:
    .byte 0x76
str_value:
    .ascii "value"
str_placeholder:
    .ascii "placeholder"
str_size:
    .ascii "size"
str_width:
    .ascii "width"
str_height:
    .ascii "height"
str_alt:
    .ascii "alt"
str_colspan:
    .ascii "colspan"
str_name:
    .ascii "name"
str_slot:
    .ascii "slot"
str_default_submit:
    .ascii "Submit"
str_default_btn:
    .ascii "Button"
str_bullet:
    .ascii "* "
str_ol_fallback:
    .ascii "- "
str_back_lbl:
    .byte 0x3c
str_fwd_lbl:
    .byte 0x3e
str_plus_lbl:
    .byte 0x2b
str_close_lbl:
    .byte 0x78
str_f12_lbl:
    .ascii "F12"
str_mv3_lbl:
    .ascii "MV3:"
str_mp4_bar:
    .ascii "|| H.264 MP4 (ASM)"
str_audio_bar:
    .ascii "> ALSA PCM Audio Track (44.1 kHz)"
str_mp4_paused:
    .ascii ">  H.264 MP4 (ASM)"
str_new_tab:
    .ascii "New Tab"
str_x509_badge:
    .ascii "X.509"
str_tls_badge:
    .ascii "TLS"
str_brand:
    .ascii "Assemblium v0.10.1"
str_kb_elf:
    .ascii " KB ELF | "
str_us_boot:
    .ascii " us boot | "
str_ms_boot:
    .ascii " ms boot | "
str_mb_rss:
    .ascii " MB RSS | "
str_tls_x509_ok:
    .ascii "TLS 1.3 (X.509 OK)"
str_tls_unver:
    .ascii "TLS 1.3 (unverified)"
str_tls_h2_ok:
    .ascii "TLS 1.3 (h2 "
    .byte 183
    .ascii " X.509 OK)"
str_tls_h2_unver:
    .ascii "TLS 1.3 (h2 "
    .byte 183
    .ascii " unverified)"
str_tls_h3_ok:
    .ascii "TLS 1.3 (h3 "
    .byte 183
    .ascii " X.509 OK)"
str_tls_h3_unver:
    .ascii "TLS 1.3 (h3 "
    .byte 183
    .ascii " unverified)"
str_pq_h3_ok:
    .ascii "PQ X25519MLKEM768 "
    .byte 183
    .ascii " h3 "
    .byte 183
    .ascii " X.509 OK"
str_pq_h3_unver:
    .ascii "PQ X25519MLKEM768 "
    .byte 183
    .ascii " h3 "
    .byte 183
    .ascii " unverified"
str_pq_h2_ok:
    .ascii "PQ "
    .byte 183
    .ascii " h2 "
    .byte 183
    .ascii " X.509 OK"
str_pq_h2_unver:
    .ascii "PQ "
    .byte 183
    .ascii " h2 "
    .byte 183
    .ascii " unverified"
str_pq_h1_ok:
    .ascii "PQ X25519MLKEM768 "
    .byte 183
    .ascii " X.509 OK"
str_http_loc:
    .ascii "HTTP/Local"
str_h2_tag:
    .ascii " | h2"
str_jit_tag:
    .ascii " | JIT"
str_ttf_tag:
    .ascii " | TTF"
str_sandbox_tag:
    .ascii " | sandbox"
str_iso_tag:
    .ascii " | ISO"
str_br_tag:
    .ascii " | br"
str_cache_tag:
    .ascii " | cache"
str_video_bar:
    .ascii "> VP8 WebM (ASM)"
str_mse_bar:
    .ascii "> MSE H.264/AAC (ASM)"
str_crash_banner:
    .ascii "Renderer Process Crashed (Isolated Tab) "
    .byte 151
    .ascii " Press R or click Reload to recover"
str_find_lbl:
    .ascii "Find: "
str_find_zero:
    .ascii "0/0"

// Pre-formatted ordered list prefixes " 1. " .. "20. " (4 bytes each)
ol_prefixes:
    .ascii " 1. "
    .ascii " 2. "
    .ascii " 3. "
    .ascii " 4. "
    .ascii " 5. "
    .ascii " 6. "
    .ascii " 7. "
    .ascii " 8. "
    .ascii " 9. "
    .ascii "10. "
    .ascii "11. "
    .ascii "12. "
    .ascii "13. "
    .ascii "14. "
    .ascii "15. "
    .ascii "16. "
    .ascii "17. "
    .ascii "18. "
    .ascii "19. "
    .ascii "20. "

.section .text, "ax", %progbits
.balign 16

.global layout_init
.global layout_free
.global layout_build
.global layout_paint
.global layout_hit_test

// ============================================================================
// layout_init(rdi=layout_ptr) -> rax (0 ok, -1 err)
// ============================================================================
layout_init:
    str x19, [x28, #-8]!
    mov x19, x0
    mov w1, #48    // mov rsi, LAY_SIZE
    call mem_zero

    mov w0, #0x200000    // mov rdi, LAYOUT_MAX_ITEMS * LITEM_SIZE
    call mem_alloc_pages
    cbz x8, layout_init.fail
    str x8, [x19]    // mov [rbx + LAY_ITEMS_PTR], rax
    mov w14, #32768    // mov dword [rbx + LAY_ITEM_CAP], LAYOUT_MAX_ITEMS
    str w14, [x19, #12]

    mov w0, #0x20000    // mov rdi, LAYOUT_MAX_HITS * HIT_SIZE
    call mem_alloc_pages
    cbz x8, layout_init.fail_items
    str x8, [x19, #16]    // mov [rbx + LAY_HITS_PTR], rax
    mov w14, #4096    // mov dword [rbx + LAY_HIT_CAP], LAYOUT_MAX_HITS
    str w14, [x19, #28]

    mov w8, #0
    ldr x19, [x28], #8
    return
layout_init.fail_items:
    ldr x0, [x19]    // mov rdi, [rbx + LAY_ITEMS_PTR]
    mov w1, #0x200000    // mov rsi, LAYOUT_MAX_ITEMS * LITEM_SIZE
    call mem_free_pages
    str xzr, [x19]    // mov qword [rbx + LAY_ITEMS_PTR], 0
layout_init.fail:
    mov x8, #-1
    ldr x19, [x28], #8
    return

// ============================================================================
// layout_free(rdi=layout_ptr)
// ============================================================================
layout_free:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19]    // mov rdi, [rbx + LAY_ITEMS_PTR]
    cbz x0, layout_free.f_hits
    mov w1, #0x200000    // mov rsi, LAYOUT_MAX_ITEMS * LITEM_SIZE
    call mem_free_pages
    str xzr, [x19]    // mov qword [rbx + LAY_ITEMS_PTR], 0
layout_free.f_hits:
    ldr x0, [x19, #16]    // mov rdi, [rbx + LAY_HITS_PTR]
    cbz x0, layout_free.done
    mov w1, #0x20000    // mov rsi, LAYOUT_MAX_HITS * HIT_SIZE
    call mem_free_pages
    str xzr, [x19, #16]    // mov qword [rbx + LAY_HITS_PTR], 0
layout_free.done:
    str wzr, [x19, #8]    // mov dword [rbx + LAY_ITEM_COUNT], 0
    str wzr, [x19, #24]    // mov dword [rbx + LAY_HIT_COUNT], 0
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: lay_get_attr(rdi=ctx, esi=node_idx, rdx=name_ptr, rcx=name_len,
//                               r8=out_val_ptr_ptr, r9=out_val_len_ptr) -> eax (1 found, 0 not)
// ============================================================================
lay_get_attr:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    mov x19, x0    // ctx
    mov x21, x2    // name_ptr
    mov x22, x3    // name_len
    mov x23, x4    // out_val_ptr_ptr
    mov x24, x5    // out_val_len_ptr

    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x2, w1
    lsl x2, x2, #7    // * NODE_SIZE (128)
    add x16, x8, x2    // mov ebp, [rax + rdx + NODE_FIRST_ATTR]
    ldr w20, [x16, #40]
    ldr x4, [x19, #32]    // mov r8, [rbx + LCTX_ATTRS]
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w5, [x8, #48]    // mov r9d, [rax + DOC_ATTR_COUNT]

lay_get_attr.loop:
    cmp w20, #0
    b.mi lay_get_attr.not_found
    cmp w20, w5
    b.ge lay_get_attr.not_found
    sxtw x2, w20
    lsl x2, x2, #5    // * ATTR_SIZE (32)
    add x9, x4, x2    // attr ptr

    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    ldr x0, [x9]    // mov rdi, [r10 + ATTR_NAME_PTR]
    ldr w1, [x9, #8]    // mov esi, [r10 + ATTR_NAME_LEN]
    mov x2, x21
    mov x3, x22
    call str_eq_ci
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbnz w8, lay_get_attr.found
    ldr w20, [x9, #12]    // mov ebp, [r10 + ATTR_NEXT]
    b lay_get_attr.loop

lay_get_attr.found:
    cbz x23, lay_get_attr.f_len
    ldr x8, [x9, #16]    // mov rax, [r10 + ATTR_VAL_PTR]
    str x8, [x23]
lay_get_attr.f_len:
    cbz x24, lay_get_attr.f_ret
    ldr w8, [x9, #24]    // mov eax, [r10 + ATTR_VAL_LEN]
    str w8, [x24]
lay_get_attr.f_ret:
    mov w8, #1
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
lay_get_attr.not_found:
    mov w8, #0
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal helper: lay_alloc_item(rbx=ctx) -> rax = LayoutItem* (or 0 if full), edx = index
// ============================================================================
lay_alloc_item:
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    ldr w15, [x3, #12]    // cmp edx, [rcx + LAY_ITEM_CAP]
    cmp w2, w15
    b.hs lay_alloc_item.full
    mov w8, w2
    ldr w14, [x3, #8]    // inc dword [rcx + LAY_ITEM_COUNT]
    add w14, w14, #1
    str w14, [x3, #8]
    lsl x8, x8, #6    // * LITEM_SIZE (64)
    ldr x15, [x3]    // add rax, [rcx + LAY_ITEMS_PTR]
    add x8, x8, x15
// Zero the 64-byte item quickly
    mov w4, #0
    str x4, [x8]
    str x4, [x8, #8]
    str x4, [x8, #16]
    str x4, [x8, #24]
    str x4, [x8, #32]
    str x4, [x8, #40]
    str x4, [x8, #48]
    str x4, [x8, #56]
    return
lay_alloc_item.full:
    mov w8, #0
    mov w2, #-1
    return

// ============================================================================
// Internal helper: lay_add_hit(rbx=ctx, edi=kind, esi=x, edx=y, ecx=w, r8d=h, r9d=node_idx)
// ============================================================================
lay_add_hit:
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w9, [x8, #24]    // mov r10d, [rax + LAY_HIT_COUNT]
    ldr w15, [x8, #28]    // cmp r10d, [rax + LAY_HIT_CAP]
    cmp w9, w15
    b.hs lay_add_hit.done
    ldr w14, [x8, #24]    // inc dword [rax + LAY_HIT_COUNT]
    add w14, w14, #1
    str w14, [x8, #24]
    lsl x9, x9, #5    // * HIT_SIZE (32)
    ldr x15, [x8, #16]    // add r10, [rax + LAY_HITS_PTR]
    add x9, x9, x15
    str w0, [x9]    // mov [r10 + HIT_KIND], edi
    str w1, [x9, #4]    // mov [r10 + HIT_X], esi
    str w2, [x9, #8]    // mov [r10 + HIT_Y], edx
    str w3, [x9, #12]    // mov [r10 + HIT_W], ecx
    str w4, [x9, #16]    // mov [r10 + HIT_H], r8d
    str w5, [x9, #20]    // mov [r10 + HIT_NODE_IDX], r9d
lay_add_hit.done:
    return

// ============================================================================
// Internal helper: lay_flush_line(rbx=ctx, edi=force_advance)
// Centers/right-aligns all items & hits emitted on the current line, then
// advances cur_y by line_h and resets cur_x = left_x.
// ============================================================================
lay_flush_line:
    ldr w8, [x19, #56]    // mov eax, [rbx + LCTX_LINE_H]
    cbnz w8, lay_flush_line.has_content
    cbz w0, lay_flush_line.reset_markers
// Empty line forced break (e.g. <br>)
    mov w8, #20
    ldr w14, [x19, #96]    // cmp dword [rbx + LCTX_SCALE], 2
    cmp w14, #2
    b.ne lay_flush_line.adv_empty
    mov w8, #36
lay_flush_line.adv_empty:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
    b lay_flush_line.reset_markers

lay_flush_line.has_content:
// Non-empty inline line is a CSS2.1 §8.3.1 vertical margin-collapsing barrier
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
// Record inline max_x for parent shrink-to-fit
    ldr w8, [x19, #60]    // mov eax, [rbx + LCTX_LINE_MAX_X]
    ldr w15, [x19, #164]    // cmp eax, [rbx + LCTX_STF_MAX_R]
    cmp w8, w15
    b.le lay_flush_line.hc_align
    str w8, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], eax
lay_flush_line.hc_align:
// Check horizontal alignment (ALIGN_CENTER=1, ALIGN_RIGHT=2)
    ldr w3, [x19, #100]    // mov ecx, [rbx + LCTX_ALIGN]
    cbz w3, lay_flush_line.adv_y
// Inside width:auto shrink-to-fit container, defer alignment until container width is known!
    // cmp dword [rbx + LCTX_ABS_STF], 0
    ldr w14, [x19, #152]
    cbz w14, lay_flush_line.hc_align_now
    mov w4, #0x80000    // mov r8d, LFLAG_DEFER_R
    cmp w3, #1    // cmp ecx, ALIGN_CENTER
    b.ne lay_flush_line.defer_tag
    mov w4, #0x40000    // mov r8d, LFLAG_DEFER_C
lay_flush_line.defer_tag:
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr w9, [x19, #64]    // mov r10d, [rbx + LCTX_LINE_START_I]
    ldr w10, [x5, #8]    // mov r11d, [r9 + LAY_ITEM_COUNT]
    ldr x1, [x5]    // mov rsi, [r9 + LAY_ITEMS_PTR]
lay_flush_line.dt_loop:
    cmp w9, w10
    b.ge lay_flush_line.adv_y
    mov x8, x9
    lsl x8, x8, #6
    add x16, x1, x8    // or [rsi + rax + LITEM_FLAGS], r8d
    ldr w14, [x16, #44]
    orr w14, w14, w4
    str w14, [x16, #44]
    add w9, w9, #1
    b lay_flush_line.dt_loop

lay_flush_line.hc_align_now:
    ldr w2, [x19, #60]    // mov edx, [rbx + LCTX_LINE_MAX_X]
    ldr w15, [x19, #72]    // sub edx, [rbx + LCTX_LEFT_X]  ; line_w
    sub w2, w2, w15
    cmp w2, #0
    b.le lay_flush_line.adv_y
    ldr w4, [x19, #76]    // mov r8d, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub r8d, [rbx + LCTX_LEFT_X]  ; avail_w
    sub w4, w4, w15
    sub w4, w4, w2    // extra = avail_w - line_w
    cmp w4, #0
    b.le lay_flush_line.adv_y
    cmp w3, #1    // cmp ecx, ALIGN_CENTER
    b.ne lay_flush_line.shift_items
    lsr w4, w4, #1    // dx = extra / 2

lay_flush_line.shift_items:
// Shift LITEM_X += r8d for [line_start_i .. item_count)
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr w9, [x19, #64]    // mov r10d, [rbx + LCTX_LINE_START_I]
    ldr w10, [x5, #8]    // mov r11d, [r9 + LAY_ITEM_COUNT]
    ldr x1, [x5]    // mov rsi, [r9 + LAY_ITEMS_PTR]
lay_flush_line.si_loop:
    cmp w9, w10
    b.ge lay_flush_line.shift_hits
    mov x8, x9
    lsl x8, x8, #6
    add x16, x1, x8    // add [rsi + rax + LITEM_X], r8d
    ldr w14, [x16, #4]
    add w14, w14, w4
    str w14, [x16, #4]
    add w9, w9, #1
    b lay_flush_line.si_loop

lay_flush_line.shift_hits:
    ldr w9, [x19, #68]    // mov r10d, [rbx + LCTX_LINE_START_H]
    ldr w10, [x5, #24]    // mov r11d, [r9 + LAY_HIT_COUNT]
    ldr x1, [x5, #16]    // mov rsi, [r9 + LAY_HITS_PTR]
lay_flush_line.sh_loop:
    cmp w9, w10
    b.ge lay_flush_line.adv_y
    mov x8, x9
    lsl x8, x8, #5
    add x16, x1, x8    // add [rsi + rax + HIT_X], r8d
    ldr w14, [x16, #4]
    add w14, w14, w4
    str w14, [x16, #4]
    add w9, w9, #1
    b lay_flush_line.sh_loop

lay_flush_line.adv_y:
    ldr w8, [x19, #56]    // mov eax, [rbx + LCTX_LINE_H]
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]

lay_flush_line.reset_markers:
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr w3, [x8, #24]    // mov ecx, [rax + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx
    return

// ============================================================================
// Internal helper: lay_get_text_params(rbx=ctx)
//   -> eax = px_size (clamped 6..96)
//   -> edx = style_flags (TSTYLE_*: bit0=bold, bit1=mono, bit2=italic, bit3=upper, bit4=ul, bit5=strike)
//   -> ecx = legacy LFLAG_* mask (for pdf.asm compatibility)
// ============================================================================
lay_get_text_params:
    ldr w8, [x19, #144]    // mov eax, [rbx + LCTX_FONT_PX]
    cmp w8, #0
    b.gt lay_get_text_params.px_chk_sc
    mov w8, #16
lay_get_text_params.px_chk_sc:
    cmp w8, #16
    b.ne lay_get_text_params.px_clamp
    ldr w14, [x19, #96]    // cmp dword [rbx + LCTX_SCALE], 2
    cmp w14, #2
    b.ne lay_get_text_params.px_clamp
    mov w8, #32
lay_get_text_params.px_clamp:
    cmp w8, #6
    b.ge lay_get_text_params.px_cmax
    mov w8, #6
lay_get_text_params.px_cmax:
    cmp w8, #96
    b.le lay_get_text_params.build_flags
    mov w8, #96
lay_get_text_params.build_flags:
    mov w2, #0
    mov w3, #0
    cmp w8, #26
    b.lt lay_get_text_params.f_bold
    orr w3, w3, #0x4    // or ecx, LFLAG_SCALE2
lay_get_text_params.f_bold:
    // cmp dword [rbx + LCTX_BOLD], 0
    ldr w14, [x19, #88]
    cbz w14, lay_get_text_params.f_ul
    orr w2, w2, #0x1    // or edx, TSTYLE_BOLD
    orr w3, w3, #0x1    // or ecx, LFLAG_BOLD
lay_get_text_params.f_ul:
    // cmp dword [rbx + LCTX_UNDERLINE], 0
    ldr w14, [x19, #92]
    cbz w14, lay_get_text_params.f_mono
    orr w2, w2, #0x10    // or edx, TSTYLE_UNDERLINE
    orr w3, w3, #0x2    // or ecx, LFLAG_UNDERLINE
lay_get_text_params.f_mono:
    ldr w4, [x19, #104]    // mov r8d, [rbx + LCTX_IN_PRE]
    ldr w15, [x19, #124]    // or r8d, [rbx + LCTX_IN_CODE]
    orr w4, w4, w15
    cbnz w4, lay_get_text_params.set_mono
    ldr w14, [x19, #168]    // test dword [rbx + LCTX_TSTYLE], TSTYLE_MONO
    tst w14, #0x2
    b.eq lay_get_text_params.f_extra
lay_get_text_params.set_mono:
    orr w2, w2, #0x2    // or edx, TSTYLE_MONO
    orr w3, w3, #0x20    // or ecx, LFLAG_MONO
lay_get_text_params.f_extra:
    ldr w4, [x19, #168]    // mov r8d, [rbx + LCTX_TSTYLE]
    mov w13, #108    // and r8d, (TSTYLE_ITALIC | TSTYLE_UPPERCASE | TSTYLE_STRIKE | TSTYLE_SERIF)
    and w4, w4, w13
    orr w2, w2, w4
    return

// ============================================================================
// Internal helper: lay_text_flags(rbx=ctx) -> eax = LFLAG_* mask
// ============================================================================
lay_text_flags:
    call lay_get_text_params
    mov w8, w3
    return

// ============================================================================
// Internal helper: lay_emit_text_slice(rbx=ctx, rdi=ptr, esi=len, edx=node_idx)
// Emits a single-line LKIND_TEXT item at (cur_x, cur_y) using styled typography
// (fb_measure_text_styled / fb_draw_text_styled).
// ============================================================================
lay_emit_text_slice:
    cmp w1, #0
    b.le lay_emit_text_slice.ret_now
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24    // 4 pushes + ret + 24 = 64 (16-byte aligned)
// [rsp+0] = px_size, [rsp+4] = style_flags, [rsp+8] = legacy_lflags
    mov x21, x0    // ptr
    mov w22, w1    // len
    mov w23, w2    // node_idx

    call lay_get_text_params
    str w8, [x28]    // px_size
    str w2, [x28, #4]    // style_flags
    str w3, [x28, #8]    // legacy_lflags

// Measure exact pixel width via fb_measure_text_styled(str, len, px_size, style_flags)
    mov x0, x21
    mov w1, w22
    ldr w2, [x28]
    ldr w3, [x28, #4]
    call fb_measure_text_styled
    mov w24, w8    // pixel_w

// Compute line height (exact 20/36 for default 16/32px, dynamic for other sizes, overridden by CSS line-height)
    ldr w8, [x28]    // px_size
    mov w4, #20
    cmp w8, #16
    b.eq lay_emit_text_slice.lh_chk_css
    cmp w8, #32
    b.ne lay_emit_text_slice.lh_dyn
    ldr w14, [x19, #96]    // cmp dword [rbx + LCTX_SCALE], 2
    cmp w14, #2
    b.ne lay_emit_text_slice.lh_dyn
    mov w4, #36
    b lay_emit_text_slice.lh_chk_css
lay_emit_text_slice.lh_dyn:
    mov w3, w8
    lsr w3, w3, #2
    cmp w3, #4
    b.ge lay_emit_text_slice.lh_d_ok
    mov w3, #4
lay_emit_text_slice.lh_d_ok:
    add w4, w8, w3
lay_emit_text_slice.lh_chk_css:
    ldr w8, [x19, #148]    // mov eax, [rbx + LCTX_LINE_MIN_H]
    cmp w8, #0
    b.le lay_emit_text_slice.lh_ok
// Protect large headings (>24px) from an inherited tiny body line-height (< font_size)
    ldr w14, [x28]
    cmp w14, #24
    b.le lay_emit_text_slice.lh_use_css
    ldr w15, [x28]
    cmp w8, w15
    b.lt lay_emit_text_slice.lh_ok
lay_emit_text_slice.lh_use_css:
    mov w4, w8
lay_emit_text_slice.lh_ok:
    str x4, [x28, #-8]!
    sub x28, x28, #8
    call lay_alloc_item
    add x28, x28, #8
    ldr x4, [x28], #8
    cbz x8, lay_emit_text_slice.done

    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
// CSS2.1 §10.8.1 half-leading: vertically center text inside explicit tall CSS line-height!
    ldr w3, [x19, #148]    // mov ecx, [rbx + LCTX_LINE_MIN_H]
    cmp w3, #0
    b.le lay_emit_text_slice.ets_no_lead
    ldr w0, [x28]    // px_size
    add w3, w0, #4
    cmp w4, w3
    b.le lay_emit_text_slice.ets_no_lead
    mov w3, w4
    sub w3, w3, w0
    asr w3, w3, #1    // half_lead = (line_h - px_size) / 2
    add w2, w2, w3
lay_emit_text_slice.ets_no_lead:
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w24, [x8, #12]    // mov [rax + LITEM_W], r15d
    str w4, [x8, #16]    // mov [rax + LITEM_H], r8d
    ldr w0, [x19, #80]    // mov edi, [rbx + LCTX_FG]
    str w0, [x8, #20]    // mov [rax + LITEM_FG], edi
    ldr w0, [x28]
    str w0, [x8, #24]    // mov [rax + LITEM_BG], edi  ; px_size
    ldr w0, [x28, #4]
    str w0, [x8, #28]    // mov [rax + LITEM_TEXT_STYLE], edi  ; style_flags
    str x21, [x8, #32]    // mov [rax + LITEM_PTR], r12
    str w22, [x8, #40]    // mov [rax + LITEM_LEN], r13d
    ldr w0, [x28, #8]
    str w0, [x8, #44]    // mov [rax + LITEM_FLAGS], edi  ; legacy LFLAG_*
    str w23, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r14d

// Register HKIND_LINK hit region if inside <a>
    ldr w5, [x19, #108]    // mov r9d, [rbx + LCTX_LINK_NODE]
    cmp w5, #0
    b.mi lay_emit_text_slice.adv_cursor
    str x4, [x28, #-8]!
    sub x28, x28, #8
    mov w0, #1    // mov edi, HKIND_LINK
    mov w3, w24
// esi=x, edx=y, ecx=w, r8d=h, r9d=link_node
    call lay_add_hit
    add x28, x28, #8
    ldr x4, [x28], #8

lay_emit_text_slice.adv_cursor:
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], r15d
    add w14, w14, w24
    str w14, [x19, #48]
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_emit_text_slice.chk_lh
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_emit_text_slice.chk_lh:
    ldr w15, [x19, #56]    // cmp r8d, [rbx + LCTX_LINE_H]
    cmp w4, w15
    b.le lay_emit_text_slice.done
    str w4, [x19, #56]    // mov [rbx + LCTX_LINE_H], r8d

lay_emit_text_slice.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
lay_emit_text_slice.ret_now:
    return

// ============================================================================
// Internal helper: lay_flow_text(rbx=ctx, rdi=text_ptr, esi=text_len, edx=node_idx)
// Word-wraps text cleanly using fb_measure_text_styled, respecting white-space:
// pre and white-space: nowrap.
// ============================================================================
lay_flow_text:
    cbz x0, lay_flow_text.ret_now
    cmp w1, #0
    b.le lay_flow_text.ret_now
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    str x20, [x28, #-8]!
    sub x28, x28, #48    // 5 pushes + ret + 48 = 96 (16-byte aligned!)

// Locals:
// [rsp + 0]  = px_size (dword)
// [rsp + 4]  = style_flags (dword)
// [rsp + 8]  = space_w (dword)
// [rsp + 12] = run_start (dword)
// [rsp + 16] = run_end (dword)
// [rsp + 20] = word_end (dword)
// [rsp + 24] = avail_w (dword)
// [rsp + 28] = is_nowrap (dword)
    mov x21, x0    // text_ptr
    mov w22, w1    // text_len
    mov w23, w2    // node_idx

// Check <pre> mode
    // cmp dword [rbx + LCTX_IN_PRE], 0
    ldr w14, [x19, #104]
    cbnz w14, lay_flow_text.pre_mode

    call lay_get_text_params
    str w8, [x28]    // px_size
    str w2, [x28, #4]    // style_flags
    ldr w8, [x19, #168]    // mov eax, [rbx + LCTX_TSTYLE]
    and w8, w8, #0x80    // and eax, LCTX_TS_NOWRAP
    str w8, [x28, #28]    // is_nowrap

// Measure styled space width once
    adrp x0, str_space
    add x0, x0, :lo12:str_space
    mov w1, #1
    ldr w2, [x28]
    ldr w3, [x28, #4]
    call fb_measure_text_styled
    cmp w8, #2
    b.ge lay_flow_text.spw_ok
    mov w8, #4
lay_flow_text.spw_ok:
    str w8, [x28, #8]    // space_w

    mov w24, #0    // pos = 0

lay_flow_text.w_loop:
    cmp w24, w22
    b.ge lay_flow_text.done

// Check if leading whitespace
    mov w20, #0    // had_ws = 0
lay_flow_text.skip_ws:
    cmp w24, w22
    b.ge lay_flow_text.trailing_ws
    ldrb w8, [x21, x24]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq lay_flow_text.is_ws
    and w14, w8, #0xff
    cmp w14, #9
    b.eq lay_flow_text.is_ws
    and w14, w8, #0xff
    cmp w14, #10
    b.eq lay_flow_text.is_ws
    and w14, w8, #0xff
    cmp w14, #13
    b.eq lay_flow_text.is_ws
    b lay_flow_text.ws_done
lay_flow_text.is_ws:
    mov w20, #1
    add w24, w24, #1
    b lay_flow_text.skip_ws

lay_flow_text.trailing_ws:
// Preserve trailing inline space before next sibling inline element
    cbz w20, lay_flow_text.done
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_flow_text.done
    ldr w3, [x28, #8]
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], ecx
    add w14, w14, w3
    str w14, [x19, #48]
    b lay_flow_text.done

lay_flow_text.ws_done:
// If we had whitespace and we are NOT at line start, advance by 1 space
    cbz w20, lay_flow_text.scan_word
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_flow_text.scan_word
    ldr w3, [x28, #8]
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], ecx
    add w14, w14, w3
    str w14, [x19, #48]
    ldr w14, [x28, #28]    // nowrap: never flush on whitespace!
    cbnz w14, lay_flow_text.scan_word
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.lt lay_flow_text.scan_word
    mov w0, #0
    call lay_flush_line

lay_flow_text.scan_word:
// Start a contiguous run of words separated by single ' ' that fit on current line
    str w24, [x28, #12]    // run_start = pos
    str w24, [x28, #16]    // run_end = pos

lay_flow_text.word_in_run:
// Measure next word [r15d .. word_end)
    mov w3, w24
lay_flow_text.find_wend:
    cmp w3, w22
    b.ge lay_flow_text.got_wend
    ldrb w8, [x21, x3]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq lay_flow_text.got_wend
    and w14, w8, #0xff
    cmp w14, #9
    b.eq lay_flow_text.got_wend
    and w14, w8, #0xff
    cmp w14, #10
    b.eq lay_flow_text.got_wend
    and w14, w8, #0xff
    cmp w14, #13
    b.eq lay_flow_text.got_wend
    add w3, w3, #1
    b lay_flow_text.find_wend
lay_flow_text.got_wend:
    str w3, [x28, #20]    // word_end
// white-space: nowrap -> never wrap or split!
    ldr w14, [x28, #28]
    cbnz w14, lay_flow_text.word_fits
// Candidate run is [run_start .. word_end)
    ldr w5, [x28, #12]
    add x0, x21, x5
    mov w1, w3
    sub w1, w1, w5    // cand_len
    ldr w2, [x28]    // px_size
    ldr w3, [x28, #4]    // style_flags
    call fb_measure_text_styled
    ldr w15, [x19, #48]    // add eax, [rbx + LCTX_CUR_X]
    add w8, w8, w15
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_flow_text.word_fits

// Word didn't fit in candidate run!
    ldr w9, [x28, #16]    // run_end
    ldr w15, [x28, #12]
    cmp w9, w15
    b.gt lay_flow_text.emit_run_wrap    // emit what fit so far, then wrap
// Even the first word doesn't fit on current line:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_flow_text.force_split_word    // already at line start -> split long word!
// Wrap to new line and retry this word
    mov w0, #0
    call lay_flush_line
    b lay_flow_text.word_in_run

lay_flow_text.force_split_word:
// CSS Text Level 3 overflow-wrap: normal (default): never split normal-length words (<=24B)
// mid-word at line start! Only break ultra-long unbreakable tokens (>24B, e.g. long URLs).
    ldr w5, [x28, #12]    // run_start
    ldr w3, [x28, #20]    // word_end
    mov w8, w3
    sub w8, w8, w5
    cmp w8, #24
    b.le lay_flow_text.fsw_whole
    add w8, w5, #1
    cmp w8, w3
    b.ge lay_flow_text.fsw_start
    ldrb w14, [x21, x5]
    cmp w14, #194
    b.ne lay_flow_text.fsw_start
    add x16, x21, x5
    ldrb w14, [x16, #1]
    cmp w14, #160
    b.ne lay_flow_text.fsw_start
lay_flow_text.fsw_whole:
    add x0, x21, x5
    mov w1, w3
    sub w1, w1, w5
    mov w2, w23
    call lay_emit_text_slice
    ldr w24, [x28, #20]    // pos = word_end
    b lay_flow_text.w_loop
lay_flow_text.fsw_start:
// Binary search max k in [1 .. word_end - run_start] that fits in avail_w
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub eax, [rbx + LCTX_LEFT_X]
    sub w8, w8, w15
    cmp w8, #8
    b.ge lay_flow_text.fsw_av_ok
    mov w8, #8
lay_flow_text.fsw_av_ok:
    str w8, [x28, #24]    // avail_w
    ldr w5, [x28, #12]    // run_start
    ldr w3, [x28, #20]    // word_end
    sub w3, w3, w5    // hi = word_len
    mov w20, #1    // best = 1
    mov w24, #1    // lo = 1
lay_flow_text.fsw_bs:
    cmp w24, w3
    b.gt lay_flow_text.fsw_emit
    mov w8, w24
    add w8, w8, w3
    lsr w8, w8, #1    // mid
    stp x8, x3, [x28, #-16]!
    ldr w5, [x28, #28]    // run_start
    add x0, x21, x5
    mov w1, w8
    ldr w2, [x28, #16]    // px_size
    ldr w3, [x28, #20]    // style_flags
    call fb_measure_text_styled
    mov w4, w8    // measured_w
    ldr x8, [x28], #8    // mid
    ldr x3, [x28], #8    // hi
    ldr w15, [x28, #24]
    cmp w4, w15
    b.gt lay_flow_text.fsw_too_wide
    mov w20, w8    // best = mid
    add w24, w8, #1    // lo = mid + 1
    b lay_flow_text.fsw_bs
lay_flow_text.fsw_too_wide:
    sub w3, w8, #1    // hi = mid - 1
    b lay_flow_text.fsw_bs
lay_flow_text.fsw_emit:
    ldr w5, [x28, #12]    // run_start
    add x0, x21, x5
    mov w1, w20    // best len
    mov w2, w23
    call lay_emit_text_slice
    ldr w24, [x28, #12]
    add w24, w24, w20    // pos = run_start + best
    mov w0, #0
    call lay_flush_line
    b lay_flow_text.w_loop

lay_flow_text.word_fits:
    ldr w3, [x28, #20]    // word_end
    str w3, [x28, #16]    // run_end = word_end
    mov w24, w3    // pos = word_end
// Can we include a following single ' ' + next word in the same slice?
    add w8, w24, #1
    cmp w8, w22
    b.ge lay_flow_text.emit_run_done
    ldrb w14, [x21, x24]
    cmp w14, #32
    b.ne lay_flow_text.emit_run_done
    add x16, x21, x24
    ldrb w8, [x16, #1]
    and w14, w8, #0xff
    cmp w14, #32
    b.eq lay_flow_text.emit_run_done
    and w14, w8, #0xff
    cmp w14, #9
    b.eq lay_flow_text.emit_run_done
    and w14, w8, #0xff
    cmp w14, #10
    b.eq lay_flow_text.emit_run_done
    and w14, w8, #0xff
    cmp w14, #13
    b.eq lay_flow_text.emit_run_done
// Advance past single space and try to pull next word into same run!
    add w24, w24, #1
    b lay_flow_text.word_in_run

lay_flow_text.emit_run_wrap:
// Emit [run_start .. run_end), then flush line and continue from r15d
    ldr w5, [x28, #12]
    ldr w9, [x28, #16]
    add x0, x21, x5
    mov w1, w9
    sub w1, w1, w5
    mov w2, w23
    call lay_emit_text_slice
    mov w0, #0
    call lay_flush_line
    b lay_flow_text.w_loop

lay_flow_text.emit_run_done:
    ldr w5, [x28, #12]
    ldr w9, [x28, #16]
    add x0, x21, x5
    mov w1, w9
    sub w1, w1, w5
    mov w2, w23
    call lay_emit_text_slice
    b lay_flow_text.w_loop

// --- <pre> literal line-by-line mode ---
lay_flow_text.pre_mode:
    mov w24, #0
lay_flow_text.pre_loop:
    cmp w24, w22
    b.ge lay_flow_text.done
    mov w20, w24    // line_start (callee-saved!)
lay_flow_text.pre_scan:
    cmp w24, w22
    b.ge lay_flow_text.pre_emit
    ldrb w14, [x21, x24]
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #10
    b.eq lay_flow_text.pre_nl
    and w14, w8, #0xff
    cmp w14, #13
    b.eq lay_flow_text.pre_cr
    add w24, w24, #1
    b lay_flow_text.pre_scan
lay_flow_text.pre_cr:
    mov w1, w24
    sub w1, w1, w20
    add x0, x21, x20
    mov w2, w23
    call lay_emit_text_slice
    add w24, w24, #1
    b lay_flow_text.pre_loop
lay_flow_text.pre_nl:
    mov w1, w24
    sub w1, w1, w20
    add x0, x21, x20
    mov w2, w23
    call lay_emit_text_slice
    mov w0, #1
    call lay_flush_line
    add w24, w24, #1
    b lay_flow_text.pre_loop
lay_flow_text.pre_emit:
    mov w1, w24
    sub w1, w1, w20
    add x0, x21, x20
    mov w2, w23
    call lay_emit_text_slice

lay_flow_text.done:
    add x28, x28, #48
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
lay_flow_text.ret_now:
    return

// ============================================================================
// Internal helper: lay_find_first_text(rbx=ctx, edi=node_idx, rsi=out_ptr_ptr, rdx=out_len_ptr) -> eax (1/0)
// Finds first non-empty text node inside an element (used for <button> labels).
// ============================================================================
lay_find_first_text:
    str x21, [x28, #-8]!
    ldr x4, [x19, #24]    // mov r8, [rbx + LCTX_NODES]
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w5, [x8, #32]    // mov r9d, [rax + DOC_NODE_COUNT]
    sxtw x3, w0
    lsl x3, x3, #7
    add x16, x4, x3    // mov r12d, [r8 + rcx + NODE_FIRST_CHILD]
    ldr w21, [x16, #12]
lay_find_first_text.loop:
    cmp w21, #0
    b.mi lay_find_first_text.not_found
    cmp w21, w5
    b.ge lay_find_first_text.not_found
    sxtw x3, w21
    lsl x3, x3, #7
    ldr w14, [x4, x3]    // cmp dword [r8 + rcx + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne lay_find_first_text.next
    add x16, x4, x3    // mov eax, [r8 + rcx + NODE_TEXT_LEN]
    ldr w8, [x16, #32]
    cmp w8, #0
    b.le lay_find_first_text.next
    add x16, x4, x3    // mov r10, [r8 + rcx + NODE_TEXT_PTR]
    ldr x9, [x16, #24]
    str x9, [x1]
    str w8, [x2]
    mov w8, #1
    ldr x21, [x28], #8
    return
lay_find_first_text.next:
    add x16, x4, x3    // mov r12d, [r8 + rcx + NODE_NEXT_SIBLING]
    ldr w21, [x16, #20]
    b lay_find_first_text.loop
lay_find_first_text.not_found:
    mov w8, #0
    ldr x21, [x28], #8
    return

// ============================================================================
// Internal helper: lay_find_first_text_deep(rbx=ctx, edi=node_idx, rsi=out_ptr_ptr,
//                                           rdx=out_len_ptr, ecx=depth) -> eax (1/0)
// Recursively finds first non-whitespace text node inside an element subtree
// (used for <select> first option and unstyled <button> text detection).
// ============================================================================
lay_find_first_text_deep:
    cmp w3, #8
    b.ge lay_find_first_text_deep.ret0
    cmp w0, #0
    b.mi lay_find_first_text_deep.ret0
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #32]    // cmp edi, [rax + DOC_NODE_COUNT]
    cmp w0, w15
    b.ge lay_find_first_text_deep.ret0
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #8    // 4 pushes + ret + 8 = 48 (16-byte aligned)
    mov x22, x1    // out_ptr_ptr
    mov x23, x2    // out_len_ptr
    mov w24, w3    // depth

    ldr x4, [x19, #24]    // mov r8, [rbx + LCTX_NODES]
    sxtw x8, w0
    lsl x8, x8, #7
    add x16, x4, x8    // mov r12d, [r8 + rax + NODE_FIRST_CHILD]
    ldr w21, [x16, #12]
lay_find_first_text_deep.loop:
    cmp w21, #0
    b.mi lay_find_first_text_deep.nf
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #32]    // cmp r12d, [rax + DOC_NODE_COUNT]
    cmp w21, w15
    b.ge lay_find_first_text_deep.nf
    ldr x4, [x19, #24]    // mov r8, [rbx + LCTX_NODES]
    sxtw x3, w21
    lsl x3, x3, #7
    add x5, x4, x3
    ldr w14, [x5, #36]    // test dword [r9 + NODE_FLAGS], (NFLAG_HIDDEN | NFLAG_SR_ONLY)
    movz w13, #0x1
    movk w13, #0x80, lsl #16
    tst w14, w13
    b.ne lay_find_first_text_deep.next
    ldr w8, [x5]    // mov eax, [r9 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq lay_find_first_text_deep.chk_txt
    cmp w8, #1    // cmp eax, NODE_ELEMENT
    b.ne lay_find_first_text_deep.next
    // cmp byte [r9 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x5, #56]
    cbz w14, lay_find_first_text_deep.next
    ldr w8, [x5, #4]    // mov eax, [r9 + NODE_TAG_ID]
    cmp w8, #5    // cmp eax, TAG_SCRIPT
    b.eq lay_find_first_text_deep.next
    cmp w8, #4    // cmp eax, TAG_STYLE
    b.eq lay_find_first_text_deep.next
    cmp w8, #51    // cmp eax, TAG_TEMPLATE
    b.eq lay_find_first_text_deep.next
    mov w0, w21
    mov x1, x22
    mov x2, x23
    add w3, w24, #1
    call lay_find_first_text_deep
    cbnz w8, lay_find_first_text_deep.found_ret
    b lay_find_first_text_deep.next

lay_find_first_text_deep.chk_txt:
    ldr x9, [x5, #24]    // mov r10, [r9 + NODE_TEXT_PTR]
    ldr w10, [x5, #32]    // mov r11d, [r9 + NODE_TEXT_LEN]
    cbz x9, lay_find_first_text_deep.next
// Trim leading/trailing ASCII whitespace
lay_find_first_text_deep.tl:
    cmp w10, #0
    b.le lay_find_first_text_deep.next
    ldrb w14, [x9]
    cmp w14, #32
    b.hi lay_find_first_text_deep.tr
    add x9, x9, #1
    sub w10, w10, #1
    b lay_find_first_text_deep.tl
lay_find_first_text_deep.tr:
    cmp w10, #0
    b.le lay_find_first_text_deep.next
    add x16, x9, x10
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi lay_find_first_text_deep.have_txt
    sub w10, w10, #1
    b lay_find_first_text_deep.tr
lay_find_first_text_deep.have_txt:
    cbz x22, lay_find_first_text_deep.ht_len
    str x9, [x22]
lay_find_first_text_deep.ht_len:
    cbz x23, lay_find_first_text_deep.found_ret
    str w10, [x23]
lay_find_first_text_deep.found_ret:
    mov w8, #1
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return
lay_find_first_text_deep.next:
    ldr x4, [x19, #24]    // mov r8, [rbx + LCTX_NODES]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x4, x3    // mov r12d, [r8 + rcx + NODE_NEXT_SIBLING]
    ldr w21, [x16, #20]
    b lay_find_first_text_deep.loop
lay_find_first_text_deep.nf:
    add x28, x28, #8
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
lay_find_first_text_deep.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal helper: lay_node_should_skip(rbx=ctx, edi=node_idx, rsi=node_ptr, rdx=ext_ptr) -> eax (1=skip, 0=keep)
// General HTML5/CSS4 hidden, screen-reader, template, closed dialog, and offscreen drawer filter.
// ============================================================================
lay_node_should_skip:
    cbz x1, lay_node_should_skip.skip
    ldr w8, [x1, #36]    // mov eax, [rsi + NODE_FLAGS]
    movz w13, #0x1    // test eax, (NFLAG_HIDDEN | NFLAG_SR_ONLY)
    movk w13, #0x80, lsl #16
    tst w8, w13
    b.ne lay_node_should_skip.skip
    ldr w14, [x1]    // cmp dword [rsi + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_node_should_skip.keep
    // cmp byte [rsi + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x1, #56]
    cbz w14, lay_node_should_skip.skip
    ldr w3, [x1, #4]    // mov ecx, [rsi + NODE_TAG_ID]
    cmp w3, #2    // cmp ecx, TAG_HEAD
    b.eq lay_node_should_skip.skip
    cmp w3, #3    // cmp ecx, TAG_TITLE
    b.eq lay_node_should_skip.skip
    cmp w3, #4    // cmp ecx, TAG_STYLE
    b.eq lay_node_should_skip.skip
    cmp w3, #5    // cmp ecx, TAG_SCRIPT
    b.eq lay_node_should_skip.skip
    cmp w3, #51    // cmp ecx, TAG_TEMPLATE
    b.eq lay_node_should_skip.skip
    cmp w3, #55    // cmp ecx, TAG_SOURCE
    b.eq lay_node_should_skip.skip
    cmp w3, #60    // cmp ecx, TAG_NOSCRIPT
    b.eq lay_node_should_skip.skip

// Check CssExt: CEEF_SR_ONLY and offscreen / hidden fixed/absolute popovers & drawers
    cbz x2, lay_node_should_skip.chk_attrs
    ldrb w14, [x2, #251]    // test byte [rdx + CE_EXTRA_FLAGS], CEEF_SR_ONLY
    tst w14, #0x8
    b.ne lay_node_should_skip.skip
    tst w8, #0x80008    // test eax, (NFLAG_POS_FIXED | NFLAG_POS_ABS)
    b.eq lay_node_should_skip.chk_attrs
// Out-of-flow hidden popovers/dropdowns (visibility:hidden or opacity:0) occupy zero flow & paint nothing!
    ldr w14, [x2, #80]    // test dword [rdx + CE_POS_MASK], CEPM_VIS_HIDDEN
    tst w14, #0x40
    b.ne lay_node_should_skip.skip
    ldrb w14, [x1, #39]    // cmp byte [rsi + NODE_OPACITY_OFF], 1
    cmp w14, #1
    b.eq lay_node_should_skip.skip
    ldr w14, [x2, #264]    // cmp dword [rdx + CE_TX_PCT], -90
    cmn w14, #90
    b.le lay_node_should_skip.skip
    ldr w14, [x2, #268]    // cmp dword [rdx + CE_TY_PCT], -90
    cmn w14, #90
    b.le lay_node_should_skip.skip
    ldr w14, [x2, #32]    // cmp dword [rdx + CE_TX], -500
    cmn w14, #500
    b.le lay_node_should_skip.skip
    ldr w14, [x2, #36]    // cmp dword [rdx + CE_TY], -500
    cmn w14, #500
    b.le lay_node_should_skip.skip
// Offscreen-anchored rotated corner ribbons (e.g. top:-64px; right:-64px; transform:rotate(45deg))
    ldr w14, [x2, #80]    // test dword [rdx + CE_POS_MASK], CEPM_ROTATED
    tst w14, #0x20000000
    b.eq lay_node_should_skip.chk_attrs
    ldr w14, [x2, #64]    // cmp dword [rdx + CE_TOP], -16
    cmn w14, #16
    b.gt lay_node_should_skip.chk_attrs
    ldr w14, [x2, #72]    // cmp dword [rdx + CE_RIGHT], -16
    cmn w14, #16
    b.le lay_node_should_skip.skip
    ldr w14, [x2, #68]    // cmp dword [rdx + CE_LEFT], -16
    cmn w14, #16
    b.le lay_node_should_skip.skip

lay_node_should_skip.chk_attrs:
// Closed <dialog> without open attribute -> skip!
    cmp w3, #50    // cmp ecx, TAG_DIALOG
    b.eq lay_node_should_skip.chk_dialog
// Fast exit if element has no attributes at all
    ldr w14, [x1, #40]    // cmp dword [rsi + NODE_FIRST_ATTR], 0
    cmp w14, #0
    b.lt lay_node_should_skip.keep
// Check HTML [hidden] attribute (unless author CSS explicitly set flex/grid/inline-flex)
    ldrb w8, [x1, #56]    // movzx eax, byte [rsi + NODE_STYLE_DISPLAY]
    cmp w8, #4    // cmp eax, DISPLAY_FLEX
    b.eq lay_node_should_skip.keep
    cmp w8, #5    // cmp eax, DISPLAY_GRID
    b.eq lay_node_should_skip.keep
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.eq lay_node_should_skip.keep
    str x21, [x28, #-8]!
    mov w21, w0
    mov x0, x19
    mov w1, w21
    adrp x2, str_hidden
    add x2, x2, :lo12:str_hidden
    mov w3, #6
    mov w4, #0
    mov w5, #0
    call lay_get_attr
    ldr x21, [x28], #8
    cbnz w8, lay_node_should_skip.skip
    b lay_node_should_skip.keep

lay_node_should_skip.chk_dialog:
    str x21, [x28, #-8]!
    mov w21, w0
    mov x0, x19
    mov w1, w21
    adrp x2, str_open
    add x2, x2, :lo12:str_open
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call lay_get_attr
    ldr x21, [x28], #8
    cbz w8, lay_node_should_skip.skip
lay_node_should_skip.keep:
    mov w8, #0
    return
lay_node_should_skip.skip:
    mov w8, #1
    return

// ============================================================================
// Internal helper: lay_measure_intrinsic_w(rbx=ctx, edi=node_idx, esi=avail_w, edx=depth)
//   -> eax = max_content border-box width (px)
//   -> edx = min_content border-box width (px)
// General intrinsic sizing for Flexbox, inline-flex, inline-block, and buttons.
// ============================================================================
lay_measure_intrinsic_w:
    cmp w2, #10
    b.ge lay_measure_intrinsic_w.ret_zero
    cmp w0, #0
    b.mi lay_measure_intrinsic_w.ret_zero
    ldr x3, [x19, #8]    // mov rcx, [rbx + LCTX_DOC]
    ldr w15, [x3, #32]    // cmp edi, [rcx + DOC_NODE_COUNT]
    cmp w0, w15
    b.ge lay_measure_intrinsic_w.ret_zero
    b lay_measure_intrinsic_w.start
lay_measure_intrinsic_w.ret_zero:
    mov w8, #0
    mov w2, #0
    return
lay_measure_intrinsic_w.start:

    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #128    // 5 pushes + ret + 128 = 176 (16-byte aligned!)

// Locals:
// [rsp+0]   = node_idx
// [rsp+4]   = avail_w
// [rsp+8]   = depth
// [rsp+12]  = chrome_w (p_left + p_right + bl_w + br_w)
// [rsp+16]  = saved_font_px
// [rsp+20]  = saved_scale
// [rsp+24]  = saved_bold
// [rsp+28]  = saved_tstyle
// [rsp+32]  = is_horiz (1=sum children horizontally, 0=block/vertical lines)
// [rsp+36]  = col_gap (for horizontal flex)
// [rsp+40]  = best_max
// [rsp+44]  = best_min
// [rsp+48]  = cur_line_max
// [rsp+52]  = child_cnt
// [rsp+56]  = px_size
// [rsp+60]  = style_flags
// [rsp+64]  = tmp_ptr (qword)
// [rsp+72]  = tmp_len (dword)
// [rsp+80]  = tmp_i64 (qword)
// [rsp+88]  = ext_ptr (qword)
// [rsp+96]  = is_nowrap_node (dword)
// [rsp+100] = space_w (dword)
    str w0, [x28]
    cmp w1, #32
    b.ge lay_measure_intrinsic_w.av_ok
    mov w1, #32
lay_measure_intrinsic_w.av_ok:
    str w1, [x28, #4]
    str w2, [x28, #8]

    sxtw x21, w0
    lsl x21, x21, #7
    ldr x15, [x19, #24]    // add r12, [rbx + LCTX_NODES]  ; r12 = DomNode*
    add x21, x21, x15

// --- Text node measurement ---
    ldr w14, [x21]    // cmp dword [r12 + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne lay_measure_intrinsic_w.not_text
    ldr w14, [x19, #144]    // cmp dword [rbx + LCTX_FONT_PX], 0
    cmp w14, #0
    b.lt lay_measure_intrinsic_w.ret_0_pop
    ldr x23, [x21, #24]    // mov r14, [r12 + NODE_TEXT_PTR]
    ldr w24, [x21, #32]    // mov r15d, [r12 + NODE_TEXT_LEN]
    cbz x23, lay_measure_intrinsic_w.ret_0_pop
    cmp w24, #0
    b.le lay_measure_intrinsic_w.ret_0_pop
// Trim leading/trailing ASCII whitespace
lay_measure_intrinsic_w.t_tl:
    cmp w24, #0
    b.le lay_measure_intrinsic_w.ret_0_pop
    ldrb w14, [x23]
    cmp w14, #32
    b.hi lay_measure_intrinsic_w.t_tr
    add x23, x23, #1
    sub w24, w24, #1
    b lay_measure_intrinsic_w.t_tl
lay_measure_intrinsic_w.t_tr:
    cmp w24, #0
    b.le lay_measure_intrinsic_w.ret_0_pop
    add x16, x23, x24
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi lay_measure_intrinsic_w.t_meas
    sub w24, w24, #1
    b lay_measure_intrinsic_w.t_tr
lay_measure_intrinsic_w.t_meas:
    call lay_get_text_params
    str w8, [x28, #56]    // px_size
    str w2, [x28, #60]    // style_flags
// Measure max-content width (capped at 512 chars for speed)
    mov w1, w24
    cmp w1, #512
    b.le lay_measure_intrinsic_w.t_len_ok
    mov w1, #512
lay_measure_intrinsic_w.t_len_ok:
    mov x0, x23
    ldr w2, [x28, #56]
    ldr w3, [x28, #60]
    call fb_measure_text_styled
    mov w22, w8    // max_w

// If white-space: nowrap -> min_w = max_w!
    ldr w14, [x19, #168]    // test dword [rbx + LCTX_TSTYLE], LCTX_TS_NOWRAP
    tst w14, #0x80
    b.eq lay_measure_intrinsic_w.t_find_min
    mov w8, w22
    mov w2, w22
    b lay_measure_intrinsic_w.ret_pop

lay_measure_intrinsic_w.t_find_min:
// Scan words (up to 256 bytes) to find longest single word width = min_w
    mov w9, w24
    cmp w9, #256
    b.le lay_measure_intrinsic_w.t_mw_go
    mov w9, #256
lay_measure_intrinsic_w.t_mw_go:
    mov w4, #0    // pos = 0
    mov w5, #0    // max_word_w = 0
lay_measure_intrinsic_w.t_mw_loop:
    cmp w4, w9
    b.ge lay_measure_intrinsic_w.t_mw_done
lay_measure_intrinsic_w.t_mw_ws:
    cmp w4, w9
    b.ge lay_measure_intrinsic_w.t_mw_done
    ldrb w14, [x23, x4]
    cmp w14, #32
    b.hi lay_measure_intrinsic_w.t_mw_ws_end
    add w4, w4, #1
    b lay_measure_intrinsic_w.t_mw_ws
lay_measure_intrinsic_w.t_mw_ws_end:
    mov w10, w4    // wstart
lay_measure_intrinsic_w.t_mw_scan:
    cmp w4, w9
    b.ge lay_measure_intrinsic_w.t_mw_wlen
    ldrb w14, [x23, x4]
    cmp w14, #32
    b.ls lay_measure_intrinsic_w.t_mw_wlen
    add w4, w4, #1
    b lay_measure_intrinsic_w.t_mw_scan
lay_measure_intrinsic_w.t_mw_wlen:
    mov w1, w4
    subs w1, w1, w10
    b.le lay_measure_intrinsic_w.t_mw_loop
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #8
    add x0, x23, x10
    ldr w2, [x28, #88]
    ldr w3, [x28, #92]
    call fb_measure_text_styled
    add x28, x28, #8
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cmp w8, w5
    b.le lay_measure_intrinsic_w.t_mw_loop
    mov w5, w8
    b lay_measure_intrinsic_w.t_mw_loop
lay_measure_intrinsic_w.t_mw_done:
    cmp w5, w22
    b.le lay_measure_intrinsic_w.t_mw_ok
    mov w5, w22
lay_measure_intrinsic_w.t_mw_ok:
    mov w8, w22
    mov w2, w5
    b lay_measure_intrinsic_w.ret_pop

// --- Element node measurement ---
lay_measure_intrinsic_w.not_text:
    ldr w14, [x21]    // cmp dword [r12 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_measure_intrinsic_w.ret_0_pop
    ldr w0, [x28]
    call css_get_ext
    str x8, [x28, #88]    // ext_ptr
    mov x22, x8    // r13 = ext_ptr

// Skip hidden / sr-only / template / closed dialog / offscreen drawers
    ldr w0, [x28]
    mov x1, x21
    mov x2, x22
    call lay_node_should_skip
    cbnz w8, lay_measure_intrinsic_w.ret_0_pop

// Compute box chrome = p_left + p_right + bl_w + br_w
    ldr w8, [x21, #92]    // mov eax, [r12 + NODE_STYLE_P_LEFT]
    ldr w15, [x21, #96]    // add eax, [r12 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    cbz x22, lay_measure_intrinsic_w.chr_done
    ldr w15, [x22, #120]    // add eax, [r13 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x22, #112]    // add eax, [r13 + CE_BR_W]
    add w8, w8, w15
lay_measure_intrinsic_w.chr_done:
    str w8, [x28, #12]    // chrome_w

// Check if this element itself forces nowrap / flex-shrink:0
    mov w3, #0
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_NOWRAP
    tst w14, #0x400000
    b.eq lay_measure_intrinsic_w.nw_c1
    mov w3, #1
lay_measure_intrinsic_w.nw_c1:
    cbz x22, lay_measure_intrinsic_w.nw_set
    ldrb w14, [x22, #251]    // test byte [r13 + CE_EXTRA_FLAGS], CEEF_NOWRAP
    tst w14, #0x4
    b.ne lay_measure_intrinsic_w.nw_yes
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_WS_NOWRAP
    tst w14, #0x2000
    b.ne lay_measure_intrinsic_w.nw_yes
    ldr w14, [x28, #8]
    cbnz w14, lay_measure_intrinsic_w.nw_set
    // cmp byte [r13 + CE_FLEX_SHRINK], 0
    ldrb w14, [x22, #248]
    cbnz w14, lay_measure_intrinsic_w.nw_set
lay_measure_intrinsic_w.nw_yes:
    mov w3, #1
lay_measure_intrinsic_w.nw_set:
    str w3, [x28, #96]    // is_nowrap_node

// Check explicit CE_FLEX_BASIS (at depth==0) or CE_WIDTH
    cbz x22, lay_measure_intrinsic_w.chk_leaf_tags
    mov w8, #0
    ldr w14, [x28, #8]
    cbnz w14, lay_measure_intrinsic_w.chk_ce_w
// CSS Flexbox §9.2: flex-basis: 0px / 0% (CEPM_BASIS_ZERO) overrides width: 100%!
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_BASIS_ZERO
    tst w14, #0x10000000
    b.eq lay_measure_intrinsic_w.chk_fb_nz
    ldr w8, [x22, #84]    // mov eax, [r13 + CE_MIN_W]
    cmp w8, #1
    b.ge lay_measure_intrinsic_w.fbz_ret
    mov w8, #1
lay_measure_intrinsic_w.fbz_ret:
    mov w2, w8
    b lay_measure_intrinsic_w.ret_pop
lay_measure_intrinsic_w.chk_fb_nz:
    ldr w8, [x22, #244]    // mov eax, [r13 + CE_FLEX_BASIS]
    cbnz w8, lay_measure_intrinsic_w.resolve_expl_w
lay_measure_intrinsic_w.chk_ce_w:
    ldr w8, [x22]    // mov eax, [r13 + CE_WIDTH]
    cmp w8, #0
    b.eq lay_measure_intrinsic_w.chk_leaf_tags
    b.pl lay_measure_intrinsic_w.resolve_expl_w
// CSS Sizing Level 3 §5.2: percentage width (e.g. width: 100%) cannot resolve at depth > 0
// (indefinite parent) or on flex-grow items (grow distributes free space from content/basis).
// For grow == 0 flex items (e.g. width: 100% wrapper or flex-wrap row breaker), honor avail_w
// as hypothetical main size while keeping min_w shrinkable!
    ldr w14, [x28, #8]
    cmp w14, #0
    b.gt lay_measure_intrinsic_w.chk_leaf_tags
    ldrb w3, [x21, #47]    // movzx ecx, byte [r12 + NODE_STYLE_FLEX_GROW]
    and w3, w3, #0xf
    cbnz w3, lay_measure_intrinsic_w.chk_leaf_tags
lay_measure_intrinsic_w.resolve_expl_w:
    cmp w8, #0
    b.pl lay_measure_intrinsic_w.expl_px
// Negative: -(pct * 100) relative to avail_w
    neg w8, w8
    ldr w3, [x28, #4]
    mul x8, x3, x8
    add x8, x8, #4096
    add x8, x8, #904
    mov w2, #0
    mov w3, #10000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
lay_measure_intrinsic_w.expl_px:
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_measure_intrinsic_w.expl_clamp
    ldr w15, [x28, #12]    // + chrome_w
    add w8, w8, w15
lay_measure_intrinsic_w.expl_clamp:
    ldr w3, [x22, #88]    // mov ecx, [r13 + CE_MAX_W]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.ec_min
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_measure_intrinsic_w.ec_mx_cmp
    ldr w15, [x28, #12]
    add w3, w3, w15
lay_measure_intrinsic_w.ec_mx_cmp:
    cmp w8, w3
    b.le lay_measure_intrinsic_w.ec_min
    mov w8, w3
lay_measure_intrinsic_w.ec_min:
    ldr w3, [x22, #84]    // mov ecx, [r13 + CE_MIN_W]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.ec_done
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_measure_intrinsic_w.ec_mn_cmp
    ldr w15, [x28, #12]
    add w3, w3, w15
lay_measure_intrinsic_w.ec_mn_cmp:
    cmp w8, w3
    b.ge lay_measure_intrinsic_w.ec_done
    mov w8, w3
lay_measure_intrinsic_w.ec_done:
    mov w2, w8    // min_w = explicit w (or CE_MIN_W if shrinkable)
    ldr w14, [x28, #96]
    cbnz w14, lay_measure_intrinsic_w.ret_pop
    ldr w3, [x22, #84]    // mov ecx, [r13 + CE_MIN_W]
    cmp w3, #0
    b.gt lay_measure_intrinsic_w.ec_min_ret
// Allow flex-basis or percentage-width items with shrink!=0 to shrink gracefully down to 48px
    ldr w14, [x28, #8]
    cbnz w14, lay_measure_intrinsic_w.ret_pop
    // cmp dword [r13 + CE_FLEX_BASIS], 0
    ldr w14, [x22, #244]
    cbnz w14, lay_measure_intrinsic_w.ec_sh_48
    ldr w14, [x22]    // cmp dword [r13 + CE_WIDTH], 0
    cmp w14, #0
    b.ge lay_measure_intrinsic_w.ret_pop
lay_measure_intrinsic_w.ec_sh_48:
    mov w2, #48
    cmp w2, w8
    b.le lay_measure_intrinsic_w.ret_pop
    mov w2, w8
    b lay_measure_intrinsic_w.ret_pop
lay_measure_intrinsic_w.ec_min_ret:
    mov w2, w3
    b lay_measure_intrinsic_w.ret_pop

// --- Leaf / Replaced HTML Tags ---
lay_measure_intrinsic_w.chk_leaf_tags:
    ldr w23, [x21, #4]    // mov r14d, [r12 + NODE_TAG_ID]
    cmp w23, #31    // cmp r14d, TAG_BR
    b.eq lay_measure_intrinsic_w.ret_0_pop
    cmp w23, #30    // cmp r14d, TAG_HR
    b.eq lay_measure_intrinsic_w.ret_0_pop
    cmp w23, #36    // cmp r14d, TAG_IMG
    b.eq lay_measure_intrinsic_w.leaf_img
    cmp w23, #45    // cmp r14d, TAG_SVG
    b.eq lay_measure_intrinsic_w.leaf_img
    cmp w23, #39    // cmp r14d, TAG_INPUT
    b.eq lay_measure_intrinsic_w.leaf_input
    cmp w23, #52    // cmp r14d, TAG_SELECT
    b.eq lay_measure_intrinsic_w.leaf_select
    cmp w23, #53    // cmp r14d, TAG_TEXTAREA
    b.eq lay_measure_intrinsic_w.leaf_textarea
    cmp w23, #44    // cmp r14d, TAG_CANVAS
    b.eq lay_measure_intrinsic_w.leaf_canvas
    cmp w23, #46    // cmp r14d, TAG_VIDEO
    b.eq lay_measure_intrinsic_w.leaf_video
    b lay_measure_intrinsic_w.container_meas

lay_measure_intrinsic_w.leaf_img:
    ldr w8, [x21, #100]    // mov eax, [r12 + NODE_IMG_INDEX]
    mov w24, #0
    cmp w8, #0
    b.mi lay_measure_intrinsic_w.limg_attr
    ldr x3, [x19, #8]    // mov rcx, [rbx + LCTX_DOC]
    ldr w15, [x3, #80]    // cmp eax, [rcx + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.ge lay_measure_intrinsic_w.limg_attr
    ldr x3, [x19, #40]    // mov rcx, [rbx + LCTX_IMAGES]
    cbz x3, lay_measure_intrinsic_w.limg_attr
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    // cmp dword [rcx + rax + IMG_VALID], 0
    add x16, x3, x8
    ldr w14, [x16, #36]
    cbz w14, lay_measure_intrinsic_w.limg_attr
    add x16, x3, x8    // mov r15d, [rcx + rax + IMG_WIDTH]
    ldr w24, [x16, #16]
lay_measure_intrinsic_w.limg_attr:
// For rasterized <svg>, svg_render_dom_node already computed final pixel width from CSS/viewBox!
    cmp w23, #45    // cmp r14d, TAG_SVG
    b.ne lay_measure_intrinsic_w.limg_attr_go
    cmp w24, #0
    b.gt lay_measure_intrinsic_w.limg_fin
lay_measure_intrinsic_w.limg_attr_go:
    mov x0, x19
    ldr w1, [x28]
    adrp x2, str_width
    add x2, x2, :lo12:str_width
    mov w3, #5
    add x4, x28, #64
    add x5, x28, #72
    call lay_get_attr
    cbz w8, lay_measure_intrinsic_w.limg_fin
// Ignore percentage width attributes like width="100%"
    ldr x3, [x28, #64]
    ldr w2, [x28, #72]
    cmp w2, #0
    b.le lay_measure_intrinsic_w.limg_fin
    add x16, x3, x2
    ldrb w14, [x16, #-1]
    cmp w14, #37
    b.eq lay_measure_intrinsic_w.limg_fin
    mov x0, x3
    mov x1, x2
    add x2, x28, #80
    call dec_to_i64
    ldr x8, [x28, #80]
    cmp x8, #1
    b.lt lay_measure_intrinsic_w.limg_fin
    cmp x8, #2048
    b.gt lay_measure_intrinsic_w.limg_fin
    mov w24, w8
lay_measure_intrinsic_w.limg_fin:
// Honor CSS explicit height with width:auto (e.g. aspect-ratio SVG height: 54px; width: auto!)
    cbz x22, lay_measure_intrinsic_w.limg_fin2
    // cmp dword [r13 + CE_WIDTH], 0
    ldr w14, [x22]
    cbnz w14, lay_measure_intrinsic_w.limg_fin2
    ldr w3, [x22, #4]    // mov ecx, [r13 + CE_HEIGHT]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.limg_fin2
    ldr w8, [x21, #100]    // mov eax, [r12 + NODE_IMG_INDEX]
    cmp w8, #0
    b.mi lay_measure_intrinsic_w.limg_fin2
    ldr x2, [x19, #40]    // mov rdx, [rbx + LCTX_IMAGES]
    cbz x2, lay_measure_intrinsic_w.limg_fin2
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    add x16, x2, x8    // mov edi, [rdx + rax + IMG_HEIGHT]
    ldr w0, [x16, #20]
    cmp w0, #0
    b.le lay_measure_intrinsic_w.limg_fin2
    add x16, x2, x8    // mov eax, [rdx + rax + IMG_WIDTH]
    ldr w8, [x16, #16]
    mul w8, w3, w8
    mov w2, #0
    mov w15, w0
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #1
    b.lt lay_measure_intrinsic_w.limg_fin2
    mov w24, w8
lay_measure_intrinsic_w.limg_fin2:
    cmp w24, #0
    b.gt lay_measure_intrinsic_w.limg_ok
    cmp w23, #45    // cmp r14d, TAG_SVG
    b.eq lay_measure_intrinsic_w.ret_0_pop
    mov w24, #24
lay_measure_intrinsic_w.limg_ok:
    mov w8, w24
    ldr w15, [x28, #12]
    add w8, w8, w15
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret

lay_measure_intrinsic_w.leaf_canvas:
    mov w8, #300
    ldr w15, [x28, #12]
    add w8, w8, w15
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret

lay_measure_intrinsic_w.leaf_video:
    mov w8, #320
    ldr w15, [x28, #12]
    add w8, w8, w15
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret

lay_measure_intrinsic_w.leaf_select:
    ldr w0, [x28]
    add x1, x28, #64
    add x2, x28, #72
    mov w3, #0
    call lay_find_first_text_deep
    mov w24, #120
    cbz w8, lay_measure_intrinsic_w.lsel_fin
    call lay_get_text_params
    mov w3, w2
    mov w2, w8
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    call fb_measure_text_styled
    add w8, w8, #36
    cmp w8, #90
    b.ge lay_measure_intrinsic_w.lsel_cmax
    mov w8, #90
lay_measure_intrinsic_w.lsel_cmax:
    cmp w8, #260
    b.le lay_measure_intrinsic_w.lsel_set
    mov w8, #260
lay_measure_intrinsic_w.lsel_set:
    mov w24, w8
lay_measure_intrinsic_w.lsel_fin:
    mov w8, w24
    mov w2, w24
    b lay_measure_intrinsic_w.apply_minmax_ret

lay_measure_intrinsic_w.leaf_textarea:
    ldr w8, [x28, #4]
    cmp w8, #320
    b.le lay_measure_intrinsic_w.lta_ok
    mov w8, #320
lay_measure_intrinsic_w.lta_ok:
    mov w2, #120
    cmp w2, w8
    b.le lay_measure_intrinsic_w.apply_minmax_ret
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret

lay_measure_intrinsic_w.leaf_input:
    mov x0, x19
    ldr w1, [x28]
    adrp x2, str_type
    add x2, x2, :lo12:str_type
    mov w3, #4
    add x4, x28, #64
    add x5, x28, #72
    call lay_get_attr
    cbz w8, lay_measure_intrinsic_w.linp_text
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_hidden
    add x2, x2, :lo12:str_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.ret_0_pop
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_checkbox
    add x2, x2, :lo12:str_checkbox
    mov w3, #8
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.linp_chk
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_radio
    add x2, x2, :lo12:str_radio
    mov w3, #5
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.linp_chk
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_submit
    add x2, x2, :lo12:str_submit
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.linp_btn
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_button
    add x2, x2, :lo12:str_button
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.linp_btn
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    adrp x2, str_reset
    add x2, x2, :lo12:str_reset
    mov w3, #5
    call str_eq_ci
    cbnz w8, lay_measure_intrinsic_w.linp_btn
lay_measure_intrinsic_w.linp_text:
    ldr w8, [x28, #4]
    cmp w8, #240
    b.le lay_measure_intrinsic_w.linp_t_ok
    mov w8, #240
lay_measure_intrinsic_w.linp_t_ok:
    mov w2, #100
    cmp w2, w8
    b.le lay_measure_intrinsic_w.apply_minmax_ret
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret
lay_measure_intrinsic_w.linp_chk:
    mov w8, #16
    mov w2, #16
    b lay_measure_intrinsic_w.apply_minmax_ret
lay_measure_intrinsic_w.linp_btn:
    mov x0, x19
    ldr w1, [x28]
    adrp x2, str_value
    add x2, x2, :lo12:str_value
    mov w3, #5
    add x4, x28, #64
    add x5, x28, #72
    call lay_get_attr
    cbnz w8, lay_measure_intrinsic_w.linp_b_meas
    adrp x8, str_default_submit
    add x8, x8, :lo12:str_default_submit
    str x8, [x28, #64]
    mov w14, #6
    str w14, [x28, #72]
lay_measure_intrinsic_w.linp_b_meas:
    call lay_get_text_params
    mov w3, w2
    mov w2, w8
    ldr x0, [x28, #64]
    ldr w1, [x28, #72]
    call fb_measure_text_styled
    add w8, w8, #28
    cmp w8, #64
    b.ge lay_measure_intrinsic_w.linp_b_ok
    mov w8, #64
lay_measure_intrinsic_w.linp_b_ok:
    mov w2, w8
    b lay_measure_intrinsic_w.apply_minmax_ret

// --- Container element: save/apply inherited font styles and walk children ---
lay_measure_intrinsic_w.container_meas:
    ldr w8, [x19, #144]    // mov eax, [rbx + LCTX_FONT_PX]
    str w8, [x28, #16]
    ldr w8, [x19, #96]    // mov eax, [rbx + LCTX_SCALE]
    str w8, [x28, #20]
    ldr w8, [x19, #88]    // mov eax, [rbx + LCTX_BOLD]
    str w8, [x28, #24]
    ldr w8, [x19, #168]    // mov eax, [rbx + LCTX_TSTYLE]
    str w8, [x28, #28]

// Apply this node's font-size, weight, italic, mono, uppercase, nowrap
    cbz x22, lay_measure_intrinsic_w.cm_style_node
    ldr w3, [x22, #100]    // mov ecx, [r13 + CE_FONT_SIZE]
    cbz w3, lay_measure_intrinsic_w.cm_fw
    str w3, [x19, #144]    // mov [rbx + LCTX_FONT_PX], ecx
lay_measure_intrinsic_w.cm_fw:
    ldr w3, [x22, #304]    // mov ecx, [r13 + CE_FONT_WEIGHT]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.cm_td
    cmp w3, #600
    b.lt lay_measure_intrinsic_w.cm_fw_norm
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    b lay_measure_intrinsic_w.cm_td
lay_measure_intrinsic_w.cm_fw_norm:
    str wzr, [x19, #88]    // mov dword [rbx + LCTX_BOLD], 0
lay_measure_intrinsic_w.cm_td:
    ldr w14, [x22, #296]    // test dword [r13 + CE_TEXT_DEC], 8
    tst w14, #0x8
    b.eq lay_measure_intrinsic_w.cm_nw
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_UPPERCASE
    orr w14, w14, #0x8
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_nw:
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_SERIF
    tst w14, #0x8000000
    b.eq lay_measure_intrinsic_w.cm_clr_serif
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_SERIF
    orr w14, w14, #0x40
    str w14, [x19, #168]
    ldr w14, [x22, #100]    // cmp dword [r13 + CE_FONT_SIZE], 36
    cmp w14, #36
    b.lt lay_measure_intrinsic_w.cm_nw2
    ldr w14, [x22, #304]    // cmp dword [r13 + CE_FONT_WEIGHT], 500
    cmp w14, #500
    b.lt lay_measure_intrinsic_w.cm_nw2
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    b lay_measure_intrinsic_w.cm_nw2
lay_measure_intrinsic_w.cm_clr_serif:
    ldr w14, [x19, #168]    // and dword [rbx + LCTX_TSTYLE], ~TSTYLE_SERIF
    and w14, w14, #0xffffffbf
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_nw2:
    ldrb w14, [x22, #251]    // test byte [r13 + CE_EXTRA_FLAGS], CEEF_NOWRAP
    tst w14, #0x4
    b.ne lay_measure_intrinsic_w.cm_set_nw
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_WS_NOWRAP
    tst w14, #0x2000
    b.eq lay_measure_intrinsic_w.cm_style_node
lay_measure_intrinsic_w.cm_set_nw:
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], LCTX_TS_NOWRAP
    orr w14, w14, #0x80
    str w14, [x19, #168]

lay_measure_intrinsic_w.cm_style_node:
    // cmp byte [r12 + NODE_STYLE_WEIGHT], 0
    ldrb w14, [x21, #57]
    cbz w14, lay_measure_intrinsic_w.cm_sc
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
lay_measure_intrinsic_w.cm_sc:
    ldrb w14, [x21, #60]    // cmp byte [r12 + NODE_STYLE_SCALE], 2
    cmp w14, #2
    b.ne lay_measure_intrinsic_w.cm_sc1
    mov w14, #2    // mov dword [rbx + LCTX_SCALE], 2
    str w14, [x19, #96]
    b lay_measure_intrinsic_w.cm_fl
lay_measure_intrinsic_w.cm_sc1:
    cbz x22, lay_measure_intrinsic_w.cm_fl
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_FS_SET
    tst w14, #0x400000
    b.eq lay_measure_intrinsic_w.cm_fl
    mov w14, #1    // mov dword [rbx + LCTX_SCALE], 1
    str w14, [x19, #96]
lay_measure_intrinsic_w.cm_fl:
    ldrb w8, [x21, #61]    // movzx eax, byte [r12 + NODE_STYLE_FLAGS]
    tst w8, #0x10    // test al, SFLAG_MONO
    b.eq lay_measure_intrinsic_w.cm_up
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_MONO
    orr w14, w14, #0x2
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_up:
    tst w8, #0x20    // test al, SFLAG_UPPERCASE
    b.eq lay_measure_intrinsic_w.cm_it
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_UPPERCASE
    orr w14, w14, #0x8
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_it:
    // cmp byte [r12 + NODE_STYLE_ITALIC], 0
    ldrb w14, [x21, #58]
    cbz w14, lay_measure_intrinsic_w.cm_nwf
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_ITALIC
    orr w14, w14, #0x4
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_nwf:
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_NOWRAP
    tst w14, #0x400000
    b.eq lay_measure_intrinsic_w.cm_tag_adj
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], LCTX_TS_NOWRAP
    orr w14, w14, #0x80
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_tag_adj:
    cmp w23, #28    // cmp r14d, TAG_B
    b.ne lay_measure_intrinsic_w.cm_t_c
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
lay_measure_intrinsic_w.cm_t_c:
    cmp w23, #26    // cmp r14d, TAG_CODE
    b.eq lay_measure_intrinsic_w.cm_set_m
    cmp w23, #25    // cmp r14d, TAG_PRE
    b.ne lay_measure_intrinsic_w.cm_t_i
lay_measure_intrinsic_w.cm_set_m:
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_MONO
    orr w14, w14, #0x2
    str w14, [x19, #168]
lay_measure_intrinsic_w.cm_t_i:
    cmp w23, #29    // cmp r14d, TAG_I
    b.ne lay_measure_intrinsic_w.cm_mode
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_ITALIC
    orr w14, w14, #0x4
    str w14, [x19, #168]

lay_measure_intrinsic_w.cm_mode:
// Determine horizontal summing mode vs block line-stacking mode
    str wzr, [x28, #32]    // is_horiz = 0
    str wzr, [x28, #36]    // col_gap = 0
    ldrb w8, [x21, #56]    // movzx eax, byte [r12 + NODE_STYLE_DISPLAY]
    cmp w8, #4    // cmp eax, DISPLAY_FLEX
    b.eq lay_measure_intrinsic_w.cm_is_flex
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.eq lay_measure_intrinsic_w.cm_is_flex
    cmp w8, #2    // cmp eax, DISPLAY_INLINE
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w8, #3    // cmp eax, DISPLAY_INLINE_BLOCK
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w8, #10    // cmp eax, DISPLAY_CONTENTS
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w8, #6    // cmp eax, DISPLAY_TABLE
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w8, #7    // cmp eax, DISPLAY_TABLE_ROW
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w8, #1    // cmp eax, DISPLAY_BLOCK
    b.eq lay_measure_intrinsic_w.cm_walk
    cmp w8, #5    // cmp eax, DISPLAY_GRID
    b.eq lay_measure_intrinsic_w.cm_is_grid
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #21    // cmp r14d, TAG_A
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #37    // cmp r14d, TAG_SPAN
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #28    // cmp r14d, TAG_B
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #29    // cmp r14d, TAG_I
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #26    // cmp r14d, TAG_CODE
    b.eq lay_measure_intrinsic_w.cm_set_h
    cmp w23, #41    // cmp r14d, TAG_LABEL
    b.eq lay_measure_intrinsic_w.cm_set_h
    b lay_measure_intrinsic_w.cm_walk

lay_measure_intrinsic_w.cm_is_grid:
// Multi-column CSS Grid: measure columns horizontally (with column-gap)!
    ldrb w14, [x21, #37]    // cmp byte [r12 + NODE_GRID_COLS_OFF], 2
    cmp w14, #2
    b.lo lay_measure_intrinsic_w.cm_walk
    mov w14, #1
    str w14, [x28, #32]
    ldrb w3, [x21, #63]    // movzx ecx, byte [r12 + NODE_STYLE_FLEX_GAP]
    cbz x22, lay_measure_intrinsic_w.cm_gg_st
    ldr w14, [x22, #280]    // cmp dword [r13 + CE_COL_GAP], 0
    cmp w14, #0
    b.le lay_measure_intrinsic_w.cm_gg_st
    ldr w3, [x22, #280]    // mov ecx, [r13 + CE_COL_GAP]
lay_measure_intrinsic_w.cm_gg_st:
    str w3, [x28, #36]
    b lay_measure_intrinsic_w.cm_walk
lay_measure_intrinsic_w.cm_is_flex:
    ldrb w3, [x21, #44]    // movzx ecx, byte [r12 + NODE_STYLE_FLEX_DIR]
    and w3, w3, #0x7f
    cmp w3, #1    // cmp ecx, FLEX_DIR_COL
    b.eq lay_measure_intrinsic_w.cm_walk
    mov w14, #1    // horizontal flex row!
    str w14, [x28, #32]
    ldrb w3, [x21, #63]    // movzx ecx, byte [r12 + NODE_STYLE_FLEX_GAP]
    cbz x22, lay_measure_intrinsic_w.cm_fg_st
    ldr w14, [x22, #280]    // cmp dword [r13 + CE_COL_GAP], 0
    cmp w14, #0
    b.le lay_measure_intrinsic_w.cm_fg_st
    ldr w3, [x22, #280]    // mov ecx, [r13 + CE_COL_GAP]
lay_measure_intrinsic_w.cm_fg_st:
    str w3, [x28, #36]
    b lay_measure_intrinsic_w.cm_walk
lay_measure_intrinsic_w.cm_set_h:
    mov w14, #1
    str w14, [x28, #32]

lay_measure_intrinsic_w.cm_walk:
    str wzr, [x28, #40]    // best_max = 0
    str wzr, [x28, #44]    // best_min = 0
    str wzr, [x28, #48]    // cur_line_max = 0
    str wzr, [x28, #52]    // child_cnt = 0
    ldr w24, [x21, #12]    // mov r15d, [r12 + NODE_FIRST_CHILD]

lay_measure_intrinsic_w.cm_ch_loop:
    cmp w24, #0
    b.mi lay_measure_intrinsic_w.cm_ch_done
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #32]    // cmp r15d, [rax + DOC_NODE_COUNT]
    cmp w24, w15
    b.ge lay_measure_intrinsic_w.cm_ch_done

    sxtw x3, w24
    lsl x3, x3, #7
    ldr x15, [x19, #24]    // add rcx, [rbx + LCTX_NODES]  ; child DomNode*
    add x3, x3, x15

// Skip out-of-flow positioned children
    ldr w14, [x3]    // cmp dword [rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_measure_intrinsic_w.cm_ch_go
    ldr w14, [x3, #36]    // test dword [rcx + NODE_FLAGS], (NFLAG_POS_ABS | NFLAG_POS_FIXED)
    tst w14, #0x80008
    b.ne lay_measure_intrinsic_w.cm_ch_next

// Break virtual line on <br>
    ldr w14, [x3, #4]    // cmp dword [rcx + NODE_TAG_ID], TAG_BR
    cmp w14, #31
    b.ne lay_measure_intrinsic_w.cm_ch_go
    ldr w8, [x28, #48]
    ldr w15, [x28, #40]
    cmp w8, w15
    b.le lay_measure_intrinsic_w.cm_br_rst
    str w8, [x28, #40]
lay_measure_intrinsic_w.cm_br_rst:
    str wzr, [x28, #48]
    b lay_measure_intrinsic_w.cm_ch_next

lay_measure_intrinsic_w.cm_ch_go:
    str x3, [x28, #-8]!
    mov w0, w24
    ldr w1, [x28, #12]
    ldr w2, [x28, #16]
    add w2, w2, #1
    call lay_measure_intrinsic_w    // eax = ch_max, edx = ch_min
    ldr x3, [x28], #8

// Add child horizontal margins (if positive) for elements
    ldr w14, [x3]    // cmp dword [rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_measure_intrinsic_w.cm_ch_comb
    ldr w4, [x3, #76]    // mov r8d, [rcx + NODE_STYLE_M_LEFT]
    cmp w4, #0
    b.le lay_measure_intrinsic_w.cm_cmr
    add w8, w8, w4
    add w2, w2, w4
lay_measure_intrinsic_w.cm_cmr:
    ldr w4, [x3, #80]    // mov r8d, [rcx + NODE_STYLE_M_RIGHT]
    cmp w4, #0
    b.le lay_measure_intrinsic_w.cm_ch_comb
    add w8, w8, w4
    add w2, w2, w4

lay_measure_intrinsic_w.cm_ch_comb:
    cmp w8, #0
    b.le lay_measure_intrinsic_w.cm_ch_next

    ldr w14, [x28, #32]
    cbnz w14, lay_measure_intrinsic_w.cm_comb_horiz

// Block container: check if child is block-level vs inline
    ldr w14, [x3]    // cmp dword [rcx + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.eq lay_measure_intrinsic_w.cm_comb_inline
    ldrb w4, [x3, #56]    // movzx r8d, byte [rcx + NODE_STYLE_DISPLAY]
    cmp w4, #2    // cmp r8d, DISPLAY_INLINE
    b.eq lay_measure_intrinsic_w.cm_comb_inline
    cmp w4, #3    // cmp r8d, DISPLAY_INLINE_BLOCK
    b.eq lay_measure_intrinsic_w.cm_comb_inline
    cmp w4, #9    // cmp r8d, DISPLAY_INLINE_FLEX
    b.eq lay_measure_intrinsic_w.cm_comb_inline
    cmp w4, #10    // cmp r8d, DISPLAY_CONTENTS
    b.eq lay_measure_intrinsic_w.cm_comb_inline
// Block child: flush cur_line_max, take max(best_max, ch_max)
    ldr w5, [x28, #48]
    ldr w15, [x28, #40]
    cmp w5, w15
    b.le lay_measure_intrinsic_w.cm_blk_m
    str w5, [x28, #40]
lay_measure_intrinsic_w.cm_blk_m:
    str wzr, [x28, #48]
    ldr w15, [x28, #40]
    cmp w8, w15
    b.le lay_measure_intrinsic_w.cm_blk_min
    str w8, [x28, #40]
lay_measure_intrinsic_w.cm_blk_min:
    ldr w15, [x28, #44]
    cmp w2, w15
    b.le lay_measure_intrinsic_w.cm_ch_next
    str w2, [x28, #44]
    b lay_measure_intrinsic_w.cm_ch_next

lay_measure_intrinsic_w.cm_comb_inline:
    ldr w14, [x28, #48]
    add w14, w14, w8
    str w14, [x28, #48]
    ldr w15, [x28, #44]
    cmp w2, w15
    b.le lay_measure_intrinsic_w.cm_ch_next
    str w2, [x28, #44]
    b lay_measure_intrinsic_w.cm_ch_next

lay_measure_intrinsic_w.cm_comb_horiz:
// Add gap before 2nd+ child
    ldr w14, [x28, #52]
    cbz w14, lay_measure_intrinsic_w.cm_h_add
    ldr w4, [x28, #36]
    ldr w14, [x28, #40]
    add w14, w14, w4
    str w14, [x28, #40]
    ldr w14, [x28, #44]
    add w14, w14, w4
    str w14, [x28, #44]
lay_measure_intrinsic_w.cm_h_add:
    ldr w14, [x28, #40]
    add w14, w14, w8
    str w14, [x28, #40]
// For horizontal flex/inline: accumulate min_w if nowrap or flex-row, else max(min_w)
    ldr w14, [x28, #96]
    cbnz w14, lay_measure_intrinsic_w.cm_h_min_sum
    ldr w14, [x28, #36]
    cmp w14, #0
    b.gt lay_measure_intrinsic_w.cm_h_min_sum
    ldrb w14, [x21, #56]    // cmp byte [r12 + NODE_STYLE_DISPLAY], DISPLAY_FLEX
    cmp w14, #4
    b.eq lay_measure_intrinsic_w.cm_h_min_sum
    ldrb w14, [x21, #56]    // cmp byte [r12 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_FLEX
    cmp w14, #9
    b.eq lay_measure_intrinsic_w.cm_h_min_sum
    ldr w15, [x28, #44]
    cmp w2, w15
    b.le lay_measure_intrinsic_w.cm_h_cnt
    str w2, [x28, #44]
    b lay_measure_intrinsic_w.cm_h_cnt
lay_measure_intrinsic_w.cm_h_min_sum:
    ldr w14, [x28, #44]
    add w14, w14, w2
    str w14, [x28, #44]
lay_measure_intrinsic_w.cm_h_cnt:
    ldr w14, [x28, #52]
    add w14, w14, #1
    str w14, [x28, #52]

lay_measure_intrinsic_w.cm_ch_next:
    sxtw x8, w24
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w24, [x8, #20]    // mov r15d, [rax + NODE_NEXT_SIBLING]
    b lay_measure_intrinsic_w.cm_ch_loop

lay_measure_intrinsic_w.cm_ch_done:
// Flush final virtual line
    ldr w8, [x28, #48]
    ldr w15, [x28, #40]
    cmp w8, w15
    b.le lay_measure_intrinsic_w.cm_chk_aft
    str w8, [x28, #40]
lay_measure_intrinsic_w.cm_chk_aft:
// Account for inline ::after text content (e.g. dropdown caret) or inline-block pseudo separator
    ldr x22, [x28, #88]
    cbz x22, lay_measure_intrinsic_w.cm_restore_st
    ldr w14, [x22, #80]    // test dword [r13 + CE_POS_MASK], CEPM_AFT_BOX
    tst w14, #0x800
    b.eq lay_measure_intrinsic_w.cm_chk_aft_txt
    ldr w14, [x22, #344]    // test dword [r13 + CE_AFT_FLAGS], CEPF_INLINE
    tst w14, #0x8
    b.eq lay_measure_intrinsic_w.cm_chk_aft_txt
    ldr w14, [x28, #40]
    add w14, w14, #15
    str w14, [x28, #40]
    ldr w14, [x28, #44]
    add w14, w14, #15
    str w14, [x28, #44]
    b lay_measure_intrinsic_w.cm_restore_st
lay_measure_intrinsic_w.cm_chk_aft_txt:
    ldr w1, [x22, #52]    // mov esi, [r13 + CE_AFTER_LEN]
    cmp w1, #0
    b.le lay_measure_intrinsic_w.cm_restore_st
    ldr x0, [x22, #56]    // mov rdi, [r13 + CE_AFTER_PTR]
    cbz x0, lay_measure_intrinsic_w.cm_restore_st
    stp x1, x0, [x28, #-16]!
    call lay_get_text_params
    mov w3, w2
    mov w2, w8
    ldp x1, x0, [x28], #16
    call fb_measure_text_styled
    add w8, w8, #6
    ldr w14, [x28, #40]
    add w14, w14, w8
    str w14, [x28, #40]
    ldr w14, [x28, #44]
    add w14, w14, w8
    str w14, [x28, #44]

lay_measure_intrinsic_w.cm_restore_st:
    ldr w8, [x28, #16]
    str w8, [x19, #144]    // mov [rbx + LCTX_FONT_PX], eax
    ldr w8, [x28, #20]
    str w8, [x19, #96]    // mov [rbx + LCTX_SCALE], eax
    ldr w8, [x28, #24]
    str w8, [x19, #88]    // mov [rbx + LCTX_BOLD], eax
    ldr w8, [x28, #28]
    str w8, [x19, #168]    // mov [rbx + LCTX_TSTYLE], eax

    ldr w8, [x28, #40]    // max_w
    ldr w2, [x28, #44]    // min_w
// For unstyled text <button> with zero explicit padding, add default 20px horiz padding
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_measure_intrinsic_w.cm_add_chr
    ldr w14, [x28, #12]
    cbnz w14, lay_measure_intrinsic_w.cm_add_chr
    cmp w8, #0
    b.le lay_measure_intrinsic_w.cm_add_chr
    add w8, w8, #20
    add w2, w2, #20
lay_measure_intrinsic_w.cm_add_chr:
    ldr w15, [x28, #12]    // + chrome_w
    add w8, w8, w15
    ldr w15, [x28, #12]
    add w2, w2, w15

// If nowrap / flex-shrink:0 / button -> min_w = max_w!
    ldr w14, [x28, #96]
    cbnz w14, lay_measure_intrinsic_w.cm_min_eq_max
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_measure_intrinsic_w.apply_minmax_ret
lay_measure_intrinsic_w.cm_min_eq_max:
    mov w2, w8

lay_measure_intrinsic_w.apply_minmax_ret:
    ldr x22, [x28, #88]
    cbz x22, lay_measure_intrinsic_w.cap_ret
    ldr w3, [x22, #88]    // mov ecx, [r13 + CE_MAX_W]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.amr_min
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_measure_intrinsic_w.amr_mx_c
    ldr w15, [x28, #12]
    add w3, w3, w15
lay_measure_intrinsic_w.amr_mx_c:
    cmp w8, w3
    b.le lay_measure_intrinsic_w.amr_mx_m
    mov w8, w3
lay_measure_intrinsic_w.amr_mx_m:
    cmp w2, w3
    b.le lay_measure_intrinsic_w.amr_min
    mov w2, w3
lay_measure_intrinsic_w.amr_min:
    ldr w3, [x22, #84]    // mov ecx, [r13 + CE_MIN_W]
    cmp w3, #0
    b.le lay_measure_intrinsic_w.cap_ret
    ldr w14, [x21, #36]    // test dword [r12 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_measure_intrinsic_w.amr_mn_c
    ldr w15, [x28, #12]
    add w3, w3, w15
lay_measure_intrinsic_w.amr_mn_c:
    cmp w8, w3
    b.ge lay_measure_intrinsic_w.amr_mn_m
    mov w8, w3
lay_measure_intrinsic_w.amr_mn_m:
    cmp w2, w3
    b.ge lay_measure_intrinsic_w.cap_ret
    mov w2, w3

lay_measure_intrinsic_w.cap_ret:
    ldr w3, [x28, #4]
    lsl w3, w3, #2    // cap at 4 * avail_w
    cmp w8, w3
    b.le lay_measure_intrinsic_w.cap_min
    mov w8, w3
lay_measure_intrinsic_w.cap_min:
    cmp w2, w8
    b.le lay_measure_intrinsic_w.ret_pop
    mov w2, w8
    b lay_measure_intrinsic_w.ret_pop

lay_measure_intrinsic_w.ret_0_pop:
    mov w8, #0
    mov w2, #0
lay_measure_intrinsic_w.ret_pop:
    add x28, x28, #128
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_tr_has_nested_table(rbx=ctx, edi=tr_node_idx) -> eax (1 if wrapper table row)
// Checks if any direct <td>/<th> child of <tr> contains a direct <table> child.
// ============================================================================
lay_tr_has_nested_table:
    ldr x4, [x19, #24]    // mov r8, [rbx + LCTX_NODES]
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w5, [x8, #32]    // mov r9d, [rax + DOC_NODE_COUNT]
    sxtw x3, w0
    lsl x3, x3, #7
    add x16, x4, x3    // mov edx, [r8 + rcx + NODE_FIRST_CHILD]
    ldr w2, [x16, #12]
lay_tr_has_nested_table.td_loop:
    cmp w2, #0
    b.mi lay_tr_has_nested_table.no
    cmp w2, w5
    b.ge lay_tr_has_nested_table.no
    sxtw x3, w2
    lsl x3, x3, #7
    add x16, x4, x3    // mov eax, [r8 + rcx + NODE_TAG_ID]
    ldr w8, [x16, #4]
    cmp w8, #35    // cmp eax, TAG_TD
    b.eq lay_tr_has_nested_table.chk_td
    cmp w8, #34    // cmp eax, TAG_TH
    b.ne lay_tr_has_nested_table.td_next
lay_tr_has_nested_table.chk_td:
    add x16, x4, x3    // mov r10d, [r8 + rcx + NODE_FIRST_CHILD]
    ldr w9, [x16, #12]
lay_tr_has_nested_table.ch_loop:
    cmp w9, #0
    b.mi lay_tr_has_nested_table.td_next
    cmp w9, w5
    b.ge lay_tr_has_nested_table.td_next
    sxtw x10, w9
    lsl x10, x10, #7
    add x16, x4, x10    // cmp dword [r8 + r11 + NODE_TAG_ID], TAG_TABLE
    ldr w14, [x16, #4]
    cmp w14, #32
    b.eq lay_tr_has_nested_table.yes
    add x16, x4, x10    // mov r10d, [r8 + r11 + NODE_NEXT_SIBLING]
    ldr w9, [x16, #20]
    b lay_tr_has_nested_table.ch_loop
lay_tr_has_nested_table.td_next:
    add x16, x4, x3    // mov edx, [r8 + rcx + NODE_NEXT_SIBLING]
    ldr w2, [x16, #20]
    b lay_tr_has_nested_table.td_loop
lay_tr_has_nested_table.yes:
    mov w8, #1
    return
lay_tr_has_nested_table.no:
    mov w8, #0
    return

// ============================================================================
// Internal helper: lay_cell_measure(rbx=ctx, edi=node_idx, esi=depth)
//   -> eax = visible non-ws char count (capped at 64)
//   -> edx = ctrl_kind (0=none, 1=small img <=40px, 2=input/button/canvas/large img)
// Lightweight bounded subtree inspection for horizontal <tr> column sizing.
// ============================================================================
lay_cell_measure:
    mov w8, #0
    mov w2, #0
    cmp w1, #8
    b.ge lay_cell_measure.ret_now
    cmp w0, #0
    b.mi lay_cell_measure.ret_now
    ldr x3, [x19, #8]    // mov rcx, [rbx + LCTX_DOC]
    ldr w15, [x3, #32]    // cmp edi, [rcx + DOC_NODE_COUNT]
    cmp w0, w15
    b.ge lay_cell_measure.ret_now

    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24    // 4 pushes + ret + 24 = 64 (16-byte aligned)
// [rsp+0] = total_chars, [rsp+4] = ctrl_kind, [rsp+8] = depth, [rsp+16] = tmp_val
    str wzr, [x28]
    str wzr, [x28, #4]
    str w1, [x28, #8]

    ldr x21, [x19, #24]    // mov r12, [rbx + LCTX_NODES]
// Shadow DOM v1: if container hosts a ShadowRoot, collect shadow root's children!
    str x0, [x28, #-8]!
    mov w1, w0
    ldr x0, [x19, #8]    // mov rdi, [rbx + LCTX_DOC]
    call dom_get_shadow_root
    ldr x0, [x28], #8
    cmp w8, #0
    b.mi lay_cell_measure.cf_use_self
    mov w0, w8
lay_cell_measure.cf_use_self:
    sxtw x8, w0
    lsl x8, x8, #7
    add x16, x21, x8    // mov r13d, [r12 + rax + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]

lay_cell_measure.loop:
    cmp w22, #0
    b.mi lay_cell_measure.done
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #32]    // cmp r13d, [rax + DOC_NODE_COUNT]
    cmp w22, w15
    b.ge lay_cell_measure.done
    ldr w14, [x28]
    cmp w14, #64
    b.lt lay_cell_measure.chk_node
    ldr w14, [x28, #4]
    cmp w14, #2
    b.ge lay_cell_measure.done

lay_cell_measure.chk_node:
    sxtw x3, w22
    lsl x3, x3, #7
    add x23, x21, x3
    ldr w14, [x23, #36]    // test dword [r14 + NODE_FLAGS], NFLAG_HIDDEN
    tst w14, #0x1
    b.ne lay_cell_measure.next

    ldr w8, [x23]    // mov eax, [r14 + NODE_TYPE]
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.eq lay_cell_measure.is_text
    cmp w8, #1    // cmp eax, NODE_ELEMENT
    b.ne lay_cell_measure.next

    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x23, #56]
    cbz w14, lay_cell_measure.next
    ldr w8, [x23, #4]    // mov eax, [r14 + NODE_TAG_ID]
    cmp w8, #5    // cmp eax, TAG_SCRIPT
    b.eq lay_cell_measure.next
    cmp w8, #4    // cmp eax, TAG_STYLE
    b.eq lay_cell_measure.next
    cmp w8, #2    // cmp eax, TAG_HEAD
    b.eq lay_cell_measure.next
    cmp w8, #3    // cmp eax, TAG_TITLE
    b.eq lay_cell_measure.next

    cmp w8, #40    // cmp eax, TAG_BUTTON
    b.eq lay_cell_measure.mark_ctrl2
    cmp w8, #44    // cmp eax, TAG_CANVAS
    b.eq lay_cell_measure.mark_ctrl2
    cmp w8, #39    // cmp eax, TAG_INPUT
    b.eq lay_cell_measure.chk_input
    cmp w8, #36    // cmp eax, TAG_IMG
    b.eq lay_cell_measure.chk_img
    cmp w8, #45    // cmp eax, TAG_SVG
    b.eq lay_cell_measure.chk_img
    ldrb w14, [x23, #61]    // test byte [r14 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_cell_measure.recurse
    ldr w14, [x28, #4]
    cmp w14, #1
    b.ge lay_cell_measure.recurse
    mov w14, #1
    str w14, [x28, #4]
    b lay_cell_measure.recurse

lay_cell_measure.chk_input:
// Skip type="hidden"
    adrp x2, str_type
    add x2, x2, :lo12:str_type
    mov w3, #4
    add x4, x28, #16
    add x5, x28, #12
    mov x0, x19
    mov w1, w22
    call lay_get_attr
    cbz w8, lay_cell_measure.mark_ctrl2
    ldr x0, [x28, #16]
    ldr w1, [x28, #12]
    adrp x2, str_hidden
    add x2, x2, :lo12:str_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_cell_measure.next
lay_cell_measure.mark_ctrl2:
    mov w14, #2
    str w14, [x28, #4]
    b lay_cell_measure.recurse

lay_cell_measure.chk_img:
// Check if valid decoded image with width > 40 -> ctrl_kind=2, else 1
    ldr w8, [x23, #100]    // mov eax, [r14 + NODE_IMG_INDEX]
    cmp w8, #0
    b.mi lay_cell_measure.img_small
    ldr x3, [x19, #8]    // mov rcx, [rbx + LCTX_DOC]
    ldr w15, [x3, #80]    // cmp eax, [rcx + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.ge lay_cell_measure.img_small
    ldr x3, [x19, #40]    // mov rcx, [rbx + LCTX_IMAGES]
    cbz x3, lay_cell_measure.img_small
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    // cmp dword [rcx + rax + IMG_VALID], 0
    add x16, x3, x8
    ldr w14, [x16, #36]
    cbz w14, lay_cell_measure.img_small
    add x16, x3, x8    // cmp dword [rcx + rax + IMG_WIDTH], 40
    ldr w14, [x16, #16]
    cmp w14, #40
    b.gt lay_cell_measure.mark_ctrl2
lay_cell_measure.img_small:
    ldr w14, [x28, #4]
    cmp w14, #1
    b.ge lay_cell_measure.next
    mov w14, #1
    str w14, [x28, #4]
    b lay_cell_measure.next

lay_cell_measure.is_text:
    ldr x1, [x23, #24]    // mov rsi, [r14 + NODE_TEXT_PTR]
    ldr w3, [x23, #32]    // mov ecx, [r14 + NODE_TEXT_LEN]
    cbz x1, lay_cell_measure.next
    mov w4, #0
    ldr w5, [x28]
lay_cell_measure.t_cnt:
    cmp w4, w3
    b.ge lay_cell_measure.t_done
    cmp w5, #64
    b.ge lay_cell_measure.t_done
    ldrb w14, [x1, x4]
    cmp w14, #32
    b.ls lay_cell_measure.t_inc
    add w5, w5, #1
lay_cell_measure.t_inc:
    add w4, w4, #1
    b lay_cell_measure.t_cnt
lay_cell_measure.t_done:
    str w5, [x28]
    b lay_cell_measure.next

lay_cell_measure.recurse:
    mov w0, w22
    ldr w1, [x28, #8]
    add w1, w1, #1
    call lay_cell_measure
    ldr w14, [x28]
    add w14, w14, w8
    str w14, [x28]
    ldr w14, [x28]
    cmp w14, #64
    b.le lay_cell_measure.r_c
    mov w14, #64
    str w14, [x28]
lay_cell_measure.r_c:
    ldr w15, [x28, #4]
    cmp w2, w15
    b.le lay_cell_measure.next
    str w2, [x28, #4]

lay_cell_measure.next:
    ldr w22, [x23, #20]    // mov r13d, [r14 + NODE_NEXT_SIBLING]
    b lay_cell_measure.loop

lay_cell_measure.done:
    ldr w8, [x28]
    ldr w2, [x28, #4]
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
lay_cell_measure.ret_now:
    return

// ============================================================================
// Internal helper: lay_layout_tr_row(rbx=ctx, edi=tr_node_idx) -> eax (1 handled, 0 fallback)
// Lays out >= 2 direct visible <td>/<th> children side-by-side in independent
// horizontal columns starting at the same row_y so inner block elements
// (<center>, <div>) in one cell never push sibling cells onto the next line.
// ============================================================================
lay_layout_tr_row:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #768    // 5 pushes + ret = 48B; 768 % 16 == 0 -> aligned!
    sub x16, x20, #512    // save tr_node_idx
    str w0, [x16]
    sub x16, x20, #760    // tr_min_h = 0
    str wzr, [x16]

// Locals:
// [rbp - 40]  = n_cells (i32)
// [rbp - 44]  = row_y (i32)
// [rbp - 48]  = row_left (i32)
// [rbp - 52]  = row_right (i32)
// [rbp - 56]  = row_w (i32)
// [rbp - 60]  = max_y (i32)
// [rbp - 64]  = gap (i32)
// [rbp - 68]  = has_long (i32)
// [rbp - 72]  = fixed_sum (i32)
// [rbp - 76]  = weight_sum (i32)
// [rbp - 80]  = flex_count (i32)
// [rbp - 84]  = rem_w (i32)
// [rbp - 96]  = tmp_ptr (qword)
// [rbp - 104] = tmp_len (i32)
// [rbp - 112] = tmp_i64 (qword)
// Arrays (12 dwords = 48 bytes each):
// [rbp - 160] = cell_idx[12]
// [rbp - 208] = cell_chars[12]
// [rbp - 256] = cell_ctrl[12]
// [rbp - 304] = cell_flags[12] (bit0=is_th, bit1=has_colspan2)
// [rbp - 352] = col_w[12]
// [rbp - 400] = col_x[12]
// [rbp - 448] = cell_weight[12]
// [rbp - 504] = saved_ctx (48B) + [rbp - 456] = saved_in_code (4B)

    ldr x21, [x19, #24]    // mov r12, [rbx + LCTX_NODES]
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w22, [x8, #32]    // mov r13d, [rax + DOC_NODE_COUNT]
    sxtw x3, w0
    lsl x3, x3, #7
    add x16, x21, x3    // mov r14d, [r12 + rcx + NODE_FIRST_CHILD]
    ldr w23, [x16, #12]
    mov w24, #0    // n_cells = 0

lay_layout_tr_row.collect:
    cmp w23, #0
    b.mi lay_layout_tr_row.collect_done
    cmp w23, w22
    b.ge lay_layout_tr_row.collect_done
    cmp w24, #12
    b.ge lay_layout_tr_row.collect_done
    sxtw x3, w23
    lsl x3, x3, #7
    add x4, x21, x3
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], NFLAG_HIDDEN
    tst w14, #0x1
    b.ne lay_layout_tr_row.col_next
    ldr w14, [x4]    // cmp dword [r8 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_layout_tr_row.col_next
    // cmp byte [r8 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x4, #56]
    cbz w14, lay_layout_tr_row.col_next
    ldr w8, [x4, #4]    // mov eax, [r8 + NODE_TAG_ID]
    cmp w8, #35    // cmp eax, TAG_TD
    b.eq lay_layout_tr_row.col_add
    cmp w8, #34    // cmp eax, TAG_TH
    b.ne lay_layout_tr_row.col_next
lay_layout_tr_row.col_add:
    sub x5, x20, #160
    str w23, [x5, x24, lsl #2]
    mov w2, #0
    cmp w8, #34    // cmp eax, TAG_TH
    b.ne lay_layout_tr_row.col_flg
    mov w2, #1
lay_layout_tr_row.col_flg:
    sub x5, x20, #304
    str w2, [x5, x24, lsl #2]
    add w24, w24, #1
lay_layout_tr_row.col_next:
    ldr w23, [x4, #20]    // mov r14d, [r8 + NODE_NEXT_SIBLING]
    b lay_layout_tr_row.collect

lay_layout_tr_row.collect_done:
    cmp w24, #2
    b.lt lay_layout_tr_row.fallback
    str w24, [x20, #-40]    // n_cells

    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x20, #-48]
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    str w3, [x20, #-52]
    sub w3, w3, w8    // row_w
    cmp w3, #80
    b.lt lay_layout_tr_row.fallback
    str w3, [x20, #-56]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x20, #-44]    // row_y
    str w8, [x20, #-60]    // max_y = row_y

    mov w8, #8
    cmp w24, #6
    b.le lay_layout_tr_row.gap_ok
    mov w8, #4
lay_layout_tr_row.gap_ok:
    str w8, [x20, #-64]    // gap

// Measure every cell's content and check colspan >= 2
    str wzr, [x20, #-68]    // has_long = 0
    mov w23, #0    // k = 0
lay_layout_tr_row.meas_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.meas_done
    sub x5, x20, #160
    ldr w0, [x5, x23, lsl #2]
    mov w1, #0
    call lay_cell_measure    // eax=chars, edx=ctrl
    sub x5, x20, #208
    str w8, [x5, x23, lsl #2]
    sub x5, x20, #256
    str w2, [x5, x23, lsl #2]
    cmp w8, #8
    b.gt lay_layout_tr_row.set_long
    cmp w2, #2
    b.ne lay_layout_tr_row.chk_cs
lay_layout_tr_row.set_long:
    mov w14, #1
    str w14, [x20, #-68]
lay_layout_tr_row.chk_cs:
    sub x5, x20, #160
    ldr w1, [x5, x23, lsl #2]
    mov x0, x19
    adrp x2, str_colspan
    add x2, x2, :lo12:str_colspan
    mov w3, #7
    sub x4, x20, #96
    sub x5, x20, #104
    call lay_get_attr
    cbz w8, lay_layout_tr_row.meas_next
    ldr x0, [x20, #-96]
    ldr w1, [x20, #-104]
    sub x2, x20, #112
    call dec_to_i64
    ldr x14, [x20, #-112]
    cmp x14, #2
    b.lt lay_layout_tr_row.meas_next
    sub x5, x20, #304
    ldr w14, [x5, x23, lsl #2]
    orr w14, w14, #0x2
    str w14, [x5, x23, lsl #2]
lay_layout_tr_row.meas_next:
    add w23, w23, #1
    b lay_layout_tr_row.meas_loop

lay_layout_tr_row.meas_done:
// Check CSS table fixed column widths from <thead> / first <tr> (g_tbl_col_cnt == n_cells)
    adrp x16, g_tbl_col_cnt
    ldr w8, [x16, :lo12:g_tbl_col_cnt]
    ldr w15, [x20, #-40]
    cmp w8, w15
    b.ne lay_layout_tr_row.chk_kv_row
// Verify at least one column has an explicit width (>0 px or <0 pct)
    mov w3, #0
    mov w2, #0
    adrp x4, g_tbl_col_spec
    add x4, x4, :lo12:g_tbl_col_spec
lay_layout_tr_row.tblc_chk:
    cmp w3, w8
    b.ge lay_layout_tr_row.tblc_chk_done
    ldr w15, [x4, x3, lsl #2]
    orr w2, w2, w15
    add w3, w3, #1
    b lay_layout_tr_row.tblc_chk
lay_layout_tr_row.tblc_chk_done:
    cbz w2, lay_layout_tr_row.chk_kv_row
// Use 0 gap so adjacent table cells meet edge-to-edge cleanly (CSS border-spacing: 0)
    str wzr, [x20, #-64]
    ldr w9, [x20, #-56]    // rem_w = row_w
    mov w10, #0    // auto_cnt = 0
    mov w3, #0
    sub x5, x20, #352    // col_w
lay_layout_tr_row.tblc_res:
    ldr w15, [x20, #-40]
    cmp w3, w15
    b.ge lay_layout_tr_row.tblc_auto
    ldr w8, [x4, x3, lsl #2]
    cmp w8, #0
    b.eq lay_layout_tr_row.tblc_is_auto
    b.gt lay_layout_tr_row.tblc_is_px
// Percentage width: -(pct * 100)
    neg w8, w8
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    mov w2, #0
    mov w1, #10000
    mov w15, w1
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
lay_layout_tr_row.tblc_is_px:
    cmp w8, #24
    b.ge lay_layout_tr_row.tblc_st
    mov w8, #24
lay_layout_tr_row.tblc_st:
    str w8, [x5, x3, lsl #2]
    sub w9, w9, w8
    b lay_layout_tr_row.tblc_rn
lay_layout_tr_row.tblc_is_auto:
    str wzr, [x5, x3, lsl #2]
    add w10, w10, #1
lay_layout_tr_row.tblc_rn:
    add w3, w3, #1
    b lay_layout_tr_row.tblc_res
lay_layout_tr_row.tblc_auto:
    cbz w10, lay_layout_tr_row.assign_x
    cmp w9, #32
    b.ge lay_layout_tr_row.tblc_rem_ok
    mov w9, #32
lay_layout_tr_row.tblc_rem_ok:
    mov w8, w9
    mov w2, #0
    mov w15, w10    // auto_w = rem_w / auto_cnt
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #24
    b.ge lay_layout_tr_row.tblc_aw_ok
    mov w8, #24
lay_layout_tr_row.tblc_aw_ok:
    mov w3, #0
lay_layout_tr_row.tblc_afill:
    ldr w15, [x20, #-40]
    cmp w3, w15
    b.ge lay_layout_tr_row.assign_x
    ldr w14, [x5, x3, lsl #2]
    cbnz w14, lay_layout_tr_row.tblc_afn
    str w8, [x5, x3, lsl #2]
lay_layout_tr_row.tblc_afn:
    add w3, w3, #1
    b lay_layout_tr_row.tblc_afill

lay_layout_tr_row.chk_kv_row:
// Special Case 1: 2-column [<th>, <td>] key-value row (Wikipedia infobox etc.) -> 35% / 65%
    ldr w14, [x20, #-40]
    cmp w14, #2
    b.ne lay_layout_tr_row.general_cols
    sub x5, x20, #304
    ldr w14, [x5]    // cell 0 is <th>?
    tst w14, #0x1
    b.eq lay_layout_tr_row.general_cols
    ldr w14, [x5, #4]    // cell 1 is <td>?
    tst w14, #0x1
    b.ne lay_layout_tr_row.general_cols
    ldr w8, [x20, #-56]    // row_w
    mov w13, #35
    mul w8, w8, w13
    mov w2, #0
    mov w3, #100
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #80
    b.ge lay_layout_tr_row.kv_min
    mov w8, #80
lay_layout_tr_row.kv_min:
    cmp w8, #280
    b.le lay_layout_tr_row.kv_max
    mov w8, #280
lay_layout_tr_row.kv_max:
    ldr w3, [x20, #-56]
    sub w3, w3, #64
    cmp w8, w3
    b.le lay_layout_tr_row.kv_fit
    mov w8, w3
lay_layout_tr_row.kv_fit:
    sub x5, x20, #352    // col_w
    str w8, [x5]
    ldr w3, [x20, #-56]
    sub w3, w3, w8
    ldr w15, [x20, #-64]
    sub w3, w3, w15
    cmp w3, #48
    b.ge lay_layout_tr_row.kv_w1
    mov w3, #48
lay_layout_tr_row.kv_w1:
    str w3, [x5, #4]
    b lay_layout_tr_row.assign_x

lay_layout_tr_row.general_cols:
    str wzr, [x20, #-72]    // fixed_sum
    str wzr, [x20, #-76]    // weight_sum
    str wzr, [x20, #-80]    // flex_count
    mov w23, #0
lay_layout_tr_row.cls_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.cls_done
    sub x5, x20, #208
    ldr w8, [x5, x23, lsl #2]    // chars
    sub x5, x20, #256
    ldr w3, [x5, x23, lsl #2]    // ctrl
    sub x5, x20, #304
    ldr w2, [x5, x23, lsl #2]    // flags

// Empty cell: 48px if colspan>=2, else 16px
    cbnz w8, lay_layout_tr_row.cls_nonempty
    cbnz w3, lay_layout_tr_row.cls_img_only
    mov w1, #16
    tst w2, #0x2
    b.eq lay_layout_tr_row.cls_fixed
    mov w1, #48
    b lay_layout_tr_row.cls_fixed
lay_layout_tr_row.cls_img_only:
    cmp w3, #1
    b.ne lay_layout_tr_row.cls_flex
    mov w1, #28
    b lay_layout_tr_row.cls_fixed

lay_layout_tr_row.cls_nonempty:
// Short rank/index cell (1..4 chars, no ctrl, row has a substantive cell) -> 36px
    cmp w8, #4
    b.gt lay_layout_tr_row.cls_flex
    cbnz w3, lay_layout_tr_row.cls_flex
    ldr w14, [x20, #-68]
    cbz w14, lay_layout_tr_row.cls_flex
    mov w1, #36
    b lay_layout_tr_row.cls_fixed

lay_layout_tr_row.cls_fixed:
    sub x5, x20, #352
    str w1, [x5, x23, lsl #2]
    sub x5, x20, #448
    str wzr, [x5, x23, lsl #2]
    ldr w14, [x20, #-72]
    add w14, w14, w1
    str w14, [x20, #-72]
    b lay_layout_tr_row.cls_next

lay_layout_tr_row.cls_flex:
// Weight = clamp(chars, 8, 64), boosted to 48 if ctrl_kind == 2
    cmp w8, #8
    b.ge lay_layout_tr_row.cw_min
    mov w8, #8
lay_layout_tr_row.cw_min:
    cmp w8, #64
    b.le lay_layout_tr_row.cw_max
    mov w8, #64
lay_layout_tr_row.cw_max:
    cmp w3, #2
    b.ne lay_layout_tr_row.cw_set
    cmp w8, #48
    b.ge lay_layout_tr_row.cw_set
    mov w8, #48
lay_layout_tr_row.cw_set:
    sub x5, x20, #448
    str w8, [x5, x23, lsl #2]
    sub x5, x20, #352
    str wzr, [x5, x23, lsl #2]
    ldr w14, [x20, #-76]
    add w14, w14, w8
    str w14, [x20, #-76]
    ldr w14, [x20, #-80]
    add w14, w14, #1
    str w14, [x20, #-80]

lay_layout_tr_row.cls_next:
    add w23, w23, #1
    b lay_layout_tr_row.cls_loop

lay_layout_tr_row.cls_done:
// Compute net_w = row_w - (n_cells - 1) * gap
    ldr w8, [x20, #-40]
    sub w8, w8, #1
    ldr w14, [x20, #-64]
    mul w8, w14, w8
    ldr w3, [x20, #-56]
    sub w3, w3, w8    // net_w
    ldr w14, [x20, #-80]    // all cells were compact -> distribute evenly
    cbz w14, lay_layout_tr_row.all_equal

// rem_w = net_w - fixed_sum
    ldr w15, [x20, #-72]
    sub w3, w3, w15
    ldr w8, [x20, #-80]
    mov w13, #48
    mul w8, w8, w13
    cmp w3, w8
    b.lt lay_layout_tr_row.all_equal    // not enough room for fixed+flex -> distribute evenly
    str w3, [x20, #-84]    // rem_w
    mov w9, w3    // remaining flex pixels
    ldr w10, [x20, #-80]    // flex cells left
    mov w23, #0
lay_layout_tr_row.dist_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.assign_x
    sub x5, x20, #448
    ldr w8, [x5, x23, lsl #2]
    cbz w8, lay_layout_tr_row.dist_next
    subs w10, w10, #1
    b.eq lay_layout_tr_row.dist_last
    ldr w14, [x20, #-84]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x20, #-76]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #48
    b.ge lay_layout_tr_row.dist_store
    mov w8, #48
    b lay_layout_tr_row.dist_store
lay_layout_tr_row.dist_last:
    mov w8, w9
    cmp w8, #48
    b.ge lay_layout_tr_row.dist_store
    mov w8, #48
lay_layout_tr_row.dist_store:
    sub x5, x20, #352
    str w8, [x5, x23, lsl #2]
    sub w9, w9, w8
lay_layout_tr_row.dist_next:
    add w23, w23, #1
    b lay_layout_tr_row.dist_loop

lay_layout_tr_row.all_equal:
    ldr w8, [x20, #-40]
    sub w8, w8, #1
    ldr w14, [x20, #-64]
    mul w8, w14, w8
    ldr w3, [x20, #-56]
    sub w3, w3, w8
    mov w8, w3
    mov w2, #0
    ldr w15, [x20, #-40]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #24
    b.ge lay_layout_tr_row.eq_ok
    mov w8, #24
lay_layout_tr_row.eq_ok:
    mov w23, #0
    sub x5, x20, #352
lay_layout_tr_row.eq_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.assign_x
    str w8, [x5, x23, lsl #2]
    add w23, w23, #1
    b lay_layout_tr_row.eq_loop

lay_layout_tr_row.assign_x:
    ldr w9, [x20, #-48]    // cur_x = row_left
    mov w23, #0
    sub x4, x20, #400    // col_x
    sub x5, x20, #352    // col_w
lay_layout_tr_row.ax_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.layout_cells
    str w9, [x4, x23, lsl #2]
    ldr w15, [x5, x23, lsl #2]
    add w9, w9, w15
    ldr w15, [x20, #-64]
    add w9, w9, w15
    add w23, w23, #1
    b lay_layout_tr_row.ax_loop

lay_layout_tr_row.layout_cells:
// Check <tr> explicit height (e.g. .react-directory-row { height: 40px })
    sub x16, x20, #512
    ldr w0, [x16]
    call css_get_ext
    cbz x8, lay_layout_tr_row.lc_save_ctx
    ldr w3, [x8, #4]    // mov ecx, [rax + CE_HEIGHT]
    cmp w3, #1
    b.lt lay_layout_tr_row.lc_save_ctx
    cmp w3, #256
    b.gt lay_layout_tr_row.lc_save_ctx
    sub x16, x20, #760    // tr_min_h
    str w3, [x16]
lay_layout_tr_row.lc_save_ctx:
// Save inheritable context once before laying out cells
    sub x0, x20, #504
    add x1, x19, #72    // lea rsi, [rbx + LCTX_LEFT_X]
    mov w2, #48
    call mem_copy
    ldr w8, [x19, #124]    // mov eax, [rbx + LCTX_IN_CODE]
    sub x16, x20, #456
    str w8, [x16]
    ldr w8, [x19, #168]    // mov eax, [rbx + LCTX_TSTYLE]
    sub x16, x20, #452
    str w8, [x16]

    mov w23, #0    // k = 0
lay_layout_tr_row.cell_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.cells_done

// Restore clean row inheritable context before each cell
    add x0, x19, #72    // lea rdi, [rbx + LCTX_LEFT_X]
    sub x1, x20, #504
    mov w2, #48
    call mem_copy
    sub x16, x20, #456
    ldr w8, [x16]
    str w8, [x19, #124]    // mov [rbx + LCTX_IN_CODE], eax
    sub x16, x20, #452
    ldr w8, [x16]
    str w8, [x19, #168]    // mov [rbx + LCTX_TSTYLE], eax

// Set cell horizontal bounds and reset Y to row_y
    sub x4, x20, #400
    ldr w8, [x4, x23, lsl #2]    // cx
    sub x5, x20, #352
    ldr w3, [x5, x23, lsl #2]    // cw
    add w3, w3, w8    // cr = cx + cw
    ldr w15, [x20, #-52]
    cmp w3, w15
    b.le lay_layout_tr_row.cr_ok
    ldr w3, [x20, #-52]
lay_layout_tr_row.cr_ok:
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w3, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], ecx
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w2, [x20, #-44]
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0

// Emit cell border-top (CSS2.1 table cell divider) spanning full cell + inter-col gap at row_y
    sub x4, x20, #160
    ldr w0, [x4, x23, lsl #2]    // cell_node_idx
    call css_get_ext
    cbz x8, lay_layout_tr_row.c_apply_pad
    mov x9, x8    // cell_ext
    ldr w3, [x9, #108]    // mov ecx, [r10 + CE_BT_W]
    cmp w3, #0
    b.le lay_layout_tr_row.c_apply_pad
    ldr w1, [x9, #124]    // mov esi, [r10 + CE_BT_COL]
    tst w1, #0xff000000
    b.eq lay_layout_tr_row.c_apply_pad
    stp x3, x9, [x28, #-16]!
    str x1, [x28, #-8]!
    call lay_alloc_item
    ldp x1, x3, [x28], #16
    ldr x9, [x28], #8
    cbz x8, lay_layout_tr_row.c_apply_pad
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w2, [x19, #72]    // mov edx, [rbx + LCTX_LEFT_X]
    str w2, [x8, #4]    // mov [rax + LITEM_X], edx
    ldr w0, [x20, #-44]
    str w0, [x8, #8]    // mov [rax + LITEM_Y], edi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x20, #-64]    // bridge inter-col gap cleanly!
    add w0, w0, w15
    ldr w15, [x20, #-52]
    cmp w0, w15
    b.le lay_layout_tr_row.cb_w_ok
    ldr w0, [x20, #-52]
lay_layout_tr_row.cb_w_ok:
    sub w0, w0, w2
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    str w1, [x8, #24]    // mov [rax + LITEM_BG], esi
    sub x4, x20, #160
    ldr w0, [x4, x23, lsl #2]
    str w0, [x8, #48]    // mov [rax + LITEM_NODE_IDX], edi
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], ecx
    add w14, w14, w3
    str w14, [x19, #52]

lay_layout_tr_row.c_apply_pad:
// Apply cell CSS padding (p_left, p_right, p_top) & style (align, th bold, fg, weight)
    sub x4, x20, #160
    ldr w8, [x4, x23, lsl #2]    // cell_node_idx
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]  ; cell DomNode*
    add x8, x8, x15
    ldr w2, [x8, #92]    // mov edx, [rax + NODE_STYLE_P_LEFT]
    ldr w3, [x8, #96]    // mov ecx, [rax + NODE_STYLE_P_RIGHT]
    ldr w1, [x19, #72]    // mov esi, [rbx + LCTX_LEFT_X]
    add w1, w1, w2
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    add w5, w1, #16
    cmp w5, w0
    b.gt lay_layout_tr_row.c_pad_y
    str w1, [x19, #72]    // mov [rbx + LCTX_LEFT_X], esi
    str w1, [x19, #48]    // mov [rbx + LCTX_CUR_X], esi
    str w1, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], esi
    str w0, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edi
lay_layout_tr_row.c_pad_y:
    ldr w2, [x8, #84]    // mov edx, [rax + NODE_STYLE_P_TOP]
    cmp w2, #0
    b.le lay_layout_tr_row.c_rec_start
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], edx
    add w14, w14, w2
    str w14, [x19, #52]

lay_layout_tr_row.c_rec_start:
// Snapshot istart/hstart AFTER cell border-top so vertical-align:middle only shifts cell content!
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w2, [x9, #8]    // mov edx, [r10 + LAY_ITEM_COUNT]
    str w2, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], edx
    sub x4, x20, #560
    str w2, [x4, x23, lsl #2]
    ldr w2, [x9, #24]    // mov edx, [r10 + LAY_HIT_COUNT]
    str w2, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], edx
    sub x4, x20, #656
    str w2, [x4, x23, lsl #2]

    ldrb w3, [x8, #59]    // movzx ecx, byte [rax + NODE_STYLE_ALIGN]
    str w3, [x19, #100]    // mov [rbx + LCTX_ALIGN], ecx
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_TH
    cmp w14, #34
    b.ne lay_layout_tr_row.c_wt
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
lay_layout_tr_row.c_wt:
    // cmp byte [rax + NODE_STYLE_WEIGHT], 0
    ldrb w14, [x8, #57]
    cbz w14, lay_layout_tr_row.c_fg
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
lay_layout_tr_row.c_fg:
    ldrb w14, [x8, #61]    // test byte [rax + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    tst w14, #0x1
    b.eq lay_layout_tr_row.c_walk
    ldr w3, [x8, #48]    // mov ecx, [rax + NODE_STYLE_FG]
    str w3, [x19, #80]    // mov [rbx + LCTX_FG], ecx

lay_layout_tr_row.c_walk:
    ldr w24, [x8, #12]    // mov r15d, [rax + NODE_FIRST_CHILD]
lay_layout_tr_row.c_ch:
    cmp w24, #0
    b.mi lay_layout_tr_row.c_done
    mov w0, w24
    call lay_walk_node
    sxtw x8, w24
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w24, [x8, #20]    // mov r15d, [rax + NODE_NEXT_SIBLING]
    b lay_layout_tr_row.c_ch

lay_layout_tr_row.c_done:
    mov w0, #0
    call lay_flush_line
// Add cell p_bot
    sub x4, x20, #160
    ldr w8, [x4, x23, lsl #2]
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w2, [x8, #88]    // mov edx, [rax + NODE_STYLE_P_BOT]
    cmp w2, #0
    b.le lay_layout_tr_row.c_rec_end
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], edx
    add w14, w14, w2
    str w14, [x19, #52]
lay_layout_tr_row.c_rec_end:
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w2, [x9, #8]    // mov edx, [r10 + LAY_ITEM_COUNT]
    sub x4, x20, #608
    str w2, [x4, x23, lsl #2]
    ldr w2, [x9, #24]    // mov edx, [r10 + LAY_HIT_COUNT]
    sub x4, x20, #704
    str w2, [x4, x23, lsl #2]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    mov w2, w8
    ldr w15, [x20, #-44]    // cell_h = cur_y - row_y
    sub w2, w2, w15
    sub x4, x20, #752
    str w2, [x4, x23, lsl #2]
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.le lay_layout_tr_row.c_next
    str w8, [x20, #-60]
lay_layout_tr_row.c_next:
    add w23, w23, #1
    b lay_layout_tr_row.cell_loop

lay_layout_tr_row.cells_done:
// Honor <tr> explicit height (e.g. 40px) if taller than natural max_y
    ldr w8, [x20, #-44]
    sub x16, x20, #760
    ldr w15, [x16]
    add w8, w8, w15
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.le lay_layout_tr_row.c_valign
    str w8, [x20, #-60]
lay_layout_tr_row.c_valign:
// CSS2.1 §17.5.3: default vertical-align: middle on table cells!
    ldr w24, [x20, #-60]
    ldr w15, [x20, #-44]    // row_h
    sub w24, w24, w15
    mov w23, #0
lay_layout_tr_row.c_va_loop:
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.ge lay_layout_tr_row.c_restore
    sub x4, x20, #752
    mov w8, w24
    ldr w15, [x4, x23, lsl #2]    // diff = row_h - cell_h[k]
    sub w8, w8, w15
    cmp w8, #2
    b.lt lay_layout_tr_row.c_va_next
    lsr w8, w8, #1    // dy = diff / 2
    mov w5, w8
    mov w4, #0    // dx = 0
    sub x8, x20, #560
    ldr w0, [x8, x23, lsl #2]    // istart
    sub x8, x20, #608
    ldr w1, [x8, x23, lsl #2]    // iend
    sub x8, x20, #656
    ldr w2, [x8, x23, lsl #2]    // hstart
    sub x8, x20, #704
    ldr w3, [x8, x23, lsl #2]    // hend
    call lay_shift_range
lay_layout_tr_row.c_va_next:
    add w23, w23, #1
    b lay_layout_tr_row.c_va_loop

lay_layout_tr_row.c_restore:
// Restore row context and advance cur_y to max_y
    add x0, x19, #72    // lea rdi, [rbx + LCTX_LEFT_X]
    sub x1, x20, #504
    mov w2, #48
    call mem_copy
    sub x16, x20, #456
    ldr w8, [x16]
    str w8, [x19, #124]    // mov [rbx + LCTX_IN_CODE], eax
    sub x16, x20, #452
    ldr w8, [x16]
    str w8, [x19, #168]    // mov [rbx + LCTX_TSTYLE], eax

    ldr w8, [x20, #-48]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x20, #-52]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    ldr w8, [x20, #-60]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr w3, [x8, #24]    // mov ecx, [rax + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx

    mov w8, #1
    b lay_layout_tr_row.ret

lay_layout_tr_row.fallback:
    mov w8, #0
lay_layout_tr_row.ret:
    add x28, x28, #768
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_shift_range(rbx=ctx, edi=istart, esi=iend, edx=hstart, ecx=hend, r8d=dx, r9d=dy)
// Shifts X/Y of all LayoutItems in [istart..iend) and HitRegions in [hstart..hend).
// ============================================================================
lay_shift_range:
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x10, [x9]    // mov r11, [r10 + LAY_ITEMS_PTR]
lay_shift_range.i_loop:
    cmp w0, w1
    b.ge lay_shift_range.h_init
    sxtw x8, w0
    lsl x8, x8, #6
    add x16, x10, x8    // add [r11 + rax + LITEM_X], r8d
    ldr w14, [x16, #4]
    add w14, w14, w4
    str w14, [x16, #4]
    add x16, x10, x8    // add [r11 + rax + LITEM_Y], r9d
    ldr w14, [x16, #8]
    add w14, w14, w5
    str w14, [x16, #8]
    add w0, w0, #1
    b lay_shift_range.i_loop
lay_shift_range.h_init:
    ldr x10, [x9, #16]    // mov r11, [r10 + LAY_HITS_PTR]
lay_shift_range.h_loop:
    cmp w2, w3
    b.ge lay_shift_range.done
    sxtw x8, w2
    lsl x8, x8, #5
    add x16, x10, x8    // add [r11 + rax + HIT_X], r8d
    ldr w14, [x16, #4]
    add w14, w14, w4
    str w14, [x16, #4]
    add x16, x10, x8    // add [r11 + rax + HIT_Y], r9d
    ldr w14, [x16, #8]
    add w14, w14, w5
    str w14, [x16, #8]
    add w2, w2, #1
    b lay_shift_range.h_loop
lay_shift_range.done:
    return

// ============================================================================
// Internal helper: lay_collect_flat(rbx=ctx, edi=container_idx, rsi=out_arr,
//   edx=cur_cnt, ecx=max_cnt, r8=abs_arr, r9=abs_cnt_ptr) -> eax = new_cnt
// Collects visible direct children, skipping hidden/sr-only/template/closed dialog/
// offscreen drawers, flattening DISPLAY_CONTENTS children, and optionally separating
// out-of-flow position:absolute/fixed children into abs_arr[0..15].
// ============================================================================
lay_collect_flat:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #48    // 5 pushes + ret + 48 = 96 (16-byte aligned!)
// [rsp+0]  = out_arr
// [rsp+8]  = cur_cnt (dword), [rsp+12] = max_cnt (dword)
// [rsp+16] = abs_arr
// [rsp+24] = abs_cnt_ptr
// [rsp+32] = doc_node_count
    str x1, [x28]
    str w2, [x28, #8]
    str w3, [x28, #12]
    str x4, [x28, #16]
    str x5, [x28, #24]
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w8, [x8, #32]    // mov eax, [rax + DOC_NODE_COUNT]
    str w8, [x28, #32]

    ldr x21, [x19, #24]    // mov r12, [rbx + LCTX_NODES]
// Shadow DOM v1: if container hosts a ShadowRoot, collect shadow root's children!
    str x0, [x28, #-8]!
    mov w1, w0
    ldr x0, [x19, #8]    // mov rdi, [rbx + LCTX_DOC]
    call dom_get_shadow_root
    ldr x0, [x28], #8
    cmp w8, #0
    b.mi lay_collect_flat.cf_use_self
    mov w0, w8
lay_collect_flat.cf_use_self:
    sxtw x8, w0
    lsl x8, x8, #7
    add x16, x21, x8    // mov r13d, [r12 + rax + NODE_FIRST_CHILD]
    ldr w22, [x16, #12]

lay_collect_flat.loop:
    cmp w22, #0
    b.mi lay_collect_flat.done
    ldr w15, [x28, #32]
    cmp w22, w15
    b.ge lay_collect_flat.done
    ldr w8, [x28, #8]
    ldr w15, [x28, #12]
    cmp w8, w15
    b.ge lay_collect_flat.done

    sxtw x3, w22
    lsl x3, x3, #7
    add x23, x21, x3    // child DomNode*

    ldr w8, [x23]    // mov eax, [r14 + NODE_TYPE]
    cmp w8, #1    // cmp eax, NODE_ELEMENT
    b.eq lay_collect_flat.is_elem
    cmp w8, #2    // cmp eax, NODE_TEXT
    b.ne lay_collect_flat.next

// Skip whitespace-only text children
    ldr x0, [x23, #24]    // mov rdi, [r14 + NODE_TEXT_PTR]
    ldr w2, [x23, #32]    // mov edx, [r14 + NODE_TEXT_LEN]
    cbz x0, lay_collect_flat.next
    mov w9, #0
lay_collect_flat.ws_chk:
    cmp w9, w2
    b.ge lay_collect_flat.next
    ldrb w14, [x0, x9]
    cmp w14, #32
    b.hi lay_collect_flat.add_item
    add w9, w9, #1
    b lay_collect_flat.ws_chk

lay_collect_flat.is_elem:
    mov w0, w22
    call css_get_ext
    mov x24, x8    // ext_ptr
    mov w0, w22
    mov x1, x23
    mov x2, x24
    call lay_node_should_skip
    cbnz w8, lay_collect_flat.next

// Flatten DISPLAY_CONTENTS transparently (with Shadow DOM <slot> projection!)
    ldr w14, [x23, #4]    // cmp dword [r14 + NODE_TAG_ID], TAG_SLOT
    cmp w14, #58
    b.eq lay_collect_flat.cf_slot
    ldrb w14, [x23, #56]    // cmp byte [r14 + NODE_STYLE_DISPLAY], DISPLAY_CONTENTS
    cmp w14, #10
    b.ne lay_collect_flat.chk_oof
    mov w0, w22
    ldr x1, [x28]
    ldr w2, [x28, #8]
    ldr w3, [x28, #12]
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call lay_collect_flat
    str w8, [x28, #8]
    b lay_collect_flat.next

lay_collect_flat.cf_slot:
    mov w0, w22
    ldr x1, [x28]
    ldr w2, [x28, #8]
    ldr w3, [x28, #12]
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call lay_collect_slot
    str w8, [x28, #8]
    b lay_collect_flat.next

lay_collect_flat.chk_oof:
// Separate out-of-flow position:absolute/fixed children if abs_arr provided
    ldr x8, [x28, #16]
    cbz x8, lay_collect_flat.add_item
    ldr w14, [x23, #36]    // test dword [r14 + NODE_FLAGS], (NFLAG_POS_ABS | NFLAG_POS_FIXED)
    tst w14, #0x80008
    b.eq lay_collect_flat.add_item
    ldr x2, [x28, #24]
    ldr w3, [x2]
    cmp w3, #16
    b.ge lay_collect_flat.next
    str w22, [x8, x3, lsl #2]
    ldr w14, [x2]
    add w14, w14, #1
    str w14, [x2]
    b lay_collect_flat.next

lay_collect_flat.add_item:
    ldr w8, [x28, #8]
    ldr w15, [x28, #12]
    cmp w8, w15
    b.ge lay_collect_flat.done
    ldr x1, [x28]
    str w22, [x1, x8, lsl #2]
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]

lay_collect_flat.next:
    ldr w22, [x23, #20]    // mov r13d, [r14 + NODE_NEXT_SIBLING]
    b lay_collect_flat.loop

lay_collect_flat.done:
    ldr w8, [x28, #8]
    add x28, x28, #48
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_layout_flex(rbx=ctx, rdi=container_node_ptr)
// Full CSS Flexbox layout with intrinsic max-content / min-content sizing,
// flex-basis, flex-grow, flex-shrink:0, white-space:nowrap protection,
// margin:auto (left/right), order sorting, align-self, col/row gap,
// justify-content (start/center/end/between/around/evenly), wrap, and
// DISPLAY_CONTENTS flattening.
// ============================================================================
lay_layout_flex:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #2176    // 5 pushes + ret = 48B; 2176 % 16 == 0 -> aligned!

// Scalar locals [rbp - 40 .. rbp - 160]:
// [rbp - 40]  = container_node_ptr (qword)
// [rbp - 44]  = dir (i32)
// [rbp - 48]  = just (i32)
// [rbp - 52]  = align (i32)
// [rbp - 56]  = col_gap (i32)
// [rbp - 60]  = wrap (i32)
// [rbp - 64]  = count (i32)
// [rbp - 68]  = orig_left (i32)
// [rbp - 72]  = orig_right (i32)
// [rbp - 76]  = avail_w (i32)
// [rbp - 80]  = row_start (i32)
// [rbp - 84]  = row_end (i32)
// [rbp - 88]  = row_y (i32)
// [rbp - 92]  = max_row_h (i32)
// [rbp - 96]  = row_n (i32)
// [rbp - 100] = row_gap (i32)
// [rbp - 104] = abs_cnt (i32)
// [rbp - 108] = free_space (i32)
// [rbp - 112] = container_idx (i32)
// [rbp - 116] = flex_max_r (i32)
//
// Arrays (32 dwords = 128 bytes each, except abs_idx = 16 dwords = 64 bytes):
// [rbp - 256]  = child_idx[32]
// [rbp - 384]  = slot_x[32]
// [rbp - 512]  = slot_w[32]
// [rbp - 640]  = istart[32]
// [rbp - 768]  = iend[32]
// [rbp - 896]  = hstart[32]
// [rbp - 1024] = hend[32]
// [rbp - 1152] = ch_h[32]
// [rbp - 1280] = item_max_w[32] (margin-box max-content width)
// [rbp - 1408] = item_min_w[32] (margin-box min-content width)
// [rbp - 1536] = item_grow[32]
// [rbp - 1664] = item_shrink[32] (0=no-shrink, 1..15=shrink)
// [rbp - 1792] = item_align[32] (0=start, 1=center, 2=end, 3=stretch)
// [rbp - 1920] = item_auto_m[32] (bit0=ml_auto, bit1=mr_auto)
// [rbp - 2048] = item_order[32] (signed int32)
// [rbp - 2112] = abs_idx[16] (64 bytes)

    str x0, [x20, #-40]
    mov x8, x0
    ldr x15, [x19, #24]    // sub rax, [rbx + LCTX_NODES]
    sub x8, x8, x15
    lsr x8, x8, #7
    str w8, [x20, #-112]    // container_idx

    ldrb w8, [x0, #44]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_DIR]
    mov w3, w8
    lsr w3, w3, #7
    str w3, [x20, #-120]    // rev (1 for row-reverse / column-reverse)
    and w8, w8, #0x7f
    str w8, [x20, #-44]    // dir (FLEX_DIR_ROW / FLEX_DIR_COL)
    ldrb w8, [x0, #45]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_JUST]
    str w8, [x20, #-48]    // just
    ldrb w8, [x0, #46]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_ALIGN]
    str w8, [x20, #-52]    // align
    ldrb w8, [x0, #47]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_GROW]
    and w8, w8, #0x80
    str w8, [x20, #-60]    // wrap

// Gaps: CE_COL_GAP / CE_ROW_GAP falling back to NODE_STYLE_FLEX_GAP
    ldrb w21, [x0, #63]    // movzx r12d, byte [rdi + NODE_STYLE_FLEX_GAP]
    str w21, [x20, #-56]    // col_gap
    str w21, [x20, #-100]    // row_gap
    ldr w0, [x20, #-112]
    call css_get_ext
    cbz x8, lay_layout_flex.gaps_ok
    ldr w3, [x8, #280]    // mov ecx, [rax + CE_COL_GAP]
    cmp w3, #0
    b.le lay_layout_flex.chk_rgap
    str w3, [x20, #-56]
lay_layout_flex.chk_rgap:
    ldr w3, [x8, #284]    // mov ecx, [rax + CE_ROW_GAP]
    cmp w3, #0
    b.le lay_layout_flex.gaps_ok
    str w3, [x20, #-100]
lay_layout_flex.gaps_ok:

// Collect visible children (flattening DISPLAY_CONTENTS, separating abs/fixed)
    str wzr, [x20, #-104]    // abs_cnt = 0
    ldr w0, [x20, #-112]
    sub x1, x20, #256    // child_idx
    mov w2, #0    // cur_cnt = 0
    mov w3, #32    // max_cnt = 32
    sub x4, x20, #2112    // abs_idx
    sub x5, x20, #104    // &abs_cnt
    call lay_collect_flat
    str w8, [x20, #-64]    // count

// Save container bounds
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x20, #-68]    // orig_left
    str w8, [x20, #-116]    // flex_max_r = orig_left
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    str w3, [x20, #-72]    // orig_right
    sub w3, w3, w8
    cmp w3, #1
    b.ge lay_layout_flex.av_ok
    mov w3, #1
lay_layout_flex.av_ok:
    str w3, [x20, #-76]    // avail_w

    ldr w14, [x20, #-64]
    cmp w14, #0
    b.le lay_layout_flex.walk_abs_children

// --- Fetch CE_ORDER and stable-sort children if any order != 0 ---
    mov w21, #0    // k = 0
    mov w22, #0    // has_nonzero_order = 0
lay_layout_flex.ord_fetch:
    ldr w15, [x20, #-64]
    cmp w21, w15
    b.ge lay_layout_flex.ord_chk
    sub x8, x20, #256
    ldr w0, [x8, x21, lsl #2]
    call css_get_ext
    mov w3, #0
    cbz x8, lay_layout_flex.ord_st
    ldrsb w3, [x8, #249]    // movsx ecx, byte [rax + CE_ORDER]
    orr w22, w22, w3
lay_layout_flex.ord_st:
    sub x8, x20, #2048
    str w3, [x8, x21, lsl #2]
    add w21, w21, #1
    b lay_layout_flex.ord_fetch
lay_layout_flex.ord_chk:
    cbz w22, lay_layout_flex.ord_done
// Stable insertion sort over child_idx[] and item_order[]
    mov w21, #1    // i = 1
lay_layout_flex.sort_outer:
    ldr w15, [x20, #-64]
    cmp w21, w15
    b.ge lay_layout_flex.ord_done
    sub x4, x20, #256
    ldr w23, [x4, x21, lsl #2]    // key_node
    sub x5, x20, #2048
    ldr w24, [x5, x21, lsl #2]    // key_ord
    sub w22, w21, #1    // j = i - 1
lay_layout_flex.sort_inner:
    cmp w22, #0
    b.mi lay_layout_flex.sort_put
    ldr w14, [x5, x22, lsl #2]
    cmp w14, w24
    b.le lay_layout_flex.sort_put
    ldr w8, [x4, x22, lsl #2]
    add x16, x4, x22, lsl #2
    str w8, [x16, #4]
    ldr w8, [x5, x22, lsl #2]
    add x16, x5, x22, lsl #2
    str w8, [x16, #4]
    sub w22, w22, #1
    b lay_layout_flex.sort_inner
lay_layout_flex.sort_put:
    add x16, x4, x22, lsl #2
    str w23, [x16, #4]
    add x16, x5, x22, lsl #2
    str w24, [x16, #4]
    add w21, w21, #1
    b lay_layout_flex.sort_outer
lay_layout_flex.ord_done:
// Apply flex-direction: row-reverse / column-reverse by reversing child_idx[0..count-1]
    ldr w14, [x20, #-120]
    cbz w14, lay_layout_flex.rev_done
    ldr w3, [x20, #-64]
    cmp w3, #2
    b.lt lay_layout_flex.rev_done
    mov w4, #0    // lo = 0
    sub w5, w3, #1    // hi = count - 1
    sub x9, x20, #256    // child_idx
lay_layout_flex.rev_loop:
    cmp w4, w5
    b.ge lay_layout_flex.rev_done
    ldr w8, [x9, x4, lsl #2]
    ldr w2, [x9, x5, lsl #2]
    str w2, [x9, x4, lsl #2]
    str w8, [x9, x5, lsl #2]
    add w4, w4, #1
    sub w5, w5, #1
    b lay_layout_flex.rev_loop
lay_layout_flex.rev_done:

// Dispatch direction: column vs row
    ldr w14, [x20, #-44]    // cmp dword [rbp - 44], FLEX_DIR_COL
    cmp w14, #1
    b.ne lay_layout_flex.flex_row

// --- FLEX_DIR_COL: stack direct children vertically with row_gap ---
    mov w23, #0    // k = 0
lay_layout_flex.col_dir_loop:
    ldr w15, [x20, #-64]
    cmp w23, w15
    b.ge lay_layout_flex.walk_abs_children
    cbz w23, lay_layout_flex.col_no_gap
    ldr w8, [x20, #-100]    // row_gap
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
lay_layout_flex.col_no_gap:
    ldr w8, [x20, #-68]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x20, #-72]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w3, [x9, #8]    // mov ecx, [r10 + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    mov w21, w3    // istart
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx
    mov w22, w3    // hstart

    sub x8, x20, #256
    ldr w0, [x8, x23, lsl #2]
    mov w24, w0    // child_node_idx
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

// Horizontal align-items / align-self in FLEX_DIR_COL (center / flex-end)
    mov w0, w24
    call css_get_ext
    ldr w3, [x20, #-52]    // container align
    cbz x8, lay_layout_flex.col_al_chk
    ldrb w2, [x8, #250]    // movzx edx, byte [rax + CE_ALIGN_SELF]
    cbz w2, lay_layout_flex.col_al_chk
    sub w3, w2, #1
lay_layout_flex.col_al_chk:
    cmp w3, #1    // cmp ecx, FLEX_ALIGN_CENTER
    b.eq lay_layout_flex.col_al_do
    cmp w3, #2    // cmp ecx, FLEX_ALIGN_END
    b.ne lay_layout_flex.col_next_k
lay_layout_flex.col_al_do:
// Find actual bounding right X of child items [r12d .. iend)
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w4, [x9, #8]    // mov r8d, [r10 + LAY_ITEM_COUNT]
    ldr x1, [x9]    // mov rsi, [r10 + LAY_ITEMS_PTR]
    ldr w2, [x20, #-68]    // max_r = orig_left
    mov w5, w21
lay_layout_flex.col_mr:
    cmp w5, w4
    b.ge lay_layout_flex.col_mr_done
    sxtw x8, w5
    lsl x8, x8, #6
    // cmp dword [rsi + rax + LITEM_KIND], 0
    ldr w14, [x1, x8]
    cbz w14, lay_layout_flex.col_mr_n
    add x16, x1, x8    // mov edi, [rsi + rax + LITEM_X]
    ldr w0, [x16, #4]
    add x16, x1, x8    // add edi, [rsi + rax + LITEM_W]
    ldr w15, [x16, #12]
    add w0, w0, w15
    cmp w0, w2
    b.le lay_layout_flex.col_mr_n
    mov w2, w0
lay_layout_flex.col_mr_n:
    add w5, w5, #1
    b lay_layout_flex.col_mr
lay_layout_flex.col_mr_done:
    ldr w8, [x20, #-72]
    sub w8, w8, w2    // extra = orig_right - max_r
    cmp w8, #0
    b.le lay_layout_flex.col_next_k
    cmp w3, #1    // cmp ecx, FLEX_ALIGN_CENTER
    b.ne lay_layout_flex.col_al_sh
    lsr w8, w8, #1
lay_layout_flex.col_al_sh:
    mov w4, w8    // dx
    mov w5, #0    // dy
    mov w0, w21
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    mov w2, w22
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    call lay_shift_range

lay_layout_flex.col_next_k:
    add w23, w23, #1
    b lay_layout_flex.col_dir_loop

// ========================================================================
// FLEX_DIR_ROW: Real Intrinsic Sizing + Grow/Shrink + Margin:Auto + Justify + Align-Self
// ========================================================================
lay_layout_flex.flex_row:
// Pre-measure every child k = 0 .. count - 1
    mov w21, #0
lay_layout_flex.meas_all:
    ldr w15, [x20, #-64]
    cmp w21, w15
    b.ge lay_layout_flex.meas_all_done
    sub x8, x20, #256
    ldr w23, [x8, x21, lsl #2]    // child_idx
    mov w0, w23
    ldr w1, [x20, #-76]    // avail_w
    mov w2, #0    // depth = 0
    call lay_measure_intrinsic_w    // eax = raw_max, edx = raw_min
    mov w22, w8    // raw_max
    mov w24, w2    // raw_min

// Fetch child DomNode* and CssExt*
    sxtw x3, w23
    lsl x3, x3, #7
    ldr x15, [x19, #24]    // add rcx, [rbx + LCTX_NODES]  ; rcx = child DomNode*
    add x3, x3, x15
    str x3, [x28, #-8]!
    mov w0, w23
    call css_get_ext    // rax = child CssExt*
    ldr x3, [x28], #8

// Defaults: grow=0, shrink=1, align=container_align, auto_m=0
    mov w4, #0    // grow
    mov w5, #1    // shrink
    ldr w9, [x20, #-52]    // align_self = container align
    mov w10, #0    // auto_m flags (bit0=ml_auto, bit1=mr_auto)

    ldr w14, [x3]    // cmp dword [rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_layout_flex.ma_store

    ldrb w4, [x3, #47]    // movzx r8d, byte [rcx + NODE_STYLE_FLEX_GROW]
    and w4, w4, #0xf    // grow (0..15)

    cbz x8, lay_layout_flex.ma_chk_nw_node
// flex-shrink: 0=no-shrink, 1..15=shrink, 0xFF=default(1)
    ldrb w2, [x8, #248]    // movzx edx, byte [rax + CE_FLEX_SHRINK]
    cmp w2, #255
    b.eq lay_layout_flex.ma_chk_as
    mov w5, w2
lay_layout_flex.ma_chk_as:
    ldrb w2, [x8, #250]    // movzx edx, byte [rax + CE_ALIGN_SELF]
    cbz w2, lay_layout_flex.ma_chk_am
    sub w9, w2, #1    // 1..4 -> 0..3
lay_layout_flex.ma_chk_am:
    ldrb w2, [x8, #251]    // movzx edx, byte [rax + CE_EXTRA_FLAGS]
    tst w2, #0x1    // test edx, CEEF_ML_AUTO
    b.eq lay_layout_flex.ma_am_r
    orr w10, w10, #0x1
lay_layout_flex.ma_am_r:
    tst w2, #0x2    // test edx, CEEF_MR_AUTO
    b.eq lay_layout_flex.ma_am_pm
    orr w10, w10, #0x2
lay_layout_flex.ma_am_pm:
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_MARGIN_AUTO
    tst w14, #0x10
    b.eq lay_layout_flex.ma_chk_nw_ext
    orr w10, w10, #0x3
lay_layout_flex.ma_chk_nw_ext:
    tst w2, #0x4    // test edx, CEEF_NOWRAP
    b.ne lay_layout_flex.ma_noshrink
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_WS_NOWRAP
    tst w14, #0x2000
    b.ne lay_layout_flex.ma_noshrink
lay_layout_flex.ma_chk_nw_node:
    ldr w14, [x3, #36]    // test dword [rcx + NODE_FLAGS], NFLAG_NOWRAP
    tst w14, #0x400000
    b.eq lay_layout_flex.ma_margins
lay_layout_flex.ma_noshrink:
    mov w5, #0    // nowrap -> never shrink below max-content!

lay_layout_flex.ma_margins:
// Add non-auto positive margins to form margin-box width
    tst w10, #0x1
    b.ne lay_layout_flex.ma_mr
    ldr w2, [x3, #76]    // mov edx, [rcx + NODE_STYLE_M_LEFT]
    cmp w2, #0
    b.le lay_layout_flex.ma_mr
    add w22, w22, w2
    add w24, w24, w2
lay_layout_flex.ma_mr:
    tst w10, #0x2
    b.ne lay_layout_flex.ma_store
    ldr w2, [x3, #80]    // mov edx, [rcx + NODE_STYLE_M_RIGHT]
    cmp w2, #0
    b.le lay_layout_flex.ma_store
    add w22, w22, w2
    add w24, w24, w2

lay_layout_flex.ma_store:
// Ensure min_w <= max_w; if shrink == 0, min_w = max_w!
    cbnz w5, lay_layout_flex.ma_min_ok
    mov w24, w22
lay_layout_flex.ma_min_ok:
    cmp w24, w22
    b.le lay_layout_flex.ma_wr
    mov w24, w22
lay_layout_flex.ma_wr:
    sub x8, x20, #1280
    str w22, [x8, x21, lsl #2]    // item_max_w
    sub x8, x20, #1408
    str w24, [x8, x21, lsl #2]    // item_min_w
    sub x8, x20, #1536
    str w4, [x8, x21, lsl #2]    // item_grow
    sub x8, x20, #1664
    str w5, [x8, x21, lsl #2]    // item_shrink
    sub x8, x20, #1792
    str w9, [x8, x21, lsl #2]    // item_align
    sub x8, x20, #1920
    str w10, [x8, x21, lsl #2]    // item_auto_m
    add w21, w21, #1
    b lay_layout_flex.meas_all

lay_layout_flex.meas_all_done:
    str wzr, [x20, #-80]    // row_start = 0

lay_layout_flex.row_pass:
    ldr w23, [x20, #-80]    // row_start
    ldr w15, [x20, #-64]
    cmp w23, w15
    b.ge lay_layout_flex.walk_abs_children

// Determine row_end: all items if nowrap, else greedily pack by intrinsic item_max_w!
    ldr w24, [x20, #-64]
    ldr w14, [x20, #-60]
    cbz w14, lay_layout_flex.got_row_end
    sub x4, x20, #1280
    mov w24, w23
    mov w3, #0    // line_w = 0
lay_layout_flex.wrap_pack:
    ldr w15, [x20, #-64]
    cmp w24, w15
    b.ge lay_layout_flex.got_row_end
    ldr w8, [x4, x24, lsl #2]    // item_max_w[r15d]
    mov w2, w3
    cmp w24, w23
    b.eq lay_layout_flex.wp_first
    ldr w15, [x20, #-56]    // + col_gap
    add w2, w2, w15
lay_layout_flex.wp_first:
    add w2, w2, w8
    cmp w24, w23
    b.eq lay_layout_flex.wp_take    // always take at least 1 item per row!
    ldr w15, [x20, #-76]    // <= avail_w?
    cmp w2, w15
    b.gt lay_layout_flex.got_row_end
lay_layout_flex.wp_take:
    mov w3, w2
    add w24, w24, #1
    b lay_layout_flex.wrap_pack

lay_layout_flex.got_row_end:
    str w24, [x20, #-84]    // row_end
    mov w8, w24
    sub w8, w8, w23
    str w8, [x20, #-96]    // row_n = row_end - row_start

// Add row_gap between wrapped rows
    cbz w23, lay_layout_flex.no_row_gap
    ldr w8, [x20, #-100]
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
lay_layout_flex.no_row_gap:
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x20, #-88]    // row_y

// Copy initial slot_w[k] = item_max_w[row_start + k] and sum total_base + grow_sum
    mov w4, #0    // total_base = 0
    mov w5, #0    // grow_sum = 0
    mov w3, #0    // k = 0
    sub x9, x20, #1280    // item_max_w
    sub x10, x20, #512    // slot_w
    sub x1, x20, #1536    // item_grow
lay_layout_flex.init_sw:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.init_sw_done
    add w8, w23, w3
    ldr w2, [x9, x8, lsl #2]
    str w2, [x10, x3, lsl #2]
    add w4, w4, w2
    ldr w15, [x1, x8, lsl #2]
    add w5, w5, w15
    add w3, w3, #1
    b lay_layout_flex.init_sw
lay_layout_flex.init_sw_done:
// free_space = avail_w - (row_n - 1) * col_gap - total_base
    ldr w8, [x20, #-96]
    sub w8, w8, #1
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    ldr w2, [x20, #-76]
    sub w2, w2, w8
    sub w2, w2, w4    // edx = free_space
    str w2, [x20, #-108]

// Case A: free_space > 0 and grow_sum > 0 -> distribute proportionally to flex-grow!
    cmp w2, #0
    b.le lay_layout_flex.chk_overflow
    cbz w5, lay_layout_flex.assign_positions
    mov w9, w2    // rem_free = free_space
    mov w10, w5    // rem_grow = grow_sum
    mov w3, #0
lay_layout_flex.dist_grow:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.grow_zero_free
    add w8, w23, w3
    sub x1, x20, #1536
    ldr w0, [x1, x8, lsl #2]    // grow[k]
    cbz w0, lay_layout_flex.dg_next
    subs w10, w10, w0
    b.eq lay_layout_flex.dg_last
    ldr w8, [x20, #-108]    // total free_space
    mul w8, w0, w8
    mov w2, #0
    mov w15, w5    // extra = free_space * grow / grow_sum
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    b lay_layout_flex.dg_add
lay_layout_flex.dg_last:
    mov w8, w9
lay_layout_flex.dg_add:
    sub x1, x20, #512
    ldr w14, [x1, x3, lsl #2]
    add w14, w14, w8
    str w14, [x1, x3, lsl #2]
    sub w9, w9, w8
lay_layout_flex.dg_next:
    add w3, w3, #1
    b lay_layout_flex.dist_grow
lay_layout_flex.grow_zero_free:
    str wzr, [x20, #-108]
    b lay_layout_flex.assign_positions

// Case B: free_space < 0 -> shrink ONLY shrinkable items!
lay_layout_flex.chk_overflow:
    b.ge lay_layout_flex.assign_positions
    neg w2, w2    // edx = overflow (> 0)
    mov w21, w2    // r12d = remaining overflow

// Pass 1: shrink down to item_min_w (never breaks words!)
    mov w4, #0    // cap_sum = 0
    mov w3, #0
lay_layout_flex.sh1_sum:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.sh1_apply
    add w8, w23, w3
    sub x1, x20, #1664
    ldr w14, [x1, x8, lsl #2]
    cbz w14, lay_layout_flex.sh1_sn
    sub x1, x20, #512
    ldr w0, [x1, x3, lsl #2]    // slot_w[k]
    sub x1, x20, #1408
    ldr w15, [x1, x8, lsl #2]    // cap = slot_w - item_min_w
    sub w0, w0, w15
    cmp w0, #0
    b.le lay_layout_flex.sh1_sn
    add w4, w4, w0
lay_layout_flex.sh1_sn:
    add w3, w3, #1
    b lay_layout_flex.sh1_sum

lay_layout_flex.sh1_apply:
    cmp w4, #0
    b.le lay_layout_flex.sh2_start
    mov w5, w21    // target_shrink = min(overflow, cap_sum)
    cmp w5, w4
    b.le lay_layout_flex.sh1_t_ok
    mov w5, w4
lay_layout_flex.sh1_t_ok:
    mov w3, #0
lay_layout_flex.sh1_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.sh2_start
    add w8, w23, w3
    sub x1, x20, #1664
    ldr w14, [x1, x8, lsl #2]
    cbz w14, lay_layout_flex.sh1_ln
    sub x1, x20, #512
    ldr w0, [x1, x3, lsl #2]
    sub x1, x20, #1408
    ldr w15, [x1, x8, lsl #2]    // cap
    sub w0, w0, w15
    cmp w0, #0
    b.le lay_layout_flex.sh1_ln
    mov w8, w0
    mul w8, w5, w8
    mov w2, #0
    mov w15, w4    // cut = cap * target_shrink / cap_sum
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, w0
    b.le lay_layout_flex.sh1_cut_ok
    mov w8, w0
lay_layout_flex.sh1_cut_ok:
    sub x1, x20, #512
    ldr w14, [x1, x3, lsl #2]
    sub w14, w14, w8
    str w14, [x1, x3, lsl #2]
    sub w21, w21, w8
lay_layout_flex.sh1_ln:
    add w3, w3, #1
    b lay_layout_flex.sh1_loop

lay_layout_flex.sh2_start:
// Pass 2 (CSS Flexbox §4.5): ONLY shrink items with overflow:hidden or percentage width below item_min_w!
// Auto-width overflow:visible items keep min-width:auto = item_min_w so nav links NEVER overlap!
    cmp w21, #0
    b.le lay_layout_flex.sh_recalc
    mov w4, #0    // rem_cap_sum
    mov w3, #0
lay_layout_flex.sh2_sum:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.sh2_apply
    add w8, w23, w3
    sub x1, x20, #1664
    ldr w14, [x1, x8, lsl #2]
    cbz w14, lay_layout_flex.sh2_sn
// Check if child has overflow:hidden or percentage width (CE_WIDTH < 0)
    sub x1, x20, #256
    ldr w0, [x1, x8, lsl #2]
    sxtw x2, w0
    lsl x2, x2, #7
    ldr x15, [x19, #24]    // add rdx, [rbx + LCTX_NODES]
    add x2, x2, x15
    ldr w14, [x2, #36]    // test dword [rdx + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    tst w14, #0x200000
    b.ne lay_layout_flex.sh2_s_ok
    stp x4, x3, [x28, #-16]!
    call css_get_ext
    ldp x4, x3, [x28], #16
    cbz x8, lay_layout_flex.sh2_sn
    ldr w14, [x8]    // cmp dword [rax + CE_WIDTH], 0
    cmp w14, #0
    b.ge lay_layout_flex.sh2_sn
lay_layout_flex.sh2_s_ok:
    sub x1, x20, #512
    ldr w0, [x1, x3, lsl #2]
    sub w0, w0, #24
    cmp w0, #0
    b.le lay_layout_flex.sh2_sn
    add w4, w4, w0
lay_layout_flex.sh2_sn:
    add w3, w3, #1
    b lay_layout_flex.sh2_sum
lay_layout_flex.sh2_apply:
    cmp w4, #0
    b.le lay_layout_flex.sh_recalc
    mov w5, w21
    cmp w5, w4
    b.le lay_layout_flex.sh2_t_ok
    mov w5, w4
lay_layout_flex.sh2_t_ok:
    mov w3, #0
lay_layout_flex.sh2_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.sh_recalc
    add w8, w23, w3
    sub x1, x20, #1664
    ldr w14, [x1, x8, lsl #2]
    cbz w14, lay_layout_flex.sh2_ln
    sub x1, x20, #256
    ldr w0, [x1, x8, lsl #2]
    sxtw x2, w0
    lsl x2, x2, #7
    ldr x15, [x19, #24]    // add rdx, [rbx + LCTX_NODES]
    add x2, x2, x15
    ldr w14, [x2, #36]    // test dword [rdx + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    tst w14, #0x200000
    b.ne lay_layout_flex.sh2_l_ok
    stp x4, x3, [x28, #-16]!
    str x5, [x28, #-8]!
    call css_get_ext
    ldp x5, x4, [x28], #16
    ldr x3, [x28], #8
    cbz x8, lay_layout_flex.sh2_ln
    ldr w14, [x8]    // cmp dword [rax + CE_WIDTH], 0
    cmp w14, #0
    b.ge lay_layout_flex.sh2_ln
lay_layout_flex.sh2_l_ok:
    sub x1, x20, #512
    ldr w0, [x1, x3, lsl #2]
    sub w0, w0, #24
    cmp w0, #0
    b.le lay_layout_flex.sh2_ln
    mov w8, w0
    mul w8, w5, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, w0
    b.le lay_layout_flex.sh2_cut_ok
    mov w8, w0
lay_layout_flex.sh2_cut_ok:
    sub x1, x20, #512
    ldr w14, [x1, x3, lsl #2]
    sub w14, w14, w8
    str w14, [x1, x3, lsl #2]
lay_layout_flex.sh2_ln:
    add w3, w3, #1
    b lay_layout_flex.sh2_loop

lay_layout_flex.sh_recalc:
// Recompute free_space after shrink
    mov w4, #0
    mov w3, #0
    sub x10, x20, #512
lay_layout_flex.shr_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.shr_done
    ldr w15, [x10, x3, lsl #2]
    add w4, w4, w15
    add w3, w3, #1
    b lay_layout_flex.shr_loop
lay_layout_flex.shr_done:
    ldr w8, [x20, #-96]
    sub w8, w8, #1
    ldr w14, [x20, #-56]
    mul w8, w14, w8
    ldr w2, [x20, #-76]
    sub w2, w2, w8
    sub w2, w2, w4
    str w2, [x20, #-108]

// --- Compute final horizontal slot_x[k] (margin:auto takes priority over justify-content!) ---
lay_layout_flex.assign_positions:
// Count auto margins on this row
    mov w4, #0    // auto_m_cnt = 0
    mov w3, #0
    sub x1, x20, #1920    // item_auto_m
lay_layout_flex.am_cnt_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.am_cnt_done
    add w8, w23, w3
    ldr w2, [x1, x8, lsl #2]
    tst w2, #0x1
    b.eq lay_layout_flex.am_c2
    add w4, w4, #1
lay_layout_flex.am_c2:
    tst w2, #0x2
    b.eq lay_layout_flex.am_cn
    add w4, w4, #1
lay_layout_flex.am_cn:
    add w3, w3, #1
    b lay_layout_flex.am_cnt_loop
lay_layout_flex.am_cnt_done:

    ldr w8, [x20, #-108]    // free_space
    cmp w8, #0
    b.le lay_layout_flex.pos_plain
    cbz w4, lay_layout_flex.pos_justify

// Auto margins absorb free_space!
    mov w2, #0
    mov w15, w4    // eax = auto_unit
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w5, w8
    ldr w9, [x20, #-68]    // cur_x = orig_left
    mov w3, #0
lay_layout_flex.am_pos_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.slots_ready
    add w8, w23, w3
    sub x1, x20, #1920
    ldr w2, [x1, x8, lsl #2]
    tst w2, #0x1
    b.eq lay_layout_flex.am_pl_st
    add w9, w9, w5
lay_layout_flex.am_pl_st:
    sub x1, x20, #384    // slot_x
    str w9, [x1, x3, lsl #2]
    sub x1, x20, #512    // slot_w
    ldr w15, [x1, x3, lsl #2]
    add w9, w9, w15
    tst w2, #0x2
    b.eq lay_layout_flex.am_pl_gap
    add w9, w9, w5
lay_layout_flex.am_pl_gap:
    ldr w15, [x20, #-56]    // + col_gap
    add w9, w9, w15
    add w3, w3, #1
    b lay_layout_flex.am_pos_loop

lay_layout_flex.pos_justify:
// No auto margins, free_space > 0 -> apply justify-content!
    ldr w9, [x20, #-68]    // start_x = orig_left
    ldr w10, [x20, #-56]    // step_gap = col_gap
    ldr w3, [x20, #-48]    // just
    cmp w3, #1    // cmp ecx, FLEX_JUST_CENTER
    b.eq lay_layout_flex.pj_center
    cmp w3, #2    // cmp ecx, FLEX_JUST_END
    b.eq lay_layout_flex.pj_end
    cmp w3, #3    // cmp ecx, FLEX_JUST_BETWEEN
    b.eq lay_layout_flex.pj_between
    cmp w3, #4    // cmp ecx, FLEX_JUST_AROUND
    b.eq lay_layout_flex.pj_around
    cmp w3, #5    // cmp ecx, FLEX_JUST_EVENLY
    b.eq lay_layout_flex.pj_evenly
    b lay_layout_flex.pos_fill
lay_layout_flex.pj_center:
    lsr w8, w8, #1
    add w9, w9, w8
    b lay_layout_flex.pos_fill
lay_layout_flex.pj_end:
    add w9, w9, w8
    b lay_layout_flex.pos_fill
lay_layout_flex.pj_between:
    ldr w14, [x20, #-96]
    cmp w14, #1
    b.le lay_layout_flex.pos_fill
    ldr w3, [x20, #-96]
    sub w3, w3, #1
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w10, w10, w8
    b lay_layout_flex.pos_fill
lay_layout_flex.pj_around:
    ldr w3, [x20, #-96]
    lsl w3, w3, #1
    mov w2, #0
    mov w15, w3    // pad = free / (2 * n)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w9, w9, w8
    lsl w8, w8, #1
    add w10, w10, w8
    b lay_layout_flex.pos_fill
lay_layout_flex.pj_evenly:
    ldr w3, [x20, #-96]
    add w3, w3, #1
    mov w2, #0
    mov w15, w3    // pad = free / (n + 1)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w9, w9, w8
    add w10, w10, w8
    b lay_layout_flex.pos_fill

lay_layout_flex.pos_plain:
    ldr w9, [x20, #-68]    // start_x = orig_left
    ldr w10, [x20, #-56]    // step_gap = col_gap

lay_layout_flex.pos_fill:
    mov w3, #0
    sub x1, x20, #384    // slot_x
    sub x0, x20, #512    // slot_w
lay_layout_flex.pf_loop:
    ldr w15, [x20, #-96]
    cmp w3, w15
    b.ge lay_layout_flex.slots_ready
    str w9, [x1, x3, lsl #2]
    ldr w15, [x0, x3, lsl #2]
    add w9, w9, w15
    add w9, w9, w10
    add w3, w3, #1
    b lay_layout_flex.pf_loop

lay_layout_flex.slots_ready:
// Lay out each child k = 0 .. row_n - 1 into [slot_x[k] .. slot_x[k] + slot_w[k]]
    str wzr, [x20, #-92]    // max_row_h = 0
    mov w21, #0    // k = 0
lay_layout_flex.child_lay_loop:
    ldr w15, [x20, #-96]
    cmp w21, w15
    b.ge lay_layout_flex.apply_align

    sub x4, x20, #384
    ldr w8, [x4, x21, lsl #2]    // sx = slot_x[k]
    sub x5, x20, #512
    ldr w3, [x5, x21, lsl #2]    // sw = slot_w[k]
    cmp w3, #1
    b.ge lay_layout_flex.csw_ok
    mov w3, #1
lay_layout_flex.csw_ok:
    add w3, w3, w8    // sr = sx + sw
    ldr w15, [x20, #-116]
    cmp w3, w15
    b.le lay_layout_flex.cmr_ok
    str w3, [x20, #-116]    // track flex_max_r for inline-flex shrink-to-fit!
lay_layout_flex.cmr_ok:
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w3, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], ecx
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w2, [x20, #-88]
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0

    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    sub x4, x20, #640    // istart
    str w8, [x4, x21, lsl #2]
    ldr w8, [x9, #24]    // mov eax, [r10 + LAY_HIT_COUNT]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax
    sub x4, x20, #896    // hstart
    str w8, [x4, x21, lsl #2]

// Walk child node
    add w8, w23, w21
    sub x4, x20, #256
    ldr w0, [x4, x8, lsl #2]
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

// Record item_end, hit_end, child_h
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
    sub x4, x20, #768    // iend
    str w8, [x4, x21, lsl #2]
    ldr w8, [x9, #24]    // mov eax, [r10 + LAY_HIT_COUNT]
    sub x4, x20, #1024    // hend
    str w8, [x4, x21, lsl #2]

    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x20, #-88]    // ch_h
    sub w8, w8, w15
    cmp w8, #1
    b.ge lay_layout_flex.chh_ok
    mov w8, #1
lay_layout_flex.chh_ok:
    sub x4, x20, #1152    // ch_h
    str w8, [x4, x21, lsl #2]
    ldr w15, [x20, #-92]
    cmp w8, w15
    b.le lay_layout_flex.cl_next
    str w8, [x20, #-92]
lay_layout_flex.cl_next:
    add w21, w21, #1
    b lay_layout_flex.child_lay_loop

// --- Apply per-item align-self / align-items (start/center/end/stretch) ---
lay_layout_flex.apply_align:
// CSS Flexbox §9.4: single-row flex container with explicit height/min-height aligns items within that height!
    ldr w14, [x20, #-80]
    cbnz w14, lay_layout_flex.al_go
    ldr w8, [x20, #-84]
    ldr w15, [x20, #-64]
    cmp w8, w15
    b.ne lay_layout_flex.al_go
    ldr w0, [x20, #-112]
    call css_get_ext
    cbz x8, lay_layout_flex.al_go
    ldr w3, [x8, #4]    // mov ecx, [rax + CE_HEIGHT]
    cmp w3, #0
    b.gt lay_layout_flex.al_ch_h
    b.lt lay_layout_flex.al_ch_pct
    ldr w3, [x8, #92]    // mov ecx, [rax + CE_MIN_H]
    cmp w3, #0
    b.le lay_layout_flex.al_go
    b lay_layout_flex.al_ch_h
lay_layout_flex.al_ch_pct:
// Resolve percentage height (e.g. height: 100%) against active LCTX_CB_H!
    ldr w2, [x19, #140]    // mov edx, [rbx + LCTX_CB_H]
    cmp w2, #0
    b.le lay_layout_flex.al_go
    neg w3, w3
    str x8, [x28, #-8]!
    mov w8, w3
    mul w8, w2, w8
    mov w2, #0
    mov w3, #10000
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w3, w8
    ldr x8, [x28], #8
    cmp w3, #0
    b.le lay_layout_flex.al_go
lay_layout_flex.al_ch_h:
    cmp w3, #2048
    b.gt lay_layout_flex.al_go
    ldr x4, [x20, #-40]    // container_node_ptr
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.eq lay_layout_flex.al_ch_cmp
    ldr w15, [x4, #84]    // sub ecx, [r8 + NODE_STYLE_P_TOP]
    sub w3, w3, w15
    ldr w15, [x4, #88]    // sub ecx, [r8 + NODE_STYLE_P_BOT]
    sub w3, w3, w15
    ldr w15, [x8, #108]    // sub ecx, [rax + CE_BT_W]
    sub w3, w3, w15
    ldr w15, [x8, #116]    // sub ecx, [rax + CE_BB_W]
    sub w3, w3, w15
lay_layout_flex.al_ch_cmp:
    ldr w15, [x20, #-92]
    cmp w3, w15
    b.le lay_layout_flex.al_go
    str w3, [x20, #-92]
lay_layout_flex.al_go:
    mov w21, #0    // k = 0
lay_layout_flex.al_loop:
    ldr w15, [x20, #-96]
    cmp w21, w15
    b.ge lay_layout_flex.finish_row

    add w8, w23, w21
    sub x4, x20, #1792    // item_align
    ldr w3, [x4, x8, lsl #2]    // eff_align (0=start, 1=center, 2=end, 3=stretch)
    // cmp ecx, FLEX_ALIGN_START
    cbz w3, lay_layout_flex.al_next

    sub x4, x20, #1152
    ldr w2, [x20, #-92]    // max_row_h
    ldr w15, [x4, x21, lsl #2]    // diff = max_row_h - child_h[k]
    sub w2, w2, w15
    cmp w2, #0
    b.le lay_layout_flex.al_next

    cmp w3, #3    // cmp ecx, FLEX_ALIGN_STRETCH
    b.eq lay_layout_flex.al_stretch
    cmp w3, #1    // cmp ecx, FLEX_ALIGN_CENTER
    b.ne lay_layout_flex.al_do_shift
    lsr w2, w2, #1    // dy = diff / 2
lay_layout_flex.al_do_shift:
    cmp w2, #0
    b.le lay_layout_flex.al_next
    sub x8, x20, #640
    ldr w0, [x8, x21, lsl #2]
    sub x8, x20, #768
    ldr w1, [x8, x21, lsl #2]
    sub x8, x20, #896
    ldr w9, [x8, x21, lsl #2]
    sub x8, x20, #1024
    ldr w3, [x8, x21, lsl #2]
    mov w4, #0    // dx = 0
    mov w5, w2    // dy
    mov w2, w9
    call lay_shift_range
    b lay_layout_flex.al_next

lay_layout_flex.al_stretch:
// Stretch child background (rect/gradient/shadow) & paired outline at row_y to max_row_h
    sub x8, x20, #640
    ldr w0, [x8, x21, lsl #2]
    sub x8, x20, #768
    ldr w10, [x8, x21, lsl #2]
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x1, [x9]    // mov rsi, [r10 + LAY_ITEMS_PTR]
    ldr w5, [x20, #-92]    // max_row_h
    ldr w4, [x20, #-88]    // row_y
// Scan first few background/border items belonging to child's outer box
    mov w3, #0    // checked = 0
lay_layout_flex.als_loop:
    cmp w0, w10
    b.ge lay_layout_flex.al_next
    cmp w3, #6
    b.ge lay_layout_flex.al_next
    sxtw x2, w0
    lsl x2, x2, #6
    ldr w8, [x1, x2]    // mov eax, [rsi + rdx + LITEM_KIND]
    cmp w8, #1    // cmp eax, LKIND_RECT
    b.eq lay_layout_flex.als_chk_y
    cmp w8, #10    // cmp eax, LKIND_GRADIENT_LIN
    b.eq lay_layout_flex.als_chk_y
    cmp w8, #11    // cmp eax, LKIND_GRADIENT_RAD
    b.eq lay_layout_flex.als_chk_y
    cmp w8, #12    // cmp eax, LKIND_BOX_SHADOW
    b.eq lay_layout_flex.als_chk_y
    cmp w8, #7    // cmp eax, LKIND_RECT_OUTLINE
    b.eq lay_layout_flex.als_chk_y
    b lay_layout_flex.al_next
lay_layout_flex.als_chk_y:
    add x16, x1, x2    // cmp [rsi + rdx + LITEM_Y], r8d
    ldr w14, [x16, #8]
    cmp w14, w4
    b.ne lay_layout_flex.als_next
    add x16, x1, x2    // cmp [rsi + rdx + LITEM_H], r9d
    ldr w14, [x16, #16]
    cmp w14, w5
    b.ge lay_layout_flex.als_next
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], r9d
    str w5, [x16, #16]
lay_layout_flex.als_next:
    add w0, w0, #1
    add w3, w3, #1
    b lay_layout_flex.als_loop

lay_layout_flex.al_next:
    add w21, w21, #1
    b lay_layout_flex.al_loop

lay_layout_flex.finish_row:
    ldr w8, [x20, #-88]    // row_y
    ldr w15, [x20, #-92]    // + max_row_h
    add w8, w8, w15
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax

    ldr w8, [x20, #-84]    // row_end
    str w8, [x20, #-80]    // row_start = row_end
    b lay_layout_flex.row_pass

lay_layout_flex.walk_abs_children:
// Emit text ::after pseudo-element inline on the flex row (CSS Flexbox §4)
    // cmp dword [rbp - 44], FLEX_DIR_ROW
    ldr w14, [x20, #-44]
    cbnz w14, lay_layout_flex.walk_abs_go
    ldr w14, [x20, #-64]
    cmp w14, #0
    b.le lay_layout_flex.walk_abs_go
    ldr w0, [x20, #-112]
    call css_get_ext
    cbz x8, lay_layout_flex.walk_abs_go
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_AFT_BOX
    tst w14, #0x800
    b.ne lay_layout_flex.walk_abs_go
    ldr w22, [x8, #52]    // mov r13d, [rax + CE_AFTER_LEN]
    cmp w22, #0
    b.le lay_layout_flex.walk_abs_go
    ldr x21, [x8, #56]    // mov r12, [rax + CE_AFTER_PTR]
    cbz x21, lay_layout_flex.walk_abs_go
    call lay_get_text_params
    mov w23, w8    // px_size
    mov w24, w2    // style_flags
    mov x0, x21
    mov w1, w22
    mov w2, w23
    mov w3, w24
    call fb_measure_text_styled
    mov w4, w8    // tw
    str x4, [x28, #-8]!
    call lay_alloc_item
    ldr x4, [x28], #8
    cbz x8, lay_layout_flex.walk_abs_go
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w3, [x20, #-116]    // flex_max_r
    add w3, w3, #4
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    add w3, w3, w4
    str w3, [x20, #-116]    // extend flex_max_r for shrink-to-fit!
// Align ::after text Y to the first rendered text/image child on the row!
    ldr w2, [x20, #-88]    // fallback: row_y
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    sub x1, x20, #640
    ldr w3, [x1]    // istart[0]
    sub x1, x20, #768
    ldr w0, [x1]    // iend[0]
lay_layout_flex.fa_find_y:
    cmp w3, w0
    b.ge lay_layout_flex.fa_y_ready
    sxtw x10, w3
    lsl x10, x10, #6
    ldr w1, [x9, x10]    // mov esi, [r10 + r11 + LITEM_KIND]
    cmp w1, #2    // cmp esi, LKIND_TEXT
    b.eq lay_layout_flex.fa_use_y
    cmp w1, #3    // cmp esi, LKIND_IMAGE
    b.eq lay_layout_flex.fa_use_y
    add w3, w3, #1
    b lay_layout_flex.fa_find_y
lay_layout_flex.fa_use_y:
    add x16, x9, x10    // mov edx, [r10 + r11 + LITEM_Y]
    ldr w2, [x16, #8]
lay_layout_flex.fa_y_ready:
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    str w23, [x8, #16]    // mov [rax + LITEM_H], r14d
    ldr w3, [x19, #80]    // mov ecx, [rbx + LCTX_FG]
    str w3, [x8, #20]    // mov [rax + LITEM_FG], ecx
    str w23, [x8, #24]    // mov [rax + LITEM_BG], r14d
    str w24, [x8, #28]    // mov [rax + LITEM_TEXT_STYLE], r15d
    str x21, [x8, #32]    // mov [rax + LITEM_PTR], r12
    str w22, [x8, #40]    // mov [rax + LITEM_LEN], r13d
    ldr w3, [x20, #-112]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx
lay_layout_flex.walk_abs_go:
// Lay out any deferred position:absolute/fixed children inside this flex container
    mov w21, #0
lay_layout_flex.abs_loop:
    ldr w15, [x20, #-104]
    cmp w21, w15
    b.ge lay_layout_flex.restore_bounds
    sub x8, x20, #2112
    ldr w0, [x8, x21, lsl #2]
    call lay_walk_node
    add w21, w21, #1
    b lay_layout_flex.abs_loop

lay_layout_flex.restore_bounds:
    ldr w8, [x20, #-116]
    ldr w15, [x19, #164]    // cmp eax, [rbx + LCTX_STF_MAX_R]
    cmp w8, w15
    b.le lay_layout_flex.rb_set
    str w8, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], eax
lay_layout_flex.rb_set:
    ldr w8, [x20, #-68]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x20, #-72]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr w3, [x8, #24]    // mov ecx, [rax + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx

lay_layout_flex.done:
    add x28, x28, #2176
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_layout_grid(rbx=ctx, rdi=container_node_ptr)
// 2D CSS Grid layout: fixed columns, repeat(auto-fit/fill, minmax(Xpx, 1fr))
// via CE_GRID_MIN_PX, CE_GRID_COL_SPAN multi-track spanning, CE_COL_GAP / CE_ROW_GAP,
// DISPLAY_CONTENTS flattening, and hidden/sr-only filtering.
// ============================================================================
lay_layout_grid:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #800    // 5 pushes + ret = 48B; 800 % 16 == 0 -> aligned!

// Locals:
// [rbp-40]  = cols (i32)
// [rbp-44]  = col_gap (i32)
// [rbp-48]  = count (i32)
// [rbp-52]  = orig_left (i32)
// [rbp-56]  = orig_right (i32)
// [rbp-60]  = col_w (i32)
// [rbp-64]  = row_y (i32)
// [rbp-68]  = max_row_h (i32)
// [rbp-72]  = cur_col (i32)
// [rbp-76]  = row_gap (i32)
// [rbp-80]  = container_idx (i32)
// [rbp-84]  = abs_cnt (i32)
// [rbp-88]  = grid_min_px (i32)
// [rbp-92]  = grid_col0_px (i32) (fixed col 0 track width for mixed tracks like 15.5rem 1fr)
// [rbp-352..rbp-97]  = child_idx[64] (256 bytes)
// [rbp-416..rbp-353] = abs_idx[16] (64 bytes)
// [rbp-420] = g_align (NODE_STYLE_FLEX_ALIGN)
// [rbp-424] = row_item_cnt (0..16)
// [rbp-428] = orig_y (initial cur_y)
// [rbp-496..rbp-433] = r_istart[16]
// [rbp-560..rbp-497] = r_iend[16]
// [rbp-624..rbp-561] = r_hstart[16]
// [rbp-688..rbp-625] = r_hend[16]
// [rbp-752..rbp-689] = r_item_h[16]
// [rbp-760] = container_node_ptr (qword)
    sub x16, x20, #760
    str x0, [x16]
    ldrb w8, [x0, #46]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_ALIGN]
    sub x16, x20, #420
    str w8, [x16]
    sub x16, x20, #424
    str wzr, [x16]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    sub x16, x20, #428
    str w8, [x16]
    mov x8, x0
    ldr x15, [x19, #24]    // sub rax, [rbx + LCTX_NODES]
    sub x8, x8, x15
    lsr x8, x8, #7
    str w8, [x20, #-80]    // container_idx

    ldrb w8, [x0, #37]    // movzx eax, byte [rdi + NODE_GRID_COLS_OFF]
    str w8, [x20, #-40]
    ldrb w8, [x0, #63]    // movzx eax, byte [rdi + NODE_STYLE_FLEX_GAP]
    str w8, [x20, #-44]    // col_gap
    str w8, [x20, #-76]    // row_gap
    str wzr, [x20, #-88]    // grid_min_px
    str wzr, [x20, #-92]    // grid_col0_px

    ldr w0, [x20, #-80]
    call css_get_ext
    cbz x8, lay_layout_grid.g_ext_done
    ldr w3, [x8, #280]    // mov ecx, [rax + CE_COL_GAP]
    cmp w3, #0
    b.le lay_layout_grid.g_chk_rg
    str w3, [x20, #-44]
lay_layout_grid.g_chk_rg:
    ldr w3, [x8, #284]    // mov ecx, [rax + CE_ROW_GAP]
    cmp w3, #0
    b.le lay_layout_grid.g_chk_mp
    str w3, [x20, #-76]
lay_layout_grid.g_chk_mp:
    ldr w3, [x8, #312]    // mov ecx, [rax + CE_GRID_MIN_PX]
    cmp w3, #0
    b.le lay_layout_grid.g_chk_c0
    str w3, [x20, #-88]
lay_layout_grid.g_chk_c0:
    ldr w3, [x8, #316]    // mov ecx, [rax + CE_GRID_COL0_PX]
    cbz w3, lay_layout_grid.g_ext_done
    str w3, [x20, #-92]
lay_layout_grid.g_ext_done:

    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x20, #-52]
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    str w3, [x20, #-56]
    sub w3, w3, w8    // avail_w

// Responsive repeat(auto-fit/fill, minmax(Xpx, 1fr)) via CE_GRID_MIN_PX!
    ldr w2, [x20, #-88]
    cmp w2, #0
    b.le lay_layout_grid.g_cols_clamp
    mov w8, w3
    ldr w15, [x20, #-44]    // avail_w + col_gap
    add w8, w8, w15
    ldr w15, [x20, #-44]    // min_px + col_gap
    add w2, w2, w15
    str x3, [x28, #-8]!
    mov w3, #0
    mov w12, w3
    mov w3, w2
    mov w2, w12
    mov w2, #0
    mov w15, w3    // eax = (avail_w + col_gap) / (min_px + col_gap)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x3, [x28], #8
    str w8, [x20, #-40]

lay_layout_grid.g_cols_clamp:
    ldr w8, [x20, #-40]
    cmp w8, #1
    b.ge lay_layout_grid.cols_ok
    mov w8, #1
lay_layout_grid.cols_ok:
    cmp w8, #16
    b.le lay_layout_grid.cols_cap
    mov w8, #16
lay_layout_grid.cols_cap:
    str w8, [x20, #-40]

// Collect up to 64 visible children (flattening DISPLAY_CONTENTS, separating abs/fixed)
    str wzr, [x20, #-84]    // abs_cnt = 0
    ldr w0, [x20, #-80]
    sub x1, x20, #352
    mov w2, #0
    mov w3, #64
    sub x4, x20, #416
    sub x5, x20, #84
    call lay_collect_flat
    str w8, [x20, #-48]    // count
    cmp w8, #0
    b.le lay_layout_grid.g_walk_abs

// Compute col_w: if grid_col0_px == -1 (auto/min-content/max-content), measure child 0!
// Also shrink unused trailing template tracks when count < cols on intrinsic grids!
    ldr w8, [x20, #-40]
    ldr w14, [x20, #-92]
    cmn w14, #1
    b.ne lay_layout_grid.g_cnt_ok
    ldr w2, [x20, #-48]    // count
    cmp w2, w8
    b.ge lay_layout_grid.g_cnt_ok
    cmp w2, #1
    b.lt lay_layout_grid.g_cnt_ok
    str w2, [x20, #-40]
lay_layout_grid.g_cnt_ok:
    ldr w3, [x20, #-56]
    ldr w15, [x20, #-52]    // avail_w
    sub w3, w3, w15
    ldr w8, [x20, #-40]
    sub w8, w8, #1
    ldr w14, [x20, #-44]
    mul w8, w14, w8
    sub w3, w3, w8    // net_w = avail_w - (cols - 1) * col_gap
    ldr w14, [x20, #-40]
    cmp w14, #2
    b.lt lay_layout_grid.g_no_col0
    ldr w2, [x20, #-92]
    cmn w2, #1
    b.ne lay_layout_grid.g_chk_c0_pos
// Measure first grid child's intrinsic width for auto/min-content track 0
    str x3, [x28, #-8]!
    sub x8, x20, #352
    ldr w0, [x8]
    mov w1, w3
    mov w2, #0
    call lay_measure_intrinsic_w
    ldr x3, [x28], #8
    cmp w8, #8
    b.lt lay_layout_grid.g_no_col0
// Include child 0 horizontal margins
    sub x4, x20, #352
    ldrsw x4, [x4]
    lsl x4, x4, #7
    ldr x15, [x19, #24]    // add r8, [rbx + LCTX_NODES]
    add x4, x4, x15
    ldr w5, [x4, #76]    // mov r9d, [r8 + NODE_STYLE_M_LEFT]
    cmp w5, #0
    b.le lay_layout_grid.g_c0_mr
    add w8, w8, w5
lay_layout_grid.g_c0_mr:
    ldr w5, [x4, #80]    // mov r9d, [r8 + NODE_STYLE_M_RIGHT]
    cmp w5, #0
    b.le lay_layout_grid.g_c0_set
    add w8, w8, w5
lay_layout_grid.g_c0_set:
    mov w2, w8
    str w2, [x20, #-92]
// For compact 3-column intrinsic control grids (e.g. icon | label | trailing-icon),
// also measure child 2 so the middle label column gets full net_w - col0 - col2!
    ldr w14, [x20, #-40]
    cmp w14, #3
    b.ne lay_layout_grid.g_chk_c0_pos
    ldr w14, [x20, #-48]
    cmp w14, #3
    b.ne lay_layout_grid.g_chk_c0_pos
    cmp w3, #280
    b.gt lay_layout_grid.g_chk_c0_pos
    stp x2, x3, [x28, #-16]!
    sub x8, x20, #352
    ldr w0, [x8, #8]    // child_idx[2]
    mov w1, w3
    mov w2, #0
    call lay_measure_intrinsic_w
    ldp x2, x3, [x28], #16
    cmp w8, #4
    b.lt lay_layout_grid.g_chk_c0_pos
    mov w1, w3
    sub w1, w1, w2    // remaining = net_w - col0
    sub w1, w1, w8    // col1_w = net_w - col0 - col2
    cmp w1, #24
    b.lt lay_layout_grid.g_chk_c0_pos
    mov w8, w1
    b lay_layout_grid.gcw_ok
lay_layout_grid.g_chk_c0_pos:
    cmp w2, #0
    b.le lay_layout_grid.g_no_col0
// If grid_col0_px is larger than net_w - 40, clamp only when net_w >= 320!
    add w8, w2, #40
    cmp w8, w3
    b.lt lay_layout_grid.g_col0_fit
    cmp w3, #320
    b.lt lay_layout_grid.g_no_col0
    mov w2, w3
    sub w2, w2, #160
    str w2, [x20, #-92]
lay_layout_grid.g_col0_fit:
    sub w3, w3, w2    // remaining for cols 1..N-1
    mov w8, w3
    mov w2, #0
    ldr w1, [x20, #-40]
    sub w1, w1, #1
    mov w15, w1    // col_w for cols 1..N-1
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #24
    b.ge lay_layout_grid.gcw_ok
    mov w8, #24
    b lay_layout_grid.gcw_ok
lay_layout_grid.g_no_col0:
    str wzr, [x20, #-92]
    cmp w3, #24
    b.ge lay_layout_grid.gn_ok
    mov w3, #24
lay_layout_grid.gn_ok:
    mov w8, w3
    mov w2, #0
    ldr w15, [x20, #-40]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #24
    b.ge lay_layout_grid.gcw_ok
    mov w8, #24
lay_layout_grid.gcw_ok:
    str w8, [x20, #-60]    // col_w

    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x20, #-64]    // row_y
    str wzr, [x20, #-68]    // max_row_h = 0
    str wzr, [x20, #-72]    // cur_col = 0

// Check if any child has an explicit multi-row grid-area span (row_start > 0 && row_span >= 2)
    mov w21, #0
    mov w22, #0    // has_mrow = 0
lay_layout_grid.g_chk_mrow:
    ldr w15, [x20, #-48]
    cmp w21, w15
    b.ge lay_layout_grid.g_mrow_dec
    sub x8, x20, #352
    ldr w0, [x8, x21, lsl #2]
    call css_get_ext
    cbz x8, lay_layout_grid.g_cm_n
    ldr w3, [x8, #276]    // mov ecx, [rax + CE_GRID_ROW_SPAN]
    mov w2, w3
    lsr w2, w2, #16
    cbz w2, lay_layout_grid.g_cm_n
    and w3, w3, #0xffff
    cmp w3, #2
    b.lt lay_layout_grid.g_cm_n
    mov w22, #1
lay_layout_grid.g_cm_n:
    add w21, w21, #1
    b lay_layout_grid.g_chk_mrow

lay_layout_grid.g_mrow_dec:
    cbz w22, lay_layout_grid.g_single_pass

// --- CSS Grid Level 1 Multi-Row Area Layout (2-pass: single-row tracks, then multi-row spanners) ---
    sub x28, x28, #160    // [rsp+0..63]=row_y[16], [rsp+64..127]=row_h[16], [rsp+128]=cur_y, [rsp+132]=max_bot, [rsp+136]=start_y, [rsp+140]=pass_r
    ldr w8, [x20, #-64]
    str w8, [x28, #128]    // cur_y
    str w8, [x28, #132]    // max_bot
    str w8, [x28, #136]    // start_y
    mov w3, #0
lay_layout_grid.gmr_init:
    cmp w3, #16
    b.ge lay_layout_grid.gmr_pass1
    mov w14, #-1
    str w14, [x28, x3, lsl #2]
    add x16, x28, x3, lsl #2
    str wzr, [x16, #64]
    add w3, w3, #1
    b lay_layout_grid.gmr_init

lay_layout_grid.gmr_pass1:
// Pass 1: place single-row items grouped by explicit row_idx r = 0..15
    str wzr, [x28, #140]    // r = 0
lay_layout_grid.gmr_rloop:
    ldr w23, [x28, #140]    // r
    cmp w23, #16
    b.ge lay_layout_grid.gmr_pass1_auto
    ldr w8, [x28, #128]    // cur_y
    str w8, [x28, x23, lsl #2]    // row_y[r] = cur_y
    mov w21, #0    // k = 0
    mov w24, #0    // row_has_item = 0
lay_layout_grid.gmr_p1_k:
    ldr w15, [x20, #-48]
    cmp w21, w15
    b.ge lay_layout_grid.gmr_r_done
    sub x8, x20, #352
    ldr w22, [x8, x21, lsl #2]
    mov w0, w22
    call css_get_ext
    cbz x8, lay_layout_grid.gmr_p1_kn
    ldr w3, [x8, #276]    // mov ecx, [rax + CE_GRID_ROW_SPAN]
    mov w2, w3
    lsr w2, w2, #16    // first_row + 1
    cbz w2, lay_layout_grid.gmr_p1_kn
    sub w2, w2, #1    // first_row (0-based)
    cmp w2, w23
    b.ne lay_layout_grid.gmr_p1_kn
    and w3, w3, #0xffff    // row_span
    cmp w3, #2
    b.ge lay_layout_grid.gmr_p1_kn    // defer multi-row spanners to Pass 2!

// Compute column range from CE_GRID_COL_SPAN
    ldr w3, [x8, #272]    // mov ecx, [rax + CE_GRID_COL_SPAN]
    mov w1, w3
    lsr w1, w1, #16    // col_start + 1
    and w3, w3, #0xffff    // span
    cmp w3, #1
    b.ge lay_layout_grid.gmr1_sp_ok
    mov w3, #1
lay_layout_grid.gmr1_sp_ok:
    ldr w15, [x20, #-40]
    cmp w3, w15
    b.le lay_layout_grid.gmr1_sp_c
    ldr w3, [x20, #-40]
lay_layout_grid.gmr1_sp_c:
    cbz w1, lay_layout_grid.gmr1_c0
    sub w1, w1, #1
    ldr w15, [x20, #-40]
    cmp w1, w15
    b.lt lay_layout_grid.gmr1_col_ok
    ldr w1, [x20, #-40]
    sub w1, w1, #1
    b lay_layout_grid.gmr1_col_ok
lay_layout_grid.gmr1_c0:
    mov w1, #0
lay_layout_grid.gmr1_col_ok:
// Compute [cell_x (eax), cell_r (edx)] for (col=esi, span=ecx)
    ldr w14, [x20, #-92]
    cmp w14, #0
    b.le lay_layout_grid.gmr1_eq
    cbnz w1, lay_layout_grid.gmr1_c1
    ldr w8, [x20, #-52]
    ldr w2, [x20, #-92]
    sub w0, w3, #1
    cmp w0, #0
    b.le lay_layout_grid.gmr1_c0r
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-44]
    add w4, w4, w15
    mul w4, w0, w4
    add w2, w2, w4
lay_layout_grid.gmr1_c0r:
    add w2, w2, w8
    b lay_layout_grid.gmr1_snap
lay_layout_grid.gmr1_c1:
    ldr w8, [x20, #-52]
    ldr w15, [x20, #-92]
    add w8, w8, w15
    ldr w15, [x20, #-44]
    add w8, w8, w15
    sub w0, w1, #1
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-44]
    add w4, w4, w15
    mul w0, w4, w0
    add w8, w8, w0
    ldr w2, [x20, #-60]
    mul w2, w3, w2
    sub w0, w3, #1
    ldr w14, [x20, #-44]
    mul w0, w14, w0
    add w2, w2, w0
    add w2, w2, w8
    b lay_layout_grid.gmr1_snap
lay_layout_grid.gmr1_eq:
    ldr w8, [x20, #-60]
    ldr w15, [x20, #-44]
    add w8, w8, w15
    mul w8, w1, w8
    ldr w15, [x20, #-52]
    add w8, w8, w15
    ldr w2, [x20, #-60]
    mul w2, w3, w2
    sub w0, w3, #1
    ldr w14, [x20, #-44]
    mul w0, w14, w0
    add w2, w2, w0
    add w2, w2, w8
lay_layout_grid.gmr1_snap:
    add w0, w1, w3
    ldr w15, [x20, #-40]
    cmp w0, w15
    b.lt lay_layout_grid.gmr1_walk
    ldr w2, [x20, #-56]
lay_layout_grid.gmr1_walk:
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w2, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edx
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x28, #128]    // cur_y
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    ldr w8, [x9, #24]    // mov eax, [r10 + LAY_HIT_COUNT]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax

    mov w0, w22
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

    mov w24, #1
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x28, #132]
    cmp w8, w15
    b.le lay_layout_grid.gmr1_rh
    str w8, [x28, #132]    // max_bot
lay_layout_grid.gmr1_rh:
    ldr w15, [x28, #128]
    sub w8, w8, w15
    add x16, x28, x23, lsl #2
    ldr w15, [x16, #64]
    cmp w8, w15
    b.le lay_layout_grid.gmr_p1_kn
    add x16, x28, x23, lsl #2
    str w8, [x16, #64]
lay_layout_grid.gmr_p1_kn:
    add w21, w21, #1
    b lay_layout_grid.gmr_p1_k

lay_layout_grid.gmr_r_done:
    cbz w24, lay_layout_grid.gmr_r_next
    ldr w8, [x28, #128]
    add x16, x28, x23, lsl #2
    ldr w15, [x16, #64]
    add w8, w8, w15
    ldr w15, [x20, #-76]    // + row_gap
    add w8, w8, w15
    str w8, [x28, #128]
    ldr w15, [x28, #132]
    cmp w8, w15
    b.le lay_layout_grid.gmr_r_next
    str w8, [x28, #132]
lay_layout_grid.gmr_r_next:
    ldr w14, [x28, #140]
    add w14, w14, #1
    str w14, [x28, #140]
    b lay_layout_grid.gmr_rloop

lay_layout_grid.gmr_pass1_auto:
// Place any children without explicit grid-area row below single-row tracks
    mov w21, #0
lay_layout_grid.gmr_auto_k:
    ldr w15, [x20, #-48]
    cmp w21, w15
    b.ge lay_layout_grid.gmr_pass2
    sub x8, x20, #352
    ldr w22, [x8, x21, lsl #2]
    mov w0, w22
    call css_get_ext
    cbz x8, lay_layout_grid.gmr_auto_do
    ldr w3, [x8, #276]    // mov ecx, [rax + CE_GRID_ROW_SPAN]
    lsr w3, w3, #16
    cbnz w3, lay_layout_grid.gmr_auto_kn
lay_layout_grid.gmr_auto_do:
    ldr w8, [x20, #-52]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x20, #-56]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    ldr w8, [x28, #128]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    mov w0, w22
    call lay_walk_node
    mov w0, #0
    call lay_flush_line
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x20, #-76]
    add w8, w8, w15
    str w8, [x28, #128]
    ldr w15, [x28, #132]
    cmp w8, w15
    b.le lay_layout_grid.gmr_auto_kn
    str w8, [x28, #132]
lay_layout_grid.gmr_auto_kn:
    add w21, w21, #1
    b lay_layout_grid.gmr_auto_k

lay_layout_grid.gmr_pass2:
// Pass 2: place all multi-row spanning items (row_span >= 2) at row_y[first_row]!
    mov w21, #0
lay_layout_grid.gmr_p2_k:
    ldr w15, [x20, #-48]
    cmp w21, w15
    b.ge lay_layout_grid.gmr_done
    sub x8, x20, #352
    ldr w22, [x8, x21, lsl #2]
    mov w0, w22
    call css_get_ext
    cbz x8, lay_layout_grid.gmr_p2_kn
    ldr w3, [x8, #276]    // mov ecx, [rax + CE_GRID_ROW_SPAN]
    mov w23, w3
    lsr w23, w23, #16
    cbz w23, lay_layout_grid.gmr_p2_kn
    and w3, w3, #0xffff
    cmp w3, #2
    b.lt lay_layout_grid.gmr_p2_kn
    sub w23, w23, #1    // first_row (0..15)
    cmp w23, #15
    b.le lay_layout_grid.gmr2_rf_ok
    mov w23, #15
lay_layout_grid.gmr2_rf_ok:
    ldr w24, [x28, x23, lsl #2]    // start_y = row_y[first_row]
    cmp w24, #0
    b.ge lay_layout_grid.gmr2_y_ok
    ldr w24, [x28, #136]
lay_layout_grid.gmr2_y_ok:
// Compute column range from CE_GRID_COL_SPAN
    ldr w3, [x8, #272]    // mov ecx, [rax + CE_GRID_COL_SPAN]
    mov w1, w3
    lsr w1, w1, #16
    and w3, w3, #0xffff
    cmp w3, #1
    b.ge lay_layout_grid.gmr2_sp_ok
    mov w3, #1
lay_layout_grid.gmr2_sp_ok:
    ldr w15, [x20, #-40]
    cmp w3, w15
    b.le lay_layout_grid.gmr2_sp_c
    ldr w3, [x20, #-40]
lay_layout_grid.gmr2_sp_c:
    cbz w1, lay_layout_grid.gmr2_c0
    sub w1, w1, #1
    ldr w15, [x20, #-40]
    cmp w1, w15
    b.lt lay_layout_grid.gmr2_col_ok
    ldr w1, [x20, #-40]
    sub w1, w1, #1
    b lay_layout_grid.gmr2_col_ok
lay_layout_grid.gmr2_c0:
    mov w1, #0
lay_layout_grid.gmr2_col_ok:
    ldr w14, [x20, #-92]
    cmp w14, #0
    b.le lay_layout_grid.gmr2_eq
    cbnz w1, lay_layout_grid.gmr2_c1
    ldr w8, [x20, #-52]
    ldr w2, [x20, #-92]
    sub w0, w3, #1
    cmp w0, #0
    b.le lay_layout_grid.gmr2_c0r
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-44]
    add w4, w4, w15
    mul w4, w0, w4
    add w2, w2, w4
lay_layout_grid.gmr2_c0r:
    add w2, w2, w8
    b lay_layout_grid.gmr2_snap
lay_layout_grid.gmr2_c1:
    ldr w8, [x20, #-52]
    ldr w15, [x20, #-92]
    add w8, w8, w15
    ldr w15, [x20, #-44]
    add w8, w8, w15
    sub w0, w1, #1
    ldr w4, [x20, #-60]
    ldr w15, [x20, #-44]
    add w4, w4, w15
    mul w0, w4, w0
    add w8, w8, w0
    ldr w2, [x20, #-60]
    mul w2, w3, w2
    sub w0, w3, #1
    ldr w14, [x20, #-44]
    mul w0, w14, w0
    add w2, w2, w0
    add w2, w2, w8
    b lay_layout_grid.gmr2_snap
lay_layout_grid.gmr2_eq:
    ldr w8, [x20, #-60]
    ldr w15, [x20, #-44]
    add w8, w8, w15
    mul w8, w1, w8
    ldr w15, [x20, #-52]
    add w8, w8, w15
    ldr w2, [x20, #-60]
    mul w2, w3, w2
    sub w0, w3, #1
    ldr w14, [x20, #-44]
    mul w0, w14, w0
    add w2, w2, w0
    add w2, w2, w8
lay_layout_grid.gmr2_snap:
    add w0, w1, w3
    ldr w15, [x20, #-40]
    cmp w0, w15
    b.lt lay_layout_grid.gmr2_walk
    ldr w2, [x20, #-56]
lay_layout_grid.gmr2_walk:
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w2, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edx
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    str w24, [x19, #52]    // mov [rbx + LCTX_CUR_Y], r15d
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    ldr w8, [x9, #24]    // mov eax, [r10 + LAY_HIT_COUNT]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax

    mov w0, w22
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x28, #132]
    cmp w8, w15
    b.le lay_layout_grid.gmr_p2_kn
    str w8, [x28, #132]
lay_layout_grid.gmr_p2_kn:
    add w21, w21, #1
    b lay_layout_grid.gmr_p2_k

lay_layout_grid.gmr_done:
    ldr w8, [x28, #132]
    add x28, x28, #160
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    b lay_layout_grid.g_walk_abs

lay_layout_grid.g_single_pass:
    mov w21, #0    // k = 0
lay_layout_grid.gitem_loop:
    ldr w15, [x20, #-48]
    cmp w21, w15
    b.ge lay_layout_grid.g_finish_last_row

    sub x8, x20, #352
    ldr w22, [x8, x21, lsl #2]    // child_idx

// Determine CE_GRID_COL_SPAN: lower 16 bits = span (1..cols), upper 16 bits = col_start + 1 (0 = auto)!
    mov w0, w22
    call css_get_ext
    mov w23, #1    // span = 1
    mov w1, #0    // explicit col_start_1 = 0
    cbz x8, lay_layout_grid.g_span_ok
    ldr w3, [x8, #272]    // mov ecx, [rax + CE_GRID_COL_SPAN]
    mov w1, w3
    lsr w1, w1, #16    // col_start + 1 (0 if auto)
    and w3, w3, #0xffff
    cmp w3, #1
    b.le lay_layout_grid.g_span_ok
    mov w23, w3
    ldr w15, [x20, #-40]
    cmp w23, w15
    b.le lay_layout_grid.g_span_ok
    ldr w23, [x20, #-40]
lay_layout_grid.g_span_ok:

    ldr w24, [x20, #-72]    // cur_col
// Honor explicit grid-area column start (CSS Grid Level 1!)
    cbz w1, lay_layout_grid.g_auto_wrap
    sub w1, w1, #1    // target_col (0-based)
    ldr w15, [x20, #-40]
    cmp w1, w15
    b.lt lay_layout_grid.g_tc_ok
    ldr w1, [x20, #-40]
    sub w1, w1, #1
lay_layout_grid.g_tc_ok:
    cmp w24, w1
    b.le lay_layout_grid.g_tc_set
// cur_col > target_col -> start new row at target_col!
    ldr w8, [x20, #-64]
    ldr w15, [x20, #-68]
    add w8, w8, w15
    ldr w15, [x20, #-76]
    add w8, w8, w15
    str w8, [x20, #-64]
    str wzr, [x20, #-68]
lay_layout_grid.g_tc_set:
    mov w24, w1
    str w24, [x20, #-72]
    b lay_layout_grid.g_place

lay_layout_grid.g_auto_wrap:
// Wrap to next grid row if cur_col > 0 and cur_col + span > cols
    cbz w24, lay_layout_grid.g_place
    add w8, w24, w23
    ldr w15, [x20, #-40]
    cmp w8, w15
    b.le lay_layout_grid.g_place
// Finish current row + row_gap
    ldr w8, [x20, #-64]
    ldr w15, [x20, #-68]
    add w8, w8, w15
    ldr w15, [x20, #-76]
    add w8, w8, w15
    str w8, [x20, #-64]
    str wzr, [x20, #-68]
    mov w24, #0
    str w24, [x20, #-72]

lay_layout_grid.g_place:
// Support mixed fixed col0 + flex remaining columns via grid_col0_px!
    ldr w14, [x20, #-92]
    cmp w14, #0
    b.le lay_layout_grid.g_place_eq
    cbnz w24, lay_layout_grid.g_place_c1
// Starting at column 0: cell_x = orig_left, cell_w = col0_px + (span-1)*(col_w + col_gap)
    ldr w8, [x20, #-52]    // cell_x
    ldr w3, [x20, #-92]    // col0_px
    sub w2, w23, #1
    cmp w2, #0
    b.le lay_layout_grid.g_c0_r
    ldr w1, [x20, #-60]
    ldr w15, [x20, #-44]
    add w1, w1, w15
    mul w1, w2, w1
    add w3, w3, w1
lay_layout_grid.g_c0_r:
    add w3, w3, w8    // cell_r
    b lay_layout_grid.g_place_snap
lay_layout_grid.g_place_c1:
// Starting at column >= 1: cell_x = orig_left + col0_px + col_gap + (cur_col - 1)*(col_w + col_gap)
    ldr w8, [x20, #-52]
    ldr w15, [x20, #-92]
    add w8, w8, w15
    ldr w15, [x20, #-44]
    add w8, w8, w15
    sub w2, w24, #1
    ldr w1, [x20, #-60]
    ldr w15, [x20, #-44]
    add w1, w1, w15
    mul w2, w1, w2
    add w8, w8, w2    // cell_x
    ldr w3, [x20, #-60]
    mul w3, w23, w3
    sub w2, w23, #1
    ldr w14, [x20, #-44]
    mul w2, w14, w2
    add w3, w3, w2
    add w3, w3, w8    // cell_r
    b lay_layout_grid.g_place_snap

lay_layout_grid.g_place_eq:
// cell_x = orig_left + cur_col * (col_w + col_gap)
    ldr w8, [x20, #-60]
    ldr w15, [x20, #-44]
    add w8, w8, w15
    mul w8, w24, w8
    ldr w15, [x20, #-52]    // cell_x
    add w8, w8, w15

// cell_w = span * col_w + (span - 1) * col_gap
    ldr w3, [x20, #-60]
    mul w3, w23, w3
    sub w2, w23, #1
    ldr w14, [x20, #-44]
    mul w2, w14, w2
    add w3, w3, w2
    add w3, w3, w8    // cell_r = cell_x + cell_w

lay_layout_grid.g_place_snap:
// Snap to orig_right if reaching final column
    add w2, w24, w23
    ldr w15, [x20, #-40]
    cmp w2, w15
    b.lt lay_layout_grid.gcr_ok
    ldr w3, [x20, #-56]
lay_layout_grid.gcr_ok:
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w3, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], ecx
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w2, [x20, #-64]
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    sub x16, x20, #424
    ldr w3, [x16]
    cmp w3, #16
    b.hs lay_layout_grid.g_rec_h
    sub x4, x20, #496
    str w8, [x4, x3, lsl #2]    // r_istart
lay_layout_grid.g_rec_h:
    ldr w8, [x9, #24]    // mov eax, [r10 + LAY_HIT_COUNT]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax
    sub x16, x20, #424
    ldr w3, [x16]
    cmp w3, #16
    b.hs lay_layout_grid.g_do_walk
    sub x4, x20, #624
    str w8, [x4, x3, lsl #2]    // r_hstart
lay_layout_grid.g_do_walk:
    mov w0, w22
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x20, #-64]
    sub w8, w8, w15
    sub x16, x20, #424
    ldr w3, [x16]
    cmp w3, #16
    b.hs lay_layout_grid.g_chk_mh
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w2, [x9, #8]    // mov edx, [r10 + LAY_ITEM_COUNT]
    sub x4, x20, #560
    str w2, [x4, x3, lsl #2]    // r_iend
    ldr w2, [x9, #24]    // mov edx, [r10 + LAY_HIT_COUNT]
    sub x4, x20, #688
    str w2, [x4, x3, lsl #2]    // r_hend
    sub x4, x20, #752
    str w8, [x4, x3, lsl #2]    // r_item_h
    sub x16, x20, #424
    ldr w14, [x16]
    add w14, w14, #1
    str w14, [x16]
lay_layout_grid.g_chk_mh:
    ldr w15, [x20, #-68]
    cmp w8, w15
    b.le lay_layout_grid.g_adv_col
    str w8, [x20, #-68]
lay_layout_grid.g_adv_col:
    add w24, w24, w23
    ldr w15, [x20, #-40]
    cmp w24, w15
    b.lt lay_layout_grid.g_store_col
// Completed row -> apply align-items: center / end on this grid row!
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_CENTER
    ldr w14, [x16]
    cmp w14, #1
    b.eq lay_layout_grid.g_row_al
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_END
    ldr w14, [x16]
    cmp w14, #2
    b.ne lay_layout_grid.g_row_al_done
lay_layout_grid.g_row_al:
// For single-row grids, also honor container explicit height/min-height!
    add w2, w21, #1
    ldr w15, [x20, #-48]
    cmp w2, w15
    b.lt lay_layout_grid.g_ra_go
    ldr w8, [x20, #-64]
    sub x16, x20, #428
    ldr w15, [x16]
    cmp w8, w15
    b.ne lay_layout_grid.g_ra_go
    ldr w0, [x20, #-80]
    call css_get_ext
    cbz x8, lay_layout_grid.g_ra_go
    ldr w3, [x8, #4]    // mov ecx, [rax + CE_HEIGHT]
    cmp w3, #0
    b.gt lay_layout_grid.g_ra_ch
    ldr w3, [x8, #92]    // mov ecx, [rax + CE_MIN_H]
    cmp w3, #0
    b.le lay_layout_grid.g_ra_go
lay_layout_grid.g_ra_ch:
    sub x16, x20, #760
    ldr x4, [x16]
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.eq lay_layout_grid.g_ra_cmp
    ldr w15, [x4, #84]    // sub ecx, [r8 + NODE_STYLE_P_TOP]
    sub w3, w3, w15
    ldr w15, [x4, #88]    // sub ecx, [r8 + NODE_STYLE_P_BOT]
    sub w3, w3, w15
    ldr w15, [x8, #108]    // sub ecx, [rax + CE_BT_W]
    sub w3, w3, w15
    ldr w15, [x8, #116]    // sub ecx, [rax + CE_BB_W]
    sub w3, w3, w15
lay_layout_grid.g_ra_cmp:
    ldr w15, [x20, #-68]
    cmp w3, w15
    b.le lay_layout_grid.g_ra_go
    str w3, [x20, #-68]
lay_layout_grid.g_ra_go:
    mov w23, #0
lay_layout_grid.g_ra_loop:
    sub x16, x20, #424
    ldr w15, [x16]
    cmp w23, w15
    b.ge lay_layout_grid.g_row_al_done
    sub x8, x20, #752
    ldr w2, [x20, #-68]
    ldr w15, [x8, x23, lsl #2]
    sub w2, w2, w15
    cmp w2, #0
    b.le lay_layout_grid.g_ra_next
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_CENTER
    ldr w14, [x16]
    cmp w14, #1
    b.ne lay_layout_grid.g_ra_sh
    lsr w2, w2, #1
lay_layout_grid.g_ra_sh:
    cmp w2, #0
    b.le lay_layout_grid.g_ra_next
    mov w5, w2
    mov w4, #0
    sub x8, x20, #496
    ldr w0, [x8, x23, lsl #2]
    sub x8, x20, #560
    ldr w1, [x8, x23, lsl #2]
    sub x8, x20, #624
    ldr w2, [x8, x23, lsl #2]
    sub x8, x20, #688
    ldr w3, [x8, x23, lsl #2]
    call lay_shift_range
lay_layout_grid.g_ra_next:
    add w23, w23, #1
    b lay_layout_grid.g_ra_loop
lay_layout_grid.g_row_al_done:
    sub x16, x20, #424
    str wzr, [x16]
// Completed row!
    ldr w8, [x20, #-64]
    ldr w15, [x20, #-68]
    add w8, w8, w15
    add w2, w21, #1
    ldr w15, [x20, #-48]
    cmp w2, w15
    b.ge lay_layout_grid.g_row_end_nogap
    ldr w15, [x20, #-76]    // + row_gap before next row
    add w8, w8, w15
lay_layout_grid.g_row_end_nogap:
    str w8, [x20, #-64]
    str wzr, [x20, #-68]
    mov w24, #0
lay_layout_grid.g_store_col:
    str w24, [x20, #-72]
    add w21, w21, #1
    b lay_layout_grid.gitem_loop

lay_layout_grid.g_finish_last_row:
    ldr w14, [x20, #-72]
    cbz w14, lay_layout_grid.g_flr_y
// Apply align-items on partial final row!
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_CENTER
    ldr w14, [x16]
    cmp w14, #1
    b.eq lay_layout_grid.g_flr_al
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_END
    ldr w14, [x16]
    cmp w14, #2
    b.ne lay_layout_grid.g_flr_y
lay_layout_grid.g_flr_al:
    ldr w8, [x20, #-64]
    sub x16, x20, #428
    ldr w15, [x16]
    cmp w8, w15
    b.ne lay_layout_grid.g_flr_go
    ldr w0, [x20, #-80]
    call css_get_ext
    cbz x8, lay_layout_grid.g_flr_go
    ldr w3, [x8, #4]    // mov ecx, [rax + CE_HEIGHT]
    cmp w3, #0
    b.gt lay_layout_grid.g_flr_ch
    ldr w3, [x8, #92]    // mov ecx, [rax + CE_MIN_H]
    cmp w3, #0
    b.le lay_layout_grid.g_flr_go
lay_layout_grid.g_flr_ch:
    sub x16, x20, #760
    ldr x4, [x16]
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.eq lay_layout_grid.g_flr_cmp
    ldr w15, [x4, #84]    // sub ecx, [r8 + NODE_STYLE_P_TOP]
    sub w3, w3, w15
    ldr w15, [x4, #88]    // sub ecx, [r8 + NODE_STYLE_P_BOT]
    sub w3, w3, w15
    ldr w15, [x8, #108]    // sub ecx, [rax + CE_BT_W]
    sub w3, w3, w15
    ldr w15, [x8, #116]    // sub ecx, [rax + CE_BB_W]
    sub w3, w3, w15
lay_layout_grid.g_flr_cmp:
    ldr w15, [x20, #-68]
    cmp w3, w15
    b.le lay_layout_grid.g_flr_go
    str w3, [x20, #-68]
lay_layout_grid.g_flr_go:
    mov w23, #0
lay_layout_grid.g_flr_loop:
    sub x16, x20, #424
    ldr w15, [x16]
    cmp w23, w15
    b.ge lay_layout_grid.g_flr_y
    sub x8, x20, #752
    ldr w2, [x20, #-68]
    ldr w15, [x8, x23, lsl #2]
    sub w2, w2, w15
    cmp w2, #0
    b.le lay_layout_grid.g_flr_next
    sub x16, x20, #420    // cmp dword [rbp - 420], FLEX_ALIGN_CENTER
    ldr w14, [x16]
    cmp w14, #1
    b.ne lay_layout_grid.g_flr_sh
    lsr w2, w2, #1
lay_layout_grid.g_flr_sh:
    cmp w2, #0
    b.le lay_layout_grid.g_flr_next
    mov w5, w2
    mov w4, #0
    sub x8, x20, #496
    ldr w0, [x8, x23, lsl #2]
    sub x8, x20, #560
    ldr w1, [x8, x23, lsl #2]
    sub x8, x20, #624
    ldr w2, [x8, x23, lsl #2]
    sub x8, x20, #688
    ldr w3, [x8, x23, lsl #2]
    call lay_shift_range
lay_layout_grid.g_flr_next:
    add w23, w23, #1
    b lay_layout_grid.g_flr_loop
lay_layout_grid.g_flr_y:
    ldr w8, [x20, #-64]
    ldr w14, [x20, #-72]
    cbz w14, lay_layout_grid.g_set_cur_y
    ldr w15, [x20, #-68]
    add w8, w8, w15
lay_layout_grid.g_set_cur_y:
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax

lay_layout_grid.g_walk_abs:
    mov w21, #0
lay_layout_grid.g_abs_loop:
    ldr w15, [x20, #-84]
    cmp w21, w15
    b.ge lay_layout_grid.restore
    sub x8, x20, #416
    ldr w0, [x8, x21, lsl #2]
    call lay_walk_node
    add w21, w21, #1
    b lay_layout_grid.g_abs_loop

lay_layout_grid.restore:
    ldr w8, [x20, #-52]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x20, #-56]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr w3, [x8, #24]    // mov ecx, [rax + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx
lay_layout_grid.done:
    add x28, x28, #800
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_load_data_uri_image(rbx=ctx, rdi=uri_ptr, esi=uri_len) -> eax=img_idx or -1
// Decodes data:image/png;base64,... or data:image/gif;base64,... via data_uri_decode +
// png_decode / gif_decode, caching into DOC_IMAGES_PTR (deduped by URI content).
// ============================================================================
lay_load_data_uri_image:
    cbz x0, lay_load_data_uri_image.fail_early
    cmp w1, #16
    b.lt lay_load_data_uri_image.fail_early
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #64    // [rsp+0]=tmp_buf, [rsp+8]=tmp_cap, [rsp+16]=pixels,
// [rsp+24]=w(d)/h(d), [rsp+32]=alloc_sz, [rsp+40]=slot_idx
    mov x21, x0    // uri_ptr
    sxtw x22, w1    // uri_len

// Verify "data:image/" prefix (CI)
    mov x0, x21
    adrp x1, str_data_img_pfx
    add x1, x1, :lo12:str_data_img_pfx
    mov w2, #11
    call str_casecmp
    cbnz x8, lay_load_data_uri_image.fail

// Check existing DOC_IMAGES_PTR cache for matching URI
    ldr x23, [x19, #8]    // mov r14, [rbx + LCTX_DOC]
    ldr x24, [x19, #40]    // mov r15, [rbx + LCTX_IMAGES]
    cbz x24, lay_load_data_uri_image.fail
    ldr w3, [x23, #80]    // mov ecx, [r14 + DOC_IMAGE_COUNT]
    mov w2, #0
lay_load_data_uri_image.cache_loop:
    cmp w2, w3
    b.hs lay_load_data_uri_image.cache_miss
    mov x13, #48    // imul rax, rdx, IMG_SIZE
    mul x8, x2, x13
    add x4, x24, x8
    // cmp dword [r8 + IMG_VALID], 0
    ldr w14, [x4, #36]
    cbz w14, lay_load_data_uri_image.cnext
    ldr w14, [x4, #32]    // cmp [r8 + IMG_SRC_LEN], r13d
    cmp w14, w22
    b.ne lay_load_data_uri_image.cnext
    stp x2, x3, [x28, #-16]!
    ldr x0, [x4, #24]    // mov rdi, [r8 + IMG_SRC_PTR]
    mov x1, x22
    mov x2, x21
    mov x3, x22
    call str_eq
    ldp x2, x3, [x28], #16
    cbnz w8, lay_load_data_uri_image.cache_hit
lay_load_data_uri_image.cnext:
    add w2, w2, #1
    b lay_load_data_uri_image.cache_loop

lay_load_data_uri_image.cache_hit:
    mov w8, w2
    b lay_load_data_uri_image.ret

lay_load_data_uri_image.cache_miss:
    ldr w15, [x23, #84]    // cmp ecx, [r14 + DOC_IMAGE_CAP]
    cmp w3, w15
    b.hs lay_load_data_uri_image.fail
    str w3, [x28, #40]    // new slot_idx

// Allocate temporary decode buffer
    add x8, x22, #4096
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #8]    // tmp_cap
    mov x0, x8
    call mem_alloc_pages
    cbz x8, lay_load_data_uri_image.fail
    str x8, [x28]    // tmp_buf

// Decode data: URI (percent-decode + base64 decode)
    mov x0, x21
    mov x1, x22
    mov x2, x8
    ldr x3, [x28, #8]
    call data_uri_decode
    cmp x8, #8
    b.lt lay_load_data_uri_image.fail_free
    mov x4, x8    // raw_len
    ldr x5, [x28]    // raw_ptr

// Check PNG signature: 89 50 4E 47
    ldr w14, [x5]
    movz w13, #0x5089
    movk w13, #0x474e, lsl #16
    cmp w14, w13
    b.eq lay_load_data_uri_image.try_png
// Check GIF signature: 'GIF8'
    ldr w14, [x5]
    movz w13, #0x4947
    movk w13, #0x3846, lsl #16
    cmp w14, w13
    b.eq lay_load_data_uri_image.try_gif
// Check SVG XML data URI (data:image/svg+xml,... -> "<svg" or "<?xml")
    mov w3, #0
lay_load_data_uri_image.svg_ws:
    cmp x3, x4
    b.hs lay_load_data_uri_image.fail_free
    ldrb w14, [x5, x3]
    cmp w14, #32
    b.hi lay_load_data_uri_image.svg_chk_lt
    add x3, x3, #1
    b lay_load_data_uri_image.svg_ws
lay_load_data_uri_image.svg_chk_lt:
    ldrb w14, [x5, x3]
    cmp w14, #60
    b.ne lay_load_data_uri_image.fail_free
    add x8, x3, #4
    cmp x8, x4
    b.hi lay_load_data_uri_image.fail_free
    add x16, x5, x3
    ldrb w8, [x16, #1]
    orr w14, w8, #0x20
    bfi x8, x14, #0, #8
    and w14, w8, #0xff
    cmp w14, #115
    b.eq lay_load_data_uri_image.try_svg
    add x16, x5, x3
    ldrb w14, [x16, #1]
    cmp w14, #63
    b.eq lay_load_data_uri_image.try_svg
    b lay_load_data_uri_image.fail_free

lay_load_data_uri_image.try_svg:
    ldr w3, [x28, #40]    // slot_idx
    mov x13, #48    // imul rax, rcx, IMG_SIZE
    mul x8, x3, x13
    add x2, x24, x8    // ImageAsset*
    str x2, [x28, #-8]!
    mov x0, x5
    mov x1, x4
    mov w3, #0    // req_w = 0 (use viewBox)
    mov w4, #0    // req_h = 0
    call svg_decode_xml
    ldr x4, [x28], #8    // ImageAsset*
    stp x4, x8, [x28, #-16]!
    ldr x0, [x28, #16]
    ldr x1, [x28, #24]
    call mem_free_pages
    ldp x4, x8, [x28], #16
    cmp x8, #0
    b.mi lay_load_data_uri_image.fail
    str x21, [x4, #24]    // mov [r8 + IMG_SRC_PTR], r12
    str w22, [x4, #32]    // mov [r8 + IMG_SRC_LEN], r13d
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]
    ldr w8, [x28, #40]
    ldr w14, [x23, #80]    // inc dword [r14 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x23, #80]
    b lay_load_data_uri_image.ret

lay_load_data_uri_image.try_png:
    str x5, [x28, #48]    // save raw_ptr
    str x4, [x28, #56]    // save raw_len
    mov x0, x5
    mov x1, x4
    add x2, x28, #16    // &pixels
    add x3, x28, #24    // &w
    add x4, x28, #28    // &h
    add x5, x28, #32    // &alloc_sz
    call png_decode
    cmp x8, #0
    b.pl lay_load_data_uri_image.png_post_trns
// Fallback: standard RFC 2083 Adam7 interlaced PNG (interlace == 1)!
    ldr x0, [x28, #48]
    ldr x1, [x28, #56]
    add x2, x28, #16
    add x3, x28, #24
    add x4, x28, #28
    add x5, x28, #32
    call lay_png_decode_adam7
    cmp x8, #0
    b.mi lay_load_data_uri_image.fail_free
    b lay_load_data_uri_image.png_commit

lay_load_data_uri_image.png_post_trns:
// Standard RFC 2083 RGB tRNS color-key transparency (color_type == 2 + 6-byte tRNS chunk)
    ldr x0, [x28, #48]
    ldr x1, [x28, #56]
    ldr x2, [x28, #16]    // pixels
    ldr w3, [x28, #24]    // w
    ldr w4, [x28, #28]    // h
    call lay_png_apply_rgb_trns

lay_load_data_uri_image.png_commit:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call mem_free_pages

    ldr w3, [x28, #40]    // slot_idx
    mov x13, #48    // imul rax, rcx, IMG_SIZE
    mul x8, x3, x13
    add x4, x24, x8
    ldr x8, [x28, #16]
    str x8, [x4]    // mov [r8 + IMG_PIXELS], rax
    ldr x8, [x28, #32]
    str x8, [x4, #8]    // mov [r8 + IMG_ALLOC_SIZE], rax
    ldr w8, [x28, #24]
    str w8, [x4, #16]    // mov [r8 + IMG_WIDTH], eax
    ldr w8, [x28, #28]
    str w8, [x4, #20]    // mov [r8 + IMG_HEIGHT], eax
    str x21, [x4, #24]    // mov [r8 + IMG_SRC_PTR], r12
    str w22, [x4, #32]    // mov [r8 + IMG_SRC_LEN], r13d
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]
    ldr w14, [x23, #80]    // inc dword [r14 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x23, #80]
    mov w8, w3
    b lay_load_data_uri_image.ret

lay_load_data_uri_image.try_gif:
    ldr w3, [x28, #40]    // slot_idx
    mov x13, #48    // imul rax, rcx, IMG_SIZE
    mul x8, x3, x13
    add x2, x24, x8    // ImageAsset*
    str x2, [x28, #-8]!
    mov x0, x5
    mov x1, x4
// rdx = ImageAsset*, ecx = slot_idx
    call gif_decode
    ldr x4, [x28], #8    // ImageAsset*
    stp x4, x8, [x28, #-16]!
    ldr x0, [x28, #16]
    ldr x1, [x28, #24]
    call mem_free_pages
    ldp x4, x8, [x28], #16
    cmp x8, #0
    b.mi lay_load_data_uri_image.fail
    str x21, [x4, #24]    // mov [r8 + IMG_SRC_PTR], r12
    str w22, [x4, #32]    // mov [r8 + IMG_SRC_LEN], r13d
    mov w14, #1    // mov dword [r8 + IMG_VALID], 1
    str w14, [x4, #36]
    ldr w8, [x28, #40]
    ldr w14, [x23, #80]    // inc dword [r14 + DOC_IMAGE_COUNT]
    add w14, w14, #1
    str w14, [x23, #80]
    b lay_load_data_uri_image.ret

lay_load_data_uri_image.fail_free:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    call mem_free_pages
lay_load_data_uri_image.fail:
    mov w8, #-1
lay_load_data_uri_image.ret:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return
lay_load_data_uri_image.fail_early:
    mov w8, #-1
    return

// ============================================================================
// Internal helper: lay_png_apply_rgb_trns(rdi=png, rsi=len, rdx=pixels, ecx=w, r8d=h)
// Applies RFC 2083 color_type=2 RGB tRNS color-key transparency (6-byte R16,G16,B16).
// Sets BGRA pixel alpha to 0 where (R, G, B) matches the tRNS transparent key!
// ============================================================================
lay_png_apply_rgb_trns:
    cmp x1, #45
    b.lo lay_png_apply_rgb_trns.done
// Only applies to 8-bit RGB (IHDR bit_depth=8 at +24, color_type=2 at +25)
    ldrb w14, [x0, #24]
    cmp w14, #8
    b.ne lay_png_apply_rgb_trns.done
    ldrb w14, [x0, #25]
    cmp w14, #2
    b.ne lay_png_apply_rgb_trns.done
// Scan PNG chunks for 'tRNS' of length 6
    mov w5, #8
lay_png_apply_rgb_trns.scan:
    add x8, x5, #12
    cmp x8, x1
    b.hi lay_png_apply_rgb_trns.done
    ldr w9, [x0, x5]
    rev w9, w9    // chunk_len
    add x16, x0, x5    // chunk_type
    ldr w10, [x16, #4]
    add x8, x5, #12
    add x8, x8, x9
    cmp x8, x1
    b.hi lay_png_apply_rgb_trns.done
    movz w13, #0x5274
    movk w13, #0x534e, lsl #16
    cmp w10, w13
    b.ne lay_png_apply_rgb_trns.next
    cmp w9, #6
    b.ne lay_png_apply_rgb_trns.done
// Transparent RGB (low byte of each u16 BE: R=[+9], G=[+11], B=[+13])
    add x16, x0, x5    // R
    ldrb w8, [x16, #9]
    lsl w8, w8, #16
    add x16, x0, x5    // G
    ldrb w9, [x16, #11]
    lsl w9, w9, #8
    orr w8, w8, w9
    add x16, x0, x5    // B
    ldrb w9, [x16, #13]
    orr w8, w8, w9
    orr w8, w8, #0xff000000    // target opaque BGRA pixel
    mul x3, x4, x3    // total pixels
    mov w5, #0
lay_png_apply_rgb_trns.px_loop:
    cmp x5, x3
    b.hs lay_png_apply_rgb_trns.done
    ldr w14, [x2, x5, lsl #2]
    cmp w14, w8
    b.ne lay_png_apply_rgb_trns.px_next
    str wzr, [x2, x5, lsl #2]    // fully transparent!
lay_png_apply_rgb_trns.px_next:
    add x5, x5, #1
    b lay_png_apply_rgb_trns.px_loop
lay_png_apply_rgb_trns.next:
    add x5, x5, #12
    add x5, x5, x9
    b lay_png_apply_rgb_trns.scan
lay_png_apply_rgb_trns.done:
    return

// ============================================================================
// Internal helper: lay_paeth(edi=a, esi=b, edx=c) -> eax
// ============================================================================
lay_paeth:
    mov w8, w0
    add w8, w8, w1
    sub w8, w8, w2    // p = a + b - c
    mov w4, w8
    subs w4, w4, w0
    b.pl lay_paeth.pa_ok
    neg w4, w4    // pa = |p - a|
lay_paeth.pa_ok:
    mov w5, w8
    subs w5, w5, w1
    b.pl lay_paeth.pb_ok
    neg w5, w5    // pb = |p - b|
lay_paeth.pb_ok:
    mov w9, w8
    subs w9, w9, w2
    b.pl lay_paeth.pc_ok
    neg w9, w9    // pc = |p - c|
lay_paeth.pc_ok:
    cmp w4, w5
    b.gt lay_paeth.chk_bc
    cmp w4, w9
    b.gt lay_paeth.ret_c
    mov w8, w0
    return
lay_paeth.chk_bc:
    cmp w5, w9
    b.gt lay_paeth.ret_c
    mov w8, w1
    return
lay_paeth.ret_c:
    mov w8, w2
    return

// ============================================================================
// Internal helper: lay_png_decode_adam7(rdi=png, rsi=len, rdx=out_px, rcx=out_w,
//                                       r8=out_h, r9=out_alloc) -> rax (0 ok, -1 err)
// Standard RFC 2083 7-pass Adam7 interlaced PNG decoder (8-bit RGB/RGBA/Gray/GrayA).
// ============================================================================
lay_png_decode_adam7:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #168    // 6 pushes + ret + 168 = 224 (16-byte aligned!)

// Locals:
// [rsp+0]   = png, [rsp+8] = len
// [rsp+16]  = out_px, [rsp+24] = out_w, [rsp+32] = out_h, [rsp+40] = out_alloc
// [rsp+48]  = width, [rsp+52] = height, [rsp+56] = color_type, [rsp+60] = bpp
// [rsp+64]  = idat_buf, [rsp+72] = idat_len, [rsp+80] = idat_cap
// [rsp+88]  = raw_buf, [rsp+96] = raw_cap, [rsp+104] = raw_len
// [rsp+112] = out_buf, [rsp+120] = out_cap
// [rsp+128] = pass (0..6), [rsp+132] = pw, [rsp+136] = ph
// [rsp+140] = stride, [rsp+144] = raw_pos, [rsp+152] = prev_row_ptr
    str x0, [x28]
    str x1, [x28, #8]
    str x2, [x28, #16]
    str x3, [x28, #24]
    str x4, [x28, #32]
    str x5, [x28, #40]
    str xzr, [x28, #64]
    str xzr, [x28, #88]
    str xzr, [x28, #112]

    cmp x1, #33
    b.lo lay_png_decode_adam7.fail
    ldr w14, [x0]
    movz w13, #0x5089
    movk w13, #0x474e, lsl #16
    cmp w14, w13
    b.ne lay_png_decode_adam7.fail
    ldr w14, [x0, #12]
    movz w13, #0x4849
    movk w13, #0x5244, lsl #16
    cmp w14, w13
    b.ne lay_png_decode_adam7.fail
// Require bit_depth == 8 and interlace == 1
    ldrb w14, [x0, #24]
    cmp w14, #8
    b.ne lay_png_decode_adam7.fail
    ldrb w14, [x0, #28]
    cmp w14, #1
    b.ne lay_png_decode_adam7.fail
    ldr w8, [x0, #16]
    rev w8, w8    // width
    ldr w3, [x0, #20]
    rev w3, w3    // height
    cmp w8, #0
    b.le lay_png_decode_adam7.fail
    cmp w8, #2048
    b.hi lay_png_decode_adam7.fail
    cmp w3, #0
    b.le lay_png_decode_adam7.fail
    cmp w3, #2048
    b.hi lay_png_decode_adam7.fail
    str w8, [x28, #48]
    str w3, [x28, #52]
    ldrb w2, [x0, #25]    // color_type
    str w2, [x28, #56]
    cmp w2, #6
    b.eq lay_png_decode_adam7.bpp4
    cmp w2, #2
    b.eq lay_png_decode_adam7.bpp3
    cmp w2, #4
    b.eq lay_png_decode_adam7.bpp2
    cbz w2, lay_png_decode_adam7.bpp1
    b lay_png_decode_adam7.fail
lay_png_decode_adam7.bpp4:
    mov w14, #4
    str w14, [x28, #60]
    b lay_png_decode_adam7.collect_idat
lay_png_decode_adam7.bpp3:
    mov w14, #3
    str w14, [x28, #60]
    b lay_png_decode_adam7.collect_idat
lay_png_decode_adam7.bpp2:
    mov w14, #2
    str w14, [x28, #60]
    b lay_png_decode_adam7.collect_idat
lay_png_decode_adam7.bpp1:
    mov w14, #1
    str w14, [x28, #60]

lay_png_decode_adam7.collect_idat:
// Allocate idat_buf = page-aligned len
    ldr x8, [x28, #8]
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #80]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, lay_png_decode_adam7.fail
    str x8, [x28, #64]
    str xzr, [x28, #72]

    ldr x21, [x28]
    ldr x22, [x28, #8]
    mov w23, #8
lay_png_decode_adam7.cloop:
    add x8, x23, #12
    cmp x8, x22
    b.hi lay_png_decode_adam7.do_inflate
    ldr w24, [x21, x23]
    rev w24, w24    // chunk_len
    add x16, x21, x23    // chunk_type
    ldr w8, [x16, #4]
    add x3, x23, #12
    add x3, x3, x24
    cmp x3, x22
    b.hi lay_png_decode_adam7.do_inflate
    movz w13, #0x4449
    movk w13, #0x5441, lsl #16
    cmp w8, w13
    b.ne lay_png_decode_adam7.cnext
    ldr x8, [x28, #72]
    add x3, x8, x24
    ldr x15, [x28, #80]
    cmp x3, x15
    b.hi lay_png_decode_adam7.fail
    ldr x0, [x28, #64]
    add x0, x0, x8
    add x1, x21, x23
    add x1, x1, #8
    mov x2, x24
    call mem_copy
    ldr x14, [x28, #72]
    add x14, x14, x24
    str x14, [x28, #72]
lay_png_decode_adam7.cnext:
    add x23, x23, #12
    add x23, x23, x24
    b lay_png_decode_adam7.cloop

lay_png_decode_adam7.do_inflate:
    ldr x14, [x28, #72]
    cmp x14, #2
    b.lo lay_png_decode_adam7.fail
// Allocate raw_buf (upper bound: (w*bpp + 8) * (h + 16))
    ldr w8, [x28, #48]
    ldr w14, [x28, #60]
    mul w8, w14, w8
    add w8, w8, #8
    ldr w3, [x28, #52]
    add w3, w3, #16
    mul x8, x3, x8
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #96]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, lay_png_decode_adam7.fail
    str x8, [x28, #88]

    ldr x0, [x28, #64]
    ldr x1, [x28, #72]
    ldr x2, [x28, #88]
    ldr x3, [x28, #96]
    add x4, x28, #104    // &raw_len
    call inflate_zlib
    cmp x8, #0
    b.mi lay_png_decode_adam7.fail

// Allocate output BGRA buffer
    ldr w8, [x28, #48]
    ldr w3, [x28, #52]
    mul x8, x3, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #120]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, lay_png_decode_adam7.fail
    str x8, [x28, #112]

// 7-pass Adam7 unfilter + scatter
    str xzr, [x28, #144]    // raw_pos = 0
    str wzr, [x28, #128]    // pass = 0

lay_png_decode_adam7.pass_loop:
    ldr w8, [x28, #128]
    cmp w8, #7
    b.hs lay_png_decode_adam7.success
    adrp x4, adam7_x0
    add x4, x4, :lo12:adam7_x0
    ldr w3, [x4, x8, lsl #2]    // x0
    adrp x4, adam7_dx
    add x4, x4, :lo12:adam7_dx
    ldr w2, [x4, x8, lsl #2]    // dx
    ldr w1, [x28, #48]    // w
    subs w1, w1, w3
    b.le lay_png_decode_adam7.next_pass
    add w1, w1, w2
    sub w1, w1, #1
    str x8, [x28, #-8]!
    mov w8, w1
    mov w2, #0
    adrp x4, adam7_dx
    add x4, x4, :lo12:adam7_dx
    ldr w5, [x28]
    ldr w15, [x4, x5, lsl #2]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x28, #140]    // pw
    ldr x8, [x28], #8
    ldr w14, [x28, #132]
    cmp w14, #0
    b.le lay_png_decode_adam7.next_pass

    adrp x4, adam7_y0
    add x4, x4, :lo12:adam7_y0
    ldr w3, [x4, x8, lsl #2]    // y0
    adrp x4, adam7_dy
    add x4, x4, :lo12:adam7_dy
    ldr w2, [x4, x8, lsl #2]    // dy
    ldr w1, [x28, #52]    // h
    subs w1, w1, w3
    b.le lay_png_decode_adam7.next_pass
    add w1, w1, w2
    sub w1, w1, #1
    str x8, [x28, #-8]!
    mov w8, w1
    mov w2, #0
    adrp x4, adam7_dy
    add x4, x4, :lo12:adam7_dy
    ldr w5, [x28]
    ldr w15, [x4, x5, lsl #2]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w8, [x28, #144]    // ph
    ldr x8, [x28], #8
    ldr w14, [x28, #136]
    cmp w14, #0
    b.le lay_png_decode_adam7.next_pass

    ldr w8, [x28, #132]    // pw
    ldr w14, [x28, #60]    // * bpp
    mul w8, w14, w8
    str w8, [x28, #140]    // stride
    str xzr, [x28, #152]    // prev_row = NULL

    mov w21, #0    // py = 0..ph-1
lay_png_decode_adam7.row_loop:
    ldr w15, [x28, #136]
    cmp w21, w15
    b.ge lay_png_decode_adam7.next_pass
    ldr x22, [x28, #144]    // raw_pos
    ldr w8, [x28, #140]    // stride
    add x3, x22, x8
    add x3, x3, #1
    ldr x15, [x28, #104]
    cmp x3, x15
    b.hi lay_png_decode_adam7.fail
    ldr x23, [x28, #88]
    add x23, x23, x22    // &raw_buf[raw_pos]
    ldrb w24, [x23]    // filter_type (0..4)
    add x23, x23, #1    // cur_row bytes (in-place unfilter!)
    str x3, [x28, #144]    // advance raw_pos

// Unfilter cur_row[0..stride-1] in place!
    mov w19, #0    // i = 0
    ldr w10, [x28, #60]    // bpp
lay_png_decode_adam7.uf_loop:
    ldr w15, [x28, #140]
    cmp w19, w15
    b.ge lay_png_decode_adam7.scatter_row
    ldrb w8, [x23, x19]
    cbz w24, lay_png_decode_adam7.uf_next
// a = (i >= bpp) ? cur[i-bpp] : 0
    mov w0, #0
    cmp w19, w10
    b.lt lay_png_decode_adam7.uf_b
    mov w3, w19
    sub w3, w3, w10
    ldrb w0, [x23, x3]
lay_png_decode_adam7.uf_b:
// b = prev_row ? prev[i] : 0
    mov w1, #0
    ldr x2, [x28, #152]
    cbz x2, lay_png_decode_adam7.uf_c
    ldrb w1, [x2, x19]
lay_png_decode_adam7.uf_c:
// c = (prev_row && i >= bpp) ? prev[i-bpp] : 0
    mov w2, #0
    ldr x14, [x28, #152]
    cbz x14, lay_png_decode_adam7.uf_apply
    cmp w19, w10
    b.lt lay_png_decode_adam7.uf_apply
    ldr x3, [x28, #152]
    mov w4, w19
    sub w4, w4, w10
    ldrb w2, [x3, x4]
lay_png_decode_adam7.uf_apply:
    cmp w24, #1
    b.eq lay_png_decode_adam7.uf_sub
    cmp w24, #2
    b.eq lay_png_decode_adam7.uf_up
    cmp w24, #3
    b.eq lay_png_decode_adam7.uf_avg
// Paeth (4)
    str x8, [x28, #-8]!
    call lay_paeth
    ldr x3, [x28], #8
    add w14, w8, w3
    bfi x8, x14, #0, #8
    strb w8, [x23, x19]
    b lay_png_decode_adam7.uf_next
lay_png_decode_adam7.uf_sub:
    add w14, w8, w0
    bfi x8, x14, #0, #8
    strb w8, [x23, x19]
    b lay_png_decode_adam7.uf_next
lay_png_decode_adam7.uf_up:
    add w14, w8, w1
    bfi x8, x14, #0, #8
    strb w8, [x23, x19]
    b lay_png_decode_adam7.uf_next
lay_png_decode_adam7.uf_avg:
    add w0, w0, w1
    lsr w0, w0, #1
    add w14, w8, w0
    bfi x8, x14, #0, #8
    strb w8, [x23, x19]
lay_png_decode_adam7.uf_next:
    add w19, w19, #1
    b lay_png_decode_adam7.uf_loop

lay_png_decode_adam7.scatter_row:
// Destination y = y0[pass] + py * dy[pass]
    ldr w2, [x28, #48]
    ldr w8, [x28, #128]
    adrp x4, adam7_dy
    add x4, x4, :lo12:adam7_dy
    ldr w3, [x4, x8, lsl #2]
    mul w3, w21, w3
    adrp x4, adam7_y0
    add x4, x4, :lo12:adam7_y0
    ldr w15, [x4, x8, lsl #2]
    add w3, w3, w15
    mul x3, x2, x3
    lsl x3, x3, #2
    ldr x15, [x28, #112]    // dst_row = out_buf + dst_y * w * 4
    add x3, x3, x15

    ldr w8, [x28, #128]
    adrp x4, adam7_x0
    add x4, x4, :lo12:adam7_x0
    ldr w5, [x4, x8, lsl #2]    // dst_x = x0[pass]
    adrp x4, adam7_dx
    add x4, x4, :lo12:adam7_dx
    ldr w9, [x4, x8, lsl #2]    // step_x = dx[pass]
    ldr w10, [x28, #60]    // bpp
    mov w19, #0    // px = 0..pw-1
    mov x1, x23    // src pixel ptr
lay_png_decode_adam7.sc_loop:
    ldr w15, [x28, #132]
    cmp w19, w15
    b.ge lay_png_decode_adam7.row_done
    ldr w8, [x28, #56]    // color_type
    cmp w8, #6
    b.eq lay_png_decode_adam7.sc_rgba
    cmp w8, #2
    b.eq lay_png_decode_adam7.sc_rgb
    cmp w8, #4
    b.eq lay_png_decode_adam7.sc_ga
// Gray (0)
    ldrb w2, [x1]
    mov w8, w2
    lsl w8, w8, #16
    mov w4, w2
    lsl w4, w4, #8
    orr w8, w8, w4
    orr w8, w8, w2
    orr w8, w8, #0xff000000
    b lay_png_decode_adam7.sc_put
lay_png_decode_adam7.sc_ga:
    ldrb w2, [x1]
    ldrb w4, [x1, #1]
    lsl w4, w4, #24
    mov w8, w2
    lsl w8, w8, #16
    orr w8, w8, w4
    mov w4, w2
    lsl w4, w4, #8
    orr w8, w8, w4
    orr w8, w8, w2
    b lay_png_decode_adam7.sc_put
lay_png_decode_adam7.sc_rgb:
    ldrb w8, [x1]    // R
    lsl w8, w8, #16
    ldrb w2, [x1, #1]    // G
    lsl w2, w2, #8
    orr w8, w8, w2
    ldrb w2, [x1, #2]    // B
    orr w8, w8, w2
    orr w8, w8, #0xff000000
    b lay_png_decode_adam7.sc_put
lay_png_decode_adam7.sc_rgba:
    ldrb w8, [x1]    // R
    lsl w8, w8, #16
    ldrb w2, [x1, #1]    // G
    lsl w2, w2, #8
    orr w8, w8, w2
    ldrb w2, [x1, #2]    // B
    orr w8, w8, w2
    ldrb w2, [x1, #3]    // A
    lsl w2, w2, #24
    orr w8, w8, w2
lay_png_decode_adam7.sc_put:
    sxtw x2, w5
    str w8, [x3, x2, lsl #2]
    add w5, w5, w9
    add x1, x1, x10
    add w19, w19, #1
    b lay_png_decode_adam7.sc_loop

lay_png_decode_adam7.row_done:
    str x23, [x28, #152]    // prev_row = cur_row
    add w21, w21, #1
    b lay_png_decode_adam7.row_loop

lay_png_decode_adam7.next_pass:
    ldr w14, [x28, #128]
    add w14, w14, #1
    str w14, [x28, #128]
    b lay_png_decode_adam7.pass_loop

lay_png_decode_adam7.success:
// Free scratch idat + raw buffers, return out_buf
    ldr x0, [x28, #64]
    ldr x1, [x28, #80]
    call mem_free_pages
    ldr x0, [x28, #88]
    ldr x1, [x28, #96]
    call mem_free_pages
    ldr x2, [x28, #16]
    ldr x8, [x28, #112]
    str x8, [x2]
    ldr x3, [x28, #24]
    ldr w8, [x28, #48]
    str w8, [x3]
    ldr x4, [x28, #32]
    ldr w8, [x28, #52]
    str w8, [x4]
    ldr x5, [x28, #40]
    ldr x8, [x28, #120]
    str x8, [x5]
    mov w8, #0
    b lay_png_decode_adam7.ret

lay_png_decode_adam7.fail:
    ldr x0, [x28, #64]
    cbz x0, lay_png_decode_adam7.f1
    ldr x1, [x28, #80]
    call mem_free_pages
lay_png_decode_adam7.f1:
    ldr x0, [x28, #88]
    cbz x0, lay_png_decode_adam7.f2
    ldr x1, [x28, #96]
    call mem_free_pages
lay_png_decode_adam7.f2:
    ldr x0, [x28, #112]
    cbz x0, lay_png_decode_adam7.f3
    ldr x1, [x28, #120]
    call mem_free_pages
lay_png_decode_adam7.f3:
    mov x8, #-1
lay_png_decode_adam7.ret:
    add x28, x28, #168
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// Internal helper: lay_resolve_width(rdi=ext_ptr, esi=avail_w) -> eax = px (0 if auto)
// Resolves CSS width (px or negative pct*100), clamped by min-width & max-width.
// ============================================================================
lay_resolve_width:
    cbz x0, lay_resolve_width.auto
    ldr w8, [x0]    // mov eax, [rdi + CE_WIDTH]
    cmp w8, #0
    b.eq lay_resolve_width.chk_minmax_auto
    b.pl lay_resolve_width.have_w
// Negative: -(pct * 100) relative to avail_w
    neg w8, w8
    mul x8, x1, x8
    add x8, x8, #4096
    add x8, x8, #904
    mov w2, #0
    mov w3, #10000
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
lay_resolve_width.have_w:
// Clamp by max-width then min-width (min-width wins per CSS2.1 10.4)
    ldr w3, [x0, #88]    // mov ecx, [rdi + CE_MAX_W]
    cmp w3, #0
    b.le lay_resolve_width.chk_min
    cmp w8, w3
    b.le lay_resolve_width.chk_min
    mov w8, w3
lay_resolve_width.chk_min:
    ldr w3, [x0, #84]    // mov ecx, [rdi + CE_MIN_W]
    cmp w3, #0
    b.le lay_resolve_width.ret
    cmp w8, w3
    b.ge lay_resolve_width.ret
    mov w8, w3
lay_resolve_width.ret:
    return
lay_resolve_width.chk_minmax_auto:
// Even if width is auto, honor max-width if smaller than avail_w
    ldr w3, [x0, #88]    // mov ecx, [rdi + CE_MAX_W]
    cmp w3, #0
    b.le lay_resolve_width.auto
    cmp w3, w1
    b.ge lay_resolve_width.auto
    mov w8, w3
    b lay_resolve_width.chk_min
lay_resolve_width.auto:
    mov w8, #0
    return

// ============================================================================
// Internal helper: lay_emit_pseudo_box(rbx=ctx, rdi=pbox_ptr, esi=node_idx)
// Emits a CSS2.1 block ::before / ::after box with per-side border geometry
// (top/bottom/left/right borders + optional bg) at (left_x, cur_y), advancing cur_y.
// pbox_ptr layout: +0=bt_w, +4=br_w, +8=bb_w, +12=bl_w, +16=bt_c, +20=br_c,
//                  +24=bb_c, +28=bl_c, +32=bg_col, +36=h
// ============================================================================
lay_emit_pseudo_box:
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #24    // [rsp+0]=x0, [rsp+4]=y0, [rsp+8]=w, [rsp+12]=h, [rsp+16]=node_idx
    mov x21, x0
    str w1, [x28, #16]

    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x28]
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    sub w3, w3, w8
    str w3, [x28, #8]    // total_w
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w2, [x28, #4]    // y0

// total_h = bt_w + bb_w + h
    ldr w22, [x21]    // bt_w
    ldr w15, [x21, #8]    // + bb_w
    add w22, w22, w15
    ldr w15, [x21, #36]    // + h
    add w22, w22, w15
    str w22, [x28, #12]
    cmp w22, #0
    b.le lay_emit_pseudo_box.done

// Optional background fill
    ldr w8, [x21, #32]
    tst w8, #0xff000000
    b.eq lay_emit_pseudo_box.pb_top
    call lay_alloc_item
    cbz x8, lay_emit_pseudo_box.pb_top
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #4]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #8]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    ldr w3, [x28, #12]
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    ldr w3, [x21, #32]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    ldr w3, [x28, #16]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx

lay_emit_pseudo_box.pb_top:
// CSS2.1 mitered triangle borders when height == 0 and left/right borders meet top/bottom!
    ldr w14, [x21, #36]
    cbnz w14, lay_emit_pseudo_box.pb_rect_mode
    ldr w8, [x21]
    ldr w15, [x21, #8]
    orr w8, w8, w15
    cmp w8, #0
    b.eq lay_emit_pseudo_box.pb_rect_mode
    ldr w8, [x21, #12]
    ldr w15, [x21, #4]
    orr w8, w8, w15
    cmp w8, #0
    b.eq lay_emit_pseudo_box.pb_rect_mode
// Draw 1px scanline strips with 45-degree CSS2.1 border miter!
// [rsp+0]=x0, [rsp+4]=y0, [rsp+8]=total_w, [rsp+12]=total_h, [rsp+16]=node_idx
    mov w23, #0    // dy = 0 .. total_h - 1
lay_emit_pseudo_box.miter_row:
    ldr w15, [x28, #12]
    cmp w23, w15
    b.ge lay_emit_pseudo_box.pb_adv
// Compute inset = (bt_w > 0 ? dy : total_h - 1 - dy), clamped to [0 .. bl_w]
    mov w24, w23
    ldr w14, [x21]
    cmp w14, #0
    b.gt lay_emit_pseudo_box.m_got_in
    ldr w24, [x28, #12]
    sub w24, w24, #1
    sub w24, w24, w23
lay_emit_pseudo_box.m_got_in:
// Full row in left/right border color (yellow), then center mitered span in top/bottom color!
    ldr w3, [x21, #28]    // bl_col
    tst w3, #0xff000000
    b.eq lay_emit_pseudo_box.m_mid
    str x3, [x28, #-8]!
    call lay_alloc_item
    ldr x3, [x28], #8
    cbz x8, lay_emit_pseudo_box.m_mid
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w2, [x28]
    str w2, [x8, #4]    // mov [rax + LITEM_X], edx
    ldr w2, [x28, #4]
    add w2, w2, w23
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    ldr w2, [x28, #8]
    str w2, [x8, #12]    // mov [rax + LITEM_W], edx
    mov w14, #1    // mov dword [rax + LITEM_H], 1
    str w14, [x8, #16]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    ldr w2, [x28, #16]
    str w2, [x8, #48]    // mov [rax + LITEM_NODE_IDX], edx
lay_emit_pseudo_box.m_mid:
// Center span: x = x0 + inset, w = total_w - 2*inset, col = (bt_w > 0 ? bt_col : bb_col)
    ldr w3, [x21, #16]    // bt_col
    ldr w14, [x21]
    cmp w14, #0
    b.gt lay_emit_pseudo_box.m_col_ok
    ldr w3, [x21, #24]    // bb_col
lay_emit_pseudo_box.m_col_ok:
    tst w3, #0xff000000
    b.eq lay_emit_pseudo_box.m_next
    ldr w2, [x28, #8]
    sub w2, w2, w24
    sub w2, w2, w24    // mid_w
    cmp w2, #0
    b.le lay_emit_pseudo_box.m_next
    stp x2, x3, [x28, #-16]!
    call lay_alloc_item
    ldp x2, x3, [x28], #16
    cbz x8, lay_emit_pseudo_box.m_next
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x28]
    add w1, w1, w24
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    ldr w1, [x28, #4]
    add w1, w1, w23
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    str w2, [x8, #12]    // mov [rax + LITEM_W], edx
    mov w14, #1    // mov dword [rax + LITEM_H], 1
    str w14, [x8, #16]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    ldr w1, [x28, #16]
    str w1, [x8, #48]    // mov [rax + LITEM_NODE_IDX], esi
lay_emit_pseudo_box.m_next:
    add w23, w23, #1
    b lay_emit_pseudo_box.miter_row

lay_emit_pseudo_box.pb_rect_mode:
// Top border (if bt_w > 0 && opaque)
    ldr w23, [x21]
    cmp w23, #0
    b.le lay_emit_pseudo_box.pb_bot
    ldr w24, [x21, #16]
    tst w24, #0xff000000
    b.eq lay_emit_pseudo_box.pb_bot
    call lay_alloc_item
    cbz x8, lay_emit_pseudo_box.pb_bot
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #4]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #8]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str w23, [x8, #16]    // mov [rax + LITEM_H], r14d
    str w24, [x8, #24]    // mov [rax + LITEM_BG], r15d
    ldr w3, [x28, #16]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx

lay_emit_pseudo_box.pb_bot:
// Bottom border (if bb_w > 0 && opaque)
    ldr w23, [x21, #8]
    cmp w23, #0
    b.le lay_emit_pseudo_box.pb_left
    ldr w24, [x21, #24]
    tst w24, #0xff000000
    b.eq lay_emit_pseudo_box.pb_left
    call lay_alloc_item
    cbz x8, lay_emit_pseudo_box.pb_left
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #4]
    ldr w15, [x28, #12]
    add w3, w3, w15
    sub w3, w3, w23
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #8]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str w23, [x8, #16]    // mov [rax + LITEM_H], r14d
    str w24, [x8, #24]    // mov [rax + LITEM_BG], r15d
    ldr w3, [x28, #16]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx

lay_emit_pseudo_box.pb_left:
// Left border (if bl_w > 0 && opaque)
// For CSS2.1 mitered borders when height==0 and both left & top/bottom meet,
// draw side border over half of width so center top/bottom border triangle stays visible!
    ldr w23, [x21, #12]    // bl_w
    cmp w23, #0
    b.le lay_emit_pseudo_box.pb_right
    ldr w24, [x21, #28]
    tst w24, #0xff000000
    b.eq lay_emit_pseudo_box.pb_right
// If top or bottom border is also non-zero and box height==0, trim width to bl_w/2 for clean CSS triangle look
    ldr w14, [x21, #36]
    cbnz w14, lay_emit_pseudo_box.pbl_emit
    ldr w8, [x21]
    ldr w15, [x21, #8]
    orr w8, w8, w15
    cmp w8, #0
    b.eq lay_emit_pseudo_box.pbl_emit
    lsr w23, w23, #1
    cbnz w23, lay_emit_pseudo_box.pbl_emit
    mov w23, #1
lay_emit_pseudo_box.pbl_emit:
    call lay_alloc_item
    cbz x8, lay_emit_pseudo_box.pb_right
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #4]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    str w23, [x8, #12]    // mov [rax + LITEM_W], r14d
    ldr w3, [x28, #12]
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    str w24, [x8, #24]    // mov [rax + LITEM_BG], r15d
    ldr w3, [x28, #16]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx

lay_emit_pseudo_box.pb_right:
    ldr w23, [x21, #4]    // br_w
    cmp w23, #0
    b.le lay_emit_pseudo_box.pb_adv
    ldr w24, [x21, #20]
    tst w24, #0xff000000
    b.eq lay_emit_pseudo_box.pb_adv
    ldr w14, [x21, #36]
    cbnz w14, lay_emit_pseudo_box.pbr_emit
    ldr w8, [x21]
    ldr w15, [x21, #8]
    orr w8, w8, w15
    cmp w8, #0
    b.eq lay_emit_pseudo_box.pbr_emit
    lsr w23, w23, #1
    cbnz w23, lay_emit_pseudo_box.pbr_emit
    mov w23, #1
lay_emit_pseudo_box.pbr_emit:
    call lay_alloc_item
    cbz x8, lay_emit_pseudo_box.pb_adv
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28]
    ldr w15, [x28, #8]
    add w3, w3, w15
    sub w3, w3, w23
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #4]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    str w23, [x8, #12]    // mov [rax + LITEM_W], r14d
    ldr w3, [x28, #12]
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    str w24, [x8, #24]    // mov [rax + LITEM_BG], r15d
    ldr w3, [x28, #16]
    str w3, [x8, #48]    // mov [rax + LITEM_NODE_IDX], ecx

lay_emit_pseudo_box.pb_adv:
    ldr w8, [x28, #12]
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]

lay_emit_pseudo_box.done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// Internal helper: lay_clip_items(rbx=ctx, edi=istart, esi=iend, edx=cx0, ecx=cy0, r8d=cx1, r9d=cy1)
// General CSS overflow:hidden clipping over LayoutItems [istart..iend).
// Discards completely out-of-bounds items, clamps rectangles, and tags partial
// images/text with LFLAG_CLIPPED + LITEM_CLIP_Y0/Y1 for pixel-accurate painting.
// ============================================================================
lay_clip_items:
    stp x22, x21, [x28, #-16]!
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x10, [x9]    // mov r11, [r10 + LAY_ITEMS_PTR]
lay_clip_items.loop:
    cmp w0, w1
    b.ge lay_clip_items.done
    sxtw x8, w0
    lsl x8, x8, #6
    add x21, x10, x8    // LayoutItem*
    ldr w8, [x21]    // mov eax, [r12 + LITEM_KIND]
    cbz w8, lay_clip_items.next
    cmp w8, #13    // cmp eax, LKIND_CLIP_PUSH
    b.eq lay_clip_items.next
    cmp w8, #14    // cmp eax, LKIND_CLIP_POP
    b.eq lay_clip_items.next

// Check if completely outside [cx0..cx1) x [cy0..cy1)
    ldr w22, [x21, #4]    // mov r13d, [r12 + LITEM_X]
    cmp w22, w4
    b.ge lay_clip_items.discard
    ldr w15, [x21, #12]    // add r13d, [r12 + LITEM_W]
    add w22, w22, w15
    cmp w22, w2
    b.le lay_clip_items.discard
    ldr w22, [x21, #8]    // mov r13d, [r12 + LITEM_Y]
    cmp w22, w5
    b.ge lay_clip_items.discard
    ldr w15, [x21, #16]    // add r13d, [r12 + LITEM_H]
    add w22, w22, w15
    cmp w22, w3
    b.le lay_clip_items.discard

// For solid rectangles / bg images, clamp bounds directly!
    cmp w8, #1    // cmp eax, LKIND_RECT
    b.eq lay_clip_items.clamp_rect
    cmp w8, #9    // cmp eax, LKIND_BG_IMAGE
    b.eq lay_clip_items.clamp_rect
// For text / images / outlines, attach vertical clip bounds
    ldr w14, [x21, #44]    // or dword [r12 + LITEM_FLAGS], LFLAG_CLIPPED
    orr w14, w14, #0x400000
    str w14, [x21, #44]
    str w3, [x21, #52]    // mov [r12 + LITEM_CLIP_Y0], ecx
    str w5, [x21, #56]    // mov [r12 + LITEM_CLIP_Y1], r9d
    b lay_clip_items.next

lay_clip_items.clamp_rect:
// Clamp X to [edx..r8d]
    ldr w22, [x21, #4]    // mov r13d, [r12 + LITEM_X]
    mov w8, w22
    ldr w15, [x21, #12]    // add eax, [r12 + LITEM_W]
    add w8, w8, w15
    cmp w22, w2
    b.ge lay_clip_items.cx0_ok
    mov w22, w2
lay_clip_items.cx0_ok:
    cmp w8, w4
    b.le lay_clip_items.cx1_ok
    mov w8, w4
lay_clip_items.cx1_ok:
    subs w8, w8, w22
    b.le lay_clip_items.discard
    str w22, [x21, #4]    // mov [r12 + LITEM_X], r13d
    str w8, [x21, #12]    // mov [r12 + LITEM_W], eax
// Clamp Y to [ecx..r9d]
    ldr w22, [x21, #8]    // mov r13d, [r12 + LITEM_Y]
    mov w8, w22
    ldr w15, [x21, #16]    // add eax, [r12 + LITEM_H]
    add w8, w8, w15
    cmp w22, w3
    b.ge lay_clip_items.cy0_ok
    mov w22, w3
lay_clip_items.cy0_ok:
    cmp w8, w5
    b.le lay_clip_items.cy1_ok
    mov w8, w5
lay_clip_items.cy1_ok:
    subs w8, w8, w22
    b.le lay_clip_items.discard
    str w22, [x21, #8]    // mov [r12 + LITEM_Y], r13d
    str w8, [x21, #16]    // mov [r12 + LITEM_H], eax
    b lay_clip_items.next

lay_clip_items.discard:
    str wzr, [x21]    // mov dword [r12 + LITEM_KIND], 0
lay_clip_items.next:
    add w0, w0, #1
    b lay_clip_items.loop
lay_clip_items.done:
    ldp x22, x21, [x28], #16
    return

// ============================================================================
// Internal helper: lay_layout_css_table(rbx=ctx, rdi=node_ptr) -> eax = total_table_w
// General CSS2.1 display:table / table-row / table-cell horizontal layout!
// Works for ANY tag (e.g. <ul><li> with display:table / table-cell in Acid2!).
// Stretches all cells in a row to the row's maximum height.
// ============================================================================
lay_layout_css_table:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #320    // [rsp+0..127]=cell_nodes[32], [rsp+128..255]=cell_istarts[32],
// [rsp+256]=row_y, [rsp+260]=cur_cell_x, [rsp+264]=row_max_h,
// [rsp+268]=saved_lx, [rsp+272]=saved_rx, [rsp+276]=saved_list_type,
// [rsp+280]=cell_cnt, [rsp+284]=i, [rsp+288]=total_w
    mov x21, x0    // table/row node_ptr
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x28, #268]
    str w8, [x28, #260]    // cur_cell_x
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    str w8, [x28, #272]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #256]    // row_y
    ldr w8, [x19, #112]    // mov eax, [rbx + LCTX_LIST_TYPE]
    str w8, [x28, #276]
    str wzr, [x19, #112]    // mov dword [rbx + LCTX_LIST_TYPE], 0  ; suppress list bullets inside display:table!
    str wzr, [x28, #264]    // row_max_h = 0
    str wzr, [x28, #280]    // cell_cnt = 0

// Collect direct element children (up to 32)
    ldr w22, [x21, #12]    // mov r13d, [r12 + NODE_FIRST_CHILD]
lay_layout_css_table.collect:
    cmp w22, #0
    b.mi lay_layout_css_table.layout_cells
    sxtw x8, w22
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_layout_css_table.col_next
    // cmp byte [rax + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x8, #56]
    cbz w14, lay_layout_css_table.col_next
    ldr w3, [x28, #280]
    cmp w3, #32
    b.hs lay_layout_css_table.layout_cells
    str w22, [x28, x3, lsl #2]
    add w3, w3, #1
    str w3, [x28, #280]
lay_layout_css_table.col_next:
    sxtw x8, w22
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w22, [x8, #20]    // mov r13d, [rax + NODE_NEXT_SIBLING]
    b lay_layout_css_table.collect

lay_layout_css_table.layout_cells:
    ldr w23, [x28, #280]    // cell_cnt
    cbz w23, lay_layout_css_table.done
    str wzr, [x28, #284]    // i = 0
lay_layout_css_table.cloop:
    ldr w24, [x28, #284]
    cmp w24, w23
    b.ge lay_layout_css_table.stretch_cells
    ldr w22, [x28, x24, lsl #2]    // child node_idx

// Check if child is DISPLAY_TABLE_ROW -> recurse cleanly!
    sxtw x8, w22
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldrb w14, [x8, #56]    // cmp byte [rax + NODE_STYLE_DISPLAY], DISPLAY_TABLE_ROW
    cmp w14, #7
    b.ne lay_layout_css_table.is_cell
    ldr w8, [x28, #268]
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    ldr w8, [x28, #272]
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    ldr w8, [x28, #256]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    mov x0, x8
    sxtw x8, w22
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    mov x0, x8
    call lay_layout_css_table
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #256]
    ldr w14, [x28, #284]
    add w14, w14, #1
    str w14, [x28, #284]
    b lay_layout_css_table.cloop

lay_layout_css_table.is_cell:
// Determine cell width from CssExt (or equal split of remaining width)
    mov w0, w22
    call css_get_ext
    ldr w2, [x28, #272]
    ldr w15, [x28, #268]    // total avail
    sub w2, w2, w15
    mov w4, w2
    mov w3, w23
    mov w8, w2
    mov w2, #0
    mov w15, w3    // default_w = avail / cell_cnt
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w3, w8
    cbnz x8, lay_layout_css_table.cw_chk_ext
    mov w3, #16
lay_layout_css_table.cw_chk_ext:
    str x3, [x28, #-8]!
    mov x0, x8    // wait: rax was overwritten by div! Re-fetch ext
    ldr x3, [x28], #8
    str x3, [x28, #-8]!
    mov w0, w22
    call css_get_ext
    ldr x3, [x28], #8
    cbz x8, lay_layout_css_table.cw_ready
    ldr w5, [x8]    // mov r9d, [rax + CE_WIDTH]
    cmp w5, #0
    b.le lay_layout_css_table.cw_ready
// Add cell horizontal padding & borders
    sxtw x2, w22
    lsl x2, x2, #7
    ldr x15, [x19, #24]    // add rdx, [rbx + LCTX_NODES]
    add x2, x2, x15
    ldr w15, [x2, #92]    // add r9d, [rdx + NODE_STYLE_P_LEFT]
    add w5, w5, w15
    ldr w15, [x2, #96]    // add r9d, [rdx + NODE_STYLE_P_RIGHT]
    add w5, w5, w15
    ldr w15, [x8, #120]    // add r9d, [rax + CE_BL_W]
    add w5, w5, w15
    ldr w15, [x8, #112]    // add r9d, [rax + CE_BR_W]
    add w5, w5, w15
    mov w3, w5
lay_layout_css_table.cw_ready:
// Set cell box horizontal bounds [cur_cell_x .. cur_cell_x + cw] at row_y
    ldr w8, [x28, #260]    // cur_cell_x
    str w8, [x19, #72]    // mov [rbx + LCTX_LEFT_X], eax
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    add w2, w8, w3
    str w2, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edx
    str w2, [x28, #260]    // advance cur_cell_x for next cell
    ldr w8, [x28, #256]    // row_y
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0

    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w2, [x8, #8]    // mov edx, [rax + LAY_ITEM_COUNT]
    add x16, x28, x24, lsl #2    // cell_istart[i]
    str w2, [x16, #128]
    str w2, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], edx
    ldr w2, [x8, #24]    // mov edx, [rax + LAY_HIT_COUNT]
    str w2, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], edx

// Lay out cell node
    mov w0, w22
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

// Track max row height
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    ldr w15, [x28, #256]
    sub w8, w8, w15
    ldr w15, [x28, #264]
    cmp w8, w15
    b.le lay_layout_css_table.cnext
    str w8, [x28, #264]
lay_layout_css_table.cnext:
    ldr w14, [x28, #284]
    add w14, w14, #1
    str w14, [x28, #284]
    b lay_layout_css_table.cloop

lay_layout_css_table.stretch_cells:
// Stretch every cell's background LKIND_RECT at row_y to row_max_h (CSS2.1 table-cell height!)
    ldr w4, [x28, #264]    // row_max_h
    cmp w4, #0
    b.le lay_layout_css_table.finish_row
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    ldr w10, [x5, #8]    // mov r11d, [r9 + LAY_ITEM_COUNT]
    ldr w21, [x28, #256]    // row_y
    ldr w3, [x28, #128]    // first cell istart
lay_layout_css_table.str_loop:
    cmp w3, w10
    b.ge lay_layout_css_table.finish_row
    sxtw x8, w3
    lsl x8, x8, #6
    ldr w14, [x9, x8]    // cmp dword [r10 + rax + LITEM_KIND], LKIND_RECT
    cmp w14, #1
    b.ne lay_layout_css_table.str_next
    add x16, x9, x8    // cmp [r10 + rax + LITEM_Y], r12d
    ldr w14, [x16, #8]
    cmp w14, w21
    b.ne lay_layout_css_table.str_next
    add x16, x9, x8    // cmp [r10 + rax + LITEM_H], r8d
    ldr w14, [x16, #16]
    cmp w14, w4
    b.ge lay_layout_css_table.str_next
    add x16, x9, x8    // mov [r10 + rax + LITEM_H], r8d
    str w4, [x16, #16]
lay_layout_css_table.str_next:
    add w3, w3, #1
    b lay_layout_css_table.str_loop

lay_layout_css_table.finish_row:
    ldr w8, [x28, #256]
    ldr w15, [x28, #264]
    add w8, w8, w15
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax

lay_layout_css_table.done:
// Return total horizontal table width = cur_cell_x - saved_lx
    ldr w8, [x28, #260]
    ldr w15, [x28, #268]
    sub w8, w8, w15
    ldr w3, [x28, #268]
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    ldr w3, [x28, #272]
    str w3, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], ecx
    ldr w3, [x28, #276]
    str w3, [x19, #112]    // mov [rbx + LCTX_LIST_TYPE], ecx
    add x28, x28, #320
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// ============================================================================
// Internal helper: lay_collapse_margin(rbx=ctx, edi=margin_px)
// General CSS2.1 §8.3.1 vertical margin collapsing (positive + negative).
// Maintains invariant that (LCTX_MC_POS + LCTX_MC_NEG) is already reflected in LCTX_CUR_Y.
// ============================================================================
lay_collapse_margin:
    ldr w8, [x19, #156]    // mov eax, [rbx + LCTX_MC_POS]
    ldr w3, [x19, #160]    // mov ecx, [rbx + LCTX_MC_NEG]
    add w2, w8, w3    // old_delta
    cmp w0, #0
    b.eq lay_collapse_margin.done
    b.mi lay_collapse_margin.is_neg
    cmp w0, w8
    b.le lay_collapse_margin.done
    mov w8, w0
    str w8, [x19, #156]    // mov [rbx + LCTX_MC_POS], eax
    b lay_collapse_margin.apply
lay_collapse_margin.is_neg:
    cmp w0, w3
    b.ge lay_collapse_margin.done
    mov w3, w0
    str w3, [x19, #160]    // mov [rbx + LCTX_MC_NEG], ecx
lay_collapse_margin.apply:
    add w8, w8, w3    // new_delta
    sub w8, w8, w2    // delta_diff
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
lay_collapse_margin.done:
    return

// ============================================================================
// Internal helper: lay_apply_mtop_and_clear(rbx=ctx, r13=node, edi=m_top, esi=is_out_of_flow)
// Applies top margin with CSS2.1 §8.3.1 collapsing and §9.5.2 clear:both clearance.
// ============================================================================
lay_apply_mtop_and_clear:
    cbnz w1, lay_apply_mtop_and_clear.out_of_flow
    str x0, [x28, #-8]!
    call lay_collapse_margin
    ldr x0, [x28], #8
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_CLEAR_BOTH
    tst w14, #0x40000
    b.eq lay_apply_mtop_and_clear.done
// CSS2.1 §9.5.2: place border-top at max(hypothetical_y, max_float_bottom)
    adrp x16, g_flt_left_end_y
    ldr w8, [x16, :lo12:g_flt_left_end_y]
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w8, w15
    b.ge lay_apply_mtop_and_clear.clr_have
    adrp x16, g_flt_right_end_y
    ldr w8, [x16, :lo12:g_flt_right_end_y]
lay_apply_mtop_and_clear.clr_have:
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
    adrp x16, g_flt_left_end_y
    str wzr, [x16, :lo12:g_flt_left_end_y]
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]
    adrp x16, g_flt_right_end_y
    str wzr, [x16, :lo12:g_flt_right_end_y]
    ldr w14, [x19, #52]    // cmp [rbx + LCTX_CUR_Y], eax
    cmp w14, w8
    b.ge lay_apply_mtop_and_clear.done
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
// Clearance absorbed m_top: first child's m_top collapses against this element's m_top
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
    cmp w0, #0
    b.eq lay_apply_mtop_and_clear.done
    b.mi lay_apply_mtop_and_clear.clr_neg
    str w0, [x19, #156]    // mov [rbx + LCTX_MC_POS], edi
    return
lay_apply_mtop_and_clear.clr_neg:
    str w0, [x19, #160]    // mov [rbx + LCTX_MC_NEG], edi
    return
lay_apply_mtop_and_clear.out_of_flow:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], edi
    add w14, w14, w0
    str w14, [x19, #52]
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
lay_apply_mtop_and_clear.done:
    return

// ============================================================================
// Internal recursive DOM walker: lay_walk_node(rbx=ctx, edi=node_idx)
// ============================================================================
lay_walk_node:
    cmp w0, #0
    b.mi lay_walk_node.ret_early
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #32]    // cmp edi, [rax + DOC_NODE_COUNT]
    cmp w0, w15
    b.ge lay_walk_node.ret_early
    ldr w14, [x19, #120]    // cmp dword [rbx + LCTX_DEPTH], 64
    cmp w14, #64
    b.ge lay_walk_node.ret_early

    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #368    // saved ctx state (48B) + locals + CSS2.1/BFC/STF/Phase7 tracking

// Saved inheritable context at [rsp..rsp+47]
// Locals at [rsp+48..rsp+351]:
//   [rsp+316] = clip_push_idx (i32, -1 if none)
//   [rsp+320] = box_total_h (i32)
//   [rsp+324] = container_mode (i32: 0=normal, 1=flex, 2=grid)
//   [rsp+328] = saved_tstyle (i32)
//   [rsp+332] = is_details_closed (i32)
//   [rsp+336] = is_unstyled_text_btn (i32)
    ldr w14, [x19, #120]    // inc dword [rbx + LCTX_DEPTH]
    add w14, w14, #1
    str w14, [x19, #120]

    mov w21, w0    // node_idx
    sxtw x22, w21
    lsl x22, x22, #7
    ldr x15, [x19, #24]    // add r13, [rbx + LCTX_NODES]  ; r13 = DomNode*
    add x22, x22, x15

// Skip hidden / sr-only nodes early
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], (NFLAG_HIDDEN | NFLAG_SR_ONLY)
    movz w13, #0x1
    movk w13, #0x80, lsl #16
    tst w14, w13
    b.ne lay_walk_node.epilogue
    ldr w14, [x22]    // cmp dword [r13 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.chk_text

// Fetch CssExt* and apply full HTML5/CSS4 skip filter (display:none, sr-only, [hidden],
// <template>, <source>, closed <dialog>, offscreen fixed/abs drawers)
    mov w0, w21
    call css_get_ext
    str x8, [x28, #144]    // node_ext_ptr
    mov w0, w21
    mov x1, x22
    mov x2, x8
    call lay_node_should_skip
    cbnz w8, lay_walk_node.epilogue

    ldr w23, [x22, #4]    // mov r14d, [r13 + NODE_TAG_ID]
    b lay_walk_node.handle_elem

lay_walk_node.chk_text:
    ldr w14, [x22]    // cmp dword [r13 + NODE_TYPE], NODE_TEXT
    cmp w14, #2
    b.ne lay_walk_node.walk_doc_children
    ldr w14, [x19, #144]    // cmp dword [rbx + LCTX_FONT_PX], 0
    cmp w14, #0
    b.lt lay_walk_node.epilogue
    ldr x0, [x22, #24]    // mov rdi, [r13 + NODE_TEXT_PTR]
    ldr w1, [x22, #32]    // mov esi, [r13 + NODE_TEXT_LEN]
    mov w2, w21
    call lay_flow_text
    b lay_walk_node.epilogue

lay_walk_node.walk_doc_children:
    ldr w24, [x22, #12]    // mov r15d, [r13 + NODE_FIRST_CHILD]
lay_walk_node.doc_ch:
    cmp w24, #0
    b.mi lay_walk_node.epilogue
    mov w0, w24
    call lay_walk_node
    sxtw x8, w24
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w24, [x8, #20]    // mov r15d, [rax + NODE_NEXT_SIBLING]
    b lay_walk_node.doc_ch

// ------------------------------------------------------------------------
// Element Node Handling
// ------------------------------------------------------------------------
lay_walk_node.handle_elem:
// Save inheritable context fields [LCTX_LEFT_X .. LCTX_LIST_NUM] (48 bytes) + LCTX_IN_CODE
    mov x0, x28
    add x1, x19, #72    // lea rsi, [rbx + LCTX_LEFT_X]
    mov w2, #48
    call mem_copy
    ldr w8, [x19, #124]    // mov eax, [rbx + LCTX_IN_CODE]
    str w8, [x28, #104]

    mov w14, #-1    // box_item_idx
    str w14, [x28, #48]
    mov w14, #-1    // border_item_idx
    str w14, [x28, #52]
    mov w14, #-1    // shadow_item_idx
    str w14, [x28, #136]
    mov w14, #-1    // bdr_t_idx
    str w14, [x28, #172]
    mov w14, #-1    // bdr_r_idx
    str w14, [x28, #176]
    mov w14, #-1    // bdr_b_idx
    str w14, [x28, #180]
    mov w14, #-1    // bdr_l_idx
    str w14, [x28, #184]
    mov w14, #-1    // bg_img_idx
    str w14, [x28, #188]
    str wzr, [x28, #60]    // is_block
    str wzr, [x28, #64]    // m_bot
    str wzr, [x28, #68]    // p_bot
    str wzr, [x28, #108]    // inline_mr
    str wzr, [x28, #112]    // is_tr_row
    str wzr, [x28, #124]    // pos_flags (must be 0 even for display:contents!)
    str wzr, [x28, #128]    // pos_istart
    str wzr, [x28, #132]    // pos_saved_y
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    str w2, [x28, #168]    // istart
    ldr w2, [x3, #24]    // mov edx, [rcx + LAY_HIT_COUNT]
    str w2, [x28, #164]    // hstart
    str wzr, [x28, #152]    // float_mode = 0
    str wzr, [x28, #240]    // is_abs_pos = 0
    str wzr, [x28, #244]    // is_inline_blk = 0
    str wzr, [x28, #260]    // bdr_bot_w = 0
    str wzr, [x28, #280]    // has_bfc = 0
    str wzr, [x28, #284]    // children_istart = 0
    str wzr, [x28, #308]    // flt_is_stf = 0
    str wzr, [x28, #312]    // saved_mc_valid = 0
    mov w14, #-1    // clip_push_idx = -1
    str w14, [x28, #316]
    str wzr, [x28, #320]    // box_total_h = 0
    str wzr, [x28, #324]    // container_mode = 0
    str wzr, [x28, #332]    // is_details_closed = 0
    str wzr, [x28, #336]    // is_unstyled_text_btn = 0
    mov w14, #-1    // bef_box_idx = -1
    str w14, [x28, #340]
    str wzr, [x28, #344]    // saved_tbl_col_cnt = 0 (bit31 = active flag)

// Save containing block, font/line-height, text style, and shrink-to-fit tracking state
    ldr w8, [x19, #168]    // mov eax, [rbx + LCTX_TSTYLE]
    str w8, [x28, #328]
    ldr w8, [x19, #152]    // mov eax, [rbx + LCTX_ABS_STF]
    str w8, [x28, #288]
    ldr w8, [x19, #164]    // mov eax, [rbx + LCTX_STF_MAX_R]
    str w8, [x28, #292]
    ldr w8, [x19, #128]    // mov eax, [rbx + LCTX_CB_X]
    str w8, [x28, #200]
    ldr w8, [x19, #132]    // mov eax, [rbx + LCTX_CB_Y]
    str w8, [x28, #204]
    ldr w8, [x19, #136]    // mov eax, [rbx + LCTX_CB_W]
    str w8, [x28, #208]
    ldr w8, [x19, #140]    // mov eax, [rbx + LCTX_CB_H]
    str w8, [x28, #212]
    ldr w8, [x19, #144]    // mov eax, [rbx + LCTX_FONT_PX]
    str w8, [x28, #248]
    ldr w8, [x19, #148]    // mov eax, [rbx + LCTX_LINE_MIN_H]
    str w8, [x28, #252]

// Apply CSS2.1/CSS4 CssExt* inheritable font/text properties (already loaded in [rsp+144])
    ldr x8, [x28, #144]
    cbz x8, lay_walk_node.ext_ctx_done
    ldr w3, [x8, #100]    // mov ecx, [rax + CE_FONT_SIZE]
    cbz w3, lay_walk_node.ext_chk_lh
    str w3, [x19, #144]    // mov [rbx + LCTX_FONT_PX], ecx
lay_walk_node.ext_chk_lh:
    ldr w3, [x8, #104]    // mov ecx, [rax + CE_LINE_HEIGHT]
    cmp w3, #0
    b.le lay_walk_node.ext_chk_pre
// CSS2.1 §10.8.1: inline element cannot shrink block container's minimum line-box strut!
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    cmp w14, #2
    b.ne lay_walk_node.ext_set_lh
    ldr w15, [x19, #148]    // cmp ecx, [rbx + LCTX_LINE_MIN_H]
    cmp w3, w15
    b.le lay_walk_node.ext_chk_pre
lay_walk_node.ext_set_lh:
    str w3, [x19, #148]    // mov [rbx + LCTX_LINE_MIN_H], ecx
lay_walk_node.ext_chk_pre:
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_WS_PRE
    tst w14, #0x1000
    b.eq lay_walk_node.ext_chk_nw
    mov w14, #1    // mov dword [rbx + LCTX_IN_PRE], 1
    str w14, [x19, #104]
lay_walk_node.ext_chk_nw:
    ldr w14, [x8, #80]    // test dword [rax + CE_POS_MASK], CEPM_WS_NOWRAP
    tst w14, #0x2000
    b.ne lay_walk_node.ext_set_nw
    ldrb w14, [x8, #251]    // test byte [rax + CE_EXTRA_FLAGS], CEEF_NOWRAP
    tst w14, #0x4
    b.eq lay_walk_node.ext_ctx_done
lay_walk_node.ext_set_nw:
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], LCTX_TS_NOWRAP
    orr w14, w14, #0x80
    str w14, [x19, #168]
lay_walk_node.ext_ctx_done:
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_NOWRAP
    tst w14, #0x400000
    b.eq lay_walk_node.ext_nw_done
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], LCTX_TS_NOWRAP
    orr w14, w14, #0x80
    str w14, [x19, #168]
lay_walk_node.ext_nw_done:

// Fast transparent path for display: contents (no box, no float/abs, just inherit styles + walk children!)
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_CONTENTS
    cmp w14, #10
    b.eq lay_walk_node.apply_styles_contents

// Snapshot item/hit start indices for transform / z-index / opacity / position / overflow
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    str w2, [x28, #168]
    ldr w2, [x3, #24]    // mov edx, [rcx + LAY_HIT_COUNT]
    str w2, [x28, #164]

// Check position: absolute FIRST (out-of-flow: does not affect floats or siblings!)
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_POS_ABS
    tst w14, #0x80000
    b.eq lay_walk_node.chk_clear_normal

// Save normal flow cursor + pending collapsed margins so position:absolute has ZERO flow impact!
    mov w14, #1    // is_abs_pos = 1
    str w14, [x28, #240]
    ldr w8, [x19, #156]    // mov eax, [rbx + LCTX_MC_POS]
    str w8, [x28, #296]
    ldr w8, [x19, #160]    // mov eax, [rbx + LCTX_MC_NEG]
    str w8, [x28, #300]
    mov w14, #1    // saved_mc_valid = 1
    str w14, [x28, #312]
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    str w8, [x28, #216]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #220]
    ldr w8, [x19, #56]    // mov eax, [rbx + LCTX_LINE_H]
    str w8, [x28, #224]
    ldr w8, [x19, #60]    // mov eax, [rbx + LCTX_LINE_MAX_X]
    str w8, [x28, #228]
    ldr w8, [x19, #64]    // mov eax, [rbx + LCTX_LINE_START_I]
    str w8, [x28, #232]
    ldr w8, [x19, #68]    // mov eax, [rbx + LCTX_LINE_START_H]
    str w8, [x28, #236]

// Position relative to containing block (LCTX_CB_X/Y/W/H)
    ldr x4, [x28, #144]
    ldr w3, [x19, #128]    // mov ecx, [rbx + LCTX_CB_X]  ; abs_x
    ldr w2, [x19, #132]    // mov edx, [rbx + LCTX_CB_Y]  ; abs_y
    ldr w1, [x19, #136]    // mov esi, [rbx + LCTX_CB_W]  ; cb_w
    cmp w1, #0
    b.gt lay_walk_node.abs_cbw_ok
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub esi, [rbx + LCTX_LEFT_X]
    sub w1, w1, w15
lay_walk_node.abs_cbw_ok:
    cbz x4, lay_walk_node.abs_apply_pos
    ldr w8, [x4, #80]    // mov eax, [r8 + CE_POS_MASK]
    tst w8, #0x2    // test eax, CEPM_LEFT
    b.eq lay_walk_node.abs_chk_right
    ldr w5, [x4, #68]    // mov r9d, [r8 + CE_LEFT]
    tst w8, #0x800000    // test eax, CEPM_LEFT_PCT
    b.eq lay_walk_node.abs_add_left
// left: X% -> (cb_w * (X*100)) / 10000
    str x2, [x28, #-8]!
    mov w8, w1
    mul w8, w5, w8
    asr w2, w8, #31
    mov w5, #10000
    mov w15, w5
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w5, w8
    ldr x2, [x28], #8
lay_walk_node.abs_add_left:
    add w3, w3, w5
    b lay_walk_node.abs_chk_top
lay_walk_node.abs_chk_right:
    tst w8, #0x4    // test eax, CEPM_RIGHT
    b.eq lay_walk_node.abs_chk_top
// Right-anchored: compute tentative width if known, else anchor right edge!
    stp x2, x3, [x28, #-16]!
    str x1, [x28, #-8]!
    mov x0, x4
    call lay_resolve_width
    ldp x1, x2, [x28], #16
    ldr x3, [x28], #8
// Add borders + padding to tentative width
    mov w5, w8
    ldr w15, [x22, #92]    // add r9d, [r13 + NODE_STYLE_P_LEFT]
    add w5, w5, w15
    ldr w15, [x22, #96]    // add r9d, [r13 + NODE_STYLE_P_RIGHT]
    add w5, w5, w15
    ldr w15, [x4, #120]    // add r9d, [r8 + CE_BL_W]
    add w5, w5, w15
    ldr w15, [x4, #112]    // add r9d, [r8 + CE_BR_W]
    add w5, w5, w15
    cbnz w8, lay_walk_node.abs_r_anchor
// Auto width right-anchored: shrink right_x to cb_x + cb_w - CE_RIGHT
    mov w8, w1
    ldr w15, [x4, #72]    // sub eax, [r8 + CE_RIGHT]
    sub w8, w8, w15
    mov w1, w8
    b lay_walk_node.abs_chk_top
lay_walk_node.abs_r_anchor:
    add w3, w3, w1
    ldr w15, [x4, #72]    // sub ecx, [r8 + CE_RIGHT]
    sub w3, w3, w15
    sub w3, w3, w5
lay_walk_node.abs_chk_top:
    ldr w8, [x4, #80]    // mov eax, [r8 + CE_POS_MASK]
    tst w8, #0x1    // test eax, CEPM_TOP
    b.eq lay_walk_node.abs_chk_bot
    ldr w5, [x4, #64]    // mov r9d, [r8 + CE_TOP]
    tst w8, #0x1000000    // test eax, CEPM_TOP_PCT
    b.eq lay_walk_node.abs_add_top
// CSS2.1 §10.6.4: percentage top resolves only against definite containing-block height!
    ldr w8, [x19, #140]    // mov eax, [rbx + LCTX_CB_H]
    cmp w8, #0
    b.gt lay_walk_node.abs_top_cbh
    mov w5, #0
    b lay_walk_node.abs_add_top
lay_walk_node.abs_top_cbh:
    str x2, [x28, #-8]!
    mul w8, w5, w8
    asr w2, w8, #31
    mov w5, #10000
    mov w15, w5
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w5, w8
    ldr x2, [x28], #8
lay_walk_node.abs_add_top:
    add w2, w2, w5
    b lay_walk_node.abs_apply_pos
lay_walk_node.abs_chk_bot:
    tst w8, #0x8    // test eax, CEPM_BOTTOM
    b.eq lay_walk_node.abs_static_y
    ldr w15, [x19, #140]    // add edx, [rbx + LCTX_CB_H]
    add w2, w2, w15
    ldr w15, [x4, #76]    // sub edx, [r8 + CE_BOTTOM]
    sub w2, w2, w15
    b lay_walk_node.abs_apply_pos
lay_walk_node.abs_static_y:
    ldr w2, [x28, #220]    // static Y
lay_walk_node.abs_apply_pos:
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    str w3, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], ecx
// If width:auto on position:absolute, defer inner right/center alignment until STF width is known!
    cbz x4, lay_walk_node.abs_set_stf
    // cmp dword [r8 + CE_WIDTH], 0
    ldr w14, [x4]
    cbnz w14, lay_walk_node.abs_no_stf
lay_walk_node.abs_set_stf:
    mov w14, #1    // mov dword [rbx + LCTX_ABS_STF], 1
    str w14, [x19, #152]
    b lay_walk_node.abs_set_rx
lay_walk_node.abs_no_stf:
    str wzr, [x19, #152]    // mov dword [rbx + LCTX_ABS_STF], 0
lay_walk_node.abs_set_rx:
    add w8, w3, w1
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr w3, [x8, #24]    // mov ecx, [rax + LAY_HIT_COUNT]
    str w3, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], ecx
    b lay_walk_node.after_float_setup

lay_walk_node.chk_clear_normal:
// Expire completed floats when cur_y >= float_end_y
// (CSS2.1 §9.5.2 clear:both is applied AFTER top-margin collapsing inside lay_apply_mtop_and_clear!)
lay_walk_node.chk_flt_expire:
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    adrp x16, g_flt_left_w
    ldr w14, [x16, :lo12:g_flt_left_w]
    cbz w14, lay_walk_node.exp_r
    adrp x16, g_flt_left_end_y
    ldr w15, [x16, :lo12:g_flt_left_end_y]
    cmp w8, w15
    b.lt lay_walk_node.exp_r
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
lay_walk_node.exp_r:
    adrp x16, g_flt_right_w
    ldr w14, [x16, :lo12:g_flt_right_w]
    cbz w14, lay_walk_node.chk_float_enter
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w8, w15
    b.lt lay_walk_node.chk_float_enter
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]

lay_walk_node.chk_float_enter:
// Handle CSS float: left / float: right
    ldr w8, [x22, #36]    // mov eax, [r13 + NODE_FLAGS]
    tst w8, #0x30000    // test eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT)
    b.eq lay_walk_node.after_float_setup
    mov w0, #0
    call lay_flush_line
// Save outer pending collapsed margins (floats never collapse margins with outer boxes!)
    ldr w8, [x19, #156]    // mov eax, [rbx + LCTX_MC_POS]
    str w8, [x28, #296]
    ldr w8, [x19, #160]    // mov eax, [rbx + LCTX_MC_NEG]
    str w8, [x28, #300]
    mov w14, #1    // saved_mc_valid = 1
    str w14, [x28, #312]
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0

    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    str w3, [x28, #156]    // float_start_y

// Compute float box width: explicit CE_WIDTH (+pad+borders), OR full available width + shrink-to-fit!
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub esi, [rbx + LCTX_LEFT_X]
    sub w1, w1, w15
    mov w2, w1
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.flt_auto_stf
    str x2, [x28, #-8]!
    mov x0, x4
    call lay_resolve_width    // eax = resolved content px (0 if auto)
    ldr x2, [x28], #8
    cmp w8, #0
    b.le lay_walk_node.flt_auto_stf
    mov w2, w8
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.flt_w_set
    ldr w15, [x22, #92]    // add edx, [r13 + NODE_STYLE_P_LEFT]
    add w2, w2, w15
    ldr w15, [x22, #96]    // add edx, [r13 + NODE_STYLE_P_RIGHT]
    add w2, w2, w15
    ldr w15, [x4, #120]    // add edx, [r8 + CE_BL_W]
    add w2, w2, w15
    ldr w15, [x4, #112]    // add edx, [r8 + CE_BR_W]
    add w2, w2, w15
    b lay_walk_node.flt_w_set
lay_walk_node.flt_auto_stf:
// CSS Tables (§17.5.2.2): width:auto floated display:table (e.g. <figure> with <img> + <figcaption>)
// sizes to its non-caption replaced media width so caption text wraps cleanly underneath!
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_TABLE
    cmp w14, #6
    b.ne lay_walk_node.flt_do_stf_flag
    ldr w5, [x22, #12]    // mov r9d, [r13 + NODE_FIRST_CHILD]
    mov w9, #0    // found_img_w = 0
lay_walk_node.flt_tbl_scan:
    cmp w5, #0
    b.mi lay_walk_node.flt_tbl_done
    sxtw x8, w5
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.flt_tbl_next
    ldrb w3, [x8, #56]    // movzx ecx, byte [rax + NODE_STYLE_DISPLAY]
    cmp w3, #7    // cmp ecx, DISPLAY_TABLE_ROW
    b.eq lay_walk_node.flt_do_stf_flag
    cmp w3, #8    // cmp ecx, DISPLAY_TABLE_CELL
    b.eq lay_walk_node.flt_do_stf_flag
    ldr w3, [x8, #4]    // mov ecx, [rax + NODE_TAG_ID]
    cmp w3, #36    // cmp ecx, TAG_IMG
    b.eq lay_walk_node.flt_tbl_img
    cmp w3, #21    // cmp ecx, TAG_A
    b.ne lay_walk_node.flt_tbl_next
// Check first element child inside <a> for <img>
    ldr w10, [x8, #12]    // mov r11d, [rax + NODE_FIRST_CHILD]
lay_walk_node.flt_a_scan:
    cmp w10, #0
    b.mi lay_walk_node.flt_tbl_next
    sxtw x3, w10
    lsl x3, x3, #7
    ldr x15, [x19, #24]    // add rcx, [rbx + LCTX_NODES]
    add x3, x3, x15
    ldr w14, [x3]    // cmp dword [rcx + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.flt_a_next
    ldr w14, [x3, #4]    // cmp dword [rcx + NODE_TAG_ID], TAG_IMG
    cmp w14, #36
    b.ne lay_walk_node.flt_a_next
    mov x8, x3
    b lay_walk_node.flt_tbl_img
lay_walk_node.flt_a_next:
    ldr w10, [x3, #20]    // mov r11d, [rcx + NODE_NEXT_SIBLING]
    b lay_walk_node.flt_a_scan
lay_walk_node.flt_tbl_img:
    ldr w3, [x8, #100]    // mov ecx, [rax + NODE_IMG_INDEX]
    cmp w3, #0
    b.mi lay_walk_node.flt_tbl_next
    ldr x10, [x19, #8]    // mov r11, [rbx + LCTX_DOC]
    ldr w15, [x10, #80]    // cmp ecx, [r11 + DOC_IMAGE_COUNT]
    cmp w3, w15
    b.ge lay_walk_node.flt_tbl_next
    ldr x10, [x19, #40]    // mov r11, [rbx + LCTX_IMAGES]
    cbz x10, lay_walk_node.flt_tbl_next
    mov x13, #48    // imul rcx, IMG_SIZE
    mul x3, x3, x13
    // cmp dword [r11 + rcx + IMG_VALID], 0
    add x16, x10, x3
    ldr w14, [x16, #36]
    cbz w14, lay_walk_node.flt_tbl_next
    add x16, x10, x3    // mov ecx, [r11 + rcx + IMG_WIDTH]
    ldr w3, [x16, #16]
    cmp w3, w9
    b.le lay_walk_node.flt_tbl_next
    mov w9, w3
lay_walk_node.flt_tbl_next:
    sxtw x8, w5
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w5, [x8, #20]    // mov r9d, [rax + NODE_NEXT_SIBLING]
    b lay_walk_node.flt_tbl_scan
lay_walk_node.flt_tbl_done:
    cmp w9, #32
    b.lt lay_walk_node.flt_do_stf_flag
// Add box padding + borders and verify it's narrower than avail_w
    ldr w15, [x22, #92]    // add r10d, [r13 + NODE_STYLE_P_LEFT]
    add w9, w9, w15
    ldr w15, [x22, #96]    // add r10d, [r13 + NODE_STYLE_P_RIGHT]
    add w9, w9, w15
    add w9, w9, #10    // inner image margin/border allowance
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.flt_tbl_cmp
    ldr w15, [x4, #120]    // add r10d, [r8 + CE_BL_W]
    add w9, w9, w15
    ldr w15, [x4, #112]    // add r10d, [r8 + CE_BR_W]
    add w9, w9, w15
lay_walk_node.flt_tbl_cmp:
    cmp w9, w2
    b.ge lay_walk_node.flt_do_stf_flag
    mov w2, w9
    b lay_walk_node.flt_w_set
lay_walk_node.flt_do_stf_flag:
// CSS2.1 §10.3.5: width:auto float uses full available width, then shrink-to-fits in .do_stf!
    mov w14, #1    // flt_is_stf = 1
    str w14, [x28, #308]
    mov w14, #1    // mov dword [rbx + LCTX_ABS_STF], 1
    str w14, [x19, #152]
    cmp w2, #24
    b.ge lay_walk_node.flt_w_set
    mov w2, #24
lay_walk_node.flt_w_set:
    str w2, [x28, #160]    // float_box_w

    ldr w8, [x22, #36]    // mov eax, [r13 + NODE_FLAGS]
    tst w8, #0x10000    // test eax, NFLAG_FLOAT_LEFT
    b.eq lay_walk_node.flt_is_right
    mov w14, #1    // float_mode = left
    str w14, [x28, #152]
// CSS2.1 §9.5.2: clear on a floated element drops ONLY that float's own top edge
// below prior floats without advancing the normal-flow cursor ([rsp + 156])!
    tst w8, #0x40000    // test eax, NFLAG_CLEAR_BOTH
    b.eq lay_walk_node.flt_l_try
    adrp x16, g_flt_left_w
    ldr w14, [x16, :lo12:g_flt_left_w]
    cbz w14, lay_walk_node.flt_l_try
    adrp x16, g_flt_left_end_y
    ldr w3, [x16, :lo12:g_flt_left_end_y]
    ldr w15, [x19, #52]    // cmp ecx, [rbx + LCTX_CUR_Y]
    cmp w3, w15
    b.le lay_walk_node.flt_l_clr_rst
    str w3, [x19, #52]    // mov [rbx + LCTX_CUR_Y], ecx
lay_walk_node.flt_l_clr_rst:
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
lay_walk_node.flt_l_try:
// CSS2.1 §9.5: wrap left float to next row if it overflows container right edge!
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    adrp x16, g_flt_left_w
    ldr w15, [x16, :lo12:g_flt_left_w]
    add w3, w3, w15
    ldr w15, [x22, #76]    // add ecx, [r13 + NODE_STYLE_M_LEFT]
    add w3, w3, w15
    add w1, w3, w2
    adrp x16, g_flt_left_w
    ldr w14, [x16, :lo12:g_flt_left_w]
    cbz w14, lay_walk_node.flt_l_place
    ldr w15, [x19, #76]    // cmp esi, [rbx + LCTX_RIGHT_X]
    cmp w1, w15
    b.le lay_walk_node.flt_l_place
// Drop below current float row!
    adrp x16, g_flt_left_end_y
    ldr w8, [x16, :lo12:g_flt_left_end_y]
    ldr w15, [x19, #52]    // cmp eax, [rbx + LCTX_CUR_Y]
    cmp w8, w15
    b.le lay_walk_node.flt_l_rst
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str w8, [x28, #156]    // float_start_y = new row y
lay_walk_node.flt_l_rst:
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    ldr w15, [x22, #76]    // add ecx, [r13 + NODE_STYLE_M_LEFT]
    add w3, w3, w15
    add w1, w3, w2
lay_walk_node.flt_l_place:
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w1, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], esi
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    str w3, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], ecx
    b lay_walk_node.after_float_setup

lay_walk_node.flt_is_right:
    mov w14, #2    // float_mode = right
    str w14, [x28, #152]
// CSS2.1 §9.5.2: clear on a floated element drops ONLY that float's own top edge
// below prior floats without advancing the normal-flow cursor ([rsp + 156])!
    tst w8, #0x40000    // test eax, NFLAG_CLEAR_BOTH
    b.eq lay_walk_node.flt_r_try
    adrp x16, g_flt_right_w
    ldr w14, [x16, :lo12:g_flt_right_w]
    cbz w14, lay_walk_node.flt_r_try
    adrp x16, g_flt_right_end_y
    ldr w3, [x16, :lo12:g_flt_right_end_y]
    ldr w15, [x19, #52]    // cmp ecx, [rbx + LCTX_CUR_Y]
    cmp w3, w15
    b.le lay_walk_node.flt_r_clr_rst
    str w3, [x19, #52]    // mov [rbx + LCTX_CUR_Y], ecx
lay_walk_node.flt_r_clr_rst:
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]
lay_walk_node.flt_r_try:
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    adrp x16, g_flt_right_w
    ldr w15, [x16, :lo12:g_flt_right_w]
    sub w1, w1, w15
    ldr w15, [x22, #80]    // sub esi, [r13 + NODE_STYLE_M_RIGHT]
    sub w1, w1, w15
    str w1, [x28, #304]    // flt_orig_right (target right edge for STF float:right!)
    mov w3, w1
    sub w3, w3, w2
    adrp x16, g_flt_right_w
    ldr w14, [x16, :lo12:g_flt_right_w]
    cbz w14, lay_walk_node.flt_r_place
    ldr w15, [x19, #72]    // cmp ecx, [rbx + LCTX_LEFT_X]
    cmp w3, w15
    b.ge lay_walk_node.flt_r_place
    adrp x16, g_flt_right_end_y
    ldr w8, [x16, :lo12:g_flt_right_end_y]
    ldr w15, [x19, #52]    // cmp eax, [rbx + LCTX_CUR_Y]
    cmp w8, w15
    b.le lay_walk_node.flt_r_rst
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    str w8, [x28, #156]
lay_walk_node.flt_r_rst:
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x22, #80]    // sub esi, [r13 + NODE_STYLE_M_RIGHT]
    sub w1, w1, w15
    str w1, [x28, #304]
    mov w3, w1
    sub w3, w3, w2
lay_walk_node.flt_r_place:
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w1, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], esi
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    str w3, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], ecx

lay_walk_node.after_float_setup:

// Track position: fixed / sticky state
    ldr w8, [x22, #36]    // mov eax, [r13 + NODE_FLAGS]
    and w8, w8, #0x18    // and eax, (NFLAG_POS_FIXED | NFLAG_POS_STICKY)
    str w8, [x28, #124]    // pos_flags
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    str w2, [x28, #128]    // pos_istart
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w2, [x28, #132]    // pos_saved_y
    tst w8, #0x8    // test eax, NFLAG_POS_FIXED
    b.eq lay_walk_node.pos_not_fixed
// Lay out position:fixed relative to viewport (0, 0) + CE_LEFT / CE_TOP!
    mov w0, #0
    call lay_flush_line
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #132]    // preserve document cur_y after flush
    mov w3, #0    // fix_x = 0
    mov w2, #0    // fix_y = 0
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.fix_apply
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_LEFT
    tst w14, #0x2
    b.eq lay_walk_node.fix_chk_top
    ldr w3, [x4, #68]    // mov ecx, [r8 + CE_LEFT]
lay_walk_node.fix_chk_top:
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_TOP
    tst w14, #0x1
    b.eq lay_walk_node.fix_apply
    ldr w2, [x4, #64]    // mov edx, [r8 + CE_TOP]
lay_walk_node.fix_apply:
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w1, [x8, #36]    // mov esi, [rax + LAY_VIEWPORT_W]
    str w1, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], esi
    ldr w2, [x8, #8]    // mov edx, [rax + LAY_ITEM_COUNT]
    str w2, [x28, #128]
lay_walk_node.pos_not_fixed:

lay_walk_node.apply_styles_contents:
// Apply CSS computed style overrides from DomNode & CssExt (also used by display:contents!)
    ldrb w8, [x22, #61]    // movzx eax, byte [r13 + NODE_STYLE_FLAGS]
    tst w8, #0x1    // test al, SFLAG_HAS_FG
    b.eq lay_walk_node.st_w
    ldr w3, [x22, #48]    // mov ecx, [r13 + NODE_STYLE_FG]
    str w3, [x19, #80]    // mov [rbx + LCTX_FG], ecx
lay_walk_node.st_w:
    // cmp byte [r13 + NODE_STYLE_WEIGHT], 0
    ldrb w14, [x22, #57]
    cbz w14, lay_walk_node.st_ce_fw
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    b lay_walk_node.st_sc
lay_walk_node.st_ce_fw:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.st_sc
    ldr w3, [x4, #304]    // mov ecx, [r8 + CE_FONT_WEIGHT]
    cmp w3, #0
    b.le lay_walk_node.st_sc
    cmp w3, #600
    b.lt lay_walk_node.st_fw_norm
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    b lay_walk_node.st_sc
lay_walk_node.st_fw_norm:
    str wzr, [x19, #88]    // mov dword [rbx + LCTX_BOLD], 0
lay_walk_node.st_sc:
    ldrb w14, [x22, #60]    // cmp byte [r13 + NODE_STYLE_SCALE], 2
    cmp w14, #2
    b.ne lay_walk_node.st_sc1
    mov w14, #2    // mov dword [rbx + LCTX_SCALE], 2
    str w14, [x19, #96]
    b lay_walk_node.st_ul
lay_walk_node.st_sc1:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.st_ul
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_FS_SET
    tst w14, #0x400000
    b.eq lay_walk_node.st_ul
    mov w14, #1    // mov dword [rbx + LCTX_SCALE], 1
    str w14, [x19, #96]
lay_walk_node.st_ul:
    tst w8, #0x4    // test al, SFLAG_UNDERLINE
    b.eq lay_walk_node.st_extra_flags
    mov w14, #1    // mov dword [rbx + LCTX_UNDERLINE], 1
    str w14, [x19, #92]
lay_walk_node.st_extra_flags:
    tst w8, #0x10    // test al, SFLAG_MONO
    b.eq lay_walk_node.st_up
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_MONO
    orr w14, w14, #0x2
    str w14, [x19, #168]
lay_walk_node.st_up:
    tst w8, #0x20    // test al, SFLAG_UPPERCASE
    b.eq lay_walk_node.st_st
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_UPPERCASE
    orr w14, w14, #0x8
    str w14, [x19, #168]
lay_walk_node.st_st:
    tst w8, #0x40    // test al, SFLAG_STRIKE
    b.eq lay_walk_node.st_it
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_STRIKE
    orr w14, w14, #0x20
    str w14, [x19, #168]
lay_walk_node.st_it:
    // cmp byte [r13 + NODE_STYLE_ITALIC], 0
    ldrb w14, [x22, #58]
    cbz w14, lay_walk_node.st_tdec
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_ITALIC
    orr w14, w14, #0x4
    str w14, [x19, #168]
lay_walk_node.st_tdec:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.st_link_pre
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_SERIF
    tst w14, #0x8000000
    b.eq lay_walk_node.st_clr_serif
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_SERIF
    orr w14, w14, #0x40
    str w14, [x19, #168]
    ldr w14, [x4, #100]    // cmp dword [r8 + CE_FONT_SIZE], 36
    cmp w14, #36
    b.lt lay_walk_node.st_tdec_go
    ldr w14, [x4, #304]    // cmp dword [r8 + CE_FONT_WEIGHT], 500
    cmp w14, #500
    b.lt lay_walk_node.st_tdec_go
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    b lay_walk_node.st_tdec_go
lay_walk_node.st_clr_serif:
    ldr w14, [x19, #168]    // and dword [rbx + LCTX_TSTYLE], ~TSTYLE_SERIF
    and w14, w14, #0xffffffbf
    str w14, [x19, #168]
lay_walk_node.st_tdec_go:
    ldr w3, [x4, #296]    // mov ecx, [r8 + CE_TEXT_DEC]
    cbz w3, lay_walk_node.st_link_pre
    tst w3, #0x1    // text-decoration: none
    b.eq lay_walk_node.st_td_ul
    str wzr, [x19, #92]    // mov dword [rbx + LCTX_UNDERLINE], 0
lay_walk_node.st_td_ul:
    tst w3, #0x2    // underline
    b.eq lay_walk_node.st_td_st
    mov w14, #1    // mov dword [rbx + LCTX_UNDERLINE], 1
    str w14, [x19, #92]
lay_walk_node.st_td_st:
    tst w3, #0x4    // line-through / strike
    b.eq lay_walk_node.st_td_up
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_STRIKE
    orr w14, w14, #0x20
    str w14, [x19, #168]
lay_walk_node.st_td_up:
    tst w3, #0x8    // uppercase
    b.eq lay_walk_node.st_link_pre
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_UPPERCASE
    orr w14, w14, #0x8
    str w14, [x19, #168]

lay_walk_node.st_link_pre:
// Ensure <a> sets link target & default link style BEFORE flex/grid/contents dispatch!
    cmp w23, #21    // cmp r14d, TAG_A
    b.ne lay_walk_node.chk_contents_disp
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    tst w14, #0x1
    b.ne lay_walk_node.a_pre_ul
    movz w14, #0x69da    // mov dword [rbx + LCTX_FG], COL_LINK_BLUE
    movk w14, #0xff09, lsl #16
    str w14, [x19, #80]
lay_walk_node.a_pre_ul:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.a_set_ul
    ldr w14, [x4, #296]    // test dword [r8 + CE_TEXT_DEC], 1
    tst w14, #0x1
    b.ne lay_walk_node.a_set_node
lay_walk_node.a_set_ul:
    mov w14, #1    // mov dword [rbx + LCTX_UNDERLINE], 1
    str w14, [x19, #92]
lay_walk_node.a_set_node:
    str w21, [x19, #108]    // mov [rbx + LCTX_LINK_NODE], r12d

lay_walk_node.chk_contents_disp:
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_CONTENTS
    cmp w14, #10
    b.eq lay_walk_node.walk_children

// Replaced / atomic HTML elements MUST render their native content even when CSS sets display:flex/grid!
    cmp w23, #31    // cmp r14d, TAG_BR
    b.eq lay_walk_node.tag_br
    cmp w23, #30    // cmp r14d, TAG_HR
    b.eq lay_walk_node.tag_hr
    cmp w23, #36    // cmp r14d, TAG_IMG
    b.eq lay_walk_node.tag_img
    cmp w23, #47    // cmp r14d, TAG_OBJECT
    b.eq lay_walk_node.tag_object
    cmp w23, #45    // cmp r14d, TAG_SVG
    b.eq lay_walk_node.tag_svg
    cmp w23, #46    // cmp r14d, TAG_VIDEO
    b.eq lay_walk_node.tag_video
    cmp w23, #57    // cmp r14d, TAG_AUDIO
    b.eq lay_walk_node.tag_audio
    cmp w23, #44    // cmp r14d, TAG_CANVAS
    b.eq lay_walk_node.tag_canvas
    cmp w23, #39    // cmp r14d, TAG_INPUT
    b.eq lay_walk_node.tag_input
    cmp w23, #52    // cmp r14d, TAG_SELECT
    b.eq lay_walk_node.tag_select
    cmp w23, #53    // cmp r14d, TAG_TEXTAREA
    b.eq lay_walk_node.tag_textarea

lay_walk_node.chk_flex_disp:
// CSS Flexbox / Inline-Flex / Grid / Table containers (for non-replaced tags!)
    ldrb w8, [x22, #56]    // movzx eax, byte [r13 + NODE_STYLE_DISPLAY]
    cmp w8, #4    // cmp eax, DISPLAY_FLEX
    b.eq lay_walk_node.tag_flex
    cmp w8, #9    // cmp eax, DISPLAY_INLINE_FLEX
    b.eq lay_walk_node.tag_inline_flex
    cmp w8, #5    // cmp eax, DISPLAY_GRID
    b.eq lay_walk_node.tag_grid
    cmp w8, #6    // cmp eax, DISPLAY_TABLE
    b.eq lay_walk_node.tag_css_table

lay_walk_node.dispatch_tag:
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.eq lay_walk_node.tag_button
    cmp w23, #48    // cmp r14d, TAG_DETAILS
    b.eq lay_walk_node.tag_details
    cmp w23, #49    // cmp r14d, TAG_SUMMARY
    b.eq lay_walk_node.tag_summary
    cmp w23, #54    // cmp r14d, TAG_PICTURE
    b.eq lay_walk_node.inline_walk
    cmp w23, #42    // cmp r14d, TAG_CENTER
    b.eq lay_walk_node.tag_center
    cmp w23, #21    // cmp r14d, TAG_A
    b.eq lay_walk_node.tag_a
    cmp w23, #28    // cmp r14d, TAG_B
    b.eq lay_walk_node.tag_b
    cmp w23, #29    // cmp r14d, TAG_I
    b.eq lay_walk_node.tag_i
    cmp w23, #26    // cmp r14d, TAG_CODE
    b.eq lay_walk_node.tag_code
    cmp w23, #7    // cmp r14d, TAG_H1
    b.eq lay_walk_node.tag_h1
    cmp w23, #8    // cmp r14d, TAG_H2
    b.eq lay_walk_node.tag_h2_6
    cmp w23, #9    // cmp r14d, TAG_H3
    b.eq lay_walk_node.tag_h2_6
    cmp w23, #10    // cmp r14d, TAG_H4
    b.eq lay_walk_node.tag_h2_6
    cmp w23, #11    // cmp r14d, TAG_H5
    b.eq lay_walk_node.tag_h2_6
    cmp w23, #12    // cmp r14d, TAG_H6
    b.eq lay_walk_node.tag_h2_6
    cmp w23, #22    // cmp r14d, TAG_UL
    b.eq lay_walk_node.tag_ul
    cmp w23, #23    // cmp r14d, TAG_OL
    b.eq lay_walk_node.tag_ol
    cmp w23, #24    // cmp r14d, TAG_LI
    b.eq lay_walk_node.tag_li
    cmp w23, #25    // cmp r14d, TAG_PRE
    b.eq lay_walk_node.tag_pre
    cmp w23, #27    // cmp r14d, TAG_BLOCKQUOTE
    b.eq lay_walk_node.tag_blockquote
    cmp w23, #32    // cmp r14d, TAG_TABLE
    b.eq lay_walk_node.tag_table
    cmp w23, #33    // cmp r14d, TAG_TR
    b.eq lay_walk_node.tag_tr
    cmp w23, #35    // cmp r14d, TAG_TD
    b.eq lay_walk_node.tag_td
    cmp w23, #34    // cmp r14d, TAG_TH
    b.eq lay_walk_node.tag_th
    cmp w23, #13    // cmp r14d, TAG_P
    b.eq lay_walk_node.tag_p

// Check if generic block, inline-block, or inline element
// CSS2.1: explicit display: block / inline-block / table-cell ALWAYS overrides tag default (even on <span>)!
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_TABLE_CELL
    cmp w14, #8
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    cmp w14, #2
    b.eq lay_walk_node.inline_walk
    cmp w23, #37    // cmp r14d, TAG_SPAN
    b.eq lay_walk_node.inline_walk
    cmp w23, #14    // cmp r14d, TAG_DIV
    b.eq lay_walk_node.generic_block
    cmp w23, #15    // cmp r14d, TAG_SECTION
    b.eq lay_walk_node.generic_block
    cmp w23, #16    // cmp r14d, TAG_ARTICLE
    b.eq lay_walk_node.generic_block
    cmp w23, #17    // cmp r14d, TAG_MAIN
    b.eq lay_walk_node.generic_block
    cmp w23, #18    // cmp r14d, TAG_HEADER
    b.eq lay_walk_node.generic_block
    cmp w23, #19    // cmp r14d, TAG_NAV
    b.eq lay_walk_node.generic_block
    cmp w23, #20    // cmp r14d, TAG_FOOTER
    b.eq lay_walk_node.generic_block
    cmp w23, #38    // cmp r14d, TAG_FORM
    b.eq lay_walk_node.generic_block
    cmp w23, #6    // cmp r14d, TAG_BODY
    b.eq lay_walk_node.generic_block
// Otherwise inline (span, code, i, label, unknown...)
    b lay_walk_node.inline_walk

// --- CSS display: table (for ANY element, e.g. <ul> in Acid2!) ---
lay_walk_node.tag_css_table:
// Real HTML <table> elements always use .tag_table (extracts <thead> column widths!)
    cmp w23, #32    // cmp r14d, TAG_TABLE
    b.eq lay_walk_node.tag_table
// CSS2.1 §17.2.1: if display:table has NO table-row/table-cell children (e.g. <figure> with <a> + <figcaption>),
// treat children as stacked anonymous rows via .generic_block (preserves shrink-to-fit float:right!)
    ldr w2, [x22, #12]    // mov edx, [r13 + NODE_FIRST_CHILD]
lay_walk_node.csst_chk_ch:
    cmp w2, #0
    b.mi lay_walk_node.generic_block
    sxtw x8, w2
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.csst_chk_n
    ldrb w3, [x8, #56]    // movzx ecx, byte [rax + NODE_STYLE_DISPLAY]
    cmp w3, #7    // cmp ecx, DISPLAY_TABLE_ROW
    b.eq lay_walk_node.csst_real_tbl
    cmp w3, #8    // cmp ecx, DISPLAY_TABLE_CELL
    b.eq lay_walk_node.csst_real_tbl
lay_walk_node.csst_chk_n:
    ldr w2, [x8, #20]    // mov edx, [rax + NODE_NEXT_SIBLING]
    b lay_walk_node.csst_chk_ch
lay_walk_node.csst_real_tbl:
    mov w0, #0
    call lay_flush_line
    mov w14, #1
    str w14, [x28, #60]
    ldr w0, [x22, #68]    // mov edi, [r13 + NODE_STYLE_M_TOP]
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    str w8, [x28, #64]
// Apply left/right margins
    ldr w8, [x22, #76]    // mov eax, [r13 + NODE_STYLE_M_LEFT]
    ldr w14, [x19, #72]    // add [rbx + LCTX_LEFT_X], eax
    add w14, w14, w8
    str w14, [x19, #72]
    ldr w3, [x22, #80]    // mov ecx, [r13 + NODE_STYLE_M_RIGHT]
    ldr w14, [x19, #76]    // sub [rbx + LCTX_RIGHT_X], ecx
    sub w14, w14, w3
    str w14, [x19, #76]
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    str w8, [x28, #192]    // box_x0
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    sub w3, w3, w8
    str w3, [x28, #196]    // box_w
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #56]
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w8, [x3, #8]    // mov eax, [rcx + LAY_ITEM_COUNT]
    str w8, [x28, #284]    // children_istart
// Optional table bg (width patched to actual table width after cells!)
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.csst_run
    call lay_alloc_item
    cbz x8, lay_walk_node.csst_run
    str w2, [x28, #48]
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    mov w14, #16    // mov dword [rax + LITEM_W], 16
    str w14, [x8, #12]
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.csst_run:
    mov x0, x22
    call lay_layout_css_table    // eax = actual total_table_w
    ldr w2, [x28, #48]
    cmp w2, #0
    b.mi lay_walk_node.after_children
    cmp w8, #0
    b.le lay_walk_node.after_children
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr x1, [x3]    // mov rsi, [rcx + LAY_ITEMS_PTR]
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // mov [rsi + rdx + LITEM_W], eax
    str w8, [x16, #12]
    b lay_walk_node.after_children

// --- CSS display: inline-block / inline-flex (horizontal inline flow + box layout!) ---
lay_walk_node.inline_block_walk:
// Save line cursor & line start indices so inline-block sits cleanly on current horizontal line!
    mov w14, #1    // is_inline_blk = 1
    str w14, [x28, #244]
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x22, #76]    // add eax, [r13 + NODE_STYLE_M_LEFT]
    add w8, w8, w15
    str w8, [x28, #256]    // ib_start_x
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #220]    // saved line y
    ldr w8, [x19, #56]    // mov eax, [rbx + LCTX_LINE_H]
    str w8, [x28, #224]
    ldr w8, [x19, #60]    // mov eax, [rbx + LCTX_LINE_MAX_X]
    str w8, [x28, #228]
    ldr w8, [x19, #64]    // mov eax, [rbx + LCTX_LINE_START_I]
    str w8, [x28, #232]
    ldr w8, [x19, #68]    // mov eax, [rbx + LCTX_LINE_START_H]
    str w8, [x28, #236]
// Compute inline-block width: explicit CE_WIDTH or intrinsic-measured auto width
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x28, #256]
    sub w1, w1, w15
    ldr x4, [x28, #144]
    mov w8, #0
    cbz x4, lay_walk_node.ib_auto_w
    str x1, [x28, #-8]!
    mov x0, x4
    call lay_resolve_width
    ldr x1, [x28], #8
    cmp w8, #0
    b.le lay_walk_node.ib_auto_w
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.ib_chk_wrap
    ldr w15, [x22, #92]    // add eax, [r13 + NODE_STYLE_P_LEFT]
    add w8, w8, w15
    ldr w15, [x22, #96]    // add eax, [r13 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x4, #112]    // add eax, [r8 + CE_BR_W]
    add w8, w8, w15
lay_walk_node.ib_chk_wrap:
// Wrap to next line if doesn't fit on current line
    ldr w3, [x28, #256]
    ldr w15, [x19, #72]    // cmp ecx, [rbx + LCTX_LEFT_X]
    cmp w3, w15
    b.le lay_walk_node.ib_set_bounds
    add w2, w3, w8
    ldr w15, [x19, #76]    // cmp edx, [rbx + LCTX_RIGHT_X]
    cmp w2, w15
    b.le lay_walk_node.ib_set_bounds
    str x8, [x28, #-8]!
    mov w0, #0
    call lay_flush_line
    ldr x8, [x28], #8
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    ldr w15, [x22, #76]    // add ecx, [r13 + NODE_STYLE_M_LEFT]
    add w3, w3, w15
    str w3, [x28, #256]
    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    str w3, [x28, #220]
    str wzr, [x28, #224]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x28, #228]
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    str w2, [x28, #232]
    ldr w2, [x3, #24]    // mov edx, [rcx + LAY_HIT_COUNT]
    str w2, [x28, #236]
    b lay_walk_node.ib_set_bounds
lay_walk_node.ib_auto_w:
// Measure intrinsic width for auto-width inline-block / inline-flex / button
    str x1, [x28, #-8]!
    mov w0, w21
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub esi, [rbx + LCTX_LEFT_X]
    sub w1, w1, w15
    mov w2, #0
    call lay_measure_intrinsic_w    // eax = max_w
    ldr x1, [x28], #8
    str w8, [x28, #116]    // save measured_max_w
// If mid-line and it won't fit on current line, flush line cleanly!
    ldr w3, [x28, #256]
    ldr w15, [x19, #72]    // cmp ecx, [rbx + LCTX_LEFT_X]
    cmp w3, w15
    b.le lay_walk_node.ib_auto_rem
    cmp w8, w1
    b.le lay_walk_node.ib_auto_rem
    mov w0, #0
    call lay_flush_line
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    ldr w15, [x22, #76]    // add ecx, [r13 + NODE_STYLE_M_LEFT]
    add w3, w3, w15
    str w3, [x28, #256]
    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    str w3, [x28, #220]
    str wzr, [x28, #224]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x28, #228]
    ldr x3, [x19, #16]    // mov rcx, [rbx + LCTX_LAY]
    ldr w2, [x3, #8]    // mov edx, [rcx + LAY_ITEM_COUNT]
    str w2, [x28, #232]
    ldr w2, [x3, #24]    // mov edx, [rcx + LAY_HIT_COUNT]
    str w2, [x28, #236]
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x28, #256]
    sub w1, w1, w15
lay_walk_node.ib_auto_rem:
// CSS2.1 §10.3.9 shrink-to-fit: cap auto-width inline-block & inline-flex to min(max_w, avail_w)!
    mov w8, w1
    ldr w3, [x28, #116]
    cmp w3, #0
    b.le lay_walk_node.ib_auto_min
    cmp w3, w8
    b.ge lay_walk_node.ib_auto_min
    mov w8, w3
lay_walk_node.ib_auto_min:
    cmp w8, #16
    b.ge lay_walk_node.ib_set_bounds
    mov w8, #16
lay_walk_node.ib_set_bounds:
    ldr w3, [x28, #256]
    str w3, [x19, #72]    // mov [rbx + LCTX_LEFT_X], ecx
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
    str w3, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], ecx
    add w2, w3, w8
    str w2, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edx
    str wzr, [x19, #56]    // mov dword [rbx + LCTX_LINE_H], 0
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.check_box_bg

// --- <object> (Acid2 nested <object> fallback + data:image/ PNG/GIF support!) ---
lay_walk_node.tag_object:
// Check "data" attribute
    mov x0, x19
    mov w1, w21
    adrp x2, str_data
    add x2, x2, :lo12:str_data
    mov w3, #4
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.obj_fallback
// Try decoding data:image/... URI!
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    call lay_load_data_uri_image
    cmp w8, #0
    b.mi lay_walk_node.obj_fallback    // not a valid decodable image -> render fallback inner children!
    mov w24, w8    // decoded img_idx!
    str w24, [x22, #100]    // mov [r13 + NODE_IMG_INDEX], r15d
// Emit optional inline CSS background/padding/border around decoded object image
// (e.g. Acid2 #eyes-a object object object: border-right + padding + fixed bg!)
    ldr x4, [x28, #144]
    ldr x8, [x19, #40]    // mov rax, [rbx + LCTX_IMAGES]
    mov x13, #48    // imul rcx, r15, IMG_SIZE
    mul x3, x24, x13
    add x8, x8, x3
    ldr w5, [x8, #16]    // mov r9d, [rax + IMG_WIDTH]
    ldr w9, [x8, #20]    // mov r10d, [rax + IMG_HEIGHT]
// Compute inline box outer x/w/h including padding & per-side borders
    ldr w3, [x19, #48]    // mov ecx, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    mov w1, w5
    ldr w15, [x22, #92]    // add esi, [r13 + NODE_STYLE_P_LEFT]
    add w1, w1, w15
    ldr w15, [x22, #96]    // add esi, [r13 + NODE_STYLE_P_RIGHT]
    add w1, w1, w15
    cbz x4, lay_walk_node.obj_no_bdr
    ldr w15, [x4, #120]    // add esi, [r8 + CE_BL_W]
    add w1, w1, w15
    ldr w15, [x4, #112]    // add esi, [r8 + CE_BR_W]
    add w1, w1, w15
lay_walk_node.obj_no_bdr:
// If parent align is right (e.g. #eyes-a { text-align: right }), place nicely inside box
    stp x9, x5, [x28, #-16]!
    stp x2, x3, [x28, #-16]!
    str x1, [x28, #-8]!
// Optional background-image (e.g. 2x2 yellow fixed pattern!)
    cbz x4, lay_walk_node.obj_img_only
    ldr w14, [x4, #152]    // cmp dword [r8 + CE_BG_URL_LEN], 0
    cmp w14, #0
    b.le lay_walk_node.obj_chk_br
    ldr x0, [x4, #144]    // mov rdi, [r8 + CE_BG_URL_PTR]
    ldr w1, [x4, #152]    // mov esi, [r8 + CE_BG_URL_LEN]
    str x4, [x28, #-8]!
    call lay_load_data_uri_image
    ldr x4, [x28], #8
    cmp w8, #0
    b.mi lay_walk_node.obj_chk_br
    stp x4, x8, [x28, #-16]!
    call lay_alloc_item
    ldp x4, x10, [x28], #16
    cbz x8, lay_walk_node.obj_chk_br
    mov w14, #9    // mov dword [rax + LITEM_KIND], LKIND_BG_IMAGE
    str w14, [x8]
    ldr w3, [x28, #16]    // box_x
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w2, [x28, #8]    // box_y
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    ldr w1, [x28]    // box_w
    str w1, [x8, #12]    // mov [rax + LITEM_W], esi
    ldr w0, [x28, #24]    // img_h
    str w0, [x8, #16]    // mov [rax + LITEM_H], edi
    str w10, [x8, #40]    // mov [rax + LITEM_LEN], r11d
    ldr w3, [x4, #156]    // mov ecx, [r8 + CE_BG_POS_X]
    str w3, [x8, #20]    // mov [rax + LITEM_FG], ecx
    ldr w3, [x4, #160]    // mov ecx, [r8 + CE_BG_POS_Y]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    ldr w3, [x4, #80]    // mov ecx, [r8 + CE_POS_MASK]
    and w3, w3, #0x300    // and ecx, (CEPM_BG_FIXED | CEPM_BG_NOREPEAT)
    orr w3, w3, #0x200000    // or ecx, LFLAG_INLINE_FG
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.obj_chk_br:
// Optional right border (e.g. border-right: solid 1em black)
    ldr w0, [x4, #112]    // mov edi, [r8 + CE_BR_W]
    cmp w0, #0
    b.le lay_walk_node.obj_img_only
    ldr w1, [x4, #128]    // mov esi, [r8 + CE_BR_COL]
    tst w1, #0xff000000
    b.eq lay_walk_node.obj_img_only
    stp x1, x0, [x28, #-16]!
    call lay_alloc_item
    ldp x1, x0, [x28], #16
    cbz x8, lay_walk_node.obj_img_only
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #16]    // box_x
    ldr w15, [x28]    // + box_w
    add w3, w3, w15
    sub w3, w3, w0    // - br_w
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w2, [x28, #8]    // box_y
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    ldr w3, [x28, #24]    // img_h
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    str w1, [x8, #24]    // mov [rax + LITEM_BG], esi
    mov w14, #0x200000    // mov dword [rax + LITEM_FLAGS], LFLAG_INLINE_FG
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.obj_img_only:
    ldr x1, [x28], #8    // total_box_w
    ldr x2, [x28], #8    // box_y
    ldr x3, [x28], #8    // box_x
    ldr x9, [x28], #8    // img_h
    ldr x5, [x28], #8    // img_w
// Emit the decoded object image at (box_x + p_left + bl_w, box_y)
    stp x9, x5, [x28, #-16]!
    stp x3, x1, [x28, #-16]!
    str x2, [x28, #-8]!
    call lay_alloc_item
    ldp x2, x3, [x28], #16
    ldp x1, x9, [x28], #16
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #3    // mov dword [rax + LITEM_KIND], LKIND_IMAGE
    str w14, [x8]
    ldr w15, [x22, #92]    // add ecx, [r13 + NODE_STYLE_P_LEFT]
    add w3, w3, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.obj_ix_ok
    ldr w15, [x4, #120]    // add ecx, [r8 + CE_BL_W]
    add w3, w3, w15
lay_walk_node.obj_ix_ok:
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w5, [x8, #12]    // mov [rax + LITEM_W], r9d
    str w9, [x8, #16]    // mov [rax + LITEM_H], r10d
    str w24, [x8, #40]    // mov [rax + LITEM_LEN], r15d
    mov w14, #0x200000    // mov dword [rax + LITEM_FLAGS], LFLAG_INLINE_FG
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
// Advance inline cursor by total_box_w
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], esi
    add w14, w14, w1
    str w14, [x19, #48]
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.obj_lh
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.obj_lh:
    ldr w15, [x19, #56]    // cmp r10d, [rbx + LCTX_LINE_H]
    cmp w9, w15
    b.le lay_walk_node.restore_ctx
    str w9, [x19, #56]    // mov [rbx + LCTX_LINE_H], r10d
    b lay_walk_node.restore_ctx

lay_walk_node.obj_fallback:
// Fallback: walk inner children of <object> (standard HTML4/HTML5 behavior!)
    b lay_walk_node.inline_walk

// --- <br> ---
lay_walk_node.tag_br:
    mov w0, #1
    call lay_flush_line
    b lay_walk_node.restore_ctx

// --- <hr> ---
lay_walk_node.tag_hr:
    mov w0, #0
    call lay_flush_line
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 8
    add w14, w14, #8
    str w14, [x19, #52]
    call lay_alloc_item
    cbz x8, lay_walk_node.hr_done
    mov w14, #4    // mov dword [rax + LITEM_KIND], LKIND_HLINE
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    sub w1, w1, w3
    str w1, [x8, #12]    // mov [rax + LITEM_W], esi
    mov w14, #1    // mov dword [rax + LITEM_H], 1
    str w14, [x8, #16]
    movz w14, #0xd7de    // mov dword [rax + LITEM_FG], COL_BORDER_LIGHT
    movk w14, #0xffd0, lsl #16
    str w14, [x8, #20]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.hr_done:
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 9
    add w14, w14, #9
    str w14, [x19, #52]
    b lay_walk_node.restore_ctx

// --- <center> ---
lay_walk_node.tag_center:
    mov w0, #0
    call lay_flush_line
    mov w14, #1    // mov dword [rbx + LCTX_ALIGN], ALIGN_CENTER
    str w14, [x19, #100]
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.walk_children

// --- <a> ---
lay_walk_node.tag_a:
// Link color/underline/node already initialized in .st_link_pre
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
// Prevent adjacent <a><a> siblings with zero gap from mashing together
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.inline_walk
    ldr w3, [x22, #76]    // mov ecx, [r13 + NODE_STYLE_M_LEFT]
    ldr w15, [x22, #92]    // add ecx, [r13 + NODE_STYLE_P_LEFT]
    add w3, w3, w15
    cmp w3, #0
    b.gt lay_walk_node.inline_walk
    ldr x2, [x19, #16]    // mov rdx, [rbx + LCTX_LAY]
    ldr w3, [x2, #24]    // mov ecx, [rdx + LAY_HIT_COUNT]
    ldr w15, [x19, #68]    // cmp ecx, [rbx + LCTX_LINE_START_H]
    cmp w3, w15
    b.le lay_walk_node.inline_walk
    sub w3, w3, #1
    lsl x3, x3, #5
    ldr x15, [x2, #16]    // add rcx, [rdx + LAY_HITS_PTR]
    add x3, x3, x15
    ldr w14, [x3]    // cmp dword [rcx + HIT_KIND], HKIND_LINK
    cmp w14, #1
    b.ne lay_walk_node.inline_walk
    ldr w14, [x3, #20]    // cmp [rcx + HIT_NODE_IDX], r12d
    cmp w14, w21
    b.eq lay_walk_node.inline_walk
    ldr w1, [x3, #4]    // mov esi, [rcx + HIT_X]
    ldr w15, [x3, #12]    // add esi, [rcx + HIT_W]
    add w1, w1, w15
    cmp w1, w8
    b.ne lay_walk_node.inline_walk
    ldr w14, [x19, #48]    // add dword [rbx + LCTX_CUR_X], 8
    add w14, w14, #8
    str w14, [x19, #48]
    b lay_walk_node.inline_walk

// --- <b>, <strong> ---
lay_walk_node.tag_b:
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
    b lay_walk_node.inline_walk

// --- <i>, <em> ---
lay_walk_node.tag_i:
    ldr w14, [x19, #168]    // or dword [rbx + LCTX_TSTYLE], TSTYLE_ITALIC
    orr w14, w14, #0x4
    str w14, [x19, #168]
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
    b lay_walk_node.inline_walk

// --- <code> ---
lay_walk_node.tag_code:
    mov w14, #1    // mov dword [rbx + LCTX_IN_CODE], 1
    str w14, [x19, #124]
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
    b lay_walk_node.inline_walk

// --- <details> (if no open attribute, render ONLY its <summary> child!) ---
lay_walk_node.tag_details:
    mov x0, x19
    mov w1, w21
    adrp x2, str_open
    add x2, x2, :lo12:str_open
    mov w3, #4
    mov w4, #0
    mov w5, #0
    call lay_get_attr
    cbnz w8, lay_walk_node.tag_summary
    mov w14, #1    // is_details_closed = 1
    str w14, [x28, #332]
lay_walk_node.tag_summary:
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE
    cmp w14, #2
    b.eq lay_walk_node.inline_walk
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_INLINE_BLOCK
    cmp w14, #3
    b.eq lay_walk_node.inline_block_walk
    b lay_walk_node.generic_block

// --- CSS Flexbox Container (display: flex / inline-flex) ---
lay_walk_node.tag_flex:
    mov w14, #1    // container_mode = flex
    str w14, [x28, #324]
    b lay_walk_node.generic_block

lay_walk_node.tag_inline_flex:
    mov w14, #1    // container_mode = flex
    str w14, [x28, #324]
    b lay_walk_node.inline_block_walk

// --- CSS Grid Container (display: grid) ---
lay_walk_node.tag_grid:
    mov w14, #2    // container_mode = grid
    str w14, [x28, #324]
    b lay_walk_node.generic_block

// --- <h1> ---
lay_walk_node.tag_h1:
    mov w0, #0
    call lay_flush_line
    ldr x4, [x28, #144]
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cbz x4, lay_walk_node.h1_def_mt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MT_SET
    tst w14, #0x8000
    b.ne lay_walk_node.h1_mt_ok
lay_walk_node.h1_def_mt:
    cbnz w8, lay_walk_node.h1_mt_ok
    mov w8, #12
lay_walk_node.h1_mt_ok:
    mov w0, w8
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr x4, [x28, #144]
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cbz x4, lay_walk_node.h1_def_mb
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MB_SET
    tst w14, #0x10000
    b.ne lay_walk_node.h1_mb_ok
lay_walk_node.h1_def_mb:
    cbnz w8, lay_walk_node.h1_mb_ok
    mov w8, #8
lay_walk_node.h1_mb_ok:
    str w8, [x28, #64]
// Honor CSS font-size / font-weight overrides on <h1>!
    ldrb w14, [x22, #60]    // cmp byte [r13 + NODE_STYLE_SCALE], 2
    cmp w14, #2
    b.ne lay_walk_node.h1_sc1
    mov w14, #2    // mov dword [rbx + LCTX_SCALE], 2
    str w14, [x19, #96]
    b lay_walk_node.h1_wt
lay_walk_node.h1_sc1:
    mov w14, #1    // mov dword [rbx + LCTX_SCALE], 1
    str w14, [x19, #96]
lay_walk_node.h1_wt:
    ldrb w8, [x22, #57]    // movzx eax, byte [r13 + NODE_STYLE_WEIGHT]
    str w8, [x19, #88]    // mov [rbx + LCTX_BOLD], eax
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.gb_flt_check

// --- <h2>..<h6> ---
lay_walk_node.tag_h2_6:
    mov w0, #0
    call lay_flush_line
    ldr x4, [x28, #144]
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cbz x4, lay_walk_node.h2_def_mt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MT_SET
    tst w14, #0x8000
    b.ne lay_walk_node.h2_mt_ok
lay_walk_node.h2_def_mt:
    cbnz w8, lay_walk_node.h2_mt_ok
    mov w8, #10
lay_walk_node.h2_mt_ok:
    mov w0, w8
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr x4, [x28, #144]
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cbz x4, lay_walk_node.h2_def_mb
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MB_SET
    tst w14, #0x10000
    b.ne lay_walk_node.h2_mb_ok
lay_walk_node.h2_def_mb:
    cbnz w8, lay_walk_node.h2_mb_ok
    mov w8, #6
lay_walk_node.h2_mb_ok:
    str w8, [x28, #64]
    ldrb w8, [x22, #57]    // movzx eax, byte [r13 + NODE_STYLE_WEIGHT]
    str w8, [x19, #88]    // mov [rbx + LCTX_BOLD], eax
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.gb_flt_check

// --- <p> ---
lay_walk_node.tag_p:
    mov w0, #0
    call lay_flush_line
    ldrb w3, [x22, #59]    // movzx ecx, byte [r13 + NODE_STYLE_ALIGN]
    cbz w3, lay_walk_node.p_mt_chk
    str w3, [x19, #100]    // mov [rbx + LCTX_ALIGN], ecx
lay_walk_node.p_mt_chk:
    ldr x4, [x28, #144]
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cbz x4, lay_walk_node.p_def_mt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MT_SET
    tst w14, #0x8000
    b.ne lay_walk_node.p_mt
lay_walk_node.p_def_mt:
    cbnz w8, lay_walk_node.p_mt
    mov w8, #6
lay_walk_node.p_mt:
    mov w0, w8
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr x4, [x28, #144]
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cbz x4, lay_walk_node.p_def_mb
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MB_SET
    tst w14, #0x10000
    b.ne lay_walk_node.p_mb
lay_walk_node.p_def_mb:
    cbnz w8, lay_walk_node.p_mb
    mov w8, #8
lay_walk_node.p_mb:
    str w8, [x28, #64]
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.gb_flt_check

// --- <ul> / <ol> ---
lay_walk_node.tag_ul:
    mov w0, #0
    call lay_flush_line
    ldr x4, [x28, #144]
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cbz x4, lay_walk_node.ul_def_mt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MT_SET
    tst w14, #0x8000
    b.ne lay_walk_node.ul_mt_ok
lay_walk_node.ul_def_mt:
    mov w8, #4
lay_walk_node.ul_mt_ok:
    mov w0, w8
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.ul_def_pl
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_PL_SET
    tst w14, #0x80000
    b.eq lay_walk_node.ul_def_pl
    ldr w8, [x22, #92]    // mov eax, [r13 + NODE_STYLE_P_LEFT]
    ldr w14, [x19, #72]    // add [rbx + LCTX_LEFT_X], eax
    add w14, w14, w8
    str w14, [x19, #72]
    b lay_walk_node.ul_pl_ok
lay_walk_node.ul_def_pl:
    ldr w14, [x19, #72]    // add dword [rbx + LCTX_LEFT_X], 20
    add w14, w14, #20
    str w14, [x19, #72]
lay_walk_node.ul_pl_ok:
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    mov w14, #1    // mov dword [rbx + LCTX_LIST_TYPE], 1
    str w14, [x19, #112]
    mov w14, #1
    str w14, [x28, #60]
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cbz x4, lay_walk_node.ul_def_mb
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MB_SET
    tst w14, #0x10000
    b.ne lay_walk_node.ul_mb_ok
lay_walk_node.ul_def_mb:
    mov w8, #4
lay_walk_node.ul_mb_ok:
    str w8, [x28, #64]
    b lay_walk_node.check_box_bg

lay_walk_node.tag_ol:
    mov w0, #0
    call lay_flush_line
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 4
    add w14, w14, #4
    str w14, [x19, #52]
    ldr w14, [x19, #72]    // add dword [rbx + LCTX_LEFT_X], 24
    add w14, w14, #24
    str w14, [x19, #72]
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    mov w14, #2    // mov dword [rbx + LCTX_LIST_TYPE], 2
    str w14, [x19, #112]
    mov w14, #1    // mov dword [rbx + LCTX_LIST_NUM], 1
    str w14, [x19, #116]
    mov w14, #1
    str w14, [x28, #60]
    mov w14, #4
    str w14, [x28, #64]
    b lay_walk_node.walk_children

// --- <li> ---
lay_walk_node.tag_li:
// Respect CSS display: inline / inline-block / table-cell on <li>
    ldrb w8, [x22, #56]    // movzx eax, byte [r13 + NODE_STYLE_DISPLAY]
    cmp w8, #2    // cmp eax, DISPLAY_INLINE
    b.eq lay_walk_node.li_inline
    cmp w8, #3    // cmp eax, DISPLAY_INLINE_BLOCK
    b.eq lay_walk_node.inline_block_walk
    cmp w8, #8    // cmp eax, DISPLAY_TABLE_CELL
    b.eq lay_walk_node.generic_block
// Suppress bullet if list-style: none, explicit display: block, or inside display:table!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.li_chk_lt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_LIST_NONE
    tst w14, #0x80
    b.ne lay_walk_node.generic_block
lay_walk_node.li_chk_lt:
    // cmp dword [rbx + LCTX_LIST_TYPE], 0
    ldr w14, [x19, #112]
    cbz w14, lay_walk_node.generic_block
    mov w0, #0
    call lay_flush_line
    mov w14, #1
    str w14, [x28, #60]
    mov w14, #2
    str w14, [x28, #64]
    ldr w14, [x19, #112]    // cmp dword [rbx + LCTX_LIST_TYPE], 2
    cmp w14, #2
    b.eq lay_walk_node.li_ordered
// Unordered bullet "* "
    adrp x0, str_bullet
    add x0, x0, :lo12:str_bullet
    mov w1, #2
    mov w2, w21
    call lay_emit_text_slice
    b lay_walk_node.walk_children
lay_walk_node.li_inline:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.inline_walk
    ldr w3, [x22, #76]    // mov ecx, [r13 + NODE_STYLE_M_LEFT]
    ldr w15, [x22, #92]    // add ecx, [r13 + NODE_STYLE_P_LEFT]
    add w3, w3, w15
    cmp w3, #0
    b.gt lay_walk_node.inline_walk
    ldr w14, [x19, #48]    // add dword [rbx + LCTX_CUR_X], 8
    add w14, w14, #8
    str w14, [x19, #48]
    b lay_walk_node.inline_walk
lay_walk_node.li_ordered:
    ldr w8, [x19, #116]    // mov eax, [rbx + LCTX_LIST_NUM]
// Increment parent's list_num on saved stack copy too!
    mov w3, w8
    add w3, w3, #1
    str w3, [x28, #44]    // saved LCTX_LIST_NUM is at offset 116-72 = 44!
    cmp w8, #1
    b.lt lay_walk_node.li_ol_fb
    cmp w8, #20
    b.gt lay_walk_node.li_ol_fb
    sub w8, w8, #1
    lsl w8, w8, #2
    adrp x0, ol_prefixes
    add x0, x0, :lo12:ol_prefixes
    add x0, x0, x8
    mov w1, #4
    mov w2, w21
    call lay_emit_text_slice
    b lay_walk_node.walk_children
lay_walk_node.li_ol_fb:
    adrp x0, str_ol_fallback
    add x0, x0, :lo12:str_ol_fallback
    mov w1, #2
    mov w2, w21
    call lay_emit_text_slice
    b lay_walk_node.walk_children

// --- <pre> ---
lay_walk_node.tag_pre:
    mov w0, #0
    call lay_flush_line
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 6
    add w14, w14, #6
    str w14, [x19, #52]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #56]    // box_start_y
// Emit background box + border (heights patched after children)
    call lay_alloc_item
    cbz x8, lay_walk_node.pre_no_bg
    str w2, [x28, #48]
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    mov w14, #20    // mov dword [rax + LITEM_H], 20
    str w14, [x8, #16]
    movz w14, #0xf4f6    // mov dword [rax + LITEM_BG], COL_CODE_BG
    movk w14, #0xfff3, lsl #16
    str w14, [x8, #24]
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbnz w3, lay_walk_node.pre_rad
    mov w3, #6
lay_walk_node.pre_rad:
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.pre_border
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
lay_walk_node.pre_border:
    call lay_alloc_item
    cbz x8, lay_walk_node.pre_no_bg
    str w2, [x28, #52]
    mov w14, #7    // mov dword [rax + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    mov w14, #20    // mov dword [rax + LITEM_H], 20
    str w14, [x8, #16]
    movz w14, #0xd7de    // mov dword [rax + LITEM_FG], COL_BORDER_LIGHT
    movk w14, #0xffd0, lsl #16
    str w14, [x8, #20]
lay_walk_node.pre_no_bg:
    ldr w14, [x19, #72]    // add dword [rbx + LCTX_LEFT_X], 12
    add w14, w14, #12
    str w14, [x19, #72]
    ldr w14, [x19, #76]    // sub dword [rbx + LCTX_RIGHT_X], 12
    sub w14, w14, #12
    str w14, [x19, #76]
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 8
    add w14, w14, #8
    str w14, [x19, #52]
    mov w14, #1    // mov dword [rbx + LCTX_IN_PRE], 1
    str w14, [x19, #104]
    mov w14, #1    // mov dword [rbx + LCTX_IN_CODE], 1
    str w14, [x19, #124]
    mov w14, #1
    str w14, [x28, #60]
    mov w14, #8    // p_bot
    str w14, [x28, #68]
    mov w14, #6    // m_bot
    str w14, [x28, #64]
    b lay_walk_node.walk_children

// --- <blockquote> ---
lay_walk_node.tag_blockquote:
// If author CSS styled this blockquote (border, float, abs/fixed pos, or explicit width),
// render it as a normal CSS block box without hardcoded UA blue accent bar!
    ldr w8, [x22, #36]    // mov eax, [r13 + NODE_FLAGS]
    movz w13, #0x8    // test eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_POS_ABS | NFLAG_POS_FIXED)
    movk w13, #0xb, lsl #16
    tst w8, w13
    b.ne lay_walk_node.generic_block
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.bq_ua
    ldr w8, [x4, #140]    // mov eax, [r8 + CE_BDR_STYLE_MASK]
    ldr w15, [x4]    // or eax, [r8 + CE_WIDTH]
    orr w8, w8, w15
    ldr w15, [x4, #4]    // or eax, [r8 + CE_HEIGHT]
    orr w8, w8, w15
    cbnz w8, lay_walk_node.generic_block
lay_walk_node.bq_ua:
    mov w0, #0
    call lay_flush_line
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 6
    add w14, w14, #6
    str w14, [x19, #52]
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    str w8, [x28, #56]
    call lay_alloc_item
    cbz x8, lay_walk_node.bq_no_bg
    str w2, [x28, #48]
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    mov w14, #20    // mov dword [rax + LITEM_H], 20
    str w14, [x8, #16]
    movz w14, #0xf8fa    // mov dword [rax + LITEM_BG], COL_QUOTE_BG
    movk w14, #0xfff6, lsl #16
    str w14, [x8, #24]
// 4px left accent bar (stored in border_item_idx so height gets patched too!)
    call lay_alloc_item
    cbz x8, lay_walk_node.bq_no_bg
    str w2, [x28, #52]
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    mov w14, #4    // mov dword [rax + LITEM_W], 4
    str w14, [x8, #12]
    mov w14, #20    // mov dword [rax + LITEM_H], 20
    str w14, [x8, #16]
    movz w14, #0x69da    // mov dword [rax + LITEM_BG], COL_LINK_BLUE
    movk w14, #0xff09, lsl #16
    str w14, [x8, #24]
lay_walk_node.bq_no_bg:
    ldr w14, [x19, #72]    // add dword [rbx + LCTX_LEFT_X], 16
    add w14, w14, #16
    str w14, [x19, #72]
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w14, [x19, #52]    // add dword [rbx + LCTX_CUR_Y], 6
    add w14, w14, #6
    str w14, [x19, #52]
    mov w14, #1
    str w14, [x28, #60]
    mov w14, #6
    str w14, [x28, #68]
    mov w14, #6
    str w14, [x28, #64]
    b lay_walk_node.walk_children

// --- <table> ---
lay_walk_node.tag_table:
    mov w0, #0
    call lay_flush_line
    ldr x4, [x28, #144]
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cbz x4, lay_walk_node.tbl_def_mt
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MT_SET
    tst w14, #0x8000
    b.ne lay_walk_node.tbl_mt_ok
lay_walk_node.tbl_def_mt:
// Only add legacy 2px top margin on unstyled borderless HTML tables
    mov w8, #0
    cbz x4, lay_walk_node.tbl_m2
    ldr w3, [x4, #108]    // mov ecx, [r8 + CE_BT_W]
    ldr w15, [x4, #112]    // or ecx, [r8 + CE_BR_W]
    orr w3, w3, w15
    ldr w15, [x4, #116]    // or ecx, [r8 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x4, #120]    // or ecx, [r8 + CE_BL_W]
    orr w3, w3, w15
    cbnz w3, lay_walk_node.tbl_mt_ok
lay_walk_node.tbl_m2:
    mov w8, #2
lay_walk_node.tbl_mt_ok:
    mov w0, w8
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr x4, [x28, #144]
// If inside <center> (saved parent align at [rsp+28] == ALIGN_CENTER), inset table to ~85% centered width
    ldr w14, [x28, #28]    // cmp dword [rsp + 28], ALIGN_CENTER
    cmp w14, #1
    b.ne lay_walk_node.tbl_no_center
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub eax, [rbx + LCTX_LEFT_X]
    sub w8, w8, w15
    cmp w8, #500
    b.lt lay_walk_node.tbl_no_center
    lsr w8, w8, #4    // ~6.25% inset each side (~87.5% width)
    ldr w14, [x19, #72]    // add [rbx + LCTX_LEFT_X], eax
    add w14, w14, w8
    str w14, [x19, #72]
    ldr w14, [x19, #76]    // sub [rbx + LCTX_RIGHT_X], eax
    sub w14, w14, w8
    str w14, [x19, #76]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
lay_walk_node.tbl_no_center:
    str wzr, [x19, #100]    // mov dword [rbx + LCTX_ALIGN], ALIGN_LEFT
    mov w14, #1
    str w14, [x28, #60]
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cbz x4, lay_walk_node.tbl_def_mb
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MB_SET
    tst w14, #0x10000
    b.ne lay_walk_node.tbl_mb_ok
lay_walk_node.tbl_def_mb:
    mov w8, #4
lay_walk_node.tbl_mb_ok:
    str w8, [x28, #64]
// Extract column widths from table's first <tr> (inside <thead> or direct child) for CSS table-layout:fixed!
    adrp x16, g_tbl_col_cnt
    ldr w8, [x16, :lo12:g_tbl_col_cnt]
    orr w8, w8, #0x80000000    // mark that this <table> node owns g_tbl_col_cnt restore
    str w8, [x28, #344]
    adrp x16, g_tbl_col_cnt
    str wzr, [x16, :lo12:g_tbl_col_cnt]
    ldr w2, [x22, #12]    // mov edx, [r13 + NODE_FIRST_CHILD]
lay_walk_node.tbl_find_tr:
    cmp w2, #0
    b.mi lay_walk_node.check_box_bg
    sxtw x8, w2
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w14, [x8]    // cmp dword [rax + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.tbl_ft_next
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_TR
    cmp w14, #33
    b.eq lay_walk_node.tbl_got_tr
// Descend 1 level into <thead> / <tbody> (TAG_UNKNOWN)
    ldr w3, [x8, #12]    // mov ecx, [rax + NODE_FIRST_CHILD]
lay_walk_node.tbl_sub_tr:
    cmp w3, #0
    b.mi lay_walk_node.tbl_ft_next
    sxtw x4, w3
    lsl x4, x4, #7
    ldr x15, [x19, #24]    // add r8, [rbx + LCTX_NODES]
    add x4, x4, x15
    ldr w14, [x4]    // cmp dword [r8 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.tbl_st_n
    ldr w14, [x4, #4]    // cmp dword [r8 + NODE_TAG_ID], TAG_TR
    cmp w14, #33
    b.eq lay_walk_node.tbl_got_tr_sub
lay_walk_node.tbl_st_n:
    ldr w3, [x4, #20]    // mov ecx, [r8 + NODE_NEXT_SIBLING]
    b lay_walk_node.tbl_sub_tr
lay_walk_node.tbl_got_tr_sub:
    mov x8, x4
lay_walk_node.tbl_got_tr:
// Collect CE_WIDTH of visible <th>/<td> children of first <tr> into g_tbl_col_spec[]
    ldr w3, [x8, #12]    // mov ecx, [rax + NODE_FIRST_CHILD]
    mov w1, #0    // col_i = 0
lay_walk_node.tbl_col_loop:
    cmp w3, #0
    b.mi lay_walk_node.tbl_col_done
    cmp w1, #12
    b.ge lay_walk_node.tbl_col_done
    sxtw x4, w3
    lsl x4, x4, #7
    ldr x15, [x19, #24]    // add r8, [rbx + LCTX_NODES]
    add x4, x4, x15
    ldr w14, [x4]    // cmp dword [r8 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_walk_node.tbl_cn
    // cmp byte [r8 + NODE_STYLE_DISPLAY], DISPLAY_NONE
    ldrb w14, [x4, #56]
    cbz w14, lay_walk_node.tbl_cn
    ldr w14, [x4, #36]    // test dword [r8 + NODE_FLAGS], NFLAG_HIDDEN
    tst w14, #0x1
    b.ne lay_walk_node.tbl_cn
    ldr w0, [x4, #4]    // mov edi, [r8 + NODE_TAG_ID]
    cmp w0, #34    // cmp edi, TAG_TH
    b.eq lay_walk_node.tbl_c_add
    cmp w0, #35    // cmp edi, TAG_TD
    b.ne lay_walk_node.tbl_cn
lay_walk_node.tbl_c_add:
    stp x1, x3, [x28, #-16]!
    str x4, [x28, #-8]!
    mov w0, w3
    call css_get_ext
    ldp x4, x1, [x28], #16
    ldr x3, [x28], #8
    mov w2, #0
    cbz x8, lay_walk_node.tbl_c_st
    ldr w2, [x8]    // mov edx, [rax + CE_WIDTH]
lay_walk_node.tbl_c_st:
    adrp x5, g_tbl_col_spec
    add x5, x5, :lo12:g_tbl_col_spec
    str w2, [x5, x1, lsl #2]
    add w1, w1, #1
lay_walk_node.tbl_cn:
    ldr w3, [x4, #20]    // mov ecx, [r8 + NODE_NEXT_SIBLING]
    b lay_walk_node.tbl_col_loop
lay_walk_node.tbl_col_done:
    adrp x16, g_tbl_col_cnt
    str w1, [x16, :lo12:g_tbl_col_cnt]
    b lay_walk_node.check_box_bg
lay_walk_node.tbl_ft_next:
    ldr w2, [x8, #20]    // mov edx, [rax + NODE_NEXT_SIBLING]
    b lay_walk_node.tbl_find_tr

// --- <tr> ---
lay_walk_node.tag_tr:
    mov w0, #0
    call lay_flush_line
// CSS2.1 §17.5: table-row with height:0 !important collapses cleanly with zero visual output!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.tr_vis
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_HEIGHT_ZERO
    tst w14, #0x20
    b.ne lay_walk_node.restore_ctx
lay_walk_node.tr_vis:
// CSS2.1 §17.5.1: padding does not apply to table-row (<tr>)!
    str wzr, [x22, #84]    // mov dword [r13 + NODE_STYLE_P_TOP], 0
    str wzr, [x22, #88]    // mov dword [r13 + NODE_STYLE_P_BOT], 0
    str wzr, [x22, #92]    // mov dword [r13 + NODE_STYLE_P_LEFT], 0
    str wzr, [x22, #96]    // mov dword [r13 + NODE_STYLE_P_RIGHT], 0
    mov w14, #1
    str w14, [x28, #60]
    str wzr, [x28, #64]
// Propagate bgcolor from first <td> child if <tr> itself has no bg (e.g. HN orange header)
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.ne lay_walk_node.tr_chk_nested
    ldr w8, [x22, #12]    // mov eax, [r13 + NODE_FIRST_CHILD]
    cmp w8, #0
    b.mi lay_walk_node.tr_chk_nested
    sxtw x3, w8
    lsl x3, x3, #7
    ldr x15, [x19, #24]    // add rcx, [rbx + LCTX_NODES]
    add x3, x3, x15
    ldrb w14, [x3, #61]    // test byte [rcx + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.tr_chk_nested
    ldr w2, [x3, #52]    // mov edx, [rcx + NODE_STYLE_BG]
    str w2, [x22, #52]    // mov [r13 + NODE_STYLE_BG], edx
    ldrb w14, [x22, #61]    // or byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    orr w14, w14, #0x2
    strb w14, [x22, #61]
lay_walk_node.tr_chk_nested:
// Check if wrapper table row (contains nested <table>) or content row
    mov w0, w21
    call lay_tr_has_nested_table
    cbnz w8, lay_walk_node.check_box_bg
// Content row: emit optional row bg/padding, then lay out cells side-by-side!
    mov w14, #1    // is_tr_row = 1
    str w14, [x28, #112]
    b lay_walk_node.check_box_bg

// --- <td> / <th> ---
lay_walk_node.tag_th:
    mov w14, #1    // mov dword [rbx + LCTX_BOLD], 1
    str w14, [x19, #88]
lay_walk_node.tag_td:
// If cell has colspan >= 2 and no children, add slight horizontal indent (for HN subtext rows)
    ldr w14, [x22, #12]    // cmp dword [r13 + NODE_FIRST_CHILD], -1
    cmn w14, #1
    b.ne lay_walk_node.td_has_kids
    mov x0, x19
    mov w1, w21
    adrp x2, str_colspan
    add x2, x2, :lo12:str_colspan
    mov w3, #7
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.restore_ctx
    ldr w14, [x19, #48]    // add dword [rbx + LCTX_CUR_X], 24
    add w14, w14, #24
    str w14, [x19, #48]
    b lay_walk_node.restore_ctx
lay_walk_node.td_has_kids:
// Respect explicit <td align="center"> (e.g. Google search box cell)
    ldrb w14, [x22, #59]    // cmp byte [r13 + NODE_STYLE_ALIGN], ALIGN_CENTER
    cmp w14, #1
    b.ne lay_walk_node.td_gap
    mov w0, #0
    call lay_flush_line
    mov w14, #1    // mov dword [rbx + LCTX_ALIGN], ALIGN_CENTER
    str w14, [x19, #100]
    mov w14, #1
    str w14, [x28, #60]
    b lay_walk_node.walk_children
lay_walk_node.td_gap:
// If we're already partway along a row, add clean cell gap (8px)
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.walk_children
    ldr w14, [x19, #48]    // add dword [rbx + LCTX_CUR_X], 8
    add w14, w14, #8
    str w14, [x19, #48]
    b lay_walk_node.walk_children

// --- <audio> (compact horizontal audio player controls bar) ---
lay_walk_node.tag_audio:
    mov w4, #380
    mov w5, #40
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub ecx, [rbx + LCTX_LEFT_X]
    sub w3, w3, w15
    cmp w4, w3
    b.le lay_walk_node.aud_emit
    mov w4, w3
lay_walk_node.aud_emit:
// Background pill bar
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    str w5, [x8, #16]    // mov [rax + LITEM_H], r9d
    movz w14, #0x1117    // mov dword [rax + LITEM_BG], 0xFF0D1117
    movk w14, #0xff0d, lsl #16
    str w14, [x8, #24]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

// Progress bar track
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.aud_lbl
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #12
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #29
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    sub w3, w4, #24
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    mov w14, #4    // mov dword [rax + LITEM_H], 4
    str w14, [x8, #16]
    movz w14, #0x293b    // mov dword [rax + LITEM_BG], 0xFF1E293B
    movk w14, #0xff1e, lsl #16
    str w14, [x8, #24]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

// Active blue progress indicator
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.aud_lbl
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #12
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #29
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    mov w3, w4
    lsr w3, w3, #2
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    mov w14, #4    // mov dword [rax + LITEM_H], 4
    str w14, [x8, #16]
    movz w14, #0xbdf8    // mov dword [rax + LITEM_BG], 0xFF38BDF8
    movk w14, #0xff38, lsl #16
    str w14, [x8, #24]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.aud_lbl:
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.vid_adv
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #12
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #8
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    sub w3, w4, #24
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    movz w14, #0xe787    // mov dword [rax + LITEM_FG], COL_CHROME_GREEN
    movk w14, #0xff7e, lsl #16
    str w14, [x8, #20]
    adrp x3, str_audio_bar
    add x3, x3, :lo12:str_audio_bar
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    mov w14, #33    // mov dword [rax + LITEM_LEN], 33
    str w14, [x8, #40]
    mov w14, #1    // mov dword [rax + LITEM_FLAGS], LFLAG_BOLD
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    b lay_walk_node.vid_adv

// --- <video> (VP8 WebM player with play-bar overlay!) ---
lay_walk_node.tag_video:
    ldr w24, [x22, #100]    // mov r15d, [r13 + NODE_IMG_INDEX]
// Default video dimensions 320x200 (or from decoded ImageAsset / MSE frame / HTML attrs)
    mov w4, #320
    mov w5, #200
    cmp w24, #0
    b.pl lay_walk_node.vid_img_dims
// Check if attached MSE stream has a decoded video frame with known dimensions
    stp x5, x4, [x28, #-16]!
    mov w0, w21
    call mse_find_by_node
    ldp x5, x4, [x28], #16
    cmp w8, #0
    b.mi lay_walk_node.vid_attrs
    sub x28, x28, #32
    str xzr, [x28]
    str wzr, [x28, #8]
    str wzr, [x28, #12]
    mov w0, w8
    mov x1, x28
    add x2, x28, #8
    add x3, x28, #12
    call mse_get_video_frame
    cbz w8, lay_walk_node.vid_mse_d_end
    ldr w8, [x28, #8]
    ldr w3, [x28, #12]
    cmp w8, #16
    b.lt lay_walk_node.vid_mse_d_end
    cmp w3, #16
    b.lt lay_walk_node.vid_mse_d_end
    mov w4, w8
    mov w5, w3
lay_walk_node.vid_mse_d_end:
    add x28, x28, #32
    b lay_walk_node.vid_attrs
lay_walk_node.vid_img_dims:
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #80]    // cmp r15d, [rax + DOC_IMAGE_COUNT]
    cmp w24, w15
    b.ge lay_walk_node.vid_attrs
    ldr x8, [x19, #40]    // mov rax, [rbx + LCTX_IMAGES]
    cbz x8, lay_walk_node.vid_attrs
    mov x13, #48    // imul rcx, r15, IMG_SIZE
    mul x3, x24, x13
    add x8, x8, x3
    // cmp dword [rax + IMG_VALID], 0
    ldr w14, [x8, #36]
    cbz w14, lay_walk_node.vid_attrs
    ldr w4, [x8, #16]    // mov r8d, [rax + IMG_WIDTH]
    ldr w5, [x8, #20]    // mov r9d, [rax + IMG_HEIGHT]
lay_walk_node.vid_attrs:
// Check optional HTML width / height attributes
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    mov w1, w21
    adrp x2, str_width
    add x2, x2, :lo12:str_width
    mov w3, #5
    add x4, x28, #88
    add x5, x28, #96
    call lay_get_attr
    ldp x5, x4, [x28], #16
    cbz w8, lay_walk_node.vid_chk_h
    stp x5, x4, [x28, #-16]!
    ldr x0, [x28, #88]
    ldr w1, [x28, #96]
    add x2, x28, #112
    call dec_to_i64
    ldp x5, x4, [x28], #16
    ldr x8, [x28, #96]
    cmp x8, #32
    b.lt lay_walk_node.vid_chk_h
    cmp x8, #1280
    b.gt lay_walk_node.vid_chk_h
    mov w4, w8
lay_walk_node.vid_chk_h:
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    mov w1, w21
    adrp x2, str_height
    add x2, x2, :lo12:str_height
    mov w3, #6
    add x4, x28, #88
    add x5, x28, #96
    call lay_get_attr
    ldp x5, x4, [x28], #16
    cbz w8, lay_walk_node.vid_clamp
    stp x5, x4, [x28, #-16]!
    ldr x0, [x28, #88]
    ldr w1, [x28, #96]
    add x2, x28, #112
    call dec_to_i64
    ldp x5, x4, [x28], #16
    ldr x8, [x28, #96]
    cmp x8, #32
    b.lt lay_walk_node.vid_clamp
    cmp x8, #1024
    b.gt lay_walk_node.vid_clamp
    mov w5, w8
lay_walk_node.vid_clamp:
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub ecx, [rbx + LCTX_LEFT_X]
    sub w3, w3, w15
    cmp w4, w3
    b.le lay_walk_node.vid_fit
    mov w8, w5
    mul w8, w3, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cbnz w8, lay_walk_node.vid_cl_nz
    mov w8, #1
lay_walk_node.vid_cl_nz:
    mov w4, w3
    mov w5, w8
lay_walk_node.vid_fit:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.vid_emit
    add w8, w8, w4
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.vid_emit
    stp x5, x4, [x28, #-16]!
    mov w0, #0
    call lay_flush_line
    ldp x5, x4, [x28], #16
lay_walk_node.vid_emit:
// Emit video frame (LKIND_IMAGE if decoded, else dark screen rect)
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.restore_ctx
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    str w5, [x8, #16]    // mov [rax + LITEM_H], r9d
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    cmp w24, #0
    b.mi lay_walk_node.vid_chk_mse
    mov w14, #3    // mov dword [rax + LITEM_KIND], LKIND_IMAGE
    str w14, [x8]
    str w24, [x8, #40]    // mov [rax + LITEM_LEN], r15d
    b lay_walk_node.vid_playbar
lay_walk_node.vid_chk_mse:
    stp x4, x8, [x28, #-16]!
    str x5, [x28, #-8]!
    mov w0, w21
    call mse_find_by_node
    mov w3, w8
    ldp x5, x4, [x28], #16
    ldr x8, [x28], #8
    cmp w3, #0
    b.mi lay_walk_node.vid_placeholder
    mov w14, #17    // mov dword [rax + LITEM_KIND], LKIND_MSE_VIDEO
    str w14, [x8]
    str w3, [x8, #40]    // mov [rax + LITEM_LEN], ecx
    b lay_walk_node.vid_playbar
lay_walk_node.vid_placeholder:
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    movz w14, #0x1827    // mov dword [rax + LITEM_BG], 0xFF111827
    movk w14, #0xff11, lsl #16
    str w14, [x8, #24]
lay_walk_node.vid_playbar:
// Sleek dark play-bar overlay along bottom 22px of the video frame
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.vid_adv
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, w5
    sub w2, w2, #22
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    mov w14, #22    // mov dword [rax + LITEM_H], 22
    str w14, [x8, #16]
    movz w14, #0x1117    // mov dword [rax + LITEM_BG], 0xFF0D1117
    movk w14, #0xff0d, lsl #16
    str w14, [x8, #24]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

// Register HKIND_VIDEO_PLAY hit region on bottom play bar
    stp x5, x4, [x28, #-16]!
    mov w0, #13    // mov edi, HKIND_VIDEO_PLAY
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, w5
    sub w2, w2, #22
    mov w3, w4
    mov w4, #22
    mov w5, w24
    cmp w5, #0
    b.pl lay_walk_node.vh_ok
    mov w5, #0
lay_walk_node.vh_ok:
    call lay_add_hit
    ldp x5, x4, [x28], #16

// Check if MP4 H.264 playback state is active for slot r15d
    sub x28, x28, #64
    mov w0, w24
    cmp w0, #0
    b.pl lay_walk_node.vm_call
    mov w0, #0
lay_walk_node.vm_call:
    mov x1, x28
    call mp4_video_get_state
    cbnz w8, lay_walk_node.vid_webm_lbl
// Draw sleek scrubber progress bar along top 3px of play bar!
    ldr w3, [x28, #16]    // dur_ms
    ldr w8, [x28, #12]    // cur_ms
    stp x3, x8, [x28, #-16]!
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    ldp x3, x9, [x28], #16
    cbz x8, lay_walk_node.vid_mp4_txt
    mov x10, x8    // preserve LayoutItem* across div ecx!
    mov w14, #1    // mov dword [r11 + LITEM_KIND], LKIND_RECT
    str w14, [x10]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, w5
    sub w2, w2, #22
    str w1, [x10, #4]    // mov [r11 + LITEM_X], esi
    str w2, [x10, #8]    // mov [r11 + LITEM_Y], edx
    mov w0, w4
    cmp w3, #0
    b.le lay_walk_node.vsc_w
    mov w8, w9
    mul w8, w4, w8
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #8
    b.ge lay_walk_node.vsc_clamp
    mov w8, #8
lay_walk_node.vsc_clamp:
    cmp w8, w4
    b.le lay_walk_node.vsc_set
    mov w8, w4
lay_walk_node.vsc_set:
    mov w0, w8
lay_walk_node.vsc_w:
    str w0, [x10, #12]    // mov [r11 + LITEM_W], edi
    mov w14, #3    // mov dword [r11 + LITEM_H], 3
    str w14, [x10, #16]
    movz w14, #0xa6ff    // mov dword [r11 + LITEM_BG], 0xFF58A6FF
    movk w14, #0xff58, lsl #16
    str w14, [x10, #24]
    str w21, [x10, #48]    // mov [r11 + LITEM_NODE_IDX], r12d
lay_walk_node.vid_mp4_txt:
    ldr w9, [x28]    // playing
    add x28, x28, #64
    stp x5, x4, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #8
    call lay_alloc_item
    add x28, x28, #8
    ldp x9, x5, [x28], #16
    ldr x4, [x28], #8
    cbz x8, lay_walk_node.vid_adv
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #10
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, w5
    sub w2, w2, #18
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    sub w3, w4, #16
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    movz w14, #0xe787    // mov dword [rax + LITEM_FG], COL_CHROME_GREEN
    movk w14, #0xff7e, lsl #16
    str w14, [x8, #20]
    adrp x3, str_mp4_bar
    add x3, x3, :lo12:str_mp4_bar
    cbnz w9, lay_walk_node.vmp_lbl_ok
    adrp x3, str_mp4_paused
    add x3, x3, :lo12:str_mp4_paused
lay_walk_node.vmp_lbl_ok:
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    mov w14, #18    // mov dword [rax + LITEM_LEN], 18
    str w14, [x8, #40]
    mov w14, #1    // mov dword [rax + LITEM_FLAGS], LFLAG_BOLD
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    b lay_walk_node.vid_adv

lay_walk_node.vid_webm_lbl:
    add x28, x28, #64
// Play-bar label "> VP8 WebM (ASM)" in bright emerald green
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.vid_adv
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #10
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, w5
    sub w2, w2, #19
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    sub w3, w4, #16
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    movz w14, #0xe787    // mov dword [rax + LITEM_FG], COL_CHROME_GREEN
    movk w14, #0xff7e, lsl #16
    str w14, [x8, #20]
    stp x4, x8, [x28, #-16]!
    str x5, [x28, #-8]!
    mov w0, w21
    call mse_find_by_node
    mov w2, w8
    ldp x5, x4, [x28], #16
    ldr x8, [x28], #8
    cmp w2, #0
    b.mi lay_walk_node.vid_lbl_webm
    adrp x3, str_mse_bar
    add x3, x3, :lo12:str_mse_bar
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    mov w14, #21    // mov dword [rax + LITEM_LEN], 21
    str w14, [x8, #40]
    b lay_walk_node.vid_lbl_done
lay_walk_node.vid_lbl_webm:
    adrp x3, str_video_bar
    add x3, x3, :lo12:str_video_bar
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    mov w14, #16    // mov dword [rax + LITEM_LEN], 16
    str w14, [x8, #40]
lay_walk_node.vid_lbl_done:
    mov w14, #1    // mov dword [rax + LITEM_FLAGS], LFLAG_BOLD
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

lay_walk_node.vid_adv:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w4
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.vid_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.vid_cx:
    add w8, w8, #8
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    add w8, w5, #8
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.restore_ctx
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    b lay_walk_node.restore_ctx

// --- Inline <svg> (pre-rasterized via svg_render_dom_node into NODE_IMG_INDEX) ---
lay_walk_node.tag_svg:
    ldr w14, [x22, #100]    // cmp dword [r13 + NODE_IMG_INDEX], 0
    cmp w14, #0
    b.lt lay_walk_node.restore_ctx
// Fall through to .tag_img to emit LKIND_IMAGE with exact aspect-ratio scaling!

// --- <img> ---
lay_walk_node.tag_img:
    ldr w24, [x22, #100]    // mov r15d, [r13 + NODE_IMG_INDEX]
    cmp w24, #0
    b.pl lay_walk_node.img_have_idx
// Check for inline data:image/png;base64,... or data:image/gif;base64,... src!
    mov x0, x19
    mov w1, w21
    adrp x2, str_src
    add x2, x2, :lo12:str_src
    mov w3, #3
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.img_alt_fallback
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    call lay_load_data_uri_image
    cmp w8, #0
    b.mi lay_walk_node.img_alt_fallback
    mov w24, w8
    str w24, [x22, #100]    // mov [r13 + NODE_IMG_INDEX], r15d
lay_walk_node.img_have_idx:
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w15, [x8, #80]    // cmp r15d, [rax + DOC_IMAGE_COUNT]
    cmp w24, w15
    b.ge lay_walk_node.img_alt_fallback
    ldr x8, [x19, #40]    // mov rax, [rbx + LCTX_IMAGES]
    cbz x8, lay_walk_node.img_alt_fallback
    mov x13, #48    // imul rcx, r15, IMG_SIZE
    mul x3, x24, x13
    add x8, x8, x3    // ImageAsset*
    // cmp dword [rax + IMG_VALID], 0
    ldr w14, [x8, #36]
    cbz w14, lay_walk_node.img_alt_fallback
    ldr w4, [x8, #16]    // mov r8d, [rax + IMG_WIDTH]  ; iw
    ldr w5, [x8, #20]    // mov r9d, [rax + IMG_HEIGHT]  ; ih
    cmp w4, #0
    b.le lay_walk_node.img_alt_fallback
    cmp w5, #0
    b.le lay_walk_node.img_alt_fallback

// Check optional HTML width/height attributes
    stp x5, x4, [x28, #-16]!
    mov x0, x19
    mov w1, w21
    adrp x2, str_width
    add x2, x2, :lo12:str_width
    mov w3, #5
    add x4, x28, #88
    add x5, x28, #96
    call lay_get_attr
    ldp x5, x4, [x28], #16
    cbz w8, lay_walk_node.img_chk_clamp
    stp x5, x4, [x28, #-16]!
    ldr x0, [x28, #88]
    ldr w1, [x28, #96]
    add x2, x28, #112
    call dec_to_i64
    ldp x5, x4, [x28], #16
    ldr x8, [x28, #96]
    cmp x8, #1
    b.lt lay_walk_node.img_chk_clamp
    cmp x8, #2048
    b.gt lay_walk_node.img_chk_clamp
// Scale ih proportionally if width attribute set: ih = ih * attr_w / iw
    mov w9, w8
    mov w8, w5
    mul w8, w9, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cbnz w8, lay_walk_node.img_h_nz
    mov w8, #1
lay_walk_node.img_h_nz:
    mov w4, w9
    mov w5, w8

lay_walk_node.img_chk_clamp:
// Honor CSS explicit CE_WIDTH / CE_HEIGHT (preserving aspect ratio when one axis is auto!)
    ldr x9, [x28, #144]
    cbz x9, lay_walk_node.img_chk_vp
    ldr w3, [x9]    // mov ecx, [r10 + CE_WIDTH]
    ldr w1, [x9, #4]    // mov esi, [r10 + CE_HEIGHT]
    cmp w3, #0
    b.gt lay_walk_node.img_css_w
    b.lt lay_walk_node.img_css_wpct
    cmp w1, #0
    b.le lay_walk_node.img_chk_vp
    b lay_walk_node.img_css_honly
lay_walk_node.img_css_wpct:
// Negative CE_WIDTH = percentage * -100 (e.g. -10000 = 100% of containing width)
    neg w3, w3
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub eax, [rbx + LCTX_LEFT_X]
    sub w8, w8, w15
    mul w8, w3, w8
    mov w3, #10000
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #1
    b.ge lay_walk_node.img_wp_ok
    mov w8, #1
lay_walk_node.img_wp_ok:
    mov w3, w8
    b lay_walk_node.img_css_w
lay_walk_node.img_css_honly:
// width: auto, height: explicit -> iw = max(1, iw * CE_HEIGHT / ih), ih = CE_HEIGHT
    mov w8, w4
    mul w8, w1, w8
    mov w2, #0
    mov w15, w5
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #1
    b.ge lay_walk_node.img_cw_ok
    mov w8, #1
lay_walk_node.img_cw_ok:
    mov w4, w8
    mov w5, w1
    b lay_walk_node.img_chk_vp
lay_walk_node.img_css_w:
    cmp w1, #0
    b.gt lay_walk_node.img_css_both
// width: explicit, height: auto -> ih = max(1, ih * CE_WIDTH / iw), iw = CE_WIDTH
    mov w8, w5
    mul w8, w3, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #1
    b.ge lay_walk_node.img_ch_ok
    mov w8, #1
lay_walk_node.img_ch_ok:
    mov w4, w3
    mov w5, w8
    b lay_walk_node.img_chk_vp
lay_walk_node.img_css_both:
    mov w4, w3
    mov w5, w1

lay_walk_node.img_chk_vp:
// Clamp iw to available viewport width preserving aspect ratio
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub ecx, [rbx + LCTX_LEFT_X]
    sub w3, w3, w15
    cmp w4, w3
    b.le lay_walk_node.img_fit_line
    mov w8, w5
    mul w8, w3, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cbnz w8, lay_walk_node.img_cl_nz
    mov w8, #1
lay_walk_node.img_cl_nz:
    mov w4, w3
    mov w5, w8

lay_walk_node.img_fit_line:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.img_emit
    add w8, w8, w4
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.img_emit
    stp x5, x4, [x28, #-16]!
    mov w0, #0
    call lay_flush_line
    ldp x5, x4, [x28], #16

lay_walk_node.img_emit:
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #3    // mov dword [rax + LITEM_KIND], LKIND_IMAGE
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
// CSS2.1 inline baseline alignment: when font-size is large (e.g. font: 20em in Acid2),
// place inline image on the line baseline (cur_y + ascent - img_h)!
    ldr w3, [x19, #144]    // mov ecx, [rbx + LCTX_FONT_PX]
    cmp w3, #32
    b.le lay_walk_node.img_y_ok
    lsl w3, w3, #2
    lsr w3, w3, #2    // approx ascent = font_px * 0.8 (use 4/5)
    ldr w3, [x19, #144]    // mov ecx, [rbx + LCTX_FONT_PX]
    lsl w3, w3, #2
    stp x2, x8, [x28, #-16]!
    mov w8, w3
    mov w2, #0
    mov w3, #5
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w3, w8    // ascent_px
    ldp x2, x8, [x28], #16
    sub w3, w3, w5    // baseline_offset = ascent - img_h
    cmp w3, #0
    b.le lay_walk_node.img_y_ok
    add w2, w2, w3
lay_walk_node.img_y_ok:
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    str w5, [x8, #16]    // mov [rax + LITEM_H], r9d
    str w24, [x8, #40]    // mov [rax + LITEM_LEN], r15d  ; image index
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.img_chk_link
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx

lay_walk_node.img_chk_link:
// Register HKIND_LINK if inside <a>
    ldr w3, [x19, #108]    // mov ecx, [rbx + LCTX_LINK_NODE]
    cmp w3, #0
    b.mi lay_walk_node.img_adv
    stp x5, x4, [x28, #-16]!
    mov w0, #1    // mov edi, HKIND_LINK
// esi=x, edx=y
    mov w9, w4
    mov w10, w5
    mov w3, w9
    mov w4, w10
    ldr w5, [x19, #108]    // mov r9d, [rbx + LCTX_LINK_NODE]
    call lay_add_hit
    ldp x5, x4, [x28], #16

lay_walk_node.img_adv:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w4
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.img_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.img_cx:
    add w8, w8, #4
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    add w8, w5, #4
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.restore_ctx
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    b lay_walk_node.restore_ctx

lay_walk_node.img_alt_fallback:
// Show alt text only if non-empty (skips invisible spacer GIFs)
    mov x0, x19
    mov w1, w21
    adrp x2, str_alt
    add x2, x2, :lo12:str_alt
    mov w3, #3
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.restore_ctx
    ldr w14, [x28, #80]
    cmp w14, #0
    b.le lay_walk_node.restore_ctx
    movz w14, #0x6d76    // mov dword [rbx + LCTX_FG], COL_TEXT_MUTED
    movk w14, #0xff65, lsl #16
    str w14, [x19, #80]
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    mov w2, w21
    call lay_flow_text
    b lay_walk_node.restore_ctx

// --- <canvas> ---
lay_walk_node.tag_canvas:
// Default dimensions: 300 x 150
    mov w14, #300    // cw
    str w14, [x28, #116]
    mov w14, #150    // ch
    str w14, [x28, #120]
    mov x0, x19
    mov w1, w21
    adrp x2, str_width
    add x2, x2, :lo12:str_width
    mov w3, #5
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.cv_attr_h
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    add x2, x28, #96
    call dec_to_i64
    ldr x8, [x28, #96]
    cmp x8, #1
    b.lt lay_walk_node.cv_attr_h
    cmp x8, #2048
    b.gt lay_walk_node.cv_attr_h
    str w8, [x28, #116]
lay_walk_node.cv_attr_h:
    mov x0, x19
    mov w1, w21
    adrp x2, str_height
    add x2, x2, :lo12:str_height
    mov w3, #6
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.cv_lookup
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    add x2, x28, #96
    call dec_to_i64
    ldr x8, [x28, #96]
    cmp x8, #1
    b.lt lay_walk_node.cv_lookup
    cmp x8, #2048
    b.gt lay_walk_node.cv_lookup
    str w8, [x28, #120]
lay_walk_node.cv_lookup:
    sxtw x0, w21
    call canvas_find_by_node
    cmp x8, #0
    b.pl lay_walk_node.cv_got_id
    sxtw x0, w21
    ldr w1, [x28, #116]
    ldr w2, [x28, #120]
    call canvas_create
    cmp x8, #0
    b.mi lay_walk_node.restore_ctx
lay_walk_node.cv_got_id:
    mov w24, w8    // canvas_id
// Query live canvas dimensions (in case JS created/resized it)
    str xzr, [x28, #72]
    str wzr, [x28, #80]
    str wzr, [x28, #84]
    sxtw x0, w24
    add x1, x28, #72
    add x2, x28, #80
    add x3, x28, #84
    call canvas_get_info
    cmp x8, #0
    b.mi lay_walk_node.cv_dims_ok
    ldr w14, [x28, #80]
    cmp w14, #0
    b.le lay_walk_node.cv_dims_ok
    ldr w14, [x28, #84]
    cmp w14, #0
    b.le lay_walk_node.cv_dims_ok
    ldr w8, [x28, #80]
    str w8, [x28, #116]
    ldr w8, [x28, #84]
    str w8, [x28, #120]
lay_walk_node.cv_dims_ok:
    ldr w4, [x28, #116]    // disp_w
    ldr w5, [x28, #120]    // disp_h
// Clamp disp_w to available viewport width preserving aspect ratio
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub ecx, [rbx + LCTX_LEFT_X]
    sub w3, w3, w15
    cmp w4, w3
    b.le lay_walk_node.cv_fit_line
    mov w8, w5
    mul w8, w3, w8
    mov w2, #0
    mov w15, w4
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cbnz w8, lay_walk_node.cv_cl_nz
    mov w8, #1
lay_walk_node.cv_cl_nz:
    mov w4, w3
    mov w5, w8
lay_walk_node.cv_fit_line:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.cv_emit
    add w8, w8, w4
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.cv_emit
    stp x5, x4, [x28, #-16]!
    mov w0, #0
    call lay_flush_line
    ldp x5, x4, [x28], #16
lay_walk_node.cv_emit:
    stp x5, x4, [x28, #-16]!
    call lay_alloc_item
    ldp x5, x4, [x28], #16
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #8    // mov dword [rax + LITEM_KIND], LKIND_CANVAS
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w4, [x8, #12]    // mov [rax + LITEM_W], r8d
    str w5, [x8, #16]    // mov [rax + LITEM_H], r9d
    str w24, [x8, #40]    // mov [rax + LITEM_LEN], r15d  ; canvas_id
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w4
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.cv_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.cv_cx:
    add w8, w8, #4
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    add w8, w5, #4
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.restore_ctx
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    b lay_walk_node.restore_ctx

// --- <input> ---
lay_walk_node.tag_input:
    mov x0, x19
    mov w1, w21
    adrp x2, str_type
    add x2, x2, :lo12:str_type
    mov w3, #4
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.input_text_box

// Check type == "hidden"
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_hidden
    add x2, x2, :lo12:str_hidden
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_walk_node.restore_ctx

// Check type == "checkbox" or "radio" -> draw compact 14x14 control instead of 440px text box
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_checkbox
    add x2, x2, :lo12:str_checkbox
    mov w3, #8
    call str_eq_ci
    cbnz w8, lay_walk_node.input_chk_box
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_radio
    add x2, x2, :lo12:str_radio
    mov w3, #5
    call str_eq_ci
    cbnz w8, lay_walk_node.input_chk_box
    b lay_walk_node.input_chk_sub

lay_walk_node.input_chk_box:
    call lay_alloc_item
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #7    // mov dword [rax + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #3
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    mov w14, #13    // mov dword [rax + LITEM_W], 13
    str w14, [x8, #12]
    mov w14, #13    // mov dword [rax + LITEM_H], 13
    str w14, [x8, #16]
    movz w14, #0xd7de    // mov dword [rax + LITEM_FG], COL_BORDER_LIGHT
    movk w14, #0xffd0, lsl #16
    str w14, [x8, #20]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldr w14, [x19, #48]    // add dword [rbx + LCTX_CUR_X], 18
    add w14, w14, #18
    str w14, [x19, #48]
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.icb_lh
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.icb_lh:
    ldr w14, [x19, #56]    // cmp dword [rbx + LCTX_LINE_H], 20
    cmp w14, #20
    b.ge lay_walk_node.restore_ctx
    mov w14, #20    // mov dword [rbx + LCTX_LINE_H], 20
    str w14, [x19, #56]
    b lay_walk_node.restore_ctx

lay_walk_node.input_chk_sub:

// Check type == "submit", "button", or "reset"
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_submit
    add x2, x2, :lo12:str_submit
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_walk_node.input_submit_btn

    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_button
    add x2, x2, :lo12:str_button
    mov w3, #6
    call str_eq_ci
    cbnz w8, lay_walk_node.input_submit_btn

    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    adrp x2, str_reset
    add x2, x2, :lo12:str_reset
    mov w3, #5
    call str_eq_ci
    cbnz w8, lay_walk_node.input_submit_btn
    b lay_walk_node.input_text_box

lay_walk_node.input_submit_btn:
// Label from "value" attr (trim spaces; fallback "Submit" if empty)
    mov x0, x19
    mov w1, w21
    adrp x2, str_value
    add x2, x2, :lo12:str_value
    mov w3, #5
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.isb_fallback
    ldr x1, [x28, #72]
    ldr w3, [x28, #80]
lay_walk_node.isb_tl:
    cmp w3, #0
    b.le lay_walk_node.isb_fallback
    ldrb w14, [x1]
    cmp w14, #32
    b.hi lay_walk_node.isb_tr
    add x1, x1, #1
    sub w3, w3, #1
    b lay_walk_node.isb_tl
lay_walk_node.isb_tr:
    cmp w3, #0
    b.le lay_walk_node.isb_fallback
    add x16, x1, x3
    ldrb w14, [x16, #-1]
    cmp w14, #32
    b.hi lay_walk_node.isb_store
    sub w3, w3, #1
    b lay_walk_node.isb_tr
lay_walk_node.isb_store:
    str x1, [x28, #72]
    str w3, [x28, #80]
    b lay_walk_node.isb_has_lbl
lay_walk_node.isb_fallback:
    adrp x8, str_default_submit
    add x8, x8, :lo12:str_default_submit
    str x8, [x28, #72]
    mov w14, #6
    str w14, [x28, #80]
lay_walk_node.isb_has_lbl:
// Respect CSS background & foreground
    movz w23, #0xf8fa    // mov r14d, COL_BTN_LIGHT_BG
    movk w23, #0xfff6, lsl #16
    movz w24, #0x2328    // mov r15d, COL_TEXT_DEFAULT
    movk w24, #0xff1f, lsl #16
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.isb_fg_chk
    ldr w23, [x22, #52]    // mov r14d, [r13 + NODE_STYLE_BG]
lay_walk_node.isb_fg_chk:
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    tst w14, #0x1
    b.eq lay_walk_node.isb_measure
    ldr w24, [x22, #48]    // mov r15d, [r13 + NODE_STYLE_FG]
lay_walk_node.isb_measure:
// Measure actual value text width via fb_measure_text_styled + horizontal padding (never clip!)
    call lay_get_text_params    // eax=px_size, edx=style_flags
    str w8, [x28, #116]    // btn_px
    str w2, [x28, #120]    // btn_tstyle
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    mov w3, w2
    mov w2, w8
    call fb_measure_text_styled
    ldr w3, [x22, #92]    // mov ecx, [r13 + NODE_STYLE_P_LEFT]
    ldr w15, [x22, #96]    // add ecx, [r13 + NODE_STYLE_P_RIGHT]
    add w3, w3, w15
    cmp w3, #28
    b.ge lay_walk_node.isb_pad_ok
    mov w3, #28
lay_walk_node.isb_pad_ok:
    add w8, w8, w3    // text_w + horiz_pad
    cmp w8, #64
    b.ge lay_walk_node.isb_min_ok
    mov w8, #64
lay_walk_node.isb_min_ok:
// Honor explicit CSS width if wider than text
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.isb_clamp_vp
    str x8, [x28, #-8]!
    mov x0, x4
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub esi, [rbx + LCTX_LEFT_X]
    sub w1, w1, w15
    call lay_resolve_width
    mov w3, w8
    ldr x8, [x28], #8
    cmp w3, w8
    b.le lay_walk_node.isb_clamp_vp
    mov w8, w3
lay_walk_node.isb_clamp_vp:
    ldr w3, [x19, #76]    // mov ecx, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub ecx, [rbx + LCTX_LEFT_X]
    sub w3, w3, w15
    cmp w8, w3
    b.le lay_walk_node.isb_h
    mov w8, w3
lay_walk_node.isb_h:
    mov w9, w8    // bw
    mov w10, #32    // bh
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.isb_blk_chk
    ldr w3, [x4, #4]    // mov ecx, [r8 + CE_HEIGHT]
    cmp w3, #22
    b.lt lay_walk_node.isb_blk_chk
    cmp w3, #64
    b.gt lay_walk_node.isb_blk_chk
    mov w10, w3
lay_walk_node.isb_blk_chk:
// Flush before if display:block
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.ne lay_walk_node.isb_wrap
    stp x10, x9, [x28, #-16]!
    mov w0, #0
    call lay_flush_line
    ldp x10, x9, [x28], #16
    b lay_walk_node.isb_emit
lay_walk_node.isb_wrap:
// Wrap to next line if doesn't fit cleanly on current line
    ldr w3, [x19, #48]    // mov ecx, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp ecx, [rbx + LCTX_LEFT_X]
    cmp w3, w15
    b.le lay_walk_node.isb_emit
    ldr w15, [x22, #76]    // add ecx, [r13 + NODE_STYLE_M_LEFT]
    add w3, w3, w15
    add w3, w3, w9
    ldr w15, [x19, #76]    // cmp ecx, [rbx + LCTX_RIGHT_X]
    cmp w3, w15
    b.le lay_walk_node.isb_emit
    stp x10, x9, [x28, #-16]!
    mov w0, #0
    call lay_flush_line
    ldp x10, x9, [x28], #16
lay_walk_node.isb_emit:
    ldr w8, [x22, #76]    // mov eax, [r13 + NODE_STYLE_M_LEFT]
    cmp w8, #0
    b.le lay_walk_node.isb_alloc
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], eax
    add w14, w14, w8
    str w14, [x19, #48]
lay_walk_node.isb_alloc:
    stp x10, x9, [x28, #-16]!
    call lay_alloc_item
    ldp x10, x9, [x28], #16
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #6    // mov dword [rax + LITEM_KIND], LKIND_BUTTON
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w9, [x8, #12]    // mov [rax + LITEM_W], r10d
    str w10, [x8, #16]    // mov [rax + LITEM_H], r11d
    str w24, [x8, #20]    // mov [rax + LITEM_FG], r15d
    str w23, [x8, #24]    // mov [rax + LITEM_BG], r14d
    ldr w3, [x28, #120]    // btn_tstyle
    str w3, [x8, #28]    // mov [rax + LITEM_TEXT_STYLE], ecx
    ldr x3, [x28, #72]
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    ldr w3, [x28, #80]
    str w3, [x8, #40]    // mov [rax + LITEM_LEN], ecx
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbnz w3, lay_walk_node.isb_rad_ok
    mov w3, #6
lay_walk_node.isb_rad_ok:
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

    stp x10, x9, [x28, #-16]!
    mov w0, #3    // mov edi, HKIND_BUTTON
    mov w3, w9
    mov w4, w10
    mov w5, w21
    call lay_add_hit
    ldp x10, x9, [x28], #16

    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w9
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.isb_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.isb_cx:
    ldr w3, [x22, #80]    // mov ecx, [r13 + NODE_STYLE_M_RIGHT]
    cmp w3, #8
    b.ge lay_walk_node.isb_mr_ok
    mov w3, #8
lay_walk_node.isb_mr_ok:
    add w8, w8, w3
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    add w8, w10, #8
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.isb_after_blk
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
lay_walk_node.isb_after_blk:
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.ne lay_walk_node.restore_ctx
    mov w0, #0
    call lay_flush_line
    b lay_walk_node.restore_ctx

lay_walk_node.input_text_box:
// Respect CSS width first, else HTML size attr, else sensible min(avail_w, 420)
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub eax, [rbx + LCTX_LEFT_X]  ; avail_w
    sub w8, w8, w15
    mov w23, w8
    mov w24, #420
    cmp w24, w23
    b.le lay_walk_node.itb_def_ok
    mov w24, w23
lay_walk_node.itb_def_ok:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.itb_chk_size
    mov x0, x4
    mov w1, w23
    call lay_resolve_width
    cmp w8, #0
    b.le lay_walk_node.itb_chk_size
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.itb_css_w_set
    ldr w15, [x22, #92]    // add eax, [r13 + NODE_STYLE_P_LEFT]
    add w8, w8, w15
    ldr w15, [x22, #96]    // add eax, [r13 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    ldr x4, [x28, #144]
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x4, #112]    // add eax, [r8 + CE_BR_W]
    add w8, w8, w15
lay_walk_node.itb_css_w_set:
    mov w24, w8
    b lay_walk_node.itb_cvp

lay_walk_node.itb_chk_size:
    mov x0, x19
    mov w1, w21
    adrp x2, str_size
    add x2, x2, :lo12:str_size
    mov w3, #4
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbz w8, lay_walk_node.itb_cvp
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    add x2, x28, #96
    call dec_to_i64
    ldr x8, [x28, #96]
    cmp x8, #4
    b.lt lay_walk_node.itb_cvp
    lsl x8, x8, #3    // size * 8
    cmp w8, #120
    b.ge lay_walk_node.itb_s_max
    mov w8, #120
lay_walk_node.itb_s_max:
    cmp w8, #480
    b.le lay_walk_node.itb_s_set
    mov w8, #480
lay_walk_node.itb_s_set:
    mov w24, w8

lay_walk_node.itb_cvp:
    cmp w24, #48
    b.ge lay_walk_node.itb_cvp2
    mov w24, #48
lay_walk_node.itb_cvp2:
    cmp w24, w23
    b.le lay_walk_node.itb_height
    mov w24, w23

lay_walk_node.itb_height:
    mov w9, #32    // default bordered input height
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.itb_blk_chk
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #18
    b.lt lay_walk_node.itb_nat_h
    cmp w8, #64
    b.gt lay_walk_node.itb_nat_h
    mov w9, w8
    b lay_walk_node.itb_blk_chk
lay_walk_node.itb_nat_h:
// Borderless <input> inside styled wrapper (e.g. Go to file): size to line-height + padding (26..30px)!
    ldr w3, [x4, #108]    // mov ecx, [r8 + CE_BT_W]
    ldr w15, [x4, #116]    // or ecx, [r8 + CE_BB_W]
    orr w3, w3, w15
    cbnz w3, lay_walk_node.itb_blk_chk
    ldr w8, [x4, #104]    // mov eax, [r8 + CE_LINE_HEIGHT]
    cmp w8, #0
    b.gt lay_walk_node.itb_nh_add
    ldr w8, [x4, #100]    // mov eax, [r8 + CE_FONT_SIZE]
    cmp w8, #0
    b.gt lay_walk_node.itb_nh_fs
    mov w8, #14
lay_walk_node.itb_nh_fs:
    add w8, w8, #6
lay_walk_node.itb_nh_add:
    ldr w15, [x22, #84]    // add eax, [r13 + NODE_STYLE_P_TOP]
    add w8, w8, w15
    ldr w15, [x22, #88]    // add eax, [r13 + NODE_STYLE_P_BOT]
    add w8, w8, w15
    cmp w8, #24
    b.ge lay_walk_node.itb_nh_max
    mov w8, #24
lay_walk_node.itb_nh_max:
    cmp w8, #32
    b.le lay_walk_node.itb_nh_set
    mov w8, #32
lay_walk_node.itb_nh_set:
    mov w9, w8
lay_walk_node.itb_blk_chk:
    str w9, [x28, #116]    // save inp_h
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.ne lay_walk_node.itb_wrap
    mov w0, #0
    call lay_flush_line
    ldr w8, [x22, #68]    // mov eax, [r13 + NODE_STYLE_M_TOP]
    cmp w8, #0
    b.le lay_walk_node.itb_placeholder
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
    b lay_walk_node.itb_placeholder

lay_walk_node.itb_wrap:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.itb_placeholder
    ldr w15, [x22, #76]    // add eax, [r13 + NODE_STYLE_M_LEFT]
    add w8, w8, w15
    add w8, w8, w24
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.itb_placeholder
    mov w0, #0
    call lay_flush_line

lay_walk_node.itb_placeholder:
    str xzr, [x28, #72]
    str wzr, [x28, #80]
    mov x0, x19
    mov w1, w21
    adrp x2, str_placeholder
    add x2, x2, :lo12:str_placeholder
    mov w3, #11
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr

    ldr w8, [x22, #76]    // mov eax, [r13 + NODE_STYLE_M_LEFT]
    cmp w8, #0
    b.le lay_walk_node.itb_alloc
    ldr w14, [x19, #48]    // add [rbx + LCTX_CUR_X], eax
    add w14, w14, w8
    str w14, [x19, #48]
lay_walk_node.itb_alloc:
    call lay_alloc_item
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #5    // mov dword [rax + LITEM_KIND], LKIND_INPUT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w24, [x8, #12]    // mov [rax + LITEM_W], r15d
    ldr w4, [x28, #116]    // inp_h
    str w4, [x8, #16]    // mov [rax + LITEM_H], r8d
    movz w3, #0x2328    // mov ecx, COL_TEXT_DEFAULT
    movk w3, #0xff1f, lsl #16
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_FG
    tst w14, #0x1
    b.eq lay_walk_node.itb_fg_st
    ldr w3, [x22, #48]    // mov ecx, [r13 + NODE_STYLE_FG]
lay_walk_node.itb_fg_st:
    str w3, [x8, #20]    // mov [rax + LITEM_FG], ecx
    mov w3, #-1    // mov ecx, COL_WHITE
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.itb_bg_st
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
lay_walk_node.itb_bg_st:
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    ldr x3, [x28, #72]
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    ldr w3, [x28, #80]
    str w3, [x8, #40]    // mov [rax + LITEM_LEN], ecx
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbnz w3, lay_walk_node.itb_rad_ok
    mov w3, #6
lay_walk_node.itb_rad_ok:
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

    mov w0, #2    // mov edi, HKIND_INPUT
    mov w3, w24
// esi=x, edx=y, r8d=inp_h
    mov w5, w21
    call lay_add_hit

    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w24
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.itb_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.itb_cx:
    ldr w3, [x22, #80]    // mov ecx, [r13 + NODE_STYLE_M_RIGHT]
    cmp w3, #8
    b.ge lay_walk_node.itb_mr_ok
    mov w3, #8
lay_walk_node.itb_mr_ok:
    add w8, w8, w3
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w8, [x28, #116]
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.itb_after_blk
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
lay_walk_node.itb_after_blk:
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.ne lay_walk_node.restore_ctx
    mov w0, #0
    call lay_flush_line
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    cmp w8, #0
    b.le lay_walk_node.restore_ctx
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
    b lay_walk_node.restore_ctx

// --- <select> (compact form dropdown with first <option> text + caret) ---
lay_walk_node.tag_select:
    str xzr, [x28, #72]
    str wzr, [x28, #80]
    mov w0, w21
    add x1, x28, #72
    add x2, x28, #80
    mov w3, #0
    call lay_find_first_text_deep
// Compute width: CSS width or measured first option + 36 (clamped 90..min(260, avail_w))
    ldr w23, [x19, #76]    // mov r14d, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub r14d, [rbx + LCTX_LEFT_X]
    sub w23, w23, w15
    mov w24, #130
    ldr w14, [x28, #80]
    cmp w14, #0
    b.le lay_walk_node.sel_chk_cssw
    call lay_get_text_params
    mov w3, w2
    mov w2, w8
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    call fb_measure_text_styled
    add w8, w8, #36
    cmp w8, #90
    b.ge lay_walk_node.sel_wmax
    mov w8, #90
lay_walk_node.sel_wmax:
    cmp w8, #260
    b.le lay_walk_node.sel_wset
    mov w8, #260
lay_walk_node.sel_wset:
    mov w24, w8
lay_walk_node.sel_chk_cssw:
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.sel_clamp
    mov x0, x4
    mov w1, w23
    call lay_resolve_width
    cmp w8, #0
    b.le lay_walk_node.sel_clamp
    mov w24, w8
lay_walk_node.sel_clamp:
    cmp w24, w23
    b.le lay_walk_node.sel_wrap
    mov w24, w23
lay_walk_node.sel_wrap:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.sel_emit
    add w8, w8, w24
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.sel_emit
    mov w0, #0
    call lay_flush_line
lay_walk_node.sel_emit:
// Rounded background fill
    call lay_alloc_item
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w24, [x8, #12]    // mov [rax + LITEM_W], r15d
    mov w14, #30    // mov dword [rax + LITEM_H], 30
    str w14, [x8, #16]
    mov w3, #-1    // mov ecx, COL_WHITE
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.sel_bg_st
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
lay_walk_node.sel_bg_st:
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    mov w14, #1032    // mov dword [rax + LITEM_FLAGS], (4 << 8) | LFLAG_ROUNDED
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
// Border outline
    call lay_alloc_item
    cbz x8, lay_walk_node.sel_txt
    mov w14, #7    // mov dword [rax + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w24, [x8, #12]    // mov [rax + LITEM_W], r15d
    mov w14, #30    // mov dword [rax + LITEM_H], 30
    str w14, [x8, #16]
    movz w14, #0xd7de    // mov dword [rax + LITEM_FG], COL_BORDER_LIGHT
    movk w14, #0xffd0, lsl #16
    str w14, [x8, #20]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.sel_txt:
    ldr w14, [x28, #80]
    cmp w14, #0
    b.le lay_walk_node.sel_caret
    ldr x0, [x28, #72]
    ldr w1, [x28, #80]
    mov w2, #0
    sub w3, w24, #28
    call lay_fit_text_len
    cmp w8, #0
    b.le lay_walk_node.sel_caret
    str x8, [x28, #-8]!
    sub x28, x28, #8
    call lay_alloc_item
    add x28, x28, #8
    ldr x3, [x28], #8    // fit_len
    cbz x8, lay_walk_node.sel_caret
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, #8
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #7
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    sub w0, w24, #28
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    ldr w0, [x19, #80]    // mov edi, [rbx + LCTX_FG]
    str w0, [x8, #20]    // mov [rax + LITEM_FG], edi
    mov w14, #14    // mov dword [rax + LITEM_BG], 14
    str w14, [x8, #24]
    ldr x0, [x28, #72]
    str x0, [x8, #32]    // mov [rax + LITEM_PTR], rdi
    str w3, [x8, #40]    // mov [rax + LITEM_LEN], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.sel_caret:
    call lay_alloc_item
    cbz x8, lay_walk_node.sel_adv
    mov w14, #2    // mov dword [rax + LITEM_KIND], LKIND_TEXT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    add w1, w1, w24
    sub w1, w1, #16
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    add w2, w2, #7
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    mov w14, #10    // mov dword [rax + LITEM_W], 10
    str w14, [x8, #12]
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    movz w14, #0x6d76    // mov dword [rax + LITEM_FG], COL_TEXT_MUTED
    movk w14, #0xff65, lsl #16
    str w14, [x8, #20]
    mov w14, #12    // mov dword [rax + LITEM_BG], 12
    str w14, [x8, #24]
    adrp x3, str_v_caret
    add x3, x3, :lo12:str_v_caret
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    mov w14, #1    // mov dword [rax + LITEM_LEN], 1
    str w14, [x8, #40]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.sel_adv:
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w24
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.sel_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.sel_cx:
    add w8, w8, #8
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w14, [x19, #56]    // cmp dword [rbx + LCTX_LINE_H], 36
    cmp w14, #36
    b.ge lay_walk_node.restore_ctx
    mov w14, #36    // mov dword [rbx + LCTX_LINE_H], 36
    str w14, [x19, #56]
    b lay_walk_node.restore_ctx

// --- <textarea> (compact multi-line editable form box) ---
lay_walk_node.tag_textarea:
    ldr w23, [x19, #76]    // mov r14d, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub r14d, [rbx + LCTX_LEFT_X]
    sub w23, w23, w15
    mov w24, #320
    cmp w24, w23
    b.le lay_walk_node.ta_css
    mov w24, w23
lay_walk_node.ta_css:
    mov w9, #76    // default textarea height
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.ta_wrap
    str x9, [x28, #-8]!
    mov x0, x4
    mov w1, w23
    call lay_resolve_width
    ldr x9, [x28], #8
    cmp w8, #0
    b.le lay_walk_node.ta_h
    mov w24, w8
    cmp w24, w23
    b.le lay_walk_node.ta_h
    mov w24, w23
lay_walk_node.ta_h:
    ldr x4, [x28, #144]
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #36
    b.lt lay_walk_node.ta_wrap
    cmp w8, #300
    b.gt lay_walk_node.ta_wrap
    mov w9, w8
lay_walk_node.ta_wrap:
    str w9, [x28, #116]
    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp eax, [rbx + LCTX_LEFT_X]
    cmp w8, w15
    b.le lay_walk_node.ta_emit
    add w8, w8, w24
    ldr w15, [x19, #76]    // cmp eax, [rbx + LCTX_RIGHT_X]
    cmp w8, w15
    b.le lay_walk_node.ta_emit
    mov w0, #0
    call lay_flush_line
lay_walk_node.ta_emit:
    str xzr, [x28, #72]
    str wzr, [x28, #80]
    mov x0, x19
    mov w1, w21
    adrp x2, str_placeholder
    add x2, x2, :lo12:str_placeholder
    mov w3, #11
    add x4, x28, #72
    add x5, x28, #80
    call lay_get_attr
    cbnz w8, lay_walk_node.ta_alloc
    mov w0, w21
    add x1, x28, #72
    add x2, x28, #80
    mov w3, #0
    call lay_find_first_text_deep
lay_walk_node.ta_alloc:
    call lay_alloc_item
    cbz x8, lay_walk_node.restore_ctx
    mov w14, #5    // mov dword [rax + LITEM_KIND], LKIND_INPUT
    str w14, [x8]
    ldr w1, [x19, #48]    // mov esi, [rbx + LCTX_CUR_X]
    ldr w2, [x19, #52]    // mov edx, [rbx + LCTX_CUR_Y]
    str w1, [x8, #4]    // mov [rax + LITEM_X], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w24, [x8, #12]    // mov [rax + LITEM_W], r15d
    ldr w4, [x28, #116]
    str w4, [x8, #16]    // mov [rax + LITEM_H], r8d
    movz w14, #0x2328    // mov dword [rax + LITEM_FG], COL_TEXT_DEFAULT
    movk w14, #0xff1f, lsl #16
    str w14, [x8, #20]
    mov w14, #-1    // mov dword [rax + LITEM_BG], COL_WHITE
    str w14, [x8, #24]
    ldr x3, [x28, #72]
    str x3, [x8, #32]    // mov [rax + LITEM_PTR], rcx
    ldr w3, [x28, #80]
    str w3, [x8, #40]    // mov [rax + LITEM_LEN], ecx
    mov w14, #1544    // mov dword [rax + LITEM_FLAGS], (6 << 8) | LFLAG_ROUNDED
    str w14, [x8, #44]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

    mov w0, #2    // mov edi, HKIND_INPUT
    mov w3, w24
    mov w5, w21
    call lay_add_hit

    ldr w8, [x19, #48]    // mov eax, [rbx + LCTX_CUR_X]
    add w8, w8, w24
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.ta_cx
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.ta_cx:
    add w8, w8, #8
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w8, [x28, #116]
    add w8, w8, #8
    ldr w15, [x19, #56]    // cmp eax, [rbx + LCTX_LINE_H]
    cmp w8, w15
    b.le lay_walk_node.restore_ctx
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    b lay_walk_node.restore_ctx

// --- <button>: Real Styled Container (NO fake blue pill, NO hardcoded "Button" text!) ---
lay_walk_node.tag_button:
// Check if author CSS already gave this button a background, gradient, or border
    ldrb w8, [x22, #61]    // movzx eax, byte [r13 + NODE_STYLE_FLAGS]
    mov w13, #10    // test al, (SFLAG_HAS_BG | SFLAG_HAS_BORDER)
    tst w8, w13
    b.ne lay_walk_node.btn_styled
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.btn_chk_txt
    ldrb w14, [x4, #251]    // test byte [r8 + CE_EXTRA_FLAGS], (CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    tst w14, #0x60
    b.ne lay_walk_node.btn_styled
    ldr w3, [x4, #108]    // mov ecx, [r8 + CE_BT_W]
    ldr w15, [x4, #112]    // or ecx, [r8 + CE_BR_W]
    orr w3, w3, w15
    ldr w15, [x4, #116]    // or ecx, [r8 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x4, #120]    // or ecx, [r8 + CE_BL_W]
    orr w3, w3, w15
    cbnz w3, lay_walk_node.btn_styled
lay_walk_node.btn_chk_txt:
// Unstyled button: subtle neutral light box ONLY if it has real text; transparent for icon-only buttons!
    mov w0, w21
    mov w1, #0
    mov w2, #0
    mov w3, #0
    call lay_find_first_text_deep
    cbz w8, lay_walk_node.btn_styled
    mov w14, #1    // is_unstyled_text_btn = 1
    str w14, [x28, #336]
lay_walk_node.btn_styled:
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_BLOCK
    cmp w14, #1
    b.eq lay_walk_node.generic_block
    b lay_walk_node.inline_block_walk

// --- Generic Block Element ---
lay_walk_node.generic_block:
    mov w0, #0
    call lay_flush_line
    ldrb w3, [x22, #59]    // movzx ecx, byte [r13 + NODE_STYLE_ALIGN]
    cbz w3, lay_walk_node.gb_flags
    str w3, [x19, #100]    // mov [rbx + LCTX_ALIGN], ecx
lay_walk_node.gb_flags:
    mov w14, #1
    str w14, [x28, #60]
    ldr w0, [x22, #68]    // mov edi, [r13 + NODE_STYLE_M_TOP]
    ldr w1, [x28, #152]
    ldr w15, [x28, #240]
    orr w1, w1, w15
    ldr w15, [x28, #124]
    orr w1, w1, w15
    call lay_apply_mtop_and_clear
    ldr w8, [x22, #72]    // mov eax, [r13 + NODE_STYLE_M_BOT]
    str w8, [x28, #64]

// CSS2.1 §9.5: Normal-flow block boxes with explicit width, background, or border
// NEVER shift their border edge past floats; only plain auto-width text blocks inset!
lay_walk_node.gb_flt_check:
    ldr w14, [x28, #152]
    cbnz w14, lay_walk_node.gb_margins
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], (SFLAG_HAS_BG | SFLAG_HAS_BORDER)
    mov w13, #10
    tst w14, w13
    b.ne lay_walk_node.gb_margins
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.gb_flt_inset
    ldr w8, [x4]    // mov eax, [r8 + CE_WIDTH]
    ldr w15, [x4, #120]    // or eax, [r8 + CE_BL_W]
    orr w8, w8, w15
    ldr w15, [x4, #112]    // or eax, [r8 + CE_BR_W]
    orr w8, w8, w15
    ldr w15, [x4, #108]    // or eax, [r8 + CE_BT_W]
    orr w8, w8, w15
    ldr w15, [x4, #116]    // or eax, [r8 + CE_BB_W]
    orr w8, w8, w15
    cbnz w8, lay_walk_node.gb_margins
lay_walk_node.gb_flt_inset:
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    adrp x16, g_flt_left_w
    ldr w3, [x16, :lo12:g_flt_left_w]
    cbz w3, lay_walk_node.gb_chk_rflt
    adrp x16, g_flt_left_end_y
    ldr w15, [x16, :lo12:g_flt_left_end_y]
    cmp w8, w15
    b.ge lay_walk_node.gb_chk_rflt
    ldr w2, [x19, #72]    // mov edx, [rbx + LCTX_LEFT_X]
    add w2, w2, w3
    add w1, w2, #80
    ldr w15, [x19, #76]    // cmp esi, [rbx + LCTX_RIGHT_X]
    cmp w1, w15
    b.gt lay_walk_node.gb_chk_rflt
    str w2, [x19, #72]    // mov [rbx + LCTX_LEFT_X], edx
    str w2, [x19, #48]    // mov [rbx + LCTX_CUR_X], edx
    str w2, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], edx
lay_walk_node.gb_chk_rflt:
    adrp x16, g_flt_right_w
    ldr w3, [x16, :lo12:g_flt_right_w]
    cbz w3, lay_walk_node.gb_margins
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w8, w15
    b.ge lay_walk_node.gb_margins
    ldr w2, [x19, #76]    // mov edx, [rbx + LCTX_RIGHT_X]
    sub w2, w2, w3
    ldr w1, [x19, #72]    // mov esi, [rbx + LCTX_LEFT_X]
    add w1, w1, #80
    cmp w2, w1
    b.lt lay_walk_node.gb_margins
    str w2, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], edx

lay_walk_node.gb_margins:
// Apply left/right margins (signed, allowing negative margins!)
// Skip if floated (already applied in float setup) or inline-block
    ldr w14, [x28, #152]
    cbnz w14, lay_walk_node.gb_explicit_w
    ldr w14, [x28, #244]
    cbnz w14, lay_walk_node.gb_explicit_w
    ldr w8, [x22, #76]    // mov eax, [r13 + NODE_STYLE_M_LEFT]
    ldr w3, [x22, #80]    // mov ecx, [r13 + NODE_STYLE_M_RIGHT]
    ldr w2, [x19, #72]    // mov edx, [rbx + LCTX_LEFT_X]
    add w2, w2, w8
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    sub w1, w1, w3
// Only enforce minimum width if positive margins crushed an auto-width box
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.gb_m_chk
    // cmp dword [r8 + CE_WIDTH], 0
    ldr w14, [x4]
    cbnz w14, lay_walk_node.gb_m_set
lay_walk_node.gb_m_chk:
    add w0, w2, #16
    cmp w0, w1
    b.gt lay_walk_node.gb_explicit_w
lay_walk_node.gb_m_set:
    str w2, [x19, #72]    // mov [rbx + LCTX_LEFT_X], edx
    str w1, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], esi
    str w2, [x19, #48]    // mov [rbx + LCTX_CUR_X], edx
    str w2, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], edx

lay_walk_node.gb_explicit_w:
// Honor CSS explicit width (px or percentage, clamped by min/max-width) & margin:auto!
    ldr w14, [x28, #152]
    cbnz w14, lay_walk_node.check_box_bg
    ldr w14, [x28, #244]
    cbnz w14, lay_walk_node.check_box_bg
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.check_box_bg
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub esi, [rbx + LCTX_LEFT_X]  ; avail_w
    sub w1, w1, w15
    mov x0, x4
    str x1, [x28, #-8]!
    call lay_resolve_width    // eax = resolved content px (0 if auto)
    ldr x1, [x28], #8
    cmp w8, #0
    b.le lay_walk_node.check_box_bg
// If content-box (default), add horizontal padding & left/right borders to box width
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.gb_ew_auto
    ldr w15, [x22, #92]    // add eax, [r13 + NODE_STYLE_P_LEFT]
    add w8, w8, w15
    ldr w15, [x22, #96]    // add eax, [r13 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x4, #112]    // add eax, [r8 + CE_BR_W]
    add w8, w8, w15
lay_walk_node.gb_ew_auto:
// Handle margin: auto horizontal centering (CEPM_MARGIN_AUTO or CEEF_ML_AUTO/CEEF_MR_AUTO)!
    cmp w8, w1
    b.ge lay_walk_node.gb_ew_set
    ldrb w3, [x4, #251]    // movzx ecx, byte [r8 + CE_EXTRA_FLAGS]
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_MARGIN_AUTO
    tst w14, #0x10
    b.ne lay_walk_node.gb_ew_center
    tst w3, #0x1    // test ecx, CEEF_ML_AUTO
    b.eq lay_walk_node.gb_ew_set
    tst w3, #0x2    // test ecx, CEEF_MR_AUTO
    b.ne lay_walk_node.gb_ew_center
// margin-left: auto ONLY -> push flush right!
    mov w2, w1
    sub w2, w2, w8
    b lay_walk_node.gb_ew_apply_dx
lay_walk_node.gb_ew_center:
    mov w2, w1
    sub w2, w2, w8
    asr w2, w2, #1
lay_walk_node.gb_ew_apply_dx:
    ldr w14, [x19, #72]    // add [rbx + LCTX_LEFT_X], edx
    add w14, w14, w2
    str w14, [x19, #72]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    str w3, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], ecx
lay_walk_node.gb_ew_set:
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    add w3, w3, w8
    str w3, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], ecx

lay_walk_node.check_box_bg:
    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    str w3, [x28, #56]    // box_start_y
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x28, #192]    // box_x0
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x28, #196]    // box_w

// If positioned (relative/absolute/fixed), establish containing block for abs descendants!
// Even for static boxes, propagate definite CE_HEIGHT into LCTX_CB_H so height:100% chains resolve!
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], (NFLAG_POS_REL | NFLAG_POS_ABS | NFLAG_POS_FIXED)
    movz w13, #0x8
    movk w13, #0x18, lsl #16
    tst w14, w13
    b.ne lay_walk_node.set_pos_cb
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.chk_body_box
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #0
    b.eq lay_walk_node.chk_body_box
    b.gt lay_walk_node.scb_px
// Percentage height on static box -> resolve against parent LCTX_CB_H ([rsp + 212])!
    neg w8, w8
    ldr w2, [x28, #212]
    cmp w2, #0
    b.le lay_walk_node.chk_body_box
    mul w8, w2, w8
    mov w2, #0
    mov w3, #10000
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #0
    b.le lay_walk_node.chk_body_box
lay_walk_node.scb_px:
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.eq lay_walk_node.scb_st
    ldr w15, [x22, #84]    // sub eax, [r13 + NODE_STYLE_P_TOP]
    sub w8, w8, w15
    ldr w15, [x22, #88]    // sub eax, [r13 + NODE_STYLE_P_BOT]
    sub w8, w8, w15
    ldr w15, [x4, #108]    // sub eax, [r8 + CE_BT_W]
    sub w8, w8, w15
    ldr w15, [x4, #116]    // sub eax, [r8 + CE_BB_W]
    sub w8, w8, w15
    cmp w8, #0
    b.pl lay_walk_node.scb_st
    mov w8, #0
lay_walk_node.scb_st:
    str w8, [x19, #140]    // mov [rbx + LCTX_CB_H], eax
    b lay_walk_node.chk_body_box

lay_walk_node.set_pos_cb:
    ldr w8, [x28, #192]
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.cb_no_bl
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
lay_walk_node.cb_no_bl:
    str w8, [x19, #128]    // mov [rbx + LCTX_CB_X], eax
    ldr w8, [x28, #56]
    cbz x4, lay_walk_node.cb_no_bt
    ldr w15, [x4, #108]    // add eax, [r8 + CE_BT_W]
    add w8, w8, w15
lay_walk_node.cb_no_bt:
    str w8, [x19, #132]    // mov [rbx + LCTX_CB_Y], eax
    ldr w8, [x28, #196]
    cbz x4, lay_walk_node.cb_w_st
    ldr w15, [x4, #120]    // sub eax, [r8 + CE_BL_W]
    sub w8, w8, w15
    ldr w15, [x4, #112]    // sub eax, [r8 + CE_BR_W]
    sub w8, w8, w15
lay_walk_node.cb_w_st:
    str w8, [x19, #136]    // mov [rbx + LCTX_CB_W], eax
    mov w8, #0
    cbz x4, lay_walk_node.cb_h_st
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #0
    b.gt lay_walk_node.cb_h_st
    b.eq lay_walk_node.cb_h_zero
// Resolve percentage height against parent CB_H ([rsp + 212]) for nested height:100% children!
    neg w8, w8
    ldr w2, [x28, #212]
    cmp w2, #0
    b.le lay_walk_node.cb_h_zero
    mul w8, w2, w8
    mov w2, #0
    mov w3, #10000
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    b lay_walk_node.cb_h_st
lay_walk_node.cb_h_zero:
// Fall back to CE_MIN_H (e.g. min-height: 32px on relative input wrappers) for top: 50% abs icons,
// or preserve parent fixed-height bar CB_H (<= 128px) for static-flow height:100% chains inside pos:rel!
    mov w8, #0
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.cb_h_st
    ldr w3, [x4, #92]    // mov ecx, [r8 + CE_MIN_H]
    cmp w3, #0
    b.gt lay_walk_node.cb_h_use_c
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_POS_REL
    tst w14, #0x100000
    b.eq lay_walk_node.cb_h_st
    ldr w3, [x28, #212]
    cmp w3, #0
    b.le lay_walk_node.cb_h_st
    cmp w3, #128
    b.gt lay_walk_node.cb_h_st
lay_walk_node.cb_h_use_c:
    mov w8, w3
lay_walk_node.cb_h_st:
    str w8, [x19, #140]    // mov [rbx + LCTX_CB_H], eax

lay_walk_node.chk_body_box:
// Skip TAG_BODY box UNLESS body has explicit width or border (like Acid1!)
    cmp w23, #6    // cmp r14d, TAG_BODY
    b.ne lay_walk_node.chk_any_box
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.walk_children
    ldr w8, [x4]    // mov eax, [r8 + CE_WIDTH]
    ldr w3, [x4, #108]    // mov ecx, [r8 + CE_BT_W]
    ldr w15, [x4, #112]    // or ecx, [r8 + CE_BR_W]
    orr w3, w3, w15
    ldr w15, [x4, #116]    // or ecx, [r8 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x4, #120]    // or ecx, [r8 + CE_BL_W]
    orr w3, w3, w15
    orr w8, w8, w3
    cmp w8, #0
    b.eq lay_walk_node.walk_children

lay_walk_node.chk_any_box:
    ldrb w8, [x22, #61]    // movzx eax, byte [r13 + NODE_STYLE_FLAGS]
    ldr w3, [x22, #36]    // mov ecx, [r13 + NODE_FLAGS]
    ldr x4, [x28, #144]
    mov w2, #0
    cbz x4, lay_walk_node.cab_test
    ldr w2, [x4, #152]    // mov edx, [r8 + CE_BG_URL_LEN]
    ldr w15, [x4, #108]    // or edx, [r8 + CE_BT_W]
    orr w2, w2, w15
    ldr w15, [x4, #112]    // or edx, [r8 + CE_BR_W]
    orr w2, w2, w15
    ldr w15, [x4, #116]    // or edx, [r8 + CE_BB_W]
    orr w2, w2, w15
    ldr w15, [x4, #120]    // or edx, [r8 + CE_BL_W]
    orr w2, w2, w15
    ldr w15, [x4, #4]    // or edx, [r8 + CE_HEIGHT]
    orr w2, w2, w15
    ldr w15, [x4, #92]    // or edx, [r8 + CE_MIN_H]
    orr w2, w2, w15
    ldr w15, [x4, #96]    // or edx, [r8 + CE_MAX_H]
    orr w2, w2, w15
    ldrb w1, [x4, #251]    // movzx esi, byte [r8 + CE_EXTRA_FLAGS]
    and w1, w1, #0x60    // and esi, (CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    orr w2, w2, w1
    ldr w1, [x4, #80]    // mov esi, [r8 + CE_POS_MASK]
    and w1, w1, #0x4000000    // and esi, CEPM_HAS_MASK
    orr w2, w2, w1
lay_walk_node.cab_test:
    ldr w14, [x28, #336]
    cbnz w14, lay_walk_node.emit_box_bg
    mov w13, #10    // test al, (SFLAG_HAS_BG | SFLAG_HAS_BORDER)
    tst w8, w13
    b.ne lay_walk_node.emit_box_bg
    movz w13, #0x80    // test ecx, (NFLAG_HAS_SHADOW | NFLAG_OVERFLOW_HIDDEN)
    movk w13, #0x20, lsl #16
    tst w3, w13
    b.ne lay_walk_node.emit_box_bg
    cbz w2, lay_walk_node.box_pad_no_bg

lay_walk_node.emit_box_bg:
// Optional CSS3 box-shadow (LKIND_BOX_SHADOW painted via fb_draw_box_shadow BEFORE background!)
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_HAS_SHADOW
    tst w14, #0x80
    b.eq lay_walk_node.chk_real_bg
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.chk_real_bg
    stp x5, x8, [x28, #-16]!
    call lay_alloc_item
    mov x4, x8
    ldp x5, x8, [x28], #16
    cbz x4, lay_walk_node.chk_real_bg
    str w2, [x28, #136]    // shadow_item_idx
    mov w14, #12    // mov dword [r8 + LITEM_KIND], LKIND_BOX_SHADOW
    str w14, [x4]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x4, #4]    // mov [r8 + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    ldr w3, [x5, #28]    // mov ecx, [r9 + CE_SHADOW_COL]
    cbnz w3, lay_walk_node.sh_col_ok
    movz w3, #0x3300, lsl #16
lay_walk_node.sh_col_ok:
    str w3, [x4, #20]    // mov [r8 + LITEM_FG], ecx
    ldr w3, [x5, #308]    // mov ecx, [r9 + CE_SHADOW_SPREAD]
    str w3, [x4, #24]    // mov [r8 + LITEM_BG], ecx
    ldr w3, [x5, #16]    // mov ecx, [r9 + CE_SHADOW_X]
    str w3, [x4, #32]    // PTR_lo = sx
    ldr w3, [x5, #20]    // mov ecx, [r9 + CE_SHADOW_Y]
    str w3, [x4, #36]    // PTR_hi = sy
    ldr w3, [x5, #24]    // mov ecx, [r9 + CE_SHADOW_BLUR]
    str w3, [x4, #40]    // mov [r8 + LITEM_LEN], ecx
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d
    mov w0, #0
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.sh_chk_inset
    lsl w3, w3, #8
    orr w0, w0, w3
    orr w0, w0, #0x8    // or edi, LFLAG_ROUNDED
lay_walk_node.sh_chk_inset:
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_SHADOW_INSET
    tst w14, #0x2000000
    b.eq lay_walk_node.sh_set_fl
    orr w0, w0, #0x10000    // or edi, LFLAG_SHADOW_INSET
lay_walk_node.sh_set_fl:
    str w0, [x4, #44]    // mov [r8 + LITEM_FLAGS], edi

lay_walk_node.chk_real_bg:
// Check CSS4 linear-gradient / radial-gradient BEFORE solid background!
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.chk_solid_bg
    ldrb w3, [x5, #251]    // movzx ecx, byte [r9 + CE_EXTRA_FLAGS]
    tst w3, #0x60    // test ecx, (CEEF_GRAD_LINEAR | CEEF_GRAD_RADIAL)
    b.eq lay_walk_node.chk_solid_bg
    stp x5, x8, [x28, #-16]!
    str x3, [x28, #-8]!
    call lay_alloc_item
    mov x4, x8
    ldp x3, x5, [x28], #16
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_bg_image
    str w2, [x28, #48]    // box_item_idx
    tst w3, #0x20    // test ecx, CEEF_GRAD_LINEAR
    b.eq lay_walk_node.emit_grad_rad
    mov w14, #10    // mov dword [r8 + LITEM_KIND], LKIND_GRADIENT_LIN
    str w14, [x4]
    ldr w3, [x5, #260]    // mov ecx, [r9 + CE_GRAD_ANGLE]
    str w3, [x4, #40]    // mov [r8 + LITEM_LEN], ecx
    b lay_walk_node.emit_grad_common
lay_walk_node.emit_grad_rad:
    mov w14, #11    // mov dword [r8 + LITEM_KIND], LKIND_GRADIENT_RAD
    str w14, [x4]
lay_walk_node.emit_grad_common:
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x4, #4]    // mov [r8 + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    ldr w3, [x5, #252]    // mov ecx, [r9 + CE_GRAD_COL1]
    str w3, [x4, #20]    // mov [r8 + LITEM_FG], ecx
    ldr w3, [x5, #256]    // mov ecx, [r9 + CE_GRAD_COL2]
    str w3, [x4, #24]    // mov [r8 + LITEM_BG], ecx
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.chk_bg_image
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x4, #44]    // mov [r8 + LITEM_FLAGS], ecx
    b lay_walk_node.chk_bg_image

lay_walk_node.chk_solid_bg:
// CSS mask-image: NEVER paint an opaque solid rectangle when mask-image is active!
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.chk_solid_bg_go
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_HAS_MASK
    tst w14, #0x4000000
    b.ne lay_walk_node.chk_bg_image
lay_walk_node.chk_solid_bg_go:
    tst w8, #0x2    // test al, SFLAG_HAS_BG
    b.eq lay_walk_node.chk_unstyled_btn_bg
    str x8, [x28, #-8]!
    call lay_alloc_item
    mov x4, x8
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_bg_image
    str w2, [x28, #48]
    mov w14, #1    // mov dword [r8 + LITEM_KIND], LKIND_RECT
    str w14, [x4]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x4, #4]    // mov [r8 + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
    str w3, [x4, #24]    // mov [r8 + LITEM_BG], ecx
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.chk_bg_image
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x4, #44]    // mov [r8 + LITEM_FLAGS], ecx
    b lay_walk_node.chk_bg_image

lay_walk_node.chk_unstyled_btn_bg:
    ldr w14, [x28, #336]
    cbz w14, lay_walk_node.chk_bg_image
    str x8, [x28, #-8]!
    call lay_alloc_item
    mov x4, x8
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_bg_image
    str w2, [x28, #48]
    mov w14, #1    // mov dword [r8 + LITEM_KIND], LKIND_RECT
    str w14, [x4]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x4, #4]    // mov [r8 + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    movz w14, #0xf8fa    // mov dword [r8 + LITEM_BG], COL_BTN_LIGHT_BG
    movk w14, #0xfff6, lsl #16
    str w14, [x4, #24]
    mov w14, #1544    // mov dword [r8 + LITEM_FLAGS], (6 << 8) | LFLAG_ROUNDED
    str w14, [x4, #44]
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d
// Subtle 1px light border for unstyled text button
    str x8, [x28, #-8]!
    call lay_alloc_item
    mov x4, x8
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_bg_image
    str w2, [x28, #52]
    mov w14, #7    // mov dword [r8 + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x4]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x4, #4]    // mov [r8 + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    movz w14, #0xd7de    // mov dword [r8 + LITEM_FG], COL_BORDER_LIGHT
    movk w14, #0xffd0, lsl #16
    str w14, [x4, #20]
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d

lay_walk_node.chk_bg_image:
// Optional CSS mask-image / -webkit-mask-image (external or data:image/svg+xml)!
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.chk_box_bdr
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_HAS_MASK
    tst w14, #0x4000000
    b.eq lay_walk_node.chk_bg_url
    ldr w3, [x5, #332]    // mov ecx, [r9 + CE_MASK_IMG_IDX]
    cmp w3, #0
    b.gt lay_walk_node.mi_have_idx
// Try inline data: URI decode (e.g. data:image/svg+xml,...)
    ldr w14, [x5, #328]    // cmp dword [r9 + CE_MASK_URL_LEN], 0
    cmp w14, #0
    b.le lay_walk_node.chk_box_bdr
    stp x5, x8, [x28, #-16]!
    ldr x0, [x5, #320]    // mov rdi, [r9 + CE_MASK_URL_PTR]
    ldr w1, [x5, #328]    // mov esi, [r9 + CE_MASK_URL_LEN]
    call lay_load_data_uri_image
    ldr x5, [x28], #8
    mov w3, w8
    ldr x8, [x28], #8
    cmp w3, #0
    b.mi lay_walk_node.chk_box_bdr    // mask failed to load -> omit solid square cleanly!
    b lay_walk_node.mi_emit
lay_walk_node.mi_have_idx:
    sub w3, w3, #1    // CE_MASK_IMG_IDX stores img_idx + 1
lay_walk_node.mi_emit:
    stp x5, x8, [x28, #-16]!
    str x3, [x28, #-8]!
    call lay_alloc_item
    ldr x3, [x28], #8    // img_idx
    ldr x5, [x28], #8
    mov x4, x8
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_box_bdr
    str w2, [x28, #188]    // reuse bg_img_idx so width/height gets patched cleanly!
    mov w14, #15    // mov dword [r8 + LITEM_KIND], LKIND_MASK_IMAGE
    str w14, [x4]
// Inset CSS mask-image by element horizontal padding (preserving ecx = img_idx!)
    ldr w8, [x19, #76]    // mov eax, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub eax, [rbx + LCTX_LEFT_X]
    sub w8, w8, w15
    ldr w0, [x19, #72]    // mov edi, [rbx + LCTX_LEFT_X]
    ldr w9, [x22, #92]    // mov r10d, [r13 + NODE_STYLE_P_LEFT]
    ldr w10, [x22, #96]    // mov r11d, [r13 + NODE_STYLE_P_RIGHT]
    add w10, w10, w9
    cmp w8, w10
    b.le lay_walk_node.mi_box_raw
    cmp w10, #0
    b.le lay_walk_node.mi_box_raw
    add w0, w0, w9
    sub w8, w8, w10
lay_walk_node.mi_box_raw:
    str w0, [x4, #4]    // mov [r8 + LITEM_X], edi
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    str w8, [x4, #12]    // mov [r8 + LITEM_W], eax
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    str w3, [x4, #40]    // mov [r8 + LITEM_LEN], ecx  ; img_idx
// Tint color = element background-color (fallback foreground color if bg alpha==0)
    ldr w0, [x22, #52]    // mov edi, [r13 + NODE_STYLE_BG]
    tst w0, #0xff000000
    b.ne lay_walk_node.mi_tint_ok
    ldr w0, [x22, #48]    // mov edi, [r13 + NODE_STYLE_FG]
    tst w0, #0xff000000
    b.ne lay_walk_node.mi_tint_ok
    movz w0, #0x2122
    movk w0, #0xff20, lsl #16
lay_walk_node.mi_tint_ok:
    str w0, [x4, #20]    // mov [r8 + LITEM_FG], edi
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d
    b lay_walk_node.chk_box_bdr

lay_walk_node.chk_bg_url:
// Optional CSS background-image: url(data:...)!
    ldr w14, [x5, #152]    // cmp dword [r9 + CE_BG_URL_LEN], 0
    cmp w14, #0
    b.le lay_walk_node.chk_box_bdr
    stp x5, x8, [x28, #-16]!
    ldr x0, [x5, #144]    // mov rdi, [r9 + CE_BG_URL_PTR]
    ldr w1, [x5, #152]    // mov esi, [r9 + CE_BG_URL_LEN]
    call lay_load_data_uri_image
    ldr x5, [x28], #8
    mov w3, w8
    ldr x8, [x28], #8
    cmp w3, #0
    b.mi lay_walk_node.chk_box_bdr
    stp x5, x8, [x28, #-16]!
    str x3, [x28, #-8]!
    call lay_alloc_item
    ldr x3, [x28], #8    // img_idx
    ldr x5, [x28], #8
    mov x4, x8
    ldr x8, [x28], #8
    cbz x4, lay_walk_node.chk_box_bdr
    str w2, [x28, #188]    // bg_img_idx
    mov w14, #9    // mov dword [r8 + LITEM_KIND], LKIND_BG_IMAGE
    str w14, [x4]
    ldr w0, [x19, #72]    // mov edi, [rbx + LCTX_LEFT_X]
    str w0, [x4, #4]    // mov [r8 + LITEM_X], edi
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x4, #8]    // mov [r8 + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    ldr w15, [x19, #72]    // sub edi, [rbx + LCTX_LEFT_X]
    sub w0, w0, w15
    str w0, [x4, #12]    // mov [r8 + LITEM_W], edi
    str wzr, [x4, #16]    // mov dword [r8 + LITEM_H], 0
    str w3, [x4, #40]    // mov [r8 + LITEM_LEN], ecx
    ldr w0, [x5, #156]    // mov edi, [r9 + CE_BG_POS_X]
    str w0, [x4, #20]    // mov [r8 + LITEM_FG], edi
    ldr w0, [x5, #160]    // mov edi, [r9 + CE_BG_POS_Y]
    str w0, [x4, #24]    // mov [r8 + LITEM_BG], edi
    ldr w0, [x5, #80]    // mov edi, [r9 + CE_POS_MASK]
    and w0, w0, #0x300    // and edi, (CEPM_BG_FIXED | CEPM_BG_NOREPEAT)
    str w0, [x4, #44]    // mov [r8 + LITEM_FLAGS], edi
    str w21, [x4, #48]    // mov [r8 + LITEM_NODE_IDX], r12d

lay_walk_node.chk_box_bdr:
// Check if per-side borders are specified on CssExt!
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.legacy_bdr
    ldr w3, [x5, #108]    // mov ecx, [r9 + CE_BT_W]
    ldr w15, [x5, #112]    // or ecx, [r9 + CE_BR_W]
    orr w3, w3, w15
    ldr w15, [x5, #116]    // or ecx, [r9 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x5, #120]    // or ecx, [r9 + CE_BL_W]
    orr w3, w3, w15
    cbz w3, lay_walk_node.legacy_bdr

// Uniform 4-side rounded border (border-radius > 0): emit crisp LKIND_RECT_OUTLINE with LFLAG_ROUNDED!
    ldrb w1, [x22, #62]    // movzx esi, byte [r13 + NODE_STYLE_RADIUS]
    cbz w1, lay_walk_node.per_side_bdr
    ldr w3, [x5, #108]    // mov ecx, [r9 + CE_BT_W]
    cmp w3, #0
    b.le lay_walk_node.per_side_bdr
    ldr w15, [x5, #112]    // cmp ecx, [r9 + CE_BR_W]
    cmp w3, w15
    b.ne lay_walk_node.per_side_bdr
    ldr w15, [x5, #116]    // cmp ecx, [r9 + CE_BB_W]
    cmp w3, w15
    b.ne lay_walk_node.per_side_bdr
    ldr w15, [x5, #120]    // cmp ecx, [r9 + CE_BL_W]
    cmp w3, w15
    b.ne lay_walk_node.per_side_bdr
    ldr w0, [x5, #124]    // mov edi, [r9 + CE_BT_COL]
    tst w0, #0xff000000
    b.eq lay_walk_node.per_side_bdr
    ldr w15, [x5, #128]    // cmp edi, [r9 + CE_BR_COL]
    cmp w0, w15
    b.ne lay_walk_node.per_side_bdr
    ldr w15, [x5, #132]    // cmp edi, [r9 + CE_BB_COL]
    cmp w0, w15
    b.ne lay_walk_node.per_side_bdr
    ldr w15, [x5, #136]    // cmp edi, [r9 + CE_BL_COL]
    cmp w0, w15
    b.ne lay_walk_node.per_side_bdr
    stp x3, x5, [x28, #-16]!
    stp x1, x0, [x28, #-16]!
    call lay_alloc_item
    ldr x1, [x28], #8    // radius
    ldr x0, [x28], #8    // border_col
    ldr x3, [x28], #8    // border_w
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.box_pad
    str w2, [x28, #52]    // border_item_idx (height/width patched cleanly in .ac_block!)
    mov w14, #7    // mov dword [rax + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x8]
    ldr w2, [x28, #192]
    str w2, [x8, #4]    // mov [rax + LITEM_X], edx
    ldr w2, [x28, #56]
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    ldr w2, [x28, #196]
    str w2, [x8, #12]    // mov [rax + LITEM_W], edx
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    str w0, [x8, #20]    // mov [rax + LITEM_FG], edi
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    cmp w3, #15
    b.le lay_walk_node.rbw_ok
    mov w3, #15
lay_walk_node.rbw_ok:
    lsl w3, w3, #16
    lsl w1, w1, #8
    orr w3, w3, w1
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
    b lay_walk_node.box_pad

lay_walk_node.per_side_bdr:
// Emit up to 4 per-side border rects (heights/bottom-Y patched in .ac_block!)
// Top border
    ldr w3, [x5, #108]    // mov ecx, [r9 + CE_BT_W]
    cmp w3, #0
    b.le lay_walk_node.pb_r
    ldr w1, [x5, #124]    // mov esi, [r9 + CE_BT_COL]
    tst w1, #0xff000000
    b.eq lay_walk_node.pb_r
    str x5, [x28, #-8]!
    call lay_alloc_item
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.pb_r
    str w2, [x28, #172]    // bdr_t_idx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #192]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #196]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    ldr w3, [x5, #108]    // mov ecx, [r9 + CE_BT_W]
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    ldr w3, [x5, #124]    // mov ecx, [r9 + CE_BT_COL]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.pb_r:
// Right border
    ldr w3, [x5, #112]    // mov ecx, [r9 + CE_BR_W]
    cmp w3, #0
    b.le lay_walk_node.pb_b
    ldr w1, [x5, #128]    // mov esi, [r9 + CE_BR_COL]
    tst w1, #0xff000000
    b.eq lay_walk_node.pb_b
    str x5, [x28, #-8]!
    call lay_alloc_item
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.pb_b
    str w2, [x28, #176]    // bdr_r_idx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #192]
    ldr w15, [x28, #196]
    add w3, w3, w15
    ldr w15, [x5, #112]    // sub ecx, [r9 + CE_BR_W]
    sub w3, w3, w15
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x5, #112]    // mov ecx, [r9 + CE_BR_W]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    ldr w3, [x5, #128]    // mov ecx, [r9 + CE_BR_COL]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.pb_b:
// Bottom border
    ldr w3, [x5, #116]    // mov ecx, [r9 + CE_BB_W]
    str w3, [x28, #260]    // bdr_bot_w
    cmp w3, #0
    b.le lay_walk_node.pb_l
    ldr w1, [x5, #132]    // mov esi, [r9 + CE_BB_COL]
    tst w1, #0xff000000
    b.eq lay_walk_node.pb_l
    str x5, [x28, #-8]!
    call lay_alloc_item
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.pb_l
    str w2, [x28, #180]    // bdr_b_idx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #192]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #196]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    ldr w3, [x5, #116]    // mov ecx, [r9 + CE_BB_W]
    str w3, [x8, #16]    // mov [rax + LITEM_H], ecx
    ldr w3, [x5, #132]    // mov ecx, [r9 + CE_BB_COL]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.pb_l:
// Left border
    ldr w3, [x5, #120]    // mov ecx, [r9 + CE_BL_W]
    cmp w3, #0
    b.le lay_walk_node.box_pad
    ldr w1, [x5, #136]    // mov esi, [r9 + CE_BL_COL]
    tst w1, #0xff000000
    b.eq lay_walk_node.box_pad
    str x5, [x28, #-8]!
    call lay_alloc_item
    ldr x5, [x28], #8
    cbz x8, lay_walk_node.box_pad
    str w2, [x28, #184]    // bdr_l_idx
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #192]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x5, #120]    // mov ecx, [r9 + CE_BL_W]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    ldr w3, [x5, #136]    // mov ecx, [r9 + CE_BL_COL]
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    b lay_walk_node.box_pad

lay_walk_node.legacy_bdr:
    tst w8, #0x8    // test al, SFLAG_HAS_BORDER
    b.eq lay_walk_node.box_pad
    call lay_alloc_item
    cbz x8, lay_walk_node.box_pad
    str w2, [x28, #52]
    mov w14, #7    // mov dword [rax + LITEM_KIND], LKIND_RECT_OUTLINE
    str w14, [x8]
    ldr w3, [x19, #72]    // mov ecx, [rbx + LCTX_LEFT_X]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w1, [x19, #52]    // mov esi, [rbx + LCTX_CUR_Y]
    str w1, [x8, #8]    // mov [rax + LITEM_Y], esi
    ldr w0, [x19, #76]    // mov edi, [rbx + LCTX_RIGHT_X]
    sub w0, w0, w3
    str w0, [x8, #12]    // mov [rax + LITEM_W], edi
    mov w14, #16    // mov dword [rax + LITEM_H], 16
    str w14, [x8, #16]
    ldr w3, [x22, #64]    // mov ecx, [r13 + NODE_STYLE_BORDER_COL]
    str w3, [x8, #20]    // mov [rax + LITEM_FG], ecx
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.box_pad
    ldr w3, [x5, #8]    // mov ecx, [r9 + CE_BORDER_W]
    cmp w3, #1
    b.le lay_walk_node.box_pad
    cmp w3, #15
    b.le lay_walk_node.bw_enc
    mov w3, #15
lay_walk_node.bw_enc:
    lsl w3, w3, #16
    ldr w14, [x8, #44]    // or [rax + LITEM_FLAGS], ecx
    orr w14, w14, w3
    str w14, [x8, #44]

lay_walk_node.box_pad:
// Advance LINE_START_I past the full-width box/border items so inline centering never shifts them!
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    ldr x5, [x28, #144]
// Top border + top padding (honor CEPM_PT_SET so explicit padding: 0 stays 0!)
    mov w2, #0
    cbz x5, lay_walk_node.bp_pt
    ldr w2, [x5, #108]    // mov edx, [r9 + CE_BT_W]
lay_walk_node.bp_pt:
    ldr w8, [x22, #84]    // mov eax, [r13 + NODE_STYLE_P_TOP]
    cbz x5, lay_walk_node.bp_pt_def
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_PT_SET
    tst w14, #0x20000
    b.ne lay_walk_node.bp_t
lay_walk_node.bp_pt_def:
    cbnz w8, lay_walk_node.bp_t
// Flex/Grid/Button containers use exact CSS padding (except 4px for unstyled text button)
    ldr w14, [x28, #324]
    cbnz w14, lay_walk_node.bp_t
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_walk_node.bp_pt_leg
    ldr w14, [x28, #336]
    cbz w14, lay_walk_node.bp_t
    mov w8, #4
    b lay_walk_node.bp_t
lay_walk_node.bp_pt_leg:
// Only inject legacy default 6px vertical padding for <pre>/<blockquote> without explicit CSS padding
    cmp w23, #25    // cmp r14d, TAG_PRE
    b.eq lay_walk_node.bp_pt_chk
    cmp w23, #27    // cmp r14d, TAG_BLOCKQUOTE
    b.ne lay_walk_node.bp_t
lay_walk_node.bp_pt_chk:
    cbz x5, lay_walk_node.bp_t6
    ldr w3, [x5, #4]    // mov ecx, [r9 + CE_HEIGHT]
    ldr w15, [x5, #108]    // or ecx, [r9 + CE_BT_W]
    orr w3, w3, w15
    ldr w15, [x5, #116]    // or ecx, [r9 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x5, #120]    // or ecx, [r9 + CE_BL_W]
    orr w3, w3, w15
    ldr w15, [x5, #112]    // or ecx, [r9 + CE_BR_W]
    orr w3, w3, w15
    cbnz w3, lay_walk_node.bp_t
lay_walk_node.bp_t6:
    mov w8, #6
lay_walk_node.bp_t:
    add w8, w8, w2
    cmp w8, #0
    b.le lay_walk_node.bp_t_no_mc
// Non-zero top border or top padding prevents parent/child top-margin collapsing!
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
lay_walk_node.bp_t_no_mc:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]

// Bottom padding + bottom border
    mov w2, #0
    cbz x5, lay_walk_node.bp_pb
    ldr w2, [x5, #116]    // mov edx, [r9 + CE_BB_W]
lay_walk_node.bp_pb:
    ldr w8, [x22, #88]    // mov eax, [r13 + NODE_STYLE_P_BOT]
    cbz x5, lay_walk_node.bp_pb_def
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_PB_SET
    tst w14, #0x40000
    b.ne lay_walk_node.bp_b
lay_walk_node.bp_pb_def:
    cbnz w8, lay_walk_node.bp_b
    ldr w14, [x28, #324]
    cbnz w14, lay_walk_node.bp_b
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_walk_node.bp_pb_leg
    ldr w14, [x28, #336]
    cbz w14, lay_walk_node.bp_b
    mov w8, #4
    b lay_walk_node.bp_b
lay_walk_node.bp_pb_leg:
    cmp w23, #25    // cmp r14d, TAG_PRE
    b.eq lay_walk_node.bp_pb_chk
    cmp w23, #27    // cmp r14d, TAG_BLOCKQUOTE
    b.ne lay_walk_node.bp_b
lay_walk_node.bp_pb_chk:
    cbz x5, lay_walk_node.bp_b6
    ldr w3, [x5, #4]    // mov ecx, [r9 + CE_HEIGHT]
    ldr w15, [x5, #108]    // or ecx, [r9 + CE_BT_W]
    orr w3, w3, w15
    ldr w15, [x5, #116]    // or ecx, [r9 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x5, #120]    // or ecx, [r9 + CE_BL_W]
    orr w3, w3, w15
    ldr w15, [x5, #112]    // or ecx, [r9 + CE_BR_W]
    orr w3, w3, w15
    cbnz w3, lay_walk_node.bp_b
lay_walk_node.bp_b6:
    mov w8, #6
lay_walk_node.bp_b:
    add w8, w8, w2
    str w8, [x28, #68]

// Left/Right padding + Left/Right borders (honor CEPM_PL_SET/CEPM_PR_SET!)
    ldr w8, [x22, #92]    // mov eax, [r13 + NODE_STYLE_P_LEFT]
    ldr w3, [x22, #96]    // mov ecx, [r13 + NODE_STYLE_P_RIGHT]
    ldr w14, [x28, #324]
    cbnz w14, lay_walk_node.bp_add_hbdr
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_walk_node.bp_h_leg
    ldr w14, [x28, #336]
    cbz w14, lay_walk_node.bp_add_hbdr
    mov w4, w8
    orr w4, w4, w3
    cmp w4, #0
    b.ne lay_walk_node.bp_add_hbdr
    mov w8, #10
    mov w3, #10
    b lay_walk_node.bp_add_hbdr
lay_walk_node.bp_h_leg:
// Only inject legacy default 8px horizontal padding for <pre>/<blockquote> without explicit CSS padding
    cmp w23, #25    // cmp r14d, TAG_PRE
    b.eq lay_walk_node.bp_h_chk_css
    cmp w23, #27    // cmp r14d, TAG_BLOCKQUOTE
    b.ne lay_walk_node.bp_add_hbdr
lay_walk_node.bp_h_chk_css:
    cbz x5, lay_walk_node.bp_hdef
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], (CEPM_PL_SET | CEPM_PR_SET)
    tst w14, #0x180000
    b.ne lay_walk_node.bp_add_hbdr
    ldr w2, [x5]    // mov edx, [r9 + CE_WIDTH]
    ldr w15, [x5, #4]    // or edx, [r9 + CE_HEIGHT]
    orr w2, w2, w15
    ldr w15, [x5, #108]    // or edx, [r9 + CE_BT_W]
    orr w2, w2, w15
    ldr w15, [x5, #116]    // or edx, [r9 + CE_BB_W]
    orr w2, w2, w15
    ldr w15, [x5, #120]    // or edx, [r9 + CE_BL_W]
    orr w2, w2, w15
    ldr w15, [x5, #112]    // or edx, [r9 + CE_BR_W]
    orr w2, w2, w15
    cbnz w2, lay_walk_node.bp_add_hbdr
lay_walk_node.bp_hdef:
    mov w4, w8
    orr w4, w4, w3
    cmp w4, #0
    b.ne lay_walk_node.bp_add_hbdr
    mov w8, #8
    mov w3, #8
lay_walk_node.bp_add_hbdr:
    cbz x5, lay_walk_node.bp_hpad
    ldr w15, [x5, #120]    // add eax, [r9 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x5, #112]    // add ecx, [r9 + CE_BR_W]
    add w3, w3, w15
lay_walk_node.bp_hpad:
    ldr w2, [x19, #72]    // mov edx, [rbx + LCTX_LEFT_X]
    add w2, w2, w8
    ldr w1, [x19, #76]    // mov esi, [rbx + LCTX_RIGHT_X]
    sub w1, w1, w3
    cmp w2, w1
    b.gt lay_walk_node.emit_clip_push
    str w2, [x19, #72]    // mov [rbx + LCTX_LEFT_X], edx
    str w1, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], esi
    str w2, [x19, #48]    // mov [rbx + LCTX_CUR_X], edx
    str w2, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], edx
    b lay_walk_node.emit_clip_push

lay_walk_node.box_pad_no_bg:
// Even without bg/border, honor explicit CSS padding!
    ldr w8, [x22, #84]    // mov eax, [r13 + NODE_STYLE_P_TOP]
    cmp w8, #0
    b.le lay_walk_node.bpnb_pt0
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
lay_walk_node.bpnb_pt0:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]
    ldr w8, [x22, #88]    // mov eax, [r13 + NODE_STYLE_P_BOT]
    str w8, [x28, #68]
    ldr w8, [x22, #92]    // mov eax, [r13 + NODE_STYLE_P_LEFT]
    ldr w3, [x22, #96]    // mov ecx, [r13 + NODE_STYLE_P_RIGHT]
    mov w4, w8
    orr w4, w4, w3
    cmp w4, #0
    b.eq lay_walk_node.emit_clip_push
    ldr w14, [x19, #72]    // add [rbx + LCTX_LEFT_X], eax
    add w14, w14, w8
    str w14, [x19, #72]
    ldr w14, [x19, #76]    // sub [rbx + LCTX_RIGHT_X], ecx
    sub w14, w14, w3
    str w14, [x19, #76]
    ldr w2, [x19, #72]    // mov edx, [rbx + LCTX_LEFT_X]
    str w2, [x19, #48]    // mov [rbx + LCTX_CUR_X], edx
    str w2, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], edx

lay_walk_node.emit_clip_push:
// Emit LKIND_CLIP_PUSH for overflow:hidden boxes (excluding <body>/<html>)
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    tst w14, #0x200000
    b.eq lay_walk_node.walk_children
    cmp w23, #6    // cmp r14d, TAG_BODY
    b.eq lay_walk_node.walk_children
    cmp w23, #1    // cmp r14d, TAG_HTML
    b.eq lay_walk_node.walk_children
    call lay_alloc_item
    cbz x8, lay_walk_node.walk_children
    str w2, [x28, #316]    // clip_push_idx
    mov w14, #13    // mov dword [rax + LITEM_KIND], LKIND_CLIP_PUSH
    str w14, [x8]
    ldr w3, [x28, #192]
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #196]
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], ecx
    b lay_walk_node.walk_children

// ------------------------------------------------------------------------
// Inline Horizontal Margin/Padding Helper (<a>, <b>, <span>, inline divs)
// ------------------------------------------------------------------------
lay_walk_node.inline_walk:
// Inline background pill (e.g. <span style="background: #262626; padding: 2px 6px; border-radius: 4px">)
    ldrb w14, [x22, #61]    // test byte [r13 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    tst w14, #0x2
    b.eq lay_walk_node.iw_ml
    ldr w3, [x22, #52]    // mov ecx, [r13 + NODE_STYLE_BG]
    tst w3, #0xff000000
    b.eq lay_walk_node.iw_ml
    str x3, [x28, #-8]!
    call lay_alloc_item
    ldr x3, [x28], #8
    cbz x8, lay_walk_node.iw_ml
    str w2, [x28, #48]    // box_item_idx (patched tightly around inline text in .after_children!)
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    str wzr, [x8, #4]    // mov dword [rax + LITEM_X], 0
    str wzr, [x8, #8]    // mov dword [rax + LITEM_Y], 0
    str wzr, [x8, #12]    // mov dword [rax + LITEM_W], 0
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    str w3, [x8, #24]    // mov [rax + LITEM_BG], ecx
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.iw_ml
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
lay_walk_node.iw_ml:
    ldr w8, [x22, #76]    // mov eax, [r13 + NODE_STYLE_M_LEFT]
    ldr w15, [x22, #92]    // add eax, [r13 + NODE_STYLE_P_LEFT]
    add w8, w8, w15
    cmp w8, #0
    b.le lay_walk_node.iw_mr
    cmp w8, #64
    b.le lay_walk_node.iw_ml_ok
    mov w8, #64
lay_walk_node.iw_ml_ok:
    ldr w3, [x19, #48]    // mov ecx, [rbx + LCTX_CUR_X]
    add w3, w3, w8
    ldr w15, [x19, #76]    // cmp ecx, [rbx + LCTX_RIGHT_X]
    cmp w3, w15
    b.ge lay_walk_node.iw_mr
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
lay_walk_node.iw_mr:
    ldr w8, [x22, #80]    // mov eax, [r13 + NODE_STYLE_M_RIGHT]
    ldr w15, [x22, #96]    // add eax, [r13 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    cmp w8, #0
    b.le lay_walk_node.walk_children
    cmp w8, #64
    b.le lay_walk_node.iw_mr_ok
    mov w8, #64
lay_walk_node.iw_mr_ok:
    str w8, [x28, #108]

// ------------------------------------------------------------------------
// Walk all child nodes (or horizontal <tr> column layout)
// ------------------------------------------------------------------------
lay_walk_node.walk_children:
// Snapshot item index where children start (for shrink-to-fit & empty block detection)
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr w3, [x8, #8]    // mov ecx, [rax + LAY_ITEM_COUNT]
    str w3, [x28, #284]

// CSS2.1 §9.4.1 / Flexbox / Grid: Establish a new Block Formatting Context (BFC)
    ldr w8, [x22, #36]    // mov eax, [r13 + NODE_FLAGS]
    movz w13, #0x8    // test eax, (NFLAG_FLOAT_LEFT | NFLAG_FLOAT_RIGHT | NFLAG_POS_ABS | NFLAG_POS_FIXED | NFLAG_OVERFLOW_HIDDEN)
    movk w13, #0x2b, lsl #16
    tst w8, w13
    b.ne lay_walk_node.enter_bfc
    ldr w14, [x28, #244]
    cbnz w14, lay_walk_node.enter_bfc
    ldr w14, [x28, #324]
    cbnz w14, lay_walk_node.enter_bfc
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_TABLE
    cmp w14, #6
    b.eq lay_walk_node.enter_bfc
    ldrb w14, [x22, #56]    // cmp byte [r13 + NODE_STYLE_DISPLAY], DISPLAY_TABLE_CELL
    cmp w14, #8
    b.eq lay_walk_node.enter_bfc
    b lay_walk_node.wc_before_pseudo

lay_walk_node.enter_bfc:
    mov w14, #1    // has_bfc = 1
    str w14, [x28, #280]
    adrp x16, g_flt_left_w
    ldr w8, [x16, :lo12:g_flt_left_w]
    str w8, [x28, #264]
    adrp x16, g_flt_left_end_y
    ldr w8, [x16, :lo12:g_flt_left_end_y]
    str w8, [x28, #268]
    adrp x16, g_flt_right_w
    ldr w8, [x16, :lo12:g_flt_right_w]
    str w8, [x28, #272]
    adrp x16, g_flt_right_end_y
    ldr w8, [x16, :lo12:g_flt_right_end_y]
    str w8, [x28, #276]
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
    adrp x16, g_flt_left_end_y
    str wzr, [x16, :lo12:g_flt_left_end_y]
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]
    adrp x16, g_flt_right_end_y
    str wzr, [x16, :lo12:g_flt_right_end_y]

lay_walk_node.wc_before_pseudo:
// Emit optional ::before pseudo-element!
// CEPF_ABS ::before boxes are allocated BEFORE children (painting BEHIND them per CSS Appendix E!)
// and patched with finalized box geometry in .ac_block!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.wc_dispatch
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_BEF_BOX
    tst w14, #0x400
    b.eq lay_walk_node.wc_bef_txt
    ldr w14, [x4, #336]    // test dword [r8 + CE_BEF_FLAGS], CEPF_ABS
    tst w14, #0x1
    b.ne lay_walk_node.wc_bef_abs
    add x0, x4, #164    // lea rdi, [r8 + CE_BEF_BT_W]
    mov w1, w21
    call lay_emit_pseudo_box
    ldr x4, [x28, #144]
    b lay_walk_node.wc_bef_txt
lay_walk_node.wc_bef_abs:
    ldr w0, [x4, #196]    // mov edi, [r8 + CE_BEF_BG]
    tst w0, #0xff000000
    b.eq lay_walk_node.wc_bef_txt
    stp x0, x4, [x28, #-16]!
    call lay_alloc_item
    ldr x0, [x28], #8    // bg_col
    ldr x4, [x28], #8
    cbz x8, lay_walk_node.wc_bef_txt
    str w2, [x28, #340]    // bef_box_idx (patched in .ac_block!)
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w3, [x28, #192]    // box_x0
    str w3, [x8, #4]    // mov [rax + LITEM_X], ecx
    ldr w3, [x28, #56]    // box_start_y
    str w3, [x8, #8]    // mov [rax + LITEM_Y], ecx
    ldr w3, [x28, #196]    // box_w
    str w3, [x8, #12]    // mov [rax + LITEM_W], ecx
    str wzr, [x8, #16]    // mov dword [rax + LITEM_H], 0
    str w0, [x8, #24]    // mov [rax + LITEM_BG], edi
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    ldrb w3, [x22, #62]    // movzx ecx, byte [r13 + NODE_STYLE_RADIUS]
    cbz w3, lay_walk_node.wc_bef_txt
    lsl w3, w3, #8
    orr w3, w3, #0x8    // or ecx, LFLAG_ROUNDED
    str w3, [x8, #44]    // mov [rax + LITEM_FLAGS], ecx
lay_walk_node.wc_bef_txt:
    ldr w1, [x4, #48]    // mov esi, [r8 + CE_BEFORE_LEN]
    cmp w1, #0
    b.le lay_walk_node.wc_dispatch
    ldr x0, [x4, #40]    // mov rdi, [r8 + CE_BEFORE_PTR]
    cbz x0, lay_walk_node.wc_dispatch
    mov w2, w21
    call lay_flow_text

lay_walk_node.wc_dispatch:
    ldr w14, [x28, #324]
    cmp w14, #1
    b.eq lay_walk_node.wc_flex
    ldr w14, [x28, #324]
    cmp w14, #2
    b.eq lay_walk_node.wc_grid
    ldr w14, [x28, #112]
    cbz w14, lay_walk_node.wc_normal
    mov w0, w21
    call lay_layout_tr_row
    cbnz w8, lay_walk_node.wc_after_pseudo
    b lay_walk_node.wc_normal
lay_walk_node.wc_flex:
    mov x0, x22
    call lay_layout_flex
    b lay_walk_node.wc_after_pseudo
lay_walk_node.wc_grid:
    mov x0, x22
    call lay_layout_grid
    b lay_walk_node.wc_after_pseudo
lay_walk_node.wc_normal:
// Shadow DOM v1: <slot> projects matching light-DOM children from enclosing shadow host!
    cmp w23, #58    // cmp r14d, TAG_SLOT
    b.ne lay_walk_node.wc_chk_shadow
    mov w0, w21
    call lay_walk_slot
    b lay_walk_node.wc_after_pseudo
lay_walk_node.wc_chk_shadow:
// Shadow DOM v1: if this host has an attached ShadowRoot, traverse ShadowRoot's children!
    ldr x0, [x19, #8]    // mov rdi, [rbx + LCTX_DOC]
    mov w1, w21
    call dom_get_shadow_root
    cmp w8, #0
    b.mi lay_walk_node.wc_light
    sxtw x8, w8
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w24, [x8, #12]    // mov r15d, [rax + NODE_FIRST_CHILD]
    b lay_walk_node.ch_loop
lay_walk_node.wc_light:
    ldr w24, [x22, #12]    // mov r15d, [r13 + NODE_FIRST_CHILD]
lay_walk_node.ch_loop:
    cmp w24, #0
    b.mi lay_walk_node.wc_after_pseudo
// Closed <details> without open attribute: render ONLY its <summary> child!
    ldr w14, [x28, #332]
    cbz w14, lay_walk_node.ch_walk
    sxtw x8, w24
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w14, [x8, #4]    // cmp dword [rax + NODE_TAG_ID], TAG_SUMMARY
    cmp w14, #49
    b.ne lay_walk_node.ch_skip_details
lay_walk_node.ch_walk:
    mov w0, w24
    call lay_walk_node
lay_walk_node.ch_skip_details:
    sxtw x8, w24
    lsl x8, x8, #7
    ldr x15, [x19, #24]    // add rax, [rbx + LCTX_NODES]
    add x8, x8, x15
    ldr w24, [x8, #20]    // mov r15d, [rax + NODE_NEXT_SIBLING]
    b lay_walk_node.ch_loop

lay_walk_node.wc_after_pseudo:
// Emit optional ::after pseudo-element (defer CEPF_ABS and CEPF_INLINE boxes to .ac_block!)
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.after_children
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_AFT_BOX
    tst w14, #0x800
    b.eq lay_walk_node.wc_aft_txt
    ldr w14, [x4, #344]    // test dword [r8 + CE_AFT_FLAGS], (CEPF_ABS | CEPF_INLINE)
    mov w13, #9
    tst w14, w13
    b.ne lay_walk_node.wc_aft_txt    // deferred to .ac_block!
    add x0, x4, #204    // lea rdi, [r8 + CE_AFT_BT_W]
    mov w1, w21
    call lay_emit_pseudo_box
    ldr x4, [x28, #144]
lay_walk_node.wc_aft_txt:
// Text ::after for horizontal flex containers was already placed inline in lay_layout_flex!
    ldr w14, [x28, #324]
    cmp w14, #1
    b.ne lay_walk_node.wc_aft_txt_go
    ldrb w8, [x22, #44]    // movzx eax, byte [r13 + NODE_STYLE_FLEX_DIR]
    and w8, w8, #0x7f
    // cmp eax, FLEX_DIR_ROW
    cbz w8, lay_walk_node.after_children
lay_walk_node.wc_aft_txt_go:
    ldr w1, [x4, #52]    // mov esi, [r8 + CE_AFTER_LEN]
    cmp w1, #0
    b.le lay_walk_node.after_children
    ldr x0, [x4, #56]    // mov rdi, [r8 + CE_AFTER_PTR]
    cbz x0, lay_walk_node.after_children
    mov w2, w21
    call lay_flow_text

lay_walk_node.after_children:
    // is_block?
    ldr w14, [x28, #60]
    cbnz w14, lay_walk_node.ac_block
// Patch inline background pill rect (if allocated in .inline_walk) to wrap emitted inline text!
    ldr w2, [x28, #48]
    cmp w2, #0
    b.mi lay_walk_node.ac_inl_mr
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    ldr w3, [x28, #284]    // children_istart
    ldr w10, [x5, #8]    // mov r11d, [r9 + LAY_ITEM_COUNT]
    mov w23, #0x7fffffff    // min_x
    mov w24, #0x80000001    // max_r
    mov w1, #0x7fffffff    // min_y
    mov w0, #0x80000001    // max_b
lay_walk_node.ibp_scan:
    cmp w3, w10
    b.ge lay_walk_node.ibp_done
    sxtw x8, w3
    lsl x8, x8, #6
    ldr w14, [x9, x8]    // cmp dword [r10 + rax + LITEM_KIND], LKIND_TEXT
    cmp w14, #2
    b.ne lay_walk_node.ibp_next
    add x16, x9, x8    // mov r8d, [r10 + rax + LITEM_X]
    ldr w4, [x16, #4]
    cmp w4, w23
    csel w23, w4, w23, lt
    add x16, x9, x8    // add r8d, [r10 + rax + LITEM_W]
    ldr w15, [x16, #12]
    add w4, w4, w15
    cmp w4, w24
    csel w24, w4, w24, gt
    add x16, x9, x8    // mov r8d, [r10 + rax + LITEM_Y]
    ldr w4, [x16, #8]
    cmp w4, w1
    csel w1, w4, w1, lt
    add x16, x9, x8    // add r8d, [r10 + rax + LITEM_H]
    ldr w15, [x16, #16]
    add w4, w4, w15
    cmp w4, w0
    csel w0, w4, w0, gt
lay_walk_node.ibp_next:
    add w3, w3, #1
    b lay_walk_node.ibp_scan
lay_walk_node.ibp_done:
    cmp w23, w24
    b.ge lay_walk_node.ibp_kill
    sxtw x2, w2
    lsl x2, x2, #6
    ldr w8, [x22, #92]    // mov eax, [r13 + NODE_STYLE_P_LEFT]
    sub w23, w23, w8
    ldr w3, [x22, #96]    // mov ecx, [r13 + NODE_STYLE_P_RIGHT]
    add w24, w24, w3
    sub w24, w24, w23    // pill_w
    ldr w8, [x22, #84]    // mov eax, [r13 + NODE_STYLE_P_TOP]
    sub w1, w1, w8
    ldr w3, [x22, #88]    // mov ecx, [r13 + NODE_STYLE_P_BOT]
    add w0, w0, w3
    sub w0, w0, w1    // pill_h
    add x16, x9, x2    // mov [r10 + rdx + LITEM_X], r14d
    str w23, [x16, #4]
    add x16, x9, x2    // mov [r10 + rdx + LITEM_Y], esi
    str w1, [x16, #8]
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], r15d
    str w24, [x16, #12]
    add x16, x9, x2    // mov [r10 + rdx + LITEM_H], edi
    str w0, [x16, #16]
    b lay_walk_node.ac_inl_mr
lay_walk_node.ibp_kill:
    sxtw x2, w2
    lsl x2, x2, #6
    str wzr, [x9, x2]    // mov dword [r10 + rdx + LITEM_KIND], 0
lay_walk_node.ac_inl_mr:
// Apply trailing inline margin-right + padding-right
    ldr w8, [x28, #108]
    cmp w8, #0
    b.le lay_walk_node.restore_ctx
    ldr w3, [x19, #48]    // mov ecx, [rbx + LCTX_CUR_X]
    ldr w15, [x19, #72]    // cmp ecx, [rbx + LCTX_LEFT_X]
    cmp w3, w15
    b.le lay_walk_node.restore_ctx
    add w3, w3, w8
    ldr w15, [x19, #76]    // cmp ecx, [rbx + LCTX_RIGHT_X]
    cmp w3, w15
    b.gt lay_walk_node.restore_ctx
    str w3, [x19, #48]    // mov [rbx + LCTX_CUR_X], ecx
    b lay_walk_node.restore_ctx
lay_walk_node.ac_block:
    mov w0, #0
    call lay_flush_line

// CSS2.1 §10.6.7: BFC auto height includes its floated children, then restore outer BFC floats!
    ldr w14, [x28, #280]
    cbz w14, lay_walk_node.ac_after_bfc
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    adrp x16, g_flt_left_end_y
    ldr w15, [x16, :lo12:g_flt_left_end_y]
    cmp w8, w15
    b.ge lay_walk_node.bfc_chk_r
    adrp x16, g_flt_left_end_y
    ldr w8, [x16, :lo12:g_flt_left_end_y]
lay_walk_node.bfc_chk_r:
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w8, w15
    b.ge lay_walk_node.bfc_set_y
    adrp x16, g_flt_right_end_y
    ldr w8, [x16, :lo12:g_flt_right_end_y]
lay_walk_node.bfc_set_y:
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
// Restore outer BFC float tracker
    ldr w8, [x28, #264]
    adrp x16, g_flt_left_w
    str w8, [x16, :lo12:g_flt_left_w]
    ldr w8, [x28, #268]
    adrp x16, g_flt_left_end_y
    str w8, [x16, :lo12:g_flt_left_end_y]
    ldr w8, [x28, #272]
    adrp x16, g_flt_right_w
    str w8, [x16, :lo12:g_flt_right_w]
    ldr w8, [x28, #276]
    adrp x16, g_flt_right_end_y
    str w8, [x16, :lo12:g_flt_right_end_y]
    str wzr, [x28, #280]
lay_walk_node.ac_after_bfc:

// CSS2.1 §10.3.5 / §10.3.7 / §10.3.9: Shrink-to-fit width for width:auto abs/inline-block/float!
    ldr w8, [x28, #240]    // is_abs_pos
    ldr w15, [x28, #244]    // is_inline_blk
    orr w8, w8, w15
    ldr w15, [x28, #308]    // flt_is_stf
    orr w8, w8, w15
    cmp w8, #0
    b.eq lay_walk_node.ac_add_pbot
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.do_stf
    // cmp dword [r8 + CE_WIDTH], 0
    ldr w14, [x4]    // explicit width already applied!
    cbnz w14, lay_walk_node.ac_add_pbot
lay_walk_node.do_stf:
// Compute min_x and max_r across all child items [children_istart .. LAY_ITEM_COUNT)
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    ldr w3, [x28, #284]    // children_istart
    ldr w2, [x5, #8]    // mov edx, [r9 + LAY_ITEM_COUNT]
    mov w10, #0x7fffffff    // min_x
    mov w24, #0x80000001    // max_r
lay_walk_node.stf_scan:
    cmp w3, w2
    b.ge lay_walk_node.stf_scan_done
    sxtw x8, w3
    lsl x8, x8, #6
    // cmp dword [r10 + rax + LITEM_KIND], 0
    ldr w14, [x9, x8]
    cbz w14, lay_walk_node.stf_snext
    add x16, x9, x8    // mov esi, [r10 + rax + LITEM_X]
    ldr w1, [x16, #4]
    cmp w1, w10
    b.ge lay_walk_node.stf_chk_r
    mov w10, w1
lay_walk_node.stf_chk_r:
    add x16, x9, x8    // add esi, [r10 + rax + LITEM_W]
    ldr w15, [x16, #12]
    add w1, w1, w15
    cmp w1, w24
    b.le lay_walk_node.stf_snext
    mov w24, w1
lay_walk_node.stf_snext:
    add w3, w3, #1
    b lay_walk_node.stf_scan

lay_walk_node.stf_scan_done:
// Also include explicit-width zero-item children recorded in LCTX_STF_MAX_R (e.g. strong { width: 6em })!
    ldr w8, [x19, #164]    // mov eax, [rbx + LCTX_STF_MAX_R]
    ldr w15, [x28, #192]
    cmp w8, w15
    b.le lay_walk_node.stf_chk_empty
    cmp w8, w24
    b.le lay_walk_node.stf_chk_empty
    mov w24, w8
    ldr w1, [x28, #192]
    ldr w15, [x22, #92]    // add esi, [r13 + NODE_STYLE_P_LEFT]
    add w1, w1, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.stf_min_st
    ldr w15, [x4, #120]    // add esi, [r8 + CE_BL_W]
    add w1, w1, w15
lay_walk_node.stf_min_st:
    cmp w10, w1
    b.le lay_walk_node.stf_chk_empty
    mov w10, w1
lay_walk_node.stf_chk_empty:
    cmp w10, w24
    b.gt lay_walk_node.stf_empty
// Desired inner left = box_x0 + p_left + bl_w
    ldr w8, [x28, #192]    // box_x0
    ldr w15, [x22, #92]    // add eax, [r13 + NODE_STYLE_P_LEFT]
    add w8, w8, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.stf_no_bl
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
lay_walk_node.stf_no_bl:
// If children (e.g. float:right inside width:auto abs box) started right of inner_left, pull them snug!
    cmp w10, w8
    b.le lay_walk_node.stf_calc_w
    mov w4, w8
    sub w4, w4, w10    // dx = inner_left - min_x (negative)
    mov w5, #0    // dy = 0
    stp x24, x10, [x28, #-16]!
    str x4, [x28, #-8]!
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w0, [x28, #308]    // children_istart
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    ldr w2, [x28, #188]
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    call lay_shift_range
    ldp x4, x24, [x28], #16
    ldr x10, [x28], #8
    add w10, w10, w4
    add w24, w24, w4
lay_walk_node.stf_calc_w:
// stf_w = (max_r - box_x0) + p_right + br_w (+ 10px fallback for unstyled text button)
    mov w8, w24
    ldr w15, [x28, #192]
    sub w8, w8, w15
    ldr w2, [x22, #96]    // mov edx, [r13 + NODE_STYLE_P_RIGHT]
    ldr w14, [x28, #336]
    cbz w14, lay_walk_node.stf_pr_ok
    mov w3, w2
    ldr w15, [x22, #92]    // or ecx, [r13 + NODE_STYLE_P_LEFT]
    orr w3, w3, w15
    cmp w3, #0
    b.ne lay_walk_node.stf_pr_ok
    mov w2, #10
lay_walk_node.stf_pr_ok:
    add w8, w8, w2
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.stf_patch
    ldr w15, [x4, #112]    // add eax, [r8 + CE_BR_W]
    add w8, w8, w15
    b lay_walk_node.stf_patch
lay_walk_node.stf_empty:
    ldr w8, [x22, #92]    // mov eax, [r13 + NODE_STYLE_P_LEFT]
    ldr w15, [x22, #96]    // add eax, [r13 + NODE_STYLE_P_RIGHT]
    add w8, w8, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.stf_patch
    ldr w15, [x4, #120]    // add eax, [r8 + CE_BL_W]
    add w8, w8, w15
    ldr w15, [x4, #112]    // add eax, [r8 + CE_BR_W]
    add w8, w8, w15
lay_walk_node.stf_patch:
    str w8, [x28, #196]    // box_w = stf_w
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    ldr w2, [x28, #136]    // shadow_item_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p0
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], eax
    str w8, [x16, #12]
lay_walk_node.stf_p0:
    ldr w2, [x28, #48]    // box_item_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p1
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], eax
    str w8, [x16, #12]
lay_walk_node.stf_p1:
    ldr w2, [x28, #188]    // bg_img_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p2
    sxtw x2, w2
    lsl x2, x2, #6
    mov w3, w8
    ldr w14, [x9, x2]    // cmp dword [r10 + rdx + LITEM_KIND], LKIND_MASK_IMAGE
    cmp w14, #15
    b.ne lay_walk_node.stf_bg_w
    ldr w1, [x22, #92]    // mov esi, [r13 + NODE_STYLE_P_LEFT]
    ldr w15, [x22, #96]    // add esi, [r13 + NODE_STYLE_P_RIGHT]
    add w1, w1, w15
    cmp w3, w1
    b.le lay_walk_node.stf_bg_w
    sub w3, w3, w1
lay_walk_node.stf_bg_w:
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], ecx
    str w3, [x16, #12]
lay_walk_node.stf_p2:
    ldr w2, [x28, #52]    // border_item_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p3
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], eax
    str w8, [x16, #12]
lay_walk_node.stf_p3:
    ldr w2, [x28, #172]    // bdr_t_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p4
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], eax
    str w8, [x16, #12]
lay_walk_node.stf_p4:
    ldr w2, [x28, #180]    // bdr_b_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_p5
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x9, x2    // mov [r10 + rdx + LITEM_W], eax
    str w8, [x16, #12]
lay_walk_node.stf_p5:
    ldr w2, [x28, #176]    // bdr_r_idx
    cmp w2, #0
    b.mi lay_walk_node.stf_resolve_defer
    sxtw x2, w2
    lsl x2, x2, #6
    ldr w3, [x28, #192]
    add w3, w3, w8
    add x16, x9, x2    // sub ecx, [r10 + rdx + LITEM_W]
    ldr w15, [x16, #12]
    sub w3, w3, w15
    add x16, x9, x2    // mov [r10 + rdx + LITEM_X], ecx
    str w3, [x16, #4]

lay_walk_node.stf_resolve_defer:
// Resolve deferred text-align:right/center items now that stf_w (eax) is known!
    str x8, [x28, #-8]!    // save stf_w
    ldr w3, [x28, #292]    // children_istart
    ldr w2, [x5, #8]    // mov edx, [r9 + LAY_ITEM_COUNT]
    mov w10, #0x80000001    // defer_max_r
    mov w24, #0    // defer_mode (0=none, 1=center, 2=right)
lay_walk_node.sdef_scan:
    cmp w3, w2
    b.ge lay_walk_node.sdef_apply
    sxtw x4, w3
    lsl x4, x4, #6
    add x16, x9, x4    // mov esi, [r10 + r8 + LITEM_FLAGS]
    ldr w1, [x16, #44]
    tst w1, #0xc0000    // test esi, (LFLAG_DEFER_R | LFLAG_DEFER_C)
    b.eq lay_walk_node.sdef_snext
    tst w1, #0x80000    // test esi, LFLAG_DEFER_R
    b.eq lay_walk_node.sdef_c
    mov w24, #2
    b lay_walk_node.sdef_mr
lay_walk_node.sdef_c:
    mov w24, #1
lay_walk_node.sdef_mr:
    add x16, x9, x4    // mov esi, [r10 + r8 + LITEM_X]
    ldr w1, [x16, #4]
    add x16, x9, x4    // add esi, [r10 + r8 + LITEM_W]
    ldr w15, [x16, #12]
    add w1, w1, w15
    cmp w1, w10
    b.le lay_walk_node.sdef_snext
    mov w10, w1
lay_walk_node.sdef_snext:
    add w3, w3, #1
    b lay_walk_node.sdef_scan
lay_walk_node.sdef_apply:
    cbz w24, lay_walk_node.sdef_done
// inner_right = box_x0 + stf_w - p_right - br_w
    ldr w1, [x28, #200]
    ldr w15, [x28]    // + stf_w
    add w1, w1, w15
    ldr w15, [x22, #96]    // sub esi, [r13 + NODE_STYLE_P_RIGHT]
    sub w1, w1, w15
    ldr x4, [x28, #152]
    cbz x4, lay_walk_node.sdef_dx
    ldr w15, [x4, #112]    // sub esi, [r8 + CE_BR_W]
    sub w1, w1, w15
lay_walk_node.sdef_dx:
    sub w1, w1, w10    // dx = inner_right - defer_max_r
    cmp w24, #1
    b.ne lay_walk_node.sdef_shift
    asr w1, w1, #1
lay_walk_node.sdef_shift:
    ldr w3, [x28, #292]
    ldr w2, [x5, #8]    // mov edx, [r9 + LAY_ITEM_COUNT]
lay_walk_node.sdef_sloop:
    cmp w3, w2
    b.ge lay_walk_node.sdef_done
    sxtw x4, w3
    lsl x4, x4, #6
    add x16, x9, x4    // test dword [r10 + r8 + LITEM_FLAGS], (LFLAG_DEFER_R | LFLAG_DEFER_C)
    ldr w14, [x16, #44]
    tst w14, #0xc0000
    b.eq lay_walk_node.sdef_shn
    add x16, x9, x4    // and dword [r10 + r8 + LITEM_FLAGS], ~(LFLAG_DEFER_R | LFLAG_DEFER_C)
    ldr w14, [x16, #44]
    and w14, w14, #0xfff3ffff
    str w14, [x16, #44]
    cmp w1, #0
    b.le lay_walk_node.sdef_shn
    add x16, x9, x4    // add [r10 + r8 + LITEM_X], esi
    ldr w14, [x16, #4]
    add w14, w14, w1
    str w14, [x16, #4]
lay_walk_node.sdef_shn:
    add w3, w3, #1
    b lay_walk_node.sdef_sloop
lay_walk_node.sdef_done:
    ldr x8, [x28], #8    // restore stf_w

// If width:auto float, update float_box_w and right-align if float:right!
    ldr w14, [x28, #308]
    cbz w14, lay_walk_node.stf_chk_ranchor
    str w8, [x28, #160]    // float_box_w = stf_w
    ldr w14, [x28, #152]    // float: right?
    cmp w14, #2
    b.ne lay_walk_node.stf_chk_ranchor
    ldr w3, [x28, #304]    // flt_orig_right
    sub w3, w3, w8    // desired_x0 = flt_orig_right - stf_w
    ldr w15, [x28, #192]    // dx = desired_x0 - box_x0
    sub w3, w3, w15
    cbz w3, lay_walk_node.stf_chk_ranchor
    ldr w14, [x28, #192]
    add w14, w14, w3
    str w14, [x28, #192]
    mov w4, w3
    mov w5, #0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w0, [x28, #168]
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    ldr w2, [x28, #164]
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    str x8, [x28, #-8]!
    call lay_shift_range
    ldr x8, [x28], #8

lay_walk_node.stf_chk_ranchor:
// If position:absolute with right:... and NO left:..., right-anchor box to cb_x + cb_w - CE_RIGHT!
    ldr w14, [x28, #240]
    cbz w14, lay_walk_node.ac_add_pbot
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.ac_add_pbot
    ldr w3, [x4, #80]    // mov ecx, [r8 + CE_POS_MASK]
    tst w3, #0x2    // test ecx, CEPM_LEFT
    b.ne lay_walk_node.ac_add_pbot
    tst w3, #0x4    // test ecx, CEPM_RIGHT
    b.eq lay_walk_node.ac_add_pbot
// desired_x0 = saved_cb_x + saved_cb_w - CE_RIGHT - m_right - stf_w
    ldr w3, [x28, #200]    // outer cb_x
    ldr w15, [x28, #208]    // + outer cb_w
    add w3, w3, w15
    ldr w15, [x4, #72]    // sub ecx, [r8 + CE_RIGHT]
    sub w3, w3, w15
    ldr w15, [x22, #80]    // sub ecx, [r13 + NODE_STYLE_M_RIGHT]
    sub w3, w3, w15
    sub w3, w3, w8    // - stf_w
    ldr w15, [x28, #192]    // dx = desired_x0 - current box_x0
    sub w3, w3, w15
    cbz w3, lay_walk_node.ac_add_pbot
    ldr w14, [x28, #192]
    add w14, w14, w3
    str w14, [x28, #192]
    mov w4, w3
    mov w5, #0
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w0, [x28, #168]    // node_istart
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    ldr w2, [x28, #164]
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    call lay_shift_range

lay_walk_node.ac_add_pbot:
// Clamp inner height >= 0 before adding p_bot + bb_w (CSS2.1: child negative margins
// cannot shrink a bordered/padded parent below its own borders + padding!)
    ldr w8, [x28, #68]    // p_bot + bb_w
    ldr w2, [x28, #56]    // box_start_y
    ldr w15, [x22, #84]    // add edx, [r13 + NODE_STYLE_P_TOP]
    add w2, w2, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.ac_chk_neg_in
    ldr w15, [x4, #108]    // add edx, [r8 + CE_BT_W]
    add w2, w2, w15
lay_walk_node.ac_chk_neg_in:
// Only clamp if this box has its own border or padding (so empty zero-height margin-only divs still collapse!)
    mov w1, w8
    ldr w15, [x22, #84]    // add esi, [r13 + NODE_STYLE_P_TOP]
    add w1, w1, w15
    cbz x4, lay_walk_node.ac_cn_t
    ldr w15, [x4, #108]    // add esi, [r8 + CE_BT_W]
    add w1, w1, w15
lay_walk_node.ac_cn_t:
    cmp w1, #0
    b.le lay_walk_node.ac_do_pbot
    ldr w14, [x19, #52]    // cmp [rbx + LCTX_CUR_Y], edx
    cmp w14, w2
    b.ge lay_walk_node.ac_do_pbot
    str w2, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edx
lay_walk_node.ac_do_pbot:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], eax
    add w14, w14, w8
    str w14, [x19, #52]

// Compute final box height (honoring CE_HEIGHT, CEPM_HEIGHT_ZERO, CE_MIN_H, CE_MAX_H!)
    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    ldr w15, [x28, #56]    // natural total_h
    sub w3, w3, w15
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.patch_h_ready
// Extra vertical chrome = p_top + p_bot + bt_w + bb_w
    ldr w5, [x22, #84]    // mov r9d, [r13 + NODE_STYLE_P_TOP]
    ldr w15, [x22, #88]    // add r9d, [r13 + NODE_STYLE_P_BOT]
    add w5, w5, w15
    ldr w15, [x4, #108]    // add r9d, [r8 + CE_BT_W]
    add w5, w5, w15
    ldr w15, [x4, #116]    // add r9d, [r8 + CE_BB_W]
    add w5, w5, w15
// Explicit height: 0 (e.g. .nose > div { padding: 1em 1em 3em; height: 0; })!
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_HEIGHT_ZERO
    tst w14, #0x20
    b.eq lay_walk_node.chk_expl_h
    mov w3, w5
    b lay_walk_node.chk_minmax_h
lay_walk_node.chk_expl_h:
    ldr w8, [x4, #4]    // mov eax, [r8 + CE_HEIGHT]
    cmp w8, #0
    b.eq lay_walk_node.chk_minmax_h
    b.gt lay_walk_node.eh_pos
// Percentage height (negative: -(pct * 100)): resolve against PARENT containing block height ([rsp+212])!
    neg w8, w8
    ldr w2, [x28, #212]
    cmp w2, #0
    b.le lay_walk_node.eh_pct_defer
    mul w8, w2, w8
    mov w2, #0
    mov w1, #10000
    mov w15, w1
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #0
    b.le lay_walk_node.chk_minmax_h
    b lay_walk_node.eh_pos
lay_walk_node.eh_pct_defer:
// position:absolute with height:100% inside auto-height position:relative parent -> tag bg for parent patch!
    ldr w14, [x28, #240]
    cbz w14, lay_walk_node.chk_minmax_h
    ldr w2, [x28, #48]    // box_item_idx
    cmp w2, #0
    b.mi lay_walk_node.chk_minmax_h
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr x1, [x8]    // mov rsi, [rax + LAY_ITEMS_PTR]
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // or dword [rsi + rdx + LITEM_FLAGS], LFLAG_ABS_H100
    ldr w14, [x16, #44]
    orr w14, w14, #0x1000000
    str w14, [x16, #44]
    b lay_walk_node.chk_minmax_h
lay_walk_node.eh_pos:
// Content-box adds padding+borders to explicit height
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.eh_set
    add w8, w8, w5
lay_walk_node.eh_set:
    mov w3, w8
lay_walk_node.chk_minmax_h:
// Clamp by max-height then min-height (CSS2.1 10.7: min-height wins!)
    ldr w8, [x4, #96]    // mov eax, [r8 + CE_MAX_H]
    cmp w8, #0
    b.le lay_walk_node.chk_min_h2
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.mxh_cmp
    add w8, w8, w5
lay_walk_node.mxh_cmp:
    cmp w3, w8
    b.le lay_walk_node.chk_min_h2
    mov w3, w8
lay_walk_node.chk_min_h2:
    ldr w8, [x4, #92]    // mov eax, [r8 + CE_MIN_H]
    cmp w8, #0
    b.le lay_walk_node.sync_cur_y
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_BOX_BORDER
    tst w14, #0x40
    b.ne lay_walk_node.mnh_cmp
    add w8, w8, w5
lay_walk_node.mnh_cmp:
    cmp w3, w8
    b.ge lay_walk_node.sync_cur_y
    mov w3, w8
lay_walk_node.sync_cur_y:
    ldr w8, [x28, #56]
    add w8, w8, w3
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax

lay_walk_node.patch_h_ready:
// Non-zero height OR bottom padding/border is a CSS2.1 §8.3.1 margin-collapsing barrier!
    mov w8, w3
    ldr w15, [x28, #68]
    orr w8, w8, w15
    cmp w8, #0
    b.le lay_walk_node.patch_h_clamp
    str wzr, [x19, #156]    // mov dword [rbx + LCTX_MC_POS], 0
    str wzr, [x19, #160]    // mov dword [rbx + LCTX_MC_NEG], 0
lay_walk_node.patch_h_clamp:
    cmp w3, #0
    b.pl lay_walk_node.patch_h_ok
    mov w3, #0
lay_walk_node.patch_h_ok:
    str w3, [x28, #320]    // save box_total_h for % transforms & hit rects!
    ldr x8, [x19, #16]    // mov rax, [rbx + LCTX_LAY]
    ldr x1, [x8]    // mov rsi, [rax + LAY_ITEMS_PTR]
    ldr w2, [x28, #136]    // shadow_item_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bg
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], ecx
    str w3, [x16, #16]
lay_walk_node.patch_bg:
    ldr w2, [x28, #48]    // box_item_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bg_img
    sxtw x2, w2
    lsl x2, x2, #6
    mov w8, w3    // total_h
// Honor CSS clip-path: inset(Ypx ... round Rpx) on background rect!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.pbg_st
    ldr w0, [x4, #352]    // mov edi, [r8 + CE_CLIP_INSET_Y]
    cmp w0, #0
    b.le lay_walk_node.pbg_st
    lsl w5, w0, #1
    cmp w8, w5
    b.le lay_walk_node.pbg_st
    add x16, x1, x2    // add [rsi + rdx + LITEM_Y], edi
    ldr w14, [x16, #8]
    add w14, w14, w0
    str w14, [x16, #8]
    sub w8, w8, w5
lay_walk_node.pbg_st:
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], eax
    str w8, [x16, #16]
lay_walk_node.patch_bg_img:
    ldr w2, [x28, #188]    // bg_img_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bdr_sides
    sxtw x2, w2
    lsl x2, x2, #6
    mov w8, w3
    ldr w14, [x1, x2]    // cmp dword [rsi + rdx + LITEM_KIND], LKIND_MASK_IMAGE
    cmp w14, #15
    b.ne lay_walk_node.pbi_set_h
    cmp w8, #0
    b.gt lay_walk_node.pbi_set_h
// Empty CSS mask-image icon box with unresolved percentage height -> use square min(w, 48)!
    add x16, x1, x2    // mov eax, [rsi + rdx + LITEM_W]
    ldr w8, [x16, #12]
    cmp w8, #48
    b.le lay_walk_node.pbi_mh_ok
    mov w8, #48
lay_walk_node.pbi_mh_ok:
    cmp w8, #0
    b.le lay_walk_node.pbi_set_h
    mov w3, w8
    str w3, [x28, #320]
    ldr w0, [x28, #56]
    add w0, w0, w3
    ldr w15, [x19, #52]    // cmp edi, [rbx + LCTX_CUR_Y]
    cmp w0, w15
    b.le lay_walk_node.pbi_set_h
    str w0, [x19, #52]    // mov [rbx + LCTX_CUR_Y], edi
lay_walk_node.pbi_set_h:
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], eax
    str w8, [x16, #16]
lay_walk_node.patch_bdr_sides:
// Patch left/right border heights & bottom border Y!
    ldr w2, [x28, #176]    // bdr_r_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bdr_l
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], ecx
    str w3, [x16, #16]
lay_walk_node.patch_bdr_l:
    ldr w2, [x28, #184]    // bdr_l_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bdr_b
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], ecx
    str w3, [x16, #16]
lay_walk_node.patch_bdr_b:
    ldr w2, [x28, #180]    // bdr_b_idx
    cmp w2, #0
    b.mi lay_walk_node.patch_bdr
    sxtw x2, w2
    lsl x2, x2, #6
    ldr w8, [x28, #56]
    add w8, w8, w3
    ldr w15, [x28, #260]    // box_start_y + total_h - bdr_bot_w
    sub w8, w8, w15
    add x16, x1, x2    // mov [rsi + rdx + LITEM_Y], eax
    str w8, [x16, #8]
lay_walk_node.patch_bdr:
    ldr w2, [x28, #52]    // border_item_idx
    cmp w2, #0
    b.mi lay_walk_node.emit_deferred_pseudo
    sxtw x2, w2
    lsl x2, x2, #6
    add x16, x1, x2    // mov [rsi + rdx + LITEM_H], ecx
    str w3, [x16, #16]

lay_walk_node.emit_deferred_pseudo:
// Patch pre-allocated CEPF_ABS ::before box (painted BEHIND children!) and emit deferred ::after!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.patch_abs_h100

// --- Patch pre-allocated ::before (CEPF_ABS) ---
    ldr w2, [x28, #340]    // bef_box_idx
    cmp w2, #0
    b.mi lay_walk_node.edp_aft
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    sxtw x2, w2
    lsl x2, x2, #6
    add x9, x9, x2    // LayoutItem* for ::before
    ldr w8, [x28, #192]    // box_x0
    str w8, [x9, #4]    // mov [r10 + LITEM_X], eax
    ldr w8, [x28, #196]    // box_w
    str w8, [x9, #12]    // mov [r10 + LITEM_W], eax
    ldr w1, [x4, #200]    // mov esi, [r8 + CE_BEF_H]
    cmp w1, #0
    b.gt lay_walk_node.edpb_h_ok
    mov w1, w3    // top:0; bottom:0 -> fill full box_total_h!
lay_walk_node.edpb_h_ok:
    str w1, [x9, #16]    // mov [r10 + LITEM_H], esi
    ldr w5, [x4, #336]    // mov r9d, [r8 + CE_BEF_FLAGS]
    ldr w2, [x28, #56]    // box_start_y
    tst w5, #0x2    // test r9d, CEPF_TOP
    b.ne lay_walk_node.edpb_top
    tst w5, #0x4    // test r9d, CEPF_BOT
    b.eq lay_walk_node.edpb_y_ok
    add w2, w2, w3
    sub w2, w2, w1
    ldr w15, [x4, #340]    // sub edx, [r8 + CE_BEF_OFF_Y]
    sub w2, w2, w15
    b lay_walk_node.edpb_y_ok
lay_walk_node.edpb_top:
    tst w5, #0x4    // test r9d, CEPF_BOT
    b.ne lay_walk_node.edpb_y_ok
    ldr w15, [x4, #340]    // add edx, [r8 + CE_BEF_OFF_Y]
    add w2, w2, w15
lay_walk_node.edpb_y_ok:
    str w2, [x9, #8]    // mov [r10 + LITEM_Y], edx

lay_walk_node.edp_aft:
    ldr w14, [x4, #80]    // test dword [r8 + CE_POS_MASK], CEPM_AFT_BOX
    tst w14, #0x800
    b.eq lay_walk_node.patch_abs_h100
    ldr w8, [x4, #344]    // mov eax, [r8 + CE_AFT_FLAGS]
    tst w8, #0x1    // test eax, CEPF_ABS
    b.ne lay_walk_node.edpa_abs
    tst w8, #0x8    // test eax, CEPF_INLINE
    b.eq lay_walk_node.patch_abs_h100

// --- Deferred inline-block ::after separator (e.g. rotated 1px border-right "/") ---
    ldr w0, [x4, #224]    // mov edi, [r8 + CE_AFT_BR_COL]
    ldr w1, [x4, #208]    // mov esi, [r8 + CE_AFT_BR_W]
    cmp w1, #0
    b.gt lay_walk_node.edpa_i_col
    ldr w0, [x4, #232]    // mov edi, [r8 + CE_AFT_BL_COL]
    ldr w1, [x4, #216]    // mov esi, [r8 + CE_AFT_BL_W]
lay_walk_node.edpa_i_col:
    cmp w1, #0
    b.le lay_walk_node.patch_abs_h100
    tst w0, #0xff000000
    b.eq lay_walk_node.patch_abs_h100
// Compute max child right X inside [children_istart .. LAY_ITEM_COUNT)
    ldr x5, [x19, #16]    // mov r9, [rbx + LCTX_LAY]
    ldr x9, [x5]    // mov r10, [r9 + LAY_ITEMS_PTR]
    ldr w2, [x28, #284]    // children_istart
    ldr w10, [x5, #8]    // mov r11d, [r9 + LAY_ITEM_COUNT]
    ldr w24, [x28, #192]    // fallback box_x0
lay_walk_node.edpa_mr_loop:
    cmp w2, w10
    b.ge lay_walk_node.edpa_mr_done
    sxtw x8, w2
    lsl x8, x8, #6
    // cmp dword [r10 + rax + LITEM_KIND], 0
    ldr w14, [x9, x8]
    cbz w14, lay_walk_node.edpa_mr_n
    add x16, x9, x8    // mov esi, [r10 + rax + LITEM_X]
    ldr w1, [x16, #4]
    add x16, x9, x8    // add esi, [r10 + rax + LITEM_W]
    ldr w15, [x16, #12]
    add w1, w1, w15
    cmp w1, w24
    csel w24, w1, w24, gt
lay_walk_node.edpa_mr_n:
    add w2, w2, #1
    b lay_walk_node.edpa_mr_loop
lay_walk_node.edpa_mr_done:
    ldr w1, [x4, #240]    // mov esi, [r8 + CE_AFT_H]
    cmp w1, #4
    b.ge lay_walk_node.edpa_ih_ok
    mov w1, #11
lay_walk_node.edpa_ih_ok:
    stp x4, x3, [x28, #-16]!
    stp x1, x0, [x28, #-16]!
    str x24, [x28, #-8]!
    call lay_alloc_item
    ldr x24, [x28], #8    // max_r
    ldr x1, [x28], #8    // sep_h
    ldr x0, [x28], #8    // col
    ldr x4, [x28], #8    // ext
    ldr x3, [x28], #8    // box_total_h
    cbz x8, lay_walk_node.patch_abs_h100
// Vertically center sep_h inside box_total_h
    mov w2, w3
    sub w2, w2, w1
    asr w2, w2, #1
    ldr w15, [x28, #56]    // y_top
    add w2, w2, w15
    add w24, w24, #6    // 6px leading gap
    ldr w14, [x4, #344]    // test dword [r8 + CE_AFT_FLAGS], CEPF_ROTATED
    tst w14, #0x10
    b.eq lay_walk_node.edpa_vert
    mov w14, #16    // mov dword [rax + LITEM_KIND], LKIND_SLANT_LINE
    str w14, [x8]
    str w24, [x8, #4]    // mov [rax + LITEM_X], r15d
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    mov w14, #3    // mov dword [rax + LITEM_W], 3  ; 15-deg slant over ~11px
    str w14, [x8, #12]
    str w1, [x8, #16]    // mov [rax + LITEM_H], esi
    str w0, [x8, #20]    // mov [rax + LITEM_FG], edi
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    b lay_walk_node.patch_abs_h100
lay_walk_node.edpa_vert:
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    str w24, [x8, #4]    // mov [rax + LITEM_X], r15d
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    mov w14, #1    // mov dword [rax + LITEM_W], 1
    str w14, [x8, #12]
    str w1, [x8, #16]    // mov [rax + LITEM_H], esi
    str w0, [x8, #24]    // mov [rax + LITEM_BG], edi
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
    b lay_walk_node.patch_abs_h100

lay_walk_node.edpa_abs:
// --- Deferred position:absolute ::after (e.g. active tab #fd8c73 underline!) ---
    ldr w0, [x4, #236]    // mov edi, [r8 + CE_AFT_BG]
    tst w0, #0xff000000
    b.eq lay_walk_node.patch_abs_h100
    stp x4, x3, [x28, #-16]!
    stp x8, x0, [x28, #-16]!
    call lay_alloc_item
    ldr x5, [x28], #8    // aft_flags
    ldr x0, [x28], #8    // bg_col
    ldr x4, [x28], #8    // ext
    ldr x3, [x28], #8    // box_total_h
    cbz x8, lay_walk_node.patch_abs_h100
    mov w14, #1    // mov dword [rax + LITEM_KIND], LKIND_RECT
    str w14, [x8]
    ldr w2, [x28, #192]    // box_x0
    str w2, [x8, #4]    // mov [rax + LITEM_X], edx
    ldr w2, [x28, #196]    // box_w
    str w2, [x8, #12]    // mov [rax + LITEM_W], edx
    ldr w1, [x4, #240]    // mov esi, [r8 + CE_AFT_H]
    cmp w1, #0
    b.gt lay_walk_node.edpaa_h_ok
    mov w1, w3
lay_walk_node.edpaa_h_ok:
    ldr w2, [x28, #56]    // box_start_y
    tst w5, #0x2    // test r9d, CEPF_TOP
    b.ne lay_walk_node.edpaa_top
    tst w5, #0x4    // test r9d, CEPF_BOT
    b.eq lay_walk_node.edpaa_y_ok
    add w2, w2, w3
    sub w2, w2, w1
    ldr w15, [x4, #348]    // sub edx, [r8 + CE_AFT_OFF_Y]
    sub w2, w2, w15
    b lay_walk_node.edpaa_y_ok
lay_walk_node.edpaa_top:
    tst w5, #0x4    // test r9d, CEPF_BOT
    b.ne lay_walk_node.edpaa_y_ok
    ldr w15, [x4, #348]    // add edx, [r8 + CE_AFT_OFF_Y]
    add w2, w2, w15
lay_walk_node.edpaa_y_ok:
// Honor host CE_CLIP_INSET_Y & border-radius on full-box ::after overlays (e.g. skeleton shimmer)
    ldr w14, [x4, #240]    // cmp dword [r8 + CE_AFT_H], 0
    cmp w14, #0
    b.gt lay_walk_node.edpaa_st
    ldr w9, [x4, #352]    // mov r10d, [r8 + CE_CLIP_INSET_Y]
    cmp w9, #0
    b.le lay_walk_node.edpaa_rad
    lsl w10, w9, #1
    cmp w1, w10
    b.le lay_walk_node.edpaa_rad
    add w2, w2, w9
    sub w1, w1, w10
lay_walk_node.edpaa_rad:
    ldrb w9, [x22, #62]    // movzx r10d, byte [r13 + NODE_STYLE_RADIUS]
    cbz w9, lay_walk_node.edpaa_st
    lsl w9, w9, #8
    orr w9, w9, #0x8    // or r10d, LFLAG_ROUNDED
    str w9, [x8, #44]    // mov [rax + LITEM_FLAGS], r10d
lay_walk_node.edpaa_st:
    str w1, [x8, #16]    // mov [rax + LITEM_H], esi
    str w2, [x8, #8]    // mov [rax + LITEM_Y], edx
    str w0, [x8, #24]    // mov [rax + LITEM_BG], edi
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d

lay_walk_node.patch_abs_h100:
// CSS2.1 §10.6.4: if this is a positioned containing block, resolve any deferred abs height:100% backdrops!
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], (NFLAG_POS_REL | NFLAG_POS_ABS | NFLAG_POS_FIXED)
    movz w13, #0x8
    movk w13, #0x18, lsl #16
    tst w14, w13
    b.eq lay_walk_node.chk_overflow_clip
    cmp w3, #0
    b.le lay_walk_node.chk_overflow_clip
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x10, [x9]    // mov r11, [r10 + LAY_ITEMS_PTR]
    ldr w2, [x28, #168]    // istart
    ldr w8, [x9, #8]    // mov eax, [r10 + LAY_ITEM_COUNT]
lay_walk_node.pah_loop:
    cmp w2, w8
    b.ge lay_walk_node.chk_overflow_clip
    ldr w15, [x28, #48]    // NEVER clear our OWN deferred LFLAG_ABS_H100!
    cmp w2, w15
    b.eq lay_walk_node.pah_next
    sxtw x4, w2
    lsl x4, x4, #6
    add x16, x10, x4    // test dword [r11 + r8 + LITEM_FLAGS], LFLAG_ABS_H100
    ldr w14, [x16, #44]
    tst w14, #0x1000000
    b.eq lay_walk_node.pah_next
    add x16, x10, x4    // and dword [r11 + r8 + LITEM_FLAGS], ~LFLAG_ABS_H100
    ldr w14, [x16, #44]
    and w14, w14, #0xfeffffff
    str w14, [x16, #44]
    add x16, x10, x4    // mov [r11 + r8 + LITEM_H], ecx
    str w3, [x16, #16]
lay_walk_node.pah_next:
    add w2, w2, #1
    b lay_walk_node.pah_loop

lay_walk_node.chk_overflow_clip:
// Record clickable HKIND_BUTTON hit-rect for <button> containers (inline-block/block/flex)!
    cmp w23, #40    // cmp r14d, TAG_BUTTON
    b.ne lay_walk_node.chk_ovf_go
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov w0, #3    // mov edi, HKIND_BUTTON
    ldr w1, [x28, #208]    // box_x0
    ldr w2, [x28, #72]    // box_start_y
    mov w4, w3    // total_h
    ldr w3, [x28, #212]    // box_w
    mov w5, w21
    call lay_add_hit
    add x28, x28, #8
    ldr x3, [x28], #8
lay_walk_node.chk_ovf_go:
// General CSS2.1 overflow: hidden clipping (LKIND_CLIP_PUSH/POP + lay_clip_items!)
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_OVERFLOW_HIDDEN
    tst w14, #0x200000
    b.eq lay_walk_node.add_mbot
// Patch LKIND_CLIP_PUSH to padding box & emit LKIND_CLIP_POP
    ldr w8, [x28, #316]    // clip_push_idx
    cmp w8, #0
    b.mi lay_walk_node.ovf_legacy_clip
    str x3, [x28, #-8]!    // save total_h
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x1, [x9]    // mov rsi, [r10 + LAY_ITEMS_PTR]
    sxtw x8, w8
    lsl x8, x8, #6
    ldr w2, [x28, #200]    // box_x0
    ldr w0, [x28, #64]    // box_start_y
    ldr w4, [x28, #204]    // box_w
    mov w5, w3    // total_h
    ldr x10, [x28, #152]    // ext_ptr
    cbz x10, lay_walk_node.cp_patch
    ldr w15, [x10, #120]    // add edx, [r11 + CE_BL_W]
    add w2, w2, w15
    ldr w15, [x10, #120]    // sub r8d, [r11 + CE_BL_W]
    sub w4, w4, w15
    ldr w15, [x10, #112]    // sub r8d, [r11 + CE_BR_W]
    sub w4, w4, w15
    ldr w15, [x10, #108]    // add edi, [r11 + CE_BT_W]
    add w0, w0, w15
    ldr w15, [x10, #108]    // sub r9d, [r11 + CE_BT_W]
    sub w5, w5, w15
    ldr w15, [x10, #116]    // sub r9d, [r11 + CE_BB_W]
    sub w5, w5, w15
lay_walk_node.cp_patch:
    cmp w4, #0
    b.pl lay_walk_node.cp_w_ok
    mov w4, #0
lay_walk_node.cp_w_ok:
    cmp w5, #0
    b.pl lay_walk_node.cp_h_ok
    mov w5, #0
lay_walk_node.cp_h_ok:
    add x16, x1, x8    // mov [rsi + rax + LITEM_X], edx
    str w2, [x16, #4]
    add x16, x1, x8    // mov [rsi + rax + LITEM_Y], edi
    str w0, [x16, #8]
    add x16, x1, x8    // mov [rsi + rax + LITEM_W], r8d
    str w4, [x16, #12]
    add x16, x1, x8    // mov [rsi + rax + LITEM_H], r9d
    str w5, [x16, #16]
// Emit matching LKIND_CLIP_POP
    call lay_alloc_item
    cbz x8, lay_walk_node.cp_pop_done
    mov w14, #14    // mov dword [rax + LITEM_KIND], LKIND_CLIP_POP
    str w14, [x8]
    str w21, [x8, #48]    // mov [rax + LITEM_NODE_IDX], r12d
lay_walk_node.cp_pop_done:
    ldr x3, [x28], #8    // restore total_h
lay_walk_node.ovf_legacy_clip:
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w0, [x28, #168]    // node_istart
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    ldr w2, [x28, #192]    // cx0 = box_x0
    mov w4, w2
    ldr w15, [x28, #196]    // cx1 = box_x0 + box_w
    add w4, w4, w15
    ldr w5, [x28, #56]    // cy0 = box_start_y
    str x3, [x28, #-8]!    // save total_h
    mov w3, w5    // cy0
    ldr w15, [x28]    // cy1 = box_start_y + total_h
    add w5, w5, w15
    call lay_clip_items
    ldr x3, [x28], #8

lay_walk_node.add_mbot:
// Handle display: inline-block completion (advance horizontal line cursor instead of vertical!)
    ldr w14, [x28, #244]
    cbz w14, lay_walk_node.add_mbot_blk
    ldr w8, [x28, #196]    // ib_w
    ldr w15, [x28, #256]    // ib_start_x + ib_w
    add w8, w8, w15
    str w8, [x28, #216]    // new cur_x
    ldr w15, [x22, #80]    // add eax, [r13 + NODE_STYLE_M_RIGHT]
    add w8, w8, w15
    str w8, [x28, #228]    // save line_max_x update
    str w3, [x28, #256]    // save ib_h
    b lay_walk_node.restore_ctx
lay_walk_node.add_mbot_blk:
// Propagate explicit-width / floated block outer right edge to parent shrink-to-fit!
    ldr x4, [x28, #144]
    cbz x4, lay_walk_node.stf_prop_chk_flt
    // cmp dword [r8 + CE_WIDTH], 0
    ldr w14, [x4]
    cbnz w14, lay_walk_node.stf_prop_do
lay_walk_node.stf_prop_chk_flt:
    ldr w14, [x28, #152]
    cbz w14, lay_walk_node.stf_prop_done
lay_walk_node.stf_prop_do:
    ldr w8, [x28, #192]
    ldr w15, [x28, #196]
    add w8, w8, w15
    ldr w15, [x28, #292]
    cmp w8, w15
    b.le lay_walk_node.stf_prop_done
    str w8, [x28, #292]    // update parent's saved LCTX_STF_MAX_R!
lay_walk_node.stf_prop_done:
// Apply bottom margin with CSS2.1 §8.3.1 collapsing (plain add for floats!)
    ldr w0, [x28, #64]    // m_bot
    ldr w14, [x28, #152]
    cbnz w14, lay_walk_node.add_mbot_flt
    call lay_collapse_margin
    b lay_walk_node.restore_ctx
lay_walk_node.add_mbot_flt:
    ldr w14, [x19, #52]    // add [rbx + LCTX_CUR_Y], edi
    add w14, w14, w0
    str w14, [x19, #52]

lay_walk_node.restore_ctx:
// Finalize active float placement: tag items with LFLAG_FLOAT_FG (CSS2.1 Appendix E Step 5),
// record float rect & restore cur_y to float_start_y
    ldr w8, [x28, #152]
    cbz w8, lay_walk_node.after_float_done
// Tag all items emitted inside this float with LFLAG_FLOAT_FG!
    ldr x4, [x19, #16]    // mov r8, [rbx + LCTX_LAY]
    ldr x5, [x4]    // mov r9, [r8 + LAY_ITEMS_PTR]
    ldr w2, [x28, #168]    // node_istart
    ldr w1, [x4, #8]    // mov esi, [r8 + LAY_ITEM_COUNT]
lay_walk_node.flt_tag_loop:
    cmp w2, w1
    b.ge lay_walk_node.flt_tag_done
    sxtw x9, w2
    lsl x9, x9, #6
    add x16, x5, x9    // or dword [r9 + r10 + LITEM_FLAGS], LFLAG_FLOAT_FG
    ldr w14, [x16, #44]
    orr w14, w14, #0x100000
    str w14, [x16, #44]
    add w2, w2, #1
    b lay_walk_node.flt_tag_loop
lay_walk_node.flt_tag_done:
    ldr w3, [x19, #52]    // mov ecx, [rbx + LCTX_CUR_Y]
    ldr w2, [x28, #160]    // float_box_w
    ldr w15, [x22, #76]    // add edx, [r13 + NODE_STYLE_M_LEFT]
    add w2, w2, w15
    ldr w15, [x22, #80]    // add edx, [r13 + NODE_STYLE_M_RIGHT]
    add w2, w2, w15
    cmp w8, #1
    b.ne lay_walk_node.flt_fin_r
    adrp x16, g_flt_left_w
    ldr w14, [x16, :lo12:g_flt_left_w]
    add w14, w14, w2
    str w14, [x16, :lo12:g_flt_left_w]
    adrp x16, g_flt_left_end_y
    ldr w15, [x16, :lo12:g_flt_left_end_y]
    cmp w3, w15
    b.le lay_walk_node.flt_restore_y
    adrp x16, g_flt_left_end_y
    str w3, [x16, :lo12:g_flt_left_end_y]
    b lay_walk_node.flt_restore_y
lay_walk_node.flt_fin_r:
    adrp x16, g_flt_right_w
    ldr w14, [x16, :lo12:g_flt_right_w]
    add w14, w14, w2
    str w14, [x16, :lo12:g_flt_right_w]
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w3, w15
    b.le lay_walk_node.flt_restore_y
    adrp x16, g_flt_right_end_y
    str w3, [x16, :lo12:g_flt_right_end_y]
lay_walk_node.flt_restore_y:
    ldr w8, [x28, #156]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
lay_walk_node.after_float_done:

// Apply CSS visibility: hidden (keep layout space, zero out painted item kinds!)
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.after_vis
    ldr w14, [x5, #80]    // test dword [r9 + CE_POS_MASK], CEPM_VIS_HIDDEN
    tst w14, #0x40
    b.eq lay_walk_node.after_vis
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x10, [x9]    // mov r11, [r10 + LAY_ITEMS_PTR]
    ldr w2, [x28, #168]
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
lay_walk_node.vis_loop:
    cmp w2, w1
    b.ge lay_walk_node.after_vis
    sxtw x3, w2
    lsl x3, x3, #6
    str wzr, [x10, x3]    // mov dword [r11 + rcx + LITEM_KIND], 0
    add w2, w2, #1
    b lay_walk_node.vis_loop
lay_walk_node.after_vis:

// Apply CSS3 opacity (NODE_OPACITY_OFF), z-index (CE_Z_INDEX > 0), and transform: translate(tx,ty)
    ldrb w4, [x22, #39]    // movzx r8d, byte [r13 + NODE_OPACITY_OFF]
    lsl w4, w4, #24    // opacity in bits 24..31
    ldr x5, [x28, #144]
    cbz x5, lay_walk_node.css3_tag_items
    ldr w14, [x5, #12]    // cmp dword [r9 + CE_Z_INDEX], 0
    cmp w14, #0
    b.le lay_walk_node.css3_tag_items
    orr w4, w4, #0x800000    // or r8d, LFLAG_ELEVATED
lay_walk_node.css3_tag_items:
    cbz w4, lay_walk_node.css3_transform
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr x10, [x9]    // mov r11, [r10 + LAY_ITEMS_PTR]
    ldr w2, [x28, #168]
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
lay_walk_node.c3t_loop:
    cmp w2, w1
    b.ge lay_walk_node.css3_transform
    sxtw x3, w2
    lsl x3, x3, #6
    add x16, x10, x3    // or [r11 + rcx + LITEM_FLAGS], r8d
    ldr w14, [x16, #44]
    orr w14, w14, w4
    str w14, [x16, #44]
    add w2, w2, #1
    b lay_walk_node.c3t_loop

lay_walk_node.css3_transform:
// Combine transform: translate(tx,ty) + translate(tx%,ty%) + CSS2.1 position: relative!
    mov w4, #0    // total dx
    mov w5, #0    // total dy
    ldr x9, [x28, #144]
    cbz x9, lay_walk_node.pos_tag_start
    ldr w15, [x9, #32]    // add r8d, [r10 + CE_TX]
    add w4, w4, w15
    ldr w15, [x9, #36]    // add r9d, [r10 + CE_TY]
    add w5, w5, w15
// Percentage transforms: dx += (box_w * CE_TX_PCT) / 100, dy += (box_h * CE_TY_PCT) / 100
    ldr w8, [x9, #264]    // mov eax, [r10 + CE_TX_PCT]
    ldr w15, [x9, #268]    // or eax, [r10 + CE_TY_PCT]
    orr w8, w8, w15
    cbnz w8, lay_walk_node.tx_pct_apply
    ldrb w14, [x9, #251]    // test byte [r10 + CE_EXTRA_FLAGS], CEEF_HAS_TX_PCT
    tst w14, #0x80
    b.eq lay_walk_node.rel_pos_chk
lay_walk_node.tx_pct_apply:
    ldr w8, [x9, #264]    // mov eax, [r10 + CE_TX_PCT]
    cbz w8, lay_walk_node.ty_pct_apply
    ldr w14, [x28, #196]    // box_w * tx_pct
    mul w8, w14, w8
    asr w2, w8, #31
    mov w3, #100
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w4, w4, w8
lay_walk_node.ty_pct_apply:
    ldr w8, [x9, #268]    // mov eax, [r10 + CE_TY_PCT]
    cbz w8, lay_walk_node.rel_pos_chk
    ldr w14, [x28, #320]    // box_total_h * ty_pct
    mul w8, w14, w8
    asr w2, w8, #31
    mov w3, #100
    mov w15, w3
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    add w5, w5, w8
lay_walk_node.rel_pos_chk:
    ldr w14, [x22, #36]    // test dword [r13 + NODE_FLAGS], NFLAG_POS_REL
    tst w14, #0x100000
    b.eq lay_walk_node.do_shift_chk
    ldr w8, [x9, #80]    // mov eax, [r10 + CE_POS_MASK]
    tst w8, #0x2    // test eax, CEPM_LEFT
    b.eq lay_walk_node.rel_chk_r
    ldr w15, [x9, #68]    // add r8d, [r10 + CE_LEFT]
    add w4, w4, w15
    b lay_walk_node.rel_chk_t
lay_walk_node.rel_chk_r:
    tst w8, #0x4    // test eax, CEPM_RIGHT
    b.eq lay_walk_node.rel_chk_t
    ldr w15, [x9, #72]    // sub r8d, [r10 + CE_RIGHT]
    sub w4, w4, w15
lay_walk_node.rel_chk_t:
    tst w8, #0x1    // test eax, CEPM_TOP
    b.eq lay_walk_node.rel_chk_b
    ldr w15, [x9, #64]    // add r9d, [r10 + CE_TOP]
    add w5, w5, w15
    b lay_walk_node.do_shift_chk
lay_walk_node.rel_chk_b:
    tst w8, #0x8    // test eax, CEPM_BOTTOM
    b.eq lay_walk_node.do_shift_chk
    ldr w15, [x9, #76]    // sub r9d, [r10 + CE_BOTTOM]
    sub w5, w5, w15
lay_walk_node.do_shift_chk:
    mov w8, w4
    orr w8, w8, w5
    cmp w8, #0
    b.eq lay_walk_node.pos_tag_start
    ldr x9, [x19, #16]    // mov r10, [rbx + LCTX_LAY]
    ldr w0, [x28, #168]    // istart
    ldr w1, [x9, #8]    // mov esi, [r10 + LAY_ITEM_COUNT]
    ldr w2, [x28, #164]    // hstart
    ldr w3, [x9, #24]    // mov ecx, [r10 + LAY_HIT_COUNT]
    call lay_shift_range

lay_walk_node.pos_tag_start:
// Tag emitted items with LFLAG_FIXED / LFLAG_STICKY if positioned
    ldr w8, [x28, #124]
    cbz w8, lay_walk_node.pos_tag_done
    mov w3, #64    // mov ecx, LFLAG_FIXED
    tst w8, #0x8    // test eax, NFLAG_POS_FIXED
    b.ne lay_walk_node.pos_mark
    mov w3, #128    // mov ecx, LFLAG_STICKY
lay_walk_node.pos_mark:
    ldr x4, [x19, #16]    // mov r8, [rbx + LCTX_LAY]
    ldr x5, [x4]    // mov r9, [r8 + LAY_ITEMS_PTR]
    ldr w2, [x28, #128]    // pos_istart
    ldr w1, [x4, #8]    // mov esi, [r8 + LAY_ITEM_COUNT]
lay_walk_node.pm_loop:
    cmp w2, w1
    b.ge lay_walk_node.pos_after_mark
    sxtw x9, w2
    lsl x9, x9, #6
    add x16, x5, x9    // or [r9 + r10 + LITEM_FLAGS], ecx
    ldr w14, [x16, #44]
    orr w14, w14, w3
    str w14, [x16, #44]
    add w2, w2, #1
    b lay_walk_node.pm_loop
lay_walk_node.pos_after_mark:
    ldr w14, [x28, #124]    // test dword [rsp + 124], NFLAG_POS_FIXED
    tst w14, #0x8
    b.eq lay_walk_node.pos_tag_done
    ldr w8, [x28, #132]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
lay_walk_node.pos_tag_done:
// Restore shrink-to-fit state, containing block, font/line-height & text style state
    ldr w8, [x28, #328]
    str w8, [x19, #168]    // mov [rbx + LCTX_TSTYLE], eax
    ldr w8, [x28, #288]
    str w8, [x19, #152]    // mov [rbx + LCTX_ABS_STF], eax
    ldr w8, [x28, #292]
    str w8, [x19, #164]    // mov [rbx + LCTX_STF_MAX_R], eax
    ldr w14, [x28, #312]
    cbz w14, lay_walk_node.mc_no_restore
    ldr w8, [x28, #296]
    str w8, [x19, #156]    // mov [rbx + LCTX_MC_POS], eax
    ldr w8, [x28, #300]
    str w8, [x19, #160]    // mov [rbx + LCTX_MC_NEG], eax
lay_walk_node.mc_no_restore:
    ldr w8, [x28, #200]
    str w8, [x19, #128]    // mov [rbx + LCTX_CB_X], eax
    ldr w8, [x28, #204]
    str w8, [x19, #132]    // mov [rbx + LCTX_CB_Y], eax
    ldr w8, [x28, #208]
    str w8, [x19, #136]    // mov [rbx + LCTX_CB_W], eax
    ldr w8, [x28, #212]
    str w8, [x19, #140]    // mov [rbx + LCTX_CB_H], eax
    ldr w8, [x28, #248]
    str w8, [x19, #144]    // mov [rbx + LCTX_FONT_PX], eax
    ldr w8, [x28, #252]
    str w8, [x19, #148]    // mov [rbx + LCTX_LINE_MIN_H], eax

    add x0, x19, #72    // lea rdi, [rbx + LCTX_LEFT_X]
    mov x1, x28
    mov w2, #48
    call mem_copy
    ldr w8, [x28, #104]
    str w8, [x19, #124]    // mov [rbx + LCTX_IN_CODE], eax

// If position: absolute, restore saved normal flow cursor completely!
    ldr w14, [x28, #240]
    cbz w14, lay_walk_node.chk_ib_restore
    ldr w8, [x28, #216]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w8, [x28, #220]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    ldr w8, [x28, #224]
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    ldr w8, [x28, #228]
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
    ldr w8, [x28, #232]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    ldr w8, [x28, #236]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax
    b lay_walk_node.epilogue

lay_walk_node.chk_ib_restore:
// If display: inline-block / inline-flex, restore line Y & line_start indices and advance cur_x / line_h!
    ldr w14, [x28, #244]
    cbz w14, lay_walk_node.chk_blk_restore
    ldr w8, [x28, #220]
    str w8, [x19, #52]    // mov [rbx + LCTX_CUR_Y], eax
    ldr w8, [x28, #232]
    str w8, [x19, #64]    // mov [rbx + LCTX_LINE_START_I], eax
    ldr w8, [x28, #236]
    str w8, [x19, #68]    // mov [rbx + LCTX_LINE_START_H], eax
    ldr w8, [x28, #228]    // ib_end_x + m_right
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    ldr w15, [x19, #60]    // cmp eax, [rbx + LCTX_LINE_MAX_X]
    cmp w8, w15
    b.le lay_walk_node.ib_lh
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax
lay_walk_node.ib_lh:
    ldr w8, [x28, #224]    // saved line_h
    ldr w15, [x28, #256]    // ib_h
    cmp w8, w15
    b.ge lay_walk_node.ib_lh_st
    ldr w8, [x28, #256]
lay_walk_node.ib_lh_st:
    str w8, [x19, #56]    // mov [rbx + LCTX_LINE_H], eax
    b lay_walk_node.epilogue

lay_walk_node.chk_blk_restore:
    ldr w14, [x28, #60]
    cbz w14, lay_walk_node.epilogue
    ldr w8, [x19, #72]    // mov eax, [rbx + LCTX_LEFT_X]
    str w8, [x19, #48]    // mov [rbx + LCTX_CUR_X], eax
    str w8, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], eax

lay_walk_node.epilogue:
// Restore outer table fixed column count if this node was a <table>
    ldr w8, [x28, #344]
    tst w8, #0x80000000
    b.eq lay_walk_node.ep_dec
    and w8, w8, #0x7fffffff
    adrp x16, g_tbl_col_cnt
    str w8, [x16, :lo12:g_tbl_col_cnt]
lay_walk_node.ep_dec:
    ldr w14, [x19, #120]    // dec dword [rbx + LCTX_DEPTH]
    sub w14, w14, #1
    str w14, [x19, #120]
    add x28, x28, #368
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
lay_walk_node.ret_early:
    return

// ============================================================================
// layout_build(rdi=state_ptr)
// Builds all LayoutItems and HitRegions from BrowserState's DomDoc.
// ============================================================================
layout_build:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #184    // sub rsp, LCTX_SIZE + 8  ; aligned

    mov x19, x28    // rbx = LayoutCtx*
    mov x21, x0    // BrowserState*
    mov x0, x19
    mov w1, #176    // mov esi, LCTX_SIZE
    call mem_zero

    str x21, [x19]    // mov [rbx + LCTX_STATE], r12
    mov x8, x21    // lea rax, [r12 + BS_DOC]
    str x8, [x19, #8]    // mov [rbx + LCTX_DOC], rax
    ldr x3, [x8, #24]    // mov rcx, [rax + DOC_NODES_PTR]
    str x3, [x19, #24]    // mov [rbx + LCTX_NODES], rcx
    ldr x3, [x8, #40]    // mov rcx, [rax + DOC_ATTRS_PTR]
    str x3, [x19, #32]    // mov [rbx + LCTX_ATTRS], rcx
    ldr x3, [x8, #72]    // mov rcx, [rax + DOC_IMAGES_PTR]
    str x3, [x19, #40]    // mov [rbx + LCTX_IMAGES], rcx

    add x2, x21, #288    // lea rdx, [r12 + BS_LAYOUT]
    str x2, [x19, #16]    // mov [rbx + LCTX_LAY], rdx
    str wzr, [x2, #8]    // mov dword [rdx + LAY_ITEM_COUNT], 0
    str wzr, [x2, #24]    // mov dword [rdx + LAY_HIT_COUNT], 0

// Viewport dimensions from framebuffer
    ldr w8, [x21, #272]    // mov eax, [r12 + BS_FB + FB_WIDTH]
    cbnz w8, layout_build.w_ok
    mov w8, #1280    // mov eax, ASSEMBLIUM_DEFAULT_W
layout_build.w_ok:
    str w8, [x2, #36]    // mov [rdx + LAY_VIEWPORT_W], eax
    ldr w3, [x21, #276]    // mov ecx, [r12 + BS_FB + FB_HEIGHT]
    cbnz w3, layout_build.h_ok
    mov w3, #800    // mov ecx, ASSEMBLIUM_DEFAULT_H
layout_build.h_ok:
    // cmp dword [r12 + BS_DRAW_CHROME], 0
    ldr w14, [x21, #3476]
    cbz w14, layout_build.vp_set
    sub w3, w3, #100    // sub ecx, CHROME_HEADER_H + CHROME_BOT_H
    // cmp dword [r12 + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x21, #3492]
    cbz w14, layout_build.vp_chk_min
    sub w3, w3, #276    // sub ecx, DEVTOOLS_H
layout_build.vp_chk_min:
    cmp w3, #64
    b.ge layout_build.vp_set
    mov w3, #64
layout_build.vp_set:
    str w3, [x2, #40]    // mov [rdx + LAY_VIEWPORT_H], ecx

// Initialize initial containing block (0, 0, vp_w, vp_h) and defaults
    str wzr, [x19, #128]    // mov dword [rbx + LCTX_CB_X], 0
    str wzr, [x19, #132]    // mov dword [rbx + LCTX_CB_Y], 0
    str w8, [x19, #136]    // mov [rbx + LCTX_CB_W], eax
    str w3, [x19, #140]    // mov [rbx + LCTX_CB_H], ecx
    mov w14, #16    // mov dword [rbx + LCTX_FONT_PX], 16
    str w14, [x19, #144]
    str wzr, [x19, #148]    // mov dword [rbx + LCTX_LINE_MIN_H], 0

// If <body> has explicit CSS margin/width/border, start at (0,0) so CSS margins are exact!
// Otherwise keep cozy default 24px/20px viewport margins for plain pages.
    mov w0, #24    // default left_x
    mov w1, #20    // default cur_y
    ldr x4, [x19, #8]    // mov r8, [rbx + LCTX_DOC]
    ldr w5, [x4, #68]    // mov r9d, [r8 + DOC_BODY_NODE]
    cmp w5, #0
    b.mi layout_build.init_margins
    stp x0, x8, [x28, #-16]!
    str x1, [x28, #-8]!
    mov w0, w5
    call css_get_ext
    ldp x1, x0, [x28], #16
    mov x9, x8
    ldr x8, [x28], #8
    cbz x9, layout_build.init_margins
    ldr w10, [x9, #80]    // mov r11d, [r10 + CE_POS_MASK]
    tst w10, #0x18000    // test r11d, (CEPM_MT_SET | CEPM_MB_SET)
    b.ne layout_build.zero_vp_margins
    // cmp dword [r10 + CE_WIDTH], 0
    ldr w14, [x9]
    cbnz w14, layout_build.zero_vp_margins
    b layout_build.init_margins
layout_build.zero_vp_margins:
    mov w0, #0
    mov w1, #0
layout_build.init_margins:
    str w0, [x19, #72]    // mov [rbx + LCTX_LEFT_X], edi
    sub w8, w8, w0
    cmp w8, #88
    b.ge layout_build.rx_ok
    mov w8, #88
layout_build.rx_ok:
    str w8, [x19, #76]    // mov [rbx + LCTX_RIGHT_X], eax
    str w0, [x19, #48]    // mov [rbx + LCTX_CUR_X], edi
    str w0, [x19, #60]    // mov [rbx + LCTX_LINE_MAX_X], edi
    str w1, [x19, #52]    // mov [rbx + LCTX_CUR_Y], esi
    movz w14, #0x2328    // mov dword [rbx + LCTX_FG], COL_TEXT_DEFAULT
    movk w14, #0xff1f, lsl #16
    str w14, [x19, #80]
    mov w14, #-1    // mov dword [rbx + LCTX_BG], COL_WHITE
    str w14, [x19, #84]
    mov w14, #1    // mov dword [rbx + LCTX_SCALE], 1
    str w14, [x19, #96]
    mov w14, #-1    // mov dword [rbx + LCTX_LINK_NODE], -1
    str w14, [x19, #108]

// Reset active CSS float tracker
    adrp x16, g_flt_left_w
    str wzr, [x16, :lo12:g_flt_left_w]
    adrp x16, g_flt_left_end_y
    str wzr, [x16, :lo12:g_flt_left_end_y]
    adrp x16, g_flt_right_w
    str wzr, [x16, :lo12:g_flt_right_w]
    adrp x16, g_flt_right_end_y
    str wzr, [x16, :lo12:g_flt_right_end_y]

// Walk from DOC_BODY_NODE if valid, else node 0
    ldr x8, [x19, #8]    // mov rax, [rbx + LCTX_DOC]
    ldr w14, [x8, #32]    // cmp dword [rax + DOC_NODE_COUNT], 0
    cmp w14, #0
    b.le layout_build.finish
    ldr w0, [x8, #68]    // mov edi, [rax + DOC_BODY_NODE]
    cmp w0, #0
    b.pl layout_build.do_walk
    mov w0, #0
layout_build.do_walk:
    call lay_walk_node
    mov w0, #0
    call lay_flush_line

layout_build.finish:
    ldr w8, [x19, #52]    // mov eax, [rbx + LCTX_CUR_Y]
    adrp x16, g_flt_left_end_y
    ldr w15, [x16, :lo12:g_flt_left_end_y]
    cmp w8, w15
    b.ge layout_build.fin_rflt
    adrp x16, g_flt_left_end_y
    ldr w8, [x16, :lo12:g_flt_left_end_y]
layout_build.fin_rflt:
    adrp x16, g_flt_right_end_y
    ldr w15, [x16, :lo12:g_flt_right_end_y]
    cmp w8, w15
    b.ge layout_build.fin_h
    adrp x16, g_flt_right_end_y
    ldr w8, [x16, :lo12:g_flt_right_end_y]
layout_build.fin_h:
    add w8, w8, #32    // bottom breathing room
    ldr x2, [x19, #16]    // mov rdx, [rbx + LCTX_LAY]
    str w8, [x2, #32]    // mov [rdx + LAY_CONTENT_H], eax

    add x28, x28, #184    // add rsp, LCTX_SIZE + 8
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal helper: append_bytes(rdi=dst_ptr_ptr, rsi=src, rdx=len)
// ============================================================================
append_bytes:
    stp x21, x19, [x28, #-16]!
    mov x19, x0
    mov x21, x2
    ldr x0, [x19]
    call mem_copy
    ldr x14, [x19]
    add x14, x14, x21
    str x14, [x19]
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// Internal helper: append_fixed1(rdi=dst_ptr_ptr, rsi=val_x10)
// Formats val_x10 (tenths) as "<int>.<frac>" into *dst_ptr_ptr.
// ============================================================================
append_fixed1:
    str x19, [x28, #-8]!
    sub x28, x28, #40
    mov x19, x0
    mov x8, x1
    mov w2, #0
    mov w3, #10
    udiv x12, x8, x3    // rax = int part, rdx = frac (0..9)
    msub x2, x12, x3, x8
    mov x8, x12
    str x2, [x28, #-8]!
    mov x0, x8
    add x1, x28, #8
    call u64_to_dec
    ldr x0, [x19]
    add x1, x28, #8
    mov x2, x8
    str x8, [x28, #-8]!
    call mem_copy
    ldr x8, [x28], #8
    ldr x14, [x19]
    add x14, x14, x8
    str x14, [x19]
    ldr x2, [x28], #8
    ldr x3, [x19]
    mov w14, #46
    strb w14, [x3]
    add w14, w2, #48
    bfi x2, x14, #0, #8
    strb w2, [x3, #1]
    ldr x14, [x19]
    add x14, x14, #2
    str x14, [x19]
    add x28, x28, #40
    ldr x19, [x28], #8
    return

// ============================================================================
// Internal helper: lay_fit_text_len(rdi=ptr, esi=len, edx=flags, ecx=max_px) -> eax = fit_len
// Binary searches max prefix length whose font_measure_text width <= max_px.
// ============================================================================
lay_fit_text_len:
    cbz x0, lay_fit_text_len.ret0
    cmp w1, #0
    b.le lay_fit_text_len.ret0
    cmp w3, #0
    b.le lay_fit_text_len.ret0
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    mov x19, x0    // ptr
    mov w21, w2    // flags
    mov w22, w3    // max_px
    mov w23, w1    // hi = len

// Fast check: does whole string already fit?
    mov x0, x19
    mov w1, w23
    mov w2, w21
    call fb_measure_text
    cmp w8, w22
    b.le lay_fit_text_len.fits_all

// Binary search [0 .. hi]
    mov w24, #0    // best = 0
    mov w3, #1    // lo = 1
lay_fit_text_len.bs:
    cmp w3, w23
    b.gt lay_fit_text_len.bs_done
    mov w8, w3
    add w8, w8, w23
    lsr w8, w8, #1    // mid
    stp x8, x3, [x28, #-16]!
    mov x0, x19
    mov w1, w8
    mov w2, w21
    call fb_measure_text
    mov w2, w8
    ldr x8, [x28], #8    // mid
    ldr x3, [x28], #8    // lo
    cmp w2, w22
    b.gt lay_fit_text_len.too_wide
    mov w24, w8    // best = mid
    add w3, w8, #1
    b lay_fit_text_len.bs
lay_fit_text_len.too_wide:
    sub w23, w8, #1
    b lay_fit_text_len.bs
lay_fit_text_len.bs_done:
    mov w8, w24
    b lay_fit_text_len.out
lay_fit_text_len.fits_all:
    mov w8, w23
lay_fit_text_len.out:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
lay_fit_text_len.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal helper: lay_tail_fit_text(rdi=ptr, esi=len, edx=flags, ecx=max_px,
//                                    r8=out_start_off_ptr) -> eax = vis_len
// Finds shortest tail-scroll start offset so ptr[start..len) fits in max_px.
// ============================================================================
lay_tail_fit_text:
    cbz x4, lay_tail_fit_text.tf_chk
    str wzr, [x4]
lay_tail_fit_text.tf_chk:
    cbz x0, lay_tail_fit_text.ret0
    cmp w1, #0
    b.le lay_tail_fit_text.ret0
    cmp w3, #0
    b.le lay_tail_fit_text.ret0
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #8    // 6 pushes + ret + 8 = 64 (16-byte aligned)

    mov x19, x0    // ptr
    mov w21, w1    // total_len
    mov w22, w2    // flags
    mov w23, w3    // max_px
    mov x20, x4    // out_start_off_ptr

// Fast check: does full string fit?
    mov x0, x19
    mov w1, w21
    mov w2, w22
    call fb_measure_text
    cmp w8, w23
    b.le lay_tail_fit_text.tf_all

// Binary search smallest start in [1 .. total_len] whose suffix fits <= max_px
    mov w3, #1    // lo = 1
    mov w24, w21    // hi = total_len, best_start = total_len
    mov w4, w21    // best_start
lay_tail_fit_text.bs:
    cmp w3, w24
    b.gt lay_tail_fit_text.bs_done
    mov w8, w3
    add w8, w8, w24
    lsr w8, w8, #1    // mid = start candidate
    sub x28, x28, #8
    stp x4, x3, [x28, #-16]!
    str x8, [x28, #-8]!
    add x0, x19, x8
    mov w1, w21
    sub w1, w1, w8
    mov w2, w22
    call fb_measure_text
    mov w2, w8
    ldr x8, [x28], #8    // mid
    ldr x4, [x28], #8    // best_start
    ldr x3, [x28], #8    // lo
    add x28, x28, #8
    cmp w2, w23
    b.gt lay_tail_fit_text.need_more_skip
    mov w4, w8    // mid fits -> try smaller start
    sub w24, w8, #1
    b lay_tail_fit_text.bs
lay_tail_fit_text.need_more_skip:
    add w3, w8, #1
    b lay_tail_fit_text.bs
lay_tail_fit_text.bs_done:
    cbz x20, lay_tail_fit_text.tf_ret
    str w4, [x20]
lay_tail_fit_text.tf_ret:
    mov w8, w21
    sub w8, w8, w4    // vis_len
    b lay_tail_fit_text.out
lay_tail_fit_text.tf_all:
    mov w8, w21
lay_tail_fit_text.out:
    add x28, x28, #8
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
lay_tail_fit_text.ret0:
    mov w8, #0
    return

// ============================================================================
// Internal helper: chrome_tab_width(edi=fb_w, esi=tab_count) -> eax = tab_w
// Shared exact tab pill stride between layout_paint and layout_hit_test.
// ============================================================================
chrome_tab_width:
    cmp w1, #1
    b.ge chrome_tab_width.tc_ok
    mov w1, #1
chrome_tab_width.tc_ok:
    mov w8, w0
    sub w8, w8, #60
    cmp w8, #64
    b.ge chrome_tab_width.av_ok
    mov w8, #64
chrome_tab_width.av_ok:
    mov w2, #0
    mov w15, w1
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #210
    b.le chrome_tab_width.max_ok
    mov w8, #210
chrome_tab_width.max_ok:
    cmp w8, #64
    b.ge chrome_tab_width.min_ok
    mov w8, #64
chrome_tab_width.min_ok:
    return

// ============================================================================
// Internal helper: lay_find_ci(rdi=hay, esi=hay_len, rdx=needle, ecx=nlen, r8d=start) -> eax
// Case-insensitive substring search starting at offset r8d. Returns offset or -1.
// ============================================================================
lay_find_ci:
    cbz x0, lay_find_ci.miss
    cbz x2, lay_find_ci.miss
    cmp w3, #0
    b.le lay_find_ci.miss
    mov w5, w1
    sub w5, w5, w3    // max_pos = hay_len - nlen
    cmp w4, w5
    b.gt lay_find_ci.miss
lay_find_ci.outer:
    cmp w4, w5
    b.gt lay_find_ci.miss
    mov w9, #0    // j = 0
lay_find_ci.inner:
    cmp w9, w3
    b.ge lay_find_ci.hit
    add w8, w4, w9
    ldrb w8, [x0, x8]
    ldrb w10, [x2, x9]
    and w14, w8, #0xff
    cmp w14, #65
    b.lo lay_find_ci.a_ok
    and w14, w8, #0xff
    cmp w14, #90
    b.hi lay_find_ci.a_ok
    add w14, w8, #32
    bfi x8, x14, #0, #8
lay_find_ci.a_ok:
    and w14, w10, #0xff
    cmp w14, #65
    b.lo lay_find_ci.b_ok
    and w14, w10, #0xff
    cmp w14, #90
    b.hi lay_find_ci.b_ok
    add w14, w10, #32
    bfi x10, x14, #0, #8
lay_find_ci.b_ok:
    and w14, w8, #0xff
    and w15, w10, #0xff
    cmp w14, w15
    b.ne lay_find_ci.next_pos
    add w9, w9, #1
    b lay_find_ci.inner
lay_find_ci.next_pos:
    add w4, w4, #1
    b lay_find_ci.outer
lay_find_ci.hit:
    mov w8, w4
    return
lay_find_ci.miss:
    mov w8, #-1
    return

// ============================================================================
// Internal helper: lay_blend_opacity(eax=color_argb, ecx=litem_flags) -> eax
// Multiplies ARGB alpha channel by NODE_OPACITY_OFF (bits 24..31, 1..254) so
// fb.asm composites translucent backgrounds, borders, gradients, shadows, and text.
// Preserves all registers except eax, ecx, r10, r11.
// ============================================================================
lay_blend_opacity:
    lsr w3, w3, #24
    cbz w3, lay_blend_opacity.done
    cmp w3, #255
    b.hs lay_blend_opacity.done
    mov w9, w8
    lsr w9, w9, #24    // existing alpha (0..255)
    cbz w9, lay_blend_opacity.done
    mul w9, w3, w9
    add w9, w9, #128
    lsr w9, w9, #8    // new_a = (a * op + 128) >> 8
    lsl w9, w9, #24
    and w8, w8, #0xffffff
    orr w8, w8, w9
lay_blend_opacity.done:
    return

// ============================================================================
// layout_paint(rdi=state_ptr, rsi=draw_chrome)
// Paints page background, clipped LayoutItems (4 CSS2.1 Appendix E passes +
// hardware-like clip stack, gradients, box-shadows, styled typography, opacity),
// Ctrl+F match highlights + Find Bar, scrollbar, Multi-Tab Chrome,
// Split-Pane F12 DevTools drawer, and Bottom Live Telemetry HUD.
// ============================================================================
layout_paint:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #712    // 6 pushes + ret + 712 = 768 (16-byte aligned!)

// Locals:
// [rbp - 48]  = state_ptr
// [rbp - 56]  = draw_chrome (i32)
// [rbp - 60]  = vp_y0 (i32)
// [rbp - 64]  = vp_y1 (i32)
// [rbp - 72]  = fb_ptr
// [rbp - 80]  = cur_ptr (for telemetry formatting)
// [rbp - 84]  = tmp_start_off (i32)
// [rbp - 88]  = tab_count (i32)
// [rbp - 92]  = active_tab (i32)
// [rbp - 96]  = tab_w (i32)
// [rbp - 100] = tab_idx (i32)
// [rbp - 104] = tab_x (i32)
// [rbp - 108] = paint_pass (0..3)
// [rbp - 112] = find_match_cursor (running match index across LKIND_TEXT)
// [rbp - 116] = find_active_flag (1 if BS_FIND_OPEN && BS_FIND_LEN > 0)
// [rbp - 120] = tmp_item_flags
// [rbp - 124] = tmp_screen_y
// [rbp - 128] = tmp_search_off
// [rbp - 384] = telem_buf[256]
// [rbp - 432] = find_cnt_buf[32]
// [rbp - 440] = clip_depth (i32, 0..16)
// [rbp - 444] = tmp_px_size (i32)
// [rbp - 448] = tmp_style_flags (i32)
// [rbp - 704 .. rbp - 449] = clip_stack[16] (16 * 16B: x0, y0, x1, y1)
    str x0, [x20, #-48]
    str w1, [x20, #-56]
    mov x19, x0    // BrowserState*
    add x21, x19, #256    // lea r12, [rbx + BS_FB]  ; Framebuffer*
    str x21, [x20, #-72]

// Determine viewport [vp_y0, vp_y1)
    mov w8, #0
    ldr w3, [x21, #20]    // mov ecx, [r12 + FB_HEIGHT]
    cbz w1, layout_paint.vp_ok
    mov w8, #74    // mov eax, CHROME_HEADER_H
    sub w3, w3, #26    // sub ecx, CHROME_BOT_H
    // cmp dword [rbx + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x19, #3492]
    cbz w14, layout_paint.vp_ok
    sub w3, w3, #276    // sub ecx, DEVTOOLS_H
    add w2, w8, #32
    cmp w3, w2
    b.ge layout_paint.vp_ok
    mov w3, w2
layout_paint.vp_ok:
    str w8, [x20, #-60]
    str w3, [x20, #-64]

// Fill page background: check <html> first if <body> has explicit box (width/border), else <body>!
    mov w1, #-1    // mov esi, COL_WHITE
    ldr x2, [x19, #24]    // mov rdx, [rbx + BS_DOC + DOC_NODES_PTR]
    cbz x2, layout_paint.do_clear
    ldr w8, [x19, #68]    // mov eax, [rbx + BS_DOC + DOC_BODY_NODE]
    cmp w8, #0
    b.mi layout_paint.do_clear
    ldr w15, [x19, #32]    // cmp eax, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.ge layout_paint.do_clear
    stp x8, x2, [x28, #-16]!
    mov w0, w8
    call css_get_ext
    mov x4, x8    // body_ext
    ldp x8, x2, [x28], #16
    cbz x4, layout_paint.body_bg
    ldr w3, [x4]    // mov ecx, [r8 + CE_WIDTH]
    ldr w15, [x4, #108]    // or ecx, [r8 + CE_BT_W]
    orr w3, w3, w15
    ldr w15, [x4, #112]    // or ecx, [r8 + CE_BR_W]
    orr w3, w3, w15
    ldr w15, [x4, #116]    // or ecx, [r8 + CE_BB_W]
    orr w3, w3, w15
    ldr w15, [x4, #120]    // or ecx, [r8 + CE_BL_W]
    orr w3, w3, w15
    cbz w3, layout_paint.body_bg
// Body is a styled box -> use <html> (body's parent) background for viewport canvas!
    mov x5, x8
    lsl x5, x5, #7
    add x16, x2, x5    // mov ecx, [rdx + r9 + NODE_PARENT]
    ldr w3, [x16, #8]
    cmp w3, #0
    b.mi layout_paint.body_bg
    sxtw x5, w3
    lsl x5, x5, #7
    add x16, x2, x5    // test byte [rdx + r9 + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    ldrb w14, [x16, #61]
    tst w14, #0x2
    b.eq layout_paint.body_bg
    add x16, x2, x5    // mov esi, [rdx + r9 + NODE_STYLE_BG]
    ldr w1, [x16, #52]
    b layout_paint.do_clear
layout_paint.body_bg:
    lsl x8, x8, #7
    add x16, x2, x8    // test byte [rdx + rax + NODE_STYLE_FLAGS], SFLAG_HAS_BG
    ldrb w14, [x16, #61]
    tst w14, #0x2
    b.eq layout_paint.do_clear
    add x16, x2, x8    // mov esi, [rdx + rax + NODE_STYLE_BG]
    ldr w1, [x16, #52]
layout_paint.do_clear:
    adrp x16, g_paint_page_bg
    str w1, [x16, :lo12:g_paint_page_bg]
    mov x0, x21
    call fb_clear

// Ctrl+F pre-pass: count total matches across all LKIND_TEXT items
    str wzr, [x20, #-116]
    str wzr, [x20, #-112]
    // cmp dword [rbx + BS_FIND_OPEN], 0
    ldr w14, [x19, #3820]
    cbz w14, layout_paint.start_passes
    ldr w14, [x19, #3824]    // cmp dword [rbx + BS_FIND_LEN], 0
    cmp w14, #0
    b.le layout_paint.find_zero_cnt
    mov w14, #1
    str w14, [x20, #-116]
    ldr x22, [x19, #288]    // mov r13, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    cbz x22, layout_paint.find_zero_cnt
    mov w23, #0    // i = 0
    ldr w24, [x19, #296]    // mov r15d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]
    mov w3, #0    // total_matches = 0
layout_paint.fcnt_item:
    cmp w23, w24
    b.ge layout_paint.fcnt_done
    mov x8, x23
    lsl x8, x8, #6
    add x5, x22, x8
    ldr w14, [x5]    // cmp dword [r9 + LITEM_KIND], LKIND_TEXT
    cmp w14, #2
    b.ne layout_paint.fcnt_next
    mov w4, #0    // off = 0
layout_paint.fcnt_sub:
    stp x5, x3, [x28, #-16]!
    ldr x0, [x5, #32]    // mov rdi, [r9 + LITEM_PTR]
    ldr w1, [x5, #40]    // mov esi, [r9 + LITEM_LEN]
    add x2, x19, #3840    // lea rdx, [rbx + BS_FIND_BUF]
    ldr w3, [x19, #3824]    // mov ecx, [rbx + BS_FIND_LEN]
    call lay_find_ci
    ldp x5, x3, [x28], #16
    cmp w8, #0
    b.mi layout_paint.fcnt_next
    add w3, w3, #1
    mov w4, w8
    ldr w15, [x19, #3824]    // add r8d, [rbx + BS_FIND_LEN]
    add w4, w4, w15
    b layout_paint.fcnt_sub
layout_paint.fcnt_next:
    add w23, w23, #1
    b layout_paint.fcnt_item
layout_paint.fcnt_done:
    str w3, [x19, #3832]    // mov [rbx + BS_FIND_MATCH_CNT], ecx
    cbz w3, layout_paint.find_clamp0
    ldr w8, [x19, #3828]    // mov eax, [rbx + BS_FIND_MATCH_IDX]
    cmp w8, #0
    b.mi layout_paint.find_clamp0
    cmp w8, w3
    b.lt layout_paint.start_passes
    mov w2, #0
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    str w2, [x19, #3828]    // mov [rbx + BS_FIND_MATCH_IDX], edx
    b layout_paint.start_passes
layout_paint.find_zero_cnt:
    str wzr, [x19, #3832]    // mov dword [rbx + BS_FIND_MATCH_CNT], 0
layout_paint.find_clamp0:
    str wzr, [x19, #3828]    // mov dword [rbx + BS_FIND_MATCH_IDX], 0

layout_paint.start_passes:
// Native Built-In PDF Viewer Mode (renders PDF toolbar + page directly into viewport!)
    // cmp dword [rbx + BS_PDF_MODE], 0
    ldr w14, [x19, #4068]
    cbz w14, layout_paint.start_html_passes
    mov x0, x21
    ldr w1, [x20, #-60]    // vp_y0
    ldr w2, [x20, #-64]    // vp_y1
    sub w2, w2, w1    // vp_h
    ldr w3, [x19, #1584]    // mov ecx, [rbx + BS_SCROLL_Y]
    call pdf_view_render_page
    str w8, [x19, #320]    // mov [rbx + BS_LAYOUT + LAY_CONTENT_H], eax
    b layout_paint.after_items

layout_paint.start_html_passes:
// Iterate over all LayoutItems in 4 CSS2.1 Appendix E stacking passes:
//   pass 0 = blocks & positioned z <= 0 (including fixed/sticky in DOM order!)
//   pass 1 = floats (LFLAG_FLOAT_FG, z <= 0, not inline_fg)
//   pass 2 = inline foreground content (LFLAG_INLINE_FG, z <= 0)
//   pass 3 = elevated z-index > 0 (LFLAG_ELEVATED, whether normal, float, or fixed!)
    ldr x22, [x19, #288]    // mov r13, [rbx + BS_LAYOUT + LAY_ITEMS_PTR]
    cbz x22, layout_paint.after_items
    str wzr, [x20, #-108]    // paint_pass = 0
    sub x16, x20, #440    // clip_depth = 0
    str wzr, [x16]

layout_paint.pass_loop:
    mov w23, #0    // i = 0
    ldr w24, [x19, #296]    // mov r15d, [rbx + BS_LAYOUT + LAY_ITEM_COUNT]

layout_paint.item_loop:
    cmp w23, w24
    b.ge layout_paint.pass_next
    mov x8, x23
    lsl x8, x8, #6
    add x3, x22, x8    // LayoutItem*
    ldr w2, [x3]    // mov edx, [rcx + LITEM_KIND]
    cbz w2, layout_paint.next_item
// Process overflow clip push/pop in ALL passes before culling so clip stack stays balanced!
    cmp w2, #13    // cmp edx, LKIND_CLIP_PUSH
    b.eq layout_paint.paint_clip_push
    cmp w2, #14    // cmp edx, LKIND_CLIP_POP
    b.eq layout_paint.paint_clip_pop

    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    mov w4, w8
    and w4, w4, #0xc0    // and r8d, (LFLAG_FIXED | LFLAG_STICKY)
    ldr w5, [x20, #-108]    // paint_pass (0..3)

    cmp w5, #3
    b.eq layout_paint.pass3_elev
    tst w8, #0x800000    // test eax, LFLAG_ELEVATED
    b.ne layout_paint.next_item    // defer z > 0 to pass 3!
    cmp w5, #2
    b.eq layout_paint.pass2_inline
    tst w8, #0x200000    // test eax, LFLAG_INLINE_FG
    b.ne layout_paint.next_item    // defer inline foreground to pass 2!
    cmp w5, #1
    b.eq layout_paint.pass1_float
    tst w8, #0x100000    // test eax, LFLAG_FLOAT_FG
    b.ne layout_paint.next_item    // defer floats to pass 1!
    b layout_paint.calc_screen_y

layout_paint.pass1_float:
    tst w8, #0x100000    // test eax, LFLAG_FLOAT_FG
    b.eq layout_paint.next_item
    b layout_paint.calc_screen_y

layout_paint.pass2_inline:
    tst w8, #0x200000    // test eax, LFLAG_INLINE_FG
    b.eq layout_paint.next_item
    b layout_paint.calc_screen_y

layout_paint.pass3_elev:
    tst w8, #0x800000    // test eax, LFLAG_ELEVATED
    b.eq layout_paint.next_item

layout_paint.calc_screen_y:
    tst w4, #0x40    // test r8d, LFLAG_FIXED
    b.ne layout_paint.fixed_y
    tst w4, #0x80    // test r8d, LFLAG_STICKY
    b.ne layout_paint.sticky_y
layout_paint.norm_y:
// Normal scrolled screen_y = LITEM_Y - BS_SCROLL_Y + vp_y0
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x19, #1584]    // sub edx, [rbx + BS_SCROLL_Y]
    sub w2, w2, w15
    ldr w15, [x20, #-60]
    add w2, w2, w15
    b layout_paint.cull_item
layout_paint.fixed_y:
// position:fixed -> pinned to viewport top (no scroll subtraction!)
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x20, #-60]
    add w2, w2, w15
    b layout_paint.cull_item
layout_paint.sticky_y:
// position:sticky -> max(vp_y0, LITEM_Y - scroll_y + vp_y0)
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x19, #1584]    // sub edx, [rbx + BS_SCROLL_Y]
    sub w2, w2, w15
    ldr w15, [x20, #-60]
    add w2, w2, w15
    ldr w15, [x20, #-60]
    cmp w2, w15
    b.ge layout_paint.cull_item
    ldr w2, [x20, #-60]

layout_paint.cull_item:
// Cull items completely outside [vp_y0, vp_y1) (pad 64px for box-shadows!)
    mov w8, w2
    ldr w15, [x3, #16]    // add eax, [rcx + LITEM_H]
    add w8, w8, w15
    ldr w14, [x3]    // cmp dword [rcx + LITEM_KIND], LKIND_BOX_SHADOW
    cmp w14, #12
    b.ne layout_paint.cull_std
    add w8, w8, #64
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.le layout_paint.culled_item
    sub w8, w2, #64
    ldr w15, [x20, #-64]
    cmp w8, w15
    b.ge layout_paint.culled_item
    b layout_paint.dispatch_paint
layout_paint.cull_std:
    ldr w15, [x20, #-60]
    cmp w8, w15
    b.le layout_paint.culled_item
    ldr w15, [x20, #-64]
    cmp w2, w15
    b.ge layout_paint.culled_item
    b layout_paint.dispatch_paint

layout_paint.culled_item:
// Keep Ctrl+F global match_cursor in sync for off-screen LKIND_TEXT items!
    ldr w14, [x20, #-116]
    cbz w14, layout_paint.next_item
    ldr w14, [x3]    // cmp dword [rcx + LITEM_KIND], LKIND_TEXT
    cmp w14, #2
    b.ne layout_paint.next_item
    mov w4, #0
layout_paint.cull_fcnt:
    str x3, [x28, #-8]!
    ldr x0, [x3, #32]    // mov rdi, [rcx + LITEM_PTR]
    ldr w1, [x3, #40]    // mov esi, [rcx + LITEM_LEN]
    add x2, x19, #3840    // lea rdx, [rbx + BS_FIND_BUF]
    ldr w3, [x19, #3824]    // mov ecx, [rbx + BS_FIND_LEN]
    call lay_find_ci
    ldr x3, [x28], #8
    cmp w8, #0
    b.mi layout_paint.next_item
    ldr w14, [x20, #-112]
    add w14, w14, #1
    str w14, [x20, #-112]
    mov w4, w8
    ldr w15, [x19, #3824]    // add r8d, [rbx + BS_FIND_LEN]
    add w4, w4, w15
    b layout_paint.cull_fcnt

layout_paint.dispatch_paint:

    ldr w8, [x3]    // mov eax, [rcx + LITEM_KIND]
    cmp w8, #1    // cmp eax, LKIND_RECT
    b.eq layout_paint.paint_rect
    cmp w8, #10    // cmp eax, LKIND_GRADIENT_LIN
    b.eq layout_paint.paint_grad_lin
    cmp w8, #11    // cmp eax, LKIND_GRADIENT_RAD
    b.eq layout_paint.paint_grad_rad
    cmp w8, #12    // cmp eax, LKIND_BOX_SHADOW
    b.eq layout_paint.paint_box_shadow
    cmp w8, #7    // cmp eax, LKIND_RECT_OUTLINE
    b.eq layout_paint.paint_outline
    cmp w8, #4    // cmp eax, LKIND_HLINE
    b.eq layout_paint.paint_hline
    cmp w8, #2    // cmp eax, LKIND_TEXT
    b.eq layout_paint.paint_text
    cmp w8, #3    // cmp eax, LKIND_IMAGE
    b.eq layout_paint.paint_image
    cmp w8, #9    // cmp eax, LKIND_BG_IMAGE
    b.eq layout_paint.paint_bg_image
    cmp w8, #15    // cmp eax, LKIND_MASK_IMAGE
    b.eq layout_paint.paint_mask_image
    cmp w8, #16    // cmp eax, LKIND_SLANT_LINE
    b.eq layout_paint.paint_slant_line
    cmp w8, #8    // cmp eax, LKIND_CANVAS
    b.eq layout_paint.paint_canvas
    cmp w8, #17    // cmp eax, LKIND_MSE_VIDEO
    b.eq layout_paint.paint_mse_video
    cmp w8, #5    // cmp eax, LKIND_INPUT
    b.eq layout_paint.paint_input
    cmp w8, #6    // cmp eax, LKIND_BUTTON
    b.eq layout_paint.paint_button
    b layout_paint.next_item

layout_paint.paint_clip_push:
// Compute screen_y for clip rect (honoring fixed/sticky/scroll!)
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    tst w8, #0x40    // test eax, LFLAG_FIXED
    b.ne layout_paint.pcp_fixed
    tst w8, #0x80    // test eax, LFLAG_STICKY
    b.ne layout_paint.pcp_sticky
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x19, #1584]    // sub edx, [rbx + BS_SCROLL_Y]
    sub w2, w2, w15
    ldr w15, [x20, #-60]
    add w2, w2, w15
    b layout_paint.pcp_rect
layout_paint.pcp_fixed:
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x20, #-60]
    add w2, w2, w15
    b layout_paint.pcp_rect
layout_paint.pcp_sticky:
    ldr w2, [x3, #8]    // mov edx, [rcx + LITEM_Y]
    ldr w15, [x19, #1584]    // sub edx, [rbx + BS_SCROLL_Y]
    sub w2, w2, w15
    ldr w15, [x20, #-60]
    add w2, w2, w15
    ldr w15, [x20, #-60]
    cmp w2, w15
    b.ge layout_paint.pcp_rect
    ldr w2, [x20, #-60]
layout_paint.pcp_rect:
// [r8d=x0, r9d=y0, r10d=x1, r11d=y1] intersected with viewport [0, vp_y0, fb_w, vp_y1]
    ldr w4, [x3, #4]    // mov r8d, [rcx + LITEM_X]
    mov w5, w2
    mov w9, w4
    ldr w15, [x3, #12]    // add r10d, [rcx + LITEM_W]
    add w9, w9, w15
    mov w10, w5
    ldr w15, [x3, #16]    // add r11d, [rcx + LITEM_H]
    add w10, w10, w15
    cmp w4, #0
    b.pl layout_paint.pcp_vx0
    mov w4, #0
layout_paint.pcp_vx0:
    ldr w15, [x20, #-60]
    cmp w5, w15
    b.ge layout_paint.pcp_vy0
    ldr w5, [x20, #-60]
layout_paint.pcp_vy0:
    ldr w15, [x21, #16]    // cmp r10d, [r12 + FB_WIDTH]
    cmp w9, w15
    b.le layout_paint.pcp_vx1
    ldr w9, [x21, #16]    // mov r10d, [r12 + FB_WIDTH]
layout_paint.pcp_vx1:
    ldr w15, [x20, #-64]
    cmp w10, w15
    b.le layout_paint.pcp_parent
    ldr w10, [x20, #-64]
layout_paint.pcp_parent:
    sub x16, x20, #440    // clip_depth
    ldr w8, [x16]
    cmp w8, #0
    b.le layout_paint.pcp_clamp
    sub w2, w8, #1
    cmp w2, #15
    b.le layout_paint.pcp_pidx
    mov w2, #15
layout_paint.pcp_pidx:
    lsl w2, w2, #4    // * 16 bytes
    sub x1, x20, #704
    add x1, x1, x2
    ldr w15, [x1]
    cmp w4, w15
    b.ge layout_paint.pcp_py0
    ldr w4, [x1]
layout_paint.pcp_py0:
    ldr w15, [x1, #4]
    cmp w5, w15
    b.ge layout_paint.pcp_px1
    ldr w5, [x1, #4]
layout_paint.pcp_px1:
    ldr w15, [x1, #8]
    cmp w9, w15
    b.le layout_paint.pcp_py1
    ldr w9, [x1, #8]
layout_paint.pcp_py1:
    ldr w15, [x1, #12]
    cmp w10, w15
    b.le layout_paint.pcp_clamp
    ldr w10, [x1, #12]
layout_paint.pcp_clamp:
    cmp w9, w4
    b.ge layout_paint.pcp_ch
    mov w9, w4
layout_paint.pcp_ch:
    cmp w10, w5
    b.ge layout_paint.pcp_push
    mov w10, w5
layout_paint.pcp_push:
    sub x16, x20, #440
    ldr w8, [x16]
    cmp w8, #16
    b.ge layout_paint.pcp_inc
    mov w2, w8
    lsl w2, w2, #4
    sub x1, x20, #704
    add x1, x1, x2
    str w4, [x1]
    str w5, [x1, #4]
    str w9, [x1, #8]
    str w10, [x1, #12]
layout_paint.pcp_inc:
    sub x16, x20, #440
    ldr w14, [x16]
    add w14, w14, #1
    str w14, [x16]
    mov x0, x21
    mov w1, w4
    mov w2, w5
    mov w3, w9
    sub w3, w3, w4    // cw
    mov w4, w10
    sub w4, w4, w5    // ch
    call fb_set_clip
    b layout_paint.next_item

layout_paint.paint_clip_pop:
    sub x16, x20, #440
    ldr w8, [x16]
    cmp w8, #0
    b.le layout_paint.next_item
    sub w8, w8, #1
    sub x16, x20, #440
    str w8, [x16]
    cbz w8, layout_paint.pcp_clear
    sub w8, w8, #1
    cmp w8, #15
    b.le layout_paint.pcp_rest
    mov w8, #15
layout_paint.pcp_rest:
    lsl w8, w8, #4
    sub x5, x20, #704
    add x5, x5, x8
    mov x0, x21
    ldr w1, [x5]
    ldr w2, [x5, #4]
    ldr w3, [x5, #8]
    sub w3, w3, w1
    ldr w4, [x5, #12]
    sub w4, w4, w2
    call fb_set_clip
    b layout_paint.next_item
layout_paint.pcp_clear:
    mov x0, x21
    call fb_clear_clip
    b layout_paint.next_item

layout_paint.paint_grad_lin:
// fb_fill_linear_gradient(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=col1,
//                         [rsp+8]=col2, [rsp+16]=angle_deg, [rsp+24]=radius)
    str x3, [x28, #-8]!
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w5, w8    // col1
    ldr x3, [x28], #8
    stp x5, x3, [x28, #-16]!
    ldr w8, [x3, #24]    // mov eax, [rcx + LITEM_BG]
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w9, w8    // col2
    ldp x5, x3, [x28], #16
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    lsr w8, w8, #8
    and w8, w8, #0xff    // radius
    ldr w10, [x3, #40]    // mov r11d, [rcx + LITEM_LEN]  ; angle_deg
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #32
    str x9, [x28]    // col2
    str x10, [x28, #8]    // angle_deg
    str x8, [x28, #16]    // radius
    call fb_fill_linear_gradient
    add x28, x28, #32
    b layout_paint.next_item

layout_paint.paint_grad_rad:
// fb_fill_radial_gradient(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=col1,
//                         [rsp+8]=col2, [rsp+16]=radius)
    str x3, [x28, #-8]!
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w5, w8    // col1
    ldr x3, [x28], #8
    stp x5, x3, [x28, #-16]!
    ldr w8, [x3, #24]    // mov eax, [rcx + LITEM_BG]
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w9, w8    // col2
    ldp x5, x3, [x28], #16
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    lsr w8, w8, #8
    and w8, w8, #0xff    // radius
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #16
    str x9, [x28]    // col2
    str x8, [x28, #8]    // radius
    call fb_fill_radial_gradient
    add x28, x28, #16
    b layout_paint.next_item

layout_paint.paint_box_shadow:
// fb_draw_box_shadow(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=sx,
//                    [rsp+8]=sy, [rsp+16]=blur, [rsp+24]=spread, [rsp+32]=col, [rsp+40]=radius)
    str x3, [x28, #-8]!
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w9, w8    // col
    ldr x3, [x28], #8
    ldr w5, [x3, #32]    // sx
    ldrsw x8, [x3, #36]    // sy
    ldrsw x10, [x3, #40]    // movsxd r11, dword [rcx + LITEM_LEN]  ; blur
    ldrsw x0, [x3, #24]    // movsxd rdi, dword [rcx + LITEM_BG]  ; spread
    sub x28, x28, #48
    str x8, [x28]    // sy
    str x10, [x28, #8]    // blur
    str x0, [x28, #16]    // spread
    str x9, [x28, #24]    // col
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    mov w0, w8
    lsr w8, w8, #8
    and w8, w8, #0xff
    tst w0, #0x10000    // test edi, LFLAG_SHADOW_INSET
    b.eq layout_paint.pbs_rad_st
    orr w8, w8, #0x10000
layout_paint.pbs_rad_st:
    str x8, [x28, #32]    // radius | (inset << 16)
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_draw_box_shadow
    add x28, x28, #48
    b layout_paint.next_item

layout_paint.paint_rect:
    ldr w8, [x3, #24]    // mov eax, [rcx + LITEM_BG]
    str x3, [x28, #-8]!
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    ldr x3, [x28], #8
    mov w5, w8
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w14, [x3, #44]    // test dword [rcx + LITEM_FLAGS], LFLAG_ROUNDED
    tst w14, #0x8
    b.ne layout_paint.pr_round
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    ldr w8, [x20, #-64]
    str x8, [x28, #-8]!    // clip_y1
    ldr w8, [x20, #-60]
    str x8, [x28, #-8]!    // clip_y0
    call fb_fill_rect_clipped
    add x28, x28, #16
    b layout_paint.next_item
layout_paint.pr_round:
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    lsr w8, w8, #8
    and w8, w8, #0xff
    cbnz w8, layout_paint.pr_r_ok
    mov w8, #4
layout_paint.pr_r_ok:
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #16
    str x8, [x28]    // radius
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    b layout_paint.next_item

layout_paint.paint_outline:
// Support rounded outline (LFLAG_ROUNDED + radius in bits 8..15), multi-pixel border-width (bits 16..19) + opacity
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    str x3, [x28, #-8]!
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    ldr x3, [x28], #8
    mov w5, w8    // blended border color
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    tst w8, #0x8    // test eax, LFLAG_ROUNDED
    b.eq layout_paint.po_sharp
    mov w9, w8
    lsr w9, w9, #8
    and w9, w9, #0xff    // radius
    mov w10, w8
    lsr w10, w10, #16
    and w10, w10, #0xf    // border_w
    cbnz w10, layout_paint.po_r_go
    mov w10, #1
layout_paint.po_r_go:
    sub x28, x28, #16
    str x9, [x28]    // radius
    str x10, [x28, #8]    // thickness
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_draw_rounded_rect_outline
    add x28, x28, #16
    b layout_paint.next_item
layout_paint.po_sharp:
    lsr w8, w8, #16
    and w8, w8, #0xf    // border_w (0 or 1 = 1px, 2..15 = thick border)
    cmp w8, #1
    b.gt layout_paint.po_thick
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_draw_rect_outline
    b layout_paint.next_item
layout_paint.po_thick:
// Draw eax concentric 1px outlines
    stp x23, x19, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=x, [rsp+4]=y, [rsp+8]=w, [rsp+12]=h, [rsp+16]=col
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    str w1, [x28]
    str w2, [x28, #4]
    ldr w1, [x3, #12]    // mov esi, [rcx + LITEM_W]
    str w1, [x28, #8]
    ldr w1, [x3, #16]    // mov esi, [rcx + LITEM_H]
    str w1, [x28, #12]
    str w5, [x28, #16]
    mov w23, w8    // remaining rings
    mov w24, #0    // inset = 0
layout_paint.po_ring:
    cmp w23, #0
    b.le layout_paint.po_done
    ldr w3, [x28, #8]
    sub w3, w3, w24
    subs w3, w3, w24
    b.le layout_paint.po_done
    ldr w4, [x28, #12]
    sub w4, w4, w24
    subs w4, w4, w24
    b.le layout_paint.po_done
    mov x0, x21
    ldr w1, [x28]
    add w1, w1, w24
    ldr w2, [x28, #4]
    add w2, w2, w24
    ldr w5, [x28, #16]
    call fb_draw_rect_outline
    add w24, w24, #1
    sub w23, w23, #1
    b layout_paint.po_ring
layout_paint.po_done:
    add x28, x28, #24
    ldp x24, x23, [x28], #16
    ldr x19, [x28], #8
    b layout_paint.next_item

layout_paint.paint_hline:
    ldr w15, [x20, #-60]
    cmp w2, w15
    b.lt layout_paint.next_item
    ldr w15, [x20, #-64]
    cmp w2, w15
    b.ge layout_paint.next_item
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #20]    // mov r8d, [rcx + LITEM_FG]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_draw_hline
    b layout_paint.next_item

layout_paint.paint_text:
// Resolve px_size (LITEM_BG) and style_flags (LITEM_TEXT_STYLE), with fallback for legacy items
    ldr w8, [x3, #24]    // mov eax, [rcx + LITEM_BG]
    ldr w9, [x3, #28]    // mov r10d, [rcx + LITEM_TEXT_STYLE]
    cmp w8, #0
    b.gt layout_paint.pt_params_ok
    mov w8, #16
    mov w9, #0
    ldr w10, [x3, #44]    // mov r11d, [rcx + LITEM_FLAGS]
    tst w10, #0x4    // test r11d, LFLAG_SCALE2
    b.eq layout_paint.pt_lf_b
    mov w8, #32
layout_paint.pt_lf_b:
    tst w10, #0x1    // test r11d, LFLAG_BOLD
    b.eq layout_paint.pt_lf_m
    orr w9, w9, #0x1    // or r10d, TSTYLE_BOLD
layout_paint.pt_lf_m:
    tst w10, #0x20    // test r11d, LFLAG_MONO
    b.eq layout_paint.pt_lf_u
    orr w9, w9, #0x2    // or r10d, TSTYLE_MONO
layout_paint.pt_lf_u:
    tst w10, #0x2    // test r11d, LFLAG_UNDERLINE
    b.eq layout_paint.pt_params_ok
    orr w9, w9, #0x10    // or r10d, TSTYLE_UNDERLINE
layout_paint.pt_params_ok:
    sub x16, x20, #444    // tmp_px_size
    str w8, [x16]
    sub x16, x20, #448    // tmp_style_flags
    str w9, [x16]

// If Ctrl+F active, highlight every matching substring behind the text
    ldr w14, [x20, #-116]
    cbz w14, layout_paint.pt_draw_txt
    str w2, [x20, #-124]    // save screen_y
    str wzr, [x20, #-128]    // search_off = 0
layout_paint.pt_find_loop:
    str x3, [x28, #-8]!
    ldr x0, [x3, #32]    // mov rdi, [rcx + LITEM_PTR]
    ldr w1, [x3, #40]    // mov esi, [rcx + LITEM_LEN]
    add x2, x19, #3840    // lea rdx, [rbx + BS_FIND_BUF]
    ldr w3, [x19, #3824]    // mov ecx, [rbx + BS_FIND_LEN]
    ldr w4, [x20, #-128]
    call lay_find_ci
    ldr x3, [x28], #8
    cmp w8, #0
    b.mi layout_paint.pt_find_done

// Measure prefix_w = fb_measure_text_styled(ptr, m_off, px_size, style_flags)
    stp x8, x3, [x28, #-16]!
    ldr x0, [x3, #32]    // mov rdi, [rcx + LITEM_PTR]
    mov w1, w8
    sub x16, x20, #444
    ldr w2, [x16]
    sub x16, x20, #448
    ldr w3, [x16]
    call fb_measure_text_styled
    mov w9, w8    // prefix_w
    ldr x8, [x28], #8    // m_off
    ldr x3, [x28], #8

// Measure match_w = fb_measure_text_styled(ptr + m_off, q_len, px_size, style_flags)
    stp x8, x3, [x28, #-16]!
    str x9, [x28, #-8]!    // prefix_w
    sub x28, x28, #8
    ldr x0, [x3, #32]    // mov rdi, [rcx + LITEM_PTR]
    add x0, x0, x8
    ldr w1, [x19, #3824]    // mov esi, [rbx + BS_FIND_LEN]
    sub x16, x20, #444
    ldr w2, [x16]
    sub x16, x20, #448
    ldr w3, [x16]
    call fb_measure_text_styled
    mov w10, w8    // match_w
    add x28, x28, #8
    ldp x9, x8, [x28], #16
    ldr x3, [x28], #8

// Choose bright orange for active match, bright yellow for all other matches
    mov w5, #-5317    // mov r9d, COL_FIND_MATCH
    ldr w2, [x20, #-112]
    ldr w15, [x19, #3828]    // cmp edx, [rbx + BS_FIND_MATCH_IDX]
    cmp w2, w15
    b.ne layout_paint.pt_hl_col
    mov w5, #-26624    // mov r9d, COL_FIND_ACTIVE
layout_paint.pt_hl_col:
    ldr w14, [x20, #-112]
    add w14, w14, #1
    str w14, [x20, #-112]
// Advance search_off past this match
    ldr w15, [x19, #3824]    // add eax, [rbx + BS_FIND_LEN]
    add w8, w8, w15
    str w8, [x20, #-128]

// Draw clipped highlight rectangle behind matched substring
    str x3, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    add w1, w1, w9    // hx
    ldr w2, [x20, #-124]    // hy = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]  ; hh
    mov w3, w10    // hw
    ldr w8, [x20, #-64]
    str x8, [x28, #-8]!    // clip_y1
    ldr w8, [x20, #-60]
    str x8, [x28, #-8]!    // clip_y0
    call fb_fill_rect_clipped
    add x28, x28, #16
    add x28, x28, #8
    ldr x3, [x28], #8
    b layout_paint.pt_find_loop

layout_paint.pt_find_done:
    ldr w2, [x20, #-124]    // restore screen_y
layout_paint.pt_draw_txt:
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    str x3, [x28, #-8]!
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    ldr x3, [x28], #8
    mov w5, w8
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #40]    // mov r8d, [rcx + LITEM_LEN]
    ldr x3, [x3, #32]    // mov rcx, [rcx + LITEM_PTR]
    sub x16, x20, #444    // px_size
    ldr w8, [x16]
    sub x16, x20, #448    // style_flags
    ldr w9, [x16]
    sub x28, x28, #16
    str x8, [x28]
    str x9, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16
    b layout_paint.next_item

layout_paint.paint_image:
    ldr w8, [x3, #40]    // mov eax, [rcx + LITEM_LEN]  ; img_index
    cmp w8, #0
    b.mi layout_paint.next_item
    ldr w15, [x19, #80]    // cmp eax, [rbx + BS_DOC + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.ge layout_paint.next_item
    ldr x9, [x19, #72]    // mov r10, [rbx + BS_DOC + DOC_IMAGES_PTR]
    cbz x9, layout_paint.next_item
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    add x9, x9, x8    // ImageAsset*
    // cmp dword [r10 + IMG_VALID], 0
    ldr w14, [x9, #36]
    cbz w14, layout_paint.next_item
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr x5, [x9]    // mov r9, [r10 + IMG_PIXELS]
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    tst w8, #0x8    // test eax, LFLAG_ROUNDED
    b.ne layout_paint.pimg_rounded
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    ldr w8, [x9, #20]    // mov eax, [r10 + IMG_HEIGHT]
    str x8, [x28, #-8]!    // [rsp+16] = src_h
    ldr w8, [x9, #16]    // mov eax, [r10 + IMG_WIDTH]
    str x8, [x28, #-8]!    // [rsp+8] = src_w
    call fb_blit_image_scaled
    add x28, x28, #16
    b layout_paint.next_item
layout_paint.pimg_rounded:
    lsr w8, w8, #8
    and w8, w8, #0xff    // radius
    sub x28, x28, #32    // 16-byte aligned!
    ldr w10, [x9, #16]    // mov r11d, [r10 + IMG_WIDTH]
    str x10, [x28]    // [rsp+8] at callee = src_w
    ldr w10, [x9, #20]    // mov r11d, [r10 + IMG_HEIGHT]
    str x10, [x28, #8]    // [rsp+16] at callee = src_h
    str x8, [x28, #16]    // [rsp+24] at callee = radius
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_blit_image_scaled_r
    add x28, x28, #32
    b layout_paint.next_item

layout_paint.paint_slant_line:
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]
    str x3, [x28, #-8]!
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    ldr x3, [x28], #8
    mov w5, w8    // color
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #12]    // mov r8d, [rcx + LITEM_W]  ; slant_dx
    ldr w3, [x3, #16]    // mov ecx, [rcx + LITEM_H]  ; h
    call fb_draw_slant_line
    b layout_paint.next_item

layout_paint.paint_bg_image:
// CSS background-image: url(data:...) (tiled or fixed/no-repeat!)
    ldr w8, [x3, #40]    // mov eax, [rcx + LITEM_LEN]  ; img_index
    cmp w8, #0
    b.mi layout_paint.next_item
    ldr w15, [x19, #80]    // cmp eax, [rbx + BS_DOC + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.ge layout_paint.next_item
    ldr x9, [x19, #72]    // mov r10, [rbx + BS_DOC + DOC_IMAGES_PTR]
    cbz x9, layout_paint.next_item
    mov x13, #48    // imul rax, IMG_SIZE
    mul x8, x8, x13
    add x9, x9, x8    // ImageAsset*
    // cmp dword [r10 + IMG_VALID], 0
    ldr w14, [x9, #36]
    cbz w14, layout_paint.next_item
// Compute tile origin: fixed -> (bg_pos_x, vp_y0 + bg_pos_y), else (item_x + bg_pos_x, screen_y + bg_pos_y)
    ldr w10, [x3, #44]    // mov r11d, [rcx + LITEM_FLAGS]
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]  ; bg_pos_x
    ldr w0, [x3, #24]    // mov edi, [rcx + LITEM_BG]  ; bg_pos_y
    tst w10, #0x100    // test r11d, CEPM_BG_FIXED
    b.ne layout_paint.pbi_fixed
    ldr w15, [x3, #4]    // add eax, [rcx + LITEM_X]
    add w8, w8, w15
    add w0, w0, w2
    b layout_paint.pbi_go
layout_paint.pbi_fixed:
    ldr w15, [x20, #-60]    // vp_y0 + bg_pos_y
    add w0, w0, w15
layout_paint.pbi_go:
    mov w1, #0    // flags = 0 (repeat)
    tst w10, #0x200    // test r11d, CEPM_BG_NOREPEAT
    b.eq layout_paint.pbi_push
// If no-repeat background image is larger than its box (e.g. SVG logo with viewBox),
// scale preserving aspect ratio to fit cleanly inside the box (vertically centered)!
    ldr w4, [x9, #16]    // mov r8d, [r10 + IMG_WIDTH]
    ldr w5, [x9, #20]    // mov r9d, [r10 + IMG_HEIGHT]
    cmp w4, #0
    b.le layout_paint.pbi_nr_tile
    cmp w5, #0
    b.le layout_paint.pbi_nr_tile
    ldr w15, [x3, #12]    // cmp r8d, [rcx + LITEM_W]
    cmp w4, w15
    b.gt layout_paint.pbi_scale_fit
    ldr w15, [x3, #16]    // cmp r9d, [rcx + LITEM_H]
    cmp w5, w15
    b.le layout_paint.pbi_nr_tile
layout_paint.pbi_scale_fit:
// Compute contain box (dst_w, dst_h) inside (LITEM_W, LITEM_H), honoring CE_BG_SIZE_W!
    ldr w8, [x3, #12]    // mov eax, [rcx + LITEM_W]
    ldr w0, [x3, #48]    // mov edi, [rcx + LITEM_NODE_IDX]
    cmp w0, #0
    b.mi layout_paint.pbi_w_ready
    stp x3, x8, [x28, #-16]!
    stp x4, x2, [x28, #-16]!
    stp x9, x5, [x28, #-16]!
    call css_get_ext
    mov x10, x8
    ldp x9, x5, [x28], #16
    ldp x4, x2, [x28], #16
    ldp x3, x8, [x28], #16
    cbz x10, layout_paint.pbi_w_ready
    ldr w1, [x10, #356]    // mov esi, [r11 + CE_BG_SIZE_W]
    cmp w1, #0
    b.eq layout_paint.pbi_w_ready
    b.gt layout_paint.pbi_bgsz_pos
// Negative CE_BG_SIZE_W: calc(100% - Xpx) -> subtract -esi from box_w!
    add w8, w8, w1
    b layout_paint.pbi_w_ready
layout_paint.pbi_bgsz_pos:
    cmp w1, w8
    b.ge layout_paint.pbi_w_ready
    mov w8, w1
layout_paint.pbi_w_ready:
    cmp w8, #8
    b.lt layout_paint.pbi_nr_tile
    ldr w1, [x3, #16]    // mov esi, [rcx + LITEM_H]
    cmp w1, #8
    b.lt layout_paint.pbi_nr_tile
// Try fitting by width: cand_h = dst_w * src_h / src_w
    str x8, [x28, #-8]!    // [rsp+8] = box_w
    str x1, [x28, #-8]!    // [rsp+0] = box_h
    mul w8, w5, w8
    str x2, [x28, #-8]!
    mov w2, #0
    mov w15, w4    // eax = cand_h
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    ldr w15, [x28]
    cmp w8, w15
    b.le layout_paint.pbi_fit_w
// Too tall -> fit by height: fit_w = box_h * src_w / src_h, fit_h = box_h
    ldr w8, [x28]
    mul w8, w4, w8
    str x2, [x28, #-8]!
    mov w2, #0
    mov w15, w5    // eax = fit_w
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    ldr w10, [x28]    // fit_h = box_h
    mov w1, w8    // fit_w
    b layout_paint.pbi_blit_fit
layout_paint.pbi_fit_w:
    ldr w1, [x28, #8]    // fit_w = box_w
    mov w10, w8    // fit_h = cand_h
layout_paint.pbi_blit_fit:
// Vertically center fit_h inside box_h
    ldr w8, [x28]
    sub w8, w8, w10
    asr w8, w8, #1
    add w2, w2, w8    // draw_y = screen_y + (box_h - fit_h)/2
    add x28, x28, #16
    cmp w1, #0
    b.le layout_paint.next_item
    cmp w10, #0
    b.le layout_paint.next_item
    mov w8, w5
    str x8, [x28, #-8]!    // [rsp+16] = src_h
    mov w8, w4
    str x8, [x28, #-8]!    // [rsp+8] = src_w
    mov x0, x21
    ldr w8, [x3, #4]    // mov eax, [rcx + LITEM_X]
    mov w4, w10    // dst_h = fit_h
    mov w3, w1    // dst_w = fit_w
    mov w1, w8    // dst_x = item_x
    ldr x5, [x9]    // mov r9, [r10 + IMG_PIXELS]
    call fb_blit_image_scaled
    add x28, x28, #16
    b layout_paint.next_item
layout_paint.pbi_nr_tile:
    mov w1, #1    // no_repeat = 1
layout_paint.pbi_push:
// Stack args for fb_blit_image_tiled:
// [rsp+8]=src_w, [rsp+16]=src_h, [rsp+24]=origin_x, [rsp+32]=origin_y,
// [rsp+40]=flags, [rsp+48]=clip_y0, [rsp+56]=clip_y1
    ldr w4, [x20, #-64]
    str x4, [x28, #-8]!    // clip_y1
    ldr w4, [x20, #-60]
    str x4, [x28, #-8]!    // clip_y0
    str x1, [x28, #-8]!    // flags
    str x0, [x28, #-8]!    // origin_y
    str x8, [x28, #-8]!    // origin_x
    ldr w8, [x9, #20]    // mov eax, [r10 + IMG_HEIGHT]
    str x8, [x28, #-8]!    // src_h
    ldr w8, [x9, #16]    // mov eax, [r10 + IMG_WIDTH]
    str x8, [x28, #-8]!    // src_w
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr x5, [x9]    // mov r9, [r10 + IMG_PIXELS]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_blit_image_tiled
    add x28, x28, #56
    b layout_paint.next_item

layout_paint.paint_mask_image:
    ldr w8, [x3, #40]    // mov eax, [rcx + LITEM_LEN]  ; img_idx
    cmp w8, #0
    b.mi layout_paint.next_item
    ldr w15, [x19, #80]    // cmp eax, [rbx + BS_DOC + DOC_IMAGE_COUNT]
    cmp w8, w15
    b.hs layout_paint.next_item
    ldr x9, [x19, #72]    // mov r10, [rbx + BS_DOC + DOC_IMAGES_PTR]
    mov x13, #48    // imul rax, rax, IMG_SIZE
    mul x8, x8, x13
    add x9, x9, x8
    // cmp dword [r10 + IMG_VALID], 0
    ldr w14, [x9, #36]
    cbz w14, layout_paint.next_item
    // cmp qword [r10 + IMG_PIXELS], 0
    ldr x14, [x9]
    cbz x14, layout_paint.next_item
    stp x2, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    sub x28, x28, #8
    ldr w8, [x3, #20]    // mov eax, [rcx + LITEM_FG]  ; tint_argb
    ldr w3, [x3, #44]    // mov ecx, [rcx + LITEM_FLAGS]
    call lay_blend_opacity
    mov w10, w8    // final tint_argb
    add x28, x28, #8
    ldp x9, x2, [x28], #16
    ldr x3, [x28], #8
// fb_blit_alpha_mask(rdi=fb, rsi=x, rdx=screen_y, rcx=w, r8=h, r9=pixels,
//                    [rsp+8]=src_w, [rsp+16]=src_h, [rsp+24]=tint_argb)
    sub x28, x28, #32
    ldr w8, [x9, #16]    // mov eax, [r10 + IMG_WIDTH]
    str x8, [x28]    // src_w
    ldr w8, [x9, #20]    // mov eax, [r10 + IMG_HEIGHT]
    str x8, [x28, #8]    // src_h
    str x10, [x28, #16]    // tint_argb
    mov x0, x21    // fb
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
// edx = screen_y
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr x5, [x9]    // mov r9, [r10 + IMG_PIXELS]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    call fb_blit_alpha_mask
    add x28, x28, #32
    b layout_paint.next_item

layout_paint.paint_canvas:
    str x3, [x28, #-8]!    // [rsp+24] = LayoutItem*
    str x2, [x28, #-8]!    // [rsp+16] = screen_y
    sub x28, x28, #16    // [rsp+0]=pixels, [rsp+8]=cw, [rsp+12]=ch (16-byte aligned!)
    str xzr, [x28]
    str wzr, [x28, #8]
    str wzr, [x28, #12]
    ldrsw x0, [x3, #40]    // movsxd rdi, dword [rcx + LITEM_LEN]
    mov x1, x28
    add x2, x28, #8
    add x3, x28, #12
    call canvas_get_info
    cmp x8, #0
    b.mi layout_paint.pc_done
    ldr x5, [x28]
    cbz x5, layout_paint.pc_done
    ldr w9, [x28, #8]
    ldr w10, [x28, #12]
    cmp w9, #0
    b.le layout_paint.pc_done
    cmp w10, #0
    b.le layout_paint.pc_done
    ldr x3, [x28, #24]
    ldr w2, [x28, #16]
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    str x10, [x28, #-8]!    // [rsp+16] = src_h
    str x9, [x28, #-8]!    // [rsp+8]  = src_w
    call fb_blit_image_scaled
    add x28, x28, #16
layout_paint.pc_done:
    add x28, x28, #32
    b layout_paint.next_item

layout_paint.paint_mse_video:
    str x3, [x28, #-8]!    // [rsp+24] = LayoutItem*
    str x2, [x28, #-8]!    // [rsp+16] = screen_y
    sub x28, x28, #16    // [rsp+0]=pixels, [rsp+8]=vw, [rsp+12]=vh (16-byte aligned!)
    str xzr, [x28]
    str wzr, [x28, #8]
    str wzr, [x28, #12]
    ldr w0, [x3, #40]    // mov edi, [rcx + LITEM_LEN]  ; mse_id
    mov x1, x28
    add x2, x28, #8
    add x3, x28, #12
    call mse_get_video_frame
    cbz w8, layout_paint.pmse_fallback
    ldr x5, [x28]
    cbz x5, layout_paint.pmse_fallback
    ldr w9, [x28, #8]
    ldr w10, [x28, #12]
    cmp w9, #0
    b.le layout_paint.pmse_fallback
    cmp w10, #0
    b.le layout_paint.pmse_fallback
    ldr x3, [x28, #24]
    ldr w2, [x28, #16]
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    str x10, [x28, #-8]!    // [rsp+16] = src_h
    str x9, [x28, #-8]!    // [rsp+8]  = src_w
    call fb_blit_image_scaled
    add x28, x28, #16
    b layout_paint.pmse_done
layout_paint.pmse_fallback:
    ldr x3, [x28, #24]
    ldr w2, [x28, #16]
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    movz w5, #0x1827
    movk w5, #0xff11, lsl #16
    call fb_fill_rect
layout_paint.pmse_done:
    add x28, x28, #32
    b layout_paint.next_item

layout_paint.paint_input:
    str x3, [x28, #-8]!    // [rsp+8] = LayoutItem*
    str x2, [x28, #-8]!    // [rsp+0] = screen_y
// Outer rounded border ring (2px blue if focused, 1px light gray otherwise)
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    lsr w8, w8, #8
    and w8, w8, #0xff
    cbnz w8, layout_paint.pin_r_ok
    mov w8, #6
layout_paint.pin_r_ok:
    mov w9, w8    // radius
    movz w5, #0xd7de    // mov r9d, COL_BORDER_LIGHT
    movk w5, #0xffd0, lsl #16
    mov w10, #1    // inset = 1px
    ldr w8, [x3, #48]    // mov eax, [rcx + LITEM_NODE_IDX]
    ldr w15, [x19, #1588]    // cmp eax, [rbx + BS_FOCUSED_NODE]
    cmp w8, w15
    b.ne layout_paint.pin_chk_nobdr
    movz w5, #0x69da    // mov r9d, COL_INPUT_FOCUS
    movk w5, #0xff09, lsl #16
    mov w10, #2    // 2px focus ring
    b layout_paint.pin_outer
layout_paint.pin_chk_nobdr:
// Respect CSS border: none / border: 0 on <input> (avoids double border inside wrapper!)
    cmp w8, #0
    b.mi layout_paint.pin_outer
    stp x2, x3, [x28, #-16]!
    str x9, [x28, #-8]!
    mov w0, w8
    call css_get_ext
    ldp x9, x2, [x28], #16
    ldr x3, [x28], #8
    cbz x8, layout_paint.pin_outer
    ldr w0, [x8, #140]    // mov edi, [rax + CE_BDR_STYLE_MASK]
    tst w0, #0xf0    // explicit border-style set?
    b.eq layout_paint.pin_outer
    tst w0, #0xf    // any side solid?
    b.ne layout_paint.pin_outer
    ldr w0, [x8, #108]    // mov edi, [rax + CE_BT_W]
    ldr w15, [x8, #112]    // or edi, [rax + CE_BR_W]
    orr w0, w0, w15
    ldr w15, [x8, #116]    // or edi, [rax + CE_BB_W]
    orr w0, w0, w15
    ldr w15, [x8, #120]    // or edi, [rax + CE_BL_W]
    orr w0, w0, w15
    cbnz w0, layout_paint.pin_outer
    mov w10, #0    // border: none -> 0px inset, skip UA outer border!
    b layout_paint.pin_inner
layout_paint.pin_outer:
    stp x10, x9, [x28, #-16]!
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #16
    str x9, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    ldp x10, x9, [x28], #16

layout_paint.pin_inner:
// Inner rounded fill inset by r11d (respecting CSS background color!)
    ldr x3, [x28, #8]
    ldr w2, [x28]
    ldr w5, [x3, #24]    // mov r9d, [rcx + LITEM_BG]
    cbnz w5, layout_paint.pin_bg_ok
    mov w5, #-1    // mov r9d, COL_WHITE
layout_paint.pin_bg_ok:
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    add w1, w1, w10
    add w2, w2, w10
    ldr w8, [x3, #12]    // mov eax, [rcx + LITEM_W]
    sub w8, w8, w10
    sub w8, w8, w10
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    sub w4, w4, w10
    sub w4, w4, w10
    mov w3, w8
    sub w9, w9, #1
    cmp w9, #0
    b.pl layout_paint.pin_ir_ok
    mov w9, #0
layout_paint.pin_ir_ok:
    sub x28, x28, #16
    str x9, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Measure and draw input text (or placeholder)
    ldr x3, [x28, #8]
    ldr w2, [x28]
    ldr w9, [x3, #12]    // mov r10d, [rcx + LITEM_W]
    sub w9, w9, #20    // avail_px
    cmp w9, #16
    b.ge layout_paint.it_m_ok
    mov w9, #16
layout_paint.it_m_ok:
// Check live NODE_INPUT_BUF on DomNode
    ldr w8, [x3, #48]    // mov eax, [rcx + LITEM_NODE_IDX]
    cmp w8, #0
    b.mi layout_paint.inp_try_ph
    ldr w15, [x19, #32]    // cmp eax, [rbx + BS_DOC + DOC_NODE_COUNT]
    cmp w8, w15
    b.ge layout_paint.inp_try_ph
    ldr x10, [x19, #24]    // mov r11, [rbx + BS_DOC + DOC_NODES_PTR]
    cbz x10, layout_paint.inp_try_ph
    lsl x8, x8, #7
    add x16, x10, x8    // mov rsi, [r11 + rax + NODE_INPUT_BUF]
    ldr x1, [x16, #108]
    add x16, x10, x8    // mov r8d, [r11 + rax + NODE_INPUT_LEN]
    ldr w4, [x16, #116]
    cbz x1, layout_paint.inp_try_ph
    cmp w4, #0
    b.gt layout_paint.inp_clip_txt

layout_paint.inp_try_ph:
    ldr x1, [x3, #32]    // mov rsi, [rcx + LITEM_PTR]
    ldr w4, [x3, #40]    // mov r8d, [rcx + LITEM_LEN]
    mov w10, #0    // cursor_px = 0 (placeholder)
    cbz x1, layout_paint.inp_cursor
    cmp w4, #0
    b.le layout_paint.inp_cursor
    str x1, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x1
    mov w1, w4
    mov w2, #0
    mov w3, w9
    call lay_fit_text_len
    add x28, x28, #8
    ldr x1, [x28], #8
    cmp w8, #0
    b.le layout_paint.inp_cursor
    ldr x3, [x28, #8]
    ldr w2, [x28]
    mov x0, x21
    mov w4, w8
    ldr w8, [x3, #16]    // mov eax, [rcx + LITEM_H]
    cmp w8, #50
    b.ge layout_paint.inp_ph_top
    sub w8, w8, #16
    asr w8, w8, #1
    cmp w8, #3
    b.ge layout_paint.inp_ph_y
    mov w8, #3
    b layout_paint.inp_ph_y
layout_paint.inp_ph_top:
    mov w8, #8
layout_paint.inp_ph_y:
    add w2, w2, w8
    ldr w8, [x3, #4]    // mov eax, [rcx + LITEM_X]
    add w8, w8, #10
    mov x3, x1
    mov w1, w8
    movz w5, #0x6d76    // mov r9d, COL_TEXT_MUTED
    movk w5, #0xff65, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16
    mov w10, #0
    b layout_paint.inp_cursor

layout_paint.inp_clip_txt:
// Tail-scroll input text proportionally so end is always visible
    str x1, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x1
    mov w1, w4
    mov w2, #0
    mov w3, w9
    sub x4, x20, #84
    call lay_tail_fit_text
    add x28, x28, #8
    ldr x1, [x28], #8
    mov w4, w8    // vis_len
    ldr w8, [x20, #-84]
    add x1, x1, x8    // vis_ptr
    cmp w4, #0
    b.le layout_paint.inp_zero_cur

// Measure visible text width for exact cursor x
    stp x4, x1, [x28, #-16]!
    mov x0, x1
    mov w1, w4
    mov w2, #0
    call fb_measure_text
    mov w10, w8    // cursor_px
    ldp x4, x1, [x28], #16

    str x10, [x28, #-8]!
    sub x28, x28, #8
    ldr x3, [x28, #24]
    ldr w2, [x28, #16]
    ldr w8, [x3, #16]    // mov eax, [rcx + LITEM_H]
    cmp w8, #50
    b.ge layout_paint.inp_tx_top
    sub w8, w8, #16
    asr w8, w8, #1
    cmp w8, #3
    b.ge layout_paint.inp_tx_y
    mov w8, #3
    b layout_paint.inp_tx_y
layout_paint.inp_tx_top:
    mov w8, #8
layout_paint.inp_tx_y:
    add w2, w2, w8
    ldr w5, [x3, #20]    // mov r9d, [rcx + LITEM_FG]
    cbnz w5, layout_paint.inp_fg_ok
    movz w5, #0x2328    // mov r9d, COL_TEXT_DEFAULT
    movk w5, #0xff1f, lsl #16
layout_paint.inp_fg_ok:
    mov x0, x21
    ldr w8, [x3, #4]    // mov eax, [rcx + LITEM_X]
    add w8, w8, #10
    mov x3, x1
    mov w1, w8
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x10, [x28], #8
    b layout_paint.inp_cursor
layout_paint.inp_zero_cur:
    mov w10, #0

layout_paint.inp_cursor:
    ldr x3, [x28, #8]
    ldr w2, [x28]
    ldr w8, [x3, #48]    // mov eax, [rcx + LITEM_NODE_IDX]
    ldr w15, [x19, #1588]    // cmp eax, [rbx + BS_FOCUSED_NODE]
    cmp w8, w15
    b.ne layout_paint.inp_pop
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    add w1, w1, #10
    add w1, w1, w10
    add w2, w2, #8
    mov w3, #2
    mov w4, #18
    movz w5, #0x69da    // mov r9d, COL_INPUT_FOCUS
    movk w5, #0xff09, lsl #16
    call fb_fill_rect
layout_paint.inp_pop:
    add x28, x28, #16
    b layout_paint.next_item

layout_paint.paint_button:
    str x3, [x28, #-8]!    // [rsp+8] = LayoutItem*
    str x2, [x28, #-8]!    // [rsp+0] = screen_y
    ldr w8, [x3, #44]    // mov eax, [rcx + LITEM_FLAGS]
    lsr w8, w8, #8
    and w8, w8, #0xff
    cbnz w8, layout_paint.pbtn_r_ok
    mov w8, #6
layout_paint.pbtn_r_ok:
    mov w9, w8    // radius

// Light button gets crisp 1px rounded border
    ldr w14, [x3, #24]    // cmp dword [rcx + LITEM_BG], COL_BTN_LIGHT_BG
    movz w13, #0xf8fa
    movk w13, #0xfff6, lsl #16
    cmp w14, w13
    b.ne layout_paint.pbtn_solid
    str x9, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    movz w5, #0xd7de    // mov r9d, COL_BORDER_LIGHT
    movk w5, #0xffd0, lsl #16
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #16
    str x9, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    add x28, x28, #8
    ldr x9, [x28], #8

    ldr x3, [x28, #8]
    ldr w2, [x28]
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    add w1, w1, #1
    add w2, w2, #1
    ldr w8, [x3, #12]    // mov eax, [rcx + LITEM_W]
    sub w8, w8, #2
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    sub w4, w4, #2
    ldr w5, [x3, #24]    // mov r9d, [rcx + LITEM_BG]
    mov w3, w8
    sub w9, w9, #1
    cmp w9, #0
    b.pl layout_paint.pbtn_ir_ok
    mov w9, #0
layout_paint.pbtn_ir_ok:
    sub x28, x28, #16
    str x9, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    b layout_paint.pbtn_txt

layout_paint.pbtn_solid:
    mov x0, x21
    ldr w1, [x3, #4]    // mov esi, [rcx + LITEM_X]
    ldr w4, [x3, #16]    // mov r8d, [rcx + LITEM_H]
    ldr w5, [x3, #24]    // mov r9d, [rcx + LITEM_BG]
    ldr w3, [x3, #12]    // mov ecx, [rcx + LITEM_W]
    sub x28, x28, #16
    str x9, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

layout_paint.pbtn_txt:
    ldr x3, [x28, #8]
// Measure styled label width for pixel-perfect centering!
    ldr w9, [x3, #28]    // mov r10d, [rcx + LITEM_TEXT_STYLE]
    ldr x0, [x3, #32]    // mov rdi, [rcx + LITEM_PTR]
    ldr w1, [x3, #40]    // mov esi, [rcx + LITEM_LEN]
    mov w2, #16
    mov w3, w9
    str x9, [x28, #-8]!
    sub x28, x28, #8
    call fb_measure_text_styled
    add x28, x28, #8
    ldr x9, [x28], #8
    ldr x3, [x28, #8]
    ldr w2, [x28]
    ldr w1, [x3, #12]    // mov esi, [rcx + LITEM_W]
    sub w1, w1, w8
    asr w1, w1, #1
    cmp w1, #0
    b.pl layout_paint.pbtn_xok
    mov w1, #0
layout_paint.pbtn_xok:
    ldr w15, [x3, #4]    // add esi, [rcx + LITEM_X]
    add w1, w1, w15
    ldr w8, [x3, #16]    // mov eax, [rcx + LITEM_H]
    sub w8, w8, #16
    asr w8, w8, #1
    cmp w8, #2
    b.ge layout_paint.pbtn_yok
    mov w8, #2
layout_paint.pbtn_yok:
    add w2, w2, w8
    mov x0, x21
    ldr w4, [x3, #40]    // mov r8d, [rcx + LITEM_LEN]
    ldr w5, [x3, #20]    // mov r9d, [rcx + LITEM_FG]
    ldr x3, [x3, #32]    // mov rcx, [rcx + LITEM_PTR]
    sub x28, x28, #16
    mov x14, #16
    str x14, [x28]
    str x9, [x28, #8]
    call fb_draw_text_styled
    add x28, x28, #16
    add x28, x28, #16

layout_paint.next_item:
    add w23, w23, #1
    b layout_paint.item_loop

layout_paint.pass_next:
// Reset clip stack at end of every stacking pass
    sub x16, x20, #440
    ldr w14, [x16]
    cbz w14, layout_paint.pn_inc
    sub x16, x20, #440
    str wzr, [x16]
    mov x0, x21
    call fb_clear_clip
layout_paint.pn_inc:
    ldr w14, [x20, #-108]
    add w14, w14, #1
    str w14, [x20, #-108]
    ldr w14, [x20, #-108]
    cmp w14, #4
    b.lt layout_paint.pass_loop

layout_paint.after_items:
    sub x16, x20, #440
    ldr w14, [x16]
    cbz w14, layout_paint.after_clip_reset
    sub x16, x20, #440
    str wzr, [x16]
    mov x0, x21
    call fb_clear_clip
layout_paint.after_clip_reset:
// ------------------------------------------------------------------------
// Crash Recovery Banner (when isolated tab renderer crashed!)
// ------------------------------------------------------------------------
    // cmp dword [rbx + BS_RENDERER_CRASHED], 0
    ldr w14, [x19, #3984]
    cbz w14, layout_paint.after_crash_banner
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #32    // banner_w = FB_WIDTH - 32
    cmp w22, #160
    b.ge layout_paint.cb_w_ok
    mov w22, #160
layout_paint.cb_w_ok:
    ldr w23, [x20, #-60]
    add w23, w23, #12    // banner_y = vp_y0 + 12

// Outer crimson border (r=8)
    mov x0, x21
    mov w1, #15
    sub w2, w23, #1
    add w3, w22, #2
    mov w4, #50
    movz w5, #0x5149
    movk w5, #0xfff8, lsl #16
    sub x28, x28, #16
    mov x14, #8
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Inner dark crimson-slate body (r=7)
    mov x0, x21
    mov w1, #16
    mov w2, w23
    mov w3, w22
    mov w4, #48
    movz w5, #0x1117
    movk w5, #0xff2d, lsl #16
    sub x28, x28, #16
    mov x14, #7
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Bright amber left accent stripe
    mov x0, x21
    mov w1, #16
    add w2, w23, #4
    mov w3, #5
    mov w4, #40
    movz w5, #0x9922    // mov r9d, COL_CHROME_WARN
    movk w5, #0xffd2, lsl #16
    call fb_fill_rect

// Banner message text
    adrp x0, str_crash_banner
    add x0, x0, :lo12:str_crash_banner
    mov w1, #77
    mov w2, #1    // mov edx, LFLAG_BOLD
    sub w3, w22, #32
    call lay_fit_text_len
    cmp w8, #0
    b.le layout_paint.after_crash_banner
    mov x0, x21
    mov w1, #32
    add w2, w23, #16
    adrp x3, str_crash_banner
    add x3, x3, :lo12:str_crash_banner
    mov w4, w8
    mov w5, #-6732
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

layout_paint.after_crash_banner:
// Chrome Box-Model DOM Picker Overlay (when BS_PICKER_ACTIVE != 0)
    // cmp dword [rbx + BS_PICKER_ACTIVE], 0
    ldr w14, [x19, #4048]
    cbz w14, layout_paint.after_picker_ovl
    mov x0, x19
    ldr w1, [x20, #-60]    // vp_y0
    ldr w2, [x20, #-64]
    sub w2, w2, w1    // vp_h
    call devtools_paint_picker_overlay
layout_paint.after_picker_ovl:
// ------------------------------------------------------------------------
// Floating Ctrl+F Find Bar (top-right of viewport when BS_FIND_OPEN != 0)
// ------------------------------------------------------------------------
    // cmp dword [rbx + BS_FIND_OPEN], 0
    ldr w14, [x19, #3820]
    cbz w14, layout_paint.after_find_bar
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #338    // bar_x = FB_WIDTH - 320 - 18
    cmp w22, #12
    b.ge layout_paint.fbx_ok
    mov w22, #12
layout_paint.fbx_ok:
    ldr w23, [x20, #-60]
    add w23, w23, #10    // bar_y = vp_y0 + 10

// Outer accent border pill (322 x 36, r=9)
    mov x0, x21
    sub w1, w22, #1
    sub w2, w23, #1
    mov w3, #322
    mov w4, #36
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #9
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Inner dark pill (320 x 34, r=8)
    mov x0, x21
    mov w1, w22
    mov w2, w23
    mov w3, #320
    mov w4, #34
    movz w5, #0x242b    // mov r9d, COL_CHROME_TOP_BG
    movk w5, #0xff1e, lsl #16
    sub x28, x28, #16
    mov x14, #8
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Draw "Find: " label
    mov x0, x21
    add w1, w22, #12
    add w2, w23, #9
    adrp x3, str_find_lbl
    add x3, x3, :lo12:str_find_lbl
    mov w4, #6
    movz w5, #0x949e    // mov r9d, COL_CHROME_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

// Format match count "<idx+1>/<cnt>" or "0/0" into [rbp - 432]
    sub x24, x20, #432
    ldr w14, [x19, #3832]    // cmp dword [rbx + BS_FIND_MATCH_CNT], 0
    cmp w14, #0
    b.gt layout_paint.fmt_find_nz
    movz w14, #0x2f30
    movk w14, #0x30, lsl #16
    str w14, [x24]
    mov w3, #3
    b layout_paint.draw_find_cnt
layout_paint.fmt_find_nz:
    ldr w8, [x19, #3828]    // mov eax, [rbx + BS_FIND_MATCH_IDX]
    add w8, w8, #1
    mov w0, w8
    mov x1, x24
    call u64_to_dec
    mov x3, x8
    mov w14, #47
    strb w14, [x24, x3]
    add x3, x3, #1
    str x3, [x28, #-8]!
    ldr w0, [x19, #3832]    // mov edi, [rbx + BS_FIND_MATCH_CNT]
    add x1, x24, x3
    call u64_to_dec
    ldr x3, [x28], #8
    add x3, x3, x8
layout_paint.draw_find_cnt:
    str x3, [x28, #-8]!
    mov x0, x24
    mov w1, w3
    mov w2, #0
    call fb_measure_text
    ldr x3, [x28], #8
    mov w1, w22
    add w1, w1, #308
    sub w1, w1, w8    // right-aligned x inside bar
    mov x0, x21
    add w2, w23, #9
    mov w4, w3
    mov x3, x24
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    ldr w14, [x19, #3832]    // cmp dword [rbx + BS_FIND_MATCH_CNT], 0
    cmp w14, #0
    b.gt layout_paint.fc_col_ok
    movz w5, #0x949e    // mov r9d, COL_CHROME_MUTED
    movk w5, #0xff8b, lsl #16
layout_paint.fc_col_ok:
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

// Draw query string (tail-fitted to 180px) + blue caret
    mov w24, #0    // query_w = 0
    ldr w8, [x19, #3824]    // mov eax, [rbx + BS_FIND_LEN]
    cmp w8, #0
    b.le layout_paint.find_caret
    add x0, x19, #3840    // lea rdi, [rbx + BS_FIND_BUF]
    mov w1, w8
    mov w2, #0
    mov w3, #180
    sub x4, x20, #84
    call lay_tail_fit_text
    cmp w8, #0
    b.le layout_paint.find_caret
    mov w4, w8    // vis_len
    add x3, x19, #3840    // lea rcx, [rbx + BS_FIND_BUF]
    ldr w8, [x20, #-84]
    add x3, x3, x8
    mov x0, x21
    add w1, w22, #54
    add w2, w23, #9
    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16
    mov w24, w8    // exact drawn width

layout_paint.find_caret:
    mov x0, x21
    add w1, w22, #55
    add w1, w1, w24
    add w2, w23, #8
    mov w3, #2
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

layout_paint.after_find_bar:
// ------------------------------------------------------------------------
// Vertical Scrollbar (if LAY_CONTENT_H > vp_h)
// ------------------------------------------------------------------------
    ldr w22, [x20, #-64]
    ldr w15, [x20, #-60]    // vp_h
    sub w22, w22, w15
    ldr w23, [x19, #320]    // mov r14d, [rbx + BS_LAYOUT + LAY_CONTENT_H]
    cmp w23, w22
    b.le layout_paint.paint_chrome

// Scrollbar track
    mov x0, x21
    ldr w1, [x21, #16]    // mov esi, [r12 + FB_WIDTH]
    sub w1, w1, #8
    ldr w2, [x20, #-60]
    add w2, w2, #2
    mov w3, #6
    sub w4, w22, #4
    movz w5, #0xecef    // mov r9d, COL_SCROLL_TRACK
    movk w5, #0xffea, lsl #16
    call fb_fill_rect

// Thumb height = max(24, vp_h * vp_h / content_h)
    mov w8, w22
    mul w8, w22, w8
    mov w2, #0
    mov w15, w23
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w8, #24
    b.ge layout_paint.th_ok
    mov w8, #24
layout_paint.th_ok:
    cmp w8, w22
    b.le layout_paint.th_cap
    mov w8, w22
layout_paint.th_cap:
    mov w24, w8    // thumb_h

// Thumb y = vp_y0 + 2 + scroll_y * (vp_h - 4 - thumb_h) / max(1, content_h - vp_h)
    mov w3, w23
    sub w3, w3, w22    // max_scroll
    cmp w3, #1
    b.ge layout_paint.ms_ok
    mov w3, #1
layout_paint.ms_ok:
    ldr w8, [x19, #1584]    // mov eax, [rbx + BS_SCROLL_Y]
    cmp w8, #0
    b.pl layout_paint.sy_pos
    mov w8, #0
layout_paint.sy_pos:
    cmp w8, w3
    b.le layout_paint.sy_cap
    mov w8, w3
layout_paint.sy_cap:
    mov w2, w22
    sub w2, w2, #4
    sub w2, w2, w24
    cmp w2, #0
    b.pl layout_paint.sp_ok
    mov w2, #0
layout_paint.sp_ok:
    mul x8, x2, x8
    mov w2, #0
    udiv x12, x8, x3    // offset in track
    msub x2, x12, x3, x8
    mov x8, x12
    ldr w15, [x20, #-60]
    add w8, w8, w15
    add w8, w8, #2

    mov x0, x21
    ldr w1, [x21, #16]    // mov esi, [r12 + FB_WIDTH]
    sub w1, w1, #8
    mov w2, w8
    mov w3, #6
    mov w4, w24
    movz w5, #0x949e    // mov r9d, COL_SCROLL_THUMB
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    mov x14, #3
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// ------------------------------------------------------------------------
// Browser Chrome (Row 0 Multi-Tab Strip + Row 1 Toolbar + DevTools + Bottom HUD)
// Drawn AFTER page content so scrolled content clips cleanly at bar edges!
// ------------------------------------------------------------------------
layout_paint.paint_chrome:
    ldr w14, [x20, #-56]
    cbz w14, layout_paint.done

// === Row 0: Multi-Tab Strip (y = 0..30, bg #0D1117) ===
    mov x0, x21
    mov w1, #0
    mov w2, #0
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #30    // mov r8d, CHROME_TAB_H
    movz w5, #0x1117    // mov r9d, COL_CHROME_TAB_BG
    movk w5, #0xff0d, lsl #16
    call fb_fill_rect

    ldr w8, [x19, #3536]    // mov eax, [rbx + BS_TAB_COUNT]
    cmp w8, #1
    b.ge layout_paint.tc_min_ok
    mov w8, #1
layout_paint.tc_min_ok:
    cmp w8, #8    // cmp eax, MAX_TABS
    b.le layout_paint.tc_max_ok
    mov w8, #8    // mov eax, MAX_TABS
layout_paint.tc_max_ok:
    str w8, [x20, #-88]    // tab_count

    ldr w3, [x19, #3540]    // mov ecx, [rbx + BS_ACTIVE_TAB]
    cmp w3, #0
    b.pl layout_paint.at_min_ok
    mov w3, #0
layout_paint.at_min_ok:
    cmp w3, w8
    b.lt layout_paint.at_max_ok
    sub w3, w8, #1
layout_paint.at_max_ok:
    str w3, [x20, #-92]    // active_tab

    ldr w0, [x21, #16]    // mov edi, [r12 + FB_WIDTH]
    mov w1, w8
    call chrome_tab_width
    str w8, [x20, #-96]    // tab_w

    str wzr, [x20, #-100]    // t = 0
layout_paint.tab_loop:
    ldr w22, [x20, #-100]
    ldr w15, [x20, #-88]
    cmp w22, w15
    b.ge layout_paint.tab_plus

// tx = 8 + t * tab_w, pill_w = tab_w - 4
    mov w8, w22
    ldr w14, [x20, #-96]
    mul w8, w14, w8
    add w8, w8, #8
    str w8, [x20, #-104]    // tab_x
    ldr w23, [x20, #-96]
    sub w23, w23, #4    // pill_w

    ldr w15, [x20, #-92]
    cmp w22, w15
    b.ne layout_paint.tab_inactive

// Active tab: #1E242B rounded top merged into toolbar + #58A6FF 2px top bar
    mov x0, x21
    mov w1, w8
    mov w2, #4
    mov w3, w23
    mov w4, #26
    movz w5, #0x242b    // mov r9d, COL_CHROME_TOP_BG
    movk w5, #0xff1e, lsl #16
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

    mov x0, x21
    ldr w1, [x20, #-104]
    mov w2, #22
    mov w3, w23
    mov w4, #8
    movz w5, #0x242b    // mov r9d, COL_CHROME_TOP_BG
    movk w5, #0xff1e, lsl #16
    call fb_fill_rect

    mov x0, x21
    ldr w1, [x20, #-104]
    add w1, w1, #4
    mov w2, #4
    sub w3, w23, #8
    mov w4, #2
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect
    movz w24, #0xedf3    // mov r15d, COL_CHROME_TEXT
    movk w24, #0xffe6, lsl #16
    b layout_paint.tab_title

layout_paint.tab_inactive:
    mov x0, x21
    mov w1, w8
    mov w2, #5
    mov w3, w23
    mov w4, #23
    movz w5, #0x1b22    // mov r9d, COL_CHROME_TAB_IN
    movk w5, #0xff16, lsl #16
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    movz w24, #0x949e    // mov r15d, COL_CHROME_MUTED
    movk w24, #0xff8b, lsl #16

layout_paint.tab_title:
// Resolve title ptr/len for tab t
    mov w1, #0
    mov w3, #0
    ldr w15, [x20, #-92]
    cmp w22, w15
    b.ne layout_paint.tt_from_tabs
    ldr w8, [x19, #64]    // mov eax, [rbx + BS_DOC + DOC_TITLE_LEN]
    cmp w8, #0
    b.le layout_paint.tt_from_tabs
    ldr x2, [x19, #56]    // mov rdx, [rbx + BS_DOC + DOC_TITLE_PTR]
    cbz x2, layout_paint.tt_from_tabs
    mov x1, x2
    mov w3, w8
    b layout_paint.tt_have

layout_paint.tt_from_tabs:
    ldr x2, [x19, #3544]    // mov rdx, [rbx + BS_TABS_PTR]
    cbz x2, layout_paint.tt_fallback_url
    sxtw x8, w22
    mov x13, #1536    // imul rax, TAB_SIZE
    mul x8, x8, x13
    add x2, x2, x8    // TabInfo*
    ldr w8, [x2, #64]    // mov eax, [rdx + TAB_TITLE_LEN]
    cmp w8, #0
    b.le layout_paint.tt_tab_url
    add x1, x2, #68    // lea rsi, [rdx + TAB_TITLE]
    mov w3, w8
    b layout_paint.tt_have
layout_paint.tt_tab_url:
    ldr w8, [x2, #60]    // mov eax, [rdx + TAB_URL_LEN]
    cmp w8, #0
    b.le layout_paint.tt_default
    add x1, x2, #192    // lea rsi, [rdx + TAB_URL]
    mov w3, w8
    b layout_paint.tt_have

layout_paint.tt_fallback_url:
    ldr w8, [x19, #1596]    // mov eax, [rbx + BS_URL_LEN]
    cmp w8, #0
    b.le layout_paint.tt_default
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    mov w3, w8
    b layout_paint.tt_have

layout_paint.tt_default:
    adrp x1, str_new_tab
    add x1, x1, :lo12:str_new_tab
    mov w3, #7

layout_paint.tt_have:
// Max title width = pill_w - (tab_count > 1 ? 34 : 18)
    mov w8, w23
    sub w8, w8, #18
    ldr w14, [x20, #-88]
    cmp w14, #1
    b.le layout_paint.tt_max_ok
    sub w8, w8, #16
layout_paint.tt_max_ok:
    str x1, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x1
    mov w1, w3
    mov w2, #0
    mov w3, w8
    call lay_fit_text_len
    add x28, x28, #8
    ldr x1, [x28], #8
    cmp w8, #0
    b.le layout_paint.tab_close_x

    mov x0, x21
    mov x3, x1
    ldr w1, [x20, #-104]
    add w1, w1, #10
    mov w2, #9
    mov w4, w8
    mov w5, w24
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

layout_paint.tab_close_x:
    ldr w14, [x20, #-88]
    cmp w14, #1
    b.le layout_paint.tab_next
    mov x0, x21
    ldr w1, [x20, #-104]
    ldr w15, [x20, #-96]
    add w1, w1, w15
    sub w1, w1, #22
    mov w2, #9
    adrp x3, str_close_lbl
    add x3, x3, :lo12:str_close_lbl
    mov w4, #1
    movz w5, #0x949e    // mov r9d, COL_CHROME_MUTED
    movk w5, #0xff8b, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

layout_paint.tab_next:
    ldr w14, [x20, #-100]
    add w14, w14, #1
    str w14, [x20, #-100]
    b layout_paint.tab_loop

// [+] New Tab button right after last tab
layout_paint.tab_plus:
    ldr w8, [x20, #-88]
    ldr w14, [x20, #-96]
    mul w8, w14, w8
    add w8, w8, #10    // plus_x = 8 + tab_count * tab_w + 2
    mov w22, w8
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    sub w3, w3, #28
    cmp w22, w3
    b.gt layout_paint.row1_toolbar

    mov x0, x21
    mov w1, w22
    mov w2, #5
    mov w3, #24
    mov w4, #22
    movz w5, #0x1b22    // mov r9d, COL_CHROME_TAB_IN
    movk w5, #0xff16, lsl #16
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

    mov x0, x21
    add w1, w22, #8
    mov w2, #8
    adrp x3, str_plus_lbl
    add x3, x3, :lo12:str_plus_lbl
    mov w4, #1
    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// === Row 1: Navigation Toolbar (y = 30..74, bg #1E242B) ===
layout_paint.row1_toolbar:
    mov x0, x21
    mov w1, #0
    mov w2, #30    // mov edx, CHROME_TAB_H
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #44    // mov r8d, CHROME_TOP_H
    movz w5, #0x242b    // mov r9d, COL_CHROME_TOP_BG
    movk w5, #0xff1e, lsl #16
    call fb_fill_rect

// Bottom 1px border of header at y = 73
    mov x0, x21
    mov w1, #0
    mov w2, #73    // mov edx, CHROME_HEADER_H - 1
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, COL_CHROME_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Back button [<] at (10, 38, 30, 28)
    mov x0, x21
    mov w1, #10
    mov w2, #38
    mov w3, #30
    mov w4, #28
    movz w5, #0x333b    // mov r9d, COL_CHROME_BTN_BG
    movk w5, #0xff2d, lsl #16
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    ldr w14, [x19, #1656]    // cmp dword [rbx + BS_HIST_POS], 0
    cmp w14, #0
    b.gt layout_paint.back_col_ok
    movz w5, #0x7681    // mov r9d, COL_CHROME_DIM
    movk w5, #0xff6e, lsl #16
layout_paint.back_col_ok:
    mov x0, x21
    mov w1, #21
    mov w2, #44
    adrp x3, str_back_lbl
    add x3, x3, :lo12:str_back_lbl
    mov w4, #1
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Forward button [>] at (46, 38, 30, 28)
    mov x0, x21
    mov w1, #46
    mov w2, #38
    mov w3, #30
    mov w4, #28
    movz w5, #0x333b    // mov r9d, COL_CHROME_BTN_BG
    movk w5, #0xff2d, lsl #16
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    ldr w8, [x19, #1656]    // mov eax, [rbx + BS_HIST_POS]
    add w8, w8, #1
    ldr w15, [x19, #1660]    // cmp eax, [rbx + BS_HIST_COUNT]
    cmp w8, w15
    b.lt layout_paint.fwd_col_ok
    movz w5, #0x7681    // mov r9d, COL_CHROME_DIM
    movk w5, #0xff6e, lsl #16
layout_paint.fwd_col_ok:
    mov x0, x21
    mov w1, #57
    mov w2, #44
    adrp x3, str_fwd_lbl
    add x3, x3, :lo12:str_fwd_lbl
    mov w4, #1
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// Rounded Pill URL Bar at (86, 37, FB_WIDTH - 156, 30), radius 14
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #156    // url_bar_w
    cmp w22, #64
    b.ge layout_paint.ubw_ok
    mov w22, #64
layout_paint.ubw_ok:
// Outer rounded border ring (1px)
    movz w5, #0x363d    // mov r9d, COL_CHROME_BORDER
    movk w5, #0xff30, lsl #16
    // cmp dword [rbx + BS_URL_FOCUSED], 0
    ldr w14, [x19, #1592]
    cbz w14, layout_paint.ub_ring
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
layout_paint.ub_ring:
    mov x0, x21
    mov w1, #85
    mov w2, #36
    add w3, w22, #2
    mov w4, #32
    sub x28, x28, #16
    mov x14, #15
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Inner dark pill
    mov x0, x21
    mov w1, #86
    mov w2, #37
    mov w3, w22
    mov w4, #30
    movz w5, #0x1117    // mov r9d, COL_CHROME_URL_BG
    movk w5, #0xff0d, lsl #16
    sub x28, x28, #16
    mov x14, #14
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

// Security badge inside left edge of URL pill when BS_USED_TLS != 0
    mov w23, #100    // url text start x
    // cmp dword [rbx + BS_USED_TLS], 0
    ldr w14, [x19, #1608]
    cbz w14, layout_paint.url_text
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.tls_unver_badge

// Green X.509 verified pill
    mov x0, x21
    mov w1, #92
    mov w2, #41
    mov w3, #56
    mov w4, #22
    movz w5, #0x8636    // mov r9d, COL_CHROME_TLS_BG
    movk w5, #0xff23, lsl #16
    sub x28, x28, #16
    mov x14, #10
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    mov x0, x21
    mov w1, #99
    mov w2, #44
    adrp x3, str_x509_badge
    add x3, x3, :lo12:str_x509_badge
    mov w4, #5
    mov w5, #-1    // mov r9d, COL_WHITE
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    mov w23, #158
    b layout_paint.url_text

layout_paint.tls_unver_badge:
    mov x0, x21
    mov w1, #92
    mov w2, #41
    mov w3, #36
    mov w4, #22
    movz w5, #0x6a03    // mov r9d, COL_CHROME_TLS_WARN
    movk w5, #0xff9e, lsl #16
    sub x28, x28, #16
    mov x14, #10
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
    mov x0, x21
    mov w1, #99
    mov w2, #44
    adrp x3, str_tls_badge
    add x3, x3, :lo12:str_tls_badge
    mov w4, #3
    mov w5, #-1    // mov r9d, COL_WHITE
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    mov w23, #136

layout_paint.url_text:
// Available px inside URL pill = 86 + url_bar_w - r14d - 14
    mov w8, #86
    add w8, w8, w22
    sub w8, w8, w23
    sub w8, w8, #14
    cmp w8, #16
    b.ge layout_paint.uav_ok
    mov w8, #16
layout_paint.uav_ok:
    mov w3, w8    // avail_px
    mov w24, #0    // cursor_px = 0
    ldr w8, [x19, #1596]    // mov eax, [rbx + BS_URL_LEN]
    cmp w8, #0
    b.le layout_paint.url_cursor

    // cmp dword [rbx + BS_URL_FOCUSED], 0
    ldr w14, [x19, #1592]
    cbz w14, layout_paint.url_fit_left

// Focused: tail-scroll URL proportionally
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    mov w1, w8
    mov w2, #0
    sub x4, x20, #84
    call lay_tail_fit_text
    mov w4, w8    // vis_len
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]
    ldr w8, [x20, #-84]
    add x1, x1, x8
    b layout_paint.url_draw

layout_paint.url_fit_left:
    add x0, x19, #1672    // lea rdi, [rbx + BS_URL_BUF]
    mov w1, w8
    mov w2, #0
    call lay_fit_text_len
    mov w4, w8
    add x1, x19, #1672    // lea rsi, [rbx + BS_URL_BUF]

layout_paint.url_draw:
    cmp w4, #0
    b.le layout_paint.url_cursor
    stp x4, x1, [x28, #-16]!
    mov x0, x1
    mov w1, w4
    mov w2, #0
    call fb_measure_text
    mov w24, w8    // cursor_px
    ldp x4, x1, [x28], #16

    mov x0, x21
    mov x3, x1
    mov w1, w23
    mov w2, #44
    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

layout_paint.url_cursor:
    // cmp dword [rbx + BS_URL_FOCUSED], 0
    ldr w14, [x19, #1592]
    cbz w14, layout_paint.f12_btn
    mov x0, x21
    mov w1, w23
    add w1, w1, w24
    add w1, w1, #1
    mov w2, #43
    mov w3, #2
    mov w4, #18
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    call fb_fill_rect

// [MV3: N] Active Manifest V3 Extension Shield Badge (left of F12 button when BS_EXT_LOADED > 0)
layout_paint.f12_btn:
    // cmp dword [rbx + BS_EXT_LOADED], 0
    ldr w14, [x19, #4040]
    cbz w14, layout_paint.f12_btn_go
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #148    // 80px wide badge right next to F12!
    mov x0, x21
    mov w1, w22
    mov w2, #38
    mov w3, #78
    mov w4, #28
    movz w5, #0x6feb
    movk w5, #0xff1f, lsl #16
    // cmp dword [rbx + BS_EXT_BLOCKED], 0
    ldr w14, [x19, #4044]
    cbz w14, layout_paint.mv3_bg_draw
    movz w5, #0x8636    // emerald green when actively blocking trackers!
    movk w5, #0xff23, lsl #16
layout_paint.mv3_bg_draw:
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16
// Format "MV3:<N>" into stack buffer
    sub x28, x28, #32
    movz w14, #0x564d
    movk w14, #0x3a33, lsl #16
    str w14, [x28]
    ldr w8, [x19, #4044]    // mov eax, [rbx + BS_EXT_BLOCKED]
    mov x0, x8
    add x1, x28, #4
    call u64_to_dec
    add w4, w8, #4
    mov x0, x21
    add w1, w22, #10
    mov w2, #44
    mov x3, x28
    mov w5, #-1    // mov r9d, COL_WHITE
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #32

layout_paint.f12_btn_go:
    ldr w22, [x21, #16]    // mov r13d, [r12 + FB_WIDTH]
    sub w22, w22, #62
    movz w5, #0x333b    // mov r9d, COL_CHROME_BTN_BG
    movk w5, #0xff2d, lsl #16
    movz w23, #0xedf3    // mov r14d, COL_CHROME_TEXT
    movk w23, #0xffe6, lsl #16
    // cmp dword [rbx + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x19, #3492]
    cbz w14, layout_paint.f12_draw
    movz w5, #0x6feb    // mov r9d, COL_CHROME_F12_ON
    movk w5, #0xff1f, lsl #16
    mov w23, #-1    // mov r14d, COL_WHITE
layout_paint.f12_draw:
    mov x0, x21
    mov w1, w22
    mov w2, #38
    mov w3, #52
    mov w4, #28
    sub x28, x28, #16
    mov x14, #6
    str x14, [x28]
    call fb_fill_rounded_rect_r
    add x28, x28, #16

    adrp x0, str_f12_lbl
    add x0, x0, :lo12:str_f12_lbl
    mov w1, #3
    mov w2, #1    // mov edx, LFLAG_BOLD
    call fb_measure_text
    mov w1, #52
    sub w1, w1, w8
    asr w1, w1, #1
    add w1, w1, w22
    mov x0, x21
    mov w2, #44
    adrp x3, str_f12_lbl
    add x3, x3, :lo12:str_f12_lbl
    mov w4, #3
    mov w5, w23
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16

// === Split-Pane DevTools Drawer (when BS_DEVTOOLS_OPEN != 0) ===
    // cmp dword [rbx + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x19, #3492]
    cbz w14, layout_paint.bot_bar
    mov x0, x19
    call devtools_paint

// === Bottom Live Telemetry Status Bar (y = FB_HEIGHT - 26 .. FB_HEIGHT) ===
layout_paint.bot_bar:
    ldr w22, [x21, #20]    // mov r13d, [r12 + FB_HEIGHT]
    sub w22, w22, #26    // sub r13d, CHROME_BOT_H  ; bot_y

    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    mov w4, #26    // mov r8d, CHROME_BOT_H
    movz w5, #0x1b22    // mov r9d, COL_CHROME_BOT_BG
    movk w5, #0xff16, lsl #16
    call fb_fill_rect

// Top 1px border of status bar
    mov x0, x21
    mov w1, #0
    mov w2, w22
    ldr w3, [x21, #16]    // mov ecx, [r12 + FB_WIDTH]
    movz w4, #0x363d    // mov r8d, COL_CHROME_BORDER
    movk w4, #0xff30, lsl #16
    call fb_draw_hline

// Format live telemetry string into [rbp - 384]
    sub x8, x20, #384
    str x8, [x20, #-80]    // cur_ptr

// 1) "<elf_kb> KB ELF | "
    ldr x8, [x19, #1640]    // mov rax, [rbx + BS_ELF_SIZE]
    lsr x8, x8, #10    // / 1024
    mov x0, x8
    ldr x1, [x20, #-80]
    call u64_to_dec
    ldr x14, [x20, #-80]
    add x14, x14, x8
    str x14, [x20, #-80]
    sub x0, x20, #80
    adrp x1, str_kb_elf
    add x1, x1, :lo12:str_kb_elf
    mov w2, #10
    call append_bytes

// 2) "<boot_us> us boot | " when < 1000 us, else "<boot_ms.1> ms boot | "
    ldr x8, [x19, #1624]    // mov rax, [rbx + BS_BOOT_US]
    cmp x8, #1000
    b.hs layout_paint.boot_ms
    mov x0, x8
    ldr x1, [x20, #-80]
    call u64_to_dec
    ldr x14, [x20, #-80]
    add x14, x14, x8
    str x14, [x20, #-80]
    sub x0, x20, #80
    adrp x1, str_us_boot
    add x1, x1, :lo12:str_us_boot
    mov w2, #11
    call append_bytes
    b layout_paint.boot_done
layout_paint.boot_ms:
    mov w2, #0
    mov w3, #100
    udiv x12, x8, x3
    msub x2, x12, x3, x8
    mov x8, x12
    sub x0, x20, #80
    mov x1, x8
    call append_fixed1
    sub x0, x20, #80
    adrp x1, str_ms_boot
    add x1, x1, :lo12:str_ms_boot
    mov w2, #11
    call append_bytes
layout_paint.boot_done:

// 3) "<rss_mb.1> MB RSS | "
    ldr x8, [x19, #1648]    // mov rax, [rbx + BS_RSS_KB]
    mov x13, #10
    mul x8, x8, x13
    lsr x8, x8, #10
    sub x0, x20, #80
    mov x1, x8
    call append_fixed1
    sub x0, x20, #80
    adrp x1, str_mb_rss
    add x1, x1, :lo12:str_mb_rss
    mov w2, #10
    call append_bytes

// 4) TLS / Post-Quantum X25519MLKEM768 / HTTP/3 / HTTP/2 / X.509 / HTTP status
    // cmp dword [rbx + BS_USED_TLS], 0
    ldr w14, [x19, #1608]
    cbz w14, layout_paint.t_http
    // cmp dword [rbx + BS_USED_PQ], 0
    ldr w14, [x19, #3972]
    cbnz w14, layout_paint.t_pq
    // cmp dword [rbx + BS_USED_H3], 0
    ldr w14, [x19, #3808]
    cbnz w14, layout_paint.t_tls_h3
    // cmp dword [rbx + BS_USED_H2], 0
    ldr w14, [x19, #3480]
    cbnz w14, layout_paint.t_tls_h2
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.t_tls_unver
    sub x0, x20, #80
    adrp x1, str_tls_x509_ok
    add x1, x1, :lo12:str_tls_x509_ok
    mov w2, #18
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_pq:
    // cmp dword [rbx + BS_USED_H3], 0
    ldr w14, [x19, #3808]
    cbnz w14, layout_paint.t_pq_h3
    // cmp dword [rbx + BS_USED_H2], 0
    ldr w14, [x19, #3480]
    cbnz w14, layout_paint.t_pq_h2
    sub x0, x20, #80
    adrp x1, str_pq_h1_ok
    add x1, x1, :lo12:str_pq_h1_ok
    mov w2, #28
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_pq_h3:
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.t_pq_h3_u
    sub x0, x20, #80
    adrp x1, str_pq_h3_ok
    add x1, x1, :lo12:str_pq_h3_ok
    mov w2, #33
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_pq_h3_u:
    sub x0, x20, #80
    adrp x1, str_pq_h3_unver
    add x1, x1, :lo12:str_pq_h3_unver
    mov w2, #35
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_pq_h2:
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.t_pq_h2_u
    sub x0, x20, #80
    adrp x1, str_pq_h2_ok
    add x1, x1, :lo12:str_pq_h2_ok
    mov w2, #18
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_pq_h2_u:
    sub x0, x20, #80
    adrp x1, str_pq_h2_unver
    add x1, x1, :lo12:str_pq_h2_unver
    mov w2, #20
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_tls_unver:
    sub x0, x20, #80
    adrp x1, str_tls_unver
    add x1, x1, :lo12:str_tls_unver
    mov w2, #20
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_tls_h3:
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.t_tls_h3_u
    sub x0, x20, #80
    adrp x1, str_tls_h3_ok
    add x1, x1, :lo12:str_tls_h3_ok
    mov w2, #23
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_tls_h3_u:
    sub x0, x20, #80
    adrp x1, str_tls_h3_unver
    add x1, x1, :lo12:str_tls_h3_unver
    mov w2, #25
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_tls_h2:
    // cmp dword [rbx + BS_CERT_VERIFIED], 0
    ldr w14, [x19, #3484]
    cbz w14, layout_paint.t_tls_h2_u
    sub x0, x20, #80
    adrp x1, str_tls_h2_ok
    add x1, x1, :lo12:str_tls_h2_ok
    mov w2, #23
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_tls_h2_u:
    sub x0, x20, #80
    adrp x1, str_tls_h2_unver
    add x1, x1, :lo12:str_tls_h2_unver
    mov w2, #25
    call append_bytes
    b layout_paint.t_jit
layout_paint.t_http:
    sub x0, x20, #80
    adrp x1, str_http_loc
    add x1, x1, :lo12:str_http_loc
    mov w2, #10
    call append_bytes

layout_paint.t_jit:
// 5) Optional " | JIT"
    // cmp dword [rbx + BS_JIT_USED], 0
    ldr w14, [x19, #3488]
    cbz w14, layout_paint.t_ttf
    sub x0, x20, #80
    adrp x1, str_jit_tag
    add x1, x1, :lo12:str_jit_tag
    mov w2, #6
    call append_bytes

layout_paint.t_ttf:
// 6) Optional " | TTF"
    // cmp dword [rbx + BS_TTF_ACTIVE], 0
    ldr w14, [x19, #3816]
    cbz w14, layout_paint.t_sandbox
    sub x0, x20, #80
    adrp x1, str_ttf_tag
    add x1, x1, :lo12:str_ttf_tag
    mov w2, #6
    call append_bytes

layout_paint.t_sandbox:
// 7) Optional " | sandbox"
    // cmp dword [rbx + BS_SANDBOX_ACTIVE], 0
    ldr w14, [x19, #3812]
    cbz w14, layout_paint.t_iso
    sub x0, x20, #80
    adrp x1, str_sandbox_tag
    add x1, x1, :lo12:str_sandbox_tag
    mov w2, #10
    call append_bytes

layout_paint.t_iso:
// 8) Optional " | ISO" (site-isolated multi-process renderer)
    // cmp dword [rbx + BS_ISOLATION_ACTIVE], 0
    ldr w14, [x19, #3976]
    cbz w14, layout_paint.t_br
    sub x0, x20, #80
    adrp x1, str_iso_tag
    add x1, x1, :lo12:str_iso_tag
    mov w2, #6
    call append_bytes

layout_paint.t_br:
// 9) Optional " | br" (Brotli RFC 7932)
    // cmp dword [rbx + BS_USED_BR], 0
    ldr w14, [x19, #4008]
    cbz w14, layout_paint.t_cache
    sub x0, x20, #80
    adrp x1, str_br_tag
    add x1, x1, :lo12:str_br_tag
    mov w2, #5
    call append_bytes

layout_paint.t_cache:
// 10) Optional " | cache" (Disk Cache / ServiceWorker hit)
    // cmp dword [rbx + BS_FROM_CACHE], 0
    ldr w14, [x19, #4012]
    cbz w14, layout_paint.t_measure
    sub x0, x20, #80
    adrp x1, str_cache_tag
    add x1, x1, :lo12:str_cache_tag
    mov w2, #8
    call append_bytes

layout_paint.t_measure:
// Measure proportional telemetry width & draw right-aligned
    ldr x23, [x20, #-80]
    sub x3, x20, #384
    sub x23, x23, x3    // telem_len
    sub x0, x20, #384
    mov w1, w23
    mov w2, #0
    call fb_measure_text
    ldr w24, [x21, #16]    // mov r15d, [r12 + FB_WIDTH]
    sub w24, w24, w8
    sub w24, w24, #12    // telem_x
    cmp w24, #12
    b.ge layout_paint.tx_ok
    mov w24, #12
layout_paint.tx_ok:
    mov x0, x21
    mov w1, w24
    add w2, w22, #5
    sub x3, x20, #384
    mov w4, w23
    movz w5, #0xe787    // mov r9d, COL_CHROME_GREEN
    movk w5, #0xff7e, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

// Left side of status bar (clipped to max_left_px = telem_x - 28)
    mov w23, w24
    sub w23, w23, #28
    cmp w23, #16
    b.lt layout_paint.done

    ldr w14, [x19, #3208]    // cmp dword [rbx + BS_HOVER_URL_LEN], 0
    cmp w14, #0
    b.gt layout_paint.bot_hover
    ldr w14, [x19, #3468]    // cmp dword [rbx + BS_STATUS_MSG_LEN], 0
    cmp w14, #0
    b.gt layout_paint.bot_status

// Default: "Assemblium v0.10.1" + page title
    adrp x0, str_brand
    add x0, x0, :lo12:str_brand
    mov w1, #18
    mov w2, #1    // mov edx, LFLAG_BOLD
    mov w3, w23
    call lay_fit_text_len
    cmp w8, #0
    b.le layout_paint.done
    str x8, [x28, #-8]!
    sub x28, x28, #8
    mov x0, x21
    mov w1, #12
    add w2, w22, #5
    adrp x3, str_brand
    add x3, x3, :lo12:str_brand
    mov w4, w8
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    add x28, x28, #8
    ldr x8, [x28], #8
    cmp w8, #18
    b.lt layout_paint.done

// Measure brand width to place title cleanly after it
    adrp x0, str_brand
    add x0, x0, :lo12:str_brand
    mov w1, #18
    mov w2, #1    // mov edx, LFLAG_BOLD
    call fb_measure_text
    add w8, w8, #14    // gap after brand
    sub w23, w23, w8
    cmp w23, #16
    b.lt layout_paint.done
    add w8, w8, #12    // title_x
    mov w24, w8

    ldr w1, [x19, #64]    // mov esi, [rbx + BS_DOC + DOC_TITLE_LEN]
    cmp w1, #0
    b.le layout_paint.done
    ldr x0, [x19, #56]    // mov rdi, [rbx + BS_DOC + DOC_TITLE_PTR]
    cbz x0, layout_paint.done
    mov w2, #0
    mov w3, w23
    call lay_fit_text_len
    cmp w8, #0
    b.le layout_paint.done

    mov x0, x21
    mov w1, w24
    add w2, w22, #5
    ldr x3, [x19, #56]    // mov rcx, [rbx + BS_DOC + DOC_TITLE_PTR]
    mov w4, w8
    movz w5, #0xedf3    // mov r9d, COL_CHROME_TEXT
    movk w5, #0xffe6, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16
    b layout_paint.done

layout_paint.bot_hover:
    add x0, x19, #2696    // lea rdi, [rbx + BS_HOVER_URL]
    ldr w1, [x19, #3208]    // mov esi, [rbx + BS_HOVER_URL_LEN]
    mov w2, #0
    mov w3, w23
    call lay_fit_text_len
    cmp w8, #0
    b.le layout_paint.done
    mov x0, x21
    mov w1, #12
    add w2, w22, #5
    add x3, x19, #2696    // lea rcx, [rbx + BS_HOVER_URL]
    mov w4, w8
    movz w5, #0xa6ff    // mov r9d, COL_CHROME_ACCENT
    movk w5, #0xff58, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16
    b layout_paint.done

layout_paint.bot_status:
    add x0, x19, #3212    // lea rdi, [rbx + BS_STATUS_MSG]
    ldr w1, [x19, #3468]    // mov esi, [rbx + BS_STATUS_MSG_LEN]
    mov w2, #0
    mov w3, w23
    call lay_fit_text_len
    cmp w8, #0
    b.le layout_paint.done
    mov x0, x21
    mov w1, #12
    add w2, w22, #5
    add x3, x19, #3212    // lea rcx, [rbx + BS_STATUS_MSG]
    mov w4, w8
    movz w5, #0x9922    // mov r9d, COL_CHROME_WARN
    movk w5, #0xffd2, lsl #16
    sub x28, x28, #16
    str xzr, [x28]
    call fb_draw_text
    add x28, x28, #16

layout_paint.done:
    add x28, x28, #712
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// layout_hit_test(rdi=state_ptr, rsi=mouse_x, rdx=mouse_y,
//                 rcx=out_kind_ptr, r8=out_node_ptr) -> rax (1 hit, 0 none)
// ============================================================================
layout_hit_test:
// Initialize outputs to NONE / -1
    cbz x3, layout_hit_test.init_node
    str wzr, [x3]    // mov dword [rcx], HKIND_NONE
layout_hit_test.init_node:
    cbz x4, layout_hit_test.chk_chrome
    mov w14, #-1
    str w14, [x4]

layout_hit_test.chk_chrome:
    // cmp dword [rdi + BS_DRAW_CHROME], 0
    ldr w14, [x0, #3476]
    cbz w14, layout_hit_test.doc_test_nochrome

// === Row 0: Multi-Tab Strip [0 .. CHROME_TAB_H) ===
    cmp w2, #30    // cmp edx, CHROME_TAB_H
    b.ge layout_hit_test.chk_toolbar
    cmp w2, #3
    b.lt layout_hit_test.miss
    cmp w1, #8
    b.lt layout_hit_test.miss

// Compute tab_count (clamped 1..MAX_TABS) and tab_w matching chrome_tab_width
    ldr w5, [x0, #3536]    // mov r9d, [rdi + BS_TAB_COUNT]
    cmp w5, #1
    b.ge layout_hit_test.ht_tc1
    mov w5, #1
layout_hit_test.ht_tc1:
    cmp w5, #8    // cmp r9d, MAX_TABS
    b.le layout_hit_test.ht_tc2
    mov w5, #8    // mov r9d, MAX_TABS
layout_hit_test.ht_tc2:
// tab_w = clamp((FB_WIDTH - 60) / tab_count, 64, 210)
    str x2, [x28, #-8]!
    ldr w8, [x0, #272]    // mov eax, [rdi + BS_FB + FB_WIDTH]
    sub w8, w8, #60
    cmp w8, #64
    b.ge layout_hit_test.ht_av
    mov w8, #64
layout_hit_test.ht_av:
    mov w2, #0
    mov w15, w5
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    cmp w8, #210
    b.le layout_hit_test.ht_tw1
    mov w8, #210
layout_hit_test.ht_tw1:
    cmp w8, #64
    b.ge layout_hit_test.ht_tw2
    mov w8, #64
layout_hit_test.ht_tw2:
    mov w9, w8    // r10d = tab_w

// Check [+] New Tab button: plus_x = 8 + tab_count * tab_w + 2, w = 24
    mov w10, w5
    mul w10, w9, w10
    add w10, w10, #10    // plus_x
    cmp w1, w10
    b.lt layout_hit_test.ht_check_tabs
    add w10, w10, #24
    cmp w1, w10
    b.ge layout_hit_test.miss
    mov w8, #10    // mov eax, HKIND_CHROME_TAB_NEW
    b layout_hit_test.hit_chrome

layout_hit_test.ht_check_tabs:
// Determine tab index t = (mouse_x - 8) / tab_w
    str x2, [x28, #-8]!
    mov w8, w1
    sub w8, w8, #8
    mov w2, #0
    mov w15, w9    // eax = t, edx = offset_in_tab
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w10, w2    // offset_in_tab
    ldr x2, [x28], #8
    cmp w8, w5
    b.ge layout_hit_test.miss
// Check within visible pill [0 .. tab_w - 4)
    sub w5, w9, #4
    cmp w10, w5
    b.ge layout_hit_test.miss
// Write tab index into out_node_ptr
    cbz x4, layout_hit_test.ht_chk_close
    str w8, [x4]
layout_hit_test.ht_chk_close:
// Check close 'x' region when tab_count > 1: offset_in_tab >= tab_w - 26
    ldr w8, [x0, #3536]    // mov eax, [rdi + BS_TAB_COUNT]
    cmp w8, #1
    b.le layout_hit_test.ht_tab_body
    mov w5, w9
    sub w5, w5, #26
    cmp w10, w5
    b.lt layout_hit_test.ht_tab_body
    mov w8, #9    // mov eax, HKIND_CHROME_TAB_CLOSE
    b layout_hit_test.hit_chrome
layout_hit_test.ht_tab_body:
    mov w8, #8    // mov eax, HKIND_CHROME_TAB
    b layout_hit_test.hit_chrome

// === Row 1: Navigation Toolbar [CHROME_TAB_H .. CHROME_HEADER_H) ===
layout_hit_test.chk_toolbar:
    cmp w2, #74    // cmp edx, CHROME_HEADER_H
    b.ge layout_hit_test.chk_bot_bar
    cmp w2, #37
    b.lt layout_hit_test.miss
    cmp w2, #67
    b.gt layout_hit_test.miss

// Back button: (10, 38, 30, 28) -> x in [10..40)
    cmp w1, #10
    b.lt layout_hit_test.miss
    cmp w1, #40
    b.ge layout_hit_test.chk_fwd
    mov w8, #4    // mov eax, HKIND_CHROME_BACK
    b layout_hit_test.hit_chrome

layout_hit_test.chk_fwd:
// Forward button: (46, 38, 30, 28) -> x in [46..76)
    cmp w1, #46
    b.lt layout_hit_test.miss
    cmp w1, #76
    b.ge layout_hit_test.chk_url
    mov w8, #5    // mov eax, HKIND_CHROME_FWD
    b layout_hit_test.hit_chrome

layout_hit_test.chk_url:
// URL bar: (86, 37, FB_WIDTH - 156, 30) -> x in [86 .. FB_WIDTH - 70)
    cmp w1, #86
    b.lt layout_hit_test.miss
    ldr w5, [x0, #272]    // mov r9d, [rdi + BS_FB + FB_WIDTH]
    sub w5, w5, #70
    cmp w1, w5
    b.ge layout_hit_test.chk_f12
    mov w8, #6    // mov eax, HKIND_CHROME_URL
    b layout_hit_test.hit_chrome

layout_hit_test.chk_f12:
// [F12] DevTools button: (FB_WIDTH - 62, 38, 52, 28) -> x in [FB_WIDTH - 62 .. FB_WIDTH - 10)
    ldr w5, [x0, #272]    // mov r9d, [rdi + BS_FB + FB_WIDTH]
    sub w5, w5, #62
    cmp w1, w5
    b.lt layout_hit_test.miss
    add w5, w5, #52
    cmp w1, w5
    b.ge layout_hit_test.miss
    mov w8, #7    // mov eax, HKIND_CHROME_DEVTOOLS

layout_hit_test.hit_chrome:
    cbz x3, layout_hit_test.hc_ret
    str w8, [x3]
layout_hit_test.hc_ret:
    mov w8, #1
    return

layout_hit_test.chk_bot_bar:
// Reject hits at or below vp_y1 (DevTools drawer when open + bottom HUD)
    ldr w5, [x0, #276]    // mov r9d, [rdi + BS_FB + FB_HEIGHT]
    sub w5, w5, #26    // sub r9d, CHROME_BOT_H
    // cmp dword [rdi + BS_DEVTOOLS_OPEN], 0
    ldr w14, [x0, #3492]
    cbz w14, layout_hit_test.chk_vp1
    sub w5, w5, #276    // sub r9d, DEVTOOLS_H
layout_hit_test.chk_vp1:
    cmp w2, w5
    b.ge layout_hit_test.miss
// Convert screen Y to document Y
    sub w2, w2, #74    // sub edx, CHROME_HEADER_H
    ldr w15, [x0, #1584]    // add edx, [rdi + BS_SCROLL_Y]
    add w2, w2, w15
    b layout_hit_test.scan_hits

layout_hit_test.doc_test_nochrome:
    ldr w15, [x0, #1584]    // add edx, [rdi + BS_SCROLL_Y]
    add w2, w2, w15

layout_hit_test.scan_hits:
    ldr x5, [x0, #304]    // mov r9, [rdi + BS_LAYOUT + LAY_HITS_PTR]
    cbz x5, layout_hit_test.miss
    ldr w9, [x0, #312]    // mov r10d, [rdi + BS_LAYOUT + LAY_HIT_COUNT]
    cmp w9, #0
    b.le layout_hit_test.miss

// Scan in reverse so topmost region wins
layout_hit_test.hloop:
    subs w9, w9, #1
    b.mi layout_hit_test.miss
    mov x8, x9
    lsl x8, x8, #5    // * HIT_SIZE (32)
    add x10, x5, x8

    ldr w8, [x10, #4]    // mov eax, [r11 + HIT_X]
    cmp w1, w8
    b.lt layout_hit_test.hloop
    ldr w15, [x10, #12]    // add eax, [r11 + HIT_W]
    add w8, w8, w15
    cmp w1, w8
    b.ge layout_hit_test.hloop

    ldr w8, [x10, #8]    // mov eax, [r11 + HIT_Y]
    cmp w2, w8
    b.lt layout_hit_test.hloop
    ldr w15, [x10, #16]    // add eax, [r11 + HIT_H]
    add w8, w8, w15
    cmp w2, w8
    b.ge layout_hit_test.hloop

// Hit!
    cbz x3, layout_hit_test.set_node
    ldr w8, [x10]    // mov eax, [r11 + HIT_KIND]
    str w8, [x3]
layout_hit_test.set_node:
    cbz x4, layout_hit_test.hit_ok
    ldr w8, [x10, #20]    // mov eax, [r11 + HIT_NODE_IDX]
    str w8, [x4]
layout_hit_test.hit_ok:
    mov w8, #1
    return

layout_hit_test.miss:
    mov w8, #0
    return

// ============================================================================
// Shadow DOM v1 <slot> Projection Helpers
// ============================================================================

// lay_find_enclosing_shadow_host(rbx=ctx, edi=node_idx) -> eax = host_idx or -1
lay_find_enclosing_shadow_host:
    str x21, [x28, #-8]!
    mov w21, w0
    mov w3, #128
lay_find_enclosing_shadow_host.walk:
    cmp w21, #0
    b.mi lay_find_enclosing_shadow_host.none
    cbz w3, lay_find_enclosing_shadow_host.none
    str x3, [x28, #-8]!
    ldr x0, [x19, #8]    // mov rdi, [rbx + LCTX_DOC]
    mov w1, w21
    call dom_get_shadow_host
    ldr x3, [x28], #8
    cmp w8, #0
    b.pl lay_find_enclosing_shadow_host.found
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x2, w21
    lsl x2, x2, #7
    add x16, x8, x2    // mov r12d, [rax + rdx + NODE_PARENT]
    ldr w21, [x16, #8]
    sub w3, w3, #1
    b lay_find_enclosing_shadow_host.walk
lay_find_enclosing_shadow_host.found:
    ldr x21, [x28], #8
    return
lay_find_enclosing_shadow_host.none:
    mov w8, #-1
    ldr x21, [x28], #8
    return

// lay_slot_child_matches(rbx=ctx, edi=child_idx, rsi=sname_ptr, rdx=sname_len) -> eax = 1/0
lay_slot_child_matches:
    stp x22, x21, [x28, #-16]!
    str x23, [x28, #-8]!
    sub x28, x28, #16    // [rsp+0]=vp, [rsp+8]=vl
    mov w21, w0
    mov x22, x1
    mov x23, x2
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w21
    lsl x3, x3, #7
    ldr w3, [x8, x3]    // mov ecx, [rax + rcx + NODE_TYPE]
    cmp w3, #2    // cmp ecx, NODE_TEXT
    b.eq lay_slot_child_matches.is_text
    cmp w3, #1    // cmp ecx, NODE_ELEMENT
    b.ne lay_slot_child_matches.no

// Check child's slot="..." attribute
    mov x0, x19
    mov w1, w21
    adrp x2, str_slot
    add x2, x2, :lo12:str_slot
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call lay_get_attr
    cbz x23, lay_slot_child_matches.default_slot
// Named slot: child must have slot == sname
    cbz w8, lay_slot_child_matches.no
    ldr x0, [x28]
    ldr x1, [x28, #8]
    mov x2, x22
    mov x3, x23
    call str_eq
    b lay_slot_child_matches.ret
lay_slot_child_matches.default_slot:
// Unnamed default slot: child must have NO slot attr (or empty slot="")
    cbz w8, lay_slot_child_matches.yes
    ldr x14, [x28, #8]
    cbz x14, lay_slot_child_matches.yes
    b lay_slot_child_matches.no

lay_slot_child_matches.is_text:
// Text nodes match only default unnamed <slot>
    cbnz x23, lay_slot_child_matches.no
// Check if text has at least one non-whitespace char (so pure whitespace doesn't override fallback)
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov rdi, [rax + rcx + NODE_TEXT_PTR]
    ldr x0, [x16, #24]
    add x16, x8, x3    // mov esi, [rax + rcx + NODE_TEXT_LEN]
    ldr w1, [x16, #32]
    cbz x0, lay_slot_child_matches.no
    mov w3, #0
lay_slot_child_matches.tws:
    cmp w3, w1
    b.ge lay_slot_child_matches.no
    ldrb w14, [x0, x3]
    cmp w14, #32
    b.hi lay_slot_child_matches.yes
    add w3, w3, #1
    b lay_slot_child_matches.tws

lay_slot_child_matches.yes:
    mov w8, #1
    b lay_slot_child_matches.ret
lay_slot_child_matches.no:
    mov w8, #0
lay_slot_child_matches.ret:
    add x28, x28, #16
    ldp x23, x22, [x28], #16
    ldr x21, [x28], #8
    return

// lay_walk_slot(rbx=ctx, edi=slot_idx)
// Projects matching light-DOM children from enclosing shadow host; falls back to <slot>'s own children.
lay_walk_slot:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #32    // [rsp+0]=sname_ptr, [rsp+8]=sname_len, [rsp+16]=projected_cnt
    mov w21, w0    // slot_idx
    str xzr, [x28]
    str xzr, [x28, #8]
    str wzr, [x28, #16]

    mov w0, w21
    call lay_find_enclosing_shadow_host
    mov w22, w8    // host_idx
    cmp w22, #0
    b.mi lay_walk_slot.fallback

// Fetch optional name="..." attribute on <slot>
    mov x0, x19
    mov w1, w21
    adrp x2, str_name
    add x2, x2, :lo12:str_name
    mov w3, #4
    mov x4, x28
    add x5, x28, #8
    call lay_get_attr
    cbnz w8, lay_walk_slot.scan_host
    str xzr, [x28]
    str xzr, [x28, #8]

lay_walk_slot.scan_host:
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w24, [x16, #12]
lay_walk_slot.hloop:
    cmp w24, #0
    b.mi lay_walk_slot.after_host
    mov w0, w24
    ldr x1, [x28]
    ldr x2, [x28, #8]
    call lay_slot_child_matches
    cbz w8, lay_walk_slot.hnext
    ldr w14, [x28, #16]
    add w14, w14, #1
    str w14, [x28, #16]
    mov w0, w24
    call lay_walk_node
lay_walk_slot.hnext:
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b lay_walk_slot.hloop

lay_walk_slot.after_host:
    ldr w14, [x28, #16]
    cmp w14, #0
    b.gt lay_walk_slot.done

lay_walk_slot.fallback:
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w21
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w24, [x16, #12]
lay_walk_slot.floop:
    cmp w24, #0
    b.mi lay_walk_slot.done
    mov w0, w24
    call lay_walk_node
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b lay_walk_slot.floop

lay_walk_slot.done:
    add x28, x28, #32
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

// lay_collect_slot(rbx=ctx, edi=slot_idx, rsi=out_arr, edx=cur_cnt, ecx=max_cnt, r8=abs_arr, r9=abs_cnt_ptr) -> eax=new_cnt
lay_collect_slot:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x22, x21, [x28, #-16]!
    stp x24, x23, [x28, #-16]!
    sub x28, x28, #64
// [rsp+0]=out_arr, [rsp+8]=cur_cnt, [rsp+12]=max_cnt, [rsp+16]=abs_arr, [rsp+24]=abs_cnt_ptr
// [rsp+32]=sname_ptr, [rsp+40]=sname_len, [rsp+48]=projected_cnt
    mov w21, w0
    str x1, [x28]
    str w2, [x28, #8]
    str w3, [x28, #12]
    str x4, [x28, #16]
    str x5, [x28, #24]
    str xzr, [x28, #32]
    str xzr, [x28, #40]
    str wzr, [x28, #48]

    mov w0, w21
    call lay_find_enclosing_shadow_host
    mov w22, w8
    cmp w22, #0
    b.mi lay_collect_slot.fb

    mov x0, x19
    mov w1, w21
    adrp x2, str_name
    add x2, x2, :lo12:str_name
    mov w3, #4
    add x4, x28, #32
    add x5, x28, #40
    call lay_get_attr
    cbnz w8, lay_collect_slot.scan_h
    str xzr, [x28, #32]
    str xzr, [x28, #40]

lay_collect_slot.scan_h:
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w22
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_FIRST_CHILD]
    ldr w24, [x16, #12]
lay_collect_slot.hl:
    cmp w24, #0
    b.mi lay_collect_slot.chk_fb
    ldr w8, [x28, #8]
    ldr w15, [x28, #12]
    cmp w8, w15
    b.ge lay_collect_slot.done
    mov w0, w24
    ldr x1, [x28, #32]
    ldr x2, [x28, #40]
    call lay_slot_child_matches
    cbz w8, lay_collect_slot.hn
    ldr w14, [x28, #48]
    add w14, w14, #1
    str w14, [x28, #48]
// Skip hidden / display:none elements
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w24
    lsl x3, x3, #7
    add x23, x8, x3
    ldr w14, [x23]    // cmp dword [r14 + NODE_TYPE], NODE_ELEMENT
    cmp w14, #1
    b.ne lay_collect_slot.hadd
    mov w0, w24
    call css_get_ext
    mov w0, w24
    mov x1, x23
    mov x2, x8
    call lay_node_should_skip
    cbnz w8, lay_collect_slot.hn
lay_collect_slot.hadd:
    ldr w8, [x28, #8]
    ldr x1, [x28]
    str w24, [x1, x8, lsl #2]
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]
lay_collect_slot.hn:
    ldr x8, [x19, #24]    // mov rax, [rbx + LCTX_NODES]
    sxtw x3, w24
    lsl x3, x3, #7
    add x16, x8, x3    // mov r15d, [rax + rcx + NODE_NEXT_SIBLING]
    ldr w24, [x16, #20]
    b lay_collect_slot.hl

lay_collect_slot.chk_fb:
    ldr w14, [x28, #48]
    cmp w14, #0
    b.gt lay_collect_slot.done
lay_collect_slot.fb:
    mov w0, w21
    ldr x1, [x28]
    ldr w2, [x28, #8]
    ldr w3, [x28, #12]
    ldr x4, [x28, #16]
    ldr x5, [x28, #24]
    call lay_collect_flat
    str w8, [x28, #8]
lay_collect_slot.done:
    ldr w8, [x28, #8]
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x20, [x28], #8
    return

