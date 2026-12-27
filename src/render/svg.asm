; src/render/svg.asm - Pure x86-64 SVG Vector Graphics Renderer
; Supports standalone <img src="*.svg"> (svg_decode_xml) and inline DOM <svg>
; (svg_render_dom_node): viewBox, <g transform>, <rect>, <circle>, <ellipse>,
; <line>, <polyline>, <polygon>, <path d="M/m/L/l/H/h/V/v/C/c/Q/q/Z/z">, <text>,
; fill, stroke, stroke-width, opacity, style, hex/rgb/named colors, AA rasterizer.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_zero, mem_copy
extern str_eq_ci, str_casecmp
extern ttf_is_active, ttf_draw_char
extern fb_draw_text

%define SVG_MAX_W           800
%define SVG_MAX_H           600
%define SVG_MAX_DEPTH       16
%define SVG_MAX_ATTRS       32
%define SVG_MAX_EDGES       4096
%define SVG_MAX_ISECTS      256
%define SVG_SCRATCH_SIZE    (256 * 1024)

; Scratch layout (256 KB)
%define SSCR_EDGES          0               ; 4096 * 32 = 131072 B (x0,y0,x1,y1 doubles)
%define SSCR_EDIR           131072          ; 4096 B (i8 dir)
%define SSCR_SEGS           135168          ; 2048 * 32 = 65536 B (stroke segments)
%define SSCR_ISECT_X        200704          ; 256 * 8 = 2048 B
%define SSCR_ISECT_DIR      202752          ; 256 * 4 = 1024 B
%define SSCR_COV            204800          ; 800 * 8 = 6400 B (double cov[800])

; SVG State Stack entry (64 bytes)
%define SST_SX              0       ; double
%define SST_SY              8       ; double
%define SST_TX              16      ; double
%define SST_TY              24      ; double
%define SST_STROKE_W        32      ; double
%define SST_OPACITY         40      ; double
%define SST_FILL_COL        48      ; dword (0x00RRGGBB, alpha in opacity)
%define SST_STROKE_COL      52      ; dword
%define SST_HAS_FILL        56      ; byte
%define SST_HAS_STROKE      57      ; byte
%define SST_FONT_SIZE       60      ; dword (default 15)
%define SST_SIZE            64

; XML attribute pair (32 bytes)
%define XA_NPTR             0
%define XA_NLEN             8
%define XA_VPTR             16
%define XA_VLEN             24
%define XA_SIZE             32

section .rodata
align 8
svg_d0:         dq 0.0
svg_d1:         dq 1.0
svg_dhalf:      dq 0.5
svg_dquarter:   dq 0.25
svg_d255:       dq 255.0
svg_d10:        dq 10.0
svg_d01:        dq 0.1
svg_d300:       dq 300.0
svg_d150:       dq 150.0
svg_d2:         dq 2.0
svg_d3:         dq 3.0
svg_dinv8:      dq 0.125
svg_dinv12:     dq 0.08333333333333333
svg_d800:       dq 800.0
svg_d600:       dq 600.0
svg_sub_y:      dq 0.125, 0.375, 0.625, 0.875

; Unit circle (cos, sin) for 32 vertices (step = 2*pi/32)
svg_cos32:
    dq  1.0000000000,  0.9807852804,  0.9238795325,  0.8314696123
    dq  0.7071067812,  0.5555702330,  0.3826834324,  0.1950903220
    dq  0.0000000000, -0.1950903220, -0.3826834324, -0.5555702330
    dq -0.7071067812, -0.8314696123, -0.9238795325, -0.9807852804
    dq -1.0000000000, -0.9807852804, -0.9238795325, -0.8314696123
    dq -0.7071067812, -0.5555702330, -0.3826834324, -0.1950903220
    dq  0.0000000000,  0.1950903220,  0.3826834324,  0.5555702330
    dq  0.7071067812,  0.8314696123,  0.9238795325,  0.9807852804
svg_sin32:
    dq  0.0000000000,  0.1950903220,  0.3826834324,  0.5555702330
    dq  0.7071067812,  0.8314696123,  0.9238795325,  0.9807852804
    dq  1.0000000000,  0.9807852804,  0.9238795325,  0.8314696123
    dq  0.7071067812,  0.5555702330,  0.3826834324,  0.1950903220
    dq  0.0000000000, -0.1950903220, -0.3826834324, -0.5555702330
    dq -0.7071067812, -0.8314696123, -0.9238795325, -0.9807852804
    dq -1.0000000000, -0.9807852804, -0.9238795325, -0.8314696123
    dq -0.7071067812, -0.5555702330, -0.3826834324, -0.1950903220

; Tag & attribute names
st_svg:         db "svg"
st_g:           db "g"
st_rect:        db "rect"
st_circle:      db "circle"
st_ellipse:     db "ellipse"
st_line:        db "line"
st_polyline:    db "polyline"
st_polygon:     db "polygon"
st_path:        db "path"
st_text:        db "text"
st_defs:        db "defs"
st_style:       db "style"

sa_width:       db "width"
sa_height:      db "height"
sa_viewbox:     db "viewBox"
sa_fill:        db "fill"
sa_stroke:      db "stroke"
sa_stroke_w:    db "stroke-width"
sa_opacity:     db "opacity"
sa_fill_op:     db "fill-opacity"
sa_stroke_op:   db "stroke-opacity"
sa_transform:   db "transform"
sa_style:       db "style"
sa_x:           db "x"
sa_y:           db "y"
sa_rx:          db "rx"
sa_ry:          db "ry"
sa_cx:          db "cx"
sa_cy:          db "cy"
sa_r:           db "r"
sa_x1:          db "x1"
sa_y1:          db "y1"
sa_x2:          db "x2"
sa_y2:          db "y2"
sa_points:      db "points"
sa_d:           db "d"
sa_font_size:   db "font-size"

sv_none:        db "none"
sv_transparent: db "transparent"
sv_rgb:         db "rgb("
sv_rgba:        db "rgba("
sv_translate:   db "translate("
sv_scale:       db "scale("

; Named SVG colors
sc_black:       db "black"
sc_white:       db "white"
sc_red:         db "red"
sc_green:       db "green"
sc_blue:        db "blue"
sc_yellow:      db "yellow"
sc_cyan:        db "cyan"
sc_magenta:     db "magenta"
sc_orange:      db "orange"
sc_purple:      db "purple"
sc_gray:        db "gray"
sc_grey:        db "grey"
sc_pink:        db "pink"
sc_gold:        db "gold"
sc_navy:        db "navy"
sc_teal:        db "teal"
sc_lime:        db "lime"
sc_silver:      db "silver"
sc_maroon:      db "maroon"
sc_olive:       db "olive"
sc_indigo:      db "indigo"
sc_coral:       db "coral"
sc_crimson:     db "crimson"
sc_steelblue:   db "steelblue"
sc_dodgerblue:  db "dodgerblue"
sc_tomato:      db "tomato"
sc_forestgreen: db "forestgreen"
sc_lightgray:   db "lightgray"
sc_darkgray:    db "darkgray"
sc_brown:       db "brown"

align 8
svg_named_colors:
    dq sc_black
    dd 0xFF000000, 5
    dq sc_white
    dd 0xFFFFFFFF, 5
    dq sc_red
    dd 0xFFFF0000, 3
    dq sc_green
    dd 0xFF008000, 5
    dq sc_blue
    dd 0xFF0000FF, 4
    dq sc_yellow
    dd 0xFFFFFF00, 6
    dq sc_cyan
    dd 0xFF00FFFF, 4
    dq sc_magenta
    dd 0xFFFF00FF, 7
    dq sc_orange
    dd 0xFFFFA500, 6
    dq sc_purple
    dd 0xFF800080, 6
    dq sc_gray
    dd 0xFF808080, 4
    dq sc_grey
    dd 0xFF808080, 4
    dq sc_pink
    dd 0xFFFFC0CB, 4
    dq sc_gold
    dd 0xFFFFD700, 4
    dq sc_navy
    dd 0xFF000080, 4
    dq sc_teal
    dd 0xFF008080, 4
    dq sc_lime
    dd 0xFF00FF00, 4
    dq sc_silver
    dd 0xFFC0C0C0, 6
    dq sc_maroon
    dd 0xFF800000, 6
    dq sc_olive
    dd 0xFF808000, 5
    dq sc_indigo
    dd 0xFF4B0082, 6
    dq sc_coral
    dd 0xFFFF7F50, 5
    dq sc_crimson
    dd 0xFFDC143C, 7
    dq sc_steelblue
    dd 0xFF4682B4, 9
    dq sc_dodgerblue
    dd 0xFF1E90FF, 10
    dq sc_tomato
    dd 0xFFFF6347, 6
    dq sc_forestgreen
    dd 0xFF228B22, 11
    dq sc_lightgray
    dd 0xFFD3D3D3, 9
    dq sc_darkgray
    dd 0xFFA9A9A9, 8
    dq sc_brown
    dd 0xFFA52A2A, 5
%define SVG_NAMED_COUNT 30

section .bss
align 8
g_svg_pixels:   resq 1
g_svg_w:        resd 1
g_svg_h:        resd 1
g_svg_scratch:  resq 1
g_svg_edge_cnt: resd 1
g_svg_seg_cnt:  resd 1
g_svg_sp:       resd 1
g_svg_skip_dep: resd 1
g_svg_stack:    resb (SVG_MAX_DEPTH * SST_SIZE)
g_svg_attrs:    resb (SVG_MAX_ATTRS * XA_SIZE)
g_svg_attr_cnt: resd 1

section .text

global svg_decode_xml, svg_render_dom_node

; ============================================================================
; Internal: _svg_parse_double(rdi=ptr, rsi=len, rdx=out_consumed_ptr) -> xmm0
; Parses optional whitespace/commas + signed decimal float (e.g. "-12.34").
; Returns consumed bytes in *rdx (0 if no number found).
; ============================================================================
_svg_parse_double:
    xorpd xmm0, xmm0
    xor r8, r8                  ; pos = 0
.skip:
    cmp r8, rsi
    jae .no_num
    movzx eax, byte [rdi + r8]
    cmp al, ' '
    jbe .s_inc
    cmp al, ','
    je .s_inc
    jmp .chk_sign
.s_inc:
    inc r8
    jmp .skip

.chk_sign:
    xor r9d, r9d                ; neg = 0
    cmp al, '-'
    jne .chk_plus
    mov r9d, 1
    inc r8
    jmp .digits
.chk_plus:
    cmp al, '+'
    jne .digits
    inc r8

.digits:
    xor r10d, r10d              ; got_digit = 0
    movsd xmm1, [rel svg_d10]
.int_loop:
    cmp r8, rsi
    jae .finish
    movzx eax, byte [rdi + r8]
    sub eax, '0'
    cmp eax, 9
    ja .chk_dot
    mulsd xmm0, xmm1
    cvtsi2sd xmm2, eax
    addsd xmm0, xmm2
    mov r10d, 1
    inc r8
    jmp .int_loop

.chk_dot:
    cmp byte [rdi + r8], '.'
    jne .chk_exp
    inc r8
    movsd xmm3, [rel svg_d01]   ; scale = 0.1
.frac_loop:
    cmp r8, rsi
    jae .finish
    movzx eax, byte [rdi + r8]
    sub eax, '0'
    cmp eax, 9
    ja .chk_exp
    cvtsi2sd xmm2, eax
    mulsd xmm2, xmm3
    addsd xmm0, xmm2
    mulsd xmm3, [rel svg_d01]
    mov r10d, 1
    inc r8
    jmp .frac_loop

.chk_exp:
    test r10d, r10d
    jz .no_num
    cmp r8, rsi
    jae .finish
    movzx eax, byte [rdi + r8]
    cmp al, 'e'
    je .do_exp
    cmp al, 'E'
    jne .finish
.do_exp:
    ; Parse simple scientific exponent e+N / e-N
    inc r8
    xor r11d, r11d              ; exp_neg
    cmp r8, rsi
    jae .finish
    cmp byte [rdi + r8], '-'
    jne .ep_p
    mov r11d, 1
    inc r8
    jmp .ep_dig
.ep_p:
    cmp byte [rdi + r8], '+'
    jne .ep_dig
    inc r8
.ep_dig:
    xor ecx, ecx
.ep_loop:
    cmp r8, rsi
    jae .ep_apply
    movzx eax, byte [rdi + r8]
    sub eax, '0'
    cmp eax, 9
    ja .ep_apply
    imul ecx, 10
    add ecx, eax
    inc r8
    jmp .ep_loop
.ep_apply:
    cmp ecx, 20
    jle .ep_c
    mov ecx, 20
.ep_c:
    test ecx, ecx
    jz .finish
    test r11d, r11d
    jnz .ep_div
.ep_mul:
    mulsd xmm0, [rel svg_d10]
    dec ecx
    jnz .ep_mul
    jmp .finish
.ep_div:
    mulsd xmm0, [rel svg_d01]
    dec ecx
    jnz .ep_div

.finish:
    test r10d, r10d
    jz .no_num
    test r9d, r9d
    jz .ret_ok
    xorpd xmm2, xmm2
    subsd xmm2, xmm0
    movapd xmm0, xmm2
.ret_ok:
    test rdx, rdx
    jz .ret_now
    mov [rdx], r8
.ret_now:
    ret
.no_num:
    xorpd xmm0, xmm0
    test rdx, rdx
    jz .ret_now
    mov qword [rdx], 0
    ret

; ============================================================================
; Internal: _svg_hex_nib(al) -> eax (0..15 or -1)
; ============================================================================
_svg_hex_nib:
    cmp al, '0'
    jb .bad
    cmp al, '9'
    jbe .d
    cmp al, 'a'
    jb .u
    cmp al, 'f'
    ja .bad
    movzx eax, al
    sub eax, 'a' - 10
    ret
.u:
    cmp al, 'A'
    jb .bad
    cmp al, 'F'
    ja .bad
    movzx eax, al
    sub eax, 'A' - 10
    ret
.d:
    movzx eax, al
    sub eax, '0'
    ret
.bad:
    mov eax, -1
    ret

; ============================================================================
; Internal: _svg_parse_color(rdi=ptr, rsi=len, rdx=out_argb) -> eax (1=color, 2=none, 0=fail)
; ============================================================================
_svg_parse_color:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    mov rbx, rdx

    ; Trim whitespace
.tl:
    test rsi, rsi
    jz .fail
    cmp byte [rdi], ' '
    ja .tr
    inc rdi
    dec rsi
    jmp .tl
.tr:
    test rsi, rsi
    jz .fail
    cmp byte [rdi + rsi - 1], ' '
    ja .trimmed
    dec rsi
    jmp .tr
.trimmed:
    mov r12, rdi
    mov r13, rsi

    ; Check "none" / "transparent"
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sv_none]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .ret_none
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sv_transparent]
    mov ecx, 11
    call str_eq_ci
    test eax, eax
    jnz .ret_none

    cmp byte [r12], '#'
    je .hex

    ; Check rgb( or rgba(
    cmp r13, 6
    jb .named
    mov rdi, r12
    lea rsi, [rel sv_rgb]
    mov edx, 4
    call str_casecmp
    test rax, rax
    jz .do_rgb
    mov rdi, r12
    lea rsi, [rel sv_rgba]
    mov edx, 5
    call str_casecmp
    test rax, rax
    jz .do_rgba
    jmp .named

.hex:
    cmp r13, 4
    je .hex3
    cmp r13, 7
    je .hex6
    jmp .fail
.hex3:
    mov al, [r12 + 1]
    call _svg_hex_nib
    test eax, eax
    js .fail
    imul r14d, eax, 17
    mov al, [r12 + 2]
    call _svg_hex_nib
    test eax, eax
    js .fail
    imul r15d, eax, 17
    mov al, [r12 + 3]
    call _svg_hex_nib
    test eax, eax
    js .fail
    imul eax, 17
    shl r14d, 16
    shl r15d, 8
    or eax, r14d
    or eax, r15d
    or eax, 0xFF000000
    jmp .ok

.hex6:
    xor ecx, ecx
    xor r14d, r14d
.h6:
    cmp ecx, 6
    jae .h6_ok
    mov al, [r12 + rcx + 1]
    call _svg_hex_nib
    test eax, eax
    js .fail
    shl r14d, 4
    or r14d, eax
    inc ecx
    jmp .h6
.h6_ok:
    mov eax, r14d
    or eax, 0xFF000000
    jmp .ok

.do_rgb:
    mov r14, 4
    jmp .rgb_go
.do_rgba:
    mov r14, 5
.rgb_go:
    xor r15d, r15d
.rgb_loop:
    cmp r15d, 3
    jae .rgb_pack
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + 24]
    call _svg_parse_double
    mov rax, [rsp + 24]
    test rax, rax
    jz .fail
    add r14, rax
    cvttsd2si eax, xmm0
    test eax, eax
    jns .rc_hi
    xor eax, eax
.rc_hi:
    cmp eax, 255
    jle .rc_st
    mov eax, 255
.rc_st:
    mov [rsp + r15 * 4], eax
    inc r15d
    jmp .rgb_loop
.rgb_pack:
    mov eax, [rsp]
    shl eax, 16
    mov ecx, [rsp + 4]
    shl ecx, 8
    or eax, ecx
    or eax, [rsp + 8]
    or eax, 0xFF000000
    jmp .ok

.named:
    xor r14d, r14d
    lea r15, [rel svg_named_colors]
.nloop:
    cmp r14d, SVG_NAMED_COUNT
    jae .fail
    mov rax, r14
    shl rax, 4
    mov ecx, [r15 + rax + 12]
    cmp rcx, r13
    jne .nnext
    mov rdi, r12
    mov rsi, [r15 + rax]
    mov rdx, r13
    call str_casecmp
    test rax, rax
    jz .nhit
.nnext:
    inc r14d
    jmp .nloop
.nhit:
    mov rax, r14
    shl rax, 4
    mov eax, [r15 + rax + 8]
    jmp .ok

.ok:
    test rbx, rbx
    jz .ok1
    mov [rbx], eax
.ok1:
    mov eax, 1
    jmp .ret
.ret_none:
    mov eax, 2
    jmp .ret
.fail:
    xor eax, eax
.ret:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_blend_pixel(edi=x, esi=y, edx=rgb_argb, ecx=alpha_0_255)
; Porter-Duff source-over alpha blend onto g_svg_pixels[y*w + x].
; ============================================================================
_svg_blend_pixel:
    test edi, edi
    js .done
    cmp edi, [rel g_svg_w]
    jge .done
    test esi, esi
    js .done
    cmp esi, [rel g_svg_h]
    jge .done
    test ecx, ecx
    jle .done
    cmp ecx, 255
    jle .a_ok
    mov ecx, 255
.a_ok:
    mov eax, esi
    imul eax, [rel g_svg_w]
    add eax, edi
    mov r8, [rel g_svg_pixels]
    lea r8, [r8 + rax * 4]

    cmp ecx, 255
    jne .blend
    or edx, 0xFF000000
    mov [r8], edx
    ret

.blend:
    mov r9d, [r8]               ; dst BGRA
    mov r10d, r9d
    shr r10d, 24                ; dst_a
    test r10d, r10d
    jnz .blend_over
    ; Destination is fully transparent: store straight RGBA with alpha=ecx
    mov eax, edx
    and eax, 0x00FFFFFF
    shl ecx, 24
    or eax, ecx
    mov [r8], eax
    ret

.blend_over:
    ; Source-over blend: out_c = (src_c * sa + dst_c * (255 - sa) + 127) / 255
    ; out_a = sa + (dst_a * (255 - sa) + 127) / 255
    mov r11d, 255
    sub r11d, ecx               ; inv_a = 255 - sa

    ; Blue
    mov eax, edx
    and eax, 0xFF
    imul eax, ecx
    mov edi, r9d
    and edi, 0xFF
    imul edi, r11d
    add eax, edi
    add eax, 127
    mov esi, eax
    shr esi, 8
    lea eax, [eax + esi + 1]
    shr eax, 8
    mov esi, eax                ; out_argb (B)

    ; Green
    mov eax, edx
    shr eax, 8
    and eax, 0xFF
    imul eax, ecx
    mov edi, r9d
    shr edi, 8
    and edi, 0xFF
    imul edi, r11d
    add eax, edi
    add eax, 127
    mov edi, eax
    shr edi, 8
    lea eax, [eax + edi + 1]
    shr eax, 8
    shl eax, 8
    or esi, eax

    ; Red
    mov eax, edx
    shr eax, 16
    and eax, 0xFF
    imul eax, ecx
    mov edi, r9d
    shr edi, 16
    and edi, 0xFF
    imul edi, r11d
    add eax, edi
    add eax, 127
    mov edi, eax
    shr edi, 8
    lea eax, [eax + edi + 1]
    shr eax, 8
    shl eax, 16
    or esi, eax

    ; Alpha
    mov eax, r10d
    imul eax, r11d
    add eax, 127
    mov edi, eax
    shr edi, 8
    lea eax, [eax + edi + 1]
    shr eax, 8
    add eax, ecx
    cmp eax, 255
    jle .oa_ok
    mov eax, 255
.oa_ok:
    shl eax, 24
    or esi, eax
    mov [r8], esi
.done:
    ret

; ============================================================================
; Internal: _svg_cur_state() -> rax = &g_svg_stack[g_svg_sp]
; ============================================================================
_svg_cur_state:
    mov eax, [rel g_svg_sp]
    shl rax, 6                  ; * 64 (SST_SIZE)
    lea rcx, [rel g_svg_stack]
    add rax, rcx
    ret

; ============================================================================
; Internal: _svg_push_state() / _svg_pop_state()
; ============================================================================
_svg_push_state:
    mov eax, [rel g_svg_sp]
    lea ecx, [eax + 1]
    cmp ecx, SVG_MAX_DEPTH
    jge .done
    shl rax, 6
    lea rdx, [rel g_svg_stack]
    lea rsi, [rdx + rax]
    lea rdi, [rsi + SST_SIZE]
    mov edx, SST_SIZE
    push rcx
    call mem_copy
    pop rcx
    mov [rel g_svg_sp], ecx
.done:
    ret

_svg_pop_state:
    mov eax, [rel g_svg_sp]
    test eax, eax
    jle .done
    dec eax
    mov [rel g_svg_sp], eax
.done:
    ret

; ============================================================================
; Internal: _svg_xform_pt(xmm0=x, xmm1=y) -> xmm0=tx, xmm1=ty
; Applies active state's (sx, sy, tx, ty).
; ============================================================================
_svg_xform_pt:
    call _svg_cur_state
    mulsd xmm0, [rax + SST_SX]
    addsd xmm0, [rax + SST_TX]
    mulsd xmm1, [rax + SST_SY]
    addsd xmm1, [rax + SST_TY]
    ret

; ============================================================================
; Internal: _svg_add_seg(xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1)
; Transforms endpoints and appends to both fill edge list (if non-horiz)
; and stroke segment list!
; ============================================================================
_svg_add_seg:
    call _svg_cur_state
    mulsd xmm0, [rax + SST_SX]
    addsd xmm0, [rax + SST_TX]
    mulsd xmm1, [rax + SST_SY]
    addsd xmm1, [rax + SST_TY]
    mulsd xmm2, [rax + SST_SX]
    addsd xmm2, [rax + SST_TX]
    mulsd xmm3, [rax + SST_SY]
    addsd xmm3, [rax + SST_TY]

    mov r8, [rel g_svg_scratch]
    ; Append to stroke segments list
    mov eax, [rel g_svg_seg_cnt]
    cmp eax, 2048
    jae .chk_fill_edge
    movsxd rdx, eax
    shl rdx, 5
    lea r9, [r8 + SSCR_SEGS + rdx]
    movsd [r9], xmm0
    movsd [r9 + 8], xmm1
    movsd [r9 + 16], xmm2
    movsd [r9 + 24], xmm3
    inc eax
    mov [rel g_svg_seg_cnt], eax

.chk_fill_edge:
    ucomisd xmm1, xmm3
    je .done
    mov eax, [rel g_svg_edge_cnt]
    cmp eax, SVG_MAX_EDGES
    jae .done
    mov cl, 1
    ucomisd xmm3, xmm1
    ja .store_edge
    mov cl, -1
    movapd xmm4, xmm0
    movapd xmm0, xmm2
    movapd xmm2, xmm4
    movapd xmm4, xmm1
    movapd xmm1, xmm3
    movapd xmm3, xmm4
.store_edge:
    movsxd rdx, eax
    mov [r8 + SSCR_EDIR + rdx], cl
    shl rdx, 5
    lea r9, [r8 + SSCR_EDGES + rdx]
    movsd [r9], xmm0
    movsd [r9 + 8], xmm1
    movsd [r9 + 16], xmm2
    movsd [r9 + 24], xmm3
    inc eax
    mov [rel g_svg_edge_cnt], eax
.done:
    ret

; ============================================================================
; Internal: _svg_fill_edges()
; Scanline-rasterizes collected SSCR_EDGES with 4x vertical supersampling
; + analytic horizontal AA using active state's fill color & opacity.
; ============================================================================
_svg_fill_edges:
    call _svg_cur_state
    cmp byte [rax + SST_HAS_FILL], 0
    je .ret_now
    cmp dword [rel g_svg_edge_cnt], 0
    je .ret_now

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 56                 ; 6 pushes + ret + 56 = 112 (16-byte aligned!)

    mov r12d, [rel g_svg_edge_cnt]
    mov rbx, [rel g_svg_scratch]
    mov ecx, [rax + SST_FILL_COL]
    mov [rbp - 48], ecx         ; fill_col
    movsd xmm0, [rax + SST_OPACITY]
    mulsd xmm0, [rel svg_d255]
    movsd [rbp - 56], xmm0      ; alpha_scale = opacity * 255.0

    ; Find min_y / max_y across edges to avoid scanning empty rows
    mov r14d, [rel g_svg_h]     ; y_min = h
    xor r15d, r15d              ; y_max = 0
    xor ecx, ecx
    lea r9, [rbx + SSCR_EDGES]
.bb_y:
    cmp ecx, r12d
    jae .bb_y_done
    cvttsd2si eax, [r9 + 8]     ; floor-ish y0
    dec eax
    cmp eax, r14d
    jge .bby1
    mov r14d, eax
.bby1:
    cvttsd2si eax, [r9 + 24]    ; ceil-ish y1
    add eax, 2
    cmp eax, r15d
    jle .bby2
    mov r15d, eax
.bby2:
    add r9, 32
    inc ecx
    jmp .bb_y
.bb_y_done:
    test r14d, r14d
    jns .ym0
    xor r14d, r14d
.ym0:
    cmp r15d, [rel g_svg_h]
    jle .ym1
    mov r15d, [rel g_svg_h]
.ym1:
    mov [rbp - 60], r14d        ; cur_y
    mov [rbp - 64], r15d        ; y_end

.row_loop:
    mov eax, [rbp - 60]
    cmp eax, [rbp - 64]
    jge .done

    ; Clear coverage row [0..w-1]
    xorpd xmm0, xmm0
    mov ecx, [rel g_svg_w]
    lea r9, [rbx + SSCR_COV]
.clr_cov:
    movsd [r9], xmm0
    add r9, 8
    dec ecx
    jnz .clr_cov

    ; 4 vertical subsamples
    mov dword [rbp - 68], 0
.sub_loop:
    mov eax, [rbp - 68]
    cmp eax, 4
    jge .emit_row

    cvtsi2sd xmm8, dword [rbp - 60]
    lea rdx, [rel svg_sub_y]
    addsd xmm8, [rdx + rax * 8]

    xor r13d, r13d              ; isect_cnt
    xor ecx, ecx
    lea r9, [rbx + SSCR_EDGES]
    lea r10, [rbx + SSCR_EDIR]
.escan:
    cmp ecx, r12d
    jae .esort
    movsd xmm1, [r9 + 8]
    ucomisd xmm8, xmm1
    jb .enext
    movsd xmm3, [r9 + 24]
    ucomisd xmm8, xmm3
    jae .enext
    cmp r13d, SVG_MAX_ISECTS
    jae .esort

    movsd xmm0, [r9]
    movsd xmm2, [r9 + 16]
    subsd xmm2, xmm0
    movsd xmm4, xmm8
    subsd xmm4, xmm1
    subsd xmm3, xmm1
    mulsd xmm2, xmm4
    divsd xmm2, xmm3
    addsd xmm0, xmm2
    movsd [rbx + SSCR_ISECT_X + r13 * 8], xmm0
    movsx eax, byte [r10 + rcx]
    mov [rbx + SSCR_ISECT_DIR + r13 * 4], eax
    inc r13d
.enext:
    add r9, 32
    inc ecx
    jmp .escan

.esort:
    cmp r13d, 2
    jl .next_sub
    mov ecx, 1
.io:
    cmp ecx, r13d
    jae .spans
    movsd xmm0, [rbx + SSCR_ISECT_X + rcx * 8]
    mov edx, [rbx + SSCR_ISECT_DIR + rcx * 4]
    movsxd rax, ecx
    dec rax
.ii:
    test rax, rax
    js .ip
    movsd xmm1, [rbx + SSCR_ISECT_X + rax * 8]
    ucomisd xmm1, xmm0
    jbe .ip
    movsd [rbx + SSCR_ISECT_X + rax * 8 + 8], xmm1
    mov r8d, [rbx + SSCR_ISECT_DIR + rax * 4]
    mov [rbx + SSCR_ISECT_DIR + rax * 4 + 4], r8d
    dec rax
    jmp .ii
.ip:
    movsd [rbx + SSCR_ISECT_X + rax * 8 + 8], xmm0
    mov [rbx + SSCR_ISECT_DIR + rax * 4 + 4], edx
    inc ecx
    jmp .io

.spans:
    xor r14d, r14d              ; winding
    xor ecx, ecx
    mov r15d, [rel g_svg_w]
    cvtsi2sd xmm9, r15d
    xorpd xmm10, xmm10
    movsd xmm11, [rel svg_dquarter]
.sloop:
    lea eax, [ecx + 1]
    cmp eax, r13d
    jae .next_sub
    add r14d, [rbx + SSCR_ISECT_DIR + rcx * 4]
    test r14d, r14d
    jz .snext
    movsd xmm0, [rbx + SSCR_ISECT_X + rcx * 8]
    movsd xmm1, [rbx + SSCR_ISECT_X + rcx * 8 + 8]
    maxsd xmm0, xmm10
    minsd xmm0, xmm9
    maxsd xmm1, xmm10
    minsd xmm1, xmm9
    ucomisd xmm1, xmm0
    jbe .snext
    cvttsd2si r8d, xmm0
    cvttsd2si r9d, xmm1
    cmp r8d, r15d
    jge .snext
    cmp r8d, r9d
    jne .smulti
    movsd xmm2, xmm1
    subsd xmm2, xmm0
    mulsd xmm2, xmm11
    addsd xmm2, [rbx + SSCR_COV + r8 * 8]
    movsd [rbx + SSCR_COV + r8 * 8], xmm2
    jmp .snext
.smulti:
    lea eax, [r8d + 1]
    cvtsi2sd xmm2, eax
    subsd xmm2, xmm0
    mulsd xmm2, xmm11
    addsd xmm2, [rbx + SSCR_COV + r8 * 8]
    movsd [rbx + SSCR_COV + r8 * 8], xmm2
    mov r10d, r9d
    cmp r10d, r15d
    jle .smid
    mov r10d, r15d
.smid:
    cmp eax, r10d
    jge .sr
    movsd xmm2, [rbx + SSCR_COV + rax * 8]
    addsd xmm2, xmm11
    movsd [rbx + SSCR_COV + rax * 8], xmm2
    inc eax
    jmp .smid
.sr:
    cmp r9d, r15d
    jge .snext
    cvtsi2sd xmm2, r9d
    movsd xmm3, xmm1
    subsd xmm3, xmm2
    mulsd xmm3, xmm11
    addsd xmm3, [rbx + SSCR_COV + r9 * 8]
    movsd [rbx + SSCR_COV + r9 * 8], xmm3
.snext:
    inc ecx
    jmp .sloop

.next_sub:
    inc dword [rbp - 68]
    jmp .sub_loop

.emit_row:
    xor r14d, r14d              ; x = 0..w-1
    mov r15d, [rel g_svg_w]
.px_loop:
    cmp r14d, r15d
    jge .next_row
    movsd xmm0, [rbx + SSCR_COV + r14 * 8]
    ucomisd xmm0, [rel svg_d0]
    jbe .px_next
    mulsd xmm0, [rbp - 56]      ; cov * opacity * 255
    addsd xmm0, [rel svg_dhalf]
    cvttsd2si ecx, xmm0
    test ecx, ecx
    jle .px_next
    mov edi, r14d
    mov esi, [rbp - 60]
    mov edx, [rbp - 48]
    call _svg_blend_pixel
.px_next:
    inc r14d
    jmp .px_loop

.next_row:
    inc dword [rbp - 60]
    jmp .row_loop

.done:
    add rsp, 56
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_now:
    ret

; ============================================================================
; Internal: _svg_stroke_segs()
; Draws anti-aliased thick capsules for all segments in SSCR_SEGS.
; ============================================================================
_svg_stroke_segs:
    call _svg_cur_state
    cmp byte [rax + SST_HAS_STROKE], 0
    je .ret_now
    cmp dword [rel g_svg_seg_cnt], 0
    je .ret_now

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104                ; 6 pushes + ret + 104 = 160 (16-byte aligned!)

    mov ecx, [rax + SST_STROKE_COL]
    mov [rbp - 48], ecx         ; stroke_col
    ; half_w = max(0.5, stroke_width * 0.5 * (sx+sy)*0.5)
    movsd xmm0, [rax + SST_SX]
    addsd xmm0, [rax + SST_SY]
    mulsd xmm0, [rel svg_dhalf]
    mulsd xmm0, [rax + SST_STROKE_W]
    mulsd xmm0, [rel svg_dhalf]
    maxsd xmm0, [rel svg_dhalf]
    movsd [rbp - 56], xmm0      ; radius (half_w)
    movsd xmm1, [rax + SST_OPACITY]
    mulsd xmm1, [rel svg_d255]
    movsd [rbp - 64], xmm1      ; alpha_scale

    mov rbx, [rel g_svg_scratch]
    xor r12d, r12d              ; seg_idx
.seg_loop:
    cmp r12d, [rel g_svg_seg_cnt]
    jge .done

    mov rax, r12
    shl rax, 5
    lea r9, [rbx + SSCR_SEGS + rax]
    movsd xmm0, [r9]            ; x0
    movsd xmm1, [r9 + 8]        ; y0
    movsd xmm2, [r9 + 16]       ; x1
    movsd xmm3, [r9 + 24]       ; y1
    movsd [rbp - 72], xmm0
    movsd [rbp - 80], xmm1
    ; dx = x1 - x0, dy = y1 - y0, len2 = dx*dx + dy*dy
    movsd xmm4, xmm2
    subsd xmm4, xmm0
    movsd xmm5, xmm3
    subsd xmm5, xmm1
    movsd [rbp - 88], xmm4      ; dx
    movsd [rbp - 96], xmm5      ; dy
    movsd xmm6, xmm4
    mulsd xmm6, xmm4
    movsd xmm7, xmm5
    mulsd xmm7, xmm5
    addsd xmm6, xmm7            ; len2
    movsd [rbp - 104], xmm6

    ; Bounding box [bx0..bx1] x [by0..by1]
    movsd xmm6, xmm0
    minsd xmm6, xmm2
    subsd xmm6, [rbp - 56]
    subsd xmm6, [rel svg_d1]
    cvttsd2si r13d, xmm6        ; bx0
    movsd xmm6, xmm0
    maxsd xmm6, xmm2
    addsd xmm6, [rbp - 56]
    addsd xmm6, [rel svg_d2]
    cvttsd2si r14d, xmm6        ; bx1
    movsd xmm6, xmm1
    minsd xmm6, xmm3
    subsd xmm6, [rbp - 56]
    subsd xmm6, [rel svg_d1]
    cvttsd2si r15d, xmm6        ; by0
    movsd xmm6, xmm1
    maxsd xmm6, xmm3
    addsd xmm6, [rbp - 56]
    addsd xmm6, [rel svg_d2]
    cvttsd2si ecx, xmm6         ; by1

    test r13d, r13d
    jns .bx0_ok
    xor r13d, r13d
.bx0_ok:
    cmp r14d, [rel g_svg_w]
    jle .bx1_ok
    mov r14d, [rel g_svg_w]
.bx1_ok:
    test r15d, r15d
    jns .by0_ok
    xor r15d, r15d
.by0_ok:
    cmp ecx, [rel g_svg_h]
    jle .by1_ok
    mov ecx, [rel g_svg_h]
.by1_ok:
    mov [rbp - 112], r13d       ; bx0
    mov [rbp - 116], r14d       ; bx1
    mov [rbp - 120], ecx        ; by1

    ; Pixel loop over capsule bounding box
.py_loop:
    cmp r15d, [rbp - 120]
    jge .seg_next
    mov r13d, [rbp - 112]
.px_loop:
    cmp r13d, [rbp - 116]
    jge .py_next

    ; Pixel center (px + 0.5, py + 0.5)
    cvtsi2sd xmm0, r13d
    addsd xmm0, [rel svg_dhalf]
    subsd xmm0, [rbp - 72]      ; vx = px - x0
    cvtsi2sd xmm1, r15d
    addsd xmm1, [rel svg_dhalf]
    subsd xmm1, [rbp - 80]      ; vy = py - y0

    ; t = clamp((vx*dx + vy*dy) / len2, 0.0, 1.0)
    xorpd xmm2, xmm2            ; t = 0
    movsd xmm3, [rbp - 104]     ; len2
    ucomisd xmm3, [rel svg_d0]
    jbe .got_t
    movsd xmm2, xmm0
    mulsd xmm2, [rbp - 88]
    movsd xmm4, xmm1
    mulsd xmm4, [rbp - 96]
    addsd xmm2, xmm4
    divsd xmm2, xmm3
    maxsd xmm2, [rel svg_d0]
    minsd xmm2, [rel svg_d1]
.got_t:
    ; Nearest point delta: rx = vx - t*dx, ry = vy - t*dy
    movsd xmm4, xmm2
    mulsd xmm4, [rbp - 88]
    subsd xmm0, xmm4
    movsd xmm5, xmm2
    mulsd xmm5, [rbp - 96]
    subsd xmm1, xmm5
    mulsd xmm0, xmm0
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    sqrtsd xmm0, xmm0           ; dist

    ; AA coverage = clamp(radius + 0.5 - dist, 0.0, 1.0)
    movsd xmm1, [rbp - 56]
    addsd xmm1, [rel svg_dhalf]
    subsd xmm1, xmm0
    ucomisd xmm1, [rel svg_d0]
    jbe .px_next
    minsd xmm1, [rel svg_d1]
    mulsd xmm1, [rbp - 64]
    addsd xmm1, [rel svg_dhalf]
    cvttsd2si ecx, xmm1
    test ecx, ecx
    jle .px_next
    mov edi, r13d
    mov esi, r15d
    mov edx, [rbp - 48]
    call _svg_blend_pixel

.px_next:
    inc r13d
    jmp .px_loop
.py_next:
    inc r15d
    jmp .py_loop

.seg_next:
    inc r12d
    jmp .seg_loop

.done:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_now:
    ret

; ============================================================================
; Internal: _svg_find_attr(rdi=name_ptr, esi=name_len, rdx=out_vp, rcx=out_vl) -> eax (1/0)
; Looks up attribute in g_svg_attrs[0..g_svg_attr_cnt-1].
; ============================================================================
_svg_find_attr:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13d, esi
    mov r14, rdx
    mov r15, rcx
    xor ebx, ebx
.loop:
    cmp ebx, [rel g_svg_attr_cnt]
    jae .miss
    mov rax, rbx
    shl rax, 5                  ; * 32 (XA_SIZE)
    lea r8, [rel g_svg_attrs]
    add r8, rax
    push r8
    mov rdi, [r8 + XA_NPTR]
    mov rsi, [r8 + XA_NLEN]
    mov rdx, r12
    mov ecx, r13d
    call str_eq_ci
    pop r8
    test eax, eax
    jnz .hit
    inc ebx
    jmp .loop
.hit:
    test r14, r14
    jz .hl
    mov rax, [r8 + XA_VPTR]
    mov [r14], rax
.hl:
    test r15, r15
    jz .hret
    mov rax, [r8 + XA_VLEN]
    mov [r15], rax
.hret:
    mov eax, 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.miss:
    xor eax, eax
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_attr_double(rdi=name, esi=nlen, xmm0=default) -> xmm0
; ============================================================================
_svg_attr_double:
    sub rsp, 40
    movsd [rsp + 24], xmm0
    lea rdx, [rsp]              ; vp
    lea rcx, [rsp + 8]          ; vl
    call _svg_find_attr
    test eax, eax
    jz .def
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    lea rdx, [rsp + 16]
    call _svg_parse_double
    cmp qword [rsp + 16], 0
    je .def
    add rsp, 40
    ret
.def:
    movsd xmm0, [rsp + 24]
    add rsp, 40
    ret

; ============================================================================
; Internal: _svg_apply_transform(rdi=str, rsi=len)
; Parses translate(tx[,ty]) and scale(sx[,sy]) chains into current state.
; ============================================================================
_svg_apply_transform:
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 40                 ; [rsp]=consumed, [rsp+8]=v1, [rsp+16]=v2
    mov r12, rdi
    mov r13, rsi
    xor r14, r14                ; pos

.loop:
    cmp r14, r13
    jae .done
    ; Check "translate(" (10)
    mov rax, r13
    sub rax, r14
    cmp rax, 10
    jb .chk_sc
    lea rdi, [r12 + r14]
    lea rsi, [rel sv_translate]
    mov edx, 10
    call str_casecmp
    test rax, rax
    jnz .chk_sc

    add r14, 10
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    mov rdx, rsp
    call _svg_parse_double
    movsd [rsp + 8], xmm0       ; dx
    add r14, [rsp]
    xorpd xmm0, xmm0
    movsd [rsp + 16], xmm0      ; dy = 0 default
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    mov rdx, rsp
    call _svg_parse_double
    cmp qword [rsp], 0
    je .apply_tr
    movsd [rsp + 16], xmm0
    add r14, [rsp]
.apply_tr:
    call _svg_cur_state
    ; tx += dx * sx, ty += dy * sy
    movsd xmm0, [rsp + 8]
    mulsd xmm0, [rax + SST_SX]
    addsd xmm0, [rax + SST_TX]
    movsd [rax + SST_TX], xmm0
    movsd xmm0, [rsp + 16]
    mulsd xmm0, [rax + SST_SY]
    addsd xmm0, [rax + SST_TY]
    movsd [rax + SST_TY], xmm0
    jmp .skip_rp

.chk_sc:
    mov rax, r13
    sub rax, r14
    cmp rax, 6
    jb .inc
    lea rdi, [r12 + r14]
    lea rsi, [rel sv_scale]
    mov edx, 6
    call str_casecmp
    test rax, rax
    jnz .inc

    add r14, 6
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    mov rdx, rsp
    call _svg_parse_double
    cmp qword [rsp], 0
    je .skip_rp
    movsd [rsp + 8], xmm0       ; sx
    movsd [rsp + 16], xmm0      ; sy = sx default
    add r14, [rsp]
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    mov rdx, rsp
    call _svg_parse_double
    cmp qword [rsp], 0
    je .apply_sc
    movsd [rsp + 16], xmm0
    add r14, [rsp]
.apply_sc:
    call _svg_cur_state
    movsd xmm0, [rax + SST_SX]
    mulsd xmm0, [rsp + 8]
    movsd [rax + SST_SX], xmm0
    movsd xmm0, [rax + SST_SY]
    mulsd xmm0, [rsp + 16]
    movsd [rax + SST_SY], xmm0

.skip_rp:
    cmp r14, r13
    jae .done
    mov al, [r12 + r14]
    inc r14
    cmp al, ')'
    je .loop
    jmp .skip_rp

.inc:
    inc r14
    jmp .loop

.done:
    add rsp, 40
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_apply_paint_prop(rdi=name, rsi=nlen, rdx=val, rcx=vlen)
; Applies a single presentation property (fill, stroke, stroke-width, opacity,
; font-size) to the current state.
; ============================================================================
_svg_apply_paint_prop:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; [rsp]=col_out, [rsp+8]=consumed
    mov r12, rdi
    mov r13, rsi
    mov r14, rdx
    mov r15, rcx
    call _svg_cur_state
    mov rbx, rax

    ; fill
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_fill]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_fill

    ; stroke
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_stroke]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_stroke

    ; stroke-width
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_stroke_w]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_sw

    ; opacity / fill-opacity
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_opacity]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_op
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_fill_op]
    mov ecx, 12
    call str_eq_ci
    test eax, eax
    jnz .do_op

    ; font-size
    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel sa_font_size]
    mov ecx, 9
    call str_eq_ci
    test eax, eax
    jnz .do_fs
    jmp .done

.do_fill:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call _svg_parse_color
    cmp eax, 2
    je .fill_none
    cmp eax, 1
    jne .done
    mov eax, [rsp]
    mov [rbx + SST_FILL_COL], eax
    mov byte [rbx + SST_HAS_FILL], 1
    jmp .done
.fill_none:
    mov byte [rbx + SST_HAS_FILL], 0
    jmp .done

.do_stroke:
    mov rdi, r14
    mov rsi, r15
    mov rdx, rsp
    call _svg_parse_color
    cmp eax, 2
    je .stroke_none
    cmp eax, 1
    jne .done
    mov eax, [rsp]
    mov [rbx + SST_STROKE_COL], eax
    mov byte [rbx + SST_HAS_STROKE], 1
    jmp .done
.stroke_none:
    mov byte [rbx + SST_HAS_STROKE], 0
    jmp .done

.do_sw:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rsp + 8]
    call _svg_parse_double
    cmp qword [rsp + 8], 0
    je .done
    movsd [rbx + SST_STROKE_W], xmm0
    jmp .done

.do_op:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rsp + 8]
    call _svg_parse_double
    cmp qword [rsp + 8], 0
    je .done
    maxsd xmm0, [rel svg_d0]
    minsd xmm0, [rel svg_d1]
    mulsd xmm0, [rbx + SST_OPACITY]
    movsd [rbx + SST_OPACITY], xmm0
    jmp .done

.do_fs:
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rsp + 8]
    call _svg_parse_double
    cmp qword [rsp + 8], 0
    je .done
    cvttsd2si eax, xmm0
    cmp eax, 8
    jge .fs_hi
    mov eax, 8
.fs_hi:
    cmp eax, 72
    jle .fs_st
    mov eax, 72
.fs_st:
    mov [rbx + SST_FONT_SIZE], eax

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_apply_style_str(rdi=str, rsi=len)
; Parses semicolon-separated inline CSS style="fill:...;stroke:..." on SVG elems.
; ============================================================================
_svg_apply_style_str:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi
    mov r13, rsi
    xor r14, r14
.loop:
    cmp r14, r13
    jae .done
    cmp byte [r12 + r14], ' '
    jbe .inc
    cmp byte [r12 + r14], ';'
    je .inc
    mov r15, r14
.fc:
    cmp r14, r13
    jae .done
    mov al, [r12 + r14]
    cmp al, ':'
    je .got_c
    cmp al, ';'
    je .inc
    inc r14
    jmp .fc
.got_c:
    mov rbx, r14
    sub rbx, r15                ; prop_len
    inc r14
    mov r8, r14                 ; val_start
.fs:
    cmp r14, r13
    jae .got_v
    cmp byte [r12 + r14], ';'
    je .got_v
    inc r14
    jmp .fs
.got_v:
    mov rcx, r14
    sub rcx, r8                 ; val_len
    ; Trim prop trailing ws
    lea rax, [r12 + r15]
.tp:
    test rbx, rbx
    jz .loop
    cmp byte [rax + rbx - 1], ' '
    ja .tp_ok
    dec rbx
    jmp .tp
.tp_ok:
    mov rdi, rax
    mov rsi, rbx
    lea rdx, [r12 + r8]
    call _svg_apply_paint_prop
    jmp .loop
.inc:
    inc r14
    jmp .loop
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_apply_common_attrs()
; Applies transform, fill, stroke, stroke-width, opacity, font-size, style
; from g_svg_attrs onto the current state.
; ============================================================================
_svg_apply_common_attrs:
    push rbx
    sub rsp, 24
    ; Check transform
    lea rdi, [rel sa_transform]
    mov esi, 9
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call _svg_find_attr
    test eax, eax
    jz .attrs_loop_init
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    call _svg_apply_transform

.attrs_loop_init:
    xor ebx, ebx
.aloop:
    cmp ebx, [rel g_svg_attr_cnt]
    jae .chk_style
    mov rax, rbx
    shl rax, 5
    lea r8, [rel g_svg_attrs]
    add r8, rax
    mov rdi, [r8 + XA_NPTR]
    mov rsi, [r8 + XA_NLEN]
    mov rdx, [r8 + XA_VPTR]
    mov rcx, [r8 + XA_VLEN]
    call _svg_apply_paint_prop
    inc ebx
    jmp .aloop

.chk_style:
    lea rdi, [rel sa_style]
    mov esi, 5
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call _svg_find_attr
    test eax, eax
    jz .done
    mov rdi, [rsp]
    mov rsi, [rsp + 8]
    call _svg_apply_style_str
.done:
    add rsp, 24
    pop rbx
    ret

; ============================================================================
; Internal: _svg_draw_rect()
; Renders <rect x y width height rx ry> (rounded or sharp).
; ============================================================================
_svg_draw_rect:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 72                 ; aligned
    ; [rbp-16]=x, [rbp-24]=y, [rbp-32]=w, [rbp-40]=h, [rbp-48]=rx, [rbp-56]=ry
    lea rdi, [rel sa_x]
    mov esi, 1
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 16], xmm0
    lea rdi, [rel sa_y]
    mov esi, 1
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 24], xmm0
    lea rdi, [rel sa_width]
    mov esi, 5
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 32], xmm0
    lea rdi, [rel sa_height]
    mov esi, 6
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 40], xmm0

    ucomisd xmm0, [rel svg_d0]
    jbe .done
    movsd xmm0, [rbp - 32]
    ucomisd xmm0, [rel svg_d0]
    jbe .done

    lea rdi, [rel sa_rx]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 48], xmm0
    lea rdi, [rel sa_ry]
    mov esi, 2
    movsd xmm0, [rbp - 48]
    call _svg_attr_double
    movsd [rbp - 56], xmm0

    mov dword [rel g_svg_edge_cnt], 0
    mov dword [rel g_svg_seg_cnt], 0

    movsd xmm4, [rbp - 48]
    ucomisd xmm4, [rel svg_d0]
    ja .rounded

    ; Sharp rectangle: 4 edges
    movsd xmm0, [rbp - 16]      ; x0
    movsd xmm1, [rbp - 24]      ; y0
    movsd xmm2, xmm0
    addsd xmm2, [rbp - 32]      ; x1
    movsd xmm3, xmm1
    call _svg_add_seg

    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 32]
    movsd xmm1, [rbp - 24]
    movsd xmm2, xmm0
    movsd xmm3, xmm1
    addsd xmm3, [rbp - 40]
    call _svg_add_seg

    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 32]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 40]
    movsd xmm2, [rbp - 16]
    movsd xmm3, xmm1
    call _svg_add_seg

    movsd xmm0, [rbp - 16]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 40]
    movsd xmm2, xmm0
    movsd xmm3, [rbp - 24]
    call _svg_add_seg
    jmp .raster

.rounded:
    ; Clamp rx <= w/2, ry <= h/2
    movsd xmm0, [rbp - 32]
    mulsd xmm0, [rel svg_dhalf]
    minsd xmm4, xmm0
    movsd [rbp - 48], xmm4
    movsd xmm5, [rbp - 56]
    movsd xmm0, [rbp - 40]
    mulsd xmm0, [rel svg_dhalf]
    minsd xmm5, xmm0
    movsd [rbp - 56], xmm5

    ; Build 32-vertex rounded rect using 4 quarter-circles (8 steps per corner)
    ; Corners: BR(0..8), BL(8..16), TL(16..24), TR(24..32)
    ; Store prev vertex in [rbp-64], [rbp-72]
    xor ebx, ebx                ; idx = 0..32
.rr_loop:
    cmp ebx, 33
    jge .raster
    mov eax, ebx
    and eax, 31
    lea r8, [rel svg_cos32]
    lea r9, [rel svg_sin32]
    movsd xmm2, [r8 + rax * 8]  ; cos
    movsd xmm3, [r9 + rax * 8]  ; sin
    mulsd xmm2, [rbp - 48]      ; rx * cos
    mulsd xmm3, [rbp - 56]      ; ry * sin

    ; Pick corner center (cx, cy) based on quadrant (ebx / 8) & 3
    mov ecx, ebx
    shr ecx, 3
    and ecx, 3
    cmp ecx, 0
    je .q_br
    cmp ecx, 1
    je .q_bl
    cmp ecx, 2
    je .q_tl
    ; TR: cx = x + w - rx, cy = y + ry
    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 32]
    subsd xmm0, [rbp - 48]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 56]
    jmp .q_add
.q_br:
    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 32]
    subsd xmm0, [rbp - 48]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 40]
    subsd xmm1, [rbp - 56]
    jmp .q_add
.q_bl:
    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 48]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 40]
    subsd xmm1, [rbp - 56]
    jmp .q_add
.q_tl:
    movsd xmm0, [rbp - 16]
    addsd xmm0, [rbp - 48]
    movsd xmm1, [rbp - 24]
    addsd xmm1, [rbp - 56]
.q_add:
    addsd xmm2, xmm0            ; vx
    addsd xmm3, xmm1            ; vy
    test ebx, ebx
    jz .rr_first
    movsd xmm0, [rbp - 64]
    movsd xmm1, [rbp - 72]
    movsd [rbp - 64], xmm2
    movsd [rbp - 72], xmm3
    call _svg_add_seg
    jmp .rr_next
.rr_first:
    movsd [rbp - 64], xmm2
    movsd [rbp - 72], xmm3
.rr_next:
    inc ebx
    jmp .rr_loop

.raster:
    call _svg_fill_edges
    call _svg_stroke_segs
.done:
    add rsp, 72
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _svg_draw_ellipse_common(xmm0=cx, xmm1=cy, xmm2=rx, xmm3=ry)
; Builds 32-segment closed ellipse polygon and renders fill + stroke.
; ============================================================================
_svg_draw_ellipse_common:
    ucomisd xmm2, [rel svg_d0]
    jbe .ret_now
    ucomisd xmm3, [rel svg_d0]
    jbe .ret_now
    push rbx
    sub rsp, 64                 ; [rsp]=cx, [rsp+8]=cy, [rsp+16]=rx, [rsp+24]=ry, [rsp+32]=px, [rsp+40]=py
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    movsd [rsp + 16], xmm2
    movsd [rsp + 24], xmm3

    mov dword [rel g_svg_edge_cnt], 0
    mov dword [rel g_svg_seg_cnt], 0

    xor ebx, ebx
.el_loop:
    cmp ebx, 33
    jge .el_rast
    mov eax, ebx
    and eax, 31
    lea r8, [rel svg_cos32]
    lea r9, [rel svg_sin32]
    movsd xmm2, [r8 + rax * 8]
    mulsd xmm2, [rsp + 16]
    addsd xmm2, [rsp]           ; vx
    movsd xmm3, [r9 + rax * 8]
    mulsd xmm3, [rsp + 24]
    addsd xmm3, [rsp + 8]       ; vy
    test ebx, ebx
    jz .el_first
    movsd xmm0, [rsp + 32]
    movsd xmm1, [rsp + 40]
    movsd [rsp + 32], xmm2
    movsd [rsp + 40], xmm3
    call _svg_add_seg
    jmp .el_next
.el_first:
    movsd [rsp + 32], xmm2
    movsd [rsp + 40], xmm3
.el_next:
    inc ebx
    jmp .el_loop

.el_rast:
    call _svg_fill_edges
    call _svg_stroke_segs
    add rsp, 64
    pop rbx
.ret_now:
    ret

; ============================================================================
; Internal: _svg_draw_circle() / _svg_draw_ellipse() / _svg_draw_line()
; ============================================================================
_svg_draw_circle:
    sub rsp, 40
    lea rdi, [rel sa_cx]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp], xmm0
    lea rdi, [rel sa_cy]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 8], xmm0
    lea rdi, [rel sa_r]
    mov esi, 1
    xorpd xmm0, xmm0
    call _svg_attr_double
    movapd xmm2, xmm0
    movapd xmm3, xmm0
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    call _svg_draw_ellipse_common
    add rsp, 40
    ret

_svg_draw_ellipse:
    sub rsp, 40
    lea rdi, [rel sa_cx]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp], xmm0
    lea rdi, [rel sa_cy]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 8], xmm0
    lea rdi, [rel sa_rx]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 16], xmm0
    lea rdi, [rel sa_ry]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movapd xmm3, xmm0
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    call _svg_draw_ellipse_common
    add rsp, 40
    ret

_svg_draw_line:
    sub rsp, 40
    lea rdi, [rel sa_x1]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp], xmm0
    lea rdi, [rel sa_y1]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 8], xmm0
    lea rdi, [rel sa_x2]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 16], xmm0
    lea rdi, [rel sa_y2]
    mov esi, 2
    xorpd xmm0, xmm0
    call _svg_attr_double
    movapd xmm3, xmm0
    mov dword [rel g_svg_edge_cnt], 0
    mov dword [rel g_svg_seg_cnt], 0
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    call _svg_add_seg
    call _svg_stroke_segs
    add rsp, 40
    ret

; ============================================================================
; Internal: _svg_draw_poly(edi=close_flag: 0=polyline, 1=polygon)
; ============================================================================
_svg_draw_poly:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64                 ; [rsp]=vp, [rsp+8]=vl, [rsp+16]=cons, [rsp+24..55]=fx,fy,px,py
    mov ebx, edi

    lea rdi, [rel sa_points]
    mov esi, 6
    lea rdx, [rsp]
    lea rcx, [rsp + 8]
    call _svg_find_attr
    test eax, eax
    jz .done

    mov r12, [rsp]
    mov r13, [rsp + 8]
    xor r14, r14                ; pos
    xor r15d, r15d              ; pt_count = 0
    mov dword [rel g_svg_edge_cnt], 0
    mov dword [rel g_svg_seg_cnt], 0

.loop:
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + 16]
    call _svg_parse_double
    cmp qword [rsp + 16], 0
    je .finish
    movsd [rsp + 56], xmm0      ; cur_x (use rsp+56? Wait: rsp size is 64 -> 0..63, rsp+56 is valid!)
    add r14, [rsp + 16]

    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rsp + 16]
    call _svg_parse_double
    cmp qword [rsp + 16], 0
    je .finish
    add r14, [rsp + 16]
    movapd xmm3, xmm0           ; cur_y
    movsd xmm2, [rsp + 56]      ; cur_x

    test r15d, r15d
    jz .first_pt
    movsd xmm0, [rsp + 40]      ; prev_x
    movsd xmm1, [rsp + 48]      ; prev_y
    movsd [rsp + 40], xmm2
    movsd [rsp + 48], xmm3
    call _svg_add_seg
    inc r15d
    jmp .loop
.first_pt:
    movsd [rsp + 24], xmm2      ; first_x
    movsd [rsp + 32], xmm3      ; first_y
    movsd [rsp + 40], xmm2      ; prev_x
    movsd [rsp + 48], xmm3      ; prev_y
    inc r15d
    jmp .loop

.finish:
    cmp r15d, 2
    jl .done
    test ebx, ebx
    jz .rast
    movsd xmm0, [rsp + 40]
    movsd xmm1, [rsp + 48]
    movsd xmm2, [rsp + 24]
    movsd xmm3, [rsp + 32]
    call _svg_add_seg
.rast:
    test ebx, ebx
    jz .only_stroke
    call _svg_fill_edges
.only_stroke:
    call _svg_stroke_segs
.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; Internal: _svg_flatten_quad(xmm0=x0,xmm1=y0,xmm2=cx,xmm3=cy,xmm4=x2,xmm5=y2)
; ============================================================================
_svg_flatten_quad:
    sub rsp, 88
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    movsd [rsp + 16], xmm2
    movsd [rsp + 24], xmm3
    movsd [rsp + 32], xmm4
    movsd [rsp + 40], xmm5
    movsd [rsp + 48], xmm0
    movsd [rsp + 56], xmm1
    mov dword [rsp + 64], 1
.ql:
    mov eax, [rsp + 64]
    cmp eax, 8
    jg .qd
    cvtsi2sd xmm6, eax
    mulsd xmm6, [rel svg_dinv8]
    movsd xmm7, [rel svg_d1]
    subsd xmm7, xmm6
    movsd xmm8, xmm7
    mulsd xmm8, xmm7
    movsd xmm9, xmm7
    mulsd xmm9, xmm6
    addsd xmm9, xmm9
    movsd xmm10, xmm6
    mulsd xmm10, xmm6

    movsd xmm2, [rsp]
    mulsd xmm2, xmm8
    movsd xmm0, [rsp + 16]
    mulsd xmm0, xmm9
    addsd xmm2, xmm0
    movsd xmm0, [rsp + 32]
    mulsd xmm0, xmm10
    addsd xmm2, xmm0

    movsd xmm3, [rsp + 8]
    mulsd xmm3, xmm8
    movsd xmm1, [rsp + 24]
    mulsd xmm1, xmm9
    addsd xmm3, xmm1
    movsd xmm1, [rsp + 40]
    mulsd xmm1, xmm10
    addsd xmm3, xmm1

    movsd [rsp + 72], xmm2
    movsd [rsp + 80], xmm3
    movsd xmm0, [rsp + 48]
    movsd xmm1, [rsp + 56]
    call _svg_add_seg
    movsd xmm2, [rsp + 72]
    movsd xmm3, [rsp + 80]
    movsd [rsp + 48], xmm2
    movsd [rsp + 56], xmm3
    inc dword [rsp + 64]
    jmp .ql
.qd:
    add rsp, 88
    ret

; ============================================================================
; Internal: _svg_flatten_cubic(rdi=pts_ptr: 8 doubles x0,y0,c1x,c1y,c2x,c2y,x3,y3)
; ============================================================================
_svg_flatten_cubic:
    push rbx
    sub rsp, 48                 ; [rsp]=prev_x, [rsp+8]=prev_y, [rsp+16]=nx, [rsp+24]=ny, [rsp+32]=step
    mov rbx, rdi
    movsd xmm0, [rbx]
    movsd xmm1, [rbx + 8]
    movsd [rsp], xmm0
    movsd [rsp + 8], xmm1
    mov dword [rsp + 32], 1
.cl:
    mov eax, [rsp + 32]
    cmp eax, 12
    jg .cd
    cvtsi2sd xmm6, eax
    mulsd xmm6, [rel svg_dinv12]    ; t
    movsd xmm7, [rel svg_d1]
    subsd xmm7, xmm6                ; u = 1-t
    ; b0 = u^3, b1 = 3*u^2*t, b2 = 3*u*t^2, b3 = t^3
    movsd xmm8, xmm7
    mulsd xmm8, xmm7
    movsd xmm9, xmm8
    mulsd xmm8, xmm7                ; b0 = u^3
    mulsd xmm9, xmm6
    mulsd xmm9, [rel svg_d3]        ; b1 = 3*u^2*t
    movsd xmm10, xmm6
    mulsd xmm10, xmm6
    movsd xmm11, xmm10
    mulsd xmm10, xmm7
    mulsd xmm10, [rel svg_d3]       ; b2 = 3*u*t^2
    mulsd xmm11, xmm6               ; b3 = t^3

    movsd xmm2, [rbx]
    mulsd xmm2, xmm8
    movsd xmm0, [rbx + 16]
    mulsd xmm0, xmm9
    addsd xmm2, xmm0
    movsd xmm0, [rbx + 32]
    mulsd xmm0, xmm10
    addsd xmm2, xmm0
    movsd xmm0, [rbx + 48]
    mulsd xmm0, xmm11
    addsd xmm2, xmm0                ; nx

    movsd xmm3, [rbx + 8]
    mulsd xmm3, xmm8
    movsd xmm1, [rbx + 24]
    mulsd xmm1, xmm9
    addsd xmm3, xmm1
    movsd xmm1, [rbx + 40]
    mulsd xmm1, xmm10
    addsd xmm3, xmm1
    movsd xmm1, [rbx + 56]
    mulsd xmm1, xmm11
    addsd xmm3, xmm1                ; ny

    movsd [rsp + 16], xmm2
    movsd [rsp + 24], xmm3
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    call _svg_add_seg
    movsd xmm2, [rsp + 16]
    movsd xmm3, [rsp + 24]
    movsd [rsp], xmm2
    movsd [rsp + 8], xmm3
    inc dword [rsp + 32]
    jmp .cl
.cd:
    add rsp, 48
    pop rbx
    ret

; ============================================================================
; Internal: _svg_draw_path()
; Parses SVG <path d="M/m/L/l/H/h/V/v/C/c/Q/q/Z/z ..."> commands.
; ============================================================================
_svg_draw_path:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 168                ; aligned
    ; [rbp-48]=d_ptr, [rbp-56]=d_len, [rbp-64]=cons
    ; [rbp-72]=cur_x, [rbp-80]=cur_y, [rbp-88]=start_x, [rbp-96]=start_y
    ; [rbp-160..rbp-97] = cubic pts[8] (64 bytes)
    ; [rbp-168]=cmd (dword)

    lea rdi, [rel sa_d]
    mov esi, 1
    lea rdx, [rbp - 48]
    lea rcx, [rbp - 56]
    call _svg_find_attr
    test eax, eax
    jz .done

    mov r12, [rbp - 48]
    mov r13, [rbp - 56]
    xor r14, r14                ; pos
    xor r15d, r15d              ; active cmd = 0
    xorpd xmm0, xmm0
    movsd [rbp - 72], xmm0
    movsd [rbp - 80], xmm0
    movsd [rbp - 88], xmm0
    movsd [rbp - 96], xmm0
    mov dword [rel g_svg_edge_cnt], 0
    mov dword [rel g_svg_seg_cnt], 0

.ploop:
    ; Skip whitespace and commas
.pskip:
    cmp r14, r13
    jae .prast
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .ps_inc
    cmp al, ','
    je .ps_inc
    jmp .pchk
.ps_inc:
    inc r14
    jmp .pskip

.pchk:
    ; Check if command letter (A..Z or a..z)
    mov ecx, eax
    or ecx, 32
    cmp cl, 'a'
    jb .pdispatch
    cmp cl, 'z'
    ja .pdispatch
    mov r15d, eax               ; new cmd
    inc r14

.pdispatch:
    cmp r15d, 'M'
    je .cmd_M
    cmp r15d, 'm'
    je .cmd_m
    cmp r15d, 'L'
    je .cmd_L
    cmp r15d, 'l'
    je .cmd_l
    cmp r15d, 'H'
    je .cmd_H
    cmp r15d, 'h'
    je .cmd_h
    cmp r15d, 'V'
    je .cmd_V
    cmp r15d, 'v'
    je .cmd_v
    cmp r15d, 'Q'
    je .cmd_Q
    cmp r15d, 'q'
    je .cmd_q
    cmp r15d, 'C'
    je .cmd_C
    cmp r15d, 'c'
    je .cmd_c
    cmp r15d, 'Z'
    je .cmd_Z
    cmp r15d, 'z'
    je .cmd_Z
    ; Unknown command: skip one char to avoid infinite loop
    inc r14
    jmp .ploop

.cmd_M:
    call .read_d
    jz .prast
    movsd [rbp - 72], xmm0
    movsd [rbp - 88], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 80], xmm0
    movsd [rbp - 96], xmm0
    mov r15d, 'L'               ; subsequent pairs are implicit L
    jmp .ploop

.cmd_m:
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 72], xmm0
    movsd [rbp - 88], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movsd [rbp - 80], xmm0
    movsd [rbp - 96], xmm0
    mov r15d, 'l'
    jmp .ploop

.cmd_L:
    call .read_d
    jz .prast
    movsd [rbp - 160], xmm0
    call .read_d
    jz .prast
    movapd xmm3, xmm0
    movsd xmm2, [rbp - 160]
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movsd [rbp - 72], xmm2
    movsd [rbp - 80], xmm3
    call _svg_add_seg
    jmp .ploop

.cmd_l:
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 160], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movapd xmm3, xmm0
    movsd xmm2, [rbp - 160]
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movsd [rbp - 72], xmm2
    movsd [rbp - 80], xmm3
    call _svg_add_seg
    jmp .ploop

.cmd_H:
    call .read_d
    jz .prast
    movapd xmm2, xmm0
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movapd xmm3, xmm1
    movsd [rbp - 72], xmm2
    call _svg_add_seg
    jmp .ploop

.cmd_h:
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movapd xmm2, xmm0
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movapd xmm3, xmm1
    movsd [rbp - 72], xmm2
    call _svg_add_seg
    jmp .ploop

.cmd_V:
    call .read_d
    jz .prast
    movapd xmm3, xmm0
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movapd xmm2, xmm0
    movsd [rbp - 80], xmm3
    call _svg_add_seg
    jmp .ploop

.cmd_v:
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movapd xmm3, xmm0
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movapd xmm2, xmm0
    movsd [rbp - 80], xmm3
    call _svg_add_seg
    jmp .ploop

.cmd_Q:
    call .read_d
    jz .prast
    movsd [rbp - 160], xmm0     ; cx
    call .read_d
    jz .prast
    movsd [rbp - 152], xmm0     ; cy
    call .read_d
    jz .prast
    movsd [rbp - 144], xmm0     ; x2
    call .read_d
    jz .prast
    movapd xmm5, xmm0           ; y2
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    movsd xmm4, [rbp - 144]
    movsd [rbp - 72], xmm4
    movsd [rbp - 80], xmm5
    call _svg_flatten_quad
    jmp .ploop

.cmd_q:
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 160], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movsd [rbp - 152], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 144], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movapd xmm5, xmm0
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 160]
    movsd xmm3, [rbp - 152]
    movsd xmm4, [rbp - 144]
    movsd [rbp - 72], xmm4
    movsd [rbp - 80], xmm5
    call _svg_flatten_quad
    jmp .ploop

.cmd_C:
    movsd xmm0, [rbp - 72]
    movsd [rbp - 160], xmm0
    movsd xmm0, [rbp - 80]
    movsd [rbp - 152], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 144], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 136], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 128], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 120], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 112], xmm0
    movsd [rbp - 72], xmm0
    call .read_d
    jz .prast
    movsd [rbp - 104], xmm0
    movsd [rbp - 80], xmm0
    lea rdi, [rbp - 160]
    call _svg_flatten_cubic
    jmp .ploop

.cmd_c:
    movsd xmm0, [rbp - 72]
    movsd [rbp - 160], xmm0
    movsd xmm0, [rbp - 80]
    movsd [rbp - 152], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 144], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movsd [rbp - 136], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 128], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movsd [rbp - 120], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 72]
    movsd [rbp - 112], xmm0
    call .read_d
    jz .prast
    addsd xmm0, [rbp - 80]
    movsd [rbp - 104], xmm0
    movsd xmm0, [rbp - 112]
    movsd [rbp - 72], xmm0
    movsd xmm0, [rbp - 104]
    movsd [rbp - 80], xmm0
    lea rdi, [rbp - 160]
    call _svg_flatten_cubic
    jmp .ploop

.cmd_Z:
    movsd xmm0, [rbp - 72]
    movsd xmm1, [rbp - 80]
    movsd xmm2, [rbp - 88]
    movsd xmm3, [rbp - 96]
    movsd [rbp - 72], xmm2
    movsd [rbp - 80], xmm3
    call _svg_add_seg
    xor r15d, r15d
    jmp .ploop

; Local helper: reads double at r12+r14, advances r14, sets ZF=1 on EOF/fail
.read_d:
    lea rdi, [r12 + r14]
    mov rsi, r13
    sub rsi, r14
    lea rdx, [rbp - 64]
    call _svg_parse_double
    mov rax, [rbp - 64]
    add r14, rax
    test rax, rax
    ret

.prast:
    call _svg_fill_edges
    call _svg_stroke_segs
.done:
    add rsp, 168
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _svg_draw_text(rdi=txt_ptr, esi=txt_len)
; Renders <text x y> onto the SVG canvas using TTF (if active) or fb_draw_text.
; ============================================================================
_svg_draw_text:
    test rdi, rdi
    jz .ret_now
    test esi, esi
    jle .ret_now

    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64                 ; [rsp..rsp+31]=Framebuffer, [rsp+32]=tx, [rsp+36]=ty, [rsp+40]=col, [rsp+44]=px
    mov r12, rdi
    mov r13d, esi

    ; Construct temporary Framebuffer pointing at SVG canvas
    mov rax, [rel g_svg_pixels]
    mov [rsp + FB_PIXELS], rax
    mov qword [rsp + FB_ALLOC_SIZE], 0
    mov eax, [rel g_svg_w]
    mov [rsp + FB_WIDTH], eax
    shl eax, 2
    mov [rsp + FB_STRIDE], eax
    mov eax, [rel g_svg_h]
    mov [rsp + FB_HEIGHT], eax

    lea rdi, [rel sa_x]
    mov esi, 1
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rsp + 48], xmm0
    lea rdi, [rel sa_y]
    mov esi, 1
    xorpd xmm0, xmm0
    call _svg_attr_double
    movapd xmm1, xmm0
    movsd xmm0, [rsp + 48]
    call _svg_xform_pt
    cvttsd2si r14d, xmm0        ; screen x
    cvttsd2si r15d, xmm1        ; screen y (baseline in SVG)

    call _svg_cur_state
    cmp byte [rax + SST_HAS_FILL], 0
    je .done
    mov ecx, [rax + SST_FILL_COL]
    or ecx, 0xFF000000
    mov [rsp + 40], ecx
    mov eax, [rax + SST_FONT_SIZE]
    mov [rsp + 44], eax         ; px_size
    ; Shift y up by ~ascent (px_size * 3 / 4) so SVG baseline aligns cleanly
    mov edx, eax
    imul edx, 3
    shr edx, 2
    sub r15d, edx

    call ttf_is_active
    test eax, eax
    jz .fb_fallback

    ; Draw via TrueType at requested font-size!
    xor ebx, ebx
.ttf_loop:
    cmp ebx, r13d
    jge .done
    mov rdi, rsp
    mov esi, r14d
    mov edx, r15d
    movzx ecx, byte [r12 + rbx]
    mov r8d, [rsp + 44]
    mov r9d, [rsp + 40]
    call ttf_draw_char
    add r14d, eax
    inc ebx
    jmp .ttf_loop

.fb_fallback:
    mov rdi, rsp
    mov esi, r14d
    mov edx, r15d
    mov rcx, r12
    mov r8d, r13d
    mov r9d, [rsp + 40]
    sub rsp, 16
    mov qword [rsp], 0
    call fb_draw_text
    add rsp, 16

.done:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.ret_now:
    ret

; ============================================================================
; Internal: _svg_setup_canvas(rdi=img_asset_ptr, esi=req_w, edx=req_h) -> eax (0 ok, -1 err)
; Reads width, height, viewBox from g_svg_attrs, allocates BGRA canvas, sets
; root state [0] with viewBox scale/translate.
; ============================================================================
_svg_setup_canvas:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 120                ; 4 pushes + ret + 120 = 160 (16-byte aligned!)
    ; [rbp-40]=img_asset, [rbp-44]=req_w, [rbp-48]=req_h
    ; [rbp-56]=w_dbl, [rbp-64]=h_dbl, [rbp-72]=vb_x, [rbp-80]=vb_y, [rbp-88]=vb_w, [rbp-96]=vb_h
    ; [rbp-104]=vp, [rbp-112]=vl, [rbp-120]=cons
    mov [rbp - 40], rdi
    mov [rbp - 44], esi
    mov [rbp - 48], edx

    xorpd xmm0, xmm0
    movsd [rbp - 72], xmm0
    movsd [rbp - 80], xmm0
    movsd [rbp - 88], xmm0
    movsd [rbp - 96], xmm0

    ; Parse optional viewBox="vx vy vw vh"
    lea rdi, [rel sa_viewbox]
    mov esi, 7
    lea rdx, [rbp - 104]
    lea rcx, [rbp - 112]
    call _svg_find_attr
    test eax, eax
    jz .no_vb
    mov r12, [rbp - 104]
    mov r13, [rbp - 112]
    xor ebx, ebx
    lea rdi, [r12 + rbx]
    mov rsi, r13
    sub rsi, rbx
    lea rdx, [rbp - 120]
    call _svg_parse_double
    movsd [rbp - 72], xmm0
    add rbx, [rbp - 120]
    lea rdi, [r12 + rbx]
    mov rsi, r13
    sub rsi, rbx
    lea rdx, [rbp - 120]
    call _svg_parse_double
    movsd [rbp - 80], xmm0
    add rbx, [rbp - 120]
    lea rdi, [r12 + rbx]
    mov rsi, r13
    sub rsi, rbx
    lea rdx, [rbp - 120]
    call _svg_parse_double
    movsd [rbp - 88], xmm0
    add rbx, [rbp - 120]
    lea rdi, [r12 + rbx]
    mov rsi, r13
    sub rsi, rbx
    lea rdx, [rbp - 120]
    call _svg_parse_double
    movsd [rbp - 96], xmm0

.no_vb:
    ; Parse width & height attrs (fallback to req_w/req_h -> viewBox -> 300x150)
    lea rdi, [rel sa_width]
    mov esi, 5
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 56], xmm0
    lea rdi, [rel sa_height]
    mov esi, 6
    xorpd xmm0, xmm0
    call _svg_attr_double
    movsd [rbp - 64], xmm0

    movsd xmm0, [rbp - 56]
    ucomisd xmm0, [rel svg_d0]
    ja .w_set
    cmp dword [rbp - 44], 0
    jle .w_vb
    cvtsi2sd xmm0, dword [rbp - 44]
    jmp .w_set
.w_vb:
    movsd xmm0, [rbp - 88]
    ucomisd xmm0, [rel svg_d0]
    ja .w_set
    movsd xmm0, [rel svg_d300]
.w_set:
    movsd [rbp - 56], xmm0

    movsd xmm0, [rbp - 64]
    ucomisd xmm0, [rel svg_d0]
    ja .h_set
    cmp dword [rbp - 48], 0
    jle .h_vb
    cvtsi2sd xmm0, dword [rbp - 48]
    jmp .h_set
.h_vb:
    movsd xmm0, [rbp - 96]
    ucomisd xmm0, [rel svg_d0]
    ja .h_set
    movsd xmm0, [rel svg_d150]
.h_set:
    movsd [rbp - 64], xmm0

    ; Clamp to SVG_MAX_W x SVG_MAX_H preserving aspect ratio
    movsd xmm0, [rbp - 56]
    movsd xmm1, [rbp - 64]
    ucomisd xmm0, [rel svg_d800]
    jbe .chk_maxh
    movsd xmm2, [rel svg_d800]
    divsd xmm2, xmm0
    mulsd xmm0, xmm2
    mulsd xmm1, xmm2
.chk_maxh:
    ucomisd xmm1, [rel svg_d600]
    jbe .dims_int
    movsd xmm2, [rel svg_d600]
    divsd xmm2, xmm1
    mulsd xmm0, xmm2
    mulsd xmm1, xmm2
.dims_int:
    cvttsd2si r12d, xmm0        ; final w
    cvttsd2si r13d, xmm1        ; final h
    cmp r12d, 1
    jge .wi_ok
    mov r12d, 1
.wi_ok:
    cmp r13d, 1
    jge .hi_ok
    mov r13d, 1
.hi_ok:
    cmp r12d, SVG_MAX_W
    jle .wi_ok2
    mov r12d, SVG_MAX_W
.wi_ok2:
    cmp r13d, SVG_MAX_H
    jle .hi_ok2
    mov r13d, SVG_MAX_H
.hi_ok2:
    mov [rel g_svg_w], r12d
    mov [rel g_svg_h], r13d

    ; Allocate scratch buffer once if not already allocated
    cmp qword [rel g_svg_scratch], 0
    jne .alloc_pix
    mov rdi, SVG_SCRATCH_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_svg_scratch], rax

.alloc_pix:
    mov eax, r12d
    imul rax, r13
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov rbx, rax                ; alloc_size
    mov rdi, rbx
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rel g_svg_pixels], rax

    mov r8, [rbp - 40]          ; img_asset_ptr
    mov [r8 + IMG_PIXELS], rax
    mov [r8 + IMG_ALLOC_SIZE], rbx
    mov [r8 + IMG_WIDTH], r12d
    mov [r8 + IMG_HEIGHT], r13d
    mov dword [r8 + IMG_VALID], 1

    ; Initialize root SVG graphics state [0]
    mov dword [rel g_svg_sp], 0
    mov dword [rel g_svg_skip_dep], 0
    lea r9, [rel g_svg_stack]
    movsd xmm0, [rel svg_d1]
    movsd xmm1, [rel svg_d1]
    xorpd xmm2, xmm2
    xorpd xmm3, xmm3

    ; Apply viewBox transform if vb_w > 0 && vb_h > 0
    movsd xmm4, [rbp - 88]
    ucomisd xmm4, [rel svg_d0]
    jbe .st_init
    movsd xmm5, [rbp - 96]
    ucomisd xmm5, [rel svg_d0]
    jbe .st_init
    cvtsi2sd xmm0, r12d
    divsd xmm0, xmm4            ; sx = w / vb_w
    cvtsi2sd xmm1, r13d
    divsd xmm1, xmm5            ; sy = h / vb_h
    xorpd xmm2, xmm2
    subsd xmm2, [rbp - 72]
    mulsd xmm2, xmm0            ; tx = -vb_x * sx
    xorpd xmm3, xmm3
    subsd xmm3, [rbp - 80]
    mulsd xmm3, xmm1            ; ty = -vb_y * sy

.st_init:
    movsd [r9 + SST_SX], xmm0
    movsd [r9 + SST_SY], xmm1
    movsd [r9 + SST_TX], xmm2
    movsd [r9 + SST_TY], xmm3
    movsd xmm4, [rel svg_d1]
    movsd [r9 + SST_STROKE_W], xmm4
    movsd [r9 + SST_OPACITY], xmm4
    mov dword [r9 + SST_FILL_COL], 0xFF000000
    mov dword [r9 + SST_STROKE_COL], 0xFF000000
    mov byte [r9 + SST_HAS_FILL], 1
    mov byte [r9 + SST_HAS_STROKE], 0
    mov dword [r9 + SST_FONT_SIZE], 15
    call _svg_apply_common_attrs

    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 120
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; Internal: _svg_dispatch_elem(rdi=tag_ptr, rsi=tag_len, rdx=txt_ptr, ecx=txt_len)
; Dispatches shape rendering using current g_svg_attrs (pushes/pops temp state).
; ============================================================================
_svg_dispatch_elem:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                ; tag_ptr
    mov r13, rsi                ; tag_len
    mov r14, rdx                ; txt_ptr
    mov r15d, ecx               ; txt_len

    call _svg_push_state
    call _svg_apply_common_attrs

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_rect]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_rect

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_circle]
    mov ecx, 6
    call str_eq_ci
    test eax, eax
    jnz .do_circle

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_ellipse]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_ellipse

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_line]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_line

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_polyline]
    mov ecx, 8
    call str_eq_ci
    test eax, eax
    jnz .do_polyline

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_polygon]
    mov ecx, 7
    call str_eq_ci
    test eax, eax
    jnz .do_polygon

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_path]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_path

    mov rdi, r12
    mov rsi, r13
    lea rdx, [rel st_text]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .do_text
    jmp .done

.do_rect:
    call _svg_draw_rect
    jmp .done
.do_circle:
    call _svg_draw_circle
    jmp .done
.do_ellipse:
    call _svg_draw_ellipse
    jmp .done
.do_line:
    call _svg_draw_line
    jmp .done
.do_polyline:
    xor edi, edi
    call _svg_draw_poly
    jmp .done
.do_polygon:
    mov edi, 1
    call _svg_draw_poly
    jmp .done
.do_path:
    call _svg_draw_path
    jmp .done
.do_text:
    mov rdi, r14
    mov esi, r15d
    call _svg_draw_text

.done:
    call _svg_pop_state
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; svg_decode_xml(rdi=xml_ptr, rsi=xml_len, rdx=img_asset_ptr, ecx=req_w, r8d=req_h)
;   -> rax = 0 ok, -1 err
; Parses standalone SVG XML buffer and renders into img_asset_ptr.
; ============================================================================
svg_decode_xml:
    test rdi, rdi
    jz .err_early
    test rsi, rsi
    jle .err_early
    test rdx, rdx
    jz .err_early

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; aligned
    ; [rbp-48]=img_asset, [rbp-52]=req_w, [rbp-56]=req_h, [rbp-60]=inited
    ; [rbp-72]=tag_ptr, [rbp-80]=tag_len, [rbp-88]=self_close
    mov [rbp - 48], rdx
    mov [rbp - 52], ecx
    mov [rbp - 56], r8d
    mov dword [rbp - 60], 0
    mov dword [rel g_svg_skip_dep], 0

    mov r12, rdi                ; xml_ptr
    mov r13, rsi                ; xml_len
    xor r14, r14                ; pos

.xml_loop:
    cmp r14, r13
    jae .xml_done
    ; Scan to next '<'
    cmp byte [r12 + r14], '<'
    je .got_lt
    inc r14
    jmp .xml_loop

.got_lt:
    inc r14
    cmp r14, r13
    jae .xml_done
    movzx eax, byte [r12 + r14]
    cmp al, '?'
    je .skip_gt
    cmp al, '!'
    je .skip_comment
    cmp al, '/'
    je .handle_close

    ; Parse opening tag name
    mov r15, r14
.tn_scan:
    cmp r14, r13
    jae .xml_done
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .tn_end
    cmp al, '>'
    je .tn_end
    cmp al, '/'
    je .tn_end
    inc r14
    jmp .tn_scan
.tn_end:
    lea rax, [r12 + r15]
    mov [rbp - 72], rax
    mov rax, r14
    sub rax, r15
    mov [rbp - 80], rax

    ; Parse attributes into g_svg_attrs[]
    mov dword [rel g_svg_attr_cnt], 0
    mov qword [rbp - 88], 0     ; self_close = 0
.attr_loop:
    cmp r14, r13
    jae .xml_done
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .a_ws
    cmp al, '>'
    je .a_gt
    cmp al, '/'
    je .a_slash

    mov r15, r14                ; attr name start
.an_scan:
    cmp r14, r13
    jae .xml_done
    movzx eax, byte [r12 + r14]
    cmp al, '='
    je .an_end
    cmp al, ' '
    jbe .an_end
    cmp al, '>'
    je .an_end
    cmp al, '/'
    je .an_end
    inc r14
    jmp .an_scan
.an_end:
    mov rbx, r14
    sub rbx, r15                ; an_len
    ; Skip ws to '='
.av_ws1:
    cmp r14, r13
    jae .xml_done
    cmp byte [r12 + r14], ' '
    ja .av_eq
    inc r14
    jmp .av_ws1
.av_eq:
    cmp byte [r12 + r14], '='
    jne .attr_loop
    inc r14
.av_ws2:
    cmp r14, r13
    jae .xml_done
    cmp byte [r12 + r14], ' '
    ja .av_val
    inc r14
    jmp .av_ws2
.av_val:
    movzx ecx, byte [r12 + r14]
    cmp cl, '"'
    je .av_q
    cmp cl, "'"
    je .av_q
    mov r8, r14
.av_unq:
    cmp r14, r13
    jae .av_store
    movzx eax, byte [r12 + r14]
    cmp al, ' '
    jbe .av_store
    cmp al, '>'
    je .av_store
    inc r14
    jmp .av_unq
.av_q:
    inc r14
    mov r8, r14
.av_qscan:
    cmp r14, r13
    jae .av_store
    cmp byte [r12 + r14], cl
    je .av_qend
    inc r14
    jmp .av_qscan
.av_qend:
    mov r9, r14
    sub r9, r8
    inc r14
    jmp .av_save
.av_store:
    mov r9, r14
    sub r9, r8
.av_save:
    mov eax, [rel g_svg_attr_cnt]
    cmp eax, SVG_MAX_ATTRS
    jae .attr_loop
    mov ecx, eax
    inc eax
    mov [rel g_svg_attr_cnt], eax
    shl rcx, 5
    lea rdx, [rel g_svg_attrs]
    add rdx, rcx
    lea rcx, [r12 + r15]
    mov [rdx + XA_NPTR], rcx
    mov [rdx + XA_NLEN], rbx
    lea rcx, [r12 + r8]
    mov [rdx + XA_VPTR], rcx
    mov [rdx + XA_VLEN], r9
    jmp .attr_loop

.a_ws:
    inc r14
    jmp .attr_loop
.a_slash:
    inc r14
    cmp r14, r13
    jae .xml_done
    cmp byte [r12 + r14], '>'
    jne .attr_loop
    mov qword [rbp - 88], 1
    inc r14
    jmp .tag_ready
.a_gt:
    inc r14

.tag_ready:
    ; Skip inside <defs> / <style>
    cmp dword [rel g_svg_skip_dep], 0
    je .chk_svg_root
    cmp qword [rbp - 88], 0
    jne .xml_loop
    inc dword [rel g_svg_skip_dep]
    jmp .xml_loop

.chk_svg_root:
    cmp dword [rbp - 60], 0
    jne .chk_inner_tags
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    lea rdx, [rel st_svg]
    mov ecx, 3
    call str_eq_ci
    test eax, eax
    jz .xml_loop
    mov rdi, [rbp - 48]
    mov esi, [rbp - 52]
    mov edx, [rbp - 56]
    call _svg_setup_canvas
    test eax, eax
    js .fail
    mov dword [rbp - 60], 1
    jmp .xml_loop

.chk_inner_tags:
    ; Check <defs> / <style>
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    lea rdx, [rel st_defs]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .enter_skip
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    lea rdx, [rel st_style]
    mov ecx, 5
    call str_eq_ci
    test eax, eax
    jnz .enter_skip

    ; Check <g>
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    lea rdx, [rel st_g]
    mov ecx, 1
    call str_eq_ci
    test eax, eax
    jz .chk_text_tag
    cmp qword [rbp - 88], 0
    jne .xml_loop               ; self-closing <g/>
    call _svg_push_state
    call _svg_apply_common_attrs
    jmp .xml_loop

.enter_skip:
    cmp qword [rbp - 88], 0
    jne .xml_loop
    mov dword [rel g_svg_skip_dep], 1
    jmp .xml_loop

.chk_text_tag:
    xor rdx, rdx
    xor ecx, ecx
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    lea rax, [rel st_text]
    push rdx
    push rcx
    mov rdx, rax
    mov ecx, 4
    call str_eq_ci
    pop rcx
    pop rdx
    test eax, eax
    jz .disp_shape
    cmp qword [rbp - 88], 0
    jne .xml_loop
    ; Capture inner text up to '<'
    lea rdx, [r12 + r14]
    mov r8, r14
.txt_scan:
    cmp r14, r13
    jae .txt_end
    cmp byte [r12 + r14], '<'
    je .txt_end
    inc r14
    jmp .txt_scan
.txt_end:
    mov rcx, r14
    sub rcx, r8

.disp_shape:
    mov rdi, [rbp - 72]
    mov rsi, [rbp - 80]
    call _svg_dispatch_elem
    jmp .xml_loop

.handle_close:
    inc r14                     ; skip '/'
    mov r15, r14
.cl_scan:
    cmp r14, r13
    jae .xml_done
    movzx eax, byte [r12 + r14]
    cmp al, '>'
    je .cl_end
    cmp al, ' '
    jbe .cl_end
    inc r14
    jmp .cl_scan
.cl_end:
    mov rbx, r14
    sub rbx, r15
.cl_gt:
    cmp r14, r13
    jae .xml_done
    cmp byte [r12 + r14], '>'
    je .cl_got_gt
    inc r14
    jmp .cl_gt
.cl_got_gt:
    inc r14
    cmp dword [rel g_svg_skip_dep], 0
    je .cl_chk_g
    dec dword [rel g_svg_skip_dep]
    jmp .xml_loop
.cl_chk_g:
    lea rdi, [r12 + r15]
    mov rsi, rbx
    lea rdx, [rel st_g]
    mov ecx, 1
    call str_eq_ci
    test eax, eax
    jz .xml_loop
    call _svg_pop_state
    jmp .xml_loop

.skip_comment:
    lea rax, [r14 + 3]
    cmp rax, r13
    jae .skip_gt
    cmp byte [r12 + r14 + 1], '-'
    jne .skip_gt
    cmp byte [r12 + r14 + 2], '-'
    jne .skip_gt
    add r14, 3
.cmt_loop:
    lea rax, [r14 + 2]
    cmp rax, r13
    jae .xml_done
    cmp byte [r12 + r14], '-'
    jne .cmt_inc
    cmp byte [r12 + r14 + 1], '-'
    jne .cmt_inc
    cmp byte [r12 + r14 + 2], '>'
    jne .cmt_inc
    add r14, 3
    jmp .xml_loop
.cmt_inc:
    inc r14
    jmp .cmt_loop

.skip_gt:
    cmp r14, r13
    jae .xml_done
    mov al, [r12 + r14]
    inc r14
    cmp al, '>'
    je .xml_loop
    jmp .skip_gt

.xml_done:
    cmp dword [rbp - 60], 0
    je .fail
    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
.err_early:
    mov rax, -1
    ret

; ============================================================================
; Internal: _svg_load_dom_attrs(rdi=doc_ptr, esi=node_idx)
; Copies DOM node's attribute linked list into g_svg_attrs[].
; ============================================================================
_svg_load_dom_attrs:
    mov dword [rel g_svg_attr_cnt], 0
    mov r8, [rdi + DOC_NODES_PTR]
    movsxd rcx, esi
    shl rcx, 7
    mov eax, [r8 + rcx + NODE_FIRST_ATTR]
    mov r9, [rdi + DOC_ATTRS_PTR]
    mov r10d, [rdi + DOC_ATTR_COUNT]
.loop:
    test eax, eax
    js .done
    cmp eax, r10d
    jge .done
    mov edx, [rel g_svg_attr_cnt]
    cmp edx, SVG_MAX_ATTRS
    jae .done
    movsxd rcx, eax
    shl rcx, 5
    lea r11, [r9 + rcx]         ; DomAttr*

    mov ecx, edx
    inc edx
    mov [rel g_svg_attr_cnt], edx
    shl rcx, 5
    lea rdx, [rel g_svg_attrs]
    add rdx, rcx
    mov rax, [r11 + ATTR_NAME_PTR]
    mov [rdx + XA_NPTR], rax
    mov eax, [r11 + ATTR_NAME_LEN]
    mov [rdx + XA_NLEN], rax
    mov rax, [r11 + ATTR_VAL_PTR]
    mov [rdx + XA_VPTR], rax
    mov eax, [r11 + ATTR_VAL_LEN]
    mov [rdx + XA_VLEN], rax

    mov eax, [r11 + ATTR_NEXT]
    jmp .loop
.done:
    ret

; ============================================================================
; Internal: _svg_walk_dom(rdi=doc_ptr, esi=node_idx)
; Recursively renders DOM subtree under an inline <svg> element.
; ============================================================================
_svg_walk_dom:
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24                 ; aligned
    mov rbx, rdi                ; doc_ptr
    mov r12d, esi               ; node_idx

    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    lea r13, [rax + rcx]        ; DomNode*
    cmp dword [r13 + NODE_TYPE], NODE_ELEMENT
    jne .done

    ; Tag name: for SVG children most are TAG_UNKNOWN (name in NODE_TEXT_PTR/LEN)
    mov r14, [r13 + NODE_TEXT_PTR]
    mov r15d, [r13 + NODE_TEXT_LEN]
    cmp dword [r13 + NODE_TAG_ID], TAG_STYLE
    je .done
    test r14, r14
    jz .walk_kids
    test r15d, r15d
    jle .walk_kids

    ; Skip <defs>
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel st_defs]
    mov ecx, 4
    call str_eq_ci
    test eax, eax
    jnz .done

    ; Load attributes of this DOM node
    mov rdi, rbx
    mov esi, r12d
    call _svg_load_dom_attrs

    ; Check <g>: push state, walk children, pop state
    mov rdi, r14
    mov rsi, r15
    lea rdx, [rel st_g]
    mov ecx, 1
    call str_eq_ci
    test eax, eax
    jz .not_g
    call _svg_push_state
    call _svg_apply_common_attrs
    mov r12d, [r13 + NODE_FIRST_CHILD]
.g_kids:
    test r12d, r12d
    js .g_pop
    mov rdi, rbx
    mov esi, r12d
    call _svg_walk_dom
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .g_kids
.g_pop:
    call _svg_pop_state
    jmp .done

.not_g:
    ; If <text>, find first NODE_TEXT child for text content
    xor rdx, rdx
    xor ecx, ecx
    mov r8d, [r13 + NODE_FIRST_CHILD]
    test r8d, r8d
    js .disp
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd r9, r8d
    shl r9, 7
    cmp dword [rax + r9 + NODE_TYPE], NODE_TEXT
    jne .disp
    mov rdx, [rax + r9 + NODE_TEXT_PTR]
    mov ecx, [rax + r9 + NODE_TEXT_LEN]
.disp:
    mov rdi, r14
    mov rsi, r15
    call _svg_dispatch_elem

.walk_kids:
    mov r12d, [r13 + NODE_FIRST_CHILD]
.k_loop:
    test r12d, r12d
    js .done
    mov rdi, rbx
    mov esi, r12d
    call _svg_walk_dom
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .k_loop

.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; svg_render_dom_node(rdi=doc_ptr, esi=svg_node_idx, rdx=img_asset_ptr) -> rax (0 ok, -1 err)
; Renders an inline DOM <svg> subtree directly into img_asset_ptr.
; ============================================================================
svg_render_dom_node:
    test rdi, rdi
    jz .err
    test esi, esi
    js .err
    cmp esi, [rdi + DOC_NODE_COUNT]
    jge .err
    test rdx, rdx
    jz .err

    push rbx
    push r12
    push r13
    mov rbx, rdi                ; doc_ptr
    mov r12d, esi               ; svg_node_idx
    mov r13, rdx                ; img_asset_ptr

    call _svg_load_dom_attrs
    mov rdi, r13
    xor esi, esi
    xor edx, edx
    call _svg_setup_canvas
    test eax, eax
    js .fail

    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    mov r12d, [rax + rcx + NODE_FIRST_CHILD]
.child_loop:
    test r12d, r12d
    js .ok
    mov rdi, rbx
    mov esi, r12d
    call _svg_walk_dom
    mov rax, [rbx + DOC_NODES_PTR]
    movsxd rcx, r12d
    shl rcx, 7
    mov r12d, [rax + rcx + NODE_NEXT_SIBLING]
    jmp .child_loop

.ok:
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
.err:
    mov rax, -1
    ret
