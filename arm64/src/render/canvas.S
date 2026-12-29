// Translated from src/render/canvas.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/canvas.asm - HTML5 <canvas> 2D Pixel Buffer Engine
// Zero libc, zero external libraries. Pure x86-64 NASM Assembly.
// Reuses SSE2 fb_fill_rect and anti-aliased fb_draw_text via stack Framebuffer.

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_canvases:
    .skip 512

.section .text, "ax", %progbits
.balign 16

.global canvas_create
.global canvas_find_by_node
.global canvas_get_info
.global canvas_reset_all
.global canvas_set_fill_style
.global canvas_fill_rect
.global canvas_clear_rect
.global canvas_fill_text
.global canvas_put_rgba

// ----------------------------------------------------------------------------
// Internal: _canvas_slot(edi=canvas_id) -> rax = Canvas* or 0 if invalid/unused
// Preserves all registers except rax, r10.
// ----------------------------------------------------------------------------
_canvas_slot:
    cmp w0, #8    // cmp edi, MAX_CANVASES
    b.hs _canvas_slot.bad
    mov w8, w0
    lsl x8, x8, #6    // * CANVAS_SIZE (64)
    adrp x9, g_canvases
    add x9, x9, :lo12:g_canvases
    add x8, x8, x9
    // cmp qword [rax + CANVAS_PIXELS], 0
    ldr x14, [x8]
    cbz x14, _canvas_slot.bad
    return
_canvas_slot.bad:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// canvas_find_by_node(rdi=node_idx) -> rax = canvas_id (0..7) or -1
// ----------------------------------------------------------------------------
canvas_find_by_node:
    adrp x3, g_canvases
    add x3, x3, :lo12:g_canvases
    mov w8, #0
canvas_find_by_node.loop:
    cmp w8, #8    // cmp eax, MAX_CANVASES
    b.hs canvas_find_by_node.not_found
    // cmp qword [rcx + CANVAS_PIXELS], 0
    ldr x14, [x3]
    cbz x14, canvas_find_by_node.next
    ldr w14, [x3, #28]    // cmp [rcx + CANVAS_NODE_IDX], edi
    cmp w14, w0
    b.eq canvas_find_by_node.found
canvas_find_by_node.next:
    add x3, x3, #64    // add rcx, CANVAS_SIZE
    add w8, w8, #1
    b canvas_find_by_node.loop
canvas_find_by_node.found:
    return
canvas_find_by_node.not_found:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// canvas_create(rdi=node_idx, rsi=width, rdx=height) -> rax = canvas_id (0..7) or -1
// Clamps width to [1..1920] and height to [1..1080].
// Returns existing id if a canvas is already bound to node_idx.
// ----------------------------------------------------------------------------
canvas_create:
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!

    mov w21, w0    // node_idx
    mov w22, w1    // width
    mov w23, w2    // height

// Clamp width to [1..1920]
    cmp w22, #1
    b.ge canvas_create.w_min_ok
    mov w22, #1
canvas_create.w_min_ok:
    cmp w22, #1920
    b.le canvas_create.w_max_ok
    mov w22, #1920
canvas_create.w_max_ok:

// Clamp height to [1..1080]
    cmp w23, #1
    b.ge canvas_create.h_min_ok
    mov w23, #1
canvas_create.h_min_ok:
    cmp w23, #1080
    b.le canvas_create.h_max_ok
    mov w23, #1080
canvas_create.h_max_ok:

// Reuse existing canvas for node_idx if already created
    mov w0, w21
    call canvas_find_by_node
    cmp x8, #0
    b.pl canvas_create.done

// Find first free slot (CANVAS_PIXELS == 0)
    adrp x19, g_canvases
    add x19, x19, :lo12:g_canvases
    mov w24, #0    // slot index 0..7
canvas_create.find_free:
    cmp w24, #8    // cmp r15d, MAX_CANVASES
    b.hs canvas_create.fail
    // cmp qword [rbx + CANVAS_PIXELS], 0
    ldr x14, [x19]
    cbz x14, canvas_create.got_slot
    add x19, x19, #64    // add rbx, CANVAS_SIZE
    add w24, w24, #1
    b canvas_create.find_free

canvas_create.got_slot:
// alloc_size = page_align(width * height * 4)
    mov w8, w22
    mul x8, x23, x8
    lsl x8, x8, #2
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #-8]!    // save alloc_size (6 pushes -> 16-byte aligned!)
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8    // alloc_size
    cbz x8, canvas_create.fail

    str x8, [x19]    // mov [rbx + CANVAS_PIXELS], rax
    str x3, [x19, #8]    // mov [rbx + CANVAS_ALLOC_SIZE], rcx
    str w22, [x19, #16]    // mov [rbx + CANVAS_WIDTH], r13d
    str w23, [x19, #20]    // mov [rbx + CANVAS_HEIGHT], r14d
    mov w14, #0xff000000    // mov dword [rbx + CANVAS_FILL_COL], 0xFF000000
    str w14, [x19, #24]
    str w21, [x19, #28]    // mov [rbx + CANVAS_NODE_IDX], r12d
    mov w14, #1    // mov dword [rbx + CANVAS_DIRTY], 1
    str w14, [x19, #32]
    mov w8, w24
    b canvas_create.done

canvas_create.fail:
    mov x8, #-1
canvas_create.done:
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// canvas_get_info(rdi=canvas_id, rsi=out_pixels_ptr, rdx=out_w_ptr, rcx=out_h_ptr) -> rax
// Returns 1 if valid, 0 if invalid.
// ----------------------------------------------------------------------------
canvas_get_info:
    call _canvas_slot
    cbz x8, canvas_get_info.invalid
    cbz x1, canvas_get_info.no_px
    ldr x4, [x8]    // mov r8, [rax + CANVAS_PIXELS]
    str x4, [x1]
canvas_get_info.no_px:
    cbz x2, canvas_get_info.no_w
    ldr w4, [x8, #16]    // mov r8d, [rax + CANVAS_WIDTH]
    str w4, [x2]
canvas_get_info.no_w:
    cbz x3, canvas_get_info.ok
    ldr w4, [x8, #20]    // mov r8d, [rax + CANVAS_HEIGHT]
    str w4, [x3]
canvas_get_info.ok:
    mov w8, #1
    return
canvas_get_info.invalid:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// canvas_reset_all()
// Unmaps all active canvas pixel buffers and zeroes the canvas table.
// ----------------------------------------------------------------------------
canvas_reset_all:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8    // 16-byte aligned
    adrp x19, g_canvases
    add x19, x19, :lo12:g_canvases
    mov w21, #0
canvas_reset_all.loop:
    cmp w21, #8    // cmp r12d, MAX_CANVASES
    b.hs canvas_reset_all.zero_table
    ldr x0, [x19]    // mov rdi, [rbx + CANVAS_PIXELS]
    cbz x0, canvas_reset_all.next
    ldr x1, [x19, #8]    // mov rsi, [rbx + CANVAS_ALLOC_SIZE]
    call mem_free_pages
canvas_reset_all.next:
    add x19, x19, #64    // add rbx, CANVAS_SIZE
    add w21, w21, #1
    b canvas_reset_all.loop
canvas_reset_all.zero_table:
    adrp x0, g_canvases
    add x0, x0, :lo12:g_canvases
    mov w1, #512    // mov esi, MAX_CANVASES * CANVAS_SIZE
    call mem_zero
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ----------------------------------------------------------------------------
// canvas_set_fill_style(rdi=canvas_id, rsi=argb_u32)
// ----------------------------------------------------------------------------
canvas_set_fill_style:
    call _canvas_slot
    cbz x8, canvas_set_fill_style.done
    str w1, [x8, #24]    // mov [rax + CANVAS_FILL_COL], esi
canvas_set_fill_style.done:
    return

// ----------------------------------------------------------------------------
// canvas_fill_rect(rdi=canvas_id, rsi=x, rdx=y, rcx=w, r8=h)
// Builds a stack Framebuffer descriptor and delegates to SSE2 fb_fill_rect.
// ----------------------------------------------------------------------------
canvas_fill_rect:
    call _canvas_slot
    cbz x8, canvas_fill_rect.done
    ldr w5, [x8, #24]    // mov r9d, [rax + CANVAS_FILL_COL]
    b _canvas_fill_rect_col
canvas_fill_rect.done:
    return

// ----------------------------------------------------------------------------
// canvas_clear_rect(rdi=canvas_id, rsi=x, rdx=y, rcx=w, r8=h)
// Clears rectangle to transparent 0x00000000 via SSE2 fb_fill_rect.
// ----------------------------------------------------------------------------
canvas_clear_rect:
    call _canvas_slot
    cbz x8, canvas_clear_rect.ret_now
    mov w5, #0    // 0x00000000
    b _canvas_fill_rect_col
canvas_clear_rect.ret_now:
    return

_canvas_fill_rect_col:
// rax=Canvas*, rsi=x, rdx=y, rcx=w, r8=h, r9d=color
    sub x28, x28, #40    // 32-byte Framebuffer + 8-byte alignment
    mov w14, #1    // mov dword [rax + CANVAS_DIRTY], 1
    str w14, [x8, #32]
    ldr x9, [x8]    // mov r10, [rax + CANVAS_PIXELS]
    str x9, [x28]    // mov [rsp + FB_PIXELS], r10
    ldr x9, [x8, #8]    // mov r10, [rax + CANVAS_ALLOC_SIZE]
    str x9, [x28, #8]    // mov [rsp + FB_ALLOC_SIZE], r10
    ldr w9, [x8, #16]    // mov r10d, [rax + CANVAS_WIDTH]
    str w9, [x28, #16]    // mov [rsp + FB_WIDTH], r10d
    lsl w9, w9, #2
    str w9, [x28, #24]    // mov [rsp + FB_STRIDE], r10d
    ldr w9, [x8, #20]    // mov r10d, [rax + CANVAS_HEIGHT]
    str w9, [x28, #20]    // mov [rsp + FB_HEIGHT], r10d

    mov x0, x28
    call fb_fill_rect
    add x28, x28, #40
_canvas_fill_rect_col.done:
    return

// ----------------------------------------------------------------------------
// canvas_fill_text(rdi=canvas_id, rsi=str_ptr, rdx=str_len, rcx=x, r8=y)
// Draws anti-aliased text onto canvas with CANVAS_FILL_COL via fb_draw_text.
// ----------------------------------------------------------------------------
canvas_fill_text:
    cbz x1, canvas_fill_text.done
    cmp x2, #0
    b.le canvas_fill_text.done
    call _canvas_slot
    cbz x8, canvas_fill_text.done

// Stack layout (56 bytes -> 16-byte aligned before call):
//   [rsp + 0]       = flags arg for fb_draw_text (qword)
//   [rsp + 16..47]  = temporary Framebuffer (32 bytes)
    sub x28, x28, #56
    mov w14, #1    // mov dword [rax + CANVAS_DIRTY], 1
    str w14, [x8, #32]

    ldr x9, [x8]    // mov r10, [rax + CANVAS_PIXELS]
    str x9, [x28, #16]    // mov [rsp + 16 + FB_PIXELS], r10
    ldr x9, [x8, #8]    // mov r10, [rax + CANVAS_ALLOC_SIZE]
    str x9, [x28, #24]    // mov [rsp + 16 + FB_ALLOC_SIZE], r10
    ldr w9, [x8, #16]    // mov r10d, [rax + CANVAS_WIDTH]
    str w9, [x28, #32]    // mov [rsp + 16 + FB_WIDTH], r10d
    lsl w9, w9, #2
    str w9, [x28, #40]    // mov [rsp + 16 + FB_STRIDE], r10d
    ldr w9, [x8, #20]    // mov r10d, [rax + CANVAS_HEIGHT]
    str w9, [x28, #36]    // mov [rsp + 16 + FB_HEIGHT], r10d

// Remap args for fb_draw_text(fb, x, y, str_ptr, str_len, fg_color, [rsp]=flags)
    ldr w5, [x8, #24]    // mov r9d, [rax + CANVAS_FILL_COL]
    mov x9, x1    // str_ptr
    mov x10, x2    // str_len
    add x0, x28, #16    // fb_ptr
    mov w1, w3    // x
    mov w2, w4    // y
    mov x3, x9    // str_ptr
    mov x4, x10    // str_len
    str xzr, [x28]    // crisp proportional AA flags
    call fb_draw_text

    add x28, x28, #56
canvas_fill_text.done:
    return

// ----------------------------------------------------------------------------
// canvas_put_rgba(rdi=canvas_id, rsi=rgba_ptr, rdx=img_w, rcx=img_h, r8=dx, r9=dy)
// Clips [dx..dx+img_w) x [dy..dy+img_h) against [0..cw) x [0..ch) and converts
// 32-bit RGBA bytes (R,G,B,A) -> 32-bit BGRA (B,G,R,A).
// ----------------------------------------------------------------------------
canvas_put_rgba:
    cbz x1, canvas_put_rgba.ret_early
    cmp w2, #0
    b.le canvas_put_rgba.ret_early
    cmp w3, #0
    b.le canvas_put_rgba.ret_early
    call _canvas_slot
    cbz x8, canvas_put_rgba.ret_early

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!

// Save inputs
    mov x19, x8    // Canvas*
    mov x21, x1    // rgba_ptr
    sxtw x22, w2    // img_w
    sxtw x23, w3    // img_h
    sxtw x4, w4    // x0 = dx
    sxtw x5, w5    // y0 = dy

// Clip X against [0..cw)
    mov w9, #0    // sx0 = 0
    add x8, x4, x22    // x1 = dx + img_w
    cmp x4, #0
    b.pl canvas_put_rgba.x0_ok
    mov x9, x4
    neg x9, x9    // sx0 = -dx
    mov w4, #0    // x0 = 0
canvas_put_rgba.x0_ok:
    ldrsw x3, [x19, #16]    // movsxd rcx, dword [rbx + CANVAS_WIDTH]
    cmp x8, x3
    b.le canvas_put_rgba.x1_ok
    mov x8, x3
canvas_put_rgba.x1_ok:
    subs x8, x8, x4    // copy_w = x1 - x0
    b.le canvas_put_rgba.done
    mov x24, x8    // r15 = copy_w

// Clip Y against [0..ch)
    mov w10, #0    // sy0 = 0
    add x8, x5, x23    // y1 = dy + img_h
    cmp x5, #0
    b.pl canvas_put_rgba.y0_ok
    mov x10, x5
    neg x10, x10    // sy0 = -dy
    mov w5, #0    // y0 = 0
canvas_put_rgba.y0_ok:
    ldrsw x3, [x19, #20]    // movsxd rcx, dword [rbx + CANVAS_HEIGHT]
    cmp x8, x3
    b.le canvas_put_rgba.y1_ok
    mov x8, x3
canvas_put_rgba.y1_ok:
    subs x8, x8, x5    // copy_h = y1 - y0
    b.le canvas_put_rgba.done
    mov x20, x8    // rbp = copy_h

    mov w14, #1    // mov dword [rbx + CANVAS_DIRTY], 1
    str w14, [x19, #32]

// Compute initial src_row and dst_row pointers
// src_row = rgba_ptr + (sy0 * img_w + sx0) * 4
    mul x10, x22, x10
    add x10, x10, x9
    add x21, x21, x10, lsl #2    // r12 = src_row

// dst_row = pixels + (y0 * cw + x0) * 4
    ldrsw x23, [x19, #16]    // movsxd r14, dword [rbx + CANVAS_WIDTH]
    mul x5, x23, x5
    add x5, x5, x4
    ldr x0, [x19]    // mov rdi, [rbx + CANVAS_PIXELS]
    add x0, x0, x5, lsl #2    // rdi = dst_row

    lsl x22, x22, #2    // r13 = src_stride (img_w * 4)
    lsl x23, x23, #2    // r14 = dst_stride (cw * 4)

canvas_put_rgba.row_loop:
    mov w3, #0    // col = 0..copy_w-1
canvas_put_rgba.px_loop:
    ldr w8, [x21, x3, lsl #2]    // 0xAA_BB_GG_RR
    mov w2, w8
    and w8, w8, #0xff00ff00    // 0xAA_00_GG_00
    rev w2, w2    // 0xRR_GG_BB_AA
    lsr w2, w2, #8    // 0x00_RR_GG_BB
    and w2, w2, #0xff00ff    // 0x00_RR_00_BB
    orr w8, w8, w2    // 0xAA_RR_GG_BB (BGRA in memory)
    str w8, [x0, x3, lsl #2]
    add x3, x3, #1
    cmp x3, x24
    b.lo canvas_put_rgba.px_loop

    add x21, x21, x22
    add x0, x0, x23
    subs x20, x20, #1
    b.ne canvas_put_rgba.row_loop

canvas_put_rgba.done:
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
canvas_put_rgba.ret_early:
    return
