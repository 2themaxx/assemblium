; src/render/gif.asm - Pure x86-64 Animated GIF87a/GIF89a & LZW Decoder
; Full Logical Screen Descriptor, GCT/LCT, Graphic Control Extension (0x21 0xF9:
; delay, transparency, disposal 0..3), Image Descriptor (0x2C, interlaced + non),
; variable-width 4096-entry LZW decoder, and up to 8 concurrent 32-frame animations.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero

%define GIF_MAX_ANIMS       8
%define GIF_MAX_FRAMES      32
%define GIF_MAX_DIM         4096
%define GIF_LZW_SCRATCH     24576           ; prefix[4096]*2 + suffix[4096] + stack[4096] + gct + lct

; Scratch offsets
%define GSCR_PREFIX         0               ; u16[4096] (8192 B)
%define GSCR_SUFFIX         8192            ; u8[4096]  (4096 B)
%define GSCR_STACK          12288           ; u8[4096]  (4096 B)
%define GSCR_GCT            16384           ; u32[256]  (1024 B)
%define GSCR_LCT            17408           ; u32[256]  (1024 B)

; GifAnim struct (192 bytes)
%define GANIM_ACTIVE        0               ; dword
%define GANIM_IMG_SLOT      4               ; dword
%define GANIM_WIDTH         8               ; dword
%define GANIM_HEIGHT        12              ; dword
%define GANIM_FRAME_CNT     16              ; dword
%define GANIM_CUR_FRAME     20              ; dword
%define GANIM_LAST_MS       24              ; qword
%define GANIM_FRAMES_PTR    32              ; qword
%define GANIM_ALLOC_SIZE    40              ; qword
%define GANIM_FRAME_BYTES   48              ; qword
%define GANIM_DELAYS        56              ; dword[32] (128 B)
%define GANIM_SIZE          192

section .rodata
gif_interlace_start: dd 0, 4, 2, 1
gif_interlace_step:  dd 8, 8, 4, 2

section .bss
align 8
g_gif_anims:    resb (GIF_MAX_ANIMS * GANIM_SIZE)

section .text

global gif_decode, gif_tick_animations, gif_reset_animations

; ============================================================================
; gif_reset_animations()
; Frees all multi-frame animation buffers and resets animation slots.
; ============================================================================
gif_reset_animations:
    push rbx
    push r12
    lea rbx, [rel g_gif_anims]
    xor r12d, r12d
.loop:
    cmp r12d, GIF_MAX_ANIMS
    jae .clear
    mov rdi, [rbx + GANIM_FRAMES_PTR]
    mov rsi, [rbx + GANIM_ALLOC_SIZE]
    test rdi, rdi
    jz .next
    call mem_free_pages
.next:
    add rbx, GANIM_SIZE
    inc r12d
    jmp .loop
.clear:
    lea rdi, [rel g_gif_anims]
    mov esi, GIF_MAX_ANIMS * GANIM_SIZE
    call mem_zero
    pop r12
    pop rbx
    ret

; ============================================================================
; gif_tick_animations(rdi=doc_ptr, rsi=now_ms) -> eax (1 if any frame stepped)
; ============================================================================
gif_tick_animations:
    test rdi, rdi
    jz .ret0
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov r12, rdi                ; doc_ptr
    mov r13, rsi                ; now_ms
    xor r14d, r14d              ; any_changed = 0
    lea rbx, [rel g_gif_anims]
    xor r15d, r15d              ; slot = 0

.loop:
    cmp r15d, GIF_MAX_ANIMS
    jae .done
    cmp dword [rbx + GANIM_ACTIVE], 0
    je .next
    cmp dword [rbx + GANIM_FRAME_CNT], 2
    jl .next

    mov rax, [rbx + GANIM_LAST_MS]
    test rax, rax
    jnz .chk_elapsed
    mov [rbx + GANIM_LAST_MS], r13
    jmp .next

.chk_elapsed:
    mov rcx, r13
    sub rcx, rax                ; elapsed_ms
    mov eax, [rbx + GANIM_CUR_FRAME]
    mov edx, [rbx + GANIM_DELAYS + rax * 4]
    cmp edx, 10
    jge .d_ok
    mov edx, 100
.d_ok:
    movsxd rdx, edx
    cmp rcx, rdx
    jl .next

    ; Advance to next frame
    inc eax
    cmp eax, [rbx + GANIM_FRAME_CNT]
    jl .fr_ok
    xor eax, eax
.fr_ok:
    mov [rbx + GANIM_CUR_FRAME], eax
    mov [rbx + GANIM_LAST_MS], r13

    ; Validate target ImageAsset in doc_ptr
    mov ecx, [rbx + GANIM_IMG_SLOT]
    test ecx, ecx
    js .next
    cmp ecx, [r12 + DOC_IMAGE_COUNT]
    jge .next
    mov r8, [r12 + DOC_IMAGES_PTR]
    test r8, r8
    jz .next
    imul rcx, IMG_SIZE
    add r8, rcx                 ; ImageAsset*
    cmp dword [r8 + IMG_VALID], 0
    je .next
    mov rdi, [r8 + IMG_PIXELS]
    test rdi, rdi
    jz .next
    mov ecx, [rbx + GANIM_WIDTH]
    cmp ecx, [r8 + IMG_WIDTH]
    jne .next
    mov ecx, [rbx + GANIM_HEIGHT]
    cmp ecx, [r8 + IMG_HEIGHT]
    jne .next

    ; Copy frame pixels into IMG_PIXELS
    mov rdx, [rbx + GANIM_FRAME_BYTES]
    movsxd rsi, eax
    imul rsi, rdx
    add rsi, [rbx + GANIM_FRAMES_PTR]
    call mem_copy
    mov r14d, 1

.next:
    add rbx, GANIM_SIZE
    inc r15d
    jmp .loop

.done:
    mov eax, r14d
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.ret0:
    xor eax, eax
    ret

; ============================================================================
; Internal: _gif_read_palette(rdi=src_rgb, esi=num_entries, rdx=dst_bgra)
; Converts GIF 24-bit RGB table into 256-entry 0xFFRRGGBB BGRA table.
; ============================================================================
_gif_read_palette:
    xor ecx, ecx
.loop:
    cmp ecx, esi
    jae .done
    movzx eax, byte [rdi]       ; R
    shl eax, 16
    movzx r8d, byte [rdi + 1]   ; G
    shl r8d, 8
    or eax, r8d
    movzx r8d, byte [rdi + 2]   ; B
    or eax, r8d
    or eax, 0xFF000000
    mov [rdx + rcx * 4], eax
    add rdi, 3
    inc ecx
    jmp .loop
.done:
    ret

; ============================================================================
; Internal: _gif_lzw_decode(rdi=src_ptr, rsi=src_end, rdx=min_code_size,
;                           rcx=dst_idx_buf, r8=dst_cap, r9=scratch_ptr)
;   -> rax = new src_ptr after 0x00 sub-block terminator (or 0 on err)
; Variable-width LSB-first GIF LZW decoder (4096-entry dictionary).
; ============================================================================
_gif_lzw_decode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88                 ; 6 pushes + ret + 88 = 144 (16-byte aligned!)

    ; Locals:
    ; [rbp-48] = src_end
    ; [rbp-56] = dst_buf
    ; [rbp-64] = dst_cap
    ; [rbp-72] = dst_pos
    ; [rbp-80] = scratch
    ; [rbp-84] = min_code_size
    ; [rbp-88] = clear_code
    ; [rbp-92] = eoi_code
    ; [rbp-96] = code_size
    ; [rbp-100]= next_code
    ; [rbp-104]= old_code
    ; [rbp-108]= first_char
    ; [rbp-112]= sub_rem (bytes remaining in current sub-block)
    ; [rbp-116]= sub_eof (1 if 0-length terminator reached)
    ; [rbp-120]= bit_buf (u64)
    ; [rbp-124]= bit_cnt (u32)
    mov [rbp - 48], rsi
    mov [rbp - 56], rcx
    mov [rbp - 64], r8
    mov qword [rbp - 72], 0
    mov [rbp - 80], r9
    mov [rbp - 84], edx

    mov r12, rdi                ; src_ptr (advances through sub-blocks)

    mov ecx, edx
    mov eax, 1
    shl eax, cl                 ; clear_code = 1 << min_code_size
    mov [rbp - 88], eax
    lea edx, [eax + 1]          ; eoi_code
    mov [rbp - 92], edx
    inc edx                     ; next_code = eoi_code + 1
    mov [rbp - 100], edx
    mov eax, [rbp - 84]
    inc eax                     ; code_size = min_code_size + 1
    mov [rbp - 96], eax
    mov dword [rbp - 104], -1   ; old_code = -1
    mov dword [rbp - 108], 0    ; first_char = 0
    mov dword [rbp - 112], 0    ; sub_rem = 0
    mov dword [rbp - 116], 0    ; sub_eof = 0
    mov qword [rbp - 120], 0    ; bit_buf = 0
    mov dword [rbp - 124], 0    ; bit_cnt = 0

    ; Initialize base dictionary suffix[0..clear_code-1] = i
    mov rbx, r9
    xor ecx, ecx
    mov edx, [rbp - 88]
.init_dict:
    cmp ecx, edx
    jae .code_loop
    mov [rbx + GSCR_SUFFIX + rcx], cl
    mov word [rbx + GSCR_PREFIX + rcx * 2], 0
    inc ecx
    jmp .init_dict

.code_loop:
    ; Refill bit_buf until bit_cnt >= code_size
    mov r13, [rbp - 120]        ; bit_buf
    mov r14d, [rbp - 124]       ; bit_cnt
.refill:
    cmp r14d, [rbp - 96]
    jge .have_bits
    cmp dword [rbp - 112], 0
    jg .read_byte
    cmp dword [rbp - 116], 0
    jne .skip_rest
    cmp r12, [rbp - 48]
    jae .skip_rest
    movzx eax, byte [r12]
    inc r12
    test eax, eax
    jnz .new_sub
    mov dword [rbp - 116], 1
    jmp .skip_rest
.new_sub:
    mov [rbp - 112], eax
.read_byte:
    cmp r12, [rbp - 48]
    jae .skip_rest
    movzx rax, byte [r12]
    inc r12
    dec dword [rbp - 112]
    mov ecx, r14d
    shl rax, cl
    or r13, rax
    add r14d, 8
    jmp .refill

.have_bits:
    mov ecx, [rbp - 96]         ; code_size
    mov eax, 1
    shl eax, cl
    dec eax                     ; mask = (1 << code_size) - 1
    and eax, r13d               ; code
    shr r13, cl
    sub r14d, ecx
    mov [rbp - 120], r13
    mov [rbp - 124], r14d

    ; Handle Clear Code
    cmp eax, [rbp - 88]
    jne .chk_eoi
    mov ecx, [rbp - 84]
    inc ecx
    mov [rbp - 96], ecx         ; code_size = min_code_size + 1
    mov ecx, [rbp - 92]
    inc ecx
    mov [rbp - 100], ecx        ; next_code = eoi_code + 1
    mov dword [rbp - 104], -1   ; old_code = -1
    jmp .code_loop

.chk_eoi:
    cmp eax, [rbp - 92]
    je .skip_rest

    ; First code after Clear
    cmp dword [rbp - 104], -1
    jne .normal_code
    cmp eax, [rbp - 88]
    jae .skip_rest
    mov [rbp - 104], eax
    mov [rbp - 108], eax
    mov r8, [rbp - 72]
    cmp r8, [rbp - 64]
    jae .code_loop
    mov r9, [rbp - 56]
    mov [r9 + r8], al
    inc qword [rbp - 72]
    jmp .code_loop

.normal_code:
    mov r15d, eax               ; in_code
    xor r14d, r14d              ; stack_sp = 0
    mov ecx, eax                ; cur = code

    cmp eax, [rbp - 100]
    jb .walk_dict
    ja .skip_rest               ; invalid code -> stop frame cleanly
    ; Special KwKwK case: code == next_code
    mov dl, [rbp - 108]
    mov [rbx + GSCR_STACK], dl
    mov r14d, 1
    mov ecx, [rbp - 104]        ; cur = old_code

.walk_dict:
    mov edx, [rbp - 88]         ; clear_code
.wd_loop:
    cmp ecx, edx
    jb .wd_base
    cmp r14d, 4095
    jae .wd_base
    mov al, [rbx + GSCR_SUFFIX + rcx]
    mov [rbx + GSCR_STACK + r14], al
    inc r14d
    movzx ecx, word [rbx + GSCR_PREFIX + rcx * 2]
    jmp .wd_loop

.wd_base:
    mov [rbp - 108], ecx        ; first_char = base symbol
    mov [rbx + GSCR_STACK + r14], cl
    inc r14d

    ; Pop stack[] to dst_buf
    mov r8, [rbp - 72]
    mov r9, [rbp - 64]
    mov r10, [rbp - 56]
.pop_loop:
    test r14d, r14d
    jz .pop_done
    dec r14d
    cmp r8, r9
    jae .pop_loop
    mov al, [rbx + GSCR_STACK + r14]
    mov [r10 + r8], al
    inc r8
    jmp .pop_loop
.pop_done:
    mov [rbp - 72], r8

    ; Add (old_code, first_char) to dictionary if next_code < 4096
    mov eax, [rbp - 100]
    cmp eax, 4096
    jae .upd_old
    mov ecx, [rbp - 104]
    mov [rbx + GSCR_PREFIX + rax * 2], cx
    mov cl, [rbp - 108]
    mov [rbx + GSCR_SUFFIX + rax], cl
    inc eax
    mov [rbp - 100], eax
    ; Increase code_size if next_code == (1 << code_size) && code_size < 12
    mov ecx, [rbp - 96]
    cmp ecx, 12
    jge .upd_old
    mov edx, 1
    shl edx, cl
    cmp eax, edx
    jne .upd_old
    inc ecx
    mov [rbp - 96], ecx

.upd_old:
    mov [rbp - 104], r15d       ; old_code = in_code
    jmp .code_loop

.skip_rest:
    ; Drain remainder of current sub-block and any trailing sub-blocks until 0x00
    mov eax, [rbp - 112]
    add r12, rax
    cmp r12, [rbp - 48]
    jbe .sr_chk
    mov r12, [rbp - 48]
    jmp .done
.sr_chk:
    cmp dword [rbp - 116], 0
    jne .done
.sr_loop:
    cmp r12, [rbp - 48]
    jae .done
    movzx eax, byte [r12]
    inc r12
    test eax, eax
    jz .done
    add r12, rax
    jmp .sr_loop

.done:
    mov rax, r12
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ============================================================================
; gif_decode(rdi=data_ptr, rsi=data_len, rdx=img_asset_ptr, ecx=img_slot_idx)
;   -> rax = 0 ok, -1 err
; ============================================================================
gif_decode:
    test rdi, rdi
    jz .err_early
    cmp rsi, 14
    jb .err_early
    test rdx, rdx
    jz .err_early

    ; Verify "GIF87a" or "GIF89a"
    cmp dword [rdi], 'GIF8'
    jne .err_early
    mov ax, [rdi + 4]
    cmp ax, '9a'
    je .sig_ok
    cmp ax, '7a'
    jne .err_early
.sig_ok:

    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 344                ; 6 pushes + ret + 344 = 400 (16-byte aligned!)

    ; Locals:
    ; [rbp-48]  = img_asset_ptr
    ; [rbp-52]  = img_slot_idx
    ; [rbp-56]  = ls_w
    ; [rbp-60]  = ls_h
    ; [rbp-64]  = has_gct
    ; [rbp-72]  = frame_bytes (ls_w * ls_h * 4)
    ; [rbp-80]  = frame_alloc (page-aligned frame_bytes)
    ; [rbp-88]  = scratch_ptr
    ; [rbp-96]  = canvas_ptr
    ; [rbp-104] = prev_canvas_ptr
    ; [rbp-112] = frame0_ptr (dest for img_asset)
    ; [rbp-120] = multi_ptr (allocated on frame 2+)
    ; [rbp-128] = multi_alloc
    ; [rbp-132] = max_multi_frames
    ; [rbp-136] = frame_count
    ; [rbp-140] = gce_delay_ms
    ; [rbp-144] = gce_disposal
    ; [rbp-148] = gce_has_trans
    ; [rbp-152] = gce_trans_idx
    ; [rbp-156] = img_left
    ; [rbp-160] = img_top
    ; [rbp-164] = img_w
    ; [rbp-168] = img_h
    ; [rbp-172] = img_interlaced
    ; [rbp-184] = active_pal_ptr
    ; [rbp-192] = idx_buf_ptr
    ; [rbp-200] = idx_buf_alloc
    ; [rbp-328..rbp-201] = delays[32] (128 bytes)

    mov [rbp - 48], rdx
    mov [rbp - 52], ecx
    xor eax, eax
    mov [rbp - 88], rax
    mov [rbp - 96], rax
    mov [rbp - 104], rax
    mov [rbp - 112], rax
    mov [rbp - 120], rax
    mov [rbp - 128], rax
    mov [rbp - 192], rax
    mov [rbp - 200], rax
    mov dword [rbp - 136], 0    ; frame_count = 0
    mov dword [rbp - 140], 100  ; default delay 100ms
    mov dword [rbp - 144], 0    ; disposal = 0
    mov dword [rbp - 148], 0    ; has_trans = 0
    mov dword [rbp - 152], 0    ; trans_idx = 0

    mov r12, rdi                ; cur_ptr
    lea r13, [rdi + rsi]        ; data_end

    ; Parse Logical Screen Descriptor (offset 6..12)
    movzx eax, word [r12 + 6]
    mov [rbp - 56], eax         ; ls_w
    movzx ecx, word [r12 + 8]
    mov [rbp - 60], ecx         ; ls_h
    test eax, eax
    jz .fail
    test ecx, ecx
    jz .fail
    cmp eax, GIF_MAX_DIM
    ja .fail
    cmp ecx, GIF_MAX_DIM
    ja .fail

    imul rax, rcx
    shl rax, 2                  ; frame_bytes = w * h * 4
    mov [rbp - 72], rax
    add rax, 4095
    and rax, ~4095
    mov [rbp - 80], rax         ; frame_alloc

    ; Allocate scratch, canvas, prev_canvas, frame0
    mov rdi, GIF_LZW_SCRATCH
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 88], rax

    mov rdi, [rbp - 80]
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 96], rax         ; canvas (zeroed = transparent)

    mov rdi, [rbp - 80]
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 104], rax        ; prev_canvas

    mov rdi, [rbp - 80]
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 112], rax        ; frame0_ptr

    ; Parse Global Color Table if present
    movzx eax, byte [r12 + 10]  ; packed
    add r12, 13                 ; past header + LSD
    mov dword [rbp - 64], 0
    test eax, 0x80
    jz .block_loop
    and eax, 7
    mov ecx, eax
    inc ecx
    mov esi, 1
    shl esi, cl                 ; num_gct = 1 << ((packed & 7) + 1)
    lea rdx, [rsi + rsi * 2]    ; gct_bytes = num_gct * 3
    lea rax, [r12 + rdx]
    cmp rax, r13
    ja .fail
    mov rdi, r12
    mov rbx, [rbp - 88]
    lea rdx, [rbx + GSCR_GCT]
    push rsi
    call _gif_read_palette
    pop rsi
    lea rax, [rsi + rsi * 2]
    add r12, rax
    mov dword [rbp - 64], 1

    ; ========================================================================
    ; Main GIF Block Loop
    ; ========================================================================
.block_loop:
    cmp r12, r13
    jae .finish_decode
    movzx eax, byte [r12]
    inc r12
    cmp al, 0x3B                ; Trailer
    je .finish_decode
    cmp al, 0x21                ; Extension
    je .handle_ext
    cmp al, 0x2C                ; Image Descriptor
    je .handle_img
    ; Skip unexpected padding / 0x00 bytes
    jmp .block_loop

.handle_ext:
    cmp r12, r13
    jae .finish_decode
    movzx eax, byte [r12]       ; ext label
    inc r12
    cmp al, 0xF9                ; Graphic Control Extension
    jne .skip_subblocks
    cmp r12, r13
    jae .finish_decode
    movzx ecx, byte [r12]       ; block size
    inc r12
    cmp ecx, 4
    jb .skip_subblocks
    lea rax, [r12 + rcx]
    cmp rax, r13
    ja .finish_decode

    movzx edx, byte [r12]       ; packed
    mov eax, edx
    shr eax, 2
    and eax, 7
    mov [rbp - 144], eax        ; disposal
    and edx, 1
    mov [rbp - 148], edx        ; has_trans
    movzx eax, word [r12 + 1]   ; delay in centiseconds
    imul eax, 10                ; -> milliseconds
    test eax, eax
    jnz .gce_d_ok
    mov eax, 100
.gce_d_ok:
    mov [rbp - 140], eax
    movzx eax, byte [r12 + 3]
    mov [rbp - 152], eax        ; trans_idx
    add r12, rcx
    ; Fall through to skip terminating 0x00 sub-block

.skip_subblocks:
    cmp r12, r13
    jae .finish_decode
    movzx eax, byte [r12]
    inc r12
    test eax, eax
    jz .block_loop
    add r12, rax
    jmp .skip_subblocks

    ; ========================================================================
    ; Image Descriptor (0x2C)
    ; ========================================================================
.handle_img:
    lea rax, [r12 + 10]         ; 9-byte descriptor + 1-byte LZW min code size
    cmp rax, r13
    ja .finish_decode

    movzx eax, word [r12]
    mov [rbp - 156], eax        ; img_left
    movzx eax, word [r12 + 2]
    mov [rbp - 160], eax        ; img_top
    movzx eax, word [r12 + 4]
    mov [rbp - 164], eax        ; img_w
    movzx eax, word [r12 + 6]
    mov [rbp - 168], eax        ; img_h
    movzx eax, byte [r12 + 8]   ; img_packed
    add r12, 9

    mov ecx, eax
    shr ecx, 6
    and ecx, 1
    mov [rbp - 172], ecx        ; interlaced

    ; Select LCT or GCT
    mov rbx, [rbp - 88]
    lea rdx, [rbx + GSCR_GCT]
    mov [rbp - 184], rdx
    test eax, 0x80
    jz .img_lzw_size
    and eax, 7
    mov ecx, eax
    inc ecx
    mov esi, 1
    shl esi, cl                 ; num_lct
    lea rdx, [rsi + rsi * 2]
    lea rax, [r12 + rdx]
    cmp rax, r13
    ja .finish_decode
    mov rdi, r12
    lea rdx, [rbx + GSCR_LCT]
    mov [rbp - 184], rdx
    push rsi
    call _gif_read_palette
    pop rsi
    lea rax, [rsi + rsi * 2]
    add r12, rax

.img_lzw_size:
    cmp r12, r13
    jae .finish_decode
    movzx edx, byte [r12]       ; lzw_min_code_size
    inc r12
    cmp edx, 2
    jb .finish_decode
    cmp edx, 8
    ja .finish_decode

    ; Allocate decoded index buffer for img_w * img_h
    mov eax, [rbp - 164]
    imul eax, dword [rbp - 168]
    test rax, rax
    jz .skip_subblocks
    mov r14, rax                ; img_npix
    mov rdi, rax
    add rdi, 4095
    and rdi, ~4095
    mov [rbp - 200], rdi
    push rdx
    call mem_alloc_pages
    pop rdx
    test rax, rax
    jz .fail
    mov [rbp - 192], rax

    ; Decode LZW stream into idx_buf
    mov rdi, r12
    mov rsi, r13
    ; edx = min_code_size
    mov rcx, rax                ; dst_idx_buf
    mov r8, r14                 ; dst_cap
    mov r9, [rbp - 88]          ; scratch
    call _gif_lzw_decode
    mov r12, rax                ; advance past image sub-blocks

    ; If disposal == 3 (restore to previous), save canvas -> prev_canvas
    cmp dword [rbp - 144], 3
    jne .composite
    mov rdi, [rbp - 104]
    mov rsi, [rbp - 96]
    mov rdx, [rbp - 72]
    call mem_copy

    ; Composite decoded indices onto canvas (handling interlace + transparency)
.composite:
    mov rbx, [rbp - 192]        ; src_idx_ptr
    mov r14, [rbp - 184]        ; palette_ptr
    mov r15, [rbp - 96]         ; canvas_ptr

    cmp dword [rbp - 172], 0
    jne .comp_interlaced

    ; Non-interlaced row loop
    xor r8d, r8d                ; iy = 0..img_h-1
.ni_y:
    cmp r8d, [rbp - 168]
    jge .comp_done
    mov eax, [rbp - 160]
    add eax, r8d                ; cy = img_top + iy
    cmp eax, [rbp - 60]
    jae .ni_y_skip
    imul eax, [rbp - 56]
    lea r9, [r15 + rax * 4]     ; dst_row = canvas + cy * ls_w * 4
    xor r10d, r10d              ; ix = 0..img_w-1
.ni_x:
    cmp r10d, [rbp - 164]
    jge .ni_y_next
    movzx eax, byte [rbx]
    inc rbx
    cmp dword [rbp - 148], 0
    je .ni_plot
    cmp eax, [rbp - 152]
    je .ni_x_next
.ni_plot:
    mov ecx, [rbp - 156]
    add ecx, r10d               ; cx = img_left + ix
    cmp ecx, [rbp - 56]
    jae .ni_x_next
    mov edx, [r14 + rax * 4]
    mov [r9 + rcx * 4], edx
.ni_x_next:
    inc r10d
    jmp .ni_x
.ni_y_skip:
    mov eax, [rbp - 164]
    add rbx, rax
.ni_y_next:
    inc r8d
    jmp .ni_y

.comp_interlaced:
    xor r11d, r11d              ; pass = 0..3
.il_pass:
    cmp r11d, 4
    jge .comp_done
    lea rax, [rel gif_interlace_start]
    mov r8d, [rax + r11 * 4]    ; iy = start[pass]
.il_y:
    cmp r8d, [rbp - 168]
    jge .il_next_pass
    mov eax, [rbp - 160]
    add eax, r8d                ; cy
    cmp eax, [rbp - 60]
    jae .il_y_skip
    imul eax, [rbp - 56]
    lea r9, [r15 + rax * 4]
    xor r10d, r10d
.il_x:
    cmp r10d, [rbp - 164]
    jge .il_y_next
    movzx eax, byte [rbx]
    inc rbx
    cmp dword [rbp - 148], 0
    je .il_plot
    cmp eax, [rbp - 152]
    je .il_x_next
.il_plot:
    mov ecx, [rbp - 156]
    add ecx, r10d
    cmp ecx, [rbp - 56]
    jae .il_x_next
    mov edx, [r14 + rax * 4]
    mov [r9 + rcx * 4], edx
.il_x_next:
    inc r10d
    jmp .il_x
.il_y_skip:
    mov eax, [rbp - 164]
    add rbx, rax
.il_y_next:
    lea rax, [rel gif_interlace_step]
    add r8d, [rax + r11 * 4]
    jmp .il_y
.il_next_pass:
    inc r11d
    jmp .il_pass

.comp_done:
    ; Free temporary idx_buf
    mov rdi, [rbp - 192]
    mov rsi, [rbp - 200]
    call mem_free_pages
    mov qword [rbp - 192], 0

    ; Snapshot canvas into frame slot (up to GIF_MAX_FRAMES)
    mov eax, [rbp - 136]        ; frame_idx
    cmp eax, GIF_MAX_FRAMES
    jge .apply_disposal

    ; Record delay for this frame
    mov ecx, [rbp - 140]
    mov [rbp - 328 + rax * 4], ecx

    test eax, eax
    jnz .store_multi_frame

    ; Frame 0 -> copy into frame0_ptr
    mov rdi, [rbp - 112]
    mov rsi, [rbp - 96]
    mov rdx, [rbp - 72]
    call mem_copy
    inc dword [rbp - 136]
    jmp .apply_disposal

.store_multi_frame:
    ; Lazily allocate multi-frame buffer on frame 1
    cmp qword [rbp - 120], 0
    jne .copy_to_multi
    ; Compute max_multi_frames = clamp(32MB / frame_bytes, 2, 32)
    mov eax, (32 * 1024 * 1024)
    xor edx, edx
    div qword [rbp - 72]
    cmp rax, 2
    jb .apply_disposal          ; single huge frame -> skip multi-frame anim
    cmp rax, GIF_MAX_FRAMES
    jbe .mm_ok
    mov eax, GIF_MAX_FRAMES
.mm_ok:
    mov [rbp - 132], eax        ; max_multi_frames
    imul rax, [rbp - 72]
    add rax, 4095
    and rax, ~4095
    mov [rbp - 128], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .apply_disposal
    mov [rbp - 120], rax
    ; Copy frame 0 into multi[0]
    mov rdi, rax
    mov rsi, [rbp - 112]
    mov rdx, [rbp - 72]
    call mem_copy

.copy_to_multi:
    mov eax, [rbp - 136]
    cmp eax, [rbp - 132]
    jge .apply_disposal
    movsxd rdi, eax
    imul rdi, [rbp - 72]
    add rdi, [rbp - 120]
    mov rsi, [rbp - 96]
    mov rdx, [rbp - 72]
    call mem_copy
    inc dword [rbp - 136]

.apply_disposal:
    mov eax, [rbp - 144]
    cmp eax, 2
    je .disp_bg
    cmp eax, 3
    je .disp_prev
    jmp .reset_gce

.disp_bg:
    ; Clear rect (img_left, img_top, img_w, img_h) on canvas to transparent 0
    xor r8d, r8d
.db_y:
    cmp r8d, [rbp - 168]
    jge .reset_gce
    mov eax, [rbp - 160]
    add eax, r8d
    cmp eax, [rbp - 60]
    jae .db_yn
    imul eax, [rbp - 56]
    mov r9, [rbp - 96]
    lea r9, [r9 + rax * 4]
    xor r10d, r10d
.db_x:
    cmp r10d, [rbp - 164]
    jge .db_yn
    mov ecx, [rbp - 156]
    add ecx, r10d
    cmp ecx, [rbp - 56]
    jae .db_xn
    mov dword [r9 + rcx * 4], 0
.db_xn:
    inc r10d
    jmp .db_x
.db_yn:
    inc r8d
    jmp .db_y

.disp_prev:
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 104]
    mov rdx, [rbp - 72]
    call mem_copy

.reset_gce:
    mov dword [rbp - 140], 100
    mov dword [rbp - 144], 0
    mov dword [rbp - 148], 0
    mov dword [rbp - 152], 0
    jmp .block_loop

    ; ========================================================================
    ; Finalize GIF Decode
    ; ========================================================================
.finish_decode:
    cmp dword [rbp - 136], 0
    je .fail

    ; Populate img_asset_ptr with frame 0 immediately
    mov r8, [rbp - 48]
    mov rax, [rbp - 112]
    mov [r8 + IMG_PIXELS], rax
    mov rax, [rbp - 80]
    mov [r8 + IMG_ALLOC_SIZE], rax
    mov eax, [rbp - 56]
    mov [r8 + IMG_WIDTH], eax
    mov eax, [rbp - 60]
    mov [r8 + IMG_HEIGHT], eax
    mov dword [r8 + IMG_VALID], 1
    mov qword [rbp - 112], 0    ; ownership transferred to img_asset_ptr

    ; If multi-frame (>= 2) and img_slot_idx >= 0, register animation slot
    cmp dword [rbp - 136], 2
    jl .free_tmp_ok
    cmp qword [rbp - 120], 0
    je .free_tmp_ok
    cmp dword [rbp - 52], 0
    jl .free_multi_ok

    ; Find free animation slot
    lea rbx, [rel g_gif_anims]
    xor ecx, ecx
.find_slot:
    cmp ecx, GIF_MAX_ANIMS
    jae .free_multi_ok
    cmp dword [rbx + GANIM_ACTIVE], 0
    je .got_slot
    add rbx, GANIM_SIZE
    inc ecx
    jmp .find_slot

.got_slot:
    mov dword [rbx + GANIM_ACTIVE], 1
    mov eax, [rbp - 52]
    mov [rbx + GANIM_IMG_SLOT], eax
    mov eax, [rbp - 56]
    mov [rbx + GANIM_WIDTH], eax
    mov eax, [rbp - 60]
    mov [rbx + GANIM_HEIGHT], eax
    mov eax, [rbp - 136]
    mov [rbx + GANIM_FRAME_CNT], eax
    mov dword [rbx + GANIM_CUR_FRAME], 0
    mov qword [rbx + GANIM_LAST_MS], 0
    mov rax, [rbp - 120]
    mov [rbx + GANIM_FRAMES_PTR], rax
    mov rax, [rbp - 128]
    mov [rbx + GANIM_ALLOC_SIZE], rax
    mov rax, [rbp - 72]
    mov [rbx + GANIM_FRAME_BYTES], rax
    lea rdi, [rbx + GANIM_DELAYS]
    lea rsi, [rbp - 328]
    mov edx, 128
    call mem_copy
    mov qword [rbp - 120], 0    ; ownership transferred to g_gif_anims
    jmp .free_tmp_ok

.free_multi_ok:
    mov rdi, [rbp - 120]
    mov rsi, [rbp - 128]
    call mem_free_pages
    mov qword [rbp - 120], 0

.free_tmp_ok:
    mov rdi, [rbp - 88]
    mov esi, GIF_LZW_SCRATCH
    call mem_free_pages
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 80]
    call mem_free_pages
    mov rdi, [rbp - 104]
    mov rsi, [rbp - 80]
    call mem_free_pages
    xor eax, eax
    jmp .epilogue

.fail:
    mov rdi, [rbp - 192]
    mov rsi, [rbp - 200]
    call mem_free_pages
    mov rdi, [rbp - 120]
    mov rsi, [rbp - 128]
    call mem_free_pages
    mov rdi, [rbp - 112]
    mov rsi, [rbp - 80]
    call mem_free_pages
    mov rdi, [rbp - 104]
    mov rsi, [rbp - 80]
    call mem_free_pages
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 80]
    call mem_free_pages
    mov rdi, [rbp - 88]
    mov esi, GIF_LZW_SCRATCH
    call mem_free_pages
    mov rax, -1

.epilogue:
    add rsp, 344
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
