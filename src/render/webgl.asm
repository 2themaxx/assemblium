; src/render/webgl.asm - Pure x86-64 SSE2 Software 3D Triangle Rasterizer + Z-Buffer
; Zero C, zero libc, zero OpenGL/Mesa. Renders directly into HTML5 <canvas> BGRA buffers.
; Features: 4x4 MVP clip/viewport transform, backface culling, Blinn-Phong + rim Gouraud
; shading, SSE2 edge-function barycentric rasterizer with 32-bit float Z-buffer,
; depth-tested Bresenham wireframe mode, and built-in 3D Torus / Icosahedron presets.

%include "abi.inc"

extern canvas_get_info
extern mem_alloc_pages, mem_free_pages, mem_zero

; Per-canvas WebGL context state (128 bytes, 16-byte aligned)
%define GL_ZBUF_PTR     0       ; qword: mmap'd float32[w*h]
%define GL_ZBUF_ALLOC   8       ; qword: mmap byte size
%define GL_WIDTH        16      ; dword
%define GL_HEIGHT       20      ; dword
%define GL_WIREFRAME    24      ; dword
%define GL_INITED       28      ; dword
%define GL_LIGHT        32      ; float32[4] (lx, ly, lz, 0.0) - 16-byte aligned
%define GL_MVP          48      ; float32[16] (row-major 4x4)  - 16-byte aligned
%define GL_SIZE         128

; Preset mesh constants
%define TORUS_U         28      ; major ring segments
%define TORUS_V         16      ; minor tube segments
%define TORUS_TRIS      (TORUS_U * TORUS_V * 2)     ; 896 triangles
%define ICO_TRIS        20                          ; 20 triangles

section .rodata
align 16
f_one_ps:       dd 1.0, 1.0, 1.0, 1.0
f_zero_ps:      dd 0.0, 0.0, 0.0, 0.0
f_255_ps:       dd 255.0, 255.0, 255.0, 255.0
f_zfar_ps:      dd 1.0e9, 1.0e9, 1.0e9, 1.0e9
f_abs_mask:     dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF

align 4
f_zero:         dd 0.0
f_half:         dd 0.5
f_one:          dd 1.0
f_two:          dd 2.0
f_neg_one:      dd -1.0
f_eps_w:        dd 0.05
f_eps_area:     dd 0.01
f_eps_wire:     dd 0.0001
f_wire_bias:    dd 0.002
f_255:          dd 255.0
f_amb_base:     dd 0.22
f_amb_hemi:     dd 0.12
f_diff_k:       dd 0.78
f_spec_r:       dd 0.52
f_spec_g:       dd 0.55
f_spec_b:       dd 0.62
f_rim_r:        dd 0.22
f_rim_g:        dd 0.42
f_rim_b:        dd 0.65
f_rim_k:        dd 0.28
f_def_lx:       dd 0.4472136
f_def_ly:       dd 0.7155418
f_def_lz:       dd 0.5366563
f_two_pi:       dd 6.2831853
f_torus_R:      dd 1.18
f_torus_r:      dd 0.44
f_c_128:        dd 128.0
f_c_110:        dd 110.0
f_c_135:        dd 135.0
f_c_100:        dd 100.0
f_c_185:        dd 185.0
f_c_70:         dd 70.0
f_ph_g:         dd 2.0943951
f_ph_b:         dd 4.1887902
f_fov_f:        dd 2.05
f_near:         dd 0.2
f_far:          dd 50.0
f_cam_tz:       dd -4.25
f_ico_scale:    dd 0.52
f_ico_rad:      dd 1.28
f_orb_rx:       dd 1.52
f_orb_ry:       dd 0.54
f_orb_rz:       dd 1.18
f_orb_fx:       dd 1.4
f_orb_fy:       dd 2.1
f_ico_self_k:   dd 1.8

; Icosahedron base 12 vertices (unit-ish golden ratio coordinates)
align 4
ico_raw_verts:
    dd -1.0,  1.618034,  0.0
    dd  1.0,  1.618034,  0.0
    dd -1.0, -1.618034,  0.0
    dd  1.0, -1.618034,  0.0
    dd  0.0, -1.0,  1.618034
    dd  0.0,  1.0,  1.618034
    dd  0.0, -1.0, -1.618034
    dd  0.0,  1.0, -1.618034
    dd  1.618034,  0.0, -1.0
    dd  1.618034,  0.0,  1.0
    dd -1.618034,  0.0, -1.0
    dd -1.618034,  0.0,  1.0

; Icosahedron 20 triangular face vertex indices (3 bytes per face)
ico_faces:
    db 0, 11, 5,   0, 5, 1,    0, 1, 7,    0, 7, 10,   0, 10, 11
    db 1, 5, 9,    5, 11, 4,   11, 10, 2,  10, 7, 6,   7, 1, 8
    db 3, 9, 4,    3, 4, 2,    3, 2, 6,    3, 6, 8,    3, 8, 9
    db 4, 9, 5,    2, 4, 11,   6, 2, 10,   8, 6, 7,    9, 8, 1

; Vibrant faceted jewel palette (0xAARRGGBB) for the 20 icosahedron faces
align 4
ico_face_cols:
    dd 0xFFF59E0B, 0xFF38BDF8, 0xFFA855F7, 0xFF10B981, 0xFFF43F5E
    dd 0xFF22D3EE, 0xFFFB923C, 0xFF818CF8, 0xFF34D399, 0xFFE879F9
    dd 0xFFFBBF24, 0xFF06B6D4, 0xFFC084FC, 0xFF2DD4BF, 0xFFFB7185
    dd 0xFF60A5FA, 0xFFF97316, 0xFF6366F1, 0xFF4ADE80, 0xFFEC4899

section .bss
align 16
g_gl_ctxs:      resb MAX_CANVASES * GL_SIZE

; Lazily generated preset meshes (zero ELF disk footprint)
g_presets_ready: resd 1
alignb 16
g_torus_verts:  resd TORUS_TRIS * 9     ; 896 * 3 * 3 floats
g_torus_norms:  resd TORUS_TRIS * 9
g_torus_cols:   resd TORUS_TRIS * 3     ; 896 * 3 u32 BGRA
g_ico_verts:    resd ICO_TRIS * 9       ; 20 * 3 * 3 floats
g_ico_norms:    resd ICO_TRIS * 9
g_ico_cols:     resd ICO_TRIS * 3
; Scratch rotated normals buffer (max(TORUS_TRIS, ICO_TRIS) * 9 floats)
g_xform_norms:  resd TORUS_TRIS * 9

section .text

global webgl_init_canvas, webgl_clear, webgl_set_mvp, webgl_set_light
global webgl_set_wireframe, webgl_draw_triangles, webgl_draw_preset, webgl_reset

; ----------------------------------------------------------------------------
; Internal: _gl_get_ctx(edi=canvas_idx) -> rax = GLCtx* or 0 if out of range
; Preserves all registers except rax, r10.
; ----------------------------------------------------------------------------
_gl_get_ctx:
    cmp edi, MAX_CANVASES
    jae .bad
    mov eax, edi
    shl rax, 7                  ; * GL_SIZE (128)
    lea r10, [rel g_gl_ctxs]
    add rax, r10
    ret
.bad:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_sincos(xmm0=angle_f32) -> xmm0=sin, xmm1=cos
; Uses x87 fsincos for full precision with tiny code size.
; ----------------------------------------------------------------------------
_gl_sincos:
    sub rsp, 16
    movss [rsp], xmm0
    fld dword [rsp]
    fsincos                     ; st0=cos, st1=sin
    fstp dword [rsp + 4]
    fstp dword [rsp]
    movss xmm0, [rsp]           ; sin
    movss xmm1, [rsp + 4]       ; cos
    add rsp, 16
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_set_identity(rdi=mat16_ptr)
; ----------------------------------------------------------------------------
_gl_set_identity:
    xorps xmm0, xmm0
    movups [rdi], xmm0
    movups [rdi + 16], xmm0
    movups [rdi + 32], xmm0
    movups [rdi + 48], xmm0
    mov eax, 0x3F800000         ; 1.0f
    mov [rdi + 0], eax
    mov [rdi + 20], eax
    mov [rdi + 40], eax
    mov [rdi + 60], eax
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_ensure_zbuf(rdi=GLCtx*, esi=w, edx=h) -> rax = 0 ok, -1 err
; Ensures z-buffer has at least w*h float32 entries.
; ----------------------------------------------------------------------------
_gl_ensure_zbuf:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13d, edx

    cmp r12d, 1
    jl .fail
    cmp r13d, 1
    jl .fail

    mov eax, r12d
    imul rax, r13
    shl rax, 2                  ; needed bytes = w * h * 4
    add rax, 4095
    and rax, ~4095              ; page-aligned

    cmp qword [rbx + GL_ZBUF_PTR], 0
    je .alloc
    cmp rax, [rbx + GL_ZBUF_ALLOC]
    jbe .ok_dims

    ; Free smaller z-buffer and reallocate
    push rax
    mov rdi, [rbx + GL_ZBUF_PTR]
    mov rsi, [rbx + GL_ZBUF_ALLOC]
    call mem_free_pages
    pop rax
    mov qword [rbx + GL_ZBUF_PTR], 0
    mov qword [rbx + GL_ZBUF_ALLOC], 0

.alloc:
    push rax
    mov rdi, rax
    call mem_alloc_pages
    pop rcx
    test rax, rax
    jz .fail
    mov [rbx + GL_ZBUF_PTR], rax
    mov [rbx + GL_ZBUF_ALLOC], rcx

.ok_dims:
    mov [rbx + GL_WIDTH], r12d
    mov [rbx + GL_HEIGHT], r13d
    cmp dword [rbx + GL_INITED], 0
    jne .done
    ; Set default identity MVP & key light
    lea rdi, [rbx + GL_MVP]
    call _gl_set_identity
    mov eax, [rel f_def_lx]
    mov [rbx + GL_LIGHT + 0], eax
    mov eax, [rel f_def_ly]
    mov [rbx + GL_LIGHT + 4], eax
    mov eax, [rel f_def_lz]
    mov [rbx + GL_LIGHT + 8], eax
    mov dword [rbx + GL_LIGHT + 12], 0
    mov dword [rbx + GL_WIREFRAME], 0
    mov dword [rbx + GL_INITED], 1
.done:
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; webgl_init_canvas(edi=canvas_idx, esi=w, edx=h) -> rax = 0 ok, -1 err
; ============================================================================
webgl_init_canvas:
    push rbx
    push r12
    push r13
    sub rsp, 24                 ; 16-byte aligned; [rsp]=px, [rsp+8]=cw, [rsp+12]=ch

    mov r12d, esi
    mov r13d, edx
    call _gl_get_ctx
    test rax, rax
    jz .fail
    mov rbx, rax

    ; If w/h omitted, query canvas_get_info
    cmp r12d, 0
    jle .query_cv
    cmp r13d, 0
    jg .have_dims
.query_cv:
    mov qword [rsp], 0
    mov dword [rsp + 8], 0
    mov dword [rsp + 12], 0
    lea rsi, [rsp]
    lea rdx, [rsp + 8]
    lea rcx, [rsp + 12]
    call canvas_get_info
    test eax, eax
    jz .fail
    mov r12d, [rsp + 8]
    mov r13d, [rsp + 12]

.have_dims:
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    call _gl_ensure_zbuf
    test rax, rax
    js .fail
    xor eax, eax
    jmp .out
.fail:
    mov rax, -1
.out:
    add rsp, 24
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; webgl_reset() - Frees all Z-buffers and resets WebGL context table.
; ============================================================================
webgl_reset:
    push rbx
    push r12
    sub rsp, 8
    lea rbx, [rel g_gl_ctxs]
    xor r12d, r12d
.lp:
    cmp r12d, MAX_CANVASES
    jae .zero
    mov rdi, [rbx + GL_ZBUF_PTR]
    test rdi, rdi
    jz .next
    mov rsi, [rbx + GL_ZBUF_ALLOC]
    call mem_free_pages
.next:
    add rbx, GL_SIZE
    inc r12d
    jmp .lp
.zero:
    lea rdi, [rel g_gl_ctxs]
    mov esi, MAX_CANVASES * GL_SIZE
    call mem_zero
    add rsp, 8
    pop r12
    pop rbx
    ret

; ============================================================================
; webgl_clear(edi=canvas_idx, esi=bgra_color)
; Clears canvas pixels to bgra_color and Z-buffer to +1e9f via SSE2.
; ============================================================================
webgl_clear:
    push rbx
    push r12
    push r13
    sub rsp, 24                 ; [rsp]=pixels, [rsp+8]=cw, [rsp+12]=ch

    mov r12d, edi               ; canvas_idx
    mov r13d, esi               ; bgra_color

    call _gl_get_ctx
    test rax, rax
    jz .done
    mov rbx, rax

    mov edi, r12d
    lea rsi, [rsp]
    lea rdx, [rsp + 8]
    lea rcx, [rsp + 12]
    call canvas_get_info
    test eax, eax
    jz .done

    mov rdi, rbx
    mov esi, [rsp + 8]
    mov edx, [rsp + 12]
    call _gl_ensure_zbuf
    test rax, rax
    js .done

    ; total_px = cw * ch
    mov eax, [rsp + 8]
    imul eax, [rsp + 12]
    mov ecx, eax                ; total_px
    test ecx, ecx
    jle .done

    ; SSE2 fill BGRA pixels (4 pixels / 16 bytes per iter)
    mov rdi, [rsp]
    movd xmm0, r13d
    pshufd xmm0, xmm0, 0
    mov edx, ecx
    shr edx, 2
    test edx, edx
    jz .px_tail
.px_vec:
    movdqu [rdi], xmm0
    add rdi, 16
    dec edx
    jnz .px_vec
.px_tail:
    mov edx, ecx
    and edx, 3
    jz .clear_z
.px_sc:
    mov [rdi], r13d
    add rdi, 4
    dec edx
    jnz .px_sc

.clear_z:
    ; SSE2 fill Z-buffer with +1e9f (4 floats / 16 bytes per iter)
    mov rdi, [rbx + GL_ZBUF_PTR]
    movaps xmm1, [rel f_zfar_ps]
    mov edx, ecx
    shr edx, 2
    test edx, edx
    jz .z_tail
.z_vec:
    movaps [rdi], xmm1
    add rdi, 16
    dec edx
    jnz .z_vec
.z_tail:
    mov edx, ecx
    and edx, 3
    jz .done
.z_sc:
    movss [rdi], xmm1
    add rdi, 4
    dec edx
    jnz .z_sc

.done:
    add rsp, 24
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; webgl_set_mvp(edi=canvas_idx, rsi=mat16_f32_ptr)
; ============================================================================
webgl_set_mvp:
    test rsi, rsi
    jz .done
    call _gl_get_ctx
    test rax, rax
    jz .done
    movups xmm0, [rsi]
    movups xmm1, [rsi + 16]
    movups xmm2, [rsi + 32]
    movups xmm3, [rsi + 48]
    movups [rax + GL_MVP], xmm0
    movups [rax + GL_MVP + 16], xmm1
    movups [rax + GL_MVP + 32], xmm2
    movups [rax + GL_MVP + 48], xmm3
.done:
    ret

; ============================================================================
; webgl_set_light(edi=canvas_idx, rsi=dir3_f32_ptr)
; Normalizes direction vector and stores into GL_LIGHT.
; ============================================================================
webgl_set_light:
    test rsi, rsi
    jz .done
    call _gl_get_ctx
    test rax, rax
    jz .done
    movss xmm0, [rsi]
    movss xmm1, [rsi + 4]
    movss xmm2, [rsi + 8]
    movss xmm3, xmm0
    mulss xmm3, xmm3
    movss xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movss xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    ucomiss xmm3, [rel f_eps_wire]
    jbe .done
    movss xmm4, [rel f_one]
    divss xmm4, xmm3
    mulss xmm0, xmm4
    mulss xmm1, xmm4
    mulss xmm2, xmm4
    movss [rax + GL_LIGHT], xmm0
    movss [rax + GL_LIGHT + 4], xmm1
    movss [rax + GL_LIGHT + 8], xmm2
    mov dword [rax + GL_LIGHT + 12], 0
.done:
    ret

; ============================================================================
; webgl_set_wireframe(edi=canvas_idx, esi=flag)
; ============================================================================
webgl_set_wireframe:
    call _gl_get_ctx
    test rax, rax
    jz .done
    mov [rax + GL_WIREFRAME], esi
.done:
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_draw_line_z(rdi=pixels, rsi=zbuf, edx=w, ecx=h,
;   r8d=x0, r9d=y0, [rsp+8]=x1, [rsp+16]=y1, [rsp+24]=color_u32,
;   xmm0=z0_f32, xmm1=z1_f32)
; Depth-tested Bresenham line drawer for crisp 3D wireframe rendering.
; ----------------------------------------------------------------------------
_gl_draw_line_z:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40                 ; [rsp+0]=pixels, [rsp+8]=zbuf, [rsp+16]=w, [rsp+20]=h, [rsp+24]=col

    mov [rsp + 0], rdi
    mov [rsp + 8], rsi
    mov [rsp + 16], edx
    mov [rsp + 20], ecx
    mov eax, [rbp + 32]         ; color_u32
    mov [rsp + 24], eax

    mov r10d, r8d               ; x0
    mov r11d, r9d               ; y0
    mov r12d, [rbp + 16]        ; x1
    mov r13d, [rbp + 24]        ; y1

    ; dx = |x1 - x0|, sx = (x0 < x1) ? 1 : -1
    mov eax, r12d
    sub eax, r10d
    mov r14d, 1
    jge .dx_pos
    neg eax
    mov r14d, -1
.dx_pos:
    mov ebx, eax                ; ebx = dx

    ; dy = |y1 - y0|, sy = (y0 < y1) ? 1 : -1
    mov eax, r13d
    sub eax, r11d
    mov r15d, 1
    jge .dy_pos
    neg eax
    mov r15d, -1
.dy_pos:
    mov ecx, eax                ; ecx = dy

    ; steps = max(dx, dy)
    mov eax, ebx
    cmp eax, ecx
    jge .steps_ok
    mov eax, ecx
.steps_ok:
    cmp eax, 2048               ; guard against extreme offscreen segments
    jg .done
    ; z_step = (z1 - z0) / max(1, steps)
    subss xmm1, xmm0
    mov edx, eax
    test edx, edx
    jnz .div_steps
    mov edx, 1
.div_steps:
    cvtsi2ss xmm2, edx
    divss xmm1, xmm2            ; xmm1 = dz_step
    subss xmm0, [rel f_wire_bias] ; slight front bias for crisp edges

    ; err = dx - dy
    mov edi, ebx
    sub edi, ecx                ; edi = err
    mov esi, eax
    inc esi                     ; esi = remaining pixels (steps + 1)

.loop:
    ; Bounds check (0 <= x < w && 0 <= y < h)
    cmp r10d, 0
    jl .step
    cmp r10d, [rsp + 16]
    jge .step
    cmp r11d, 0
    jl .step
    cmp r11d, [rsp + 20]
    jge .step

    ; idx = y * w + x
    mov eax, r11d
    imul eax, [rsp + 16]
    add eax, r10d
    movsxd rax, eax
    mov r8, [rsp + 8]           ; zbuf
    comiss xmm0, [r8 + rax * 4]
    jae .step
    movss [r8 + rax * 4], xmm0
    mov r9, [rsp + 0]           ; pixels
    mov edx, [rsp + 24]
    mov [r9 + rax * 4], edx

.step:
    dec esi
    jz .done
    addss xmm0, xmm1            ; z += dz_step
    ; e2 = 2 * err
    lea eax, [edi + edi]
    ; if e2 > -dy: err -= dy; x += sx
    mov edx, ecx
    neg edx
    cmp eax, edx
    jle .chk_y
    sub edi, ecx
    add r10d, r14d
.chk_y:
    ; if e2 < dx: err += dx; y += sy
    cmp eax, ebx
    jge .loop
    add edi, ebx
    add r11d, r15d
    jmp .loop

.done:
    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; webgl_draw_triangles(edi=canvas_idx, rsi=verts_f32, rdx=norms_f32,
;                      rcx=cols_u32, r8d=tri_count) -> eax = drawn_tris
; ============================================================================
; Stack frame layout (rbp-relative, callee-saved at rbp-8..rbp-40):
;   [rbp - 48]  = GLCtx*
;   [rbp - 56]  = pixels*
;   [rbp - 64]  = zbuf*
;   [rbp - 72]  = verts_f32*
;   [rbp - 80]  = norms_f32*
;   [rbp - 88]  = cols_u32*
;   [rbp - 92]  = tri_count
;   [rbp - 96]  = drawn_tris
;   [rbp - 100] = width (i32)
;   [rbp - 104] = height (i32)
;   [rbp - 108] = width_f32 * 0.5
;   [rbp - 112] = height_f32 * 0.5
;   [rbp - 116] = half_x (f32)
;   [rbp - 120] = half_y (f32)
;   [rbp - 124] = wireframe
;   [rbp - 128] = cur_tri_idx
;   [rbp - 144] = H_vec (float32[4]: half-vector normalize(L + (0,0,1)))
;   ; Per-triangle projected vertices (3 verts):
;   [rbp - 160] = sx[0..2] (12 bytes) + pad
;   [rbp - 176] = sy[0..2] (12 bytes) + pad
;   [rbp - 192] = sz[0..2] (12 bytes) + pad
;   ; Per-triangle lit vertex attributes [z, B, G, R] x 3 (48 bytes, 16-byte aligned):
;   [rbp - 208] = attr2 [z2, B2, G2, R2]
;   [rbp - 224] = attr1 [z1, B1, G1, R1]
;   [rbp - 240] = attr0 [z0, B0, G0, R0]
;   ; Rasterizer increments (16-byte aligned):
;   [rbp - 256] = dw_dx [dx0, dx1, dx2, 0]
;   [rbp - 272] = dw_dy [dy0, dy1, dy2, 0]
;   [rbp - 288] = dattr_dx [dz_dx, dB_dx, dG_dx, dR_dx]
;   [rbp - 304] = dattr_dy [dz_dy, dB_dy, dG_dy, dR_dy]
;   [rbp - 320] = w_row [w0, w1, w2, 0]
;   [rbp - 336] = attr_row [z, B, G, R]
;   [rbp - 352] = flat_normal (float32[4], used if norms_f32 == NULL)
;   [rbp - 360] = min_x (i32), max_x (i32)
;   [rbp - 368] = min_y (i32), max_y (i32)
webgl_draw_triangles:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 344                ; total below rbp = 384 (16-byte aligned!)

    test rsi, rsi
    jz .ret_zero
    test r8d, r8d
    jle .ret_zero

    mov [rbp - 72], rsi         ; verts_f32
    mov [rbp - 80], rdx         ; norms_f32
    mov [rbp - 88], rcx         ; cols_u32
    mov [rbp - 92], r8d         ; tri_count
    mov dword [rbp - 96], 0     ; drawn_tris = 0

    mov r12d, edi               ; canvas_idx
    call _gl_get_ctx
    test rax, rax
    jz .ret_zero
    mov [rbp - 48], rax
    mov rbx, rax

    ; Query live canvas pixel buffer
    mov edi, r12d
    lea rsi, [rbp - 56]         ; &pixels
    lea rdx, [rbp - 100]        ; &width
    lea rcx, [rbp - 104]        ; &height
    call canvas_get_info
    test eax, eax
    jz .ret_zero
    cmp qword [rbp - 56], 0
    je .ret_zero

    mov rdi, rbx
    mov esi, [rbp - 100]
    mov edx, [rbp - 104]
    call _gl_ensure_zbuf
    test rax, rax
    js .ret_zero

    mov rax, [rbx + GL_ZBUF_PTR]
    mov [rbp - 64], rax
    mov eax, [rbx + GL_WIREFRAME]
    mov [rbp - 124], eax

    ; Precompute half_w, half_h (f32)
    cvtsi2ss xmm0, dword [rbp - 100]
    mulss xmm0, [rel f_half]
    movss [rbp - 108], xmm0
    cvtsi2ss xmm0, dword [rbp - 104]
    mulss xmm0, [rel f_half]
    movss [rbp - 112], xmm0

    ; Precompute Blinn-Phong half-vector H = normalize(L + (0, 0, 1))
    movss xmm0, [rbx + GL_LIGHT + 0]
    movss xmm1, [rbx + GL_LIGHT + 4]
    movss xmm2, [rbx + GL_LIGHT + 8]
    addss xmm2, [rel f_one]
    movss xmm3, xmm0
    mulss xmm3, xmm3
    movss xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movss xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    movss xmm4, [rel f_one]
    divss xmm4, xmm3
    mulss xmm0, xmm4
    mulss xmm1, xmm4
    mulss xmm2, xmm4
    movss [rbp - 144], xmm0
    movss [rbp - 140], xmm1
    movss [rbp - 136], xmm2
    mov dword [rbp - 132], 0

    mov dword [rbp - 128], 0    ; cur_tri = 0

.tri_loop:
    mov eax, [rbp - 128]
    cmp eax, [rbp - 92]
    jge .all_done

    ; r12 = verts ptr for this triangle (tri * 36)
    imul eax, 36
    mov r12, [rbp - 72]
    add r12, rax

    ; Transform 3 vertices through GL_MVP (row-major 4x4)
    mov rbx, [rbp - 48]
    lea r13, [rbx + GL_MVP]
    xor ecx, ecx                ; v = 0, 1, 2
.xform_v:
    ; Load (x, y, z)
    imul eax, ecx, 12
    movss xmm0, [r12 + rax + 0] ; x
    movss xmm1, [r12 + rax + 4] ; y
    movss xmm2, [r12 + rax + 8] ; z

    ; cw = M[12]*x + M[13]*y + M[14]*z + M[15]
    movss xmm6, [r13 + 48]
    mulss xmm6, xmm0
    movss xmm7, [r13 + 52]
    mulss xmm7, xmm1
    addss xmm6, xmm7
    movss xmm7, [r13 + 56]
    mulss xmm7, xmm2
    addss xmm6, xmm7
    addss xmm6, [r13 + 60]
    ucomiss xmm6, [rel f_eps_w]
    jbe .next_tri               ; behind near plane -> reject

    movss xmm7, [rel f_one]
    divss xmm7, xmm6            ; xmm7 = inv_w

    ; cx = M[0]*x + M[1]*y + M[2]*z + M[3]
    movss xmm3, [r13 + 0]
    mulss xmm3, xmm0
    movss xmm4, [r13 + 4]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r13 + 8]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    addss xmm3, [r13 + 12]
    mulss xmm3, xmm7            ; ndc_x
    addss xmm3, [rel f_one]
    mulss xmm3, [rbp - 108]     ; sx = (ndc_x + 1) * half_w
    movss [rbp - 160 + rcx * 4], xmm3

    ; cy = M[4]*x + M[5]*y + M[6]*z + M[7]
    movss xmm3, [r13 + 16]
    mulss xmm3, xmm0
    movss xmm4, [r13 + 20]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r13 + 24]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    addss xmm3, [r13 + 28]
    mulss xmm3, xmm7            ; ndc_y
    movss xmm4, [rel f_one]
    subss xmm4, xmm3            ; 1 - ndc_y
    mulss xmm4, [rbp - 112]     ; sy = (1 - ndc_y) * half_h
    movss [rbp - 176 + rcx * 4], xmm4

    ; cz = M[8]*x + M[9]*y + M[10]*z + M[11]
    movss xmm3, [r13 + 32]
    mulss xmm3, xmm0
    movss xmm4, [r13 + 36]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r13 + 40]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    addss xmm3, [r13 + 44]
    mulss xmm3, xmm7            ; sz = ndc_z
    movss [rbp - 192 + rcx * 4], xmm3

    inc ecx
    cmp ecx, 3
    jb .xform_v

    ; Compute signed 2x screen area for front-facing CCW in Y-down screen space:
    ; area = (y1 - y0)*(x2 - x0) + (x0 - x1)*(y2 - y0)
    movss xmm0, [rbp - 160]     ; x0
    movss xmm1, [rbp - 160 + 4] ; x1
    movss xmm2, [rbp - 160 + 8] ; x2
    movss xmm3, [rbp - 176]     ; y0
    movss xmm4, [rbp - 176 + 4] ; y1
    movss xmm5, [rbp - 176 + 8] ; y2

    movss xmm6, xmm4
    subss xmm6, xmm3            ; y1 - y0
    movss xmm7, xmm2
    subss xmm7, xmm0            ; x2 - x0
    mulss xmm6, xmm7

    movss xmm7, xmm0
    subss xmm7, xmm1            ; x0 - x1
    movss xmm8, xmm5
    subss xmm8, xmm3            ; y2 - y0
    mulss xmm7, xmm8
    addss xmm6, xmm7            ; xmm6 = area

    cmp dword [rbp - 124], 0
    jne .wireframe_path

    ; Solid backface culling: skip if area <= 0.01f
    ucomiss xmm6, [rel f_eps_area]
    jbe .next_tri

    ; Compute flat normal fallback if norms_f32 == NULL
    cmp qword [rbp - 80], 0
    jne .shade_verts
    ; e1 = v1 - v0, e2 = v2 - v0, N = normalize(e1 x e2)
    movss xmm8,  [r12 + 12]
    subss xmm8,  [r12 + 0]      ; e1x
    movss xmm9,  [r12 + 16]
    subss xmm9,  [r12 + 4]      ; e1y
    movss xmm10, [r12 + 20]
    subss xmm10, [r12 + 8]      ; e1z
    movss xmm11, [r12 + 24]
    subss xmm11, [r12 + 0]      ; e2x
    movss xmm12, [r12 + 28]
    subss xmm12, [r12 + 4]      ; e2y
    movss xmm13, [r12 + 32]
    subss xmm13, [r12 + 8]      ; e2z
    ; nx = e1y*e2z - e1z*e2y
    movss xmm0, xmm9
    mulss xmm0, xmm13
    movss xmm1, xmm10
    mulss xmm1, xmm12
    subss xmm0, xmm1
    ; ny = e1z*e2x - e1x*e2z
    movss xmm1, xmm10
    mulss xmm1, xmm11
    movss xmm2, xmm8
    mulss xmm2, xmm13
    subss xmm1, xmm2
    ; nz = e1x*e2y - e1y*e2x
    movss xmm2, xmm8
    mulss xmm2, xmm12
    movss xmm3, xmm9
    mulss xmm3, xmm11
    subss xmm2, xmm3
    ; normalize
    movss xmm3, xmm0
    mulss xmm3, xmm3
    movss xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movss xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    ucomiss xmm3, [rel f_eps_wire]
    jbe .flat_def
    movss xmm4, [rel f_one]
    divss xmm4, xmm3
    mulss xmm0, xmm4
    mulss xmm1, xmm4
    mulss xmm2, xmm4
    jmp .flat_store
.flat_def:
    xorps xmm0, xmm0
    xorps xmm1, xmm1
    movss xmm2, [rel f_one]
.flat_store:
    movss [rbp - 352], xmm0
    movss [rbp - 348], xmm1
    movss [rbp - 344], xmm2

.shade_verts:
    ; Save inv_area = 1.0f / area in xmm15
    movss xmm15, [rel f_one]
    divss xmm15, xmm6

    ; Compute per-vertex Blinn-Phong + rim lit [z, B, G, R] into attr0/attr1/attr2
    mov rbx, [rbp - 48]
    xor ecx, ecx                ; v = 0..2
.shade_v_lp:
    ; Fetch vertex normal -> xmm0=nx, xmm1=ny, xmm2=nz
    mov r13, [rbp - 80]
    test r13, r13
    jz .use_flat_n
    mov eax, [rbp - 128]
    imul eax, 36
    imul edx, ecx, 12
    add eax, edx
    movss xmm0, [r13 + rax + 0]
    movss xmm1, [r13 + rax + 4]
    movss xmm2, [r13 + rax + 8]
    jmp .have_n
.use_flat_n:
    movss xmm0, [rbp - 352]
    movss xmm1, [rbp - 348]
    movss xmm2, [rbp - 344]
.have_n:
    ; diff = max(0, dot(N, L))
    movss xmm3, xmm0
    mulss xmm3, [rbx + GL_LIGHT + 0]
    movss xmm4, xmm1
    mulss xmm4, [rbx + GL_LIGHT + 4]
    addss xmm3, xmm4
    movss xmm4, xmm2
    mulss xmm4, [rbx + GL_LIGHT + 8]
    addss xmm3, xmm4
    maxss xmm3, [rel f_zero]    ; xmm3 = diff

    ; spec = max(0, dot(N, H))^16
    movss xmm4, xmm0
    mulss xmm4, [rbp - 144]
    movss xmm5, xmm1
    mulss xmm5, [rbp - 140]
    addss xmm4, xmm5
    movss xmm5, xmm2
    mulss xmm5, [rbp - 136]
    addss xmm4, xmm5
    maxss xmm4, [rel f_zero]
    mulss xmm4, xmm4            ; ^2
    mulss xmm4, xmm4            ; ^4
    mulss xmm4, xmm4            ; ^8
    mulss xmm4, xmm4            ; ^16 -> xmm4 = spec

    ; amb = 0.22 + 0.12 * max(0, -ny)
    xorps xmm5, xmm5
    subss xmm5, xmm1            ; -ny
    maxss xmm5, [rel f_zero]
    mulss xmm5, [rel f_amb_hemi]
    addss xmm5, [rel f_amb_base]
    ; illum = amb + 0.78 * diff
    mulss xmm3, [rel f_diff_k]
    addss xmm3, xmm5            ; xmm3 = illum

    ; rim = (1.0 - max(0, nz))^2 * 0.28
    movss xmm5, xmm2
    maxss xmm5, [rel f_zero]
    movss xmm7, [rel f_one]
    subss xmm7, xmm5
    mulss xmm7, xmm7
    mulss xmm7, [rel f_rim_k]   ; xmm7 = rim

    ; Fetch base color (0xAARRGGBB -> B=bits0..7, G=8..15, R=16..23)
    mov eax, 0xFF38BDF8         ; default cyan
    mov r14, [rbp - 88]
    test r14, r14
    jz .have_col
    mov edx, [rbp - 128]
    lea edx, [edx + edx * 2]    ; tri * 3
    add edx, ecx
    mov eax, [r14 + rdx * 4]
.have_col:
    ; B_lit = clamp(B * illum + 255*(spec*0.62 + rim*0.65), 0, 255)
    mov edx, eax
    and edx, 0xFF
    cvtsi2ss xmm8, edx
    mulss xmm8, xmm3
    movss xmm9, xmm4
    mulss xmm9, [rel f_spec_b]
    movss xmm10, xmm7
    mulss xmm10, [rel f_rim_b]
    addss xmm9, xmm10
    mulss xmm9, [rel f_255]
    addss xmm8, xmm9
    maxss xmm8, [rel f_zero]
    minss xmm8, [rel f_255]

    ; G_lit
    mov edx, eax
    shr edx, 8
    and edx, 0xFF
    cvtsi2ss xmm9, edx
    mulss xmm9, xmm3
    movss xmm10, xmm4
    mulss xmm10, [rel f_spec_g]
    movss xmm11, xmm7
    mulss xmm11, [rel f_rim_g]
    addss xmm10, xmm11
    mulss xmm10, [rel f_255]
    addss xmm9, xmm10
    maxss xmm9, [rel f_zero]
    minss xmm9, [rel f_255]

    ; R_lit
    mov edx, eax
    shr edx, 16
    and edx, 0xFF
    cvtsi2ss xmm10, edx
    mulss xmm10, xmm3
    movss xmm11, xmm4
    mulss xmm11, [rel f_spec_r]
    movss xmm12, xmm7
    mulss xmm12, [rel f_rim_r]
    addss xmm11, xmm12
    mulss xmm11, [rel f_255]
    addss xmm10, xmm11
    maxss xmm10, [rel f_zero]
    minss xmm10, [rel f_255]

    ; Store attr[v] = [sz[v], B_lit, G_lit, R_lit] at [rbp - 240 + v*16]
    shl ecx, 4
    lea r14, [rbp - 240]
    add r14, rcx
    shr ecx, 4
    mov eax, [rbp - 192 + rcx * 4]
    mov [r14 + 0], eax
    movss [r14 + 4], xmm8
    movss [r14 + 8], xmm9
    movss [r14 + 12], xmm10

    inc ecx
    cmp ecx, 3
    jb .shade_v_lp

    ; Compute clipped integer bounding box [min_x..max_x] x [min_y..max_y]
    movss xmm0, [rbp - 160]     ; x0
    movss xmm1, [rbp - 160 + 4] ; x1
    movss xmm2, [rbp - 160 + 8] ; x2
    movss xmm3, xmm0
    minss xmm3, xmm1
    minss xmm3, xmm2            ; min_x_f
    movss xmm4, xmm0
    maxss xmm4, xmm1
    maxss xmm4, xmm2            ; max_x_f

    cvttss2si eax, xmm3
    dec eax
    cmp eax, 0
    jge .minx_ok
    xor eax, eax
.minx_ok:
    mov [rbp - 360], eax        ; min_x

    cvttss2si edx, xmm4
    inc edx
    mov ecx, [rbp - 100]
    dec ecx
    cmp edx, ecx
    jle .maxx_ok
    mov edx, ecx
.maxx_ok:
    cmp eax, edx
    jg .next_tri
    mov [rbp - 356], edx        ; max_x

    movss xmm3, [rbp - 176]     ; y0
    movss xmm4, [rbp - 176 + 4] ; y1
    movss xmm5, [rbp - 176 + 8] ; y2
    movss xmm6, xmm3
    minss xmm6, xmm4
    minss xmm6, xmm5            ; min_y_f
    movss xmm7, xmm3
    maxss xmm7, xmm4
    maxss xmm7, xmm5            ; max_y_f

    cvttss2si eax, xmm6
    dec eax
    cmp eax, 0
    jge .miny_ok
    xor eax, eax
.miny_ok:
    mov [rbp - 368], eax        ; min_y

    cvttss2si edx, xmm7
    inc edx
    mov ecx, [rbp - 104]
    dec ecx
    cmp edx, ecx
    jle .maxy_ok
    mov edx, ecx
.maxy_ok:
    cmp eax, edx
    jg .next_tri
    mov [rbp - 364], edx        ; max_y

    ; Count this visible front-facing triangle
    inc dword [rbp - 96]

    ; Normalized edge step vectors (multiplied by inv_area in xmm15):
    ;   dx0 = (y2 - y1) * inv_area,  dy0 = (x1 - x2) * inv_area
    ;   dx1 = (y0 - y2) * inv_area,  dy1 = (x2 - x0) * inv_area
    ;   dx2 = (y1 - y0) * inv_area,  dy2 = (x0 - x1) * inv_area
    ; (xmm0=x0, xmm1=x1, xmm2=x2, xmm3=y0, xmm4=y1, xmm5=y2)
    movss xmm6, xmm5
    subss xmm6, xmm4
    mulss xmm6, xmm15           ; dx0
    movss [rbp - 256 + 0], xmm6

    movss xmm6, xmm3
    subss xmm6, xmm5
    mulss xmm6, xmm15           ; dx1
    movss [rbp - 256 + 4], xmm6

    movss xmm6, xmm4
    subss xmm6, xmm3
    mulss xmm6, xmm15           ; dx2
    movss [rbp - 256 + 8], xmm6
    mov dword [rbp - 256 + 12], 0

    movss xmm6, xmm1
    subss xmm6, xmm2
    mulss xmm6, xmm15           ; dy0
    movss [rbp - 272 + 0], xmm6

    movss xmm6, xmm2
    subss xmm6, xmm0
    mulss xmm6, xmm15           ; dy1
    movss [rbp - 272 + 4], xmm6

    movss xmm6, xmm0
    subss xmm6, xmm1
    mulss xmm6, xmm15           ; dy2
    movss [rbp - 272 + 8], xmm6
    mov dword [rbp - 272 + 12], 0

    ; Initial pixel center (px0 = min_x + 0.5, py0 = min_y + 0.5)
    cvtsi2ss xmm8, dword [rbp - 360]
    addss xmm8, [rel f_half]    ; px0
    cvtsi2ss xmm9, dword [rbp - 368]
    addss xmm9, [rel f_half]    ; py0

    ; w0_row = dx0*(px0 - x1) + dy0*(py0 - y1)
    movss xmm6, xmm8
    subss xmm6, xmm1
    mulss xmm6, [rbp - 256 + 0]
    movss xmm7, xmm9
    subss xmm7, xmm4
    mulss xmm7, [rbp - 272 + 0]
    addss xmm6, xmm7
    movss [rbp - 320 + 0], xmm6

    ; w1_row = dx1*(px0 - x2) + dy1*(py0 - y2)
    movss xmm6, xmm8
    subss xmm6, xmm2
    mulss xmm6, [rbp - 256 + 4]
    movss xmm7, xmm9
    subss xmm7, xmm5
    mulss xmm7, [rbp - 272 + 4]
    addss xmm6, xmm7
    movss [rbp - 320 + 4], xmm6

    ; w2_row = dx2*(px0 - x0) + dy2*(py0 - y0)
    movss xmm6, xmm8
    subss xmm6, xmm0
    mulss xmm6, [rbp - 256 + 8]
    movss xmm7, xmm9
    subss xmm7, xmm3
    mulss xmm7, [rbp - 272 + 8]
    addss xmm6, xmm7
    movss [rbp - 320 + 8], xmm6
    mov dword [rbp - 320 + 12], 0

    ; Precompute attribute gradients:
    ;   dattr_dx = dx0*attr0 + dx1*attr1 + dx2*attr2
    ;   dattr_dy = dy0*attr0 + dy1*attr1 + dy2*attr2
    ;   attr_row = w0*attr0  + w1*attr1  + w2*attr2
    movups xmm10, [rbp - 240]   ; attr0
    movups xmm11, [rbp - 224]   ; attr1
    movups xmm12, [rbp - 208]   ; attr2

    ; dattr_dx -> xmm13
    movss xmm0, [rbp - 256 + 0]
    shufps xmm0, xmm0, 0
    mulps xmm0, xmm10
    movss xmm1, [rbp - 256 + 4]
    shufps xmm1, xmm1, 0
    mulps xmm1, xmm11
    addps xmm0, xmm1
    movss xmm2, [rbp - 256 + 8]
    shufps xmm2, xmm2, 0
    mulps xmm2, xmm12
    addps xmm0, xmm2
    movups [rbp - 288], xmm0

    ; dattr_dy -> xmm14
    movss xmm0, [rbp - 272 + 0]
    shufps xmm0, xmm0, 0
    mulps xmm0, xmm10
    movss xmm1, [rbp - 272 + 4]
    shufps xmm1, xmm1, 0
    mulps xmm1, xmm11
    addps xmm0, xmm1
    movss xmm2, [rbp - 272 + 8]
    shufps xmm2, xmm2, 0
    mulps xmm2, xmm12
    addps xmm0, xmm2
    movups [rbp - 304], xmm0

    ; attr_row -> [rbp - 336]
    movss xmm0, [rbp - 320 + 0]
    shufps xmm0, xmm0, 0
    mulps xmm0, xmm10
    movss xmm1, [rbp - 320 + 4]
    shufps xmm1, xmm1, 0
    mulps xmm1, xmm11
    addps xmm0, xmm1
    movss xmm2, [rbp - 320 + 8]
    shufps xmm2, xmm2, 0
    mulps xmm2, xmm12
    addps xmm0, xmm2
    movups [rbp - 336], xmm0

    ; Hot SSE2 Triangle Scanline Loop!
    ; Register assignments:
    ;   xmm8  = w_row       xmm9  = attr_row
    ;   xmm10 = dw_dx       xmm11 = dw_dy
    ;   xmm12 = dattr_dx    xmm13 = dattr_dy
    ;   r8    = px_row_ptr  r9    = z_row_ptr
    ;   r10   = row_stride_bytes (width * 4)
    ;   r11d  = span_len (max_x - min_x + 1)
    ;   r14d  = rows_remaining (max_y - min_y + 1)
    movups xmm8,  [rbp - 320]
    movups xmm9,  [rbp - 336]
    movups xmm10, [rbp - 256]
    movups xmm11, [rbp - 272]
    movups xmm12, [rbp - 288]
    movups xmm13, [rbp - 304]

    mov eax, [rbp - 368]        ; min_y
    imul eax, [rbp - 100]       ; min_y * width
    add eax, [rbp - 360]        ; + min_x
    movsxd rax, eax
    shl rax, 2                  ; byte offset
    mov r8, [rbp - 56]
    add r8, rax
    mov r9, [rbp - 64]
    add r9, rax

    mov r10d, [rbp - 100]
    shl r10, 2                  ; stride bytes

    mov r11d, [rbp - 356]
    sub r11d, [rbp - 360]
    inc r11d                    ; span_len >= 1

    mov r14d, [rbp - 364]
    sub r14d, [rbp - 368]
    inc r14d                    ; row_count >= 1

.row_lp:
    movaps xmm0, xmm8           ; w = w_row
    movaps xmm1, xmm9           ; attr = attr_row
    mov rdi, r8                 ; px_ptr
    mov rsi, r9                 ; z_ptr
    mov ecx, r11d               ; x_count

.px_lp:
    movmskps eax, xmm0          ; sign bits of [w0, w1, w2, 0]
    test eax, 7                 ; all 3 >= 0 iff bits 0..2 == 0
    jnz .px_skip
    comiss xmm1, [rsi]          ; compare z (lane 0) vs zbuf
    jae .px_skip
    movss [rsi], xmm1           ; update zbuf
    cvttps2dq xmm2, xmm1        ; [iz, iB, iG, iR]
    packssdw xmm2, xmm2
    packuswb xmm2, xmm2         ; bytes [iz, B, G, R, ...]
    movd eax, xmm2
    shr eax, 8                  ; [B, G, R, 0]
    or eax, 0xFF000000          ; 0xFF_RR_GG_BB (BGRA in memory)
    mov [rdi], eax
.px_skip:
    addps xmm0, xmm10           ; w += dw_dx
    addps xmm1, xmm12           ; attr += dattr_dx
    add rdi, 4
    add rsi, 4
    dec ecx
    jnz .px_lp

    addps xmm8, xmm11           ; w_row += dw_dy
    addps xmm9, xmm13           ; attr_row += dattr_dy
    add r8, r10
    add r9, r10
    dec r14d
    jnz .row_lp
    jmp .next_tri

.wireframe_path:
    ; Skip only degenerate triangles in wireframe mode
    movss xmm7, xmm6
    andps xmm7, [rel f_abs_mask]
    ucomiss xmm7, [rel f_eps_wire]
    jbe .next_tri

    inc dword [rbp - 96]

    ; Pick bright wireframe edge color from cols_u32 (or neon cyan)
    mov r14d, 0xFF38BDF8
    mov r13, [rbp - 88]
    test r13, r13
    jz .wf_draw
    mov eax, [rbp - 128]
    lea eax, [eax + eax * 2]
    mov r14d, [r13 + rax * 4]
    or r14d, 0xFF202020         ; keep wireframe bright and crisp

.wf_draw:
    ; Convert screen coords to ints: (ix0,iy0), (ix1,iy1), (ix2,iy2)
    cvttss2si r12d, dword [rbp - 160 + 0]   ; ix0
    cvttss2si r13d, dword [rbp - 176 + 0]   ; iy0
    cvttss2si ebx,  dword [rbp - 160 + 4]   ; ix1
    cvttss2si r15d, dword [rbp - 176 + 4]   ; iy1

    ; Edge 0 -> 1
    sub rsp, 32
    mov [rsp + 0], rbx
    mov [rsp + 8], r15
    mov [rsp + 16], r14
    mov rdi, [rbp - 56]
    mov rsi, [rbp - 64]
    mov edx, [rbp - 100]
    mov ecx, [rbp - 104]
    mov r8d, r12d
    mov r9d, r13d
    movss xmm0, [rbp - 192 + 0]
    movss xmm1, [rbp - 192 + 4]
    call _gl_draw_line_z
    add rsp, 32

    ; Edge 1 -> 2
    cvttss2si r10d, dword [rbp - 160 + 8]   ; ix2
    cvttss2si r11d, dword [rbp - 176 + 8]   ; iy2
    sub rsp, 32
    mov [rsp + 0], r10
    mov [rsp + 8], r11
    mov [rsp + 16], r14
    mov rdi, [rbp - 56]
    mov rsi, [rbp - 64]
    mov edx, [rbp - 100]
    mov ecx, [rbp - 104]
    mov r8d, ebx
    mov r9d, r15d
    movss xmm0, [rbp - 192 + 4]
    movss xmm1, [rbp - 192 + 8]
    call _gl_draw_line_z
    add rsp, 32

    ; Edge 2 -> 0
    cvttss2si r10d, dword [rbp - 160 + 8]
    cvttss2si r11d, dword [rbp - 176 + 8]
    sub rsp, 32
    mov [rsp + 0], r12
    mov [rsp + 8], r13
    mov [rsp + 16], r14
    mov rdi, [rbp - 56]
    mov rsi, [rbp - 64]
    mov edx, [rbp - 100]
    mov ecx, [rbp - 104]
    mov r8d, r10d
    mov r9d, r11d
    movss xmm0, [rbp - 192 + 8]
    movss xmm1, [rbp - 192 + 0]
    call _gl_draw_line_z
    add rsp, 32

.next_tri:
    inc dword [rbp - 128]
    jmp .tri_loop

.all_done:
    mov eax, [rbp - 96]
    jmp .ret_out
.ret_zero:
    xor eax, eax
.ret_out:
    add rsp, 344
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_torus_vertex(edi=u, esi=v, rdx=out_pos3, rcx=out_norm3, r8=out_col_ptr)
; Computes smooth Torus position, analytical outward normal, and iridescent color.
; ----------------------------------------------------------------------------
_gl_torus_vertex:
    push rbx
    push r12
    push r13
    sub rsp, 32                 ; [rsp+0]=theta, [rsp+4]=phi, [rsp+8]=sth, [rsp+12]=cth, [rsp+16]=sphi, [rsp+20]=cphi

    mov rbx, rdx                ; out_pos3
    mov r12, rcx                ; out_norm3
    mov r13, r8                 ; out_col_ptr

    ; theta = 2*pi * (u % TORUS_U) / TORUS_U
    mov eax, edi
    xor edx, edx
    mov ecx, TORUS_U
    div ecx
    cvtsi2ss xmm0, edx
    mulss xmm0, [rel f_two_pi]
    mov eax, TORUS_U
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    movss [rsp + 0], xmm0       ; theta
    call _gl_sincos
    movss [rsp + 8], xmm0       ; sin(theta)
    movss [rsp + 12], xmm1      ; cos(theta)

    ; phi = 2*pi * (v % TORUS_V) / TORUS_V
    mov eax, esi
    xor edx, edx
    mov ecx, TORUS_V
    div ecx
    cvtsi2ss xmm0, edx
    mulss xmm0, [rel f_two_pi]
    mov eax, TORUS_V
    cvtsi2ss xmm1, eax
    divss xmm0, xmm1
    movss [rsp + 4], xmm0       ; phi
    call _gl_sincos
    movss [rsp + 16], xmm0      ; sin(phi)
    movss [rsp + 20], xmm1      ; cos(phi)

    ; rad = R + r * cos(phi)
    movss xmm2, [rel f_torus_r]
    mulss xmm2, [rsp + 20]
    addss xmm2, [rel f_torus_R]

    ; pos = (rad * cth, r * sphi, rad * sth)
    movss xmm3, xmm2
    mulss xmm3, [rsp + 12]
    movss [rbx + 0], xmm3
    movss xmm3, [rel f_torus_r]
    mulss xmm3, [rsp + 16]
    movss [rbx + 4], xmm3
    movss xmm3, xmm2
    mulss xmm3, [rsp + 8]
    movss [rbx + 8], xmm3

    ; norm = (cphi * cth, sphi, cphi * sth)
    movss xmm3, [rsp + 20]
    mulss xmm3, [rsp + 12]
    movss [r12 + 0], xmm3
    movss xmm3, [rsp + 16]
    movss [r12 + 4], xmm3
    movss xmm3, [rsp + 20]
    mulss xmm3, [rsp + 8]
    movss [r12 + 8], xmm3

    ; Iridescent cyberpunk color from theta + 0.5*phi
    movss xmm4, [rsp + 4]
    mulss xmm4, [rel f_half]
    addss xmm4, [rsp + 0]       ; angle = theta + 0.5*phi

    ; R = 128 + 110*sin(angle)
    movss xmm0, xmm4
    call _gl_sincos
    mulss xmm0, [rel f_c_110]
    addss xmm0, [rel f_c_128]
    cvttss2si eax, xmm0
    cmp eax, 0
    jge .r_lo
    xor eax, eax
.r_lo:
    cmp eax, 255
    jle .r_hi
    mov eax, 255
.r_hi:
    mov [rsp + 24], eax         ; R

    ; G = 135 + 100*sin(angle + 2.0944)
    movss xmm0, [rsp + 4]
    mulss xmm0, [rel f_half]
    addss xmm0, [rsp + 0]
    addss xmm0, [rel f_ph_g]
    call _gl_sincos
    mulss xmm0, [rel f_c_100]
    addss xmm0, [rel f_c_135]
    cvttss2si eax, xmm0
    cmp eax, 0
    jge .g_lo
    xor eax, eax
.g_lo:
    cmp eax, 255
    jle .g_hi
    mov eax, 255
.g_hi:
    mov [rsp + 28], eax         ; G

    ; B = 185 + 70*sin(theta + 4.1888)
    movss xmm0, [rsp + 0]
    addss xmm0, [rel f_ph_b]
    call _gl_sincos
    mulss xmm0, [rel f_c_70]
    addss xmm0, [rel f_c_185]
    cvttss2si eax, xmm0
    cmp eax, 0
    jge .b_lo
    xor eax, eax
.b_lo:
    cmp eax, 255
    jle .b_hi
    mov eax, 255
.b_hi:
    ; Pack 0xFF_RR_GG_BB
    mov ecx, 0xFF
    shl ecx, 8
    or ecx, [rsp + 24]
    shl ecx, 8
    or ecx, [rsp + 28]
    shl ecx, 8
    or ecx, eax
    mov [r13], ecx

    add rsp, 32
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_init_presets() - Lazily builds Torus (896 tris) & Ico (20 tris)
; ----------------------------------------------------------------------------
_gl_init_presets:
    cmp dword [rel g_presets_ready], 0
    jne .ret_fast

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 136                ; 4 quad corners: pos(48), norm(48), col(16) + scratch

    ; 1. Build Torus (28 x 16 quads = 896 triangles)
    xor r12d, r12d              ; tri_idx = 0
    xor r13d, r13d              ; u = 0..TORUS_U-1
.tu_lp:
    cmp r13d, TORUS_U
    jae .build_ico
    xor r14d, r14d              ; v = 0..TORUS_V-1
.tv_lp:
    cmp r14d, TORUS_V
    jae .tu_next

    ; Compute 4 corners of quad:
    ;   c0=(u, v), c1=(u, v+1), c2=(u+1, v+1), c3=(u+1, v)
    ;   pos at [rsp+0..47], norm at [rsp+48..95], col at [rsp+96..111]
    mov edi, r13d
    mov esi, r14d
    lea rdx, [rsp + 0]
    lea rcx, [rsp + 48]
    lea r8,  [rsp + 96]
    call _gl_torus_vertex

    mov edi, r13d
    lea esi, [r14d + 1]
    lea rdx, [rsp + 12]
    lea rcx, [rsp + 60]
    lea r8,  [rsp + 100]
    call _gl_torus_vertex

    lea edi, [r13d + 1]
    lea esi, [r14d + 1]
    lea rdx, [rsp + 24]
    lea rcx, [rsp + 72]
    lea r8,  [rsp + 104]
    call _gl_torus_vertex

    lea edi, [r13d + 1]
    mov esi, r14d
    lea rdx, [rsp + 36]
    lea rcx, [rsp + 84]
    lea r8,  [rsp + 108]
    call _gl_torus_vertex

    ; Emit Triangle A: (c0, c1, c2) -> CCW outward
    imul eax, r12d, 36
    lea rdi, [rel g_torus_verts]
    add rdi, rax
    lea rsi, [rel g_torus_norms]
    add rsi, rax
    lea edx, [r12d + r12d * 2]
    lea rbx, [rel g_torus_cols]
    lea rbx, [rbx + rdx * 4]

    ; copy v0, v1, v2 pos & norm & col
    mov rax, [rsp + 0]
    mov [rdi + 0], rax
    mov eax, [rsp + 8]
    mov [rdi + 8], eax
    mov rax, [rsp + 12]
    mov [rdi + 12], rax
    mov eax, [rsp + 20]
    mov [rdi + 20], eax
    mov rax, [rsp + 24]
    mov [rdi + 24], rax
    mov eax, [rsp + 32]
    mov [rdi + 32], eax

    mov rax, [rsp + 48]
    mov [rsi + 0], rax
    mov eax, [rsp + 56]
    mov [rsi + 8], eax
    mov rax, [rsp + 60]
    mov [rsi + 12], rax
    mov eax, [rsp + 68]
    mov [rsi + 20], eax
    mov rax, [rsp + 72]
    mov [rsi + 24], rax
    mov eax, [rsp + 80]
    mov [rsi + 32], eax

    mov eax, [rsp + 96]
    mov [rbx + 0], eax
    mov eax, [rsp + 100]
    mov [rbx + 4], eax
    mov eax, [rsp + 104]
    mov [rbx + 8], eax
    inc r12d

    ; Emit Triangle B: (c0, c2, c3) -> CCW outward
    imul eax, r12d, 36
    lea rdi, [rel g_torus_verts]
    add rdi, rax
    lea rsi, [rel g_torus_norms]
    add rsi, rax
    lea edx, [r12d + r12d * 2]
    lea rbx, [rel g_torus_cols]
    lea rbx, [rbx + rdx * 4]

    mov rax, [rsp + 0]
    mov [rdi + 0], rax
    mov eax, [rsp + 8]
    mov [rdi + 8], eax
    mov rax, [rsp + 24]
    mov [rdi + 12], rax
    mov eax, [rsp + 32]
    mov [rdi + 20], eax
    mov rax, [rsp + 36]
    mov [rdi + 24], rax
    mov eax, [rsp + 44]
    mov [rdi + 32], eax

    mov rax, [rsp + 48]
    mov [rsi + 0], rax
    mov eax, [rsp + 56]
    mov [rsi + 8], eax
    mov rax, [rsp + 72]
    mov [rsi + 12], rax
    mov eax, [rsp + 80]
    mov [rsi + 20], eax
    mov rax, [rsp + 84]
    mov [rsi + 24], rax
    mov eax, [rsp + 92]
    mov [rsi + 32], eax

    mov eax, [rsp + 96]
    mov [rbx + 0], eax
    mov eax, [rsp + 104]
    mov [rbx + 4], eax
    mov eax, [rsp + 108]
    mov [rbx + 8], eax
    inc r12d

    inc r14d
    jmp .tv_lp
.tu_next:
    inc r13d
    jmp .tu_lp

.build_ico:
    ; 2. Build Icosahedron (20 faceted outward-verified triangles)
    xor r12d, r12d              ; face = 0..19
    lea r13, [rel ico_faces]
    lea r14, [rel ico_raw_verts]
    lea r15, [rel ico_face_cols]

    ; Compute normalization scale = f_ico_rad / sqrt(1 + phi^2)
    ; 1 + 1.618034^2 = 3.618034, sqrt = 1.902113 -> rad / 1.902113
    movss xmm0, [r14 + 0]
    mulss xmm0, xmm0
    movss xmm1, [r14 + 4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    movss xmm15, [rel f_ico_rad]
    divss xmm15, xmm0           ; xmm15 = radius normalization factor

.ico_lp:
    cmp r12d, ICO_TRIS
    jae .init_done

    lea eax, [r12d + r12d * 2]
    movzx ecx, byte [r13 + rax + 0]
    movzx edx, byte [r13 + rax + 1]
    movzx ebx, byte [r13 + rax + 2]

    imul ecx, 12
    imul edx, 12
    imul ebx, 12

    ; Load and scale v0, v1, v2 into [rsp+0..35]
    movss xmm0, [r14 + rcx + 0]
    mulss xmm0, xmm15
    movss [rsp + 0], xmm0
    movss xmm1, [r14 + rcx + 4]
    mulss xmm1, xmm15
    movss [rsp + 4], xmm1
    movss xmm2, [r14 + rcx + 8]
    mulss xmm2, xmm15
    movss [rsp + 8], xmm2

    movss xmm3, [r14 + rdx + 0]
    mulss xmm3, xmm15
    movss [rsp + 12], xmm3
    movss xmm4, [r14 + rdx + 4]
    mulss xmm4, xmm15
    movss [rsp + 16], xmm4
    movss xmm5, [r14 + rdx + 8]
    mulss xmm5, xmm15
    movss [rsp + 20], xmm5

    movss xmm6, [r14 + rbx + 0]
    mulss xmm6, xmm15
    movss [rsp + 24], xmm6
    movss xmm7, [r14 + rbx + 4]
    mulss xmm7, xmm15
    movss [rsp + 28], xmm7
    movss xmm8, [r14 + rbx + 8]
    mulss xmm8, xmm15
    movss [rsp + 32], xmm8

    ; Compute face normal N = (v1 - v0) x (v2 - v0)
    subss xmm3, xmm0            ; e1x
    subss xmm4, xmm1            ; e1y
    subss xmm5, xmm2            ; e1z
    subss xmm6, xmm0            ; e2x
    subss xmm7, xmm1            ; e2y
    subss xmm8, xmm2            ; e2z

    ; nx = e1y*e2z - e1z*e2y
    movss xmm9, xmm4
    mulss xmm9, xmm8
    movss xmm10, xmm5
    mulss xmm10, xmm7
    subss xmm9, xmm10
    ; ny = e1z*e2x - e1x*e2z
    movss xmm10, xmm5
    mulss xmm10, xmm6
    movss xmm11, xmm3
    mulss xmm11, xmm8
    subss xmm10, xmm11
    ; nz = e1x*e2y - e1y*e2x
    movss xmm11, xmm3
    mulss xmm11, xmm7
    movss xmm12, xmm4
    mulss xmm12, xmm6
    subss xmm11, xmm12

    ; Ensure outward winding: check dot(N, v0) > 0; if < 0, swap v1<->v2 and negate N
    movss xmm12, xmm9
    mulss xmm12, xmm0
    movss xmm13, xmm10
    mulss xmm13, xmm1
    addss xmm12, xmm13
    movss xmm13, xmm11
    mulss xmm13, xmm2
    addss xmm12, xmm13
    ucomiss xmm12, [rel f_zero]
    jae .ico_wind_ok
    ; Swap v1 and v2 on stack
    mov rax, [rsp + 12]
    mov rcx, [rsp + 24]
    mov [rsp + 12], rcx
    mov [rsp + 24], rax
    mov eax, [rsp + 20]
    mov ecx, [rsp + 32]
    mov [rsp + 20], ecx
    mov [rsp + 32], eax
    ; Negate normal
    xorps xmm13, xmm13
    subss xmm13, xmm9
    movss xmm9, xmm13
    xorps xmm13, xmm13
    subss xmm13, xmm10
    movss xmm10, xmm13
    xorps xmm13, xmm13
    subss xmm13, xmm11
    movss xmm11, xmm13
.ico_wind_ok:
    ; Normalize face normal
    movss xmm12, xmm9
    mulss xmm12, xmm9
    movss xmm13, xmm10
    mulss xmm13, xmm10
    addss xmm12, xmm13
    movss xmm13, xmm11
    mulss xmm13, xmm11
    addss xmm12, xmm13
    sqrtss xmm12, xmm12
    movss xmm13, [rel f_one]
    divss xmm13, xmm12
    mulss xmm9, xmm13
    mulss xmm10, xmm13
    mulss xmm11, xmm13

    ; Store triangle into g_ico_verts / g_ico_norms / g_ico_cols
    imul eax, r12d, 36
    lea rdi, [rel g_ico_verts]
    add rdi, rax
    lea rsi, [rel g_ico_norms]
    add rsi, rax
    mov ecx, 9
    xor edx, edx
.ic_cpv:
    mov ebx, [rsp + rdx * 4]
    mov [rdi + rdx * 4], ebx
    inc edx
    cmp edx, ecx
    jb .ic_cpv

    ; Store crisp faceted normal for all 3 vertices
    movss [rsi + 0], xmm9
    movss [rsi + 4], xmm10
    movss [rsi + 8], xmm11
    movss [rsi + 12], xmm9
    movss [rsi + 16], xmm10
    movss [rsi + 20], xmm11
    movss [rsi + 24], xmm9
    movss [rsi + 28], xmm10
    movss [rsi + 32], xmm11

    mov eax, [r15 + r12 * 4]
    lea edx, [r12d + r12d * 2]
    lea rdi, [rel g_ico_cols]
    mov [rdi + rdx * 4 + 0], eax
    mov [rdi + rdx * 4 + 4], eax
    mov [rdi + rdx * 4 + 8], eax

    inc r12d
    jmp .ico_lp

.init_done:
    mov dword [rel g_presets_ready], 1
    add rsp, 136
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_fast:
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_build_rot3(xmm0=rx, xmm1=ry, xmm2=rz, rdi=out_rot9)
; Computes 3x3 row-major rotation matrix R = Rz(rz) * Ry(ry) * Rx(rx).
; ----------------------------------------------------------------------------
_gl_build_rot3:
    push rbx
    sub rsp, 48                 ; [rsp+0..23]=sx,cx,sy,cy,sz,cz
    mov rbx, rdi
    movss [rsp + 24], xmm1
    movss [rsp + 28], xmm2

    call _gl_sincos
    movss [rsp + 0], xmm0       ; sx
    movss [rsp + 4], xmm1       ; cx

    movss xmm0, [rsp + 24]
    call _gl_sincos
    movss [rsp + 8], xmm0       ; sy
    movss [rsp + 12], xmm1      ; cy

    movss xmm0, [rsp + 28]
    call _gl_sincos
    movss [rsp + 16], xmm0      ; sz
    movss [rsp + 20], xmm1      ; cz

    movss xmm0, [rsp + 0]       ; sx
    movss xmm1, [rsp + 4]       ; cx
    movss xmm2, [rsp + 8]       ; sy
    movss xmm3, [rsp + 12]      ; cy
    movss xmm4, [rsp + 16]      ; sz
    movss xmm5, [rsp + 20]      ; cz

    ; R00 = cz * cy
    movss xmm6, xmm5
    mulss xmm6, xmm3
    movss [rbx + 0], xmm6
    ; R01 = cz*sy*sx - sz*cx
    movss xmm6, xmm5
    mulss xmm6, xmm2
    mulss xmm6, xmm0
    movss xmm7, xmm4
    mulss xmm7, xmm1
    subss xmm6, xmm7
    movss [rbx + 4], xmm6
    ; R02 = cz*sy*cx + sz*sx
    movss xmm6, xmm5
    mulss xmm6, xmm2
    mulss xmm6, xmm1
    movss xmm7, xmm4
    mulss xmm7, xmm0
    addss xmm6, xmm7
    movss [rbx + 8], xmm6

    ; R10 = sz * cy
    movss xmm6, xmm4
    mulss xmm6, xmm3
    movss [rbx + 12], xmm6
    ; R11 = sz*sy*sx + cz*cx
    movss xmm6, xmm4
    mulss xmm6, xmm2
    mulss xmm6, xmm0
    movss xmm7, xmm5
    mulss xmm7, xmm1
    addss xmm6, xmm7
    movss [rbx + 16], xmm6
    ; R12 = sz*sy*cx - cz*sx
    movss xmm6, xmm4
    mulss xmm6, xmm2
    mulss xmm6, xmm1
    movss xmm7, xmm5
    mulss xmm7, xmm0
    subss xmm6, xmm7
    movss [rbx + 20], xmm6

    ; R20 = -sy
    xorps xmm6, xmm6
    subss xmm6, xmm2
    movss [rbx + 24], xmm6
    ; R21 = cy * sx
    movss xmm6, xmm3
    mulss xmm6, xmm0
    movss [rbx + 28], xmm6
    ; R22 = cy * cx
    movss xmm6, xmm3
    mulss xmm6, xmm1
    movss [rbx + 32], xmm6

    add rsp, 48
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: _gl_render_mesh_obj(edi=canvas_idx, rsi=verts, rdx=norms, rcx=cols,
;   r8d=tri_count, r9=rot9_ptr, xmm0=scale, xmm1=tx, xmm2=ty, xmm3=tz, xmm4=aspect)
; Builds MVP = P(fov, aspect) * T(tx,ty,tz) * S(scale) * R, rotates normals,
; sets MVP, and calls webgl_draw_triangles.
; ----------------------------------------------------------------------------
_gl_render_mesh_obj:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104                ; [rsp+0..63]=mvp16

    mov r12d, edi               ; canvas_idx
    mov r13, rsi                ; verts
    mov r14, rdx                ; norms
    mov r15, rcx                ; cols
    mov ebx, r8d                ; tri_count

    ; Compute perspective constants:
    ;   px = f / aspect, py = f
    ;   A  = -(far + near) / (far - near)
    ;   B  = -2 * far * near / (far - near)
    movss xmm5, [rel f_fov_f]   ; py = f
    movss xmm6, xmm5
    divss xmm6, xmm4            ; px = f / aspect

    movss xmm7, [rel f_far]
    subss xmm7, [rel f_near]    ; far - near
    movss xmm8, [rel f_far]
    addss xmm8, [rel f_near]    ; far + near
    xorps xmm9, xmm9
    subss xmm9, xmm8
    divss xmm9, xmm7            ; xmm9 = A

    movss xmm10, [rel f_far]
    mulss xmm10, [rel f_near]
    mulss xmm10, [rel f_two]
    xorps xmm11, xmm11
    subss xmm11, xmm10
    divss xmm11, xmm7           ; xmm11 = B

    ; Build MVP directly:
    ; Row 0: [ px*s*R00, px*s*R01, px*s*R02, px*tx ]
    movss xmm12, xmm6
    mulss xmm12, xmm0           ; px * s
    movss xmm13, [r9 + 0]
    mulss xmm13, xmm12
    movss [rsp + 0], xmm13
    movss xmm13, [r9 + 4]
    mulss xmm13, xmm12
    movss [rsp + 4], xmm13
    movss xmm13, [r9 + 8]
    mulss xmm13, xmm12
    movss [rsp + 8], xmm13
    movss xmm13, xmm6
    mulss xmm13, xmm1
    movss [rsp + 12], xmm13

    ; Row 1: [ py*s*R10, py*s*R11, py*s*R12, py*ty ]
    movss xmm12, xmm5
    mulss xmm12, xmm0           ; py * s
    movss xmm13, [r9 + 12]
    mulss xmm13, xmm12
    movss [rsp + 16], xmm13
    movss xmm13, [r9 + 16]
    mulss xmm13, xmm12
    movss [rsp + 20], xmm13
    movss xmm13, [r9 + 20]
    mulss xmm13, xmm12
    movss [rsp + 24], xmm13
    movss xmm13, xmm5
    mulss xmm13, xmm2
    movss [rsp + 28], xmm13

    ; Row 2: [ A*s*R20, A*s*R21, A*s*R22, A*tz + B ]
    movss xmm12, xmm9
    mulss xmm12, xmm0           ; A * s
    movss xmm13, [r9 + 24]
    mulss xmm13, xmm12
    movss [rsp + 32], xmm13
    movss xmm13, [r9 + 28]
    mulss xmm13, xmm12
    movss [rsp + 36], xmm13
    movss xmm13, [r9 + 32]
    mulss xmm13, xmm12
    movss [rsp + 40], xmm13
    movss xmm13, xmm9
    mulss xmm13, xmm3
    addss xmm13, xmm11
    movss [rsp + 44], xmm13

    ; Row 3: [ -s*R20, -s*R21, -s*R22, -tz ]
    xorps xmm12, xmm12
    subss xmm12, xmm0           ; -s
    movss xmm13, [r9 + 24]
    mulss xmm13, xmm12
    movss [rsp + 48], xmm13
    movss xmm13, [r9 + 28]
    mulss xmm13, xmm12
    movss [rsp + 52], xmm13
    movss xmm13, [r9 + 32]
    mulss xmm13, xmm12
    movss [rsp + 56], xmm13
    xorps xmm13, xmm13
    subss xmm13, xmm3
    movss [rsp + 60], xmm13

    ; Rotate vertex normals by R into g_xform_norms
    lea rdi, [rel g_xform_norms]
    lea ecx, [ebx + ebx * 2]    ; total verts = tri_count * 3
    xor edx, edx
.rn_lp:
    cmp edx, ecx
    jae .rn_done
    movss xmm0, [r14 + 0]
    movss xmm1, [r14 + 4]
    movss xmm2, [r14 + 8]

    movss xmm3, [r9 + 0]
    mulss xmm3, xmm0
    movss xmm4, [r9 + 4]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r9 + 8]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    movss [rdi + 0], xmm3

    movss xmm3, [r9 + 12]
    mulss xmm3, xmm0
    movss xmm4, [r9 + 16]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r9 + 20]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    movss [rdi + 4], xmm3

    movss xmm3, [r9 + 24]
    mulss xmm3, xmm0
    movss xmm4, [r9 + 28]
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movss xmm4, [r9 + 32]
    mulss xmm4, xmm2
    addss xmm3, xmm4
    movss [rdi + 8], xmm3

    add r14, 12
    add rdi, 12
    inc edx
    jmp .rn_lp
.rn_done:

    mov edi, r12d
    lea rsi, [rsp]
    call webgl_set_mvp

    mov edi, r12d
    mov rsi, r13
    lea rdx, [rel g_xform_norms]
    mov rcx, r15
    mov r8d, ebx
    call webgl_draw_triangles

    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; webgl_draw_preset(edi=canvas_idx, esi=mesh_id, xmm0=rx_f64, xmm1=ry_f64,
;                   xmm2=rz_f64, edx=wireframe) -> eax = tri_count
; mesh_id: 0 = Torus (896 tris), 1 = Icosahedron (20 tris), 2 = Dual (916 tris)
; ============================================================================
webgl_draw_preset:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120
    ; [rsp+0]=rx_f32, [rsp+4]=ry_f32, [rsp+8]=rz_f32, [rsp+12]=aspect_f32
    ; [rsp+16..51]=rot9 (36 bytes), [rsp+56..71]=canvas info (px, cw, ch)
    ; [rsp+72..83]=orb_pos (ox, oy, oz)

    mov r12d, edi               ; canvas_idx
    mov r13d, esi               ; mesh_id
    mov r14d, edx               ; wireframe

    ; Convert f64 angles -> f32
    cvtsd2ss xmm0, xmm0
    cvtsd2ss xmm1, xmm1
    cvtsd2ss xmm2, xmm2
    movss [rsp + 0], xmm0
    movss [rsp + 4], xmm1
    movss [rsp + 8], xmm2

    call _gl_init_presets

    ; Query canvas aspect ratio
    mov edi, r12d
    lea rsi, [rsp + 56]
    lea rdx, [rsp + 64]
    lea rcx, [rsp + 68]
    call canvas_get_info
    test eax, eax
    jz .ret_zero

    cvtsi2ss xmm0, dword [rsp + 64]
    cvtsi2ss xmm1, dword [rsp + 68]
    divss xmm0, xmm1
    movss [rsp + 12], xmm0      ; aspect

    ; Ensure Z-buffer initialized and set wireframe flag
    mov edi, r12d
    mov esi, [rsp + 64]
    mov edx, [rsp + 68]
    call webgl_init_canvas
    test rax, rax
    js .ret_zero

    mov edi, r12d
    mov esi, r14d
    call webgl_set_wireframe

    xor r15d, r15d              ; total submitted tris

    cmp r13d, 1
    je .draw_ico_only

    ; Draw Torus (mesh_id == 0 or 2)
    movss xmm0, [rsp + 0]
    movss xmm1, [rsp + 4]
    movss xmm2, [rsp + 8]
    lea rdi, [rsp + 16]
    call _gl_build_rot3

    mov edi, r12d
    lea rsi, [rel g_torus_verts]
    lea rdx, [rel g_torus_norms]
    lea rcx, [rel g_torus_cols]
    mov r8d, TORUS_TRIS
    lea r9, [rsp + 16]
    movss xmm0, [rel f_one]
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    movss xmm3, [rel f_cam_tz]
    movss xmm4, [rsp + 12]
    call _gl_render_mesh_obj
    add r15d, TORUS_TRIS

    cmp r13d, 2
    jne .done

    ; Dual scene: add orbiting Icosahedron in the SAME Z-buffer!
    movss xmm0, [rsp + 4]       ; ry
    mulss xmm0, [rel f_orb_fx]
    call _gl_sincos             ; xmm0=sin, xmm1=cos
    mulss xmm1, [rel f_orb_rx]
    movss [rsp + 72], xmm1      ; ox
    mulss xmm0, [rel f_orb_rz]
    addss xmm0, [rel f_cam_tz]
    movss [rsp + 80], xmm0      ; oz

    movss xmm0, [rsp + 4]
    mulss xmm0, [rel f_orb_fy]
    call _gl_sincos
    mulss xmm0, [rel f_orb_ry]
    movss [rsp + 76], xmm0      ; oy

    ; Self-spin rotation for orbiting icosahedron
    movss xmm0, [rsp + 0]
    mulss xmm0, [rel f_ico_self_k]
    movss xmm1, [rsp + 4]
    mulss xmm1, [rel f_ico_self_k]
    movss xmm2, [rsp + 8]
    lea rdi, [rsp + 16]
    call _gl_build_rot3

    mov edi, r12d
    lea rsi, [rel g_ico_verts]
    lea rdx, [rel g_ico_norms]
    lea rcx, [rel g_ico_cols]
    mov r8d, ICO_TRIS
    lea r9, [rsp + 16]
    movss xmm0, [rel f_ico_scale]
    movss xmm1, [rsp + 72]
    movss xmm2, [rsp + 76]
    movss xmm3, [rsp + 80]
    movss xmm4, [rsp + 12]
    call _gl_render_mesh_obj
    add r15d, ICO_TRIS
    jmp .done

.draw_ico_only:
    movss xmm0, [rsp + 0]
    movss xmm1, [rsp + 4]
    movss xmm2, [rsp + 8]
    lea rdi, [rsp + 16]
    call _gl_build_rot3

    mov edi, r12d
    lea rsi, [rel g_ico_verts]
    lea rdx, [rel g_ico_norms]
    lea rcx, [rel g_ico_cols]
    mov r8d, ICO_TRIS
    lea r9, [rsp + 16]
    movss xmm0, [rel f_one]
    xorps xmm1, xmm1
    xorps xmm2, xmm2
    movss xmm3, [rel f_cam_tz]
    movss xmm4, [rsp + 12]
    call _gl_render_mesh_obj
    mov r15d, ICO_TRIS

.done:
    mov eax, r15d
    jmp .out
.ret_zero:
    xor eax, eax
.out:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
