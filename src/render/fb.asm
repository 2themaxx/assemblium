; src/render/fb.asm - 32-bit BGRA Software Framebuffer & 2D Drawing Primitives
; Zero libc, zero external libraries. Pure x86-64 NASM Assembly.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, font_get_glyph
extern font_prop_advance, font_prop_glyph, font_measure_text
extern ttf_is_active, ttf_draw_char, ttf_measure_char, ttf_measure_text
extern utf8_decode_next

section .text

global fb_init, fb_resize, fb_free, fb_clear
global fb_fill_rect, fb_fill_rect_clipped, fb_draw_rect_outline
global fb_fill_rounded_rect, fb_fill_rounded_rect_r, fb_draw_hline
global fb_draw_char, fb_draw_text, fb_draw_text_bold, fb_draw_text_scaled, fb_draw_text_mono
global fb_measure_text, fb_measure_text_scaled, fb_blit_image_scaled, fb_blit_image_tiled

; ----------------------------------------------------------------------------
; fb_init(rdi=fb_ptr, rsi=width, rdx=height) -> rax (0 ok, -1 err)
; ----------------------------------------------------------------------------
fb_init:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13d, edx
    test r12d, r12d
    jle .fail
    test r13d, r13d
    jle .fail
    cmp r12d, 8192
    ja .fail
    cmp r13d, 8192
    ja .fail

    mov eax, r12d
    imul rax, r13
    shl rax, 2                  ; width * height * 4
    add rax, 4095
    and rax, ~4095
    push rax                    ; save alloc_size
    mov rdi, rax
    call mem_alloc_pages
    pop rcx                     ; alloc_size
    test rax, rax
    jz .fail

    mov [rbx + FB_PIXELS], rax
    mov [rbx + FB_ALLOC_SIZE], rcx
    mov [rbx + FB_WIDTH], r12d
    mov [rbx + FB_HEIGHT], r13d
    mov eax, r12d
    shl eax, 2
    mov [rbx + FB_STRIDE], eax
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.fail:
    mov qword [rbx + FB_PIXELS], 0
    mov qword [rbx + FB_ALLOC_SIZE], 0
    mov dword [rbx + FB_WIDTH], 0
    mov dword [rbx + FB_HEIGHT], 0
    mov dword [rbx + FB_STRIDE], 0
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; fb_free(rdi=fb_ptr)
; ----------------------------------------------------------------------------
fb_free:
    push rbx
    mov rbx, rdi
    mov rdi, [rbx + FB_PIXELS]
    mov rsi, [rbx + FB_ALLOC_SIZE]
    test rdi, rdi
    jz .clear_fields
    call mem_free_pages
.clear_fields:
    mov qword [rbx + FB_PIXELS], 0
    mov qword [rbx + FB_ALLOC_SIZE], 0
    mov dword [rbx + FB_WIDTH], 0
    mov dword [rbx + FB_HEIGHT], 0
    mov dword [rbx + FB_STRIDE], 0
    pop rbx
    ret

; ----------------------------------------------------------------------------
; fb_resize(rdi=fb_ptr, rsi=width, rdx=height) -> rax (0 ok, -1 err)
; ----------------------------------------------------------------------------
fb_resize:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13d, edx
    ; If dimensions unchanged and buffer exists, nothing to do
    cmp dword [rbx + FB_WIDTH], r12d
    jne .realloc
    cmp dword [rbx + FB_HEIGHT], r13d
    jne .realloc
    cmp qword [rbx + FB_PIXELS], 0
    je .realloc
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.realloc:
    mov rdi, rbx
    call fb_free
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    call fb_init
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; fb_clear(rdi=fb_ptr, rsi=color_argb)
; SSE2 vectorized fill: 64 bytes (16 pixels) per iteration + clean tail.
; ----------------------------------------------------------------------------
fb_clear:
    mov rdx, [rdi + FB_PIXELS]
    test rdx, rdx
    jz .done
    mov ecx, [rdi + FB_WIDTH]
    mov eax, [rdi + FB_HEIGHT]
    imul rcx, rax
    test rcx, rcx
    jz .done
    movd xmm0, esi
    pshufd xmm0, xmm0, 0
    mov r8, rcx
    shr r8, 4                   ; 16-pixel (64-byte) blocks
    jz .tail4
.loop16:
    movdqu [rdx], xmm0
    movdqu [rdx + 16], xmm0
    movdqu [rdx + 32], xmm0
    movdqu [rdx + 48], xmm0
    add rdx, 64
    dec r8
    jnz .loop16
.tail4:
    and ecx, 15
    mov r8d, ecx
    shr r8d, 2                  ; 4-pixel (16-byte) blocks
    jz .tail1
.loop4:
    movdqu [rdx], xmm0
    add rdx, 16
    dec r8d
    jnz .loop4
.tail1:
    and ecx, 3
    jz .done
.loop1:
    mov [rdx], esi
    add rdx, 4
    dec ecx
    jnz .loop1
.done:
    ret

; ----------------------------------------------------------------------------
; fb_fill_rect_clipped(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb,
;                      [rsp+8]=clip_y0, [rsp+16]=clip_y1)
; ----------------------------------------------------------------------------
fb_fill_rect_clipped:
    mov r10d, [rsp + 8]         ; clip_y0
    mov r11d, [rsp + 16]        ; clip_y1
    jmp _fb_fill_rect_core

; ----------------------------------------------------------------------------
; fb_fill_rect(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
; Clips cleanly to [0..FB_WIDTH) x [0..FB_HEIGHT).
; ----------------------------------------------------------------------------
fb_fill_rect:
    xor r10d, r10d              ; clip_y0 = 0
    mov r11d, [rdi + FB_HEIGHT] ; clip_y1 = FB_HEIGHT

_fb_fill_rect_core:
    ; Clamp clip_y0/clip_y1 to [0..FB_HEIGHT]
    test r10d, r10d
    jns .cy0_ok
    xor r10d, r10d
.cy0_ok:
    cmp r11d, [rdi + FB_HEIGHT]
    jle .cy1_ok
    mov r11d, [rdi + FB_HEIGHT]
.cy1_ok:
    cmp r10d, r11d
    jge .ret_early

    ; Check pixels & positive w, h
    cmp qword [rdi + FB_PIXELS], 0
    je .ret_early
    movsxd rsi, esi             ; x0
    movsxd rdx, edx             ; y0
    movsxd rcx, ecx             ; w
    movsxd r8, r8d              ; h
    test rcx, rcx
    jle .ret_early
    test r8, r8
    jle .ret_early

    ; x1 = x0 + w, y1 = y0 + h
    lea rax, [rsi + rcx]        ; x1
    add r8, rdx                 ; y1

    ; Clip X to [0..FB_WIDTH]
    test rsi, rsi
    jns .x0_ok
    xor esi, esi
.x0_ok:
    movsxd rcx, dword [rdi + FB_WIDTH]
    cmp rax, rcx
    jle .x1_ok
    mov rax, rcx
.x1_ok:
    sub rax, rsi                ; clipped_w = x1 - x0
    jle .ret_early

    ; Clip Y to [clip_y0..clip_y1]
    movsxd r10, r10d
    movsxd r11, r11d
    cmp rdx, r10
    jge .y0_ok
    mov rdx, r10
.y0_ok:
    cmp r8, r11
    jle .y1_ok
    mov r8, r11
.y1_ok:
    sub r8, rdx                 ; clipped_h = y1 - y0
    jle .ret_early

    ; Setup scanline loop (SSE2 vectorized)
    ; rdi=fb, rsi=x0, rdx=y0, rax=clipped_w, r8=clipped_h, r9d=color
    push rbx
    movsxd rbx, dword [rdi + FB_STRIDE]
    mov r10, rdx
    imul r10, rbx
    add r10, [rdi + FB_PIXELS]
    lea r10, [r10 + rsi * 4]    ; row_ptr
    mov r11, rax                ; clipped_w
    mov eax, r9d                ; color
    movd xmm0, eax
    pshufd xmm0, xmm0, 0
.row_loop:
    mov rdi, r10
    mov rcx, r11
    cmp rcx, 16
    jb .row_4
.px16_loop:
    movdqu [rdi], xmm0
    movdqu [rdi + 16], xmm0
    movdqu [rdi + 32], xmm0
    movdqu [rdi + 48], xmm0
    add rdi, 64
    sub rcx, 16
    cmp rcx, 16
    jae .px16_loop
.row_4:
    cmp rcx, 4
    jb .row_1
.px4_loop:
    movdqu [rdi], xmm0
    add rdi, 16
    sub rcx, 4
    cmp rcx, 4
    jae .px4_loop
.row_1:
    test rcx, rcx
    jz .next_row
.px1_loop:
    mov [rdi], eax
    add rdi, 4
    dec rcx
    jnz .px1_loop
.next_row:
    add r10, rbx
    dec r8
    jnz .row_loop
    pop rbx
.ret_early:
    ret

; ----------------------------------------------------------------------------
; fb_draw_hline(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=color_argb)
; ----------------------------------------------------------------------------
fb_draw_hline:
    mov r9d, r8d                ; color
    mov r8d, 1                  ; h = 1
    jmp fb_fill_rect

; ----------------------------------------------------------------------------
; fb_draw_rect_outline(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
; ----------------------------------------------------------------------------
fb_draw_rect_outline:
    test ecx, ecx
    jle .done
    test r8d, r8d
    jle .done
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    mov rbx, rdi                ; fb
    mov r12d, esi               ; x
    mov r13d, edx               ; y
    mov r14d, ecx               ; w
    mov r15d, r8d               ; h
    mov ebp, r9d                ; color

    ; Top edge: (x, y, w, 1)
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    mov ecx, r14d
    mov r8d, 1
    mov r9d, ebp
    call fb_fill_rect

    ; Bottom edge: (x, y + h - 1, w, 1)
    cmp r15d, 1
    jle .out_done
    mov rdi, rbx
    mov esi, r12d
    lea edx, [r13d + r15d - 1]
    mov ecx, r14d
    mov r8d, 1
    mov r9d, ebp
    call fb_fill_rect

    ; Left edge: (x, y, 1, h)
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    mov ecx, 1
    mov r8d, r15d
    mov r9d, ebp
    call fb_fill_rect

    ; Right edge: (x + w - 1, y, 1, h)
    cmp r14d, 1
    jle .out_done
    mov rdi, rbx
    lea esi, [r12d + r14d - 1]
    mov edx, r13d
    mov ecx, 1
    mov r8d, r15d
    mov r9d, ebp
    call fb_fill_rect

.out_done:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.done:
    ret

; ----------------------------------------------------------------------------
; fb_fill_rounded_rect(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb)
; Smooth rounded rectangle with default radius = 4px.
; ----------------------------------------------------------------------------
fb_fill_rounded_rect:
    mov r10d, 4
    jmp _fb_fill_rounded_core

; ----------------------------------------------------------------------------
; fb_fill_rounded_rect_r(rdi=fb_ptr, rsi=x, rdx=y, rcx=w, r8=h, r9=color_argb,
;                        [rsp+8]=radius)
; Smooth circular rounded rectangle for arbitrary radius (clamped to min(w/2,h/2,24)).
; Exact pixel-center circle chord: dx = (2*r - isqrt(4*r^2 - (2*r - 2*i - 1)^2)) >> 1.
; ----------------------------------------------------------------------------
fb_fill_rounded_rect_r:
    mov r10d, [rsp + 8]         ; radius

_fb_fill_rounded_core:
    test ecx, ecx
    jle .done_early
    test r8d, r8d
    jle .done_early
    test r10d, r10d
    jle fb_fill_rect

    ; Clamp radius to min(w/2, h/2, 24)
    mov eax, ecx
    shr eax, 1
    cmp r10d, eax
    cmovg r10d, eax
    mov eax, r8d
    shr eax, 1
    cmp r10d, eax
    cmovg r10d, eax
    cmp r10d, 24
    jle .r_clamped
    mov r10d, 24
.r_clamped:
    test r10d, r10d
    jle fb_fill_rect

    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 24                 ; 16-byte aligned

    mov rbx, rdi                ; fb
    mov r12d, esi               ; x
    mov r13d, edx               ; y
    mov r14d, ecx               ; w
    mov r15d, r8d               ; h
    mov ebp, r9d                ; color
    mov [rsp], r10d             ; r
    lea eax, [r10d + r10d]      ; 2*r
    mov [rsp + 4], eax          ; two_r
    imul eax, eax               ; 4*r*r
    mov [rsp + 8], eax          ; four_r2
    mov dword [rsp + 12], 0     ; i = 0

.corner_loop:
    mov eax, [rsp + 12]         ; i
    cmp eax, [rsp]              ; i < r
    jge .middle_band

    ; dy = 2*r - 2*i - 1
    mov edx, [rsp + 4]          ; 2*r
    lea ecx, [eax + eax + 1]    ; 2*i + 1
    sub edx, ecx                ; dy
    imul edx, edx               ; dy^2
    mov eax, [rsp + 8]          ; 4*r^2
    sub eax, edx                ; 4*r^2 - dy^2
    cvtsi2sd xmm0, eax
    sqrtsd xmm0, xmm0
    cvttsd2si eax, xmm0         ; s = isqrt(4*r^2 - dy^2)
    mov edx, [rsp + 4]          ; 2*r
    sub edx, eax                ; 2*r - s
    shr edx, 1                  ; dx
    mov [rsp + 16], edx         ; save dx

    lea ecx, [edx + edx]        ; 2*dx
    mov eax, r14d
    sub eax, ecx                ; span_w = w - 2*dx
    jle .next_corner
    mov [rsp + 20], eax         ; save span_w

    ; Top scanline: (x + dx, y + i, span_w, 1)
    mov rdi, rbx
    lea esi, [r12d + edx]
    mov edx, r13d
    add edx, [rsp + 12]
    mov ecx, eax
    mov r8d, 1
    mov r9d, ebp
    call fb_fill_rect

    ; Bottom scanline: (x + dx, y + h - 1 - i, span_w, 1)
    mov rdi, rbx
    mov edx, [rsp + 16]
    lea esi, [r12d + edx]
    lea edx, [r13d + r15d - 1]
    sub edx, [rsp + 12]
    mov ecx, [rsp + 20]
    mov r8d, 1
    mov r9d, ebp
    call fb_fill_rect

.next_corner:
    inc dword [rsp + 12]
    jmp .corner_loop

.middle_band:
    mov eax, [rsp + 4]          ; 2*r
    mov r8d, r15d
    sub r8d, eax                ; h - 2*r
    jle .done
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    add edx, [rsp]              ; y + r
    mov ecx, r14d
    mov r9d, ebp
    call fb_fill_rect

.done:
    add rsp, 24
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.done_early:
    ret

; ----------------------------------------------------------------------------
; Internal helper: _fb_blend_px
; Alpha-blends fg (in xmm5, 4x16-bit [B,G,R,A]) onto [rdi] using 4-bit alpha
; in eax (1..14). Uses preloaded constants:
;   xmm6 = 0, xmm7 = [8,8,8,8], xmm8 = [4369,4369,4369,4369], xmm9 = [15,15,15,15]
; Exact rounded division by 15: ((fg*a + bg*(15-a) + 8) * 4369) >> 16.
; Clobbers: eax, xmm0, xmm1, xmm2.
; ----------------------------------------------------------------------------
_fb_blend_px:
    movd xmm0, [rdi]
    punpcklbw xmm0, xmm6        ; [bgB, bgG, bgR, bgA]
    movd xmm1, eax
    pshuflw xmm1, xmm1, 0       ; [a, a, a, a]
    movdqa xmm2, xmm9
    psubw xmm2, xmm1            ; [15-a, 15-a, 15-a, 15-a]
    pmullw xmm0, xmm2           ; bg * (15 - a)
    pmullw xmm1, xmm5           ; fg * a
    paddw xmm0, xmm1            ; fg*a + bg*(15-a)
    paddw xmm0, xmm7            ; + 8
    pmulhuw xmm0, xmm8          ; * 4369 >> 16 (100% exact / 15)
    packuswb xmm0, xmm6
    movd eax, xmm0
    or eax, 0xFF000000
    mov [rdi], eax
    ret

; ----------------------------------------------------------------------------
; Internal helper: _fb_plot_aa_px
; Clips x=rsi against [0..r10d) and plots/blends at [r8 + rsi*4] with alpha=eax (1..15)
; and opaque color ebp. Clobbers only rdi, xmm0..xmm2 (preserves eax via rdx? No, clobbers eax).
; ----------------------------------------------------------------------------
_fb_plot_aa_px:
    test rsi, rsi
    js .skip
    cmp esi, r10d
    jge .skip
    lea rdi, [r8 + rsi * 4]
    cmp eax, 15
    je .opaque
    jmp _fb_blend_px
.opaque:
    mov [rdi], ebp
.skip:
    ret

; ----------------------------------------------------------------------------
; Internal: _fb_byte_to_cp(edi=byte) -> eax=unicode_codepoint
; ----------------------------------------------------------------------------
_fb_byte_to_cp:
    and edi, 0xFF
    cmp edi, 0x20
    jb .sp
    cmp edi, 0x7E
    jbe .direct
    cmp edi, 0xA0
    jae .direct
    cmp edi, 0x80
    je .euro
    cmp edi, 0x95
    je .bullet
    cmp edi, 0x96
    je .ndash
    cmp edi, 0x97
    je .mdash
.sp:
    mov eax, 0x20
    ret
.direct:
    mov eax, edi
    ret
.euro:
    mov eax, 0x20AC
    ret
.bullet:
    mov eax, 0x2022
    ret
.ndash:
    mov eax, 0x2013
    ret
.mdash:
    mov eax, 0x2014
    ret

; ----------------------------------------------------------------------------
; fb_measure_text(rdi=str_ptr, rsi=str_len, rdx=flags) -> rax (width px)
; Uses TrueType when active and non-monospace; seamlessly falls back to font.asm.
; ----------------------------------------------------------------------------
fb_measure_text:
    test rdi, rdi
    jz .ret_zero
    test rsi, rsi
    jle .ret_zero
    test edx, LFLAG_MONO
    jnz font_measure_text

    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13d, edx
    call ttf_is_active
    test eax, eax
    jz .fallback

    mov edx, 15                 ; body/UI TrueType size
    test r13d, LFLAG_SCALE2
    jz .px_ok
    mov edx, 26                 ; H1/scaled TrueType size
.px_ok:
    mov rdi, rbx
    mov esi, r12d
    call ttf_measure_text
    test r13d, LFLAG_BOLD
    jz .done
    ; Count UTF-8 codepoints (add +1px faux-bold advance per codepoint, not per byte)
    push rax
    mov rdi, rbx
    mov rsi, r12
    xor ecx, ecx
.bold_cnt:
    test rsi, rsi
    jle .bold_done
    push rcx
    push rdi
    push rsi
    call utf8_decode_next
    pop rsi
    pop rdi
    pop rcx
    test edx, edx
    jle .bold_done
    add rdi, rdx
    sub rsi, rdx
    inc ecx
    jmp .bold_cnt
.bold_done:
    pop rax
    add rax, rcx
.done:
    pop r13
    pop r12
    pop rbx
    ret
.fallback:
    mov rdi, rbx
    mov rsi, r12
    mov edx, r13d
    pop r13
    pop r12
    pop rbx
    jmp font_measure_text
.ret_zero:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; fb_measure_text_scaled(rdi=str_ptr, rsi=str_len, rdx=flags) -> rax (width px)
; ----------------------------------------------------------------------------
fb_measure_text_scaled:
    or edx, LFLAG_SCALE2
    jmp fb_measure_text

; ----------------------------------------------------------------------------
; fb_draw_char(rdi=fb_ptr, rsi=x, rdx=y, rcx=ch, r8=fg_color, r9=flags) -> rax (advance_px)
; flags: bit0=bold, bit2=scale2, bit5=LFLAG_MONO (8x16 1-bit monospace)
; Proportional text uses TrueType (.ttf) when active, else 12x16 AA atlas.
; ----------------------------------------------------------------------------
fb_draw_char:
    cmp qword [rdi + FB_PIXELS], 0
    je .ret_zero
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 40                 ; 16-byte aligned (6 pushes + 40 = 88 + 8 ret = 96)

    mov rbx, rdi                ; fb_ptr
    mov [rsp], esi              ; base_x
    mov [rsp + 4], edx          ; base_y
    mov [rsp + 8], r8d          ; fg_color
    mov [rsp + 12], r9d         ; flags
    mov [rsp + 16], ecx         ; ch

    test r9d, LFLAG_MONO
    jnz .bitmap_char
    call ttf_is_active
    test eax, eax
    jz .bitmap_char

    ; TrueType proportional glyph path (accepts full 32-bit Unicode codepoints!)
    mov eax, [rsp + 16]
    cmp eax, 0xFF
    ja .ttf_cp_ready
    mov edi, eax
    call _fb_byte_to_cp
.ttf_cp_ready:
    mov r12d, eax               ; codepoint
    mov r13d, 15                ; px_size
    test dword [rsp + 12], LFLAG_SCALE2
    jz .ttf_px_ok
    mov r13d, 26
.ttf_px_ok:
    mov rdi, rbx
    mov esi, [rsp]
    mov edx, [rsp + 4]
    mov ecx, r12d
    mov r8d, r13d
    mov r9d, [rsp + 8]
    call ttf_draw_char
    mov [rsp + 20], eax         ; adv
    test dword [rsp + 12], LFLAG_BOLD
    jz .done
    ; Subtle 1px horizontal overstrike for bold weight
    mov rdi, rbx
    mov esi, [rsp]
    inc esi
    mov edx, [rsp + 4]
    mov ecx, r12d
    mov r8d, r13d
    mov r9d, [rsp + 8]
    call ttf_draw_char
    inc dword [rsp + 20]
    jmp .done

.bitmap_char:
    ; Compute advance width in [rsp + 20] (returned in rax)
    movzx edi, byte [rsp + 16]
    mov esi, [rsp + 12]
    call font_prop_advance
    mov [rsp + 20], eax         ; advance_px

    mov esi, [rsp]              ; base_x
    mov edx, [rsp + 4]          ; base_y
    mov r9d, [rsp + 12]         ; flags

    test r9d, LFLAG_MONO
    jnz .mono_path

    ; ========================================================================
    ; Proportional 4-bit Anti-Aliased Sans-Serif Path
    ; ========================================================================
    ; Quick reject if completely outside framebuffer
    mov eax, 13                 ; max glyph draw width (12 + 1 bold)
    mov ecx, 16                 ; glyph draw height
    test r9d, LFLAG_SCALE2
    jz .prop_vis
    mov eax, 26
    mov ecx, 32
.prop_vis:
    lea r10d, [esi + eax]
    test r10d, r10d
    jle .done
    cmp esi, [rbx + FB_WIDTH]
    jge .done
    lea r10d, [edx + ecx]
    test r10d, r10d
    jle .done
    cmp edx, [rbx + FB_HEIGHT]
    jge .done

    ; Get 96-byte 4-bit AA glyph pointer
    movzx edi, byte [rsp + 16]
    xor esi, esi
    call font_prop_glyph
    mov r12, rax                ; glyph_row_ptr

    mov r13, [rbx + FB_PIXELS]
    movsxd r14, dword [rbx + FB_STRIDE]
    mov ebp, [rsp + 8]          ; fg_color

    ; Preload SSE2 alpha-blending constants (xmm5..xmm9)
    pxor xmm6, xmm6
    movd xmm5, ebp
    punpcklbw xmm5, xmm6        ; [fgB, fgG, fgR, fgA]
    mov eax, 8
    movd xmm7, eax
    pshuflw xmm7, xmm7, 0       ; [8, 8, 8, 8]
    mov eax, 4369
    movd xmm8, eax
    pshuflw xmm8, xmm8, 0       ; [4369, 4369, 4369, 4369]
    mov eax, 15
    movd xmm9, eax
    pshuflw xmm9, xmm9, 0       ; [15, 15, 15, 15]

    ; max_cols = 13 if bold else 12
    mov eax, 12
    test dword [rsp + 12], LFLAG_BOLD
    jz .set_cols
    mov eax, 13
.set_cols:
    mov [rsp + 24], eax         ; max_cols

    test dword [rsp + 12], LFLAG_SCALE2
    jnz .prop_scale2

    ; --- Proportional 1x rendering ---
    xor r15d, r15d              ; gy = 0..15
.prow1:
    ; Skip completely empty glyph rows (6 bytes)
    mov eax, [r12]
    movzx edx, word [r12 + 4]
    or eax, edx
    jz .pnext_row1

    movsxd rdx, dword [rsp + 4]
    add rdx, r15                ; py = base_y + gy
    test rdx, rdx
    js .pnext_row1
    cmp edx, [rbx + FB_HEIGHT]
    jge .done

    mov r8, rdx
    imul r8, r14
    add r8, r13                 ; row_ptr = pixels + py * stride

    movsxd r9, dword [rsp]      ; px = base_x
    mov r10d, [rbx + FB_WIDTH]
    xor ecx, ecx                ; gx = 0..max_cols-1
    xor r11d, r11d              ; prev_a = 0 (for bold)

.pcol1:
    cmp ecx, 12
    jae .pcol1_tail
    mov edx, ecx
    shr edx, 1
    movzx eax, byte [r12 + rdx]
    test ecx, 1
    jnz .pcol1_lo
    shr eax, 4
    jmp .pcol1_alpha
.pcol1_lo:
    and eax, 0x0F
    jmp .pcol1_alpha
.pcol1_tail:
    xor eax, eax
.pcol1_alpha:
    test dword [rsp + 12], LFLAG_BOLD
    jz .pcol1_nobold
    mov edx, eax                ; save raw a
    cmp eax, r11d
    cmovb eax, r11d             ; eff_a = max(a, prev_a)
    mov r11d, edx               ; prev_a = raw a
.pcol1_nobold:
    test eax, eax
    jz .pcol1_next
    test r9, r9
    js .pcol1_next
    cmp r9d, r10d
    jge .pnext_row1
    lea rdi, [r8 + r9 * 4]
    cmp eax, 15
    je .pcol1_opaque
    call _fb_blend_px
    jmp .pcol1_next
.pcol1_opaque:
    mov [rdi], ebp
.pcol1_next:
    inc r9
    inc ecx
    cmp ecx, [rsp + 24]
    jb .pcol1

.pnext_row1:
    add r12, 6
    inc r15
    cmp r15, 16
    jb .prow1
    jmp .done

    ; --- Proportional 2x (scale2) rendering ---
.prop_scale2:
    xor r15d, r15d              ; gy = 0..15
.prow2:
    mov eax, [r12]
    movzx edx, word [r12 + 4]
    or eax, edx
    jz .pnext_row2

    movsxd rdx, dword [rsp + 4]
    lea rdx, [rdx + r15 * 2]    ; py0 = base_y + gy*2
    mov [rsp + 32], rdx         ; save py0
    cmp edx, [rbx + FB_HEIGHT]
    jge .done

    movsxd r9, dword [rsp]      ; px = base_x
    mov r10d, [rbx + FB_WIDTH]
    xor ecx, ecx                ; gx = 0..max_cols-1
    xor r11d, r11d              ; prev_a = 0

.pcol2:
    cmp ecx, 12
    jae .pcol2_tail
    mov edx, ecx
    shr edx, 1
    movzx eax, byte [r12 + rdx]
    test ecx, 1
    jnz .pcol2_lo
    shr eax, 4
    jmp .pcol2_alpha
.pcol2_lo:
    and eax, 0x0F
    jmp .pcol2_alpha
.pcol2_tail:
    xor eax, eax
.pcol2_alpha:
    test dword [rsp + 12], LFLAG_BOLD
    jz .pcol2_nobold
    mov edx, eax
    cmp eax, r11d
    cmovb eax, r11d
    mov r11d, edx
.pcol2_nobold:
    test eax, eax
    jz .pcol2_next
    mov [rsp + 28], eax         ; save eff_a

    ; Row py0
    mov rdx, [rsp + 32]
    test rdx, rdx
    js .pcol2_r1
    cmp edx, [rbx + FB_HEIGHT]
    jge .pcol2_r1
    mov r8, rdx
    imul r8, r14
    add r8, r13
    mov rsi, r9
    mov eax, [rsp + 28]
    call _fb_plot_aa_px
    lea rsi, [r9 + 1]
    mov eax, [rsp + 28]
    call _fb_plot_aa_px

.pcol2_r1:
    ; Row py0 + 1
    mov rdx, [rsp + 32]
    inc rdx
    test rdx, rdx
    js .pcol2_next
    cmp edx, [rbx + FB_HEIGHT]
    jge .pcol2_next
    mov r8, rdx
    imul r8, r14
    add r8, r13
    mov rsi, r9
    mov eax, [rsp + 28]
    call _fb_plot_aa_px
    lea rsi, [r9 + 1]
    mov eax, [rsp + 28]
    call _fb_plot_aa_px

.pcol2_next:
    add r9, 2
    inc ecx
    cmp ecx, [rsp + 24]
    jb .pcol2

.pnext_row2:
    add r12, 6
    inc r15
    cmp r15, 16
    jb .prow2
    jmp .done

    ; ========================================================================
    ; Monospace 8x16 1-bit Path (LFLAG_MONO)
    ; ========================================================================
.mono_path:
    ; Quick reject if completely outside framebuffer
    mov eax, 8
    test r9d, LFLAG_SCALE2
    jz .chk_vis
    mov eax, 16
.chk_vis:
    lea r10d, [esi + eax]
    test r10d, r10d
    jle .done
    cmp esi, [rbx + FB_WIDTH]
    jge .done
    lea r10d, [eax + eax]       ; char_h = 16 or 32
    add r10d, edx
    test r10d, r10d
    jle .done
    cmp edx, [rbx + FB_HEIGHT]
    jge .done

    ; Get glyph pointer
    movzx edi, byte [rsp + 16]
    call font_get_glyph
    mov r12, rax                ; glyph_ptr (16 bytes)

    mov r13, [rbx + FB_PIXELS]  ; pixels
    movsxd r14, dword [rbx + FB_STRIDE]
    mov ebp, [rsp + 8]          ; fg_color
    test dword [rsp + 12], LFLAG_SCALE2
    jnz .draw_scale2

    ; --- Normal 8x16 rendering ---
    xor r15d, r15d              ; row = 0..15
.row1:
    movzx eax, byte [r12 + r15]
    test eax, eax
    jz .next_row1
    test dword [rsp + 12], LFLAG_BOLD
    jz .no_bold1
    mov edx, eax
    shr edx, 1
    or eax, edx
.no_bold1:
    movsxd rdx, dword [rsp + 4]
    add rdx, r15                ; py = base_y + row
    test rdx, rdx
    js .next_row1
    cmp edx, [rbx + FB_HEIGHT]
    jge .done

    ; row_base = pixels + py * stride
    mov r8, rdx
    imul r8, r14
    add r8, r13

    movsxd r9, dword [rsp]      ; px = base_x
    mov r10d, [rbx + FB_WIDTH]
    mov ecx, 8                  ; 8 columns (bit 7 down to bit 0)
.col1:
    test al, 0x80
    jz .skip_px1
    test r9, r9
    js .skip_px1
    cmp r9d, r10d
    jge .next_row1
    mov [r8 + r9 * 4], ebp
.skip_px1:
    shl al, 1
    inc r9
    dec ecx
    jnz .col1
.next_row1:
    inc r15
    cmp r15, 16
    jb .row1
    jmp .done

    ; --- Scale2 16x32 rendering (each glyph bit = 2x2 block) ---
.draw_scale2:
    xor r15d, r15d              ; row = 0..15
.row2:
    movzx eax, byte [r12 + r15]
    test eax, eax
    jz .next_row2
    test dword [rsp + 12], LFLAG_BOLD
    jz .no_bold2
    mov edx, eax
    shr edx, 1
    or eax, edx
.no_bold2:
    movsxd rdx, dword [rsp + 4]
    lea rdx, [rdx + r15 * 2]    ; py0 = base_y + row*2
    mov r10d, [rbx + FB_WIDTH]
    mov r11d, [rbx + FB_HEIGHT]

    movsxd r9, dword [rsp]      ; px = base_x
    mov ecx, 8
.col2:
    test al, 0x80
    jz .skip_px2
    ; Plot 2x2 at (r9, rdx), (r9+1, rdx), (r9, rdx+1), (r9+1, rdx+1)
    test rdx, rdx
    js .s2_row1
    cmp edx, r11d
    jge .s2_row1
    mov r8, rdx
    imul r8, r14
    add r8, r13
    test r9, r9
    js .s2_r0_c1
    cmp r9d, r10d
    jge .s2_row1
    mov [r8 + r9 * 4], ebp
.s2_r0_c1:
    lea rsi, [r9 + 1]
    test rsi, rsi
    js .s2_row1
    cmp esi, r10d
    jge .s2_row1
    mov [r8 + rsi * 4], ebp
.s2_row1:
    lea rdi, [rdx + 1]
    test rdi, rdi
    js .skip_px2
    cmp edi, r11d
    jge .skip_px2
    mov r8, rdi
    imul r8, r14
    add r8, r13
    test r9, r9
    js .s2_r1_c1
    cmp r9d, r10d
    jge .skip_px2
    mov [r8 + r9 * 4], ebp
.s2_r1_c1:
    lea rsi, [r9 + 1]
    test rsi, rsi
    js .skip_px2
    cmp esi, r10d
    jge .skip_px2
    mov [r8 + rsi * 4], ebp
.skip_px2:
    shl al, 1
    add r9, 2
    dec ecx
    jnz .col2
.next_row2:
    inc r15
    cmp r15, 16
    jb .row2

.done:
    mov eax, [rsp + 20]         ; return advance_px
    add rsp, 40
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.ret_zero:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; fb_draw_text(rdi=fb_ptr, rsi=x, rdx=y, rcx=str_ptr, r8=str_len, r9=fg_color,
;              [rsp+8]=flags) -> rax (total_advance_px)
; flags: bit0=bold, bit1=underline, bit2=scale2, bit5=mono
; ----------------------------------------------------------------------------
fb_draw_text:
    mov eax, [rsp + 8]          ; flags (before pushes)
    test rcx, rcx
    jz .ret_zero
    test r8, r8
    jle .ret_zero

    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 24                 ; 16-byte aligned

    mov rbx, rdi                ; fb_ptr
    mov [rsp], esi              ; start_x
    mov r12d, esi               ; cur_x
    mov r13d, edx               ; y
    mov r14, rcx                ; str_ptr
    mov r15, r8                 ; str_len
    mov [rsp + 4], r9d          ; fg_color
    mov [rsp + 8], eax          ; flags
    xor ebp, ebp                ; total_adv = 0

    test eax, LFLAG_MONO
    jnz .ch_loop
    call ttf_is_active
    test eax, eax
    jz .ch_loop

    ; TrueType fast text loop with real UTF-8 decoding
.ttf_loop:
    test r15, r15
    jle .after_chars
    cmp r12d, [rbx + FB_WIDTH]
    jge .ttf_measure_tail
    mov rdi, r14
    mov rsi, r15
    call utf8_decode_next       ; eax = codepoint, edx = bytes_consumed
    test edx, edx
    jle .after_chars
    add r14, rdx
    sub r15, rdx
    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    mov ecx, eax                ; full Unicode codepoint
    mov r8d, [rsp + 4]
    mov r9d, [rsp + 8]
    call fb_draw_char
    add r12d, eax
    add ebp, eax
    jmp .ttf_loop

.ttf_measure_tail:
    mov rdi, r14
    mov rsi, r15
    mov edx, [rsp + 8]
    call fb_measure_text
    add ebp, eax
    jmp .after_chars

.ch_loop:
    test r15, r15
    jle .after_chars

    ; If cur_x is past right edge of fb, fast-measure remaining tail & stop drawing
    cmp r12d, [rbx + FB_WIDTH]
    jge .measure_tail

    mov rdi, r14
    mov rsi, r15
    call utf8_decode_next       ; eax = cp, edx = consumed
    test edx, edx
    jle .after_chars
    add r14, rdx
    sub r15, rdx
    ; Map BMP codepoint to internal bitmap byte for 8x16/12x16 fallback
    cmp eax, 0xFF
    jbe .bm_ch_ok
    cmp eax, 0x2013
    je .bm_ndash
    cmp eax, 0x2014
    je .bm_mdash
    cmp eax, 0x2022
    je .bm_bull
    cmp eax, 0x20AC
    je .bm_euro
    mov eax, '?'
    jmp .bm_ch_ok
.bm_ndash: mov eax, 0x96
    jmp .bm_ch_ok
.bm_mdash: mov eax, 0x97
    jmp .bm_ch_ok
.bm_bull: mov eax, 0x95
    jmp .bm_ch_ok
.bm_euro: mov eax, 0x80
.bm_ch_ok:
    mov [rsp + 12], eax         ; save mapped byte
    mov edi, eax
    mov esi, [rsp + 8]
    call font_prop_advance
    mov [rsp + 16], eax         ; char_adv

    ; Skip drawing if glyph is completely left of viewport (margin for bold/scale2)
    lea ecx, [r12d + eax + 4]
    test ecx, ecx
    jle .adv_char

    mov rdi, rbx
    mov esi, r12d
    mov edx, r13d
    mov ecx, [rsp + 12]
    mov r8d, [rsp + 4]
    mov r9d, [rsp + 8]
    call fb_draw_char

.adv_char:
    mov eax, [rsp + 16]
    add r12d, eax
    add ebp, eax
    jmp .ch_loop

.measure_tail:
    mov rdi, r14
    mov rsi, r15
    mov edx, [rsp + 8]
    call font_measure_text
    add ebp, eax

.after_chars:
    test dword [rsp + 8], LFLAG_UNDERLINE
    jz .done
    test ebp, ebp
    jle .done
    mov edx, r13d
    add edx, 14                 ; y + 14 for normal
    test dword [rsp + 8], LFLAG_SCALE2
    jz .ul_draw
    add edx, 14                 ; y + 28 for scale2
.ul_draw:
    mov rdi, rbx
    mov esi, [rsp]              ; start_x
    mov ecx, ebp                ; exact proportional/mono width
    mov r8d, [rsp + 4]          ; fg_color
    mov [rsp + 16], edx         ; save uy
    call fb_draw_hline
    test dword [rsp + 8], LFLAG_SCALE2
    jz .done
    ; Thicker 2px underline for scale2
    mov rdi, rbx
    mov esi, [rsp]
    mov edx, [rsp + 16]
    inc edx
    mov ecx, ebp
    mov r8d, [rsp + 4]
    call fb_draw_hline

.done:
    mov eax, ebp                ; return total_advance_px
    add rsp, 24
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.ret_zero:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; Convenience wrappers: fb_draw_text_bold, fb_draw_text_scaled, fb_draw_text_mono
; Signature: (rdi=fb, rsi=x, rdx=y, rcx=str, r8=len, r9=fg) -> rax (advance_px)
; ----------------------------------------------------------------------------
fb_draw_text_bold:
    sub rsp, 16
    mov qword [rsp], LFLAG_BOLD
    call fb_draw_text
    add rsp, 16
    ret

fb_draw_text_scaled:
    sub rsp, 16
    mov qword [rsp], LFLAG_SCALE2
    call fb_draw_text
    add rsp, 16
    ret

fb_draw_text_mono:
    sub rsp, 16
    mov qword [rsp], LFLAG_MONO
    call fb_draw_text
    add rsp, 16
    ret

; ----------------------------------------------------------------------------
; fb_blit_image_scaled(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
;                      r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h)
; Nearest-neighbor scaling with proper alpha blending (fast path for a==255,
; skip for a==0). Clips cleanly to framebuffer bounds.
; ----------------------------------------------------------------------------
fb_blit_image_scaled:
    mov r10d, [rsp + 8]         ; src_w
    mov r11d, [rsp + 16]        ; src_h
    cmp qword [rdi + FB_PIXELS], 0
    je .ret_now
    test r9, r9
    jz .ret_now
    test ecx, ecx
    jle .ret_now
    test r8d, r8d
    jle .ret_now
    test r10d, r10d
    jle .ret_now
    test r11d, r11d
    jle .ret_now

    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp
    sub rsp, 56

    ; Stack layout:
    ; [rsp+0]  = fb_ptr
    ; [rsp+8]  = src_pixels
    ; [rsp+16] = dst_x (i32)
    ; [rsp+20] = dst_y (i32)
    ; [rsp+24] = dst_w (i32)
    ; [rsp+28] = dst_h (i32)
    ; [rsp+32] = src_w (i32)
    ; [rsp+36] = src_h (i32)
    ; [rsp+40] = dy (i32)
    ; [rsp+44] = fb_w (i32)
    ; [rsp+48] = fb_h (i32)
    mov [rsp], rdi
    mov [rsp + 8], r9
    mov [rsp + 16], esi
    mov [rsp + 20], edx
    mov [rsp + 24], ecx
    mov [rsp + 28], r8d
    mov [rsp + 32], r10d
    mov [rsp + 36], r11d
    mov eax, [rdi + FB_WIDTH]
    mov [rsp + 44], eax
    mov eax, [rdi + FB_HEIGHT]
    mov [rsp + 48], eax

    xor r12d, r12d              ; dy = 0
.y_loop:
    cmp r12d, [rsp + 28]        ; dy < dst_h
    jge .done
    mov eax, [rsp + 20]
    add eax, r12d               ; py = dst_y + dy
    test eax, eax
    js .next_y
    cmp eax, [rsp + 48]         ; py >= fb_h
    jge .done

    ; dst_row = fb_pixels + py * stride
    mov rbx, [rsp]
    movsxd rdx, dword [rbx + FB_STRIDE]
    movsxd r13, eax
    imul r13, rdx
    add r13, [rbx + FB_PIXELS]  ; r13 = dst_row

    ; sy = (dy * src_h) / dst_h
    mov eax, r12d
    imul eax, [rsp + 36]
    xor edx, edx
    div dword [rsp + 28]
    ; src_row = src_pixels + sy * src_w * 4
    mov ecx, [rsp + 32]
    imul rax, rcx
    shl rax, 2
    add rax, [rsp + 8]
    mov r14, rax                ; r14 = src_row

    xor r15d, r15d              ; dx = 0
.x_loop:
    cmp r15d, [rsp + 24]        ; dx < dst_w
    jge .next_y
    mov ebx, [rsp + 16]
    add ebx, r15d               ; px = dst_x + dx
    test ebx, ebx
    js .next_x
    cmp ebx, [rsp + 44]         ; px >= fb_w
    jge .next_y

    ; sx = (dx * src_w) / dst_w
    mov eax, r15d
    imul eax, [rsp + 32]
    xor edx, edx
    div dword [rsp + 24]

    mov esi, [r14 + rax * 4]    ; src_pix (B, G, R, A)
    mov ecx, esi
    shr ecx, 24                 ; alpha = 0..255
    test ecx, ecx
    jz .next_x                  ; fully transparent
    cmp ecx, 255
    je .opaque

    ; Alpha blend: out_c = (src_c * a + dst_c * (255 - a) + 127) / 255
    ; Exact div 255 for v in [0..65152]: (v + 1 + (v >> 8)) >> 8
    mov ebp, 255
    sub ebp, ecx                ; inv_a = 255 - a
    movsxd rbx, ebx
    mov edi, [r13 + rbx * 4]    ; dst_pix

    ; Blue (bits 0..7)
    mov eax, esi
    and eax, 0xFF
    imul eax, ecx
    mov edx, edi
    and edx, 0xFF
    imul edx, ebp
    add eax, edx
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    mov r9d, eax                ; out_b

    ; Green (bits 8..15)
    mov eax, esi
    shr eax, 8
    and eax, 0xFF
    imul eax, ecx
    mov edx, edi
    shr edx, 8
    and edx, 0xFF
    imul edx, ebp
    add eax, edx
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    shl eax, 8
    or r9d, eax

    ; Red (bits 16..23)
    mov eax, esi
    shr eax, 16
    and eax, 0xFF
    imul eax, ecx
    mov edx, edi
    shr edx, 16
    and edx, 0xFF
    imul edx, ebp
    add eax, edx
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    shl eax, 16
    or r9d, eax
    or r9d, 0xFF000000

    mov [r13 + rbx * 4], r9d
    jmp .next_x

.opaque:
    movsxd rbx, ebx
    mov [r13 + rbx * 4], esi

.next_x:
    inc r15d
    jmp .x_loop

.next_y:
    inc r12d
    jmp .y_loop

.done:
    add rsp, 56
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.ret_now:
    ret

; ----------------------------------------------------------------------------
; fb_blit_image_tiled(rdi=fb_ptr, rsi=dst_x, rdx=dst_y, rcx=dst_w, r8=dst_h,
;                     r9=src_pixels, [rsp+8]=src_w, [rsp+16]=src_h,
;                     [rsp+24]=origin_x, [rsp+32]=origin_y, [rsp+40]=flags,
;                     [rsp+48]=clip_y0, [rsp+56]=clip_y1)
; Tiles (or draws no-repeat if flags&1) src_pixels over [dst_x..dst_x+dst_w) x
; [dst_y..dst_y+dst_h) aligned to (origin_x, origin_y), clipped to [clip_y0..clip_y1).
; Proper alpha blending (skip a==0, direct store a==255).
; ----------------------------------------------------------------------------
fb_blit_image_tiled:
    cmp qword [rdi + FB_PIXELS], 0
    je .ret_now
    test r9, r9
    jz .ret_now
    test ecx, ecx
    jle .ret_now
    test r8d, r8d
    jle .ret_now
    mov r10d, [rsp + 8]         ; src_w
    mov r11d, [rsp + 16]        ; src_h
    test r10d, r10d
    jle .ret_now
    test r11d, r11d
    jle .ret_now

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64

    ; Args relative to rbp:
    ; [rbp+16] = src_w, [rbp+24] = src_h, [rbp+32] = origin_x, [rbp+40] = origin_y
    ; [rbp+48] = flags (bit0 = no_repeat), [rbp+56] = clip_y0, [rbp+64] = clip_y1
    ; Locals:
    ; [rsp+0]  = fb_ptr
    ; [rsp+8]  = src_pixels
    ; [rsp+16] = x0 (clipped)
    ; [rsp+20] = x1 (clipped)
    ; [rsp+24] = y0 (clipped)
    ; [rsp+28] = y1 (clipped)
    ; [rsp+32] = src_w
    ; [rsp+36] = src_h
    ; [rsp+40] = origin_x
    ; [rsp+44] = origin_y
    ; [rsp+48] = flags
    mov [rsp + 0], rdi
    mov [rsp + 8], r9
    mov [rsp + 32], r10d
    mov [rsp + 36], r11d
    mov eax, [rbp + 32]
    mov [rsp + 40], eax
    mov eax, [rbp + 40]
    mov [rsp + 44], eax
    mov eax, [rbp + 48]
    mov [rsp + 48], eax

    ; Clip X to [0..FB_WIDTH]
    lea eax, [esi + ecx]        ; x1
    test esi, esi
    jns .tx0_ok
    xor esi, esi
.tx0_ok:
    cmp eax, [rdi + FB_WIDTH]
    jle .tx1_ok
    mov eax, [rdi + FB_WIDTH]
.tx1_ok:
    cmp esi, eax
    jge .tdone
    mov [rsp + 16], esi
    mov [rsp + 20], eax

    ; Clip Y to [max(0, clip_y0) .. min(FB_HEIGHT, clip_y1)]
    mov r10d, [rbp + 56]
    test r10d, r10d
    jns .tc0_ok
    xor r10d, r10d
.tc0_ok:
    mov r11d, [rbp + 64]
    cmp r11d, [rdi + FB_HEIGHT]
    jle .tc1_ok
    mov r11d, [rdi + FB_HEIGHT]
.tc1_ok:
    lea eax, [edx + r8d]        ; y1
    cmp edx, r10d
    jge .ty0_ok
    mov edx, r10d
.ty0_ok:
    cmp eax, r11d
    jle .ty1_ok
    mov eax, r11d
.ty1_ok:
    cmp edx, eax
    jge .tdone
    mov [rsp + 24], edx
    mov [rsp + 28], eax

    ; Loop py from y0 to y1 - 1
    mov r12d, [rsp + 24]        ; py
.ty_loop:
    cmp r12d, [rsp + 28]
    jge .tdone

    ; sy = py - origin_y
    mov eax, r12d
    sub eax, [rsp + 44]
    test dword [rsp + 48], 1    ; no_repeat?
    jz .ty_mod
    test eax, eax
    js .tnext_y
    cmp eax, [rsp + 36]
    jge .tnext_y
    jmp .ty_got_sy
.ty_mod:
    cdq
    idiv dword [rsp + 36]       ; edx = sy % src_h (may be negative)
    test edx, edx
    jns .ty_mod_ok
    add edx, [rsp + 36]
.ty_mod_ok:
    mov eax, edx
.ty_got_sy:
    ; src_row = src_pixels + sy * src_w * 4
    mov ecx, [rsp + 32]
    imul rax, rcx
    shl rax, 2
    add rax, [rsp + 8]
    mov r14, rax

    ; dst_row = fb_pixels + py * stride
    mov rbx, [rsp + 0]
    movsxd rdx, dword [rbx + FB_STRIDE]
    movsxd r13, r12d
    imul r13, rdx
    add r13, [rbx + FB_PIXELS]

    mov r15d, [rsp + 16]        ; px
.tx_loop:
    cmp r15d, [rsp + 20]
    jge .tnext_y

    mov eax, r15d
    sub eax, [rsp + 40]
    test dword [rsp + 48], 1    ; no_repeat?
    jz .tx_mod
    test eax, eax
    js .tnext_x
    cmp eax, [rsp + 32]
    jge .tnext_x
    jmp .tx_got_sx
.tx_mod:
    cdq
    idiv dword [rsp + 32]
    test edx, edx
    jns .tx_mod_ok
    add edx, [rsp + 32]
.tx_mod_ok:
    mov eax, edx
.tx_got_sx:
    mov esi, [r14 + rax * 4]
    mov ecx, esi
    shr ecx, 24
    test ecx, ecx
    jz .tnext_x
    cmp ecx, 255
    je .topaque

    ; Alpha blend onto [r13 + r15 * 4]
    mov ebx, 255
    sub ebx, ecx
    movsxd rdx, r15d
    mov edi, [r13 + rdx * 4]

    mov eax, esi
    and eax, 0xFF
    imul eax, ecx
    mov r8d, edi
    and r8d, 0xFF
    imul r8d, ebx
    add eax, r8d
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    mov r9d, eax

    mov eax, esi
    shr eax, 8
    and eax, 0xFF
    imul eax, ecx
    mov r8d, edi
    shr r8d, 8
    and r8d, 0xFF
    imul r8d, ebx
    add eax, r8d
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    shl eax, 8
    or r9d, eax

    mov eax, esi
    shr eax, 16
    and eax, 0xFF
    imul eax, ecx
    mov r8d, edi
    shr r8d, 16
    and r8d, 0xFF
    imul r8d, ebx
    add eax, r8d
    add eax, 127
    mov r8d, eax
    shr r8d, 8
    lea eax, [eax + r8d + 1]
    shr eax, 8
    shl eax, 16
    or r9d, eax
    or r9d, 0xFF000000
    mov [r13 + rdx * 4], r9d
    jmp .tnext_x

.topaque:
    movsxd rdx, r15d
    mov [r13 + rdx * 4], esi

.tnext_x:
    inc r15d
    jmp .tx_loop

.tnext_y:
    inc r12d
    jmp .ty_loop

.tdone:
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
.ret_now:
    ret

