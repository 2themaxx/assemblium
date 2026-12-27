; src/render/canvas.asm - HTML5 <canvas> 2D Pixel Buffer Engine
; Zero libc, zero external libraries. Pure x86-64 NASM Assembly.
; Reuses SSE2 fb_fill_rect and anti-aliased fb_draw_text via stack Framebuffer.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_zero
extern fb_fill_rect, fb_draw_text

section .bss
align 16
g_canvases:     resb MAX_CANVASES * CANVAS_SIZE

section .text

global canvas_create, canvas_find_by_node, canvas_get_info, canvas_reset_all
global canvas_set_fill_style, canvas_fill_rect, canvas_clear_rect
global canvas_fill_text, canvas_put_rgba

; ----------------------------------------------------------------------------
; Internal: _canvas_slot(edi=canvas_id) -> rax = Canvas* or 0 if invalid/unused
; Preserves all registers except rax, r10.
; ----------------------------------------------------------------------------
_canvas_slot:
    cmp edi, MAX_CANVASES
    jae .bad
    mov eax, edi
    shl rax, 6                  ; * CANVAS_SIZE (64)
    lea r10, [rel g_canvases]
    add rax, r10
    cmp qword [rax + CANVAS_PIXELS], 0
    je .bad
    ret
.bad:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; canvas_find_by_node(rdi=node_idx) -> rax = canvas_id (0..7) or -1
; ----------------------------------------------------------------------------
canvas_find_by_node:
    lea rcx, [rel g_canvases]
    xor eax, eax
.loop:
    cmp eax, MAX_CANVASES
    jae .not_found
    cmp qword [rcx + CANVAS_PIXELS], 0
    je .next
    cmp [rcx + CANVAS_NODE_IDX], edi
    je .found
.next:
    add rcx, CANVAS_SIZE
    inc eax
    jmp .loop
.found:
    ret
.not_found:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; canvas_create(rdi=node_idx, rsi=width, rdx=height) -> rax = canvas_id (0..7) or -1
; Clamps width to [1..1920] and height to [1..1080].
; Returns existing id if a canvas is already bound to node_idx.
; ----------------------------------------------------------------------------
canvas_create:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12d, edi               ; node_idx
    mov r13d, esi               ; width
    mov r14d, edx               ; height

    ; Clamp width to [1..1920]
    cmp r13d, 1
    jge .w_min_ok
    mov r13d, 1
.w_min_ok:
    cmp r13d, 1920
    jle .w_max_ok
    mov r13d, 1920
.w_max_ok:

    ; Clamp height to [1..1080]
    cmp r14d, 1
    jge .h_min_ok
    mov r14d, 1
.h_min_ok:
    cmp r14d, 1080
    jle .h_max_ok
    mov r14d, 1080
.h_max_ok:

    ; Reuse existing canvas for node_idx if already created
    mov edi, r12d
    call canvas_find_by_node
    test rax, rax
    jns .done

    ; Find first free slot (CANVAS_PIXELS == 0)
    lea rbx, [rel g_canvases]
    xor r15d, r15d              ; slot index 0..7
.find_free:
    cmp r15d, MAX_CANVASES
    jae .fail
    cmp qword [rbx + CANVAS_PIXELS], 0
    je .got_slot
    add rbx, CANVAS_SIZE
    inc r15d
    jmp .find_free

.got_slot:
    ; alloc_size = page_align(width * height * 4)
    mov eax, r13d
    imul rax, r14
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    push rax                    ; save alloc_size (6 pushes -> 16-byte aligned!)
    mov rdi, rax
    call mem_alloc_pages
    pop rcx                     ; alloc_size
    test rax, rax
    jz .fail

    mov [rbx + CANVAS_PIXELS], rax
    mov [rbx + CANVAS_ALLOC_SIZE], rcx
    mov [rbx + CANVAS_WIDTH], r13d
    mov [rbx + CANVAS_HEIGHT], r14d
    mov dword [rbx + CANVAS_FILL_COL], 0xFF000000
    mov [rbx + CANVAS_NODE_IDX], r12d
    mov dword [rbx + CANVAS_DIRTY], 1
    mov eax, r15d
    jmp .done

.fail:
    mov rax, -1
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; canvas_get_info(rdi=canvas_id, rsi=out_pixels_ptr, rdx=out_w_ptr, rcx=out_h_ptr) -> rax
; Returns 1 if valid, 0 if invalid.
; ----------------------------------------------------------------------------
canvas_get_info:
    call _canvas_slot
    test rax, rax
    jz .invalid
    test rsi, rsi
    jz .no_px
    mov r8, [rax + CANVAS_PIXELS]
    mov [rsi], r8
.no_px:
    test rdx, rdx
    jz .no_w
    mov r8d, [rax + CANVAS_WIDTH]
    mov [rdx], r8d
.no_w:
    test rcx, rcx
    jz .ok
    mov r8d, [rax + CANVAS_HEIGHT]
    mov [rcx], r8d
.ok:
    mov eax, 1
    ret
.invalid:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; canvas_reset_all()
; Unmaps all active canvas pixel buffers and zeroes the canvas table.
; ----------------------------------------------------------------------------
canvas_reset_all:
    push rbx
    push r12
    sub rsp, 8                  ; 16-byte aligned
    lea rbx, [rel g_canvases]
    xor r12d, r12d
.loop:
    cmp r12d, MAX_CANVASES
    jae .zero_table
    mov rdi, [rbx + CANVAS_PIXELS]
    test rdi, rdi
    jz .next
    mov rsi, [rbx + CANVAS_ALLOC_SIZE]
    call mem_free_pages
.next:
    add rbx, CANVAS_SIZE
    inc r12d
    jmp .loop
.zero_table:
    lea rdi, [rel g_canvases]
    mov esi, MAX_CANVASES * CANVAS_SIZE
    call mem_zero
    add rsp, 8
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; canvas_set_fill_style(rdi=canvas_id, rsi=argb_u32)
; ----------------------------------------------------------------------------
canvas_set_fill_style:
    call _canvas_slot
    test rax, rax
    jz .done
    mov [rax + CANVAS_FILL_COL], esi
.done:
    ret

; ----------------------------------------------------------------------------
; canvas_fill_rect(rdi=canvas_id, rsi=x, rdx=y, rcx=w, r8=h)
; Builds a stack Framebuffer descriptor and delegates to SSE2 fb_fill_rect.
; ----------------------------------------------------------------------------
canvas_fill_rect:
    call _canvas_slot
    test rax, rax
    jz .done
    mov r9d, [rax + CANVAS_FILL_COL]
    jmp _canvas_fill_rect_col
.done:
    ret

; ----------------------------------------------------------------------------
; canvas_clear_rect(rdi=canvas_id, rsi=x, rdx=y, rcx=w, r8=h)
; Clears rectangle to transparent 0x00000000 via SSE2 fb_fill_rect.
; ----------------------------------------------------------------------------
canvas_clear_rect:
    call _canvas_slot
    test rax, rax
    jz .ret_now
    xor r9d, r9d                ; 0x00000000
    jmp _canvas_fill_rect_col
.ret_now:
    ret

_canvas_fill_rect_col:
    ; rax=Canvas*, rsi=x, rdx=y, rcx=w, r8=h, r9d=color
    sub rsp, 40                 ; 32-byte Framebuffer + 8-byte alignment
    mov dword [rax + CANVAS_DIRTY], 1
    mov r10, [rax + CANVAS_PIXELS]
    mov [rsp + FB_PIXELS], r10
    mov r10, [rax + CANVAS_ALLOC_SIZE]
    mov [rsp + FB_ALLOC_SIZE], r10
    mov r10d, [rax + CANVAS_WIDTH]
    mov [rsp + FB_WIDTH], r10d
    shl r10d, 2
    mov [rsp + FB_STRIDE], r10d
    mov r10d, [rax + CANVAS_HEIGHT]
    mov [rsp + FB_HEIGHT], r10d

    mov rdi, rsp
    call fb_fill_rect
    add rsp, 40
.done:
    ret

; ----------------------------------------------------------------------------
; canvas_fill_text(rdi=canvas_id, rsi=str_ptr, rdx=str_len, rcx=x, r8=y)
; Draws anti-aliased text onto canvas with CANVAS_FILL_COL via fb_draw_text.
; ----------------------------------------------------------------------------
canvas_fill_text:
    test rsi, rsi
    jz .done
    test rdx, rdx
    jle .done
    call _canvas_slot
    test rax, rax
    jz .done

    ; Stack layout (56 bytes -> 16-byte aligned before call):
    ;   [rsp + 0]       = flags arg for fb_draw_text (qword)
    ;   [rsp + 16..47]  = temporary Framebuffer (32 bytes)
    sub rsp, 56
    mov dword [rax + CANVAS_DIRTY], 1

    mov r10, [rax + CANVAS_PIXELS]
    mov [rsp + 16 + FB_PIXELS], r10
    mov r10, [rax + CANVAS_ALLOC_SIZE]
    mov [rsp + 16 + FB_ALLOC_SIZE], r10
    mov r10d, [rax + CANVAS_WIDTH]
    mov [rsp + 16 + FB_WIDTH], r10d
    shl r10d, 2
    mov [rsp + 16 + FB_STRIDE], r10d
    mov r10d, [rax + CANVAS_HEIGHT]
    mov [rsp + 16 + FB_HEIGHT], r10d

    ; Remap args for fb_draw_text(fb, x, y, str_ptr, str_len, fg_color, [rsp]=flags)
    mov r9d, [rax + CANVAS_FILL_COL]
    mov r10, rsi                ; str_ptr
    mov r11, rdx                ; str_len
    lea rdi, [rsp + 16]         ; fb_ptr
    mov esi, ecx                ; x
    mov edx, r8d                ; y
    mov rcx, r10                ; str_ptr
    mov r8, r11                 ; str_len
    mov qword [rsp], 0          ; crisp proportional AA flags
    call fb_draw_text

    add rsp, 56
.done:
    ret

; ----------------------------------------------------------------------------
; canvas_put_rgba(rdi=canvas_id, rsi=rgba_ptr, rdx=img_w, rcx=img_h, r8=dx, r9=dy)
; Clips [dx..dx+img_w) x [dy..dy+img_h) against [0..cw) x [0..ch) and converts
; 32-bit RGBA bytes (R,G,B,A) -> 32-bit BGRA (B,G,R,A).
; ----------------------------------------------------------------------------
canvas_put_rgba:
    test rsi, rsi
    jz .ret_early
    test edx, edx
    jle .ret_early
    test ecx, ecx
    jle .ret_early
    call _canvas_slot
    test rax, rax
    jz .ret_early

    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp

    ; Save inputs
    mov rbx, rax                ; Canvas*
    mov r12, rsi                ; rgba_ptr
    movsxd r13, edx             ; img_w
    movsxd r14, ecx             ; img_h
    movsxd r8, r8d              ; x0 = dx
    movsxd r9, r9d              ; y0 = dy

    ; Clip X against [0..cw)
    xor r10, r10                ; sx0 = 0
    lea rax, [r8 + r13]         ; x1 = dx + img_w
    test r8, r8
    jns .x0_ok
    mov r10, r8
    neg r10                     ; sx0 = -dx
    xor r8d, r8d                ; x0 = 0
.x0_ok:
    movsxd rcx, dword [rbx + CANVAS_WIDTH]
    cmp rax, rcx
    jle .x1_ok
    mov rax, rcx
.x1_ok:
    sub rax, r8                 ; copy_w = x1 - x0
    jle .done
    mov r15, rax                ; r15 = copy_w

    ; Clip Y against [0..ch)
    xor r11, r11                ; sy0 = 0
    lea rax, [r9 + r14]         ; y1 = dy + img_h
    test r9, r9
    jns .y0_ok
    mov r11, r9
    neg r11                     ; sy0 = -dy
    xor r9d, r9d                ; y0 = 0
.y0_ok:
    movsxd rcx, dword [rbx + CANVAS_HEIGHT]
    cmp rax, rcx
    jle .y1_ok
    mov rax, rcx
.y1_ok:
    sub rax, r9                 ; copy_h = y1 - y0
    jle .done
    mov rbp, rax                ; rbp = copy_h

    mov dword [rbx + CANVAS_DIRTY], 1

    ; Compute initial src_row and dst_row pointers
    ; src_row = rgba_ptr + (sy0 * img_w + sx0) * 4
    imul r11, r13
    add r11, r10
    lea r12, [r12 + r11 * 4]    ; r12 = src_row

    ; dst_row = pixels + (y0 * cw + x0) * 4
    movsxd r14, dword [rbx + CANVAS_WIDTH]
    imul r9, r14
    add r9, r8
    mov rdi, [rbx + CANVAS_PIXELS]
    lea rdi, [rdi + r9 * 4]     ; rdi = dst_row

    shl r13, 2                  ; r13 = src_stride (img_w * 4)
    shl r14, 2                  ; r14 = dst_stride (cw * 4)

.row_loop:
    xor rcx, rcx                ; col = 0..copy_w-1
.px_loop:
    mov eax, [r12 + rcx * 4]    ; 0xAA_BB_GG_RR
    mov edx, eax
    and eax, 0xFF00FF00         ; 0xAA_00_GG_00
    bswap edx                   ; 0xRR_GG_BB_AA
    shr edx, 8                  ; 0x00_RR_GG_BB
    and edx, 0x00FF00FF         ; 0x00_RR_00_BB
    or eax, edx                 ; 0xAA_RR_GG_BB (BGRA in memory)
    mov [rdi + rcx * 4], eax
    inc rcx
    cmp rcx, r15
    jb .px_loop

    add r12, r13
    add rdi, r14
    dec rbp
    jnz .row_loop

.done:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
.ret_early:
    ret
