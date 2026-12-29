// Translated from src/render/fb.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/fb.asm - 32-bit BGRA Software Framebuffer & 2D Drawing Primitives
// Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

.section .rodata, "a", %progbits
.balign 8
.balign 8
fb_dbl_half:
    .xword 0x3fe0000000000000
fb_dbl_one:
    .xword 0x3ff0000000000000
fb_dbl_256:
    .xword 0x4070000000000000
fb_dbl_65536:
    .xword 0x40f0000000000000
fb_shadow_weights:
    .byte 4, 8, 12, 16, 20, 25, 30, 35

// Exact quarter-wave sine table: round(sin(deg) * 16384) for deg = 0..90
.balign 2
fb_sin_q14:
    .hword 0, 286, 572, 857, 0x477, 0x594, 0x6b1, 0x7cd, 0x8e8, 0xa03
    .hword 0xb1d, 0xc36, 0xd4e, 0xe66, 0xf7c, 0x1090, 0x11a4, 0x12b6, 0x13c7, 0x14d6
    .hword 0x15e4, 0x16f0, 0x17fa, 0x1902, 0x1a08, 0x1b0c, 0x1c0e, 0x1d0e, 0x1e0c, 0x1f07
    .hword 0x2000, 0x20f6, 0x21ea, 0x22db, 0x23ca, 0x24b5, 0x259e, 0x2684, 0x2767, 0x2847
    .hword 0x2923, 0x29fd, 0x2ad3, 0x2ba6, 0x2c75, 0x2d41, 0x2e0a, 0x2ece, 0x2f90, 0x304d
    .hword 0x3107, 0x31bd, 0x326f, 0x331d, 0x33c7, 0x346d, 0x350f, 0x35ad, 0x3646, 0x36dc
    .hword 0x376d, 0x37fa, 0x3882, 0x3906, 0x3986, 0x3a01, 0x3a78, 0x3aea, 0x3b57, 0x3bc0
    .hword 0x3c24, 0x3c83, 0x3cde, 0x3d34, 0x3d85, 0x3dd2, 0x3e19, 0x3e5c, 0x3e9a, 0x3ed3
    .hword 0x3f07, 0x3f36, 0x3f61, 0x3f86, 0x3fa6, 0x3fc2, 0x3fd8, 0x3fea, 0x3ff6, 0x3ffe
    .hword 0x4000

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_fb_clip_active:
    .skip 4
g_fb_clip_x0:
    .skip 4
g_fb_clip_y0:
    .skip 4
g_fb_clip_x1:
    .skip 4
g_fb_clip_y1:
    .skip 4

.section .text, "ax", %progbits
.balign 16

.global fb_init
.global fb_resize
.global fb_free
.global fb_clear
.global fb_set_clip
.global fb_clear_clip
.global fb_fill_rect
.global fb_fill_rect_clipped
.global fb_draw_rect_outline
.global fb_fill_rounded_rect
.global fb_fill_rounded_rect_r
.global fb_draw_rounded_rect_outline
.global fb_draw_hline
.global fb_draw_slant_line
.global fb_fill_linear_gradient
.global fb_fill_radial_gradient
.global fb_draw_box_shadow
.global fb_draw_char
.global fb_draw_text
.global fb_draw_text_bold
.global fb_draw_text_scaled
.global fb_draw_text_mono
.global fb_draw_text_styled
.global fb_measure_text_styled
.global fb_measure_text
.global fb_measure_text_scaled
.global fb_blit_image_scaled
.global fb_blit_image_scaled_r
.global fb_blit_image_tiled
.global fb_blit_alpha_mask

// ----------------------------------------------------------------------------
// fb_init(rdi=fb_ptr, rsi=width, rdx=height) -> rax (0 ok, -1 err)
// ----------------------------------------------------------------------------
fb_init:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
    cmp w21, #0
    b.le fb_init.fail
    cmp w22, #0
    b.le fb_init.fail
    cmp w21, #8192
    b.hi fb_init.fail
    cmp w22, #8192
    b.hi fb_init.fail

    mov w8, w21
    mul x8, x22, x8
    lsl x8, x8, #2    // width * height * 4
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #-8]!    // save alloc_size
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8    // alloc_size
    cbz x8, fb_init.fail

    str x8, [x19]    // mov [rbx + FB_PIXELS], rax
    str x3, [x19, #8]    // mov [rbx + FB_ALLOC_SIZE], rcx
    str w21, [x19, #16]    // mov [rbx + FB_WIDTH], r12d
    str w22, [x19, #20]    // mov [rbx + FB_HEIGHT], r13d
    mov w8, w21
    lsl w8, w8, #2
    str w8, [x19, #24]    // mov [rbx + FB_STRIDE], eax
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
fb_init.fail:
    str xzr, [x19]    // mov qword [rbx + FB_PIXELS], 0
    str xzr, [x19, #8]    // mov qword [rbx + FB_ALLOC_SIZE], 0
    str wzr, [x19, #16]    // mov dword [rbx + FB_WIDTH], 0
    str wzr, [x19, #20]    // mov dword [rbx + FB_HEIGHT], 0
    str wzr, [x19, #24]    // mov dword [rbx + FB_STRIDE], 0
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// fb_free(rdi=fb_ptr)
// ----------------------------------------------------------------------------
fb_free:
    str x19, [x28, #-8]!
    mov x19, x0
    ldr x0, [x19]    // mov rdi, [rbx + FB_PIXELS]
    ldr x1, [x19, #8]    // mov rsi, [rbx + FB_ALLOC_SIZE]
    cbz x0, fb_free.clear_fields
    call mem_free_pages
fb_free.clear_fields:
    str xzr, [x19]    // mov qword [rbx + FB_PIXELS], 0
    str xzr, [x19, #8]    // mov qword [rbx + FB_ALLOC_SIZE], 0
    str wzr, [x19, #16]    // mov dword [rbx + FB_WIDTH], 0
    str wzr, [x19, #20]    // mov dword [rbx + FB_HEIGHT], 0
    str wzr, [x19, #24]    // mov dword [rbx + FB_STRIDE], 0
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// fb_resize(rdi=fb_ptr, rsi=width, rdx=height) -> rax (0 ok, -1 err)
// ----------------------------------------------------------------------------
fb_resize:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2
// If dimensions unchanged and buffer exists, nothing to do
    ldr w14, [x19, #16]    // cmp dword [rbx + FB_WIDTH], r12d
    cmp w14, w21
    b.ne fb_resize.realloc
    ldr w14, [x19, #20]    // cmp dword [rbx + FB_HEIGHT], r13d
    cmp w14, w22
    b.ne fb_resize.realloc
    // cmp qword [rbx + FB_PIXELS], 0
    ldr x14, [x19]
    cbz x14, fb_resize.realloc
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
fb_resize.realloc:
    mov x0, x19
    call fb_free
    mov x0, x19
    mov w1, w21
    mov w2, w22
    call fb_init
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// fb_clear(rdi=fb_ptr, rsi=color_argb)
// SSE2 vectorized fill: 64 bytes (16 pixels) per iteration + clean tail.
// ----------------------------------------------------------------------------
fb_clear:
    ldr x2, [x0]    // mov rdx, [rdi + FB_PIXELS]
    cbz x2, fb_clear.done
    ldr w3, [x0, #16]    // mov ecx, [rdi + FB_WIDTH]
    ldr w8, [x0, #20]    // mov eax, [rdi + FB_HEIGHT]
    mul x3, x8, x3
    cbz x3, fb_clear.done
    fmov s0, w1
    dup v0.4s, v0.s[0]
    mov x4, x3
    lsr x4, x4, #4    // 16-pixel (64-byte) blocks
    cmp x4, #0
    b.eq fb_clear.tail4
fb_clear.loop16:
    str q0, [x2]
    str q0, [x2, #16]
    str q0, [x2, #32]
    str q0, [x2, #48]
    add x2, x2, #64
    subs x4, x4, #1
    b.ne fb_clear.loop16
fb_clear.tail4:
    and w3, w3, #0xf
    mov w4, w3
    lsr w4, w4, #2    // 4-pixel (16-byte) blocks
    cmp w4, #0
    b.eq fb_clear.tail1
fb_clear.loop4:
    str q0, [x2]
    add x2, x2, #16
    subs w4, w4, #1
    b.ne fb_clear.loop4
fb_clear.tail1:
    ands w3, w3, #0x3
    b.eq fb_clear.done
fb_clear.loop1:
    str w1, [x2]
    add x2, x2, #4
    subs w3, w3, #1
    b.ne fb_clear.loop1
fb_clear.done:
    return

// ----------------------------------------------------------------------------
// fb_set_clip(rdi=fb, esi=x, edx=y, ecx=w, r8d=h)
// Activates viewport/box clip rect clamped to [0..FB_WIDTH, 0..FB_HEIGHT].
// Syncs clip bounds with TrueType rasterizer via ttf_set_clip.
// ----------------------------------------------------------------------------
fb_set_clip:
    cbz x0, fb_set_clip.empty
    cmp w3, #0
    b.le fb_set_clip.empty
    cmp w4, #0
    b.le fb_set_clip.empty

    mov w8, w1    // x0
    add w5, w1, w3    // x1
    mov w9, w2    // y0
    add w10, w2, w4    // y1

    cmp w8, #0
    b.pl fb_set_clip.x0_ok
    mov w8, #0
fb_set_clip.x0_ok:
    ldr w15, [x0, #16]    // cmp r9d, [rdi + FB_WIDTH]
    cmp w5, w15
    b.le fb_set_clip.x1_ok
    ldr w5, [x0, #16]    // mov r9d, [rdi + FB_WIDTH]
fb_set_clip.x1_ok:
    cmp w9, #0
    b.pl fb_set_clip.y0_ok
    mov w9, #0
fb_set_clip.y0_ok:
    ldr w15, [x0, #20]    // cmp r11d, [rdi + FB_HEIGHT]
    cmp w10, w15
    b.le fb_set_clip.y1_ok
    ldr w10, [x0, #20]    // mov r11d, [rdi + FB_HEIGHT]
fb_set_clip.y1_ok:
    cmp w8, w5
    b.ge fb_set_clip.empty
    cmp w9, w10
    b.ge fb_set_clip.empty

    adrp x16, g_fb_clip_x0
    str w8, [x16, :lo12:g_fb_clip_x0]
    adrp x16, g_fb_clip_y0
    str w9, [x16, :lo12:g_fb_clip_y0]
    adrp x16, g_fb_clip_x1
    str w5, [x16, :lo12:g_fb_clip_x1]
    adrp x16, g_fb_clip_y1
    str w10, [x16, :lo12:g_fb_clip_y1]
    mov w14, #1
    adrp x16, g_fb_clip_active
    str w14, [x16, :lo12:g_fb_clip_active]

    mov w0, w8
    mov w1, w9
    mov w2, w5
    mov w3, w10
    b ttf_set_clip

fb_set_clip.empty:
    mov w8, #0
    adrp x16, g_fb_clip_x0
    str w8, [x16, :lo12:g_fb_clip_x0]
    adrp x16, g_fb_clip_y0
    str w8, [x16, :lo12:g_fb_clip_y0]
    adrp x16, g_fb_clip_x1
    str w8, [x16, :lo12:g_fb_clip_x1]
    adrp x16, g_fb_clip_y1
    str w8, [x16, :lo12:g_fb_clip_y1]
    mov w14, #1
    adrp x16, g_fb_clip_active
    str w14, [x16, :lo12:g_fb_clip_active]
    mov w0, #0
    mov w1, #0
    mov w2, #0
    mov w3, #0
    b ttf_set_clip

// ----------------------------------------------------------------------------
// fb_clear_clip(rdi=fb)
// Resets active clip rect to full framebuffer bounds.
// ----------------------------------------------------------------------------
fb_clear_clip:
    adrp x16, g_fb_clip_active
    str wzr, [x16, :lo12:g_fb_clip_active]
    adrp x16, g_fb_clip_x0
    str wzr, [x16, :lo12:g_fb_clip_x0]
    adrp x16, g_fb_clip_y0
    str wzr, [x16, :lo12:g_fb_clip_y0]
    cbz x0, fb_clear_clip.no_fb
    ldr w8, [x0, #16]    // mov eax, [rdi + FB_WIDTH]
    adrp x16, g_fb_clip_x1
    str w8, [x16, :lo12:g_fb_clip_x1]
    ldr w8, [x0, #20]    // mov eax, [rdi + FB_HEIGHT]
    adrp x16, g_fb_clip_y1
    str w8, [x16, :lo12:g_fb_clip_y1]
fb_clear_clip.no_fb:
    b ttf_clear_clip

// ----------------------------------------------------------------------------
// Internal: _fb_get_clip(rdi=fb) -> eax=cx0, edx=cy0, r10d=cx1, r11d=cy1
// Returns active clip bounds clamped to [0..FB_WIDTH, 0..FB_HEIGHT].
// Clobbers only eax, edx, r10d, r11d.
// ----------------------------------------------------------------------------
_fb_get_clip:
    mov w8, #0
    mov w2, #0
    ldr w9, [x0, #16]    // mov r10d, [rdi + FB_WIDTH]
    ldr w10, [x0, #20]    // mov r11d, [rdi + FB_HEIGHT]
    adrp x16, g_fb_clip_active
    ldr w14, [x16, :lo12:g_fb_clip_active]
    cbz w14, _fb_get_clip.done
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    cmp w14, w8
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    csel w8, w14, w8, gt
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    cmp w14, w2
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    csel w2, w14, w2, gt
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    cmp w14, w9
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    csel w9, w14, w9, lt
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    cmp w14, w10
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    csel w10, w14, w10, lt
_fb_get_clip.done:
    return

// ----------------------------------------------------------------------------
// fb_fill_rect_clipped(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb,
//                      [rsp+8]=clip_y0, [rsp+16]=clip_y1)
// ----------------------------------------------------------------------------
fb_fill_rect_clipped:
    ldr w9, [x28, #8]    // clip_y0
    ldr w10, [x28, #16]    // clip_y1
    b _fb_fill_rect_core

// ----------------------------------------------------------------------------
// fb_fill_rect(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
// Clips cleanly to active clip rect & [0..FB_WIDTH) x [0..FB_HEIGHT).
// Supports full ARGB alpha: a==0 skip, a==255 SSE2 opaque, 1..254 SSE2 blend.
// ----------------------------------------------------------------------------
fb_fill_rect:
    mov w9, #0    // clip_y0 = 0
    ldr w10, [x0, #20]    // mov r11d, [rdi + FB_HEIGHT]  ; clip_y1 = FB_HEIGHT

_fb_fill_rect_core:
// Extract alpha = (color >> 24) & 0xFF; return immediately if transparent (0)
    mov w8, w5
    lsr w8, w8, #24
    cbz w8, _fb_fill_rect_core.ret_early

// Check pixels & positive w, h
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, _fb_fill_rect_core.ret_early
    sxtw x1, w1    // x0
    sxtw x2, w2    // y0
    sxtw x3, w3    // w
    sxtw x4, w4    // h
    cmp x3, #0
    b.le _fb_fill_rect_core.ret_early
    cmp x4, #0
    b.le _fb_fill_rect_core.ret_early

// Clamp clip_y0/clip_y1 to [0..FB_HEIGHT] and intersect with active clip rect
    cmp w9, #0
    b.pl _fb_fill_rect_core.cy0_ok
    mov w9, #0
_fb_fill_rect_core.cy0_ok:
    ldr w15, [x0, #20]    // cmp r11d, [rdi + FB_HEIGHT]
    cmp w10, w15
    b.le _fb_fill_rect_core.cy1_ok
    ldr w10, [x0, #20]    // mov r11d, [rdi + FB_HEIGHT]
_fb_fill_rect_core.cy1_ok:

// Compute clip_x0 (in rbx? preserve rbx!) -> push rbx early so we have scratch
    str x19, [x28, #-8]!
    mov w8, #0    // clip_x0 = 0
    ldr w19, [x0, #16]    // mov ebx, [rdi + FB_WIDTH]  ; clip_x1 = FB_WIDTH
    adrp x16, g_fb_clip_active
    ldr w14, [x16, :lo12:g_fb_clip_active]
    cbz w14, _fb_fill_rect_core.clip_done
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    cmp w14, w8
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    csel w8, w14, w8, gt
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    cmp w14, w19
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    csel w19, w14, w19, lt
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    cmp w14, w9
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    csel w9, w14, w9, gt
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    cmp w14, w10
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    csel w10, w14, w10, lt
_fb_fill_rect_core.clip_done:
    cmp w8, w19
    b.ge _fb_fill_rect_core.ret_pop
    cmp w9, w10
    b.ge _fb_fill_rect_core.ret_pop

// x1 = x0 + w, y1 = y0 + h
    add x3, x1, x3    // x1
    add x4, x4, x2    // y1

// Clip X to [clip_x0..clip_x1]
    sxtw x8, w8
    cmp x1, x8
    b.ge _fb_fill_rect_core.x0_ok
    mov x1, x8
_fb_fill_rect_core.x0_ok:
    sxtw x8, w19
    cmp x3, x8
    b.le _fb_fill_rect_core.x1_ok
    mov x3, x8
_fb_fill_rect_core.x1_ok:
    subs x3, x3, x1    // clipped_w = x1 - x0
    b.le _fb_fill_rect_core.ret_pop

// Clip Y to [clip_y0..clip_y1]
    sxtw x9, w9
    sxtw x10, w10
    cmp x2, x9
    b.ge _fb_fill_rect_core.y0_ok
    mov x2, x9
_fb_fill_rect_core.y0_ok:
    cmp x4, x10
    b.le _fb_fill_rect_core.y1_ok
    mov x4, x10
_fb_fill_rect_core.y1_ok:
    subs x4, x4, x2    // clipped_h = y1 - y0
    b.le _fb_fill_rect_core.ret_pop

// Setup scanline base
// rdi=fb, rsi=x0, rdx=y0, rcx=clipped_w, r8=clipped_h, r9d=color
    ldrsw x19, [x0, #24]    // movsxd rbx, dword [rdi + FB_STRIDE]
    mov x9, x2
    mul x9, x19, x9
    ldr x15, [x0]    // add r10, [rdi + FB_PIXELS]
    add x9, x9, x15
    add x9, x9, x1, lsl #2    // row_ptr
    mov x10, x3    // clipped_w

// Branch on alpha: 0xFF = blazing-fast SSE2 opaque fill, 1..254 = SSE2 alpha blend
    mov w8, w5
    mov w3, w8
    lsr w3, w3, #24
    cmp w3, #255
    b.ne _fb_fill_rect_core.alpha_blend_fill

    fmov s0, w8
    dup v0.4s, v0.s[0]
_fb_fill_rect_core.row_loop:
    mov x0, x9
    mov x3, x10
    cmp x3, #16
    b.lo _fb_fill_rect_core.row_4
_fb_fill_rect_core.px16_loop:
    str q0, [x0]
    str q0, [x0, #16]
    str q0, [x0, #32]
    str q0, [x0, #48]
    add x0, x0, #64
    sub x3, x3, #16
    cmp x3, #16
    b.hs _fb_fill_rect_core.px16_loop
_fb_fill_rect_core.row_4:
    cmp x3, #4
    b.lo _fb_fill_rect_core.row_1
_fb_fill_rect_core.px4_loop:
    str q0, [x0]
    add x0, x0, #16
    sub x3, x3, #4
    cmp x3, #4
    b.hs _fb_fill_rect_core.px4_loop
_fb_fill_rect_core.row_1:
    cbz x3, _fb_fill_rect_core.next_row
_fb_fill_rect_core.px1_loop:
    str w8, [x0]
    add x0, x0, #4
    subs x3, x3, #1
    b.ne _fb_fill_rect_core.px1_loop
_fb_fill_rect_core.next_row:
    add x9, x9, x19
    subs x4, x4, #1
    b.ne _fb_fill_rect_core.row_loop
    ldr x19, [x28], #8
    return

_fb_fill_rect_core.alpha_blend_fill:
// SSE2 2-pixel + 1-pixel exact alpha blend:
// out = (src * a + dst * (255 - a) + 128) / 255
    movi v6.2d, #0
    fmov s1, w8    // color (B, G, R, A)
    zip1 v1.16b, v1.16b, v6.16b    // [B, G, R, A, 0, 0, 0, 0]
    fmov s3, w3    // alpha (1..254)
    mov v17.16b, v3.16b    // [a, a, a, a, 0, ...]
    mov v17.h[1], v3.h[0]
    mov v17.h[2], v3.h[0]
    mov v17.h[3], v3.h[0]
    mov v3.16b, v17.16b
    mul v1.8h, v1.8h, v3.8h    // src * a
    mov w2, #128
    fmov s4, w2
    mov v17.16b, v4.16b
    mov v17.h[1], v4.h[0]
    mov v17.h[2], v4.h[0]
    mov v17.h[3], v4.h[0]
    mov v4.16b, v17.16b
    add v1.8h, v1.8h, v4.8h    // src * a + 128
    zip1 v1.2d, v1.2d, v1.2d    // duplicate for 2 pixels

    mov w2, #255
    sub w2, w2, w3    // inv_a = 255 - a
    fmov s2, w2
    mov v17.16b, v2.16b
    mov v17.h[1], v2.h[0]
    mov v17.h[2], v2.h[0]
    mov v17.h[3], v2.h[0]
    mov v2.16b, v17.16b
    zip1 v2.2d, v2.2d, v2.2d    // [inv_a x 8]

    mov w2, #0xff000000
    fmov s5, w2
    dup v5.4s, v5.s[0]    // opaque alpha mask

_fb_fill_rect_core.ab_row_loop:
    mov x0, x9
    mov x3, x10
    cmp x3, #2
    b.lo _fb_fill_rect_core.ab_tail1
_fb_fill_rect_core.ab_px2_loop:
    ldr d0, [x0]
    zip1 v0.16b, v0.16b, v6.16b
    mul v0.8h, v0.8h, v2.8h    // dst * (255 - a)
    add v0.8h, v0.8h, v1.8h    // + src * a + 128
    mov v3.16b, v0.16b
    ushr v3.8h, v3.8h, #8
    add v0.8h, v0.8h, v3.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    orr v0.16b, v0.16b, v5.16b
    str d0, [x0]
    add x0, x0, #8
    sub x3, x3, #2
    cmp x3, #2
    b.hs _fb_fill_rect_core.ab_px2_loop
_fb_fill_rect_core.ab_tail1:
    cbz x3, _fb_fill_rect_core.ab_next_row
    ldr s0, [x0]
    zip1 v0.16b, v0.16b, v6.16b
    mul v0.8h, v0.8h, v2.8h
    add v0.8h, v0.8h, v1.8h
    mov v3.16b, v0.16b
    ushr v3.8h, v3.8h, #8
    add v0.8h, v0.8h, v3.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w2, s0
    orr w2, w2, #0xff000000
    str w2, [x0]
_fb_fill_rect_core.ab_next_row:
    add x9, x9, x19
    subs x4, x4, #1
    b.ne _fb_fill_rect_core.ab_row_loop

_fb_fill_rect_core.ret_pop:
    ldr x19, [x28], #8
_fb_fill_rect_core.ret_early:
    return

// ----------------------------------------------------------------------------
// fb_draw_hline(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=color_argb)
// ----------------------------------------------------------------------------
fb_draw_hline:
    mov w5, w4    // color
    mov w4, #1    // h = 1
    b fb_fill_rect

// ----------------------------------------------------------------------------
// fb_draw_rect_outline(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
// ----------------------------------------------------------------------------
fb_draw_rect_outline:
    cmp w3, #0
    b.le fb_draw_rect_outline.done
    cmp w4, #0
    b.le fb_draw_rect_outline.done
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    mov x19, x0    // fb
    mov w21, w1    // x
    mov w22, w2    // y
    mov w23, w3    // w
    mov w24, w4    // h
    mov w20, w5    // color

// Top edge: (x, y, w, 1)
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Bottom edge: (x, y + h - 1, w, 1)
    cmp w24, #1
    b.le fb_draw_rect_outline.out_done
    mov x0, x19
    mov w1, w21
    add w2, w22, w24
    sub w2, w2, #1
    mov w3, w23
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Left edge: (x, y + 1, 1, h - 2) (avoids corner double-blend for alpha!)
    cmp w24, #2
    b.le fb_draw_rect_outline.out_done
    mov x0, x19
    mov w1, w21
    add w2, w22, #1
    mov w3, #1
    sub w4, w24, #2
    mov w5, w20
    call fb_fill_rect

// Right edge: (x + w - 1, y + 1, 1, h - 2)
    cmp w23, #1
    b.le fb_draw_rect_outline.out_done
    mov x0, x19
    add w1, w21, w23
    sub w1, w1, #1
    add w2, w22, #1
    mov w3, #1
    sub w4, w24, #2
    mov w5, w20
    call fb_fill_rect

fb_draw_rect_outline.out_done:
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_draw_rect_outline.done:
    return

// ----------------------------------------------------------------------------
// fb_fill_rounded_rect(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
// Smooth rounded rectangle with default radius = 4px.
// ----------------------------------------------------------------------------
fb_fill_rounded_rect:
    mov w9, #4
    b _fb_fill_rounded_core

// ----------------------------------------------------------------------------
// fb_fill_rounded_rect_r(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb,
//                        [rsp+8]=radius)
// Smooth circular rounded rectangle for arbitrary radius (clamped to min(w/2,h/2,24)).
// Exact pixel-center circle chord: dx = (2*r - isqrt(4*r^2 - (2*r - 2*i - 1)^2)) >> 1.
// ----------------------------------------------------------------------------
fb_fill_rounded_rect_r:
    ldr w9, [x28, #8]    // radius

_fb_fill_rounded_core:
    cmp w3, #0
    b.le _fb_fill_rounded_core.done_early
    cmp w4, #0
    b.le _fb_fill_rounded_core.done_early
    cmp w9, #0
    b.le fb_fill_rect

// Clamp radius to min(w/2, h/2, 64)
    mov w8, w3
    lsr w8, w8, #1
    cmp w9, w8
    csel w9, w8, w9, gt
    mov w8, w4
    lsr w8, w8, #1
    cmp w9, w8
    csel w9, w8, w9, gt
    cmp w9, #127
    b.le _fb_fill_rounded_core.r_clamped
    mov w9, #127
_fb_fill_rounded_core.r_clamped:
    cmp w9, #0
    b.le fb_fill_rect

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #24    // 16-byte aligned

    mov x19, x0    // fb
    mov w21, w1    // x
    mov w22, w2    // y
    mov w23, w3    // w
    mov w24, w4    // h
    mov w20, w5    // color
    str w9, [x28]    // r
    lsl w8, w9, #1    // 2*r
    str w8, [x28, #4]    // two_r
    mul w8, w8, w8    // 4*r*r
    str w8, [x28, #8]    // four_r2
    str wzr, [x28, #12]    // i = 0

_fb_fill_rounded_core.corner_loop:
    ldr w8, [x28, #12]    // i
    ldr w15, [x28]    // i < r
    cmp w8, w15
    b.ge _fb_fill_rounded_core.middle_band

// dy = 2*r - 2*i - 1
    ldr w2, [x28, #4]    // 2*r
    lsl w3, w8, #1    // 2*i + 1
    add w3, w3, #1
    sub w2, w2, w3    // dy
    mul w2, w2, w2    // dy^2
    ldr w8, [x28, #8]    // 4*r^2
    sub w8, w8, w2    // 4*r^2 - dy^2
    scvtf d0, w8
    fsqrt d0, d0
    fmov x12, d0    // s = isqrt(4*r^2 - dy^2)
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d0
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    ldr w2, [x28, #4]    // 2*r
    sub w2, w2, w8    // 2*r - s
    lsr w2, w2, #1    // dx
    str w2, [x28, #16]    // save dx

    lsl w3, w2, #1    // 2*dx
    mov w8, w23
    subs w8, w8, w3    // span_w = w - 2*dx
    b.le _fb_fill_rounded_core.next_corner
    str w8, [x28, #20]    // save span_w

// Top scanline: (x + dx, y + i, span_w, 1)
    mov x0, x19
    add w1, w21, w2
    mov w2, w22
    ldr w15, [x28, #12]
    add w2, w2, w15
    mov w3, w8
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Bottom scanline: (x + dx, y + h - 1 - i, span_w, 1)
    mov x0, x19
    ldr w2, [x28, #16]
    add w1, w21, w2
    add w2, w22, w24
    sub w2, w2, #1
    ldr w15, [x28, #12]
    sub w2, w2, w15
    ldr w3, [x28, #20]
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

_fb_fill_rounded_core.next_corner:
    ldr w14, [x28, #12]
    add w14, w14, #1
    str w14, [x28, #12]
    b _fb_fill_rounded_core.corner_loop

_fb_fill_rounded_core.middle_band:
    ldr w8, [x28, #4]    // 2*r
    mov w4, w24
    subs w4, w4, w8    // h - 2*r
    b.le _fb_fill_rounded_core.done
    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w15, [x28]    // y + r
    add w2, w2, w15
    mov w3, w23
    mov w5, w20
    call fb_fill_rect

_fb_fill_rounded_core.done:
    add x28, x28, #24
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
_fb_fill_rounded_core.done_early:
    return

// ----------------------------------------------------------------------------
// Internal helper: _fb_blend_px
// Alpha-blends fg (in xmm5, 4x16-bit [B,G,R,A]) onto [rdi] using 4-bit alpha
// in eax (1..14). Uses preloaded constants:
//   xmm6 = 0, xmm7 = [8,8,8,8], xmm8 = [4369,4369,4369,4369], xmm9 = [15,15,15,15]
// Exact rounded division by 15: ((fg*a + bg*(15-a) + 8) * 4369) >> 16.
// Clobbers: eax, xmm0, xmm1, xmm2.
// ----------------------------------------------------------------------------
_fb_blend_px:
    ldr s0, [x0]
    zip1 v0.16b, v0.16b, v6.16b    // [bgB, bgG, bgR, bgA]
    fmov s1, w8
    mov v17.16b, v1.16b    // [a, a, a, a]
    mov v17.h[1], v1.h[0]
    mov v17.h[2], v1.h[0]
    mov v17.h[3], v1.h[0]
    mov v1.16b, v17.16b
    mov v2.16b, v9.16b
    sub v2.8h, v2.8h, v1.8h    // [15-a, 15-a, 15-a, 15-a]
    mul v0.8h, v0.8h, v2.8h    // bg * (15 - a)
    mul v1.8h, v1.8h, v5.8h    // fg * a
    add v0.8h, v0.8h, v1.8h    // fg*a + bg*(15-a)
    add v0.8h, v0.8h, v7.8h    // + 8
    umull v17.4s, v0.4h, v8.4h    // * 4369 >> 16 (100% exact / 15)
    umull2 v18.4s, v0.8h, v8.8h
    uzp2 v0.8h, v17.8h, v18.8h
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w8, s0
    orr w8, w8, #0xff000000
    str w8, [x0]
    return

// ----------------------------------------------------------------------------
// Internal helper: _fb_plot_aa_px
// Clips x=rsi against [eff_x0..r10d) and plots/blends at [r8 + rsi*4] with
// alpha=eax (1..15) and opaque color ebp.
// ----------------------------------------------------------------------------
_fb_plot_aa_px:
    cmp x1, #0
    b.mi _fb_plot_aa_px.skip
    adrp x16, g_fb_clip_active
    ldr w14, [x16, :lo12:g_fb_clip_active]
    cbz w14, _fb_plot_aa_px.x0_ok
    adrp x16, g_fb_clip_x0
    ldr w15, [x16, :lo12:g_fb_clip_x0]
    cmp w1, w15
    b.lt _fb_plot_aa_px.skip
_fb_plot_aa_px.x0_ok:
    cmp w1, w9
    b.ge _fb_plot_aa_px.skip
    add x0, x4, x1, lsl #2
    cmp w8, #15
    b.eq _fb_plot_aa_px.opaque
    b _fb_blend_px
_fb_plot_aa_px.opaque:
    str w20, [x0]
_fb_plot_aa_px.skip:
    return

// ----------------------------------------------------------------------------
// Internal: _fb_byte_to_cp(edi=byte) -> eax=unicode_codepoint
// ----------------------------------------------------------------------------
_fb_byte_to_cp:
    and w0, w0, #0xff
    cmp w0, #32
    b.lo _fb_byte_to_cp.sp
    cmp w0, #126
    b.ls _fb_byte_to_cp.direct
    cmp w0, #160
    b.hs _fb_byte_to_cp.direct
    cmp w0, #128
    b.eq _fb_byte_to_cp.euro
    cmp w0, #149
    b.eq _fb_byte_to_cp.bullet
    cmp w0, #150
    b.eq _fb_byte_to_cp.ndash
    cmp w0, #151
    b.eq _fb_byte_to_cp.mdash
_fb_byte_to_cp.sp:
    mov w8, #32
    return
_fb_byte_to_cp.direct:
    mov w8, w0
    return
_fb_byte_to_cp.euro:
    mov w8, #8364
    return
_fb_byte_to_cp.bullet:
    mov w8, #8226
    return
_fb_byte_to_cp.ndash:
    mov w8, #8211
    return
_fb_byte_to_cp.mdash:
    mov w8, #8212
    return

// ----------------------------------------------------------------------------
// fb_measure_text(rdi=str_ptr, rsi=str_len, rdx=flags) -> rax (width px)
// Uses TrueType when active and non-monospace; seamlessly falls back to font.asm.
// Uses real Bold TTF when loaded (avoids faux-bold inflation); shapes BiDi/Arabic.
// ----------------------------------------------------------------------------
fb_measure_text:
    cbz x0, fb_measure_text.ret_zero
    cmp x1, #0
    b.le fb_measure_text.ret_zero
    tst w2, #0x20    // test edx, LFLAG_MONO
    b.ne font_measure_text

    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov x21, x1
    mov w22, w2
    call ttf_is_active
    cbz w8, fb_measure_text.fallback

    tst w22, #0x1    // test r13d, LFLAG_BOLD
    b.eq fb_measure_text.style_ok
    mov w0, #1
    call ttf_set_style
fb_measure_text.style_ok:
    mov w2, #15    // body/UI TrueType size
    tst w22, #0x4    // test r13d, LFLAG_SCALE2
    b.eq fb_measure_text.px_ok
    mov w2, #26    // H1/scaled TrueType size
fb_measure_text.px_ok:
    mov x0, x19
    mov w1, w21
    call ttf_measure_text
    str x8, [x28, #-8]!    // save measured width (stack: 3+1 pushes = 4 -> sub rsp, 8 if calling!)
    sub x28, x28, #8
    tst w22, #0x1    // test r13d, LFLAG_BOLD
    b.eq fb_measure_text.restore_done
    call ttf_has_bold_font
    cbnz w8, fb_measure_text.reset_style    // real Bold TTF loaded -> exact width, no faux bold!
// Bold TTF missing: add +1px synthetic bold per codepoint
    mov x0, x19
    mov x1, x21
    mov w3, #0
fb_measure_text.bold_cnt:
    cmp x1, #0
    b.le fb_measure_text.bold_add
    stp x0, x3, [x28, #-16]!
    str x1, [x28, #-8]!
    sub x28, x28, #8
    call utf8_decode_next
    add x28, x28, #8
    ldp x1, x0, [x28], #16
    ldr x3, [x28], #8
    cmp w2, #0
    b.le fb_measure_text.bold_add
    add x0, x0, x2
    sub x1, x1, x2
    add w3, w3, #1
    b fb_measure_text.bold_cnt
fb_measure_text.bold_add:
    ldr x14, [x28, #8]
    add x14, x14, x3
    str x14, [x28, #8]
fb_measure_text.reset_style:
    mov w0, #0
    call ttf_set_style
fb_measure_text.restore_done:
    add x28, x28, #8
    ldp x8, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
fb_measure_text.fallback:
    mov x0, x19
    mov x1, x21
    mov w2, w22
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    b font_measure_text
fb_measure_text.ret_zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// fb_measure_text_scaled(rdi=str_ptr, rsi=str_len, rdx=flags) -> rax (width px)
// ----------------------------------------------------------------------------
fb_measure_text_scaled:
    orr w2, w2, #0x4    // or edx, LFLAG_SCALE2
    b fb_measure_text

// ----------------------------------------------------------------------------
// fb_draw_char(rdi=fb_ptr, rsi=x, rdx=y, rcx=ch, r8=fg_color, r9=flags) -> rax (advance_px)
// flags: bit0=bold, bit2=scale2, bit5=LFLAG_MONO (8x16 1-bit monospace)
// Proportional text uses TrueType (.ttf) when active, else 12x16 AA atlas.
// Honors active clip rect (fb_set_clip) in all paths!
// ----------------------------------------------------------------------------
fb_draw_char:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_draw_char.ret_zero
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #56    // 6 pushes + 56 = 104 + 8 ret = 112 (16-byte aligned)

    mov x19, x0    // fb_ptr
    str w1, [x28]    // base_x
    str w2, [x28, #4]    // base_y
    str w4, [x28, #8]    // fg_color
    str w5, [x28, #12]    // flags
    str w3, [x28, #16]    // ch

    tst w5, #0x20    // test r9d, LFLAG_MONO
    b.ne fb_draw_char.bitmap_char
    call ttf_is_active
    cbz w8, fb_draw_char.bitmap_char

// TrueType proportional glyph path (accepts full 32-bit Unicode codepoints!)
    ldr w8, [x28, #16]
    cmp w8, #255
    b.hi fb_draw_char.ttf_cp_ready
    mov w0, w8
    call _fb_byte_to_cp
fb_draw_char.ttf_cp_ready:
    mov w21, w8    // codepoint
    mov w22, #15    // px_size
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_SCALE2
    tst w14, #0x4
    b.eq fb_draw_char.ttf_px_ok
    mov w22, #26
fb_draw_char.ttf_px_ok:
    call ttf_get_style
    str w8, [x28, #40]    // save previous style
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.ttf_draw_now
    mov w0, #1
    call ttf_set_style
fb_draw_char.ttf_draw_now:
    mov x0, x19
    ldr w1, [x28]
    ldr w2, [x28, #4]
    mov w3, w21
    mov w4, w22
    ldr w5, [x28, #8]
    call ttf_draw_char
    str w8, [x28, #20]    // adv
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.ttf_restore
    call ttf_has_bold_font
    cbnz w8, fb_draw_char.ttf_restore    // real Bold TTF -> no synthetic overstrike!
// Subtle 1px horizontal overstrike only if Bold TTF missing
    mov x0, x19
    ldr w1, [x28]
    add w1, w1, #1
    ldr w2, [x28, #4]
    mov w3, w21
    mov w4, w22
    ldr w5, [x28, #8]
    call ttf_draw_char
    ldr w14, [x28, #20]
    add w14, w14, #1
    str w14, [x28, #20]
fb_draw_char.ttf_restore:
    ldr w0, [x28, #40]
    call ttf_set_style
    b fb_draw_char.done

fb_draw_char.bitmap_char:
// Compute advance width in [rsp + 20] (returned in rax)
    ldrb w0, [x28, #16]
    ldr w1, [x28, #12]
    call font_prop_advance
    str w8, [x28, #20]    // advance_px

// Load effective clip bounds into [rsp+40..52]
    mov x0, x19
    call _fb_get_clip
    cmp w8, w9
    b.ge fb_draw_char.done
    cmp w2, w10
    b.ge fb_draw_char.done
    str w8, [x28, #40]    // eff_x0
    str w2, [x28, #44]    // eff_y0
    str w9, [x28, #48]    // eff_x1
    str w10, [x28, #52]    // eff_y1

    ldr w1, [x28]    // base_x
    ldr w2, [x28, #4]    // base_y
    ldr w5, [x28, #12]    // flags

    tst w5, #0x20    // test r9d, LFLAG_MONO
    b.ne fb_draw_char.mono_path

// ========================================================================
// Proportional 4-bit Anti-Aliased Sans-Serif Path
// ========================================================================
// Quick reject if completely outside effective clip rect
    mov w8, #13    // max glyph draw width (12 + 1 bold)
    mov w3, #16    // glyph draw height
    tst w5, #0x4    // test r9d, LFLAG_SCALE2
    b.eq fb_draw_char.prop_vis
    mov w8, #26
    mov w3, #32
fb_draw_char.prop_vis:
    add w9, w1, w8
    ldr w15, [x28, #40]
    cmp w9, w15
    b.le fb_draw_char.done
    ldr w15, [x28, #48]
    cmp w1, w15
    b.ge fb_draw_char.done
    add w9, w2, w3
    ldr w15, [x28, #44]
    cmp w9, w15
    b.le fb_draw_char.done
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.done

// Get 96-byte 4-bit AA glyph pointer
    ldrb w0, [x28, #16]
    mov w1, #0
    call font_prop_glyph
    mov x21, x8    // glyph_row_ptr

    ldr x22, [x19]    // mov r13, [rbx + FB_PIXELS]
    ldrsw x23, [x19, #24]    // movsxd r14, dword [rbx + FB_STRIDE]
    ldr w20, [x28, #8]    // fg_color

// Preload SSE2 alpha-blending constants (xmm5..xmm9)
    movi v6.2d, #0
    fmov s5, w20
    zip1 v5.16b, v5.16b, v6.16b    // [fgB, fgG, fgR, fgA]
    mov w8, #8
    fmov s7, w8
    mov v17.16b, v7.16b    // [8, 8, 8, 8]
    mov v17.h[1], v7.h[0]
    mov v17.h[2], v7.h[0]
    mov v17.h[3], v7.h[0]
    mov v7.16b, v17.16b
    mov w8, #4369
    fmov s8, w8
    mov v17.16b, v8.16b    // [4369, 4369, 4369, 4369]
    mov v17.h[1], v8.h[0]
    mov v17.h[2], v8.h[0]
    mov v17.h[3], v8.h[0]
    mov v8.16b, v17.16b
    mov w8, #15
    fmov s9, w8
    mov v17.16b, v9.16b    // [15, 15, 15, 15]
    mov v17.h[1], v9.h[0]
    mov v17.h[2], v9.h[0]
    mov v17.h[3], v9.h[0]
    mov v9.16b, v17.16b

// max_cols = 13 if bold else 12
    mov w8, #12
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.set_cols
    mov w8, #13
fb_draw_char.set_cols:
    str w8, [x28, #24]    // max_cols

    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_SCALE2
    tst w14, #0x4
    b.ne fb_draw_char.prop_scale2

// --- Proportional 1x rendering ---
    mov w24, #0    // gy = 0..15
fb_draw_char.prow1:
// Skip completely empty glyph rows (6 bytes)
    ldr w8, [x21]
    ldrh w2, [x21, #4]
    orr w8, w8, w2
    cmp w8, #0
    b.eq fb_draw_char.pnext_row1

    ldrsw x2, [x28, #4]
    add x2, x2, x24    // py = base_y + gy
    ldr w15, [x28, #44]
    cmp w2, w15
    b.lt fb_draw_char.pnext_row1
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.done

    mov x4, x2
    mul x4, x23, x4
    add x4, x4, x22    // row_ptr = pixels + py * stride

    ldrsw x5, [x28]    // px = base_x
    ldr w9, [x28, #48]    // eff_x1
    mov w3, #0    // gx = 0..max_cols-1
    mov w10, #0    // prev_a = 0 (for bold)

fb_draw_char.pcol1:
    cmp w3, #12
    b.hs fb_draw_char.pcol1_tail
    mov w2, w3
    lsr w2, w2, #1
    ldrb w8, [x21, x2]
    tst w3, #0x1
    b.ne fb_draw_char.pcol1_lo
    lsr w8, w8, #4
    b fb_draw_char.pcol1_alpha
fb_draw_char.pcol1_lo:
    and w8, w8, #0xf
    b fb_draw_char.pcol1_alpha
fb_draw_char.pcol1_tail:
    mov w8, #0
fb_draw_char.pcol1_alpha:
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.pcol1_nobold
    mov w2, w8    // save raw a
    cmp w8, w10
    csel w8, w10, w8, lo    // eff_a = max(a, prev_a)
    mov w10, w2    // prev_a = raw a
fb_draw_char.pcol1_nobold:
    cbz w8, fb_draw_char.pcol1_next
    ldr w15, [x28, #40]
    cmp w5, w15
    b.lt fb_draw_char.pcol1_next
    cmp w5, w9
    b.ge fb_draw_char.pnext_row1
    add x0, x4, x5, lsl #2
    cmp w8, #15
    b.eq fb_draw_char.pcol1_opaque
    call _fb_blend_px
    b fb_draw_char.pcol1_next
fb_draw_char.pcol1_opaque:
    str w20, [x0]
fb_draw_char.pcol1_next:
    add x5, x5, #1
    add w3, w3, #1
    ldr w15, [x28, #24]
    cmp w3, w15
    b.lo fb_draw_char.pcol1

fb_draw_char.pnext_row1:
    add x21, x21, #6
    add x24, x24, #1
    cmp x24, #16
    b.lo fb_draw_char.prow1
    b fb_draw_char.done

// --- Proportional 2x (scale2) rendering ---
fb_draw_char.prop_scale2:
    mov w24, #0    // gy = 0..15
fb_draw_char.prow2:
    ldr w8, [x21]
    ldrh w2, [x21, #4]
    orr w8, w8, w2
    cmp w8, #0
    b.eq fb_draw_char.pnext_row2

    ldrsw x2, [x28, #4]
    add x2, x2, x24, lsl #1    // py0 = base_y + gy*2
    str x2, [x28, #32]    // save py0
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.done

    ldrsw x5, [x28]    // px = base_x
    ldr w9, [x28, #48]    // eff_x1
    mov w3, #0    // gx = 0..max_cols-1
    mov w10, #0    // prev_a = 0

fb_draw_char.pcol2:
    cmp w3, #12
    b.hs fb_draw_char.pcol2_tail
    mov w2, w3
    lsr w2, w2, #1
    ldrb w8, [x21, x2]
    tst w3, #0x1
    b.ne fb_draw_char.pcol2_lo
    lsr w8, w8, #4
    b fb_draw_char.pcol2_alpha
fb_draw_char.pcol2_lo:
    and w8, w8, #0xf
    b fb_draw_char.pcol2_alpha
fb_draw_char.pcol2_tail:
    mov w8, #0
fb_draw_char.pcol2_alpha:
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.pcol2_nobold
    mov w2, w8
    cmp w8, w10
    csel w8, w10, w8, lo
    mov w10, w2
fb_draw_char.pcol2_nobold:
    cbz w8, fb_draw_char.pcol2_next
    str w8, [x28, #28]    // save eff_a

// Row py0
    ldr x2, [x28, #32]
    ldr w15, [x28, #44]
    cmp w2, w15
    b.lt fb_draw_char.pcol2_r1
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.pcol2_r1
    mov x4, x2
    mul x4, x23, x4
    add x4, x4, x22
    mov x1, x5
    ldr w8, [x28, #28]
    call _fb_plot_aa_px
    add x1, x5, #1
    ldr w8, [x28, #28]
    call _fb_plot_aa_px

fb_draw_char.pcol2_r1:
// Row py0 + 1
    ldr x2, [x28, #32]
    add x2, x2, #1
    ldr w15, [x28, #44]
    cmp w2, w15
    b.lt fb_draw_char.pcol2_next
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.pcol2_next
    mov x4, x2
    mul x4, x23, x4
    add x4, x4, x22
    mov x1, x5
    ldr w8, [x28, #28]
    call _fb_plot_aa_px
    add x1, x5, #1
    ldr w8, [x28, #28]
    call _fb_plot_aa_px

fb_draw_char.pcol2_next:
    add x5, x5, #2
    add w3, w3, #1
    ldr w15, [x28, #24]
    cmp w3, w15
    b.lo fb_draw_char.pcol2

fb_draw_char.pnext_row2:
    add x21, x21, #6
    add x24, x24, #1
    cmp x24, #16
    b.lo fb_draw_char.prow2
    b fb_draw_char.done

// ========================================================================
// Monospace 8x16 1-bit Path (LFLAG_MONO)
// ========================================================================
fb_draw_char.mono_path:
// Quick reject if completely outside effective clip rect
    mov w8, #8
    tst w5, #0x4    // test r9d, LFLAG_SCALE2
    b.eq fb_draw_char.chk_vis
    mov w8, #16
fb_draw_char.chk_vis:
    add w9, w1, w8
    ldr w15, [x28, #40]
    cmp w9, w15
    b.le fb_draw_char.done
    ldr w15, [x28, #48]
    cmp w1, w15
    b.ge fb_draw_char.done
    lsl w9, w8, #1    // char_h = 16 or 32
    add w9, w9, w2
    ldr w15, [x28, #44]
    cmp w9, w15
    b.le fb_draw_char.done
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.done

// Get glyph pointer
    ldrb w0, [x28, #16]
    call font_get_glyph
    mov x21, x8    // glyph_ptr (16 bytes)

    ldr x22, [x19]    // mov r13, [rbx + FB_PIXELS]  ; pixels
    ldrsw x23, [x19, #24]    // movsxd r14, dword [rbx + FB_STRIDE]
    ldr w20, [x28, #8]    // fg_color
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_SCALE2
    tst w14, #0x4
    b.ne fb_draw_char.draw_scale2

// --- Normal 8x16 rendering ---
    mov w24, #0    // row = 0..15
fb_draw_char.row1:
    ldrb w8, [x21, x24]
    cbz w8, fb_draw_char.next_row1
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.no_bold1
    mov w2, w8
    lsr w2, w2, #1
    orr w8, w8, w2
fb_draw_char.no_bold1:
    ldrsw x2, [x28, #4]
    add x2, x2, x24    // py = base_y + row
    ldr w15, [x28, #44]
    cmp w2, w15
    b.lt fb_draw_char.next_row1
    ldr w15, [x28, #52]
    cmp w2, w15
    b.ge fb_draw_char.done

// row_base = pixels + py * stride
    mov x4, x2
    mul x4, x23, x4
    add x4, x4, x22

    ldrsw x5, [x28]    // px = base_x
    ldr w9, [x28, #48]    // eff_x1
    mov w3, #8    // 8 columns (bit 7 down to bit 0)
fb_draw_char.col1:
    tst w8, #0x80
    b.eq fb_draw_char.skip_px1
    ldr w15, [x28, #40]
    cmp w5, w15
    b.lt fb_draw_char.skip_px1
    cmp w5, w9
    b.ge fb_draw_char.next_row1
    str w20, [x4, x5, lsl #2]
fb_draw_char.skip_px1:
    lsl w14, w8, #1
    bfi x8, x14, #0, #8
    add x5, x5, #1
    subs w3, w3, #1
    b.ne fb_draw_char.col1
fb_draw_char.next_row1:
    add x24, x24, #1
    cmp x24, #16
    b.lo fb_draw_char.row1
    b fb_draw_char.done

// --- Scale2 16x32 rendering (each glyph bit = 2x2 block) ---
fb_draw_char.draw_scale2:
    mov w24, #0    // row = 0..15
fb_draw_char.row2:
    ldrb w8, [x21, x24]
    cbz w8, fb_draw_char.next_row2
    ldr w14, [x28, #12]    // test dword [rsp + 12], LFLAG_BOLD
    tst w14, #0x1
    b.eq fb_draw_char.no_bold2
    mov w2, w8
    lsr w2, w2, #1
    orr w8, w8, w2
fb_draw_char.no_bold2:
    ldrsw x2, [x28, #4]
    add x2, x2, x24, lsl #1    // py0 = base_y + row*2
    ldr w9, [x28, #48]    // eff_x1
    ldr w10, [x28, #52]    // eff_y1

    ldrsw x5, [x28]    // px = base_x
    mov w3, #8
fb_draw_char.col2:
    tst w8, #0x80
    b.eq fb_draw_char.skip_px2
// Plot 2x2 at (r9, rdx), (r9+1, rdx), (r9, rdx+1), (r9+1, rdx+1)
    ldr w15, [x28, #44]
    cmp w2, w15
    b.lt fb_draw_char.s2_row1
    cmp w2, w10
    b.ge fb_draw_char.s2_row1
    mov x4, x2
    mul x4, x23, x4
    add x4, x4, x22
    ldr w15, [x28, #40]
    cmp w5, w15
    b.lt fb_draw_char.s2_r0_c1
    cmp w5, w9
    b.ge fb_draw_char.s2_row1
    str w20, [x4, x5, lsl #2]
fb_draw_char.s2_r0_c1:
    add x1, x5, #1
    ldr w15, [x28, #40]
    cmp w1, w15
    b.lt fb_draw_char.s2_row1
    cmp w1, w9
    b.ge fb_draw_char.s2_row1
    str w20, [x4, x1, lsl #2]
fb_draw_char.s2_row1:
    add x0, x2, #1
    ldr w15, [x28, #44]
    cmp w0, w15
    b.lt fb_draw_char.skip_px2
    cmp w0, w10
    b.ge fb_draw_char.skip_px2
    mov x4, x0
    mul x4, x23, x4
    add x4, x4, x22
    ldr w15, [x28, #40]
    cmp w5, w15
    b.lt fb_draw_char.s2_r1_c1
    cmp w5, w9
    b.ge fb_draw_char.skip_px2
    str w20, [x4, x5, lsl #2]
fb_draw_char.s2_r1_c1:
    add x1, x5, #1
    ldr w15, [x28, #40]
    cmp w1, w15
    b.lt fb_draw_char.skip_px2
    cmp w1, w9
    b.ge fb_draw_char.skip_px2
    str w20, [x4, x1, lsl #2]
fb_draw_char.skip_px2:
    lsl w14, w8, #1
    bfi x8, x14, #0, #8
    add x5, x5, #2
    subs w3, w3, #1
    b.ne fb_draw_char.col2
fb_draw_char.next_row2:
    add x24, x24, #1
    cmp x24, #16
    b.lo fb_draw_char.row2

fb_draw_char.done:
    ldr w8, [x28, #20]    // return advance_px
    add x28, x28, #56
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
fb_draw_char.ret_zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// fb_draw_text(rdi=fb_ptr, rsi=x, rdx=y, rcx=str_ptr, r8=str_len, r9=fg_color,
//              [rsp+8]=flags) -> rax (total_advance_px)
// flags: bit0=bold, bit1=underline, bit2=scale2, bit5=mono
// ----------------------------------------------------------------------------
fb_draw_text:
    ldr w8, [x28, #8]    // flags (before pushes)
    cbz x3, fb_draw_text.ret_zero
    cmp x4, #0
    b.le fb_draw_text.ret_zero

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #24    // 16-byte aligned

    mov x19, x0    // fb_ptr
    str w1, [x28]    // start_x
    mov w21, w1    // cur_x
    mov w22, w2    // y
    mov x23, x3    // str_ptr
    mov x24, x4    // str_len
    str w5, [x28, #4]    // fg_color
    str w8, [x28, #8]    // flags
    mov w20, #0    // total_adv = 0

    tst w8, #0x20    // test eax, LFLAG_MONO
    b.ne fb_draw_text.ch_loop
    call ttf_is_active
    cbz w8, fb_draw_text.ch_loop

// TrueType text loop with fast-path ASCII/Latin & BiDi/Arabic shaping
// Scan for any byte >= 0xD6; if found, shape via ttf_shape_bidi!
    mov w3, #0
fb_draw_text.bidi_scan:
    cmp x3, x24
    b.hs fb_draw_text.ttf_loop
    ldrb w14, [x23, x3]
    cmp w14, #214
    b.hs fb_draw_text.ttf_bidi_path
    add x3, x3, #1
    b fb_draw_text.bidi_scan

fb_draw_text.ttf_bidi_path:
    sub x28, x28, #2048    // 512 u32 shaped codepoints (keeps 16-byte align!)
    mov x0, x23
    mov x1, x24
    mov x2, x28
    mov w3, #512
    call ttf_shape_bidi    // eax = num_cps
    mov w23, w8    // num_cps
    mov w24, #0    // idx = 0
fb_draw_text.ttf_bd_loop:
    cmp w24, w23
    b.ge fb_draw_text.ttf_bd_done
    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w3, [x28, x24, lsl #2]
    ldr w4, [x28, #2052]
    ldr w5, [x28, #2056]
    call fb_draw_char
    add w21, w21, w8
    add w20, w20, w8
    add w24, w24, #1
    b fb_draw_text.ttf_bd_loop
fb_draw_text.ttf_bd_done:
    add x28, x28, #2048
    b fb_draw_text.after_chars

fb_draw_text.ttf_loop:
    cmp x24, #0
    b.le fb_draw_text.after_chars
    ldr w15, [x19, #16]    // cmp r12d, [rbx + FB_WIDTH]
    cmp w21, w15
    b.ge fb_draw_text.ttf_measure_tail
    mov x0, x23
    mov x1, x24
    call utf8_decode_next    // eax = codepoint, edx = bytes_consumed
    cmp w2, #0
    b.le fb_draw_text.after_chars
    add x23, x23, x2
    sub x24, x24, x2
    mov x0, x19
    mov w1, w21
    mov w2, w22
    mov w3, w8    // full Unicode codepoint
    ldr w4, [x28, #4]
    ldr w5, [x28, #8]
    call fb_draw_char
    add w21, w21, w8
    add w20, w20, w8
    b fb_draw_text.ttf_loop

fb_draw_text.ttf_measure_tail:
    mov x0, x23
    mov x1, x24
    ldr w2, [x28, #8]
    call fb_measure_text
    add w20, w20, w8
    b fb_draw_text.after_chars

fb_draw_text.ch_loop:
    cmp x24, #0
    b.le fb_draw_text.after_chars

// If cur_x is past right edge of fb, fast-measure remaining tail & stop drawing
    ldr w15, [x19, #16]    // cmp r12d, [rbx + FB_WIDTH]
    cmp w21, w15
    b.ge fb_draw_text.measure_tail

    mov x0, x23
    mov x1, x24
    call utf8_decode_next    // eax = cp, edx = consumed
    cmp w2, #0
    b.le fb_draw_text.after_chars
    add x23, x23, x2
    sub x24, x24, x2
// Map BMP codepoint to internal bitmap byte for 8x16/12x16 fallback
    cmp w8, #255
    b.ls fb_draw_text.bm_ch_ok
    mov w13, #8211
    cmp w8, w13
    b.eq fb_draw_text.bm_ndash
    mov w13, #8212
    cmp w8, w13
    b.eq fb_draw_text.bm_mdash
    mov w13, #8226
    cmp w8, w13
    b.eq fb_draw_text.bm_bull
    mov w13, #8364
    cmp w8, w13
    b.eq fb_draw_text.bm_euro
    mov w8, #63
    b fb_draw_text.bm_ch_ok
fb_draw_text.bm_ndash:
    mov w8, #150
    b fb_draw_text.bm_ch_ok
fb_draw_text.bm_mdash:
    mov w8, #151
    b fb_draw_text.bm_ch_ok
fb_draw_text.bm_bull:
    mov w8, #149
    b fb_draw_text.bm_ch_ok
fb_draw_text.bm_euro:
    mov w8, #128
fb_draw_text.bm_ch_ok:
    str w8, [x28, #12]    // save mapped byte
    mov w0, w8
    ldr w1, [x28, #8]
    call font_prop_advance
    str w8, [x28, #16]    // char_adv

// Skip drawing if glyph is completely left of viewport (margin for bold/scale2)
    add w3, w21, w8
    add w3, w3, #4
    cmp w3, #0
    b.le fb_draw_text.adv_char

    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w3, [x28, #12]
    ldr w4, [x28, #4]
    ldr w5, [x28, #8]
    call fb_draw_char

fb_draw_text.adv_char:
    ldr w8, [x28, #16]
    add w21, w21, w8
    add w20, w20, w8
    b fb_draw_text.ch_loop

fb_draw_text.measure_tail:
    mov x0, x23
    mov x1, x24
    ldr w2, [x28, #8]
    call font_measure_text
    add w20, w20, w8

fb_draw_text.after_chars:
    ldr w14, [x28, #8]    // test dword [rsp + 8], LFLAG_UNDERLINE
    tst w14, #0x2
    b.eq fb_draw_text.done
    cmp w20, #0
    b.le fb_draw_text.done
    mov w2, w22
    add w2, w2, #14    // y + 14 for normal
    ldr w14, [x28, #8]    // test dword [rsp + 8], LFLAG_SCALE2
    tst w14, #0x4
    b.eq fb_draw_text.ul_draw
    add w2, w2, #14    // y + 28 for scale2
fb_draw_text.ul_draw:
    mov x0, x19
    ldr w1, [x28]    // start_x
    mov w3, w20    // exact proportional/mono width
    ldr w4, [x28, #4]    // fg_color
    str w2, [x28, #16]    // save uy
    call fb_draw_hline
    ldr w14, [x28, #8]    // test dword [rsp + 8], LFLAG_SCALE2
    tst w14, #0x4
    b.eq fb_draw_text.done
// Thicker 2px underline for scale2
    mov x0, x19
    ldr w1, [x28]
    ldr w2, [x28, #16]
    add w2, w2, #1
    mov w3, w20
    ldr w4, [x28, #4]
    call fb_draw_hline

fb_draw_text.done:
    mov w8, w20    // return total_advance_px
    add x28, x28, #24
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
    return
fb_draw_text.ret_zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// Convenience wrappers: fb_draw_text_bold, fb_draw_text_scaled, fb_draw_text_mono
// Signature: (rdi=fb, rsi=x, rdx=y, rcx=str, r8=len, r9=fg) -> rax (advance_px)
// ----------------------------------------------------------------------------
fb_draw_text_bold:
    sub x28, x28, #16
    mov x14, #1    // mov qword [rsp], LFLAG_BOLD
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    return

fb_draw_text_scaled:
    sub x28, x28, #16
    mov x14, #4    // mov qword [rsp], LFLAG_SCALE2
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    return

fb_draw_text_mono:
    sub x28, x28, #16
    mov x14, #32    // mov qword [rsp], LFLAG_MONO
    str x14, [x28]
    call fb_draw_text
    add x28, x28, #16
    return

// ----------------------------------------------------------------------------
// fb_blit_image_scaled(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
//                      r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h)
// Nearest-neighbor scaling with proper alpha blending (fast path for a==255,
// skip for a==0). Clips cleanly to framebuffer bounds.
// ----------------------------------------------------------------------------
fb_blit_image_scaled:
    ldr w9, [x28, #8]    // src_w
    ldr w10, [x28, #16]    // src_h
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_blit_image_scaled.ret_now
    cbz x5, fb_blit_image_scaled.ret_now
    cmp w3, #0
    b.le fb_blit_image_scaled.ret_now
    cmp w4, #0
    b.le fb_blit_image_scaled.ret_now
    cmp w9, #0
    b.le fb_blit_image_scaled.ret_now
    cmp w10, #0
    b.le fb_blit_image_scaled.ret_now

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #56

// Stack layout:
// [rsp+0]  = fb_ptr
// [rsp+8]  = src_pixels
// [rsp+16] = dst_x (i32)
// [rsp+20] = dst_y (i32)
// [rsp+24] = dst_w (i32)
// [rsp+28] = dst_h (i32)
// [rsp+32] = src_w (i32)
// [rsp+36] = src_h (i32)
// [rsp+40] = eff_x0 (i32)
// [rsp+44] = eff_x1 (i32)
// [rsp+48] = eff_y0 (i32)
// [rsp+52] = eff_y1 (i32)
    str x0, [x28]
    str x5, [x28, #8]
    str w1, [x28, #16]
    str w2, [x28, #20]
    str w3, [x28, #24]
    str w4, [x28, #28]
    str w9, [x28, #32]
    str w10, [x28, #36]
    call _fb_get_clip    // eax=cx0, edx=cy0, r10d=cx1, r11d=cy1
    cmp w8, w9
    b.ge fb_blit_image_scaled.done
    cmp w2, w10
    b.ge fb_blit_image_scaled.done
    str w8, [x28, #40]    // eff_x0
    str w9, [x28, #44]    // eff_x1
    str w2, [x28, #48]    // eff_y0
    str w10, [x28, #52]    // eff_y1

    mov w21, #0    // dy = 0
fb_blit_image_scaled.y_loop:
    ldr w15, [x28, #28]    // dy < dst_h
    cmp w21, w15
    b.ge fb_blit_image_scaled.done
    ldr w8, [x28, #20]
    add w8, w8, w21    // py = dst_y + dy
    ldr w15, [x28, #48]    // py < eff_y0
    cmp w8, w15
    b.lt fb_blit_image_scaled.next_y
    ldr w15, [x28, #52]    // py >= eff_y1
    cmp w8, w15
    b.ge fb_blit_image_scaled.done

// dst_row = fb_pixels + py * stride
    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w8
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]  ; r13 = dst_row
    add x22, x22, x15

// sy = (dy * src_h) / dst_h
    mov w8, w21
    ldr w14, [x28, #36]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #28]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
// src_row = src_pixels + sy * src_w * 4
    ldr w3, [x28, #32]
    mul x8, x3, x8
    lsl x8, x8, #2
    ldr x15, [x28, #8]
    add x8, x8, x15
    mov x23, x8    // r14 = src_row

    mov w24, #0    // dx = 0
fb_blit_image_scaled.x_loop:
    ldr w15, [x28, #24]    // dx < dst_w
    cmp w24, w15
    b.ge fb_blit_image_scaled.next_y
    ldr w19, [x28, #16]
    add w19, w19, w24    // px = dst_x + dx
    ldr w15, [x28, #40]    // px < eff_x0
    cmp w19, w15
    b.lt fb_blit_image_scaled.next_x
    ldr w15, [x28, #44]    // px >= eff_x1
    cmp w19, w15
    b.ge fb_blit_image_scaled.next_y

// sx = (dx * src_w) / dst_w
    mov w8, w24
    ldr w14, [x28, #32]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #24]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12

    ldr w1, [x23, x8, lsl #2]    // src_pix (B, G, R, A)
    mov w3, w1
    lsr w3, w3, #24    // alpha = 0..255
    cbz w3, fb_blit_image_scaled.next_x    // fully transparent
    cmp w3, #255
    b.eq fb_blit_image_scaled.opaque

// Alpha blend: out_c = (src_c * a + dst_c * (255 - a) + 127) / 255
// Exact div 255 for v in [0..65152]: (v + 1 + (v >> 8)) >> 8
    mov w20, #255
    sub w20, w20, w3    // inv_a = 255 - a
    sxtw x19, w19
    ldr w0, [x22, x19, lsl #2]    // dst_pix

// Blue (bits 0..7)
    mov w8, w1
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    mov w5, w8    // out_b

// Green (bits 8..15)
    mov w8, w1
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #8
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #8
    orr w5, w5, w8

// Red (bits 16..23)
    mov w8, w1
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #16
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #16
    orr w5, w5, w8
    orr w5, w5, #0xff000000

    str w5, [x22, x19, lsl #2]
    b fb_blit_image_scaled.next_x

fb_blit_image_scaled.opaque:
    sxtw x19, w19
    str w1, [x22, x19, lsl #2]

fb_blit_image_scaled.next_x:
    add w24, w24, #1
    b fb_blit_image_scaled.x_loop

fb_blit_image_scaled.next_y:
    add w21, w21, #1
    b fb_blit_image_scaled.y_loop

fb_blit_image_scaled.done:
    add x28, x28, #56
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_blit_image_scaled.ret_now:
    return

// ----------------------------------------------------------------------------
// fb_blit_alpha_mask(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
//                    r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h, [rsp+24]=tint_argb)
// Composites tint_argb through the aspect-fitted (contain+center) alpha channel
// of src_pixels onto the framebuffer. Used for CSS mask-image / -webkit-mask-image.
// ----------------------------------------------------------------------------
fb_blit_alpha_mask:
    ldr w9, [x28, #8]    // src_w
    ldr w10, [x28, #16]    // src_h
    ldr w8, [x28, #24]    // tint_argb
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_blit_alpha_mask.ret_now
    cbz x5, fb_blit_alpha_mask.ret_now
    cmp w3, #0
    b.le fb_blit_alpha_mask.ret_now
    cmp w4, #0
    b.le fb_blit_alpha_mask.ret_now
    cmp w9, #0
    b.le fb_blit_alpha_mask.ret_now
    cmp w10, #0
    b.le fb_blit_alpha_mask.ret_now
    tst w8, #0xff000000
    b.eq fb_blit_alpha_mask.ret_now

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #72    // 6 pushes + ret = 56; + 72 = 128 (16-byte aligned!)

// Preserve tint_argb, src_w, src_h, fb, src_pixels
    str x0, [x28]    // fb_ptr
    str x5, [x28, #8]    // src_pixels
    str w9, [x28, #32]    // src_w
    str w10, [x28, #36]    // src_h
    str w8, [x28, #56]    // tint_argb
    lsr w8, w8, #24
    str w8, [x28, #60]    // tint_alpha (1..255)

// Aspect-fit (contain + center) src_w x src_h into dst_w x dst_h
// Compare dst_w * src_h vs dst_h * src_w
    mov w21, w3    // fit_w = dst_w
    mov w22, w4    // fit_h = dst_h
    mov w8, w3
    mul w8, w10, w8    // dst_w * src_h
    mov w19, w4
    mul w19, w9, w19    // dst_h * src_w
    cmp w8, w19
    b.eq fb_blit_alpha_mask.fit_ok
    b.gt fb_blit_alpha_mask.fit_by_h
// Width-constrained: fit_h = max(1, (dst_w * src_h) / src_w)
    str x2, [x28, #-8]!
    mov w2, #0
    mov w15, w9
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    cmp w8, #1
    b.ge fb_blit_alpha_mask.fh_ok
    mov w8, #1
fb_blit_alpha_mask.fh_ok:
    mov w22, w8
    b fb_blit_alpha_mask.fit_ok
fb_blit_alpha_mask.fit_by_h:
// Height-constrained: fit_w = max(1, (dst_h * src_w) / src_h)
    str x2, [x28, #-8]!
    mov w8, w19
    mov w2, #0
    mov w15, w10
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr x2, [x28], #8
    cmp w8, #1
    b.ge fb_blit_alpha_mask.fw_ok
    mov w8, #1
fb_blit_alpha_mask.fw_ok:
    mov w21, w8
fb_blit_alpha_mask.fit_ok:
// Center fitted rect inside [dst_x, dst_y, dst_w, dst_h)
    mov w8, w3
    sub w8, w8, w21
    asr w8, w8, #1
    add w1, w1, w8    // fit_x
    mov w8, w4
    sub w8, w8, w22
    asr w8, w8, #1
    add w2, w2, w8    // fit_y
    str w1, [x28, #16]    // fit_x
    str w2, [x28, #20]    // fit_y
    str w21, [x28, #24]    // fit_w
    str w22, [x28, #28]    // fit_h

    ldr x0, [x28]
    call _fb_get_clip    // eax=cx0, edx=cy0, r10d=cx1, r11d=cy1
    cmp w8, w9
    b.ge fb_blit_alpha_mask.done
    cmp w2, w10
    b.ge fb_blit_alpha_mask.done
    str w8, [x28, #40]    // eff_x0
    str w9, [x28, #44]    // eff_x1
    str w2, [x28, #48]    // eff_y0
    str w10, [x28, #52]    // eff_y1

    mov w21, #0    // dy = 0
fb_blit_alpha_mask.my_loop:
    ldr w15, [x28, #28]
    cmp w21, w15
    b.ge fb_blit_alpha_mask.done
    ldr w8, [x28, #20]
    add w8, w8, w21    // py = fit_y + dy
    ldr w15, [x28, #48]
    cmp w8, w15
    b.lt fb_blit_alpha_mask.m_next_y
    ldr w15, [x28, #52]
    cmp w8, w15
    b.ge fb_blit_alpha_mask.done

    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w8
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]  ; dst_row
    add x22, x22, x15

    mov w8, w21
    ldr w14, [x28, #36]    // dy * src_h
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #28]    // sy
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w3, [x28, #32]
    mul x8, x3, x8
    lsl x8, x8, #2
    ldr x15, [x28, #8]
    add x8, x8, x15
    mov x23, x8    // src_row

    mov w24, #0    // dx = 0
fb_blit_alpha_mask.mx_loop:
    ldr w15, [x28, #24]
    cmp w24, w15
    b.ge fb_blit_alpha_mask.m_next_y
    ldr w19, [x28, #16]
    add w19, w19, w24    // px = fit_x + dx
    ldr w15, [x28, #40]
    cmp w19, w15
    b.lt fb_blit_alpha_mask.m_next_x
    ldr w15, [x28, #44]
    cmp w19, w15
    b.ge fb_blit_alpha_mask.m_next_y

    mov w8, w24
    ldr w14, [x28, #32]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #24]    // sx
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12

    ldr w3, [x23, x8, lsl #2]
    lsr w3, w3, #24    // mask_a (0..255)
    cbz w3, fb_blit_alpha_mask.m_next_x
// eff_a = (mask_a * tint_alpha + 127) / 255
    ldr w14, [x28, #60]
    mul w3, w14, w3
    add w3, w3, #127
    mov w8, w3
    lsr w8, w8, #8
    add w3, w3, w8
    add w3, w3, #1
    lsr w3, w3, #8
    cbz w3, fb_blit_alpha_mask.m_next_x

    ldr w1, [x28, #56]    // tint_argb
    cmp w3, #255
    b.eq fb_blit_alpha_mask.m_opaque

    mov w20, #255
    sub w20, w20, w3    // inv_a
    sxtw x19, w19
    ldr w0, [x22, x19, lsl #2]    // dst_pix

// Blue
    mov w8, w1
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    mov w5, w8

// Green
    mov w8, w1
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #8
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #8
    orr w5, w5, w8

// Red
    mov w8, w1
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #16
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #16
    orr w5, w5, w8
    orr w5, w5, #0xff000000
    str w5, [x22, x19, lsl #2]
    b fb_blit_alpha_mask.m_next_x

fb_blit_alpha_mask.m_opaque:
    sxtw x19, w19
    orr w1, w1, #0xff000000
    str w1, [x22, x19, lsl #2]

fb_blit_alpha_mask.m_next_x:
    add w24, w24, #1
    b fb_blit_alpha_mask.mx_loop

fb_blit_alpha_mask.m_next_y:
    add w21, w21, #1
    b fb_blit_alpha_mask.my_loop

fb_blit_alpha_mask.done:
    add x28, x28, #72
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_blit_alpha_mask.ret_now:
    return

// ----------------------------------------------------------------------------
// fb_blit_image_tiled(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
//                     r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h,
//                     [rsp+24]=origin_x, [rsp+32]=origin_y, [rsp+40]=flags,
//                     [rsp+48]=clip_y0, [rsp+56]=clip_y1)
// Tiles (or draws no-repeat if flags&1) src_pixels over [dst_x..dst_x+dst_w) x
// [dst_y..dst_y+dst_h) aligned to (origin_x, origin_y), clipped to [clip_y0..clip_y1).
// Proper alpha blending (skip a==0, direct store a==255).
// ----------------------------------------------------------------------------
fb_blit_image_tiled:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_blit_image_tiled.ret_now
    cbz x5, fb_blit_image_tiled.ret_now
    cmp w3, #0
    b.le fb_blit_image_tiled.ret_now
    cmp w4, #0
    b.le fb_blit_image_tiled.ret_now
    ldr w9, [x28, #8]    // src_w
    ldr w10, [x28, #16]    // src_h
    cmp w9, #0
    b.le fb_blit_image_tiled.ret_now
    cmp w10, #0
    b.le fb_blit_image_tiled.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #64

// Args relative to rbp:
// [rbp+16] = src_w, [rbp+24] = src_h, [rbp+32] = origin_x, [rbp+40] = origin_y
// [rbp+48] = flags (bit0 = no_repeat), [rbp+56] = clip_y0, [rbp+64] = clip_y1
// Locals:
// [rsp+0]  = fb_ptr
// [rsp+8]  = src_pixels
// [rsp+16] = x0 (clipped)
// [rsp+20] = x1 (clipped)
// [rsp+24] = y0 (clipped)
// [rsp+28] = y1 (clipped)
// [rsp+32] = src_w
// [rsp+36] = src_h
// [rsp+40] = origin_x
// [rsp+44] = origin_y
// [rsp+48] = flags
    str x0, [x28]
    str x5, [x28, #8]
    str w9, [x28, #32]
    str w10, [x28, #36]
    ldr w8, [x20, #32]
    str w8, [x28, #40]
    ldr w8, [x20, #40]
    str w8, [x28, #44]
    ldr w8, [x20, #48]
    str w8, [x28, #48]

// Clip X to active clip rect & [0..FB_WIDTH]
    add w8, w1, w3    // x1
    mov w9, #0
    ldr w10, [x0, #16]    // mov r11d, [rdi + FB_WIDTH]
    adrp x16, g_fb_clip_active
    ldr w14, [x16, :lo12:g_fb_clip_active]
    cbz w14, fb_blit_image_tiled.tx_c_ok
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    cmp w14, w9
    adrp x16, g_fb_clip_x0
    ldr w14, [x16, :lo12:g_fb_clip_x0]
    csel w9, w14, w9, gt
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    cmp w14, w10
    adrp x16, g_fb_clip_x1
    ldr w14, [x16, :lo12:g_fb_clip_x1]
    csel w10, w14, w10, lt
fb_blit_image_tiled.tx_c_ok:
    cmp w1, w9
    b.ge fb_blit_image_tiled.tx0_ok
    mov w1, w9
fb_blit_image_tiled.tx0_ok:
    cmp w8, w10
    b.le fb_blit_image_tiled.tx1_ok
    mov w8, w10
fb_blit_image_tiled.tx1_ok:
    cmp w1, w8
    b.ge fb_blit_image_tiled.tdone
    str w1, [x28, #16]
    str w8, [x28, #20]

// Clip Y to [max(0, clip_y0) .. min(FB_HEIGHT, clip_y1)] intersected with active clip
    ldr w9, [x20, #56]
    cmp w9, #0
    b.pl fb_blit_image_tiled.tc0_ok
    mov w9, #0
fb_blit_image_tiled.tc0_ok:
    ldr w10, [x20, #64]
    ldr w15, [x0, #20]    // cmp r11d, [rdi + FB_HEIGHT]
    cmp w10, w15
    b.le fb_blit_image_tiled.tc1_ok
    ldr w10, [x0, #20]    // mov r11d, [rdi + FB_HEIGHT]
fb_blit_image_tiled.tc1_ok:
    adrp x16, g_fb_clip_active
    ldr w14, [x16, :lo12:g_fb_clip_active]
    cbz w14, fb_blit_image_tiled.ty_c_ok
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    cmp w14, w9
    adrp x16, g_fb_clip_y0
    ldr w14, [x16, :lo12:g_fb_clip_y0]
    csel w9, w14, w9, gt
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    cmp w14, w10
    adrp x16, g_fb_clip_y1
    ldr w14, [x16, :lo12:g_fb_clip_y1]
    csel w10, w14, w10, lt
fb_blit_image_tiled.ty_c_ok:
    add w8, w2, w4    // y1
    cmp w2, w9
    b.ge fb_blit_image_tiled.ty0_ok
    mov w2, w9
fb_blit_image_tiled.ty0_ok:
    cmp w8, w10
    b.le fb_blit_image_tiled.ty1_ok
    mov w8, w10
fb_blit_image_tiled.ty1_ok:
    cmp w2, w8
    b.ge fb_blit_image_tiled.tdone
    str w2, [x28, #24]
    str w8, [x28, #28]

// Loop py from y0 to y1 - 1
    ldr w21, [x28, #24]    // py
fb_blit_image_tiled.ty_loop:
    ldr w15, [x28, #28]
    cmp w21, w15
    b.ge fb_blit_image_tiled.tdone

// sy = py - origin_y
    mov w8, w21
    ldr w15, [x28, #44]
    sub w8, w8, w15
    ldr w14, [x28, #48]    // no_repeat?
    tst w14, #0x1
    b.eq fb_blit_image_tiled.ty_mod
    cmp w8, #0
    b.mi fb_blit_image_tiled.tnext_y
    ldr w15, [x28, #36]
    cmp w8, w15
    b.ge fb_blit_image_tiled.tnext_y
    b fb_blit_image_tiled.ty_got_sy
fb_blit_image_tiled.ty_mod:
    asr w2, w8, #31
    ldr w15, [x28, #36]    // edx = sy % src_h (may be negative)
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w2, #0
    b.pl fb_blit_image_tiled.ty_mod_ok
    ldr w15, [x28, #36]
    add w2, w2, w15
fb_blit_image_tiled.ty_mod_ok:
    mov w8, w2
fb_blit_image_tiled.ty_got_sy:
// src_row = src_pixels + sy * src_w * 4
    ldr w3, [x28, #32]
    mul x8, x3, x8
    lsl x8, x8, #2
    ldr x15, [x28, #8]
    add x8, x8, x15
    mov x23, x8

// dst_row = fb_pixels + py * stride
    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w21
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]
    add x22, x22, x15

    ldr w24, [x28, #16]    // px
fb_blit_image_tiled.tx_loop:
    ldr w15, [x28, #20]
    cmp w24, w15
    b.ge fb_blit_image_tiled.tnext_y

    mov w8, w24
    ldr w15, [x28, #40]
    sub w8, w8, w15
    ldr w14, [x28, #48]    // no_repeat?
    tst w14, #0x1
    b.eq fb_blit_image_tiled.tx_mod
    cmp w8, #0
    b.mi fb_blit_image_tiled.tnext_x
    ldr w15, [x28, #32]
    cmp w8, w15
    b.ge fb_blit_image_tiled.tnext_x
    b fb_blit_image_tiled.tx_got_sx
fb_blit_image_tiled.tx_mod:
    asr w2, w8, #31
    ldr w15, [x28, #32]
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w2, #0
    b.pl fb_blit_image_tiled.tx_mod_ok
    ldr w15, [x28, #32]
    add w2, w2, w15
fb_blit_image_tiled.tx_mod_ok:
    mov w8, w2
fb_blit_image_tiled.tx_got_sx:
    ldr w1, [x23, x8, lsl #2]
    mov w3, w1
    lsr w3, w3, #24
    cbz w3, fb_blit_image_tiled.tnext_x
    cmp w3, #255
    b.eq fb_blit_image_tiled.topaque

// Alpha blend onto [r13 + r15 * 4]
    mov w19, #255
    sub w19, w19, w3
    sxtw x2, w24
    ldr w0, [x22, x2, lsl #2]

    mov w8, w1
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w4, w0
    and w4, w4, #0xff
    mul w4, w19, w4
    add w8, w8, w4
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    mov w5, w8

    mov w8, w1
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w4, w0
    lsr w4, w4, #8
    and w4, w4, #0xff
    mul w4, w19, w4
    add w8, w8, w4
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #8
    orr w5, w5, w8

    mov w8, w1
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w4, w0
    lsr w4, w4, #16
    and w4, w4, #0xff
    mul w4, w19, w4
    add w8, w8, w4
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #16
    orr w5, w5, w8
    orr w5, w5, #0xff000000
    str w5, [x22, x2, lsl #2]
    b fb_blit_image_tiled.tnext_x

fb_blit_image_tiled.topaque:
    sxtw x2, w24
    str w1, [x22, x2, lsl #2]

fb_blit_image_tiled.tnext_x:
    add w24, w24, #1
    b fb_blit_image_tiled.tx_loop

fb_blit_image_tiled.tnext_y:
    add w21, w21, #1
    b fb_blit_image_tiled.ty_loop

fb_blit_image_tiled.tdone:
    add x28, x28, #64
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
fb_blit_image_tiled.ret_now:
    return

// ============================================================================
// Phase 7 (v0.7.0) Modern CSS4 Paint Primitives
// ============================================================================

// ----------------------------------------------------------------------------
// Internal: _fb_sin_cos_q14(edi=angle_deg) -> eax=sin_q14, edx=cos_q14
// Exact Q14 fixed-point (-16384..+16384) sin and cos for any integer degree.
// ----------------------------------------------------------------------------
_fb_sin_cos_q14:
    mov w8, w0
    asr w2, w8, #31
    mov w3, #360
    mov w15, w3    // edx = angle % 360 (-359..359)
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w2, #0
    b.pl _fb_sin_cos_q14.pos
    add w2, w2, #360
_fb_sin_cos_q14.pos:
    adrp x4, fb_sin_q14
    add x4, x4, :lo12:fb_sin_q14
    cmp w2, #90
    b.hi _fb_sin_cos_q14.q2
// Quadrant 1: 0..90 -> sin = tbl[a], cos = tbl[90-a]
    ldrh w8, [x4, x2, lsl #1]
    mov w3, #90
    sub w3, w3, w2
    ldrh w2, [x4, x3, lsl #1]
    return
_fb_sin_cos_q14.q2:
    cmp w2, #180
    b.hi _fb_sin_cos_q14.q3
// Quadrant 2: 91..180 -> sin = tbl[180-a], cos = -tbl[a-90]
    mov w3, #180
    sub w3, w3, w2
    ldrh w8, [x4, x3, lsl #1]
    sub w2, w2, #90
    ldrh w2, [x4, x2, lsl #1]
    neg w2, w2
    return
_fb_sin_cos_q14.q3:
    cmp w2, #270
    b.hi _fb_sin_cos_q14.q4
// Quadrant 3: 181..270 -> sin = -tbl[a-180], cos = -tbl[270-a]
    mov w3, w2
    sub w3, w3, #180
    ldrh w8, [x4, x3, lsl #1]
    neg w8, w8
    mov w3, #270
    sub w3, w3, w2
    ldrh w2, [x4, x3, lsl #1]
    neg w2, w2
    return
_fb_sin_cos_q14.q4:
// Quadrant 4: 271..359 -> sin = -tbl[360-a], cos = tbl[a-270]
    mov w3, #360
    sub w3, w3, w2
    ldrh w8, [x4, x3, lsl #1]
    neg w8, w8
    sub w2, w2, #270
    ldrh w2, [x4, x2, lsl #1]
    return

// ----------------------------------------------------------------------------
// Internal: _fb_round_inset(edi=ly, esi=h, edx=r) -> eax (horizontal inset dx)
// Computes circular corner chord inset for local row ly in [0..h-1].
// ----------------------------------------------------------------------------
_fb_round_inset:
    cmp w2, #0
    b.le _fb_round_inset.zero
    mov w3, w0
    cmp w3, w2
    b.lt _fb_round_inset.in_corner
    mov w3, w1
    sub w3, w3, #1
    sub w3, w3, w0    // h - 1 - ly
    cmp w3, w2
    b.ge _fb_round_inset.zero
    cmp w3, #0
    b.mi _fb_round_inset.zero
_fb_round_inset.in_corner:
    lsl w8, w2, #1    // two_r = 2*r
    mov w0, w8
    mul w0, w0, w0    // 4*r^2
    lsl w3, w3, #1    // 2*i + 1
    add w3, w3, #1
    mov w2, w8
    sub w2, w2, w3    // dy = 2*r - (2*i + 1)
    mul w2, w2, w2    // dy^2
    sub w0, w0, w2    // 4*r^2 - dy^2
    cmp w0, #0
    b.le _fb_round_inset.full_r
    scvtf d0, w0
    fsqrt d0, d0
    fmov x12, d0    // s = isqrt(4*r^2 - dy^2)
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d0
    tbnz w12, #31, .Lt2
    mov w3, #0x80000000
.Lt2:
    sub w8, w8, w3    // 2*r - s
    lsr w8, w8, #1    // dx
    return
_fb_round_inset.full_r:
    lsr w8, w8, #1
    return
_fb_round_inset.zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// fb_fill_linear_gradient(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=col1,
//                         [rsp+8]=col2, [rsp+16]=angle_deg, [rsp+24]=radius)
// Smooth 2-stop CSS linear-gradient supporting 0/90/180/270 and arbitrary
// angles via Q14 sin/cos, rounded-corner clipping, active clip rect, and
// true ARGB alpha interpolation & blending.
// ----------------------------------------------------------------------------
fb_fill_linear_gradient:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_fill_linear_gradient.ret_now
    cmp w3, #0
    b.le fb_fill_linear_gradient.ret_now
    cmp w4, #0
    b.le fb_fill_linear_gradient.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // 6 pushes + ret = 56; + 120 = 176 (16-byte aligned)

// Args via rbp:
// [rbp+16] = col2, [rbp+24] = angle_deg, [rbp+32] = radius
// Locals on stack:
// [rsp+0]  = fb_ptr
// [rsp+8]  = bx (i32)
// [rsp+12] = by (i32)
// [rsp+16] = bw (i32)
// [rsp+20] = bh (i32)
// [rsp+24] = radius (clamped i32)
// [rsp+28] = cx0 (i32)
// [rsp+32] = cy0 (i32)
// [rsp+36] = cx1 (i32)
// [rsp+40] = cy1 (i32)
// [rsp+44] = y_start (i32)
// [rsp+48] = y_end (i32)
// [rsp+56] = ux (double)
// [rsp+64] = uy (double)
// [rsp+72] = inv_L (double = 1.0 / L)
// [rsp+80] = bx_c (double)
// [rsp+88] = by_c (double)
// [rsp+96] = dt_dx_fp (i64, 16.16 fixed point)
    str x0, [x28]
    str w1, [x28, #8]
    str w2, [x28, #12]
    str w3, [x28, #16]
    str w4, [x28, #20]

// Clamp radius to [0 .. min(w/2, h/2, 64)]
    ldr w8, [x20, #32]
    cmp w8, #0
    b.pl fb_fill_linear_gradient.r_nonneg
    mov w8, #0
fb_fill_linear_gradient.r_nonneg:
    mov w9, w3
    lsr w9, w9, #1
    cmp w8, w9
    csel w8, w9, w8, gt
    mov w9, w4
    lsr w9, w9, #1
    cmp w8, w9
    csel w8, w9, w8, gt
    cmp w8, #64
    b.le fb_fill_linear_gradient.r_ok
    mov w8, #64
fb_fill_linear_gradient.r_ok:
    str w8, [x28, #24]

// Effective clip rect
    call _fb_get_clip    // eax=cx0, edx=cy0, r10d=cx1, r11d=cy1
    cmp w8, w9
    b.ge fb_fill_linear_gradient.done
    cmp w2, w10
    b.ge fb_fill_linear_gradient.done
    str w8, [x28, #28]
    str w2, [x28, #32]
    str w9, [x28, #36]
    str w10, [x28, #40]

// Quick X reject
    ldr w3, [x28, #8]
    cmp w3, w9
    b.ge fb_fill_linear_gradient.done
    ldr w15, [x28, #16]
    add w3, w3, w15
    cmp w3, w8
    b.le fb_fill_linear_gradient.done

// Clipped Y span [y_start .. y_end)
    ldr w3, [x28, #12]    // by
    cmp w3, w2
    csel w3, w2, w3, lt
    ldr w4, [x28, #12]
    ldr w15, [x28, #20]    // by + bh
    add w4, w4, w15
    cmp w4, w10
    csel w4, w10, w4, gt
    cmp w3, w4
    b.ge fb_fill_linear_gradient.done
    str w3, [x28, #44]    // y_start
    str w4, [x28, #48]    // y_end

// Compute gradient direction (ux, uy) = (sin(a), -cos(a)) in Q14 -> double
    ldr w0, [x20, #24]    // angle_deg
    call _fb_sin_cos_q14    // eax = sin_q14, edx = cos_q14
    neg w2, w2    // uy = -cos_q14
    scvtf d17, w8    // ux
    mov v0.d[0], v17.d[0]
    scvtf d17, w2    // uy
    mov v1.d[0], v17.d[0]
    str d0, [x28, #56]
    str d1, [x28, #64]

// Gradient line length L = |ux| * bw + |uy| * bh
    mov w3, w8
    cmp w3, #0
    b.pl fb_fill_linear_gradient.ux_abs
    neg w3, w3
fb_fill_linear_gradient.ux_abs:
    mov w4, w2
    cmp w4, #0
    b.pl fb_fill_linear_gradient.uy_abs
    neg w4, w4
fb_fill_linear_gradient.uy_abs:
    scvtf d17, w3
    mov v2.d[0], v17.d[0]
    ldr w14, [x28, #16]
    scvtf d17, w14
    mov v3.d[0], v17.d[0]
    fmul d17, d2, d3    // |ux| * bw
    mov v2.d[0], v17.d[0]
    scvtf d17, w4
    mov v3.d[0], v17.d[0]
    ldr w14, [x28, #20]
    scvtf d17, w14
    mov v4.d[0], v17.d[0]
    fmul d17, d3, d4    // |uy| * bh
    mov v3.d[0], v17.d[0]
    fadd d17, d2, d3    // L
    mov v2.d[0], v17.d[0]
    adrp x16, fb_dbl_one
    ldr d4, [x16, :lo12:fb_dbl_one]
    fcmgt d17, d2, d4
    bsl v17.8b, v2.8b, v4.8b
    mov v2.d[0], v17.d[0]
    fdiv d17, d4, d2    // inv_L = 1.0 / L
    mov v4.d[0], v17.d[0]
    str d4, [x28, #72]

// Box center (bx_c, by_c)
    ldr w14, [x28, #8]
    scvtf d17, w14
    mov v2.d[0], v17.d[0]
    ldr w14, [x28, #16]
    scvtf d17, w14
    mov v3.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fmul d17, d3, d16
    mov v3.d[0], v17.d[0]
    fadd d17, d2, d3
    mov v2.d[0], v17.d[0]
    str d2, [x28, #80]    // bx_c
    ldr w14, [x28, #12]
    scvtf d17, w14
    mov v2.d[0], v17.d[0]
    ldr w14, [x28, #20]
    scvtf d17, w14
    mov v3.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fmul d17, d3, d16
    mov v3.d[0], v17.d[0]
    fadd d17, d2, d3
    mov v2.d[0], v17.d[0]
    str d2, [x28, #88]    // by_c

// dt_dx_fp = (int64)(ux * inv_L * 65536.0)
    fmul d17, d0, d4
    mov v0.d[0], v17.d[0]
    adrp x16, fb_dbl_65536
    ldr d16, [x16, :lo12:fb_dbl_65536]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x8, d0
    tbnz w12, #31, .Lt3
    mov x8, #0x8000000000000000
.Lt3:
    str x8, [x28, #96]

// Preload SSE2 color interpolation & blend constants (xmm6, xmm10..xmm14)
    movi v6.2d, #0
    fmov s10, w5
    zip1 v10.16b, v10.16b, v6.16b    // col1 [B1, G1, R1, A1]
    ldr w8, [x20, #16]
    fmov s11, w8
    zip1 v11.16b, v11.16b, v6.16b    // col2 [B2, G2, R2, A2]
    mov w8, #256
    fmov s12, w8
    mov v17.16b, v12.16b    // [256, 256, 256, 256]
    mov v17.h[1], v12.h[0]
    mov v17.h[2], v12.h[0]
    mov v17.h[3], v12.h[0]
    mov v12.16b, v17.16b
    mov w8, #128
    fmov s13, w8
    mov v17.16b, v13.16b    // [128, 128, 128, 128]
    mov v17.h[1], v13.h[0]
    mov v17.h[2], v13.h[0]
    mov v17.h[3], v13.h[0]
    mov v13.16b, v17.16b
    mov w8, #255
    fmov s14, w8
    mov v17.16b, v14.16b    // [255, 255, 255, 255]
    mov v17.h[1], v14.h[0]
    mov v17.h[2], v14.h[0]
    mov v17.h[3], v14.h[0]
    mov v14.16b, v17.16b

    ldr w21, [x28, #44]    // py = y_start
fb_fill_linear_gradient.row_loop:
    ldr w15, [x28, #48]
    cmp w21, w15
    b.ge fb_fill_linear_gradient.done

// Rounded corner inset for ly = py - by
    mov w0, w21
    ldr w15, [x28, #12]
    sub w0, w0, w15
    ldr w1, [x28, #20]
    ldr w2, [x28, #24]
    call _fb_round_inset    // eax = dx

    ldr w23, [x28, #8]    // bx
    add w23, w23, w8    // bx + dx
    ldr w15, [x28, #28]    // max with cx0
    cmp w23, w15
    ldr w14, [x28, #28]
    csel w23, w14, w23, lt

    ldr w24, [x28, #8]
    ldr w15, [x28, #16]
    add w24, w24, w15
    sub w24, w24, w8    // bx + bw - dx
    ldr w15, [x28, #36]    // min with cx1
    cmp w24, w15
    ldr w14, [x28, #36]
    csel w24, w14, w24, gt

    cmp w23, w24
    b.ge fb_fill_linear_gradient.next_row

// dst_row = fb_pixels + py * stride
    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w21
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]
    add x22, x22, x15

// Starting t_fp at (rx0, py):
// t = 0.5 + ((rx0 + 0.5 - bx_c)*ux + (py + 0.5 - by_c)*uy) * inv_L
    scvtf d17, w23
    mov v0.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x28, #80]
    fsub d17, d0, d16
    mov v0.d[0], v17.d[0]
    ldr d16, [x28, #56]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    scvtf d17, w21
    mov v1.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d1, d16
    mov v1.d[0], v17.d[0]
    ldr d16, [x28, #88]
    fsub d17, d1, d16
    mov v1.d[0], v17.d[0]
    ldr d16, [x28, #64]
    fmul d17, d1, d16
    mov v1.d[0], v17.d[0]
    fadd d17, d0, d1
    mov v0.d[0], v17.d[0]
    ldr d16, [x28, #72]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d0, d16
    mov v0.d[0], v17.d[0]
    adrp x16, fb_dbl_65536
    ldr d16, [x16, :lo12:fb_dbl_65536]
    fmul d17, d0, d16
    mov v0.d[0], v17.d[0]
    fmov x12, d0    // r8 = t_cur (16.16 fixed point)
    ubfx x12, x12, #52, #11
    sub w12, w12, #1086
    fcvtzs x4, d0
    tbnz w12, #31, .Lt4
    mov x4, #0x8000000000000000
.Lt4:
    ldr x5, [x28, #96]    // r9 = dt_dx_fp

    sxtw x19, w23    // px
    sxtw x9, w24    // rx1
fb_fill_linear_gradient.px_loop:
    cmp x19, x9
    b.ge fb_fill_linear_gradient.next_row

// t256 = clamp(t_cur >> 8, 0, 256)
    mov x8, x4
    asr x8, x8, #8
    cmp x8, #0
    b.pl fb_fill_linear_gradient.t_hi
    mov w8, #0
fb_fill_linear_gradient.t_hi:
    cmp w8, #256
    b.le fb_fill_linear_gradient.t_ok
    mov w8, #256
fb_fill_linear_gradient.t_ok:
// SSE2 ARGB lerp: (col1*(256-t) + col2*t) >> 8
    fmov s0, w8
    mov v17.16b, v0.16b
    mov v17.h[1], v0.h[0]
    mov v17.h[2], v0.h[0]
    mov v17.h[3], v0.h[0]
    mov v0.16b, v17.16b
    mov v1.16b, v12.16b
    sub v1.8h, v1.8h, v0.8h
    mul v0.8h, v0.8h, v11.8h
    mul v1.8h, v1.8h, v10.8h
    add v0.8h, v0.8h, v1.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w3, s0    // interpolated ARGB
    mov w2, w3
    lsr w2, w2, #24    // alpha (0..255)
    cbz w2, fb_fill_linear_gradient.px_next
    cmp w2, #255
    b.eq fb_fill_linear_gradient.px_store

// Alpha blend interpolated color onto [r13 + rbx * 4]
    fmov s0, w3
    zip1 v0.16b, v0.16b, v6.16b
    ldr s1, [x22, x19, lsl #2]
    zip1 v1.16b, v1.16b, v6.16b
    fmov s2, w2
    mov v17.16b, v2.16b
    mov v17.h[1], v2.h[0]
    mov v17.h[2], v2.h[0]
    mov v17.h[3], v2.h[0]
    mov v2.16b, v17.16b
    mov v3.16b, v14.16b
    sub v3.8h, v3.8h, v2.8h
    mul v0.8h, v0.8h, v2.8h
    mul v1.8h, v1.8h, v3.8h
    add v0.8h, v0.8h, v1.8h
    add v0.8h, v0.8h, v13.8h
    mov v2.16b, v0.16b
    ushr v2.8h, v2.8h, #8
    add v0.8h, v0.8h, v2.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w3, s0
    orr w3, w3, #0xff000000

fb_fill_linear_gradient.px_store:
    str w3, [x22, x19, lsl #2]
fb_fill_linear_gradient.px_next:
    add x4, x4, x5
    add x19, x19, #1
    b fb_fill_linear_gradient.px_loop

fb_fill_linear_gradient.next_row:
    add w21, w21, #1
    b fb_fill_linear_gradient.row_loop

fb_fill_linear_gradient.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
fb_fill_linear_gradient.ret_now:
    return

// ----------------------------------------------------------------------------
// fb_fill_radial_gradient(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=col1,
//                         [rsp+8]=col2, [rsp+16]=radius)
// Smooth elliptical radial gradient from center (col1) to edge (col2) with
// rounded-corner clipping, active clip rect, and full ARGB alpha blending.
// ----------------------------------------------------------------------------
fb_fill_radial_gradient:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_fill_radial_gradient.ret_now
    cmp w3, #0
    b.le fb_fill_radial_gradient.ret_now
    cmp w4, #0
    b.le fb_fill_radial_gradient.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120    // 6 pushes + ret = 56; + 120 = 176 (16-byte aligned)

// Args via rbp: [rbp+16] = col2, [rbp+24] = radius
// Locals:
// [rsp+0]  = fb_ptr
// [rsp+8]  = bx, [rsp+12] = by, [rsp+16] = bw, [rsp+20] = bh
// [rsp+24] = radius (clamped)
// [rsp+28] = cx0, [rsp+32] = cy0, [rsp+36] = cx1, [rsp+40] = cy1
// [rsp+44] = y_start, [rsp+48] = y_end
// [rsp+56] = bx_c (double), [rsp+64] = by_c (double)
// [rsp+72] = inv_rx (double), [rsp+80] = inv_ry (double)
    str x0, [x28]
    str w1, [x28, #8]
    str w2, [x28, #12]
    str w3, [x28, #16]
    str w4, [x28, #20]

    ldr w8, [x20, #24]
    cmp w8, #0
    b.pl fb_fill_radial_gradient.r_nonneg
    mov w8, #0
fb_fill_radial_gradient.r_nonneg:
    mov w9, w3
    lsr w9, w9, #1
    cmp w8, w9
    csel w8, w9, w8, gt
    mov w9, w4
    lsr w9, w9, #1
    cmp w8, w9
    csel w8, w9, w8, gt
    cmp w8, #64
    b.le fb_fill_radial_gradient.r_ok
    mov w8, #64
fb_fill_radial_gradient.r_ok:
    str w8, [x28, #24]

    call _fb_get_clip
    cmp w8, w9
    b.ge fb_fill_radial_gradient.done
    cmp w2, w10
    b.ge fb_fill_radial_gradient.done
    str w8, [x28, #28]
    str w2, [x28, #32]
    str w9, [x28, #36]
    str w10, [x28, #40]

    ldr w3, [x28, #8]
    cmp w3, w9
    b.ge fb_fill_radial_gradient.done
    ldr w15, [x28, #16]
    add w3, w3, w15
    cmp w3, w8
    b.le fb_fill_radial_gradient.done

    ldr w3, [x28, #12]
    cmp w3, w2
    csel w3, w2, w3, lt
    ldr w4, [x28, #12]
    ldr w15, [x28, #20]
    add w4, w4, w15
    cmp w4, w10
    csel w4, w10, w4, gt
    cmp w3, w4
    b.ge fb_fill_radial_gradient.done
    str w3, [x28, #44]
    str w4, [x28, #48]

// Center and inverse semi-axes
    ldr w14, [x28, #8]
    scvtf d17, w14
    mov v0.d[0], v17.d[0]
    ldr w14, [x28, #16]
    scvtf d17, w14
    mov v1.d[0], v17.d[0]
    mov v2.d[0], v1.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fmul d17, d2, d16
    mov v2.d[0], v17.d[0]
    fadd d17, d0, d2
    mov v0.d[0], v17.d[0]
    str d0, [x28, #56]    // bx_c
    adrp x16, fb_dbl_one
    ldr d3, [x16, :lo12:fb_dbl_one]
    fadd d17, d3, d3    // 2.0
    mov v3.d[0], v17.d[0]
    fdiv d17, d3, d1    // inv_rx = 2.0 / bw
    mov v3.d[0], v17.d[0]
    str d3, [x28, #72]

    ldr w14, [x28, #12]
    scvtf d17, w14
    mov v0.d[0], v17.d[0]
    ldr w14, [x28, #20]
    scvtf d17, w14
    mov v1.d[0], v17.d[0]
    mov v2.d[0], v1.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fmul d17, d2, d16
    mov v2.d[0], v17.d[0]
    fadd d17, d0, d2
    mov v0.d[0], v17.d[0]
    str d0, [x28, #64]    // by_c
    adrp x16, fb_dbl_one
    ldr d3, [x16, :lo12:fb_dbl_one]
    fadd d17, d3, d3    // 2.0
    mov v3.d[0], v17.d[0]
    fdiv d17, d3, d1    // inv_ry = 2.0 / bh
    mov v3.d[0], v17.d[0]
    str d3, [x28, #80]

// Preload SSE2 color interpolation & blend constants
    movi v6.2d, #0
    fmov s10, w5
    zip1 v10.16b, v10.16b, v6.16b    // col1
    ldr w8, [x20, #16]
    fmov s11, w8
    zip1 v11.16b, v11.16b, v6.16b    // col2
    mov w8, #256
    fmov s12, w8
    mov v17.16b, v12.16b
    mov v17.h[1], v12.h[0]
    mov v17.h[2], v12.h[0]
    mov v17.h[3], v12.h[0]
    mov v12.16b, v17.16b
    mov w8, #128
    fmov s13, w8
    mov v17.16b, v13.16b
    mov v17.h[1], v13.h[0]
    mov v17.h[2], v13.h[0]
    mov v17.h[3], v13.h[0]
    mov v13.16b, v17.16b
    mov w8, #255
    fmov s14, w8
    mov v17.16b, v14.16b
    mov v17.h[1], v14.h[0]
    mov v17.h[2], v14.h[0]
    mov v17.h[3], v14.h[0]
    mov v14.16b, v17.16b
    adrp x16, fb_dbl_256
    ldr d15, [x16, :lo12:fb_dbl_256]

    ldr w21, [x28, #44]    // py
fb_fill_radial_gradient.row_loop:
    ldr w15, [x28, #48]
    cmp w21, w15
    b.ge fb_fill_radial_gradient.done

    mov w0, w21
    ldr w15, [x28, #12]
    sub w0, w0, w15
    ldr w1, [x28, #20]
    ldr w2, [x28, #24]
    call _fb_round_inset

    ldr w23, [x28, #8]
    add w23, w23, w8
    ldr w15, [x28, #28]
    cmp w23, w15
    ldr w14, [x28, #28]
    csel w23, w14, w23, lt

    ldr w24, [x28, #8]
    ldr w15, [x28, #16]
    add w24, w24, w15
    sub w24, w24, w8
    ldr w15, [x28, #36]
    cmp w24, w15
    ldr w14, [x28, #36]
    csel w24, w14, w24, gt

    cmp w23, w24
    b.ge fb_fill_radial_gradient.next_row

    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w21
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]
    add x22, x22, x15

// ny2 = ((py + 0.5 - by_c) * inv_ry)^2  (in xmm8)
    scvtf d17, w21
    mov v8.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d8, d16
    mov v8.d[0], v17.d[0]
    ldr d16, [x28, #64]
    fsub d17, d8, d16
    mov v8.d[0], v17.d[0]
    ldr d16, [x28, #80]
    fmul d17, d8, d16
    mov v8.d[0], v17.d[0]
    fmul d17, d8, d8
    mov v8.d[0], v17.d[0]

// nx = (rx0 + 0.5 - bx_c) * inv_rx  (in xmm7), inv_rx in xmm9
    scvtf d17, w23
    mov v7.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d7, d16
    mov v7.d[0], v17.d[0]
    ldr d16, [x28, #56]
    fsub d17, d7, d16
    mov v7.d[0], v17.d[0]
    ldr d9, [x28, #72]
    fmul d17, d7, d9
    mov v7.d[0], v17.d[0]

    sxtw x19, w23    // px
    sxtw x9, w24    // rx1
fb_fill_radial_gradient.px_loop:
    cmp x19, x9
    b.ge fb_fill_radial_gradient.next_row

// dist = sqrt(nx*nx + ny2)
    mov v4.d[0], v7.d[0]
    fmul d17, d4, d4
    mov v4.d[0], v17.d[0]
    fadd d17, d4, d8
    mov v4.d[0], v17.d[0]
    fsqrt d17, d4
    mov v4.d[0], v17.d[0]
    adrp x16, fb_dbl_one
    ldr d16, [x16, :lo12:fb_dbl_one]
    fcmgt d17, d16, d4
    bsl v17.8b, v4.8b, v16.8b
    mov v4.d[0], v17.d[0]
    fmul d17, d4, d15    // dist * 256.0
    mov v4.d[0], v17.d[0]
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d17, d4, d16
    mov v4.d[0], v17.d[0]
    fmov x12, d4
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w8, d4
    tbnz w12, #31, .Lt5
    mov w8, #0x80000000
.Lt5:
    cmp w8, #0
    b.pl fb_fill_radial_gradient.t_hi
    mov w8, #0
fb_fill_radial_gradient.t_hi:
    cmp w8, #256
    b.le fb_fill_radial_gradient.t_ok
    mov w8, #256
fb_fill_radial_gradient.t_ok:
    fmov s0, w8
    mov v17.16b, v0.16b
    mov v17.h[1], v0.h[0]
    mov v17.h[2], v0.h[0]
    mov v17.h[3], v0.h[0]
    mov v0.16b, v17.16b
    mov v1.16b, v12.16b
    sub v1.8h, v1.8h, v0.8h
    mul v0.8h, v0.8h, v11.8h
    mul v1.8h, v1.8h, v10.8h
    add v0.8h, v0.8h, v1.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w3, s0
    mov w2, w3
    lsr w2, w2, #24
    cbz w2, fb_fill_radial_gradient.px_next
    cmp w2, #255
    b.eq fb_fill_radial_gradient.px_store

    fmov s0, w3
    zip1 v0.16b, v0.16b, v6.16b
    ldr s1, [x22, x19, lsl #2]
    zip1 v1.16b, v1.16b, v6.16b
    fmov s2, w2
    mov v17.16b, v2.16b
    mov v17.h[1], v2.h[0]
    mov v17.h[2], v2.h[0]
    mov v17.h[3], v2.h[0]
    mov v2.16b, v17.16b
    mov v3.16b, v14.16b
    sub v3.8h, v3.8h, v2.8h
    mul v0.8h, v0.8h, v2.8h
    mul v1.8h, v1.8h, v3.8h
    add v0.8h, v0.8h, v1.8h
    add v0.8h, v0.8h, v13.8h
    mov v2.16b, v0.16b
    ushr v2.8h, v2.8h, #8
    add v0.8h, v0.8h, v2.8h
    ushr v0.8h, v0.8h, #8
    sqxtun v17.8b, v0.8h
    sqxtun2 v17.16b, v6.8h
    mov v0.16b, v17.16b
    fmov w3, s0
    orr w3, w3, #0xff000000

fb_fill_radial_gradient.px_store:
    str w3, [x22, x19, lsl #2]
fb_fill_radial_gradient.px_next:
    fadd d17, d7, d9
    mov v7.d[0], v17.d[0]
    add x19, x19, #1
    b fb_fill_radial_gradient.px_loop

fb_fill_radial_gradient.next_row:
    add w21, w21, #1
    b fb_fill_radial_gradient.row_loop

fb_fill_radial_gradient.done:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
fb_fill_radial_gradient.ret_now:
    return

// ----------------------------------------------------------------------------
// Internal: _fb_fill_rounded_rect_excl(rdi=fb, esi=rx, edx=ry, ecx=rw, r8d=rh,
//   r9d=col, [rsp+8]=r, [rsp+16]=ex, [rsp+24]=ey, [rsp+32]=ew, [rsp+40]=eh, [rsp+48]=er)
// Paints rounded rect [rx,ry,rw,rh] (radius r) EXCEPT pixels inside the
// rounded exclusion box [ex,ey,ew,eh] (radius er). Used for both exterior
// CSS box-shadow (clips interior border-box) and inset CSS box-shadow rings!
// ----------------------------------------------------------------------------
_fb_fill_rounded_rect_excl:
    cmp w3, #0
    b.le _fb_fill_rounded_rect_excl.excl_ret
    cmp w4, #0
    b.le _fb_fill_rounded_rect_excl.excl_ret
    tst w5, #0xff000000
    b.eq _fb_fill_rounded_rect_excl.excl_ret

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // 6 pushes + ret = 56; + 72 = 128 (16-byte aligned)

// [rbp+16]=r, [rbp+24]=ex, [rbp+32]=ey, [rbp+40]=ew, [rbp+48]=eh, [rbp+56]=er
    str x0, [x28]    // fb
    str w1, [x28, #8]    // rx
    str w2, [x28, #12]    // ry
    str w3, [x28, #16]    // rw
    str w4, [x28, #20]    // rh
    str w5, [x28, #24]    // col

// Clamp outer r to min(rw/2, rh/2)
    ldr w8, [x20, #16]
    cmp w8, #0
    b.pl _fb_fill_rounded_rect_excl.or_nn
    mov w8, #0
_fb_fill_rounded_rect_excl.or_nn:
    mov w19, w3
    lsr w19, w19, #1
    cmp w8, w19
    csel w8, w19, w8, gt
    mov w19, w4
    lsr w19, w19, #1
    cmp w8, w19
    csel w8, w19, w8, gt
    str w8, [x28, #28]    // outer_r

// Clamp inner er to min(ew/2, eh/2) if ew>0 && eh>0
    ldr w8, [x20, #56]
    cmp w8, #0
    b.pl _fb_fill_rounded_rect_excl.ir_nn
    mov w8, #0
_fb_fill_rounded_rect_excl.ir_nn:
    ldr w19, [x20, #40]    // ew
    cmp w19, #0
    b.le _fb_fill_rounded_rect_excl.ir_zero
    lsr w19, w19, #1
    cmp w8, w19
    csel w8, w19, w8, gt
    ldr w19, [x20, #48]    // eh
    cmp w19, #0
    b.le _fb_fill_rounded_rect_excl.ir_zero
    lsr w19, w19, #1
    cmp w8, w19
    csel w8, w19, w8, gt
    b _fb_fill_rounded_rect_excl.ir_set
_fb_fill_rounded_rect_excl.ir_zero:
    mov w8, #0
_fb_fill_rounded_rect_excl.ir_set:
    str w8, [x28, #32]    // inner_r

// Active vertical clip bounds to avoid scanning off-screen rows
    ldr x0, [x28]
    call _fb_get_clip    // eax=cx0, edx=cy0, r10d=cx1, r11d=cy1
    cmp w8, w9
    b.ge _fb_fill_rounded_rect_excl.excl_done
    cmp w2, w10
    b.ge _fb_fill_rounded_rect_excl.excl_done

    ldr w21, [x28, #12]    // py_start = max(ry, cy0)
    cmp w21, w2
    csel w21, w2, w21, lt
    ldr w22, [x28, #12]
    ldr w15, [x28, #20]    // py_end = min(ry + rh, cy1)
    add w22, w22, w15
    cmp w22, w10
    csel w22, w10, w22, gt

_fb_fill_rounded_rect_excl.excl_row:
    cmp w21, w22
    b.ge _fb_fill_rounded_rect_excl.excl_done

// Outer span [r14d, r15d)
    mov w0, w21
    ldr w15, [x28, #12]    // ly = py - ry
    sub w0, w0, w15
    ldr w1, [x28, #20]    // rh
    ldr w2, [x28, #28]    // outer_r
    call _fb_round_inset    // eax = dx
    ldr w23, [x28, #8]
    add w23, w23, w8    // ox0 = rx + dx
    ldr w24, [x28, #8]
    ldr w15, [x28, #16]
    add w24, w24, w15
    sub w24, w24, w8    // ox1 = rx + rw - dx
    cmp w23, w24
    b.ge _fb_fill_rounded_rect_excl.excl_next

// Check if py falls inside exclusion box [ey, ey + eh) with ew > 0 && eh > 0
    ldr w8, [x20, #40]    // ew
    cmp w8, #0
    b.le _fb_fill_rounded_rect_excl.excl_full_span
    ldr w3, [x20, #48]    // eh
    cmp w3, #0
    b.le _fb_fill_rounded_rect_excl.excl_full_span
    ldr w2, [x20, #32]    // ey
    cmp w21, w2
    b.lt _fb_fill_rounded_rect_excl.excl_full_span
    add w2, w2, w3
    cmp w21, w2
    b.ge _fb_fill_rounded_rect_excl.excl_full_span

// Compute inner exclusion span [ebx, ecx)
    mov w0, w21
    ldr w15, [x20, #32]    // py - ey
    sub w0, w0, w15
    ldr w1, [x20, #48]    // eh
    ldr w2, [x28, #32]    // inner_r
    call _fb_round_inset    // eax = idx
    ldr w19, [x20, #24]
    add w19, w19, w8    // ix0 = ex + idx
    ldr w3, [x20, #24]
    ldr w15, [x20, #40]
    add w3, w3, w15
    sub w3, w3, w8    // ix1 = ex + ew - idx
    cmp w19, w3
    b.ge _fb_fill_rounded_rect_excl.excl_full_span

// Save ix1 in [rsp+36]
    str w3, [x28, #36]

// Left segment: [ox0, min(ox1, ix0))
    mov w3, w24
    cmp w3, w19
    csel w3, w19, w3, gt
    sub w3, w3, w23
    cmp w3, #0
    b.le _fb_fill_rounded_rect_excl.excl_right_seg
    ldr x0, [x28]
    mov w1, w23
    mov w2, w21
    mov w4, #1
    ldr w5, [x28, #24]
    call fb_fill_rect

_fb_fill_rounded_rect_excl.excl_right_seg:
// Right segment: [max(ox0, ix1), ox1)
    ldr w1, [x28, #36]    // ix1
    cmp w1, w23
    csel w1, w23, w1, lt
    mov w3, w24
    sub w3, w3, w1
    cmp w3, #0
    b.le _fb_fill_rounded_rect_excl.excl_next
    ldr x0, [x28]
    mov w2, w21
    mov w4, #1
    ldr w5, [x28, #24]
    call fb_fill_rect
    b _fb_fill_rounded_rect_excl.excl_next

_fb_fill_rounded_rect_excl.excl_full_span:
    ldr x0, [x28]
    mov w1, w23
    mov w2, w21
    mov w3, w24
    sub w3, w3, w23
    mov w4, #1
    ldr w5, [x28, #24]
    call fb_fill_rect

_fb_fill_rounded_rect_excl.excl_next:
    add w21, w21, #1
    b _fb_fill_rounded_rect_excl.excl_row

_fb_fill_rounded_rect_excl.excl_done:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_fb_fill_rounded_rect_excl.excl_ret:
    return

// ----------------------------------------------------------------------------
// fb_draw_box_shadow(rdi=fb, esi=x, edx=y, ecx=w, r8d=h, r9d=sx,
//                    [rsp+8]=sy, [rsp+16]=blur, [rsp+24]=spread,
//                    [rsp+32]=col, [rsp+40]=radius_and_flags)
// radius_and_flags: bits 0..15 = radius, bit 16 = inset flag (1=inset, 0=exterior).
// Exterior shadows clip the element's interior border-box cleanly (CSS Backgrounds 3).
// Inset shadows paint crisp inner rings or soft inner halos inside the border-box.
// Blurred shadows use 8 smooth Gaussian-attenuated rings.
// ----------------------------------------------------------------------------
fb_draw_box_shadow:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_draw_box_shadow.ret_now

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #88    // 6 pushes + ret = 56; + 88 = 144 (16-byte aligned)

// Args via rbp:
// [rbp+16] = sy, [rbp+24] = blur, [rbp+32] = spread, [rbp+40] = col, [rbp+48] = radius_flags
    ldr w8, [x20, #40]    // col
    mov w9, w8
    lsr w9, w9, #24    // base_alpha
    cbz w9, fb_draw_box_shadow.done

// Save original element border-box [x, y, w, h, orig_r]
    str x0, [x28]    // fb
    str w1, [x28, #32]    // orig_x
    str w2, [x28, #36]    // orig_y
    str w3, [x28, #40]    // orig_w
    str w4, [x28, #44]    // orig_h
    str w9, [x28, #12]    // base_alpha
    and w8, w8, #0xffffff
    str w8, [x28, #16]    // rgb_mask

    ldr w8, [x20, #48]    // radius_flags
    mov w2, w8
    and w2, w2, #0xffff
    str w2, [x28, #48]    // orig_r
    tst w8, #0x10000    // inset flag?
    b.ne fb_draw_box_shadow.inset_shadow

// --- Exterior CSS box-shadow ---
    ldr w10, [x20, #32]    // spread (signed)
    ldr w21, [x28, #32]
    add w21, w21, w5
    sub w21, w21, w10    // bx = x + sx - spread
    ldr w22, [x28, #36]
    ldr w15, [x20, #16]
    add w22, w22, w15
    sub w22, w22, w10    // by = y + sy - spread
    ldr w23, [x28, #40]
    add w23, w23, w10, lsl #1    // bw = w + 2*spread
    ldr w24, [x28, #44]
    add w24, w24, w10, lsl #1    // bh = h + 2*spread
    cmp w23, #0
    b.le fb_draw_box_shadow.done
    cmp w24, #0
    b.le fb_draw_box_shadow.done

// br = max(0, orig_r + spread)
    ldr w3, [x28, #48]
    add w3, w3, w10
    cmp w3, #0
    b.pl fb_draw_box_shadow.br_ok
    mov w3, #0
fb_draw_box_shadow.br_ok:
    str w3, [x28, #8]    // br

// Clamp blur to [0..64]
    ldr w8, [x20, #24]
    cmp w8, #0
    b.le fb_draw_box_shadow.crisp_shadow
    cmp w8, #64
    b.le fb_draw_box_shadow.blur_ok
    mov w8, #64
fb_draw_box_shadow.blur_ok:
    str w8, [x28, #20]    // blur (1..64)

// 8 concentric Gaussian-attenuated rings (outermost k=0 .. innermost k=7)
    mov w19, #0    // k = 0..7
fb_draw_box_shadow.ring_loop:
    cmp w19, #8
    b.ge fb_draw_box_shadow.done

// exp = (blur * (7 - k)) >> 3
    mov w8, #7
    sub w8, w8, w19
    ldr w14, [x28, #20]
    mul w8, w14, w8
    lsr w8, w8, #3    // exp
    str w8, [x28, #24]

// layer_a = (base_alpha * weight[k] + 128) >> 8
    adrp x2, fb_shadow_weights
    add x2, x2, :lo12:fb_shadow_weights
    ldrb w3, [x2, x19]
    ldr w14, [x28, #12]
    mul w3, w14, w3
    add w3, w3, #128
    lsr w3, w3, #8
    cbnz w3, fb_draw_box_shadow.la_nz
    mov w3, #1
fb_draw_box_shadow.la_nz:
    cmp w3, #255
    b.le fb_draw_box_shadow.la_ok
    mov w3, #255
fb_draw_box_shadow.la_ok:
    lsl w3, w3, #24
    ldr w15, [x28, #16]    // layer_col
    orr w3, w3, w15

    ldr w8, [x28, #24]    // exp
    mov w5, w3    // col
    ldr x0, [x28]    // fb
    mov w1, w21
    sub w1, w1, w8    // bx - exp
    mov w2, w22
    sub w2, w2, w8    // by - exp
    add w3, w23, w8, lsl #1    // bw + 2*exp
    add w4, w24, w8, lsl #1    // bh + 2*exp
    ldr w9, [x28, #8]
    add w9, w9, w8    // br + exp

    sub x28, x28, #48
    str w9, [x28]    // r
    ldr w8, [x28, #80]    // orig_x
    str w8, [x28, #8]
    ldr w8, [x28, #84]    // orig_y
    str w8, [x28, #16]
    ldr w8, [x28, #88]    // orig_w
    str w8, [x28, #24]
    ldr w8, [x28, #92]    // orig_h
    str w8, [x28, #32]
    ldr w8, [x28, #96]    // orig_r
    str w8, [x28, #40]
    call _fb_fill_rounded_rect_excl
    add x28, x28, #48

    add w19, w19, #1
    b fb_draw_box_shadow.ring_loop

fb_draw_box_shadow.crisp_shadow:
    ldr x0, [x28]
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w4, w24
    ldr w5, [x20, #40]    // full col
    sub x28, x28, #48
    ldr w8, [x28, #56]    // br
    str w8, [x28]
    ldr w8, [x28, #80]    // orig_x
    str w8, [x28, #8]
    ldr w8, [x28, #84]    // orig_y
    str w8, [x28, #16]
    ldr w8, [x28, #88]    // orig_w
    str w8, [x28, #24]
    ldr w8, [x28, #92]    // orig_h
    str w8, [x28, #32]
    ldr w8, [x28, #96]    // orig_r
    str w8, [x28, #40]
    call _fb_fill_rounded_rect_excl
    add x28, x28, #48
    b fb_draw_box_shadow.done

// --- Inset CSS box-shadow (paints ONLY inside [orig_x, orig_y, orig_w, orig_h)) ---
fb_draw_box_shadow.inset_shadow:
    ldr w10, [x20, #32]    // spread (signed)
    ldr w8, [x20, #16]    // sy
// Compute inner cutout:
// in_l = max(0, spread + sx), in_r = max(0, spread - sx)
// in_t = max(0, spread + sy), in_b = max(0, spread - sy)
    mov w21, w10
    add w21, w21, w5    // spread + sx
    cmp w21, #0
    b.pl fb_draw_box_shadow.il_ok
    mov w21, #0
fb_draw_box_shadow.il_ok:
    mov w22, w10
    sub w22, w22, w5    // spread - sx
    cmp w22, #0
    b.pl fb_draw_box_shadow.ir_ok
    mov w22, #0
fb_draw_box_shadow.ir_ok:
    mov w23, w10
    add w23, w23, w8    // spread + sy
    cmp w23, #0
    b.pl fb_draw_box_shadow.it_ok
    mov w23, #0
fb_draw_box_shadow.it_ok:
    mov w24, w10
    sub w24, w24, w8    // spread - sy
    cmp w24, #0
    b.pl fb_draw_box_shadow.ib_ok
    mov w24, #0
fb_draw_box_shadow.ib_ok:
// Base inner cutout rect [ex, ey, ew, eh]
    ldr w8, [x28, #32]
    add w8, w8, w21    // ex = orig_x + in_l
    str w8, [x28, #52]
    ldr w8, [x28, #36]
    add w8, w8, w23    // ey = orig_y + in_t
    str w8, [x28, #56]
    ldr w8, [x28, #40]
    sub w8, w8, w21
    sub w8, w8, w22    // ew = orig_w - in_l - in_r
    str w8, [x28, #60]
    ldr w8, [x28, #44]
    sub w8, w8, w23
    sub w8, w8, w24    // eh = orig_h - in_t - in_b
    str w8, [x28, #64]
    ldr w8, [x28, #48]
    sub w8, w8, w10
    cmp w8, #0
    b.pl fb_draw_box_shadow.inr_ok
    mov w8, #0
fb_draw_box_shadow.inr_ok:
    str w8, [x28, #68]    // inner_r

// Clamp blur to [0..32]
    ldr w8, [x20, #24]
    cmp w8, #0
    b.le fb_draw_box_shadow.inset_crisp
    cmp w8, #32
    b.le fb_draw_box_shadow.ib_blur_ok
    mov w8, #32
fb_draw_box_shadow.ib_blur_ok:
    str w8, [x28, #20]
    mov w19, #0    // k = 0..5 (6 soft inner rings)
fb_draw_box_shadow.inset_ring:
    cmp w19, #6
    b.ge fb_draw_box_shadow.done
    mov w8, #5
    sub w8, w8, w19
    ldr w14, [x28, #20]
    mul w8, w14, w8
    lsr w8, w8, #3    // exp = (blur * (5 - k)) >> 3
    str w8, [x28, #24]
    adrp x2, fb_shadow_weights
    add x2, x2, :lo12:fb_shadow_weights
    ldrb w3, [x2, x19]
    ldr w14, [x28, #12]
    mul w3, w14, w3
    add w3, w3, #128
    lsr w3, w3, #8
    cbnz w3, fb_draw_box_shadow.ila_nz
    mov w3, #1
fb_draw_box_shadow.ila_nz:
    cmp w3, #255
    b.le fb_draw_box_shadow.ila_ok
    mov w3, #255
fb_draw_box_shadow.ila_ok:
    lsl w3, w3, #24
    ldr w15, [x28, #16]    // layer_col
    orr w3, w3, w15

    ldr w8, [x28, #24]    // exp
    ldr x0, [x28]
    ldr w1, [x28, #32]
    ldr w2, [x28, #36]
    ldr w3, [x28, #40]
    ldr w4, [x28, #44]
    mov w5, w3    // wait - ecx was orig_w, restore layer_col!
    ldr w5, [x28, #16]
// recompute layer_col cleanly into r9d
    adrp x9, fb_shadow_weights
    add x9, x9, :lo12:fb_shadow_weights
    ldrb w10, [x9, x19]
    ldr w14, [x28, #12]
    mul w10, w14, w10
    add w10, w10, #128
    lsr w10, w10, #8
    cbnz w10, fb_draw_box_shadow.ila2_nz
    mov w10, #1
fb_draw_box_shadow.ila2_nz:
    cmp w10, #255
    b.le fb_draw_box_shadow.ila2_ok
    mov w10, #255
fb_draw_box_shadow.ila2_ok:
    lsl w10, w10, #24
    orr w5, w5, w10

    sub x28, x28, #48
    ldr w9, [x28, #96]    // orig_r
    str w9, [x28]
    ldr w9, [x28, #100]
    add w9, w9, w8    // ex + exp
    str w9, [x28, #8]
    ldr w9, [x28, #104]
    add w9, w9, w8    // ey + exp
    str w9, [x28, #16]
    ldr w9, [x28, #108]
    sub w9, w9, w8
    sub w9, w9, w8    // ew - 2*exp
    str w9, [x28, #24]
    ldr w9, [x28, #112]
    sub w9, w9, w8
    sub w9, w9, w8    // eh - 2*exp
    str w9, [x28, #32]
    ldr w9, [x28, #116]
    sub w9, w9, w8
    cmp w9, #0
    b.pl fb_draw_box_shadow.ir2_ok
    mov w9, #0
fb_draw_box_shadow.ir2_ok:
    str w9, [x28, #40]
    call _fb_fill_rounded_rect_excl
    add x28, x28, #48
    add w19, w19, #1
    b fb_draw_box_shadow.inset_ring

fb_draw_box_shadow.inset_crisp:
    ldr x0, [x28]
    ldr w1, [x28, #32]
    ldr w2, [x28, #36]
    ldr w3, [x28, #40]
    ldr w4, [x28, #44]
    ldr w5, [x20, #40]    // full col
    sub x28, x28, #48
    ldr w8, [x28, #96]    // orig_r
    str w8, [x28]
    ldr w8, [x28, #100]    // ex
    str w8, [x28, #8]
    ldr w8, [x28, #104]    // ey
    str w8, [x28, #16]
    ldr w8, [x28, #108]    // ew
    str w8, [x28, #24]
    ldr w8, [x28, #112]    // eh
    str w8, [x28, #32]
    ldr w8, [x28, #116]    // inner_r
    str w8, [x28, #40]
    call _fb_fill_rounded_rect_excl
    add x28, x28, #48

fb_draw_box_shadow.done:
    add x28, x28, #88
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
fb_draw_box_shadow.ret_now:
    return

// ----------------------------------------------------------------------------
// fb_measure_text_styled(rdi=str, rsi=len, edx=px_size, ecx=style_flags) -> eax
// Measures UTF-8 text width with Bold/Mono/Uppercase/BiDi accurately!
// style_flags: bit0=bold, bit1=mono, bit2=italic, bit3=uppercase,
//              bit4=underline, bit5=strike
// ----------------------------------------------------------------------------
fb_measure_text_styled:
    cbz x0, fb_measure_text_styled.ret_zero
    cmp x1, #0
    b.le fb_measure_text_styled.ret_zero

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // 6 pushes + ret = 56; + 40 = 96 (16-byte aligned)

    mov x21, x0    // str
    mov x22, x1    // len
    mov w23, w2    // px_size
    mov w24, w3    // style_flags
    cmp w23, #0
    b.gt fb_measure_text_styled.px_pos
    mov w23, #15
fb_measure_text_styled.px_pos:
    call ttf_is_active
    cbz w8, fb_measure_text_styled.bitmap_measure

// Set TrueType style (bits 0..2: Bold, Mono, Italic; bit 6 -> bit 3: Serif)
    mov w0, w24
    and w0, w0, #0x7
    mov w8, w24
    and w8, w8, #0x40
    lsr w8, w8, #3
    orr w0, w0, w8
    call ttf_set_style

// Check if synthetic bold (+1px/glyph) needed: (bold && !mono && !has_bold_font)
    mov w19, #0    // synth_bold = 0
    tst w24, #0x1
    b.eq fb_measure_text_styled.sb_ok
    tst w24, #0x2
    b.ne fb_measure_text_styled.sb_ok
    call ttf_has_bold_font
    cbnz w8, fb_measure_text_styled.sb_ok
    mov w19, #1
fb_measure_text_styled.sb_ok:
    str w19, [x28]    // synth_bold

// Fast scan for BiDi bytes (>= 0xD6)
    mov w3, #0
    mov w8, #0
fb_measure_text_styled.scan_bd:
    cmp x3, x22
    b.hs fb_measure_text_styled.scan_done
    ldrb w14, [x21, x3]
    cmp w14, #214
    b.hs fb_measure_text_styled.has_bd
    add x3, x3, #1
    b fb_measure_text_styled.scan_bd
fb_measure_text_styled.has_bd:
    mov w8, #1
fb_measure_text_styled.scan_done:
    cbnz w8, fb_measure_text_styled.bidi_measure

// ASCII/Latin path
    mov w19, #0    // total_w = 0
fb_measure_text_styled.asc_loop:
    cmp x22, #0
    b.le fb_measure_text_styled.ttf_done
    mov x0, x21
    mov x1, x22
    call utf8_decode_next
    cmp w2, #0
    b.le fb_measure_text_styled.ttf_done
    add x21, x21, x2
    sub x22, x22, x2
    tst w24, #0x8    // uppercase?
    b.eq fb_measure_text_styled.asc_no_up
    cmp w8, #97
    b.lo fb_measure_text_styled.asc_no_up
    cmp w8, #122
    b.hi fb_measure_text_styled.asc_no_up
    sub w8, w8, #32
fb_measure_text_styled.asc_no_up:
    mov w0, w8
    mov w1, w23
    call ttf_measure_char
    add w19, w19, w8
    ldr w15, [x28]    // +synth_bold
    add w19, w19, w15
    b fb_measure_text_styled.asc_loop

fb_measure_text_styled.bidi_measure:
    sub x28, x28, #2048    // 512 u32 cps (keeps 16-byte align!)
    mov x0, x21
    mov x1, x22
    mov x2, x28
    mov w3, #512
    call ttf_shape_bidi    // eax = num_cps
    mov w21, w8
    mov w22, #0    // i = 0
    mov w19, #0    // total_w = 0
fb_measure_text_styled.bd_loop:
    cmp w22, w21
    b.ge fb_measure_text_styled.bd_done
    ldr w8, [x28, x22, lsl #2]
    tst w24, #0x8
    b.eq fb_measure_text_styled.bd_no_up
    cmp w8, #97
    b.lo fb_measure_text_styled.bd_no_up
    cmp w8, #122
    b.hi fb_measure_text_styled.bd_no_up
    sub w8, w8, #32
fb_measure_text_styled.bd_no_up:
    mov w0, w8
    mov w1, w23
    call ttf_measure_char
    add w19, w19, w8
    ldr w15, [x28, #2048]    // +synth_bold
    add w19, w19, w15
    add w22, w22, #1
    b fb_measure_text_styled.bd_loop
fb_measure_text_styled.bd_done:
    add x28, x28, #2048

fb_measure_text_styled.ttf_done:
    mov w0, #0
    call ttf_set_style
    mov w8, w19
    b fb_measure_text_styled.epilogue

fb_measure_text_styled.bitmap_measure:
// Map style_flags to legacy LFLAG_*
    mov w2, #0
    tst w24, #0x1
    b.eq fb_measure_text_styled.bm_nob
    orr w2, w2, #0x1    // or edx, LFLAG_BOLD
fb_measure_text_styled.bm_nob:
    tst w24, #0x2
    b.eq fb_measure_text_styled.bm_nom
    orr w2, w2, #0x20    // or edx, LFLAG_MONO
fb_measure_text_styled.bm_nom:
    cmp w23, #22
    b.lt fb_measure_text_styled.bm_nos
    orr w2, w2, #0x4    // or edx, LFLAG_SCALE2
fb_measure_text_styled.bm_nos:
    mov x0, x21
    mov x1, x22
    call font_measure_text

fb_measure_text_styled.epilogue:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
fb_measure_text_styled.ret_zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// fb_draw_text_styled(rdi=fb, esi=x, edx=y, rcx=str, r8=len, r9d=color,
//                     [rsp+8]=px_size, [rsp+16]=style_flags) -> eax (total_adv)
// Renders UTF-8 text with Bold/Mono/Italic/Uppercase/Underline/Strikethrough
// + BiDi/Arabic shaping + active clip rect, resetting ttf_set_style(0) on exit.
// style_flags: bit0=bold, bit1=mono, bit2=italic, bit3=uppercase,
//              bit4=underline, bit5=strike
// ----------------------------------------------------------------------------
fb_draw_text_styled:
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_draw_text_styled.ret_zero
    cbz x3, fb_draw_text_styled.ret_zero
    cmp x4, #0
    b.le fb_draw_text_styled.ret_zero

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #56    // 6 pushes + ret = 56; + 56 = 112 (16-byte aligned)

// Args via rbp: [rbp+16] = px_size, [rbp+24] = style_flags
// Locals:
// [rsp+0]  = fb
// [rsp+8]  = start_x
// [rsp+12] = cur_x
// [rsp+16] = y
// [rsp+20] = color
// [rsp+24] = px_size
// [rsp+28] = style_flags
// [rsp+32] = synth_bold (0 or 1)
// [rsp+36] = total_adv
    str x0, [x28]
    str w1, [x28, #8]
    str w1, [x28, #12]
    str w2, [x28, #16]
    str w5, [x28, #20]
    ldr w8, [x20, #16]
    cmp w8, #0
    b.gt fb_draw_text_styled.px_ok
    mov w8, #15
fb_draw_text_styled.px_ok:
    str w8, [x28, #24]
    ldr w8, [x20, #24]
    str w8, [x28, #28]
    str wzr, [x28, #36]

    mov x21, x3    // str
    mov x22, x4    // len

    call ttf_is_active
    cbz w8, fb_draw_text_styled.bitmap_styled

// Activate requested TrueType style (bits 0..2: Bold, Mono, Italic; bit 6 -> bit 3: Serif)
    ldr w0, [x28, #28]
    and w0, w0, #0x7
    ldr w8, [x28, #28]
    and w8, w8, #0x40
    lsr w8, w8, #3
    orr w0, w0, w8
    call ttf_set_style

// Determine whether synthetic bold fallback is needed
    mov w8, #0
    ldr w14, [x28, #28]
    tst w14, #0x1
    b.eq fb_draw_text_styled.sb_set
    ldr w14, [x28, #28]
    tst w14, #0x2
    b.ne fb_draw_text_styled.sb_set
    call ttf_has_bold_font
    cbnz w8, fb_draw_text_styled.sb_zero
    mov w8, #1
    b fb_draw_text_styled.sb_set
fb_draw_text_styled.sb_zero:
    mov w8, #0
fb_draw_text_styled.sb_set:
    str w8, [x28, #32]

// Fast scan for any byte >= 0xD6 (BiDi / Arabic / Hebrew)
    mov w3, #0
fb_draw_text_styled.scan_bd:
    cmp x3, x22
    b.hs fb_draw_text_styled.ascii_path
    ldrb w14, [x21, x3]
    cmp w14, #214
    b.hs fb_draw_text_styled.bidi_path
    add x3, x3, #1
    b fb_draw_text_styled.scan_bd

fb_draw_text_styled.ascii_path:
    mov w19, #0    // total_adv = 0
fb_draw_text_styled.asc_loop:
    cmp x22, #0
    b.le fb_draw_text_styled.ttf_finish
    mov x0, x21
    mov x1, x22
    call utf8_decode_next
    cmp w2, #0
    b.le fb_draw_text_styled.ttf_finish
    add x21, x21, x2
    sub x22, x22, x2
    ldr w14, [x28, #28]    // uppercase?
    tst w14, #0x8
    b.eq fb_draw_text_styled.asc_no_up
    cmp w8, #97
    b.lo fb_draw_text_styled.asc_no_up
    cmp w8, #122
    b.hi fb_draw_text_styled.asc_no_up
    sub w8, w8, #32
fb_draw_text_styled.asc_no_up:
    mov w23, w8    // cp
    ldr x0, [x28]
    ldr w1, [x28, #12]
    ldr w2, [x28, #16]
    mov w3, w23
    ldr w4, [x28, #24]
    ldr w5, [x28, #20]
    call ttf_draw_char
    mov w24, w8    // adv
    ldr w14, [x28, #32]
    cbz w14, fb_draw_text_styled.asc_adv
    ldr x0, [x28]
    ldr w1, [x28, #12]
    add w1, w1, #1
    ldr w2, [x28, #16]
    mov w3, w23
    ldr w4, [x28, #24]
    ldr w5, [x28, #20]
    call ttf_draw_char
    add w24, w24, #1
fb_draw_text_styled.asc_adv:
    ldr w14, [x28, #12]
    add w14, w14, w24
    str w14, [x28, #12]
    add w19, w19, w24
    b fb_draw_text_styled.asc_loop

fb_draw_text_styled.bidi_path:
    sub x28, x28, #2048    // 512 u32 cps (keeps 16-byte align!)
    mov x0, x21
    mov x1, x22
    mov x2, x28
    mov w3, #512
    call ttf_shape_bidi    // eax = num_cps
    mov w21, w8
    mov w22, #0    // i = 0
    mov w19, #0    // total_adv = 0
fb_draw_text_styled.bd_loop:
    cmp w22, w21
    b.ge fb_draw_text_styled.bd_done
    ldr w8, [x28, x22, lsl #2]
    ldr w14, [x28, #2076]
    tst w14, #0x8
    b.eq fb_draw_text_styled.bd_no_up
    cmp w8, #97
    b.lo fb_draw_text_styled.bd_no_up
    cmp w8, #122
    b.hi fb_draw_text_styled.bd_no_up
    sub w8, w8, #32
fb_draw_text_styled.bd_no_up:
    mov w23, w8
    ldr x0, [x28, #2048]
    ldr w1, [x28, #2060]
    ldr w2, [x28, #2064]
    mov w3, w23
    ldr w4, [x28, #2072]
    ldr w5, [x28, #2068]
    call ttf_draw_char
    mov w24, w8
    ldr w14, [x28, #2080]
    cbz w14, fb_draw_text_styled.bd_adv
    ldr x0, [x28, #2048]
    ldr w1, [x28, #2060]
    add w1, w1, #1
    ldr w2, [x28, #2064]
    mov w3, w23
    ldr w4, [x28, #2072]
    ldr w5, [x28, #2068]
    call ttf_draw_char
    add w24, w24, #1
fb_draw_text_styled.bd_adv:
    ldr w14, [x28, #2060]
    add w14, w14, w24
    str w14, [x28, #2060]
    add w19, w19, w24
    add w22, w22, #1
    b fb_draw_text_styled.bd_loop
fb_draw_text_styled.bd_done:
    add x28, x28, #2048

fb_draw_text_styled.ttf_finish:
    str w19, [x28, #36]
// Always reset style to 0 before returning
    mov w0, #0
    call ttf_set_style
    b fb_draw_text_styled.decorations

fb_draw_text_styled.bitmap_styled:
// Map style_flags -> LFLAG_*
    mov w23, #0
    ldr w14, [x28, #28]
    tst w14, #0x1
    b.eq fb_draw_text_styled.bs_nob
    orr w23, w23, #0x1    // or r14d, LFLAG_BOLD
fb_draw_text_styled.bs_nob:
    ldr w14, [x28, #28]
    tst w14, #0x2
    b.eq fb_draw_text_styled.bs_nom
    orr w23, w23, #0x20    // or r14d, LFLAG_MONO
fb_draw_text_styled.bs_nom:
    ldr w14, [x28, #24]
    cmp w14, #22
    b.lt fb_draw_text_styled.bs_nos
    orr w23, w23, #0x4    // or r14d, LFLAG_SCALE2
fb_draw_text_styled.bs_nos:
    mov w19, #0
fb_draw_text_styled.bm_loop:
    cmp x22, #0
    b.le fb_draw_text_styled.bm_done
    mov x0, x21
    mov x1, x22
    call utf8_decode_next
    cmp w2, #0
    b.le fb_draw_text_styled.bm_done
    add x21, x21, x2
    sub x22, x22, x2
    ldr w14, [x28, #28]
    tst w14, #0x8
    b.eq fb_draw_text_styled.bm_no_up
    cmp w8, #97
    b.lo fb_draw_text_styled.bm_no_up
    cmp w8, #122
    b.hi fb_draw_text_styled.bm_no_up
    sub w8, w8, #32
fb_draw_text_styled.bm_no_up:
    cmp w8, #255
    b.ls fb_draw_text_styled.bm_cp_ok
    mov w8, #63
fb_draw_text_styled.bm_cp_ok:
    ldr x0, [x28]
    ldr w1, [x28, #12]
    ldr w2, [x28, #16]
    mov w3, w8
    ldr w4, [x28, #20]
    mov w5, w23
    call fb_draw_char
    ldr w14, [x28, #12]
    add w14, w14, w8
    str w14, [x28, #12]
    add w19, w19, w8
    b fb_draw_text_styled.bm_loop
fb_draw_text_styled.bm_done:
    str w19, [x28, #36]

fb_draw_text_styled.decorations:
    ldr w19, [x28, #36]    // total_adv
    cmp w19, #0
    b.le fb_draw_text_styled.done

// Line thickness: 2px for px_size >= 24, else 1px
    mov w23, #1
    ldr w14, [x28, #24]
    cmp w14, #24
    b.lt fb_draw_text_styled.th_ok
    mov w23, #2
fb_draw_text_styled.th_ok:
// Underline (bit 4 = 16)
    ldr w14, [x28, #28]
    tst w14, #0x10
    b.eq fb_draw_text_styled.chk_strike
    ldr x0, [x28]
    ldr w1, [x28, #8]    // start_x
    ldr w2, [x28, #16]    // y
    ldr w15, [x28, #24]    // y + px_size
    add w2, w2, w15
    sub w2, w2, #1    // baseline + ~2px
    mov w3, w19    // total_adv
    mov w4, w23    // thickness
    ldr w5, [x28, #20]    // color
    call fb_fill_rect

fb_draw_text_styled.chk_strike:
// Strikethrough (bit 5 = 32)
    ldr w14, [x28, #28]
    tst w14, #0x20
    b.eq fb_draw_text_styled.done
    ldr w8, [x28, #24]
    mov w13, #55
    mul w8, w8, w13
    asr w2, w8, #31
    mov w3, #100
    mov w15, w3    // px_size * 55 / 100
    sdiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w2, [x28, #16]
    add w2, w2, w8
    ldr x0, [x28]
    ldr w1, [x28, #8]
    mov w3, w19
    mov w4, w23
    ldr w5, [x28, #20]
    call fb_fill_rect

fb_draw_text_styled.done:
    ldr w8, [x28, #36]
    add x28, x28, #56
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
fb_draw_text_styled.ret_zero:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// fb_draw_rounded_rect_outline(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h,
//                              r9=color_argb, [rsp+8]=radius, [rsp+16]=thickness)
// Crisp circular rounded-rectangle border with full clip & alpha blending.
// Matches fb_fill_rounded_rect_r's exact circle chord geometry.
// ----------------------------------------------------------------------------
fb_draw_rounded_rect_outline:
    ldr w9, [x28, #8]    // radius
    ldr w10, [x28, #16]    // thickness
    cmp w3, #0
    b.le fb_draw_rounded_rect_outline.drro_ret
    cmp w4, #0
    b.le fb_draw_rounded_rect_outline.drro_ret
    cmp w10, #1
    b.ge fb_draw_rounded_rect_outline.drro_t_ok
    mov w10, #1
fb_draw_rounded_rect_outline.drro_t_ok:
    cmp w10, #15
    b.le fb_draw_rounded_rect_outline.drro_t_cap
    mov w10, #15
fb_draw_rounded_rect_outline.drro_t_cap:
// Clamp radius to min(w/2, h/2, 127)
    mov w8, w3
    lsr w8, w8, #1
    cmp w9, w8
    csel w9, w8, w9, gt
    mov w8, w4
    lsr w8, w8, #1
    cmp w9, w8
    csel w9, w8, w9, gt
    cmp w9, #127
    b.le fb_draw_rounded_rect_outline.drro_r_cap
    mov w9, #127
fb_draw_rounded_rect_outline.drro_r_cap:
    cmp w9, #1
    b.le fb_draw_rect_outline

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #56    // 6 pushes + ret + 56 = 112 (16-byte aligned!)

// [rsp+0]  = r
// [rsp+4]  = t (thickness)
// [rsp+8]  = two_r
// [rsp+12] = four_r2
// [rsp+16] = ri = max(0, r - t)
// [rsp+20] = two_ri
// [rsp+24] = four_ri2
// [rsp+28] = i
// [rsp+32] = out_dx
// [rsp+36] = in_dx
    mov x19, x0    // fb
    mov w21, w1    // x
    mov w22, w2    // y
    mov w23, w3    // w
    mov w24, w4    // h
    mov w20, w5    // color
    str w9, [x28]    // r
    str w10, [x28, #4]    // t
    lsl w8, w9, #1
    str w8, [x28, #8]    // 2*r
    mul w8, w8, w8
    str w8, [x28, #12]    // 4*r^2
    mov w8, w9
    sub w8, w8, w10
    cmp w8, #0
    b.pl fb_draw_rounded_rect_outline.drro_ri_ok
    mov w8, #0
fb_draw_rounded_rect_outline.drro_ri_ok:
    str w8, [x28, #16]    // ri
    add w8, w8, w8
    str w8, [x28, #20]    // 2*ri
    mul w8, w8, w8
    str w8, [x28, #24]    // 4*ri^2
    str wzr, [x28, #28]    // i = 0

fb_draw_rounded_rect_outline.drro_loop:
    ldr w8, [x28, #28]
    ldr w15, [x28]
    cmp w8, w15
    b.ge fb_draw_rounded_rect_outline.drro_sides

// out_dx = (2*r - isqrt(4*r^2 - (2*r - 2*i - 1)^2)) >> 1
    ldr w2, [x28, #8]
    lsl w3, w8, #1
    add w3, w3, #1
    sub w2, w2, w3
    mul w2, w2, w2
    ldr w3, [x28, #12]
    sub w3, w3, w2
    scvtf d0, w3
    fsqrt d0, d0
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d0
    tbnz w12, #31, .Lt6
    mov w3, #0x80000000
.Lt6:
    ldr w2, [x28, #8]
    sub w2, w2, w3
    lsr w2, w2, #1
    str w2, [x28, #32]    // out_dx

// If i < t: draw full horizontal top & bottom span [x + out_dx .. x + w - out_dx)
    ldr w15, [x28, #4]
    cmp w8, w15
    b.ge fb_draw_rounded_rect_outline.drro_arc
    lsl w3, w2, #1
    mov w8, w23
    subs w8, w8, w3    // span_w
    b.le fb_draw_rounded_rect_outline.drro_next
    str x8, [x28, #-8]!
    mov x0, x19
    add w1, w21, w2
    mov w2, w22
    ldr w15, [x28, #36]
    add w2, w2, w15
    mov w3, w8
    mov w4, #1
    mov w5, w20
    call fb_fill_rect
    ldr x8, [x28], #8
    ldr w2, [x28, #32]
    mov x0, x19
    add w1, w21, w2
    add w2, w22, w24
    sub w2, w2, #1
    ldr w15, [x28, #28]
    sub w2, w2, w15
    mov w3, w8
    mov w4, #1
    mov w5, w20
    call fb_fill_rect
    b fb_draw_rounded_rect_outline.drro_next

fb_draw_rounded_rect_outline.drro_arc:
// Compute inner_dx for row j = i - t on inner circle of radius ri
    ldr w8, [x28, #28]
    ldr w15, [x28, #4]    // j = i - t
    sub w8, w8, w15
    ldr w3, [x28, #16]    // ri
    cmp w3, #0
    b.le fb_draw_rounded_rect_outline.drro_in_flat
    cmp w8, w3
    b.ge fb_draw_rounded_rect_outline.drro_in_flat
    ldr w2, [x28, #20]    // 2*ri
    lsl w3, w8, #1
    add w3, w3, #1
    sub w2, w2, w3
    mul w2, w2, w2
    ldr w3, [x28, #24]    // 4*ri^2
    sub w3, w3, w2
    scvtf d0, w3
    fsqrt d0, d0
    fmov x12, d0
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w3, d0
    tbnz w12, #31, .Lt7
    mov w3, #0x80000000
.Lt7:
    ldr w2, [x28, #20]
    sub w2, w2, w3
    lsr w2, w2, #1
    ldr w15, [x28, #4]    // in_dx = t + inner_chord_dx
    add w2, w2, w15
    b fb_draw_rounded_rect_outline.drro_in_ok
fb_draw_rounded_rect_outline.drro_in_flat:
    ldr w2, [x28, #4]    // in_dx = t
fb_draw_rounded_rect_outline.drro_in_ok:
// Ensure at least t pixels wide (seg_w = max(t, in_dx - out_dx))
    mov w8, w2
    ldr w15, [x28, #32]
    sub w8, w8, w15
    ldr w15, [x28, #4]
    cmp w8, w15
    b.ge fb_draw_rounded_rect_outline.drro_sw_ok
    ldr w8, [x28, #4]
fb_draw_rounded_rect_outline.drro_sw_ok:
// Clamp seg_w so left & right don't overlap past center
    mov w3, w23
    lsr w3, w3, #1
    ldr w15, [x28, #32]
    sub w3, w3, w15
    cmp w8, w3
    b.le fb_draw_rounded_rect_outline.drro_sw_c
    mov w8, w3
fb_draw_rounded_rect_outline.drro_sw_c:
    cmp w8, #0
    b.le fb_draw_rounded_rect_outline.drro_next
    str w8, [x28, #36]    // seg_w

// Top-left arc pixel(s)
    mov x0, x19
    mov w1, w21
    ldr w15, [x28, #32]
    add w1, w1, w15
    mov w2, w22
    ldr w15, [x28, #28]
    add w2, w2, w15
    mov w3, w8
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Top-right arc pixel(s)
    mov x0, x19
    mov w1, w21
    add w1, w1, w23
    ldr w15, [x28, #32]
    sub w1, w1, w15
    ldr w15, [x28, #36]
    sub w1, w1, w15
    mov w2, w22
    ldr w15, [x28, #28]
    add w2, w2, w15
    ldr w3, [x28, #36]
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Bottom-left arc pixel(s)
    mov x0, x19
    mov w1, w21
    ldr w15, [x28, #32]
    add w1, w1, w15
    add w2, w22, w24
    sub w2, w2, #1
    ldr w15, [x28, #28]
    sub w2, w2, w15
    ldr w3, [x28, #36]
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

// Bottom-right arc pixel(s)
    mov x0, x19
    mov w1, w21
    add w1, w1, w23
    ldr w15, [x28, #32]
    sub w1, w1, w15
    ldr w15, [x28, #36]
    sub w1, w1, w15
    add w2, w22, w24
    sub w2, w2, #1
    ldr w15, [x28, #28]
    sub w2, w2, w15
    ldr w3, [x28, #36]
    mov w4, #1
    mov w5, w20
    call fb_fill_rect

fb_draw_rounded_rect_outline.drro_next:
    ldr w14, [x28, #28]
    add w14, w14, #1
    str w14, [x28, #28]
    b fb_draw_rounded_rect_outline.drro_loop

fb_draw_rounded_rect_outline.drro_sides:
// Left & right vertical straight edges between y+r and y+h-r
    ldr w8, [x28, #8]    // 2*r
    mov w4, w24
    subs w4, w4, w8    // mid_h = h - 2*r
    b.le fb_draw_rounded_rect_outline.drro_done
    str x4, [x28, #-8]!
    mov x0, x19
    mov w1, w21
    mov w2, w22
    ldr w15, [x28, #8]
    add w2, w2, w15
    ldr w3, [x28, #12]    // t
    mov w5, w20
    call fb_fill_rect
    ldr x4, [x28], #8
    mov x0, x19
    mov w1, w21
    add w1, w1, w23
    ldr w15, [x28, #4]    // x + w - t
    sub w1, w1, w15
    mov w2, w22
    ldr w15, [x28]
    add w2, w2, w15
    ldr w3, [x28, #4]    // t
    mov w5, w20
    call fb_fill_rect

fb_draw_rounded_rect_outline.drro_done:
    add x28, x28, #56
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_draw_rounded_rect_outline.drro_ret:
    return

// ----------------------------------------------------------------------------
// fb_blit_image_scaled_r(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
//                        r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h, [rsp+24]=radius)
// Scaled image blit with anti-aliased SDF rounded-corner / circular clipping!
// ----------------------------------------------------------------------------
fb_blit_image_scaled_r:
    ldr w8, [x28, #24]    // radius
    cmp w8, #0
    b.le fb_blit_image_scaled
    ldr w9, [x28, #8]    // src_w
    ldr w10, [x28, #16]    // src_h
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_blit_image_scaled_r.bir_ret
    cbz x5, fb_blit_image_scaled_r.bir_ret
    cmp w3, #0
    b.le fb_blit_image_scaled_r.bir_ret
    cmp w4, #0
    b.le fb_blit_image_scaled_r.bir_ret
    cmp w9, #0
    b.le fb_blit_image_scaled_r.bir_ret
    cmp w10, #0
    b.le fb_blit_image_scaled_r.bir_ret

// Clamp radius to min(dst_w/2, dst_h/2, 127)
    str x2, [x28, #-8]!
    mov w2, w3
    lsr w2, w2, #1
    cmp w8, w2
    csel w8, w2, w8, gt
    mov w2, w4
    lsr w2, w2, #1
    cmp w8, w2
    csel w8, w2, w8, gt
    ldr x2, [x28], #8
    cmp w8, #127
    b.le fb_blit_image_scaled_r.bir_r_ok
    mov w8, #127
fb_blit_image_scaled_r.bir_r_ok:
    cmp w8, #0
    b.le fb_blit_image_scaled

    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #72    // 6 pushes + ret + 72 = 128 (16-byte aligned!)

// [rsp+0]  = fb_ptr
// [rsp+8]  = src_pixels
// [rsp+16] = dst_x
// [rsp+20] = dst_y
// [rsp+24] = dst_w
// [rsp+28] = dst_h
// [rsp+32] = src_w
// [rsp+36] = src_h
// [rsp+40] = eff_x0
// [rsp+44] = eff_x1
// [rsp+48] = eff_y0
// [rsp+52] = eff_y1
// [rsp+56] = radius (i32)
// [rsp+64] = r_dbl (f64)
    str x0, [x28]
    str x5, [x28, #8]
    str w1, [x28, #16]
    str w2, [x28, #20]
    str w3, [x28, #24]
    str w4, [x28, #28]
    str w9, [x28, #32]
    str w10, [x28, #36]
    str w8, [x28, #56]
    scvtf d0, w8
    str d0, [x28, #64]

    call _fb_get_clip
    cmp w8, w9
    b.ge fb_blit_image_scaled_r.bir_done
    cmp w2, w10
    b.ge fb_blit_image_scaled_r.bir_done
    str w8, [x28, #40]
    str w9, [x28, #44]
    str w2, [x28, #48]
    str w10, [x28, #52]

    mov w21, #0    // dy = 0
fb_blit_image_scaled_r.bir_yloop:
    ldr w15, [x28, #28]
    cmp w21, w15
    b.ge fb_blit_image_scaled_r.bir_done
    ldr w8, [x28, #20]
    add w8, w8, w21    // py
    ldr w15, [x28, #48]
    cmp w8, w15
    b.lt fb_blit_image_scaled_r.bir_next_y
    ldr w15, [x28, #52]
    cmp w8, w15
    b.ge fb_blit_image_scaled_r.bir_done

    ldr x19, [x28]
    ldrsw x2, [x19, #24]    // movsxd rdx, dword [rbx + FB_STRIDE]
    sxtw x22, w8
    mul x22, x2, x22
    ldr x15, [x19]    // add r13, [rbx + FB_PIXELS]  ; dst_row
    add x22, x22, x15

    mov w8, w21
    ldr w14, [x28, #36]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #28]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w3, [x28, #32]
    mul x8, x3, x8
    lsl x8, x8, #2
    ldr x15, [x28, #8]
    add x8, x8, x15
    mov x23, x8    // src_row

    mov w24, #0    // dx = 0
fb_blit_image_scaled_r.bir_xloop:
    ldr w15, [x28, #24]
    cmp w24, w15
    b.ge fb_blit_image_scaled_r.bir_next_y
    ldr w19, [x28, #16]
    add w19, w19, w24    // px
    ldr w15, [x28, #40]
    cmp w19, w15
    b.lt fb_blit_image_scaled_r.bir_next_x
    ldr w15, [x28, #44]
    cmp w19, w15
    b.ge fb_blit_image_scaled_r.bir_next_y

// Compute SDF corner coverage (255 = inside, 0 = outside, 1..254 = AA edge)
    ldr w8, [x28, #56]    // r
    mov w4, #255    // cov = 255
// Check vertical corner zone: dy < r or dy >= dst_h - r
    mov w2, #0    // fy_mode (0=none, 1=top, 2=bot)
    cmp w21, w8
    b.lt fb_blit_image_scaled_r.bir_cy_top
    ldr w3, [x28, #28]
    sub w3, w3, w8
    cmp w21, w3
    b.lt fb_blit_image_scaled_r.bir_cov_ready    // middle vertical band -> inside!
// bottom corner: cy = dst_h - r, fy = (dy + 0.5) - (dst_h - r)
    mov w2, w21
    sub w2, w2, w3
    scvtf d1, w2
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d1, d1, d16
    b fb_blit_image_scaled_r.bir_chk_cx
fb_blit_image_scaled_r.bir_cy_top:
// top corner: cy = r, fy = r - (dy + 0.5)
    mov w2, w8
    sub w2, w2, w21
    scvtf d1, w2
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fsub d1, d1, d16
fb_blit_image_scaled_r.bir_chk_cx:
// Check horizontal corner zone: dx < r or dx >= dst_w - r
    cmp w24, w8
    b.lt fb_blit_image_scaled_r.bir_cx_left
    ldr w3, [x28, #24]
    sub w3, w3, w8
    cmp w24, w3
    b.lt fb_blit_image_scaled_r.bir_cov_ready    // middle horizontal band -> inside!
    mov w2, w24
    sub w2, w2, w3
    scvtf d0, w2
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d0, d0, d16
    b fb_blit_image_scaled_r.bir_sdf
fb_blit_image_scaled_r.bir_cx_left:
    mov w2, w8
    sub w2, w2, w24
    scvtf d0, w2
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fsub d0, d0, d16
fb_blit_image_scaled_r.bir_sdf:
// d = sqrt(fx*fx + fy*fy); cov_f = r - d + 0.5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fsqrt d0, d0
    ldr d2, [x28, #64]    // r
    fsub d2, d2, d0
    adrp x16, fb_dbl_half
    ldr d16, [x16, :lo12:fb_dbl_half]
    fadd d2, d2, d16
    movi v3.2d, #0
    fcmp d2, d3
    b.le fb_blit_image_scaled_r.bir_next_x    // completely outside corner circle!
    adrp x16, fb_dbl_one
    ldr d16, [x16, :lo12:fb_dbl_one]
    fcmp d2, d16
    b.ge fb_blit_image_scaled_r.bir_cov_ready    // completely inside!
    adrp x16, fb_dbl_256
    ldr d16, [x16, :lo12:fb_dbl_256]
    fmul d2, d2, d16
    fmov x12, d2
    ubfx x12, x12, #52, #11
    sub w12, w12, #1054
    fcvtzs w4, d2
    tbnz w12, #31, .Lt8
    mov w4, #0x80000000
.Lt8:
    cmp w4, #255
    b.le fb_blit_image_scaled_r.bir_cov_min
    mov w4, #255
fb_blit_image_scaled_r.bir_cov_min:
    cmp w4, #0
    b.le fb_blit_image_scaled_r.bir_next_x

fb_blit_image_scaled_r.bir_cov_ready:
// Sample source pixel: sx = (dx * src_w) / dst_w
    mov w8, w24
    ldr w14, [x28, #32]
    mul w8, w14, w8
    mov w2, #0
    ldr w15, [x28, #24]
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    ldr w1, [x23, x8, lsl #2]
    mov w3, w1
    lsr w3, w3, #24    // src_a
    cbz w3, fb_blit_image_scaled_r.bir_next_x
    cmp w4, #255
    b.eq fb_blit_image_scaled_r.bir_a_ok
    mul w3, w4, w3
    add w3, w3, #127
    mov w8, w3
    lsr w8, w8, #8
    add w3, w3, w8
    add w3, w3, #1
    lsr w3, w3, #8    // eff_a = (src_a * cov) / 255
    cbz w3, fb_blit_image_scaled_r.bir_next_x
fb_blit_image_scaled_r.bir_a_ok:
    cmp w3, #255
    b.eq fb_blit_image_scaled_r.bir_opaque

// Alpha blend src (esi) with eff_a (ecx) over dst_row[ebx]
    mov w20, #255
    sub w20, w20, w3
    sxtw x19, w19
    ldr w0, [x22, x19, lsl #2]

    mov w8, w1
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    mov w5, w8

    mov w8, w1
    lsr w8, w8, #8
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #8
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #8
    orr w5, w5, w8

    mov w8, w1
    lsr w8, w8, #16
    and w8, w8, #0xff
    mul w8, w3, w8
    mov w2, w0
    lsr w2, w2, #16
    and w2, w2, #0xff
    mul w2, w20, w2
    add w8, w8, w2
    add w8, w8, #127
    mov w4, w8
    lsr w4, w4, #8
    add w8, w8, w4
    add w8, w8, #1
    lsr w8, w8, #8
    lsl w8, w8, #16
    orr w5, w5, w8
    orr w5, w5, #0xff000000
    str w5, [x22, x19, lsl #2]
    b fb_blit_image_scaled_r.bir_next_x

fb_blit_image_scaled_r.bir_opaque:
    sxtw x19, w19
    str w1, [x22, x19, lsl #2]

fb_blit_image_scaled_r.bir_next_x:
    add w24, w24, #1
    b fb_blit_image_scaled_r.bir_xloop

fb_blit_image_scaled_r.bir_next_y:
    add w21, w21, #1
    b fb_blit_image_scaled_r.bir_yloop

fb_blit_image_scaled_r.bir_done:
    add x28, x28, #72
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_blit_image_scaled_r.bir_ret:
    return

// ----------------------------------------------------------------------------
// fb_draw_slant_line(rdi=fb_ptr, rsi=x, rdx=y, rcx=h, r8=slant_dx, r9=color_argb)
// Draws a crisp 1px anti-aliased slanted "/" line from (x+slant_dx, y) to (x, y+h-1).
// ----------------------------------------------------------------------------
fb_draw_slant_line:
    cmp w3, #0
    b.le fb_draw_slant_line.sl_ret
    // cmp qword [rdi + FB_PIXELS], 0
    ldr x14, [x0]
    cbz x14, fb_draw_slant_line.sl_ret
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    stp x20, x24, [x28, #-16]!
    sub x28, x28, #24    // 6 pushes + ret + 24 = 80 (16-byte aligned!)

    mov x19, x0    // fb
    mov w21, w1    // x_bot (leftmost at bottom)
    mov w22, w2    // y_top
    mov w23, w3    // h
    mov w24, w4    // slant_dx (e.g. 3)
    mov w20, w5    // color_argb
    mov w8, w5
    lsr w8, w8, #24
    str w8, [x28]    // base_alpha
    mov w8, w23
    sub w8, w8, #1
    cmp w8, #1
    b.ge fb_draw_slant_line.sl_den_ok
    mov w8, #1
fb_draw_slant_line.sl_den_ok:
    str w8, [x28, #4]    // denom = max(1, h - 1)
    str wzr, [x28, #8]    // i = 0

fb_draw_slant_line.sl_loop:
    ldr w8, [x28, #8]
    cmp w8, w23
    b.ge fb_draw_slant_line.sl_done
// x_fp = ((h - 1 - i) * slant_dx * 256) / denom
    ldr w3, [x28, #4]
    sub w3, w3, w8
    cmp w3, #0
    b.pl fb_draw_slant_line.sl_c_ok
    mov w3, #0
fb_draw_slant_line.sl_c_ok:
    mul w3, w24, w3
    lsl w3, w3, #8
    mov w8, w3
    mov w2, #0
    ldr w15, [x28, #4]    // eax = x_fp (8.8 fixed)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w3, w8
    lsr w3, w3, #8    // ix
    and w8, w8, #0xff    // frac (0..255)
    str w3, [x28, #12]    // save ix
    str w8, [x28, #16]    // save frac

// Left pixel at (x_bot + ix, y_top + i) with alpha = base_a * (255 - frac) / 255
    mov w2, #255
    sub w2, w2, w8
    ldr w14, [x28]
    mul w2, w14, w2
    lsr w2, w2, #8
    cbz w2, fb_draw_slant_line.sl_p2
    lsl w2, w2, #24
    mov w5, w20
    and w5, w5, #0xffffff
    orr w5, w5, w2
    mov x0, x19
    mov w1, w21
    ldr w15, [x28, #12]
    add w1, w1, w15
    mov w2, w22
    ldr w15, [x28, #8]
    add w2, w2, w15
    mov w3, #1
    mov w4, #1
    call fb_fill_rect

fb_draw_slant_line.sl_p2:
// Right pixel at (x_bot + ix + 1, y_top + i) with alpha = base_a * frac / 255
    ldr w2, [x28, #16]
    ldr w14, [x28]
    mul w2, w14, w2
    lsr w2, w2, #8
    cbz w2, fb_draw_slant_line.sl_next
    lsl w2, w2, #24
    mov w5, w20
    and w5, w5, #0xffffff
    orr w5, w5, w2
    mov x0, x19
    mov w1, w21
    ldr w15, [x28, #12]
    add w1, w1, w15
    add w1, w1, #1
    mov w2, w22
    ldr w15, [x28, #8]
    add w2, w2, w15
    mov w3, #1
    mov w4, #1
    call fb_fill_rect

fb_draw_slant_line.sl_next:
    ldr w14, [x28, #8]
    add w14, w14, #1
    str w14, [x28, #8]
    b fb_draw_slant_line.sl_loop

fb_draw_slant_line.sl_done:
    add x28, x28, #24
    ldp x20, x24, [x28], #16
    ldp x23, x22, [x28], #16
    ldp x21, x19, [x28], #16
fb_draw_slant_line.sl_ret:
    return
