// Translated from src/render/webgl.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/webgl.asm - Pure x86-64 SSE2 Software 3D Triangle Rasterizer + Z-Buffer
// Zero C, zero libc, zero OpenGL/Mesa. Renders directly into HTML5 <canvas> BGRA buffers.
// Features: 4x4 MVP clip/viewport transform, backface culling, Blinn-Phong + rim Gouraud
// shading, SSE2 edge-function barycentric rasterizer with 32-bit float Z-buffer,
// depth-tested Bresenham wireframe mode, and built-in 3D Torus / Icosahedron presets.

// Per-canvas WebGL context state (128 bytes, 16-byte aligned)

// Preset mesh constants

.section .rodata, "a", %progbits
.balign 16
.balign 16
f_one_ps:
    .word 0x3f800000, 0x3f800000, 0x3f800000, 0x3f800000
f_zero_ps:
    .word 0x0, 0x0, 0x0, 0x0
f_255_ps:
    .word 0x437f0000, 0x437f0000, 0x437f0000, 0x437f0000
f_zfar_ps:
    .word 0x4e6e6b28, 0x4e6e6b28, 0x4e6e6b28, 0x4e6e6b28
f_abs_mask:
    .word 0x7fffffff, 0x7fffffff, 0x7fffffff, 0x7fffffff

.balign 4
f_zero:
    .word 0x0
f_half:
    .word 0x3f000000
f_one:
    .word 0x3f800000
f_two:
    .word 0x40000000
f_neg_one:
    .word 0xbf800000
f_eps_w:
    .word 0x3d4ccccd
f_eps_area:
    .word 0x3c23d70a
f_eps_wire:
    .word 0x38d1b717
f_wire_bias:
    .word 0x3b03126f
f_255:
    .word 0x437f0000
f_amb_base:
    .word 0x3e6147ae
f_amb_hemi:
    .word 0x3df5c28f
f_diff_k:
    .word 0x3f47ae14
f_spec_r:
    .word 0x3f051eb8
f_spec_g:
    .word 0x3f0ccccd
f_spec_b:
    .word 0x3f1eb852
f_rim_r:
    .word 0x3e6147ae
f_rim_g:
    .word 0x3ed70a3d
f_rim_b:
    .word 0x3f266666
f_rim_k:
    .word 0x3e8f5c29
f_def_lx:
    .word 0x3ee4f92e
f_def_ly:
    .word 0x3f372dbf
f_def_lz:
    .word 0x3f09624f
f_two_pi:
    .word 0x40c90fdb
f_torus_R:
    .word 0x3f970a3d
f_torus_r:
    .word 0x3ee147ae
f_c_128:
    .word 0x43000000
f_c_110:
    .word 0x42dc0000
f_c_135:
    .word 0x43070000
f_c_100:
    .word 0x42c80000
f_c_185:
    .word 0x43390000
f_c_70:
    .word 0x428c0000
f_ph_g:
    .word 0x40060a92
f_ph_b:
    .word 0x40860a92
f_fov_f:
    .word 0x40033333
f_near:
    .word 0x3e4ccccd
f_far:
    .word 0x42480000
f_cam_tz:
    .word 0xc0880000
f_ico_scale:
    .word 0x3f051eb8
f_ico_rad:
    .word 0x3fa3d70a
f_orb_rx:
    .word 0x3fc28f5c
f_orb_ry:
    .word 0x3f0a3d71
f_orb_rz:
    .word 0x3f970a3d
f_orb_fx:
    .word 0x3fb33333
f_orb_fy:
    .word 0x40066666
f_ico_self_k:
    .word 0x3fe66666

// Icosahedron base 12 vertices (unit-ish golden ratio coordinates)
.balign 4
ico_raw_verts:
    .word 0xbf800000, 0x3fcf1bbd, 0x0
    .word 0x3f800000, 0x3fcf1bbd, 0x0
    .word 0xbf800000, 0xbfcf1bbd, 0x0
    .word 0x3f800000, 0xbfcf1bbd, 0x0
    .word 0x0, 0xbf800000, 0x3fcf1bbd
    .word 0x0, 0x3f800000, 0x3fcf1bbd
    .word 0x0, 0xbf800000, 0xbfcf1bbd
    .word 0x0, 0x3f800000, 0xbfcf1bbd
    .word 0x3fcf1bbd, 0x0, 0xbf800000
    .word 0x3fcf1bbd, 0x0, 0x3f800000
    .word 0xbfcf1bbd, 0x0, 0xbf800000
    .word 0xbfcf1bbd, 0x0, 0x3f800000

// Icosahedron 20 triangular face vertex indices (3 bytes per face)
ico_faces:
    .byte 0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11
    .byte 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8
    .byte 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9
    .byte 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1

// Vibrant faceted jewel palette (0xAARRGGBB) for the 20 icosahedron faces
.balign 4
ico_face_cols:
    .word 0xfff59e0b, 0xff38bdf8, 0xffa855f7, 0xff10b981, 0xfff43f5e
    .word 0xff22d3ee, 0xfffb923c, 0xff818cf8, 0xff34d399, 0xffe879f9
    .word 0xfffbbf24, 0xff06b6d4, 0xffc084fc, 0xff2dd4bf, 0xfffb7185
    .word 0xff60a5fa, 0xfff97316, 0xff6366f1, 0xff4ade80, 0xffec4899

.section .bss, "aw", %nobits
.balign 16
.balign 16
g_gl_ctxs:
    .skip 1024

// Lazily generated preset meshes (zero ELF disk footprint)
g_presets_ready:
    .skip 4
.balign 16
g_torus_verts:
    .skip 32256    // 896 * 3 * 3 floats
g_torus_norms:
    .skip 32256
g_torus_cols:
    .skip 10752    // 896 * 3 u32 BGRA
g_ico_verts:
    .skip 720    // 20 * 3 * 3 floats
g_ico_norms:
    .skip 720
g_ico_cols:
    .skip 240
// Scratch rotated normals buffer (max(TORUS_TRIS, ICO_TRIS) * 9 floats)
g_xform_norms:
    .skip 32256

.section .text, "ax", %progbits
.balign 16

.global webgl_init_canvas
.global webgl_clear
.global webgl_set_mvp
.global webgl_set_light
.global webgl_set_wireframe
.global webgl_draw_triangles
.global webgl_draw_preset
.global webgl_reset

// ----------------------------------------------------------------------------
// Internal: _gl_get_ctx(edi=canvas_idx) -> rax = GLCtx* or 0 if out of range
// Preserves all registers except rax, r10.
// ----------------------------------------------------------------------------
_gl_get_ctx:
    cmp w0, #8    // cmp edi, MAX_CANVASES
    b.hs _gl_get_ctx.bad
    mov w8, w0
    lsl x8, x8, #7    // * GL_SIZE (128)
    adrp x9, g_gl_ctxs
    add x9, x9, :lo12:g_gl_ctxs
    add x8, x8, x9
    return
_gl_get_ctx.bad:
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// Internal: _gl_sincos(xmm0=angle_f32) -> xmm0=sin, xmm1=cos
// Uses x87 fsincos for full precision with tiny code size.
// ----------------------------------------------------------------------------
_gl_sincos:
    sub x28, x28, #16
    str s0, [x28]
    ldr s16, [x28]
    fcvt d20, s16
    fmov d16, d20    // st0=cos, st1=sin
    bl __sincos
    fmov d20, d16
    fmov d21, d17
    fcvt s16, d21
    str s16, [x28, #4]
    fcvt s16, d20
    str s16, [x28]
    ldr s0, [x28]    // sin
    ldr s1, [x28, #4]    // cos
    add x28, x28, #16
    return

// ----------------------------------------------------------------------------
// Internal: _gl_set_identity(rdi=mat16_ptr)
// ----------------------------------------------------------------------------
_gl_set_identity:
    movi v0.2d, #0
    str q0, [x0]
    str q0, [x0, #16]
    str q0, [x0, #32]
    str q0, [x0, #48]
    mov w8, #0x3f800000    // 1.0f
    str w8, [x0]
    str w8, [x0, #20]
    str w8, [x0, #40]
    str w8, [x0, #60]
    return

// ----------------------------------------------------------------------------
// Internal: _gl_ensure_zbuf(rdi=GLCtx*, esi=w, edx=h) -> rax = 0 ok, -1 err
// Ensures z-buffer has at least w*h float32 entries.
// ----------------------------------------------------------------------------
_gl_ensure_zbuf:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    mov x19, x0
    mov w21, w1
    mov w22, w2

    cmp w21, #1
    b.lt _gl_ensure_zbuf.fail
    cmp w22, #1
    b.lt _gl_ensure_zbuf.fail

    mov w8, w21
    mul x8, x22, x8
    lsl x8, x8, #2    // needed bytes = w * h * 4
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000    // page-aligned

    // cmp qword [rbx + GL_ZBUF_PTR], 0
    ldr x14, [x19]
    cbz x14, _gl_ensure_zbuf.alloc
    ldr x15, [x19, #8]    // cmp rax, [rbx + GL_ZBUF_ALLOC]
    cmp x8, x15
    b.ls _gl_ensure_zbuf.ok_dims

// Free smaller z-buffer and reallocate
    str x8, [x28, #-8]!
    ldr x0, [x19]    // mov rdi, [rbx + GL_ZBUF_PTR]
    ldr x1, [x19, #8]    // mov rsi, [rbx + GL_ZBUF_ALLOC]
    call mem_free_pages
    ldr x8, [x28], #8
    str xzr, [x19]    // mov qword [rbx + GL_ZBUF_PTR], 0
    str xzr, [x19, #8]    // mov qword [rbx + GL_ZBUF_ALLOC], 0

_gl_ensure_zbuf.alloc:
    str x8, [x28, #-8]!
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8
    cbz x8, _gl_ensure_zbuf.fail
    str x8, [x19]    // mov [rbx + GL_ZBUF_PTR], rax
    str x3, [x19, #8]    // mov [rbx + GL_ZBUF_ALLOC], rcx

_gl_ensure_zbuf.ok_dims:
    str w21, [x19, #16]    // mov [rbx + GL_WIDTH], r12d
    str w22, [x19, #20]    // mov [rbx + GL_HEIGHT], r13d
    // cmp dword [rbx + GL_INITED], 0
    ldr w14, [x19, #28]
    cbnz w14, _gl_ensure_zbuf.done
// Set default identity MVP & key light
    add x0, x19, #48    // lea rdi, [rbx + GL_MVP]
    call _gl_set_identity
    adrp x16, f_def_lx
    ldr w8, [x16, :lo12:f_def_lx]
    str w8, [x19, #32]    // mov [rbx + GL_LIGHT + 0], eax
    adrp x16, f_def_ly
    ldr w8, [x16, :lo12:f_def_ly]
    str w8, [x19, #36]    // mov [rbx + GL_LIGHT + 4], eax
    adrp x16, f_def_lz
    ldr w8, [x16, :lo12:f_def_lz]
    str w8, [x19, #40]    // mov [rbx + GL_LIGHT + 8], eax
    str wzr, [x19, #44]    // mov dword [rbx + GL_LIGHT + 12], 0
    str wzr, [x19, #24]    // mov dword [rbx + GL_WIREFRAME], 0
    mov w14, #1    // mov dword [rbx + GL_INITED], 1
    str w14, [x19, #28]
_gl_ensure_zbuf.done:
    mov w8, #0
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return
_gl_ensure_zbuf.fail:
    mov x8, #-1
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// webgl_init_canvas(edi=canvas_idx, esi=w, edx=h) -> rax = 0 ok, -1 err
// ============================================================================
webgl_init_canvas:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #24    // 16-byte aligned; [rsp]=px, [rsp+8]=cw, [rsp+12]=ch

    mov w21, w1
    mov w22, w2
    call _gl_get_ctx
    cbz x8, webgl_init_canvas.fail
    mov x19, x8

// If w/h omitted, query canvas_get_info
    cmp w21, #0
    b.le webgl_init_canvas.query_cv
    cmp w22, #0
    b.gt webgl_init_canvas.have_dims
webgl_init_canvas.query_cv:
    str xzr, [x28]
    str wzr, [x28, #8]
    str wzr, [x28, #12]
    mov x1, x28
    add x2, x28, #8
    add x3, x28, #12
    call canvas_get_info
    cbz w8, webgl_init_canvas.fail
    ldr w21, [x28, #8]
    ldr w22, [x28, #12]

webgl_init_canvas.have_dims:
    mov x0, x19
    mov w1, w21
    mov w2, w22
    call _gl_ensure_zbuf
    cmp x8, #0
    b.mi webgl_init_canvas.fail
    mov w8, #0
    b webgl_init_canvas.out
webgl_init_canvas.fail:
    mov x8, #-1
webgl_init_canvas.out:
    add x28, x28, #24
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// webgl_reset() - Frees all Z-buffers and resets WebGL context table.
// ============================================================================
webgl_reset:
    stp x21, x19, [x28, #-16]!
    sub x28, x28, #8
    adrp x19, g_gl_ctxs
    add x19, x19, :lo12:g_gl_ctxs
    mov w21, #0
webgl_reset.lp:
    cmp w21, #8    // cmp r12d, MAX_CANVASES
    b.hs webgl_reset.zero
    ldr x0, [x19]    // mov rdi, [rbx + GL_ZBUF_PTR]
    cbz x0, webgl_reset.next
    ldr x1, [x19, #8]    // mov rsi, [rbx + GL_ZBUF_ALLOC]
    call mem_free_pages
webgl_reset.next:
    add x19, x19, #128    // add rbx, GL_SIZE
    add w21, w21, #1
    b webgl_reset.lp
webgl_reset.zero:
    adrp x0, g_gl_ctxs
    add x0, x0, :lo12:g_gl_ctxs
    mov w1, #1024    // mov esi, MAX_CANVASES * GL_SIZE
    call mem_zero
    add x28, x28, #8
    ldp x21, x19, [x28], #16
    return

// ============================================================================
// webgl_clear(edi=canvas_idx, esi=bgra_color)
// Clears canvas pixels to bgra_color and Z-buffer to +1e9f via SSE2.
// ============================================================================
webgl_clear:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #24    // [rsp]=pixels, [rsp+8]=cw, [rsp+12]=ch

    mov w21, w0    // canvas_idx
    mov w22, w1    // bgra_color

    call _gl_get_ctx
    cbz x8, webgl_clear.done
    mov x19, x8

    mov w0, w21
    mov x1, x28
    add x2, x28, #8
    add x3, x28, #12
    call canvas_get_info
    cbz w8, webgl_clear.done

    mov x0, x19
    ldr w1, [x28, #8]
    ldr w2, [x28, #12]
    call _gl_ensure_zbuf
    cmp x8, #0
    b.mi webgl_clear.done

// total_px = cw * ch
    ldr w8, [x28, #8]
    ldr w14, [x28, #12]
    mul w8, w14, w8
    mov w3, w8    // total_px
    cmp w3, #0
    b.le webgl_clear.done

// SSE2 fill BGRA pixels (4 pixels / 16 bytes per iter)
    ldr x0, [x28]
    fmov s0, w22
    dup v0.4s, v0.s[0]
    mov w2, w3
    lsr w2, w2, #2
    cbz w2, webgl_clear.px_tail
webgl_clear.px_vec:
    str q0, [x0]
    add x0, x0, #16
    subs w2, w2, #1
    b.ne webgl_clear.px_vec
webgl_clear.px_tail:
    mov w2, w3
    ands w2, w2, #0x3
    b.eq webgl_clear.clear_z
webgl_clear.px_sc:
    str w22, [x0]
    add x0, x0, #4
    subs w2, w2, #1
    b.ne webgl_clear.px_sc

webgl_clear.clear_z:
// SSE2 fill Z-buffer with +1e9f (4 floats / 16 bytes per iter)
    ldr x0, [x19]    // mov rdi, [rbx + GL_ZBUF_PTR]
    adrp x16, f_zfar_ps
    ldr q1, [x16, :lo12:f_zfar_ps]
    mov w2, w3
    lsr w2, w2, #2
    cbz w2, webgl_clear.z_tail
webgl_clear.z_vec:
    str q1, [x0]
    add x0, x0, #16
    subs w2, w2, #1
    b.ne webgl_clear.z_vec
webgl_clear.z_tail:
    mov w2, w3
    ands w2, w2, #0x3
    b.eq webgl_clear.done
webgl_clear.z_sc:
    str s1, [x0]
    add x0, x0, #4
    subs w2, w2, #1
    b.ne webgl_clear.z_sc

webgl_clear.done:
    add x28, x28, #24
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ============================================================================
// webgl_set_mvp(edi=canvas_idx, rsi=mat16_f32_ptr)
// ============================================================================
webgl_set_mvp:
    cbz x1, webgl_set_mvp.done
    call _gl_get_ctx
    cbz x8, webgl_set_mvp.done
    ldr q0, [x1]
    ldr q1, [x1, #16]
    ldr q2, [x1, #32]
    ldr q3, [x1, #48]
    str q0, [x8, #48]    // movups [rax + GL_MVP], xmm0
    str q1, [x8, #64]    // movups [rax + GL_MVP + 16], xmm1
    str q2, [x8, #80]    // movups [rax + GL_MVP + 32], xmm2
    str q3, [x8, #96]    // movups [rax + GL_MVP + 48], xmm3
webgl_set_mvp.done:
    return

// ============================================================================
// webgl_set_light(edi=canvas_idx, rsi=dir3_f32_ptr)
// Normalizes direction vector and stores into GL_LIGHT.
// ============================================================================
webgl_set_light:
    cbz x1, webgl_set_light.done
    call _gl_get_ctx
    cbz x8, webgl_set_light.done
    ldr s0, [x1]
    ldr s1, [x1, #4]
    ldr s2, [x1, #8]
    mov v3.s[0], v0.s[0]
    fmul s3, s3, s3
    mov v4.s[0], v1.s[0]
    fmul s4, s4, s4
    fadd s3, s3, s4
    mov v4.s[0], v2.s[0]
    fmul s4, s4, s4
    fadd s3, s3, s4
    fsqrt s3, s3
    adrp x16, f_eps_wire
    ldr s16, [x16, :lo12:f_eps_wire]
    fcmp s3, s16
    b.le webgl_set_light.done
    adrp x16, f_one
    ldr s4, [x16, :lo12:f_one]
    fdiv s4, s4, s3
    fmul s0, s0, s4
    fmul s1, s1, s4
    fmul s2, s2, s4
    str s0, [x8, #32]    // movss [rax + GL_LIGHT], xmm0
    str s1, [x8, #36]    // movss [rax + GL_LIGHT + 4], xmm1
    str s2, [x8, #40]    // movss [rax + GL_LIGHT + 8], xmm2
    str wzr, [x8, #44]    // mov dword [rax + GL_LIGHT + 12], 0
webgl_set_light.done:
    return

// ============================================================================
// webgl_set_wireframe(edi=canvas_idx, esi=flag)
// ============================================================================
webgl_set_wireframe:
    call _gl_get_ctx
    cbz x8, webgl_set_wireframe.done
    str w1, [x8, #24]    // mov [rax + GL_WIREFRAME], esi
webgl_set_wireframe.done:
    return

// ----------------------------------------------------------------------------
// Internal: _gl_draw_line_z(rdi=pixels, rsi=zbuf, edx=w, ecx=h,
//   r8d=x0, r9d=y0, [rsp+8]=x1, [rsp+16]=y1, [rsp+24]=color_u32,
//   xmm0=z0_f32, xmm1=z1_f32)
// Depth-tested Bresenham line drawer for crisp 3D wireframe rendering.
// ----------------------------------------------------------------------------
_gl_draw_line_z:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #40    // [rsp+0]=pixels, [rsp+8]=zbuf, [rsp+16]=w, [rsp+20]=h, [rsp+24]=col

    str x0, [x28]
    str x1, [x28, #8]
    str w2, [x28, #16]
    str w3, [x28, #20]
    ldr w8, [x20, #32]    // color_u32
    str w8, [x28, #24]

    mov w9, w4    // x0
    mov w10, w5    // y0
    ldr w21, [x20, #16]    // x1
    ldr w22, [x20, #24]    // y1

// dx = |x1 - x0|, sx = (x0 < x1) ? 1 : -1
    mov w8, w21
    subs w8, w8, w9
    mov w23, #1
    b.ge _gl_draw_line_z.dx_pos
    neg w8, w8
    mov w23, #-1
_gl_draw_line_z.dx_pos:
    mov w19, w8    // ebx = dx

// dy = |y1 - y0|, sy = (y0 < y1) ? 1 : -1
    mov w8, w22
    subs w8, w8, w10
    mov w24, #1
    b.ge _gl_draw_line_z.dy_pos
    neg w8, w8
    mov w24, #-1
_gl_draw_line_z.dy_pos:
    mov w3, w8    // ecx = dy

// steps = max(dx, dy)
    mov w8, w19
    cmp w8, w3
    b.ge _gl_draw_line_z.steps_ok
    mov w8, w3
_gl_draw_line_z.steps_ok:
    cmp w8, #2048    // guard against extreme offscreen segments
    b.gt _gl_draw_line_z.done
// z_step = (z1 - z0) / max(1, steps)
    fsub s1, s1, s0
    mov w2, w8
    cbnz w2, _gl_draw_line_z.div_steps
    mov w2, #1
_gl_draw_line_z.div_steps:
    scvtf s2, w2
    fdiv s1, s1, s2    // xmm1 = dz_step
    adrp x16, f_wire_bias    // slight front bias for crisp edges
    ldr s16, [x16, :lo12:f_wire_bias]
    fsub s0, s0, s16

// err = dx - dy
    mov w0, w19
    sub w0, w0, w3    // edi = err
    mov w1, w8
    add w1, w1, #1    // esi = remaining pixels (steps + 1)

_gl_draw_line_z.loop:
// Bounds check (0 <= x < w && 0 <= y < h)
    cmp w9, #0
    b.lt _gl_draw_line_z.step
    ldr w15, [x28, #16]
    cmp w9, w15
    b.ge _gl_draw_line_z.step
    cmp w10, #0
    b.lt _gl_draw_line_z.step
    ldr w15, [x28, #20]
    cmp w10, w15
    b.ge _gl_draw_line_z.step

// idx = y * w + x
    mov w8, w10
    ldr w14, [x28, #16]
    mul w8, w14, w8
    add w8, w8, w9
    sxtw x8, w8
    ldr x4, [x28, #8]    // zbuf
    ldr s16, [x4, x8, lsl #2]
    fcmp s0, s16
    b.ge _gl_draw_line_z.step
    str s0, [x4, x8, lsl #2]
    ldr x5, [x28]    // pixels
    ldr w2, [x28, #24]
    str w2, [x5, x8, lsl #2]

_gl_draw_line_z.step:
    subs w1, w1, #1
    b.eq _gl_draw_line_z.done
    fadd s0, s0, s1    // z += dz_step
// e2 = 2 * err
    lsl w8, w0, #1
// if e2 > -dy: err -= dy; x += sx
    mov w2, w3
    neg w2, w2
    cmp w8, w2
    b.le _gl_draw_line_z.chk_y
    sub w0, w0, w3
    add w9, w9, w23
_gl_draw_line_z.chk_y:
// if e2 < dx: err += dx; y += sy
    cmp w8, w19
    b.ge _gl_draw_line_z.loop
    add w0, w0, w19
    add w10, w10, w24
    b _gl_draw_line_z.loop

_gl_draw_line_z.done:
    add x28, x28, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// webgl_draw_triangles(edi=canvas_idx, rsi=verts_f32, rdx=norms_f32,
//                      rcx=cols_u32, r8d=tri_count) -> eax = drawn_tris
// ============================================================================
// Stack frame layout (rbp-relative, callee-saved at rbp-8..rbp-40):
//   [rbp - 48]  = GLCtx*
//   [rbp - 56]  = pixels*
//   [rbp - 64]  = zbuf*
//   [rbp - 72]  = verts_f32*
//   [rbp - 80]  = norms_f32*
//   [rbp - 88]  = cols_u32*
//   [rbp - 92]  = tri_count
//   [rbp - 96]  = drawn_tris
//   [rbp - 100] = width (i32)
//   [rbp - 104] = height (i32)
//   [rbp - 108] = width_f32 * 0.5
//   [rbp - 112] = height_f32 * 0.5
//   [rbp - 116] = half_x (f32)
//   [rbp - 120] = half_y (f32)
//   [rbp - 124] = wireframe
//   [rbp - 128] = cur_tri_idx
//   [rbp - 144] = H_vec (float32[4]: half-vector normalize(L + (0,0,1)))
//   ; Per-triangle projected vertices (3 verts):
//   [rbp - 160] = sx[0..2] (12 bytes) + pad
//   [rbp - 176] = sy[0..2] (12 bytes) + pad
//   [rbp - 192] = sz[0..2] (12 bytes) + pad
//   ; Per-triangle lit vertex attributes [z, B, G, R] x 3 (48 bytes, 16-byte aligned):
//   [rbp - 208] = attr2 [z2, B2, G2, R2]
//   [rbp - 224] = attr1 [z1, B1, G1, R1]
//   [rbp - 240] = attr0 [z0, B0, G0, R0]
//   ; Rasterizer increments (16-byte aligned):
//   [rbp - 256] = dw_dx [dx0, dx1, dx2, 0]
//   [rbp - 272] = dw_dy [dy0, dy1, dy2, 0]
//   [rbp - 288] = dattr_dx [dz_dx, dB_dx, dG_dx, dR_dx]
//   [rbp - 304] = dattr_dy [dz_dy, dB_dy, dG_dy, dR_dy]
//   [rbp - 320] = w_row [w0, w1, w2, 0]
//   [rbp - 336] = attr_row [z, B, G, R]
//   [rbp - 352] = flat_normal (float32[4], used if norms_f32 == NULL)
//   [rbp - 360] = min_x (i32), max_x (i32)
//   [rbp - 368] = min_y (i32), max_y (i32)
webgl_draw_triangles:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #344    // total below rbp = 384 (16-byte aligned!)

    cbz x1, webgl_draw_triangles.ret_zero
    cmp w4, #0
    b.le webgl_draw_triangles.ret_zero

    str x1, [x20, #-72]    // verts_f32
    str x2, [x20, #-80]    // norms_f32
    str x3, [x20, #-88]    // cols_u32
    str w4, [x20, #-92]    // tri_count
    str wzr, [x20, #-96]    // drawn_tris = 0

    mov w21, w0    // canvas_idx
    call _gl_get_ctx
    cbz x8, webgl_draw_triangles.ret_zero
    str x8, [x20, #-48]
    mov x19, x8

// Query live canvas pixel buffer
    mov w0, w21
    sub x1, x20, #56    // &pixels
    sub x2, x20, #100    // &width
    sub x3, x20, #104    // &height
    call canvas_get_info
    cbz w8, webgl_draw_triangles.ret_zero
    ldr x14, [x20, #-56]
    cbz x14, webgl_draw_triangles.ret_zero

    mov x0, x19
    ldr w1, [x20, #-100]
    ldr w2, [x20, #-104]
    call _gl_ensure_zbuf
    cmp x8, #0
    b.mi webgl_draw_triangles.ret_zero

    ldr x8, [x19]    // mov rax, [rbx + GL_ZBUF_PTR]
    str x8, [x20, #-64]
    ldr w8, [x19, #24]    // mov eax, [rbx + GL_WIREFRAME]
    str w8, [x20, #-124]

// Precompute half_w, half_h (f32)
    ldr w14, [x20, #-100]
    scvtf s17, w14
    mov v0.s[0], v17.s[0]
    adrp x16, f_half
    ldr s16, [x16, :lo12:f_half]
    fmul s17, s0, s16
    mov v0.s[0], v17.s[0]
    str s0, [x20, #-108]
    ldr w14, [x20, #-104]
    scvtf s17, w14
    mov v0.s[0], v17.s[0]
    adrp x16, f_half
    ldr s16, [x16, :lo12:f_half]
    fmul s17, s0, s16
    mov v0.s[0], v17.s[0]
    str s0, [x20, #-112]

// Precompute Blinn-Phong half-vector H = normalize(L + (0, 0, 1))
    ldr s0, [x19, #32]    // movss xmm0, [rbx + GL_LIGHT + 0]
    ldr s1, [x19, #36]    // movss xmm1, [rbx + GL_LIGHT + 4]
    ldr s2, [x19, #40]    // movss xmm2, [rbx + GL_LIGHT + 8]
    adrp x16, f_one
    ldr s16, [x16, :lo12:f_one]
    fadd s17, s2, s16
    mov v2.s[0], v17.s[0]
    mov v3.s[0], v0.s[0]
    fmul s17, s3, s3
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v1.s[0]
    fmul s17, s4, s4
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v2.s[0]
    fmul s17, s4, s4
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    fsqrt s17, s3
    mov v3.s[0], v17.s[0]
    adrp x16, f_one
    ldr s4, [x16, :lo12:f_one]
    fdiv s17, s4, s3
    mov v4.s[0], v17.s[0]
    fmul s17, s0, s4
    mov v0.s[0], v17.s[0]
    fmul s17, s1, s4
    mov v1.s[0], v17.s[0]
    fmul s17, s2, s4
    mov v2.s[0], v17.s[0]
    str s0, [x20, #-144]
    str s1, [x20, #-140]
    str s2, [x20, #-136]
    str wzr, [x20, #-132]

    str wzr, [x20, #-128]    // cur_tri = 0

webgl_draw_triangles.tri_loop:
    ldr w8, [x20, #-128]
    ldr w15, [x20, #-92]
    cmp w8, w15
    b.ge webgl_draw_triangles.all_done

// r12 = verts ptr for this triangle (tri * 36)
    mov w13, #36
    mul w8, w8, w13
    ldr x21, [x20, #-72]
    add x21, x21, x8

// Transform 3 vertices through GL_MVP (row-major 4x4)
    ldr x19, [x20, #-48]
    add x22, x19, #48    // lea r13, [rbx + GL_MVP]
    mov w3, #0    // v = 0, 1, 2
webgl_draw_triangles.xform_v:
// Load (x, y, z)
    mov w13, #12
    mul w8, w3, w13
    ldr s0, [x21, x8]    // x
    add x16, x21, x8    // y
    ldr s1, [x16, #4]
    add x16, x21, x8    // z
    ldr s2, [x16, #8]

// cw = M[12]*x + M[13]*y + M[14]*z + M[15]
    ldr s6, [x22, #48]
    fmul s17, s6, s0
    mov v6.s[0], v17.s[0]
    ldr s7, [x22, #52]
    fmul s17, s7, s1
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7
    mov v6.s[0], v17.s[0]
    ldr s7, [x22, #56]
    fmul s17, s7, s2
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7
    mov v6.s[0], v17.s[0]
    ldr s16, [x22, #60]
    fadd s17, s6, s16
    mov v6.s[0], v17.s[0]
    adrp x16, f_eps_w
    ldr s16, [x16, :lo12:f_eps_w]
    fcmp s6, s16
    b.le webgl_draw_triangles.next_tri    // behind near plane -> reject

    adrp x16, f_one
    ldr s7, [x16, :lo12:f_one]
    fdiv s17, s7, s6    // xmm7 = inv_w
    mov v7.s[0], v17.s[0]

// cx = M[0]*x + M[1]*y + M[2]*z + M[3]
    ldr s3, [x22]
    fmul s17, s3, s0
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #4]
    fmul s17, s4, s1
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #8]
    fmul s17, s4, s2
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s16, [x22, #12]
    fadd s17, s3, s16
    mov v3.s[0], v17.s[0]
    fmul s17, s3, s7    // ndc_x
    mov v3.s[0], v17.s[0]
    adrp x16, f_one
    ldr s16, [x16, :lo12:f_one]
    fadd s17, s3, s16
    mov v3.s[0], v17.s[0]
    ldr s16, [x20, #-108]    // sx = (ndc_x + 1) * half_w
    fmul s17, s3, s16
    mov v3.s[0], v17.s[0]
    add x16, x20, x3, lsl #2
    str s3, [x16, #-160]

// cy = M[4]*x + M[5]*y + M[6]*z + M[7]
    ldr s3, [x22, #16]
    fmul s17, s3, s0
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #20]
    fmul s17, s4, s1
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #24]
    fmul s17, s4, s2
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s16, [x22, #28]
    fadd s17, s3, s16
    mov v3.s[0], v17.s[0]
    fmul s17, s3, s7    // ndc_y
    mov v3.s[0], v17.s[0]
    adrp x16, f_one
    ldr s4, [x16, :lo12:f_one]
    fsub s17, s4, s3    // 1 - ndc_y
    mov v4.s[0], v17.s[0]
    ldr s16, [x20, #-112]    // sy = (1 - ndc_y) * half_h
    fmul s17, s4, s16
    mov v4.s[0], v17.s[0]
    add x16, x20, x3, lsl #2
    str s4, [x16, #-176]

// cz = M[8]*x + M[9]*y + M[10]*z + M[11]
    ldr s3, [x22, #32]
    fmul s17, s3, s0
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #36]
    fmul s17, s4, s1
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s4, [x22, #40]
    fmul s17, s4, s2
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    ldr s16, [x22, #44]
    fadd s17, s3, s16
    mov v3.s[0], v17.s[0]
    fmul s17, s3, s7    // sz = ndc_z
    mov v3.s[0], v17.s[0]
    add x16, x20, x3, lsl #2
    str s3, [x16, #-192]

    add w3, w3, #1
    cmp w3, #3
    b.lo webgl_draw_triangles.xform_v

// Compute signed 2x screen area for front-facing CCW in Y-down screen space:
// area = (y1 - y0)*(x2 - x0) + (x0 - x1)*(y2 - y0)
    ldr s0, [x20, #-160]    // x0
    ldr s1, [x20, #-156]    // x1
    ldr s2, [x20, #-152]    // x2
    ldr s3, [x20, #-176]    // y0
    ldr s4, [x20, #-172]    // y1
    ldr s5, [x20, #-168]    // y2

    mov v6.s[0], v4.s[0]
    fsub s17, s6, s3    // y1 - y0
    mov v6.s[0], v17.s[0]
    mov v7.s[0], v2.s[0]
    fsub s17, s7, s0    // x2 - x0
    mov v7.s[0], v17.s[0]
    fmul s17, s6, s7
    mov v6.s[0], v17.s[0]

    mov v7.s[0], v0.s[0]
    fsub s17, s7, s1    // x0 - x1
    mov v7.s[0], v17.s[0]
    mov v8.s[0], v5.s[0]
    fsub s17, s8, s3    // y2 - y0
    mov v8.s[0], v17.s[0]
    fmul s17, s7, s8
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7    // xmm6 = area
    mov v6.s[0], v17.s[0]

    ldr w14, [x20, #-124]
    cbnz w14, webgl_draw_triangles.wireframe_path

// Solid backface culling: skip if area <= 0.01f
    adrp x16, f_eps_area
    ldr s16, [x16, :lo12:f_eps_area]
    fcmp s6, s16
    b.le webgl_draw_triangles.next_tri

// Compute flat normal fallback if norms_f32 == NULL
    ldr x14, [x20, #-80]
    cbnz x14, webgl_draw_triangles.shade_verts
// e1 = v1 - v0, e2 = v2 - v0, N = normalize(e1 x e2)
    ldr s8, [x21, #12]
    ldr s16, [x21]    // e1x
    fsub s17, s8, s16
    mov v8.s[0], v17.s[0]
    ldr s9, [x21, #16]
    ldr s16, [x21, #4]    // e1y
    fsub s17, s9, s16
    mov v9.s[0], v17.s[0]
    ldr s10, [x21, #20]
    ldr s16, [x21, #8]    // e1z
    fsub s17, s10, s16
    mov v10.s[0], v17.s[0]
    ldr s11, [x21, #24]
    ldr s16, [x21]    // e2x
    fsub s17, s11, s16
    mov v11.s[0], v17.s[0]
    ldr s12, [x21, #28]
    ldr s16, [x21, #4]    // e2y
    fsub s17, s12, s16
    mov v12.s[0], v17.s[0]
    ldr s13, [x21, #32]
    ldr s16, [x21, #8]    // e2z
    fsub s17, s13, s16
    mov v13.s[0], v17.s[0]
// nx = e1y*e2z - e1z*e2y
    mov v0.s[0], v9.s[0]
    fmul s17, s0, s13
    mov v0.s[0], v17.s[0]
    mov v1.s[0], v10.s[0]
    fmul s17, s1, s12
    mov v1.s[0], v17.s[0]
    fsub s17, s0, s1
    mov v0.s[0], v17.s[0]
// ny = e1z*e2x - e1x*e2z
    mov v1.s[0], v10.s[0]
    fmul s17, s1, s11
    mov v1.s[0], v17.s[0]
    mov v2.s[0], v8.s[0]
    fmul s17, s2, s13
    mov v2.s[0], v17.s[0]
    fsub s17, s1, s2
    mov v1.s[0], v17.s[0]
// nz = e1x*e2y - e1y*e2x
    mov v2.s[0], v8.s[0]
    fmul s17, s2, s12
    mov v2.s[0], v17.s[0]
    mov v3.s[0], v9.s[0]
    fmul s17, s3, s11
    mov v3.s[0], v17.s[0]
    fsub s17, s2, s3
    mov v2.s[0], v17.s[0]
// normalize
    mov v3.s[0], v0.s[0]
    fmul s17, s3, s3
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v1.s[0]
    fmul s17, s4, s4
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v2.s[0]
    fmul s17, s4, s4
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    fsqrt s17, s3
    mov v3.s[0], v17.s[0]
    adrp x16, f_eps_wire
    ldr s16, [x16, :lo12:f_eps_wire]
    fcmp s3, s16
    b.le webgl_draw_triangles.flat_def
    adrp x16, f_one
    ldr s4, [x16, :lo12:f_one]
    fdiv s17, s4, s3
    mov v4.s[0], v17.s[0]
    fmul s17, s0, s4
    mov v0.s[0], v17.s[0]
    fmul s17, s1, s4
    mov v1.s[0], v17.s[0]
    fmul s17, s2, s4
    mov v2.s[0], v17.s[0]
    b webgl_draw_triangles.flat_store
webgl_draw_triangles.flat_def:
    movi v0.2d, #0
    movi v1.2d, #0
    adrp x16, f_one
    ldr s2, [x16, :lo12:f_one]
webgl_draw_triangles.flat_store:
    sub x16, x20, #352
    str s0, [x16]
    sub x16, x20, #348
    str s1, [x16]
    sub x16, x20, #344
    str s2, [x16]

webgl_draw_triangles.shade_verts:
// Save inv_area = 1.0f / area in xmm15
    adrp x16, f_one
    ldr s15, [x16, :lo12:f_one]
    fdiv s17, s15, s6
    mov v15.s[0], v17.s[0]

// Compute per-vertex Blinn-Phong + rim lit [z, B, G, R] into attr0/attr1/attr2
    ldr x19, [x20, #-48]
    mov w3, #0    // v = 0..2
webgl_draw_triangles.shade_v_lp:
// Fetch vertex normal -> xmm0=nx, xmm1=ny, xmm2=nz
    ldr x22, [x20, #-80]
    cbz x22, webgl_draw_triangles.use_flat_n
    ldr w8, [x20, #-128]
    mov w13, #36
    mul w8, w8, w13
    mov w13, #12
    mul w2, w3, w13
    add w8, w8, w2
    ldr s0, [x22, x8]
    add x16, x22, x8
    ldr s1, [x16, #4]
    add x16, x22, x8
    ldr s2, [x16, #8]
    b webgl_draw_triangles.have_n
webgl_draw_triangles.use_flat_n:
    sub x16, x20, #352
    ldr s0, [x16]
    sub x16, x20, #348
    ldr s1, [x16]
    sub x16, x20, #344
    ldr s2, [x16]
webgl_draw_triangles.have_n:
// diff = max(0, dot(N, L))
    mov v3.s[0], v0.s[0]
    ldr s16, [x19, #32]    // mulss xmm3, [rbx + GL_LIGHT + 0]
    fmul s17, s3, s16
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v1.s[0]
    ldr s16, [x19, #36]    // mulss xmm4, [rbx + GL_LIGHT + 4]
    fmul s17, s4, s16
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v2.s[0]
    ldr s16, [x19, #40]    // mulss xmm4, [rbx + GL_LIGHT + 8]
    fmul s17, s4, s16
    mov v4.s[0], v17.s[0]
    fadd s17, s3, s4
    mov v3.s[0], v17.s[0]
    adrp x16, f_zero    // xmm3 = diff
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s3, s16
    bsl v17.8b, v3.8b, v16.8b
    mov v3.s[0], v17.s[0]

// spec = max(0, dot(N, H))^16
    mov v4.s[0], v0.s[0]
    ldr s16, [x20, #-144]
    fmul s17, s4, s16
    mov v4.s[0], v17.s[0]
    mov v5.s[0], v1.s[0]
    ldr s16, [x20, #-140]
    fmul s17, s5, s16
    mov v5.s[0], v17.s[0]
    fadd s17, s4, s5
    mov v4.s[0], v17.s[0]
    mov v5.s[0], v2.s[0]
    ldr s16, [x20, #-136]
    fmul s17, s5, s16
    mov v5.s[0], v17.s[0]
    fadd s17, s4, s5
    mov v4.s[0], v17.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s4, s16
    bsl v17.8b, v4.8b, v16.8b
    mov v4.s[0], v17.s[0]
    fmul s17, s4, s4    // ^2
    mov v4.s[0], v17.s[0]
    fmul s17, s4, s4    // ^4
    mov v4.s[0], v17.s[0]
    fmul s17, s4, s4    // ^8
    mov v4.s[0], v17.s[0]
    fmul s17, s4, s4    // ^16 -> xmm4 = spec
    mov v4.s[0], v17.s[0]

// amb = 0.22 + 0.12 * max(0, -ny)
    movi v5.2d, #0
    fsub s17, s5, s1    // -ny
    mov v5.s[0], v17.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s5, s16
    bsl v17.8b, v5.8b, v16.8b
    mov v5.s[0], v17.s[0]
    adrp x16, f_amb_hemi
    ldr s16, [x16, :lo12:f_amb_hemi]
    fmul s17, s5, s16
    mov v5.s[0], v17.s[0]
    adrp x16, f_amb_base
    ldr s16, [x16, :lo12:f_amb_base]
    fadd s17, s5, s16
    mov v5.s[0], v17.s[0]
// illum = amb + 0.78 * diff
    adrp x16, f_diff_k
    ldr s16, [x16, :lo12:f_diff_k]
    fmul s17, s3, s16
    mov v3.s[0], v17.s[0]
    fadd s17, s3, s5    // xmm3 = illum
    mov v3.s[0], v17.s[0]

// rim = (1.0 - max(0, nz))^2 * 0.28
    mov v5.s[0], v2.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s5, s16
    bsl v17.8b, v5.8b, v16.8b
    mov v5.s[0], v17.s[0]
    adrp x16, f_one
    ldr s7, [x16, :lo12:f_one]
    fsub s17, s7, s5
    mov v7.s[0], v17.s[0]
    fmul s17, s7, s7
    mov v7.s[0], v17.s[0]
    adrp x16, f_rim_k    // xmm7 = rim
    ldr s16, [x16, :lo12:f_rim_k]
    fmul s17, s7, s16
    mov v7.s[0], v17.s[0]

// Fetch base color (0xAARRGGBB -> B=bits0..7, G=8..15, R=16..23)
    movz w8, #0xbdf8    // default cyan
    movk w8, #0xff38, lsl #16
    ldr x23, [x20, #-88]
    cbz x23, webgl_draw_triangles.have_col
    ldr w2, [x20, #-128]
    add w2, w2, w2, lsl #1    // tri * 3
    add w2, w2, w3
    ldr w8, [x23, x2, lsl #2]
webgl_draw_triangles.have_col:
// B_lit = clamp(B * illum + 255*(spec*0.62 + rim*0.65), 0, 255)
    mov w2, w8
    and w2, w2, #0xff
    scvtf s17, w2
    mov v8.s[0], v17.s[0]
    fmul s17, s8, s3
    mov v8.s[0], v17.s[0]
    mov v9.s[0], v4.s[0]
    adrp x16, f_spec_b
    ldr s16, [x16, :lo12:f_spec_b]
    fmul s17, s9, s16
    mov v9.s[0], v17.s[0]
    mov v10.s[0], v7.s[0]
    adrp x16, f_rim_b
    ldr s16, [x16, :lo12:f_rim_b]
    fmul s17, s10, s16
    mov v10.s[0], v17.s[0]
    fadd s17, s9, s10
    mov v9.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fmul s17, s9, s16
    mov v9.s[0], v17.s[0]
    fadd s17, s8, s9
    mov v8.s[0], v17.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s8, s16
    bsl v17.8b, v8.8b, v16.8b
    mov v8.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fcmgt s17, s16, s8
    bsl v17.8b, v8.8b, v16.8b
    mov v8.s[0], v17.s[0]

// G_lit
    mov w2, w8
    lsr w2, w2, #8
    and w2, w2, #0xff
    scvtf s17, w2
    mov v9.s[0], v17.s[0]
    fmul s17, s9, s3
    mov v9.s[0], v17.s[0]
    mov v10.s[0], v4.s[0]
    adrp x16, f_spec_g
    ldr s16, [x16, :lo12:f_spec_g]
    fmul s17, s10, s16
    mov v10.s[0], v17.s[0]
    mov v11.s[0], v7.s[0]
    adrp x16, f_rim_g
    ldr s16, [x16, :lo12:f_rim_g]
    fmul s17, s11, s16
    mov v11.s[0], v17.s[0]
    fadd s17, s10, s11
    mov v10.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fmul s17, s10, s16
    mov v10.s[0], v17.s[0]
    fadd s17, s9, s10
    mov v9.s[0], v17.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s9, s16
    bsl v17.8b, v9.8b, v16.8b
    mov v9.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fcmgt s17, s16, s9
    bsl v17.8b, v9.8b, v16.8b
    mov v9.s[0], v17.s[0]

// R_lit
    mov w2, w8
    lsr w2, w2, #16
    and w2, w2, #0xff
    scvtf s17, w2
    mov v10.s[0], v17.s[0]
    fmul s17, s10, s3
    mov v10.s[0], v17.s[0]
    mov v11.s[0], v4.s[0]
    adrp x16, f_spec_r
    ldr s16, [x16, :lo12:f_spec_r]
    fmul s17, s11, s16
    mov v11.s[0], v17.s[0]
    mov v12.s[0], v7.s[0]
    adrp x16, f_rim_r
    ldr s16, [x16, :lo12:f_rim_r]
    fmul s17, s12, s16
    mov v12.s[0], v17.s[0]
    fadd s17, s11, s12
    mov v11.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fmul s17, s11, s16
    mov v11.s[0], v17.s[0]
    fadd s17, s10, s11
    mov v10.s[0], v17.s[0]
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmgt s17, s10, s16
    bsl v17.8b, v10.8b, v16.8b
    mov v10.s[0], v17.s[0]
    adrp x16, f_255
    ldr s16, [x16, :lo12:f_255]
    fcmgt s17, s16, s10
    bsl v17.8b, v10.8b, v16.8b
    mov v10.s[0], v17.s[0]

// Store attr[v] = [sz[v], B_lit, G_lit, R_lit] at [rbp - 240 + v*16]
    lsl w3, w3, #4
    sub x23, x20, #240
    add x23, x23, x3
    lsr w3, w3, #4
    add x16, x20, x3, lsl #2
    ldr w8, [x16, #-192]
    str w8, [x23]
    str s8, [x23, #4]
    str s9, [x23, #8]
    str s10, [x23, #12]

    add w3, w3, #1
    cmp w3, #3
    b.lo webgl_draw_triangles.shade_v_lp

// Compute clipped integer bounding box [min_x..max_x] x [min_y..max_y]
    ldr s0, [x20, #-160]    // x0
    ldr s1, [x20, #-156]    // x1
    ldr s2, [x20, #-152]    // x2
    mov v3.s[0], v0.s[0]
    fcmgt s17, s1, s3
    bsl v17.8b, v3.8b, v1.8b
    mov v3.s[0], v17.s[0]
    fcmgt s17, s2, s3    // min_x_f
    bsl v17.8b, v3.8b, v2.8b
    mov v3.s[0], v17.s[0]
    mov v4.s[0], v0.s[0]
    fcmgt s17, s4, s1
    bsl v17.8b, v4.8b, v1.8b
    mov v4.s[0], v17.s[0]
    fcmgt s17, s4, s2    // max_x_f
    bsl v17.8b, v4.8b, v2.8b
    mov v4.s[0], v17.s[0]

    fmov w12, s3
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s3
    tbnz w12, #31, .Lt1
    mov w8, #0x80000000
.Lt1:
    sub w8, w8, #1
    cmp w8, #0
    b.ge webgl_draw_triangles.minx_ok
    mov w8, #0
webgl_draw_triangles.minx_ok:
    sub x16, x20, #360    // min_x
    str w8, [x16]

    fmov w12, s4
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w2, s4
    tbnz w12, #31, .Lt2
    mov w2, #0x80000000
.Lt2:
    add w2, w2, #1
    ldr w3, [x20, #-100]
    sub w3, w3, #1
    cmp w2, w3
    b.le webgl_draw_triangles.maxx_ok
    mov w2, w3
webgl_draw_triangles.maxx_ok:
    cmp w8, w2
    b.gt webgl_draw_triangles.next_tri
    sub x16, x20, #356    // max_x
    str w2, [x16]

    ldr s3, [x20, #-176]    // y0
    ldr s4, [x20, #-172]    // y1
    ldr s5, [x20, #-168]    // y2
    mov v6.s[0], v3.s[0]
    fcmgt s17, s4, s6
    bsl v17.8b, v6.8b, v4.8b
    mov v6.s[0], v17.s[0]
    fcmgt s17, s5, s6    // min_y_f
    bsl v17.8b, v6.8b, v5.8b
    mov v6.s[0], v17.s[0]
    mov v7.s[0], v3.s[0]
    fcmgt s17, s7, s4
    bsl v17.8b, v7.8b, v4.8b
    mov v7.s[0], v17.s[0]
    fcmgt s17, s7, s5    // max_y_f
    bsl v17.8b, v7.8b, v5.8b
    mov v7.s[0], v17.s[0]

    fmov w12, s6
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s6
    tbnz w12, #31, .Lt3
    mov w8, #0x80000000
.Lt3:
    sub w8, w8, #1
    cmp w8, #0
    b.ge webgl_draw_triangles.miny_ok
    mov w8, #0
webgl_draw_triangles.miny_ok:
    sub x16, x20, #368    // min_y
    str w8, [x16]

    fmov w12, s7
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w2, s7
    tbnz w12, #31, .Lt4
    mov w2, #0x80000000
.Lt4:
    add w2, w2, #1
    ldr w3, [x20, #-104]
    sub w3, w3, #1
    cmp w2, w3
    b.le webgl_draw_triangles.maxy_ok
    mov w2, w3
webgl_draw_triangles.maxy_ok:
    cmp w8, w2
    b.gt webgl_draw_triangles.next_tri
    sub x16, x20, #364    // max_y
    str w2, [x16]

// Count this visible front-facing triangle
    ldr w14, [x20, #-96]
    add w14, w14, #1
    str w14, [x20, #-96]

// Normalized edge step vectors (multiplied by inv_area in xmm15):
//   dx0 = (y2 - y1) * inv_area,  dy0 = (x1 - x2) * inv_area
//   dx1 = (y0 - y2) * inv_area,  dy1 = (x2 - x0) * inv_area
//   dx2 = (y1 - y0) * inv_area,  dy2 = (x0 - x1) * inv_area
// (xmm0=x0, xmm1=x1, xmm2=x2, xmm3=y0, xmm4=y1, xmm5=y2)
    mov v6.s[0], v5.s[0]
    fsub s17, s6, s4
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dx0
    mov v6.s[0], v17.s[0]
    str s6, [x20, #-256]

    mov v6.s[0], v3.s[0]
    fsub s17, s6, s5
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dx1
    mov v6.s[0], v17.s[0]
    str s6, [x20, #-252]

    mov v6.s[0], v4.s[0]
    fsub s17, s6, s3
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dx2
    mov v6.s[0], v17.s[0]
    str s6, [x20, #-248]
    str wzr, [x20, #-244]

    mov v6.s[0], v1.s[0]
    fsub s17, s6, s2
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dy0
    mov v6.s[0], v17.s[0]
    sub x16, x20, #272
    str s6, [x16]

    mov v6.s[0], v2.s[0]
    fsub s17, s6, s0
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dy1
    mov v6.s[0], v17.s[0]
    sub x16, x20, #268
    str s6, [x16]

    mov v6.s[0], v0.s[0]
    fsub s17, s6, s1
    mov v6.s[0], v17.s[0]
    fmul s17, s6, s15    // dy2
    mov v6.s[0], v17.s[0]
    sub x16, x20, #264
    str s6, [x16]
    sub x16, x20, #260
    str wzr, [x16]

// Initial pixel center (px0 = min_x + 0.5, py0 = min_y + 0.5)
    sub x16, x20, #360
    ldr w14, [x16]
    scvtf s17, w14
    mov v8.s[0], v17.s[0]
    adrp x16, f_half    // px0
    ldr s16, [x16, :lo12:f_half]
    fadd s17, s8, s16
    mov v8.s[0], v17.s[0]
    sub x16, x20, #368
    ldr w14, [x16]
    scvtf s17, w14
    mov v9.s[0], v17.s[0]
    adrp x16, f_half    // py0
    ldr s16, [x16, :lo12:f_half]
    fadd s17, s9, s16
    mov v9.s[0], v17.s[0]

// w0_row = dx0*(px0 - x1) + dy0*(py0 - y1)
    mov v6.s[0], v8.s[0]
    fsub s17, s6, s1
    mov v6.s[0], v17.s[0]
    ldr s16, [x20, #-256]
    fmul s17, s6, s16
    mov v6.s[0], v17.s[0]
    mov v7.s[0], v9.s[0]
    fsub s17, s7, s4
    mov v7.s[0], v17.s[0]
    sub x16, x20, #272
    ldr s16, [x16]
    fmul s17, s7, s16
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7
    mov v6.s[0], v17.s[0]
    sub x16, x20, #320
    str s6, [x16]

// w1_row = dx1*(px0 - x2) + dy1*(py0 - y2)
    mov v6.s[0], v8.s[0]
    fsub s17, s6, s2
    mov v6.s[0], v17.s[0]
    ldr s16, [x20, #-252]
    fmul s17, s6, s16
    mov v6.s[0], v17.s[0]
    mov v7.s[0], v9.s[0]
    fsub s17, s7, s5
    mov v7.s[0], v17.s[0]
    sub x16, x20, #268
    ldr s16, [x16]
    fmul s17, s7, s16
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7
    mov v6.s[0], v17.s[0]
    sub x16, x20, #316
    str s6, [x16]

// w2_row = dx2*(px0 - x0) + dy2*(py0 - y0)
    mov v6.s[0], v8.s[0]
    fsub s17, s6, s0
    mov v6.s[0], v17.s[0]
    ldr s16, [x20, #-248]
    fmul s17, s6, s16
    mov v6.s[0], v17.s[0]
    mov v7.s[0], v9.s[0]
    fsub s17, s7, s3
    mov v7.s[0], v17.s[0]
    sub x16, x20, #264
    ldr s16, [x16]
    fmul s17, s7, s16
    mov v7.s[0], v17.s[0]
    fadd s17, s6, s7
    mov v6.s[0], v17.s[0]
    sub x16, x20, #312
    str s6, [x16]
    sub x16, x20, #308
    str wzr, [x16]

// Precompute attribute gradients:
//   dattr_dx = dx0*attr0 + dx1*attr1 + dx2*attr2
//   dattr_dy = dy0*attr0 + dy1*attr1 + dy2*attr2
//   attr_row = w0*attr0  + w1*attr1  + w2*attr2
    ldr q10, [x20, #-240]    // attr0
    ldr q11, [x20, #-224]    // attr1
    ldr q12, [x20, #-208]    // attr2

// dattr_dx -> xmm13
    ldr s0, [x20, #-256]
    mov v17.s[0], v0.s[0]
    mov v17.s[1], v0.s[0]
    mov v17.s[2], v0.s[0]
    mov v17.s[3], v0.s[0]
    mov v0.16b, v17.16b
    fmul v0.4s, v0.4s, v10.4s
    ldr s1, [x20, #-252]
    mov v17.s[0], v1.s[0]
    mov v17.s[1], v1.s[0]
    mov v17.s[2], v1.s[0]
    mov v17.s[3], v1.s[0]
    mov v1.16b, v17.16b
    fmul v1.4s, v1.4s, v11.4s
    fadd v0.4s, v0.4s, v1.4s
    ldr s2, [x20, #-248]
    mov v17.s[0], v2.s[0]
    mov v17.s[1], v2.s[0]
    mov v17.s[2], v2.s[0]
    mov v17.s[3], v2.s[0]
    mov v2.16b, v17.16b
    fmul v2.4s, v2.4s, v12.4s
    fadd v0.4s, v0.4s, v2.4s
    sub x16, x20, #288
    str q0, [x16]

// dattr_dy -> xmm14
    sub x16, x20, #272
    ldr s0, [x16]
    mov v17.s[0], v0.s[0]
    mov v17.s[1], v0.s[0]
    mov v17.s[2], v0.s[0]
    mov v17.s[3], v0.s[0]
    mov v0.16b, v17.16b
    fmul v0.4s, v0.4s, v10.4s
    sub x16, x20, #268
    ldr s1, [x16]
    mov v17.s[0], v1.s[0]
    mov v17.s[1], v1.s[0]
    mov v17.s[2], v1.s[0]
    mov v17.s[3], v1.s[0]
    mov v1.16b, v17.16b
    fmul v1.4s, v1.4s, v11.4s
    fadd v0.4s, v0.4s, v1.4s
    sub x16, x20, #264
    ldr s2, [x16]
    mov v17.s[0], v2.s[0]
    mov v17.s[1], v2.s[0]
    mov v17.s[2], v2.s[0]
    mov v17.s[3], v2.s[0]
    mov v2.16b, v17.16b
    fmul v2.4s, v2.4s, v12.4s
    fadd v0.4s, v0.4s, v2.4s
    sub x16, x20, #304
    str q0, [x16]

// attr_row -> [rbp - 336]
    sub x16, x20, #320
    ldr s0, [x16]
    mov v17.s[0], v0.s[0]
    mov v17.s[1], v0.s[0]
    mov v17.s[2], v0.s[0]
    mov v17.s[3], v0.s[0]
    mov v0.16b, v17.16b
    fmul v0.4s, v0.4s, v10.4s
    sub x16, x20, #316
    ldr s1, [x16]
    mov v17.s[0], v1.s[0]
    mov v17.s[1], v1.s[0]
    mov v17.s[2], v1.s[0]
    mov v17.s[3], v1.s[0]
    mov v1.16b, v17.16b
    fmul v1.4s, v1.4s, v11.4s
    fadd v0.4s, v0.4s, v1.4s
    sub x16, x20, #312
    ldr s2, [x16]
    mov v17.s[0], v2.s[0]
    mov v17.s[1], v2.s[0]
    mov v17.s[2], v2.s[0]
    mov v17.s[3], v2.s[0]
    mov v2.16b, v17.16b
    fmul v2.4s, v2.4s, v12.4s
    fadd v0.4s, v0.4s, v2.4s
    sub x16, x20, #336
    str q0, [x16]

// Hot SSE2 Triangle Scanline Loop!
// Register assignments:
//   xmm8  = w_row       xmm9  = attr_row
//   xmm10 = dw_dx       xmm11 = dw_dy
//   xmm12 = dattr_dx    xmm13 = dattr_dy
//   r8    = px_row_ptr  r9    = z_row_ptr
//   r10   = row_stride_bytes (width * 4)
//   r11d  = span_len (max_x - min_x + 1)
//   r14d  = rows_remaining (max_y - min_y + 1)
    sub x16, x20, #320
    ldr q8, [x16]
    sub x16, x20, #336
    ldr q9, [x16]
    ldr q10, [x20, #-256]
    sub x16, x20, #272
    ldr q11, [x16]
    sub x16, x20, #288
    ldr q12, [x16]
    sub x16, x20, #304
    ldr q13, [x16]

    sub x16, x20, #368    // min_y
    ldr w8, [x16]
    ldr w14, [x20, #-100]    // min_y * width
    mul w8, w14, w8
    sub x16, x20, #360    // + min_x
    ldr w15, [x16]
    add w8, w8, w15
    sxtw x8, w8
    lsl x8, x8, #2    // byte offset
    ldr x4, [x20, #-56]
    add x4, x4, x8
    ldr x5, [x20, #-64]
    add x5, x5, x8

    ldr w9, [x20, #-100]
    lsl x9, x9, #2    // stride bytes

    sub x16, x20, #356
    ldr w10, [x16]
    sub x16, x20, #360
    ldr w15, [x16]
    sub w10, w10, w15
    add w10, w10, #1    // span_len >= 1

    sub x16, x20, #364
    ldr w23, [x16]
    sub x16, x20, #368
    ldr w15, [x16]
    sub w23, w23, w15
    add w23, w23, #1    // row_count >= 1

webgl_draw_triangles.row_lp:
    mov v0.16b, v8.16b    // w = w_row
    mov v1.16b, v9.16b    // attr = attr_row
    mov x0, x4    // px_ptr
    mov x1, x5    // z_ptr
    mov w3, w10    // x_count

webgl_draw_triangles.px_lp:
    ushr v17.4s, v0.4s, #31    // sign bits of [w0, w1, w2, 0]
    usra v17.2d, v17.2d, #31
    umov w8, v17.b[0]
    umov w12, v17.b[8]
    orr w8, w8, w12, lsl #2
    tst w8, #0x7    // all 3 >= 0 iff bits 0..2 == 0
    b.ne webgl_draw_triangles.px_skip
    ldr s16, [x1]    // compare z (lane 0) vs zbuf
    fcmp s1, s16
    b.ge webgl_draw_triangles.px_skip
    str s1, [x1]    // update zbuf
    movi v17.4s, #0x4f, lsl #24    // [iz, iB, iG, iR]
    fcmge v18.4s, v1.4s, v17.4s
    fcmeq v19.4s, v1.4s, v1.4s
    fcvtzs v2.4s, v1.4s
    orn v18.16b, v18.16b, v19.16b
    movi v17.4s, #0x80, lsl #24
    bit v2.16b, v17.16b, v18.16b
    sqxtn v17.4h, v2.4s
    sqxtn2 v17.8h, v2.4s
    mov v2.16b, v17.16b
    sqxtun v17.8b, v2.8h    // bytes [iz, B, G, R, ...]
    sqxtun2 v17.16b, v2.8h
    mov v2.16b, v17.16b
    fmov w8, s2
    lsr w8, w8, #8    // [B, G, R, 0]
    orr w8, w8, #0xff000000    // 0xFF_RR_GG_BB (BGRA in memory)
    str w8, [x0]
webgl_draw_triangles.px_skip:
    fadd v0.4s, v0.4s, v10.4s    // w += dw_dx
    fadd v1.4s, v1.4s, v12.4s    // attr += dattr_dx
    add x0, x0, #4
    add x1, x1, #4
    subs w3, w3, #1
    b.ne webgl_draw_triangles.px_lp

    fadd v8.4s, v8.4s, v11.4s    // w_row += dw_dy
    fadd v9.4s, v9.4s, v13.4s    // attr_row += dattr_dy
    add x4, x4, x9
    add x5, x5, x9
    subs w23, w23, #1
    b.ne webgl_draw_triangles.row_lp
    b webgl_draw_triangles.next_tri

webgl_draw_triangles.wireframe_path:
// Skip only degenerate triangles in wireframe mode
    mov v7.s[0], v6.s[0]
    adrp x16, f_abs_mask
    ldr q16, [x16, :lo12:f_abs_mask]
    and v7.16b, v7.16b, v16.16b
    adrp x16, f_eps_wire
    ldr s16, [x16, :lo12:f_eps_wire]
    fcmp s7, s16
    b.le webgl_draw_triangles.next_tri

    ldr w14, [x20, #-96]
    add w14, w14, #1
    str w14, [x20, #-96]

// Pick bright wireframe edge color from cols_u32 (or neon cyan)
    movz w23, #0xbdf8
    movk w23, #0xff38, lsl #16
    ldr x22, [x20, #-88]
    cbz x22, webgl_draw_triangles.wf_draw
    ldr w8, [x20, #-128]
    add w8, w8, w8, lsl #1
    ldr w23, [x22, x8, lsl #2]
    movz w13, #0x2020    // keep wireframe bright and crisp
    movk w13, #0xff20, lsl #16
    orr w23, w23, w13

webgl_draw_triangles.wf_draw:
// Convert screen coords to ints: (ix0,iy0), (ix1,iy1), (ix2,iy2)
    ldr s16, [x20, #-160]    // ix0
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w21, s16
    tbnz w12, #31, .Lt5
    mov w21, #0x80000000
.Lt5:
    ldr s16, [x20, #-176]    // iy0
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w22, s16
    tbnz w12, #31, .Lt6
    mov w22, #0x80000000
.Lt6:
    ldr s16, [x20, #-156]    // ix1
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w19, s16
    tbnz w12, #31, .Lt7
    mov w19, #0x80000000
.Lt7:
    ldr s16, [x20, #-172]    // iy1
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w24, s16
    tbnz w12, #31, .Lt8
    mov w24, #0x80000000
.Lt8:

// Edge 0 -> 1
    sub x28, x28, #32
    str x19, [x28]
    str x24, [x28, #8]
    str x23, [x28, #16]
    ldr x0, [x20, #-56]
    ldr x1, [x20, #-64]
    ldr w2, [x20, #-100]
    ldr w3, [x20, #-104]
    mov w4, w21
    mov w5, w22
    ldr s0, [x20, #-192]
    ldr s1, [x20, #-188]
    call _gl_draw_line_z
    add x28, x28, #32

// Edge 1 -> 2
    ldr s16, [x20, #-152]    // ix2
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w9, s16
    tbnz w12, #31, .Lt9
    mov w9, #0x80000000
.Lt9:
    ldr s16, [x20, #-168]    // iy2
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w10, s16
    tbnz w12, #31, .Lt10
    mov w10, #0x80000000
.Lt10:
    sub x28, x28, #32
    str x9, [x28]
    str x10, [x28, #8]
    str x23, [x28, #16]
    ldr x0, [x20, #-56]
    ldr x1, [x20, #-64]
    ldr w2, [x20, #-100]
    ldr w3, [x20, #-104]
    mov w4, w19
    mov w5, w24
    ldr s0, [x20, #-188]
    ldr s1, [x20, #-184]
    call _gl_draw_line_z
    add x28, x28, #32

// Edge 2 -> 0
    ldr s16, [x20, #-152]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w9, s16
    tbnz w12, #31, .Lt11
    mov w9, #0x80000000
.Lt11:
    ldr s16, [x20, #-168]
    fmov w12, s16
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w10, s16
    tbnz w12, #31, .Lt12
    mov w10, #0x80000000
.Lt12:
    sub x28, x28, #32
    str x21, [x28]
    str x22, [x28, #8]
    str x23, [x28, #16]
    ldr x0, [x20, #-56]
    ldr x1, [x20, #-64]
    ldr w2, [x20, #-100]
    ldr w3, [x20, #-104]
    mov w4, w9
    mov w5, w10
    ldr s0, [x20, #-184]
    ldr s1, [x20, #-192]
    call _gl_draw_line_z
    add x28, x28, #32

webgl_draw_triangles.next_tri:
    ldr w14, [x20, #-128]
    add w14, w14, #1
    str w14, [x20, #-128]
    b webgl_draw_triangles.tri_loop

webgl_draw_triangles.all_done:
    ldr w8, [x20, #-96]
    b webgl_draw_triangles.ret_out
webgl_draw_triangles.ret_zero:
    mov w8, #0
webgl_draw_triangles.ret_out:
    add x28, x28, #344
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// Internal: _gl_torus_vertex(edi=u, esi=v, rdx=out_pos3, rcx=out_norm3, r8=out_col_ptr)
// Computes smooth Torus position, analytical outward normal, and iridescent color.
// ----------------------------------------------------------------------------
_gl_torus_vertex:
    stp x21, x19, [x28, #-16]!
    str x22, [x28, #-8]!
    sub x28, x28, #32    // [rsp+0]=theta, [rsp+4]=phi, [rsp+8]=sth, [rsp+12]=cth, [rsp+16]=sphi, [rsp+20]=cphi

    mov x19, x2    // out_pos3
    mov x21, x3    // out_norm3
    mov x22, x4    // out_col_ptr

// theta = 2*pi * (u % TORUS_U) / TORUS_U
    mov w8, w0
    mov w2, #0
    mov w3, #28    // mov ecx, TORUS_U
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    scvtf s0, w2
    adrp x16, f_two_pi
    ldr s16, [x16, :lo12:f_two_pi]
    fmul s0, s0, s16
    mov w8, #28    // mov eax, TORUS_U
    scvtf s1, w8
    fdiv s0, s0, s1
    str s0, [x28]    // theta
    call _gl_sincos
    str s0, [x28, #8]    // sin(theta)
    str s1, [x28, #12]    // cos(theta)

// phi = 2*pi * (v % TORUS_V) / TORUS_V
    mov w8, w1
    mov w2, #0
    mov w3, #16    // mov ecx, TORUS_V
    mov w15, w3
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    scvtf s0, w2
    adrp x16, f_two_pi
    ldr s16, [x16, :lo12:f_two_pi]
    fmul s0, s0, s16
    mov w8, #16    // mov eax, TORUS_V
    scvtf s1, w8
    fdiv s0, s0, s1
    str s0, [x28, #4]    // phi
    call _gl_sincos
    str s0, [x28, #16]    // sin(phi)
    str s1, [x28, #20]    // cos(phi)

// rad = R + r * cos(phi)
    adrp x16, f_torus_r
    ldr s2, [x16, :lo12:f_torus_r]
    ldr s16, [x28, #20]
    fmul s2, s2, s16
    adrp x16, f_torus_R
    ldr s16, [x16, :lo12:f_torus_R]
    fadd s2, s2, s16

// pos = (rad * cth, r * sphi, rad * sth)
    mov v3.s[0], v2.s[0]
    ldr s16, [x28, #12]
    fmul s3, s3, s16
    str s3, [x19]
    adrp x16, f_torus_r
    ldr s3, [x16, :lo12:f_torus_r]
    ldr s16, [x28, #16]
    fmul s3, s3, s16
    str s3, [x19, #4]
    mov v3.s[0], v2.s[0]
    ldr s16, [x28, #8]
    fmul s3, s3, s16
    str s3, [x19, #8]

// norm = (cphi * cth, sphi, cphi * sth)
    ldr s3, [x28, #20]
    ldr s16, [x28, #12]
    fmul s3, s3, s16
    str s3, [x21]
    ldr s3, [x28, #16]
    str s3, [x21, #4]
    ldr s3, [x28, #20]
    ldr s16, [x28, #8]
    fmul s3, s3, s16
    str s3, [x21, #8]

// Iridescent cyberpunk color from theta + 0.5*phi
    ldr s4, [x28, #4]
    adrp x16, f_half
    ldr s16, [x16, :lo12:f_half]
    fmul s4, s4, s16
    ldr s16, [x28]    // angle = theta + 0.5*phi
    fadd s4, s4, s16

// R = 128 + 110*sin(angle)
    mov v0.s[0], v4.s[0]
    call _gl_sincos
    adrp x16, f_c_110
    ldr s16, [x16, :lo12:f_c_110]
    fmul s0, s0, s16
    adrp x16, f_c_128
    ldr s16, [x16, :lo12:f_c_128]
    fadd s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt13
    mov w8, #0x80000000
.Lt13:
    cmp w8, #0
    b.ge _gl_torus_vertex.r_lo
    mov w8, #0
_gl_torus_vertex.r_lo:
    cmp w8, #255
    b.le _gl_torus_vertex.r_hi
    mov w8, #255
_gl_torus_vertex.r_hi:
    str w8, [x28, #24]    // R

// G = 135 + 100*sin(angle + 2.0944)
    ldr s0, [x28, #4]
    adrp x16, f_half
    ldr s16, [x16, :lo12:f_half]
    fmul s0, s0, s16
    ldr s16, [x28]
    fadd s0, s0, s16
    adrp x16, f_ph_g
    ldr s16, [x16, :lo12:f_ph_g]
    fadd s0, s0, s16
    call _gl_sincos
    adrp x16, f_c_100
    ldr s16, [x16, :lo12:f_c_100]
    fmul s0, s0, s16
    adrp x16, f_c_135
    ldr s16, [x16, :lo12:f_c_135]
    fadd s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt14
    mov w8, #0x80000000
.Lt14:
    cmp w8, #0
    b.ge _gl_torus_vertex.g_lo
    mov w8, #0
_gl_torus_vertex.g_lo:
    cmp w8, #255
    b.le _gl_torus_vertex.g_hi
    mov w8, #255
_gl_torus_vertex.g_hi:
    str w8, [x28, #28]    // G

// B = 185 + 70*sin(theta + 4.1888)
    ldr s0, [x28]
    adrp x16, f_ph_b
    ldr s16, [x16, :lo12:f_ph_b]
    fadd s0, s0, s16
    call _gl_sincos
    adrp x16, f_c_70
    ldr s16, [x16, :lo12:f_c_70]
    fmul s0, s0, s16
    adrp x16, f_c_185
    ldr s16, [x16, :lo12:f_c_185]
    fadd s0, s0, s16
    fmov w12, s0
    ubfx w12, w12, #23, #8
    sub w12, w12, #158
    fcvtzs w8, s0
    tbnz w12, #31, .Lt15
    mov w8, #0x80000000
.Lt15:
    cmp w8, #0
    b.ge _gl_torus_vertex.b_lo
    mov w8, #0
_gl_torus_vertex.b_lo:
    cmp w8, #255
    b.le _gl_torus_vertex.b_hi
    mov w8, #255
_gl_torus_vertex.b_hi:
// Pack 0xFF_RR_GG_BB
    mov w3, #255
    lsl w3, w3, #8
    ldr w15, [x28, #24]
    orr w3, w3, w15
    lsl w3, w3, #8
    ldr w15, [x28, #28]
    orr w3, w3, w15
    lsl w3, w3, #8
    orr w3, w3, w8
    str w3, [x22]

    add x28, x28, #32
    ldp x22, x21, [x28], #16
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: _gl_init_presets() - Lazily builds Torus (896 tris) & Ico (20 tris)
// ----------------------------------------------------------------------------
_gl_init_presets:
    adrp x16, g_presets_ready
    ldr w14, [x16, :lo12:g_presets_ready]
    cbnz w14, _gl_init_presets.ret_fast

    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #136    // 4 quad corners: pos(48), norm(48), col(16) + scratch

// 1. Build Torus (28 x 16 quads = 896 triangles)
    mov w21, #0    // tri_idx = 0
    mov w22, #0    // u = 0..TORUS_U-1
_gl_init_presets.tu_lp:
    cmp w22, #28    // cmp r13d, TORUS_U
    b.hs _gl_init_presets.build_ico
    mov w23, #0    // v = 0..TORUS_V-1
_gl_init_presets.tv_lp:
    cmp w23, #16    // cmp r14d, TORUS_V
    b.hs _gl_init_presets.tu_next

// Compute 4 corners of quad:
//   c0=(u, v), c1=(u, v+1), c2=(u+1, v+1), c3=(u+1, v)
//   pos at [rsp+0..47], norm at [rsp+48..95], col at [rsp+96..111]
    mov w0, w22
    mov w1, w23
    mov x2, x28
    add x3, x28, #48
    add x4, x28, #96
    call _gl_torus_vertex

    mov w0, w22
    add w1, w23, #1
    add x2, x28, #12
    add x3, x28, #60
    add x4, x28, #100
    call _gl_torus_vertex

    add w0, w22, #1
    add w1, w23, #1
    add x2, x28, #24
    add x3, x28, #72
    add x4, x28, #104
    call _gl_torus_vertex

    add w0, w22, #1
    mov w1, w23
    add x2, x28, #36
    add x3, x28, #84
    add x4, x28, #108
    call _gl_torus_vertex

// Emit Triangle A: (c0, c1, c2) -> CCW outward
    mov w13, #36
    mul w8, w21, w13
    adrp x0, g_torus_verts
    add x0, x0, :lo12:g_torus_verts
    add x0, x0, x8
    adrp x1, g_torus_norms
    add x1, x1, :lo12:g_torus_norms
    add x1, x1, x8
    add w2, w21, w21, lsl #1
    adrp x19, g_torus_cols
    add x19, x19, :lo12:g_torus_cols
    add x19, x19, x2, lsl #2

// copy v0, v1, v2 pos & norm & col
    ldr x8, [x28]
    str x8, [x0]
    ldr w8, [x28, #8]
    str w8, [x0, #8]
    ldr x8, [x28, #12]
    str x8, [x0, #12]
    ldr w8, [x28, #20]
    str w8, [x0, #20]
    ldr x8, [x28, #24]
    str x8, [x0, #24]
    ldr w8, [x28, #32]
    str w8, [x0, #32]

    ldr x8, [x28, #48]
    str x8, [x1]
    ldr w8, [x28, #56]
    str w8, [x1, #8]
    ldr x8, [x28, #60]
    str x8, [x1, #12]
    ldr w8, [x28, #68]
    str w8, [x1, #20]
    ldr x8, [x28, #72]
    str x8, [x1, #24]
    ldr w8, [x28, #80]
    str w8, [x1, #32]

    ldr w8, [x28, #96]
    str w8, [x19]
    ldr w8, [x28, #100]
    str w8, [x19, #4]
    ldr w8, [x28, #104]
    str w8, [x19, #8]
    add w21, w21, #1

// Emit Triangle B: (c0, c2, c3) -> CCW outward
    mov w13, #36
    mul w8, w21, w13
    adrp x0, g_torus_verts
    add x0, x0, :lo12:g_torus_verts
    add x0, x0, x8
    adrp x1, g_torus_norms
    add x1, x1, :lo12:g_torus_norms
    add x1, x1, x8
    add w2, w21, w21, lsl #1
    adrp x19, g_torus_cols
    add x19, x19, :lo12:g_torus_cols
    add x19, x19, x2, lsl #2

    ldr x8, [x28]
    str x8, [x0]
    ldr w8, [x28, #8]
    str w8, [x0, #8]
    ldr x8, [x28, #24]
    str x8, [x0, #12]
    ldr w8, [x28, #32]
    str w8, [x0, #20]
    ldr x8, [x28, #36]
    str x8, [x0, #24]
    ldr w8, [x28, #44]
    str w8, [x0, #32]

    ldr x8, [x28, #48]
    str x8, [x1]
    ldr w8, [x28, #56]
    str w8, [x1, #8]
    ldr x8, [x28, #72]
    str x8, [x1, #12]
    ldr w8, [x28, #80]
    str w8, [x1, #20]
    ldr x8, [x28, #84]
    str x8, [x1, #24]
    ldr w8, [x28, #92]
    str w8, [x1, #32]

    ldr w8, [x28, #96]
    str w8, [x19]
    ldr w8, [x28, #104]
    str w8, [x19, #4]
    ldr w8, [x28, #108]
    str w8, [x19, #8]
    add w21, w21, #1

    add w23, w23, #1
    b _gl_init_presets.tv_lp
_gl_init_presets.tu_next:
    add w22, w22, #1
    b _gl_init_presets.tu_lp

_gl_init_presets.build_ico:
// 2. Build Icosahedron (20 faceted outward-verified triangles)
    mov w21, #0    // face = 0..19
    adrp x22, ico_faces
    add x22, x22, :lo12:ico_faces
    adrp x23, ico_raw_verts
    add x23, x23, :lo12:ico_raw_verts
    adrp x24, ico_face_cols
    add x24, x24, :lo12:ico_face_cols

// Compute normalization scale = f_ico_rad / sqrt(1 + phi^2)
// 1 + 1.618034^2 = 3.618034, sqrt = 1.902113 -> rad / 1.902113
    ldr s0, [x23]
    fmul s0, s0, s0
    ldr s1, [x23, #4]
    fmul s1, s1, s1
    fadd s0, s0, s1
    fsqrt s0, s0
    adrp x16, f_ico_rad
    ldr s15, [x16, :lo12:f_ico_rad]
    fdiv s15, s15, s0    // xmm15 = radius normalization factor

_gl_init_presets.ico_lp:
    cmp w21, #20    // cmp r12d, ICO_TRIS
    b.hs _gl_init_presets.init_done

    add w8, w21, w21, lsl #1
    ldrb w3, [x22, x8]
    add x16, x22, x8
    ldrb w2, [x16, #1]
    add x16, x22, x8
    ldrb w19, [x16, #2]

    mov w13, #12
    mul w3, w3, w13
    mov w13, #12
    mul w2, w2, w13
    mov w13, #12
    mul w19, w19, w13

// Load and scale v0, v1, v2 into [rsp+0..35]
    ldr s0, [x23, x3]
    fmul s0, s0, s15
    str s0, [x28]
    add x16, x23, x3
    ldr s1, [x16, #4]
    fmul s1, s1, s15
    str s1, [x28, #4]
    add x16, x23, x3
    ldr s2, [x16, #8]
    fmul s2, s2, s15
    str s2, [x28, #8]

    ldr s3, [x23, x2]
    fmul s3, s3, s15
    str s3, [x28, #12]
    add x16, x23, x2
    ldr s4, [x16, #4]
    fmul s4, s4, s15
    str s4, [x28, #16]
    add x16, x23, x2
    ldr s5, [x16, #8]
    fmul s5, s5, s15
    str s5, [x28, #20]

    ldr s6, [x23, x19]
    fmul s6, s6, s15
    str s6, [x28, #24]
    add x16, x23, x19
    ldr s7, [x16, #4]
    fmul s7, s7, s15
    str s7, [x28, #28]
    add x16, x23, x19
    ldr s8, [x16, #8]
    fmul s8, s8, s15
    str s8, [x28, #32]

// Compute face normal N = (v1 - v0) x (v2 - v0)
    fsub s3, s3, s0    // e1x
    fsub s4, s4, s1    // e1y
    fsub s5, s5, s2    // e1z
    fsub s6, s6, s0    // e2x
    fsub s7, s7, s1    // e2y
    fsub s8, s8, s2    // e2z

// nx = e1y*e2z - e1z*e2y
    mov v9.s[0], v4.s[0]
    fmul s9, s9, s8
    mov v10.s[0], v5.s[0]
    fmul s10, s10, s7
    fsub s9, s9, s10
// ny = e1z*e2x - e1x*e2z
    mov v10.s[0], v5.s[0]
    fmul s10, s10, s6
    mov v11.s[0], v3.s[0]
    fmul s11, s11, s8
    fsub s10, s10, s11
// nz = e1x*e2y - e1y*e2x
    mov v11.s[0], v3.s[0]
    fmul s11, s11, s7
    mov v12.s[0], v4.s[0]
    fmul s12, s12, s6
    fsub s11, s11, s12

// Ensure outward winding: check dot(N, v0) > 0; if < 0, swap v1<->v2 and negate N
    mov v12.s[0], v9.s[0]
    fmul s12, s12, s0
    mov v13.s[0], v10.s[0]
    fmul s13, s13, s1
    fadd s12, s12, s13
    mov v13.s[0], v11.s[0]
    fmul s13, s13, s2
    fadd s12, s12, s13
    adrp x16, f_zero
    ldr s16, [x16, :lo12:f_zero]
    fcmp s12, s16
    b.ge _gl_init_presets.ico_wind_ok
// Swap v1 and v2 on stack
    ldr x8, [x28, #12]
    ldr x3, [x28, #24]
    str x3, [x28, #12]
    str x8, [x28, #24]
    ldr w8, [x28, #20]
    ldr w3, [x28, #32]
    str w3, [x28, #20]
    str w8, [x28, #32]
// Negate normal
    movi v13.2d, #0
    fsub s13, s13, s9
    mov v9.s[0], v13.s[0]
    movi v13.2d, #0
    fsub s13, s13, s10
    mov v10.s[0], v13.s[0]
    movi v13.2d, #0
    fsub s13, s13, s11
    mov v11.s[0], v13.s[0]
_gl_init_presets.ico_wind_ok:
// Normalize face normal
    mov v12.s[0], v9.s[0]
    fmul s12, s12, s9
    mov v13.s[0], v10.s[0]
    fmul s13, s13, s10
    fadd s12, s12, s13
    mov v13.s[0], v11.s[0]
    fmul s13, s13, s11
    fadd s12, s12, s13
    fsqrt s12, s12
    adrp x16, f_one
    ldr s13, [x16, :lo12:f_one]
    fdiv s13, s13, s12
    fmul s9, s9, s13
    fmul s10, s10, s13
    fmul s11, s11, s13

// Store triangle into g_ico_verts / g_ico_norms / g_ico_cols
    mov w13, #36
    mul w8, w21, w13
    adrp x0, g_ico_verts
    add x0, x0, :lo12:g_ico_verts
    add x0, x0, x8
    adrp x1, g_ico_norms
    add x1, x1, :lo12:g_ico_norms
    add x1, x1, x8
    mov w3, #9
    mov w2, #0
_gl_init_presets.ic_cpv:
    ldr w19, [x28, x2, lsl #2]
    str w19, [x0, x2, lsl #2]
    add w2, w2, #1
    cmp w2, w3
    b.lo _gl_init_presets.ic_cpv

// Store crisp faceted normal for all 3 vertices
    str s9, [x1]
    str s10, [x1, #4]
    str s11, [x1, #8]
    str s9, [x1, #12]
    str s10, [x1, #16]
    str s11, [x1, #20]
    str s9, [x1, #24]
    str s10, [x1, #28]
    str s11, [x1, #32]

    ldr w8, [x24, x21, lsl #2]
    add w2, w21, w21, lsl #1
    adrp x0, g_ico_cols
    add x0, x0, :lo12:g_ico_cols
    str w8, [x0, x2, lsl #2]
    add x16, x0, x2, lsl #2
    str w8, [x16, #4]
    add x16, x0, x2, lsl #2
    str w8, [x16, #8]

    add w21, w21, #1
    b _gl_init_presets.ico_lp

_gl_init_presets.init_done:
    mov w14, #1
    adrp x16, g_presets_ready
    str w14, [x16, :lo12:g_presets_ready]
    add x28, x28, #136
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
_gl_init_presets.ret_fast:
    return

// ----------------------------------------------------------------------------
// Internal: _gl_build_rot3(xmm0=rx, xmm1=ry, xmm2=rz, rdi=out_rot9)
// Computes 3x3 row-major rotation matrix R = Rz(rz) * Ry(ry) * Rx(rx).
// ----------------------------------------------------------------------------
_gl_build_rot3:
    str x19, [x28, #-8]!
    sub x28, x28, #48    // [rsp+0..23]=sx,cx,sy,cy,sz,cz
    mov x19, x0
    str s1, [x28, #24]
    str s2, [x28, #28]

    call _gl_sincos
    str s0, [x28]    // sx
    str s1, [x28, #4]    // cx

    ldr s0, [x28, #24]
    call _gl_sincos
    str s0, [x28, #8]    // sy
    str s1, [x28, #12]    // cy

    ldr s0, [x28, #28]
    call _gl_sincos
    str s0, [x28, #16]    // sz
    str s1, [x28, #20]    // cz

    ldr s0, [x28]    // sx
    ldr s1, [x28, #4]    // cx
    ldr s2, [x28, #8]    // sy
    ldr s3, [x28, #12]    // cy
    ldr s4, [x28, #16]    // sz
    ldr s5, [x28, #20]    // cz

// R00 = cz * cy
    mov v6.s[0], v5.s[0]
    fmul s6, s6, s3
    str s6, [x19]
// R01 = cz*sy*sx - sz*cx
    mov v6.s[0], v5.s[0]
    fmul s6, s6, s2
    fmul s6, s6, s0
    mov v7.s[0], v4.s[0]
    fmul s7, s7, s1
    fsub s6, s6, s7
    str s6, [x19, #4]
// R02 = cz*sy*cx + sz*sx
    mov v6.s[0], v5.s[0]
    fmul s6, s6, s2
    fmul s6, s6, s1
    mov v7.s[0], v4.s[0]
    fmul s7, s7, s0
    fadd s6, s6, s7
    str s6, [x19, #8]

// R10 = sz * cy
    mov v6.s[0], v4.s[0]
    fmul s6, s6, s3
    str s6, [x19, #12]
// R11 = sz*sy*sx + cz*cx
    mov v6.s[0], v4.s[0]
    fmul s6, s6, s2
    fmul s6, s6, s0
    mov v7.s[0], v5.s[0]
    fmul s7, s7, s1
    fadd s6, s6, s7
    str s6, [x19, #16]
// R12 = sz*sy*cx - cz*sx
    mov v6.s[0], v4.s[0]
    fmul s6, s6, s2
    fmul s6, s6, s1
    mov v7.s[0], v5.s[0]
    fmul s7, s7, s0
    fsub s6, s6, s7
    str s6, [x19, #20]

// R20 = -sy
    movi v6.2d, #0
    fsub s6, s6, s2
    str s6, [x19, #24]
// R21 = cy * sx
    mov v6.s[0], v3.s[0]
    fmul s6, s6, s0
    str s6, [x19, #28]
// R22 = cy * cx
    mov v6.s[0], v3.s[0]
    fmul s6, s6, s1
    str s6, [x19, #32]

    add x28, x28, #48
    ldr x19, [x28], #8
    return

// ----------------------------------------------------------------------------
// Internal: _gl_render_mesh_obj(edi=canvas_idx, rsi=verts, rdx=norms, rcx=cols,
//   r8d=tri_count, r9=rot9_ptr, xmm0=scale, xmm1=tx, xmm2=ty, xmm3=tz, xmm4=aspect)
// Builds MVP = P(fov, aspect) * T(tx,ty,tz) * S(scale) * R, rotates normals,
// sets MVP, and calls webgl_draw_triangles.
// ----------------------------------------------------------------------------
_gl_render_mesh_obj:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #104    // [rsp+0..63]=mvp16

    mov w21, w0    // canvas_idx
    mov x22, x1    // verts
    mov x23, x2    // norms
    mov x24, x3    // cols
    mov w19, w4    // tri_count

// Compute perspective constants:
//   px = f / aspect, py = f
//   A  = -(far + near) / (far - near)
//   B  = -2 * far * near / (far - near)
    adrp x16, f_fov_f    // py = f
    ldr s5, [x16, :lo12:f_fov_f]
    mov v6.s[0], v5.s[0]
    fdiv s6, s6, s4    // px = f / aspect

    adrp x16, f_far
    ldr s7, [x16, :lo12:f_far]
    adrp x16, f_near    // far - near
    ldr s16, [x16, :lo12:f_near]
    fsub s7, s7, s16
    adrp x16, f_far
    ldr s8, [x16, :lo12:f_far]
    adrp x16, f_near    // far + near
    ldr s16, [x16, :lo12:f_near]
    fadd s8, s8, s16
    movi v9.2d, #0
    fsub s9, s9, s8
    fdiv s9, s9, s7    // xmm9 = A

    adrp x16, f_far
    ldr s10, [x16, :lo12:f_far]
    adrp x16, f_near
    ldr s16, [x16, :lo12:f_near]
    fmul s10, s10, s16
    adrp x16, f_two
    ldr s16, [x16, :lo12:f_two]
    fmul s10, s10, s16
    movi v11.2d, #0
    fsub s11, s11, s10
    fdiv s11, s11, s7    // xmm11 = B

// Build MVP directly:
// Row 0: [ px*s*R00, px*s*R01, px*s*R02, px*tx ]
    mov v12.s[0], v6.s[0]
    fmul s12, s12, s0    // px * s
    ldr s13, [x5]
    fmul s13, s13, s12
    str s13, [x28]
    ldr s13, [x5, #4]
    fmul s13, s13, s12
    str s13, [x28, #4]
    ldr s13, [x5, #8]
    fmul s13, s13, s12
    str s13, [x28, #8]
    mov v13.s[0], v6.s[0]
    fmul s13, s13, s1
    str s13, [x28, #12]

// Row 1: [ py*s*R10, py*s*R11, py*s*R12, py*ty ]
    mov v12.s[0], v5.s[0]
    fmul s12, s12, s0    // py * s
    ldr s13, [x5, #12]
    fmul s13, s13, s12
    str s13, [x28, #16]
    ldr s13, [x5, #16]
    fmul s13, s13, s12
    str s13, [x28, #20]
    ldr s13, [x5, #20]
    fmul s13, s13, s12
    str s13, [x28, #24]
    mov v13.s[0], v5.s[0]
    fmul s13, s13, s2
    str s13, [x28, #28]

// Row 2: [ A*s*R20, A*s*R21, A*s*R22, A*tz + B ]
    mov v12.s[0], v9.s[0]
    fmul s12, s12, s0    // A * s
    ldr s13, [x5, #24]
    fmul s13, s13, s12
    str s13, [x28, #32]
    ldr s13, [x5, #28]
    fmul s13, s13, s12
    str s13, [x28, #36]
    ldr s13, [x5, #32]
    fmul s13, s13, s12
    str s13, [x28, #40]
    mov v13.s[0], v9.s[0]
    fmul s13, s13, s3
    fadd s13, s13, s11
    str s13, [x28, #44]

// Row 3: [ -s*R20, -s*R21, -s*R22, -tz ]
    movi v12.2d, #0
    fsub s12, s12, s0    // -s
    ldr s13, [x5, #24]
    fmul s13, s13, s12
    str s13, [x28, #48]
    ldr s13, [x5, #28]
    fmul s13, s13, s12
    str s13, [x28, #52]
    ldr s13, [x5, #32]
    fmul s13, s13, s12
    str s13, [x28, #56]
    movi v13.2d, #0
    fsub s13, s13, s3
    str s13, [x28, #60]

// Rotate vertex normals by R into g_xform_norms
    adrp x0, g_xform_norms
    add x0, x0, :lo12:g_xform_norms
    add w3, w19, w19, lsl #1    // total verts = tri_count * 3
    mov w2, #0
_gl_render_mesh_obj.rn_lp:
    cmp w2, w3
    b.hs _gl_render_mesh_obj.rn_done
    ldr s0, [x23]
    ldr s1, [x23, #4]
    ldr s2, [x23, #8]

    ldr s3, [x5]
    fmul s3, s3, s0
    ldr s4, [x5, #4]
    fmul s4, s4, s1
    fadd s3, s3, s4
    ldr s4, [x5, #8]
    fmul s4, s4, s2
    fadd s3, s3, s4
    str s3, [x0]

    ldr s3, [x5, #12]
    fmul s3, s3, s0
    ldr s4, [x5, #16]
    fmul s4, s4, s1
    fadd s3, s3, s4
    ldr s4, [x5, #20]
    fmul s4, s4, s2
    fadd s3, s3, s4
    str s3, [x0, #4]

    ldr s3, [x5, #24]
    fmul s3, s3, s0
    ldr s4, [x5, #28]
    fmul s4, s4, s1
    fadd s3, s3, s4
    ldr s4, [x5, #32]
    fmul s4, s4, s2
    fadd s3, s3, s4
    str s3, [x0, #8]

    add x23, x23, #12
    add x0, x0, #12
    add w2, w2, #1
    b _gl_render_mesh_obj.rn_lp
_gl_render_mesh_obj.rn_done:

    mov w0, w21
    mov x1, x28
    call webgl_set_mvp

    mov w0, w21
    mov x1, x22
    adrp x2, g_xform_norms
    add x2, x2, :lo12:g_xform_norms
    mov x3, x24
    mov w4, w19
    call webgl_draw_triangles

    add x28, x28, #104
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ============================================================================
// webgl_draw_preset(edi=canvas_idx, esi=mesh_id, xmm0=rx_f64, xmm1=ry_f64,
//                   xmm2=rz_f64, edx=wireframe) -> eax = tri_count
// mesh_id: 0 = Torus (896 tris), 1 = Icosahedron (20 tris), 2 = Dual (916 tris)
// ============================================================================
webgl_draw_preset:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #120
// [rsp+0]=rx_f32, [rsp+4]=ry_f32, [rsp+8]=rz_f32, [rsp+12]=aspect_f32
// [rsp+16..51]=rot9 (36 bytes), [rsp+56..71]=canvas info (px, cw, ch)
// [rsp+72..83]=orb_pos (ox, oy, oz)

    mov w21, w0    // canvas_idx
    mov w22, w1    // mesh_id
    mov w23, w2    // wireframe

// Convert f64 angles -> f32
    fcvt s0, d0
    fcvt s1, d1
    fcvt s2, d2
    str s0, [x28]
    str s1, [x28, #4]
    str s2, [x28, #8]

    call _gl_init_presets

// Query canvas aspect ratio
    mov w0, w21
    add x1, x28, #56
    add x2, x28, #64
    add x3, x28, #68
    call canvas_get_info
    cbz w8, webgl_draw_preset.ret_zero

    ldr w14, [x28, #64]
    scvtf s0, w14
    ldr w14, [x28, #68]
    scvtf s1, w14
    fdiv s0, s0, s1
    str s0, [x28, #12]    // aspect

// Ensure Z-buffer initialized and set wireframe flag
    mov w0, w21
    ldr w1, [x28, #64]
    ldr w2, [x28, #68]
    call webgl_init_canvas
    cmp x8, #0
    b.mi webgl_draw_preset.ret_zero

    mov w0, w21
    mov w1, w23
    call webgl_set_wireframe

    mov w24, #0    // total submitted tris

    cmp w22, #1
    b.eq webgl_draw_preset.draw_ico_only

// Draw Torus (mesh_id == 0 or 2)
    ldr s0, [x28]
    ldr s1, [x28, #4]
    ldr s2, [x28, #8]
    add x0, x28, #16
    call _gl_build_rot3

    mov w0, w21
    adrp x1, g_torus_verts
    add x1, x1, :lo12:g_torus_verts
    adrp x2, g_torus_norms
    add x2, x2, :lo12:g_torus_norms
    adrp x3, g_torus_cols
    add x3, x3, :lo12:g_torus_cols
    mov w4, #896    // mov r8d, TORUS_TRIS
    add x5, x28, #16
    adrp x16, f_one
    ldr s0, [x16, :lo12:f_one]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, f_cam_tz
    ldr s3, [x16, :lo12:f_cam_tz]
    ldr s4, [x28, #12]
    call _gl_render_mesh_obj
    add w24, w24, #896    // add r15d, TORUS_TRIS

    cmp w22, #2
    b.ne webgl_draw_preset.done

// Dual scene: add orbiting Icosahedron in the SAME Z-buffer!
    ldr s0, [x28, #4]    // ry
    adrp x16, f_orb_fx
    ldr s16, [x16, :lo12:f_orb_fx]
    fmul s0, s0, s16
    call _gl_sincos    // xmm0=sin, xmm1=cos
    adrp x16, f_orb_rx
    ldr s16, [x16, :lo12:f_orb_rx]
    fmul s1, s1, s16
    str s1, [x28, #72]    // ox
    adrp x16, f_orb_rz
    ldr s16, [x16, :lo12:f_orb_rz]
    fmul s0, s0, s16
    adrp x16, f_cam_tz
    ldr s16, [x16, :lo12:f_cam_tz]
    fadd s0, s0, s16
    str s0, [x28, #80]    // oz

    ldr s0, [x28, #4]
    adrp x16, f_orb_fy
    ldr s16, [x16, :lo12:f_orb_fy]
    fmul s0, s0, s16
    call _gl_sincos
    adrp x16, f_orb_ry
    ldr s16, [x16, :lo12:f_orb_ry]
    fmul s0, s0, s16
    str s0, [x28, #76]    // oy

// Self-spin rotation for orbiting icosahedron
    ldr s0, [x28]
    adrp x16, f_ico_self_k
    ldr s16, [x16, :lo12:f_ico_self_k]
    fmul s0, s0, s16
    ldr s1, [x28, #4]
    adrp x16, f_ico_self_k
    ldr s16, [x16, :lo12:f_ico_self_k]
    fmul s1, s1, s16
    ldr s2, [x28, #8]
    add x0, x28, #16
    call _gl_build_rot3

    mov w0, w21
    adrp x1, g_ico_verts
    add x1, x1, :lo12:g_ico_verts
    adrp x2, g_ico_norms
    add x2, x2, :lo12:g_ico_norms
    adrp x3, g_ico_cols
    add x3, x3, :lo12:g_ico_cols
    mov w4, #20    // mov r8d, ICO_TRIS
    add x5, x28, #16
    adrp x16, f_ico_scale
    ldr s0, [x16, :lo12:f_ico_scale]
    ldr s1, [x28, #72]
    ldr s2, [x28, #76]
    ldr s3, [x28, #80]
    ldr s4, [x28, #12]
    call _gl_render_mesh_obj
    add w24, w24, #20    // add r15d, ICO_TRIS
    b webgl_draw_preset.done

webgl_draw_preset.draw_ico_only:
    ldr s0, [x28]
    ldr s1, [x28, #4]
    ldr s2, [x28, #8]
    add x0, x28, #16
    call _gl_build_rot3

    mov w0, w21
    adrp x1, g_ico_verts
    add x1, x1, :lo12:g_ico_verts
    adrp x2, g_ico_norms
    add x2, x2, :lo12:g_ico_norms
    adrp x3, g_ico_cols
    add x3, x3, :lo12:g_ico_cols
    mov w4, #20    // mov r8d, ICO_TRIS
    add x5, x28, #16
    adrp x16, f_one
    ldr s0, [x16, :lo12:f_one]
    movi v1.2d, #0
    movi v2.2d, #0
    adrp x16, f_cam_tz
    ldr s3, [x16, :lo12:f_cam_tz]
    ldr s4, [x28, #12]
    call _gl_render_mesh_obj
    mov w24, #20    // mov r15d, ICO_TRIS

webgl_draw_preset.done:
    mov w8, w24
    b webgl_draw_preset.out
webgl_draw_preset.ret_zero:
    mov w8, #0
webgl_draw_preset.out:
    add x28, x28, #120
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
