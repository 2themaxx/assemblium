; src/render/png.asm - Pure x86-64 Assembly PNG Decoder & Encoder (RFC 2083)
; Decoder supports: color_type 0 (gray), 2 (RGB), 3 (indexed PLTE+tRNS, 1/2/4/8-bit),
;                   4 (gray+alpha), 6 (RGBA); multi-IDAT; all 5 scanline unfilters.
; Encoder outputs: valid 24-bit RGB (color_type=2, bit_depth=8) Fixed-Huffman LZ77 PNG.

%include "abi.inc"

extern inflate_zlib, crc32_compute, adler32_compute
extern inflate_len_base, inflate_len_extra, inflate_dist_base, inflate_dist_extra
extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero, mem_set

section .rodata
png_sig:        db 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A
png_iend:       db 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82

section .bss
align 16
png_lit_code:   resw 256        ; Bit-reversed Fixed-Huffman literal codes (0..255)
png_len_tbl:    resd 259        ; Packed (total_bits << 16) | combined_code for len 3..258
png_enc_inited: resb 1

section .text

global png_decode, png_encode

; ============================================================================
; png_decode(rdi=png_data, rsi=png_len, rdx=out_pixels_ptr_ptr,
;            rcx=out_w_ptr, r8=out_h_ptr, r9=out_alloc_size_ptr) -> rax (0 ok, -1 err)
; ============================================================================
; Note: rbx, r12..r15 occupy [rbp - 8 .. rbp - 40].
; Local frame starts at [rbp - 48]:
;   [rbp - 48]   = png_data
;   [rbp - 56]   = png_len
;   [rbp - 64]   = out_pixels_ptr_ptr
;   [rbp - 72]   = out_w_ptr
;   [rbp - 80]   = out_h_ptr
;   [rbp - 88]   = out_alloc_size_ptr
;   [rbp - 96]   = idat_buf
;   [rbp - 104]  = idat_len
;   [rbp - 112]  = idat_cap
;   [rbp - 120]  = raw_buf
;   [rbp - 128]  = raw_cap
;   [rbp - 136]  = out_buf
;   [rbp - 144]  = out_alloc_size
;   [rbp - 152]  = inflated_len (qword)
;   [rbp - 156]  = width (u32)
;   [rbp - 160]  = height (u32)
;   [rbp - 164]  = bit_depth (u32)
;   [rbp - 168]  = color_type (u32)
;   [rbp - 172]  = has_ihdr (u32)
;   [rbp - 176]  = row_bytes (u32)
;   [rbp - 180]  = filter_bpp (u32)
;   [rbp - 184]  = raw_stride (u32 = 1 + row_bytes)
;   [rbp - 440]  = trns[256]    (256 bytes: rbp-440 .. rbp-185)
;   [rbp - 1208] = palette[768] (768 bytes: rbp-1208 .. rbp-441)
png_decode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 1208               ; rsp = rbp - 1248 (16-byte aligned)

    mov [rbp - 48], rdi
    mov [rbp - 56], rsi
    mov [rbp - 64], rdx
    mov [rbp - 72], rcx
    mov [rbp - 80], r8
    mov [rbp - 88], r9

    xor eax, eax
    mov [rbp - 96], rax         ; idat_buf = 0
    mov [rbp - 104], rax        ; idat_len = 0
    mov [rbp - 112], rax        ; idat_cap = 0
    mov [rbp - 120], rax        ; raw_buf = 0
    mov [rbp - 128], rax        ; raw_cap = 0
    mov [rbp - 136], rax        ; out_buf = 0
    mov [rbp - 144], rax        ; out_alloc_size = 0
    mov dword [rbp - 172], 0    ; has_ihdr = 0

    ; Validate input pointer & minimum length (8 sig + 25 IHDR)
    test rdi, rdi
    jz .fail
    cmp rsi, 33
    jb .fail

    ; Verify 8-byte PNG signature
    mov rax, [rdi]
    mov rcx, [rel png_sig]
    cmp rax, rcx
    jne .fail

    ; Initialize palette to 0 and tRNS alpha table to 0xFF
    lea rdi, [rbp - 1208]
    mov esi, 768
    call mem_zero
    lea rdi, [rbp - 440]
    mov esi, 0xFF
    mov edx, 256
    call mem_set

    ; Walk chunks starting at offset 8
    mov r12, 8                  ; pos = 8
    mov r13, [rbp - 48]         ; png_data
    mov r14, [rbp - 56]         ; png_len

.chunk_loop:
    lea rax, [r12 + 12]
    cmp rax, r14
    ja .chunks_done

    ; Chunk length (big-endian u32)
    mov eax, [r13 + r12]
    bswap eax
    mov r15d, eax               ; r15 = clen (zero-extended)

    ; Verify pos + 12 + clen <= png_len (64-bit safe)
    lea rcx, [r12 + 12]
    add rcx, r15
    cmp rcx, r14
    ja .fail

    ; Chunk type (4 ASCII bytes) and data pointer
    mov eax, [r13 + r12 + 4]
    lea rbx, [r13 + r12 + 8]    ; cdata

    cmp eax, "IHDR"
    je .handle_ihdr
    cmp eax, "PLTE"
    je .handle_plte
    cmp eax, "tRNS"
    je .handle_trns
    cmp eax, "IDAT"
    je .handle_idat
    cmp eax, "IEND"
    je .chunks_done
    jmp .next_chunk

.handle_ihdr:
    cmp r15, 13
    jb .fail
    mov eax, [rbx]
    bswap eax
    test eax, eax
    jz .fail
    cmp eax, 4096
    ja .fail
    mov [rbp - 156], eax        ; width

    mov eax, [rbx + 4]
    bswap eax
    test eax, eax
    jz .fail
    cmp eax, 4096
    ja .fail
    mov [rbp - 160], eax        ; height

    movzx eax, byte [rbx + 8]   ; bit_depth
    mov [rbp - 164], eax
    movzx ecx, byte [rbx + 9]   ; color_type
    mov [rbp - 168], ecx

    ; Require compression=0, filter=0, interlace=0
    cmp byte [rbx + 10], 0
    jne .fail
    cmp byte [rbx + 11], 0
    jne .fail
    cmp byte [rbx + 12], 0
    jne .fail

    ; Validate (color_type, bit_depth) and compute channels in edx
    cmp ecx, 0                  ; grayscale
    je .ct_gray
    cmp ecx, 2                  ; RGB
    je .ct_rgb
    cmp ecx, 3                  ; indexed PLTE
    je .ct_idx
    cmp ecx, 4                  ; gray + alpha
    je .ct_ga
    cmp ecx, 6                  ; RGBA
    je .ct_rgba
    jmp .fail

.ct_gray:
    cmp eax, 8
    je .ct_g_ok
    cmp eax, 4
    je .ct_g_ok
    cmp eax, 2
    je .ct_g_ok
    cmp eax, 1
    jne .fail
.ct_g_ok:
    mov edx, 1
    jmp .ihdr_calc

.ct_idx:
    cmp eax, 8
    je .ct_i_ok
    cmp eax, 4
    je .ct_i_ok
    cmp eax, 2
    je .ct_i_ok
    cmp eax, 1
    jne .fail
.ct_i_ok:
    mov edx, 1
    jmp .ihdr_calc

.ct_rgb:
    cmp eax, 8
    jne .fail
    mov edx, 3
    jmp .ihdr_calc

.ct_ga:
    cmp eax, 8
    jne .fail
    mov edx, 2
    jmp .ihdr_calc

.ct_rgba:
    cmp eax, 8
    jne .fail
    mov edx, 4

.ihdr_calc:
    imul edx, eax               ; bits_per_pixel = channels * bit_depth
    lea ecx, [edx + 7]
    shr ecx, 3
    mov [rbp - 180], ecx        ; filter_bpp = (bits_per_pixel + 7) >> 3
    mov eax, [rbp - 156]        ; width
    imul rax, rdx
    add rax, 7
    shr rax, 3
    mov [rbp - 176], eax        ; row_bytes
    inc eax
    mov [rbp - 184], eax        ; raw_stride = 1 + row_bytes
    mov dword [rbp - 172], 1    ; has_ihdr = 1
    jmp .next_chunk

.handle_plte:
    mov rdx, r15
    cmp rdx, 768
    jbe .plte_copy
    mov rdx, 768
.plte_copy:
    lea rdi, [rbp - 1208]
    mov rsi, rbx
    call mem_copy
    jmp .next_chunk

.handle_trns:
    cmp dword [rbp - 168], 3
    jne .next_chunk
    mov rdx, r15
    cmp rdx, 256
    jbe .trns_copy
    mov rdx, 256
.trns_copy:
    lea rdi, [rbp - 440]
    mov rsi, rbx
    call mem_copy
    jmp .next_chunk

.handle_idat:
    test r15, r15
    jz .next_chunk
    cmp qword [rbp - 96], 0
    jne .idat_append
    ; Allocate idat buffer of size png_len (upper bound on all IDAT chunks)
    mov rdi, r14
    add rdi, 4095
    and rdi, ~4095
    mov [rbp - 112], rdi
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 96], rax
.idat_append:
    mov rax, [rbp - 104]        ; idat_len
    lea rcx, [rax + r15]
    cmp rcx, [rbp - 112]
    ja .fail
    mov rdi, [rbp - 96]
    add rdi, rax
    mov rsi, rbx
    mov rdx, r15
    call mem_copy
    add [rbp - 104], r15

.next_chunk:
    lea r12, [r12 + r15 + 12]
    jmp .chunk_loop

.chunks_done:
    cmp dword [rbp - 172], 1
    jne .fail
    cmp qword [rbp - 104], 0
    je .fail

    ; Allocate raw scanline buffer: height * raw_stride
    mov eax, [rbp - 160]        ; height
    mov ecx, [rbp - 184]        ; raw_stride
    imul rax, rcx
    mov r12, rax                ; r12 = raw_size
    add rax, 4095
    and rax, ~4095
    mov [rbp - 128], rax        ; raw_cap
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 120], rax        ; raw_buf

    ; Decompress zlib stream
    mov rdi, [rbp - 96]         ; idat_buf
    mov rsi, [rbp - 104]        ; idat_len
    mov rdx, [rbp - 120]        ; raw_buf
    mov rcx, [rbp - 128]        ; raw_cap
    lea r8, [rbp - 152]         ; &inflated_len
    call inflate_zlib
    mov rbx, rax

    ; Free idat_buf immediately
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 112]
    call mem_free_pages
    mov qword [rbp - 96], 0

    test rbx, rbx
    jnz .fail
    cmp [rbp - 152], r12
    jb .fail

    ; ------------------------------------------------------------------------
    ; Unfilter all scanlines in-place (0=None, 1=Sub, 2=Up, 3=Avg, 4=Paeth)
    ; ------------------------------------------------------------------------
    xor r12d, r12d              ; y = 0
    mov r13, [rbp - 120]        ; cur_row_start
    xor r14, r14                ; prev_cur (0 on y==0)
    mov r15d, [rbp - 176]       ; row_bytes

.unfilt_y:
    cmp r12d, [rbp - 160]
    jge .unfilt_done

    movzx eax, byte [r13]       ; filter_type
    lea rbx, [r13 + 1]          ; cur = r13 + 1

    cmp eax, 0
    je .unfilt_next_y
    cmp eax, 1
    je .uf_sub
    cmp eax, 2
    je .uf_up
    cmp eax, 3
    je .uf_avg
    cmp eax, 4
    je .uf_paeth
    jmp .fail

.uf_sub:
    mov ecx, [rbp - 180]        ; filter_bpp
    mov rdx, rcx
.uf_sub_loop:
    cmp rdx, r15
    jae .unfilt_next_y
    mov r8, rdx
    sub r8, rcx
    mov al, [rbx + r8]
    add [rbx + rdx], al
    inc rdx
    jmp .uf_sub_loop

.uf_up:
    test r14, r14
    jz .unfilt_next_y
    xor rdx, rdx
.uf_up_loop:
    cmp rdx, r15
    jae .unfilt_next_y
    mov al, [r14 + rdx]
    add [rbx + rdx], al
    inc rdx
    jmp .uf_up_loop

.uf_avg:
    mov ecx, [rbp - 180]
    xor rdx, rdx
.uf_avg_loop:
    cmp rdx, r15
    jae .unfilt_next_y
    xor r8d, r8d
    cmp rdx, rcx
    jb .avg_no_a
    mov r9, rdx
    sub r9, rcx
    movzx r8d, byte [rbx + r9]
.avg_no_a:
    xor r9d, r9d
    test r14, r14
    jz .avg_no_b
    movzx r9d, byte [r14 + rdx]
.avg_no_b:
    add r8d, r9d
    shr r8d, 1
    add [rbx + rdx], r8b
    inc rdx
    jmp .uf_avg_loop

.uf_paeth:
    mov ecx, [rbp - 180]
    xor rdx, rdx
.uf_paeth_loop:
    cmp rdx, r15
    jae .unfilt_next_y
    xor r8d, r8d                ; a
    xor r9d, r9d                ; b
    xor r10d, r10d              ; c
    cmp rdx, rcx
    jb .pa_no_a
    mov rsi, rdx
    sub rsi, rcx
    movzx r8d, byte [rbx + rsi]
    test r14, r14
    jz .pa_no_bc
    movzx r10d, byte [r14 + rsi]
.pa_no_a:
    test r14, r14
    jz .pa_no_bc
    movzx r9d, byte [r14 + rdx]
.pa_no_bc:
    ; pa = |b - c|, pb = |a - c|, pc = |a + b - 2*c|
    mov eax, r9d
    sub eax, r10d
    jns .pa_pos
    neg eax
.pa_pos:
    mov esi, r8d
    sub esi, r10d
    jns .pb_pos
    neg esi
.pb_pos:
    lea edi, [r8d + r9d]
    sub edi, r10d
    sub edi, r10d
    jns .pc_pos
    neg edi
.pc_pos:
    cmp eax, esi
    jg .chk_pb
    cmp eax, edi
    jg .use_c
    mov r11d, r8d
    jmp .pa_add
.chk_pb:
    cmp esi, edi
    jg .use_c
    mov r11d, r9d
    jmp .pa_add
.use_c:
    mov r11d, r10d
.pa_add:
    add [rbx + rdx], r11b
    inc rdx
    jmp .uf_paeth_loop

.unfilt_next_y:
    mov r14, rbx
    mov eax, [rbp - 184]
    add r13, rax
    inc r12d
    jmp .unfilt_y

.unfilt_done:
    ; ------------------------------------------------------------------------
    ; Allocate BGRA output buffer and convert scanlines
    ; ------------------------------------------------------------------------
    mov eax, [rbp - 156]        ; width
    mov ecx, [rbp - 160]        ; height
    imul rax, rcx
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rbp - 144], rax        ; out_alloc_size
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 136], rax        ; out_buf

    mov r12, [rbp - 136]        ; dst pixel ptr (BGRA)
    mov r13, [rbp - 120]        ; src scanline ptr
    xor r14d, r14d              ; y = 0
    mov r15d, [rbp - 156]       ; width

.conv_y:
    cmp r14d, [rbp - 160]
    jge .conv_done
    lea rsi, [r13 + 1]
    mov eax, [rbp - 168]        ; color_type

    cmp eax, 6
    je .conv_rgba
    cmp eax, 2
    je .conv_rgb
    cmp eax, 3
    je .conv_indexed
    cmp eax, 4
    je .conv_ga
    jmp .conv_gray

.conv_rgba:
    xor ecx, ecx
.crgba_x:
    cmp ecx, r15d
    jge .conv_next_y
    movzx eax, byte [rsi + 3]   ; A
    shl eax, 8
    mov al, [rsi]               ; R
    shl eax, 8
    mov al, [rsi + 1]           ; G
    shl eax, 8
    mov al, [rsi + 2]           ; B
    mov [r12], eax
    add rsi, 4
    add r12, 4
    inc ecx
    jmp .crgba_x

.conv_rgb:
    xor ecx, ecx
.crgb_x:
    cmp ecx, r15d
    jge .conv_next_y
    mov eax, 0xFF
    shl eax, 8
    mov al, [rsi]               ; R
    shl eax, 8
    mov al, [rsi + 1]           ; G
    shl eax, 8
    mov al, [rsi + 2]           ; B
    mov [r12], eax
    add rsi, 3
    add r12, 4
    inc ecx
    jmp .crgb_x

.conv_ga:
    xor ecx, ecx
.cga_x:
    cmp ecx, r15d
    jge .conv_next_y
    movzx edx, byte [rsi]       ; gray
    movzx eax, byte [rsi + 1]   ; alpha
    shl eax, 24
    mov r8d, edx
    shl r8d, 16
    or eax, r8d
    mov r8d, edx
    shl r8d, 8
    or eax, r8d
    or eax, edx
    mov [r12], eax
    add rsi, 2
    add r12, 4
    inc ecx
    jmp .cga_x

.conv_indexed:
    lea r8, [rbp - 1208]        ; palette[768]
    lea r9, [rbp - 440]         ; trns[256]
    mov r10d, [rbp - 164]       ; bit_depth
    xor ecx, ecx
.cidx_x:
    cmp ecx, r15d
    jge .conv_next_y
    cmp r10d, 8
    jne .cidx_sub
    movzx edx, byte [rsi + rcx]
    jmp .cidx_emit
.cidx_sub:
    mov eax, ecx
    imul eax, r10d
    mov edx, eax
    shr edx, 3
    movzx edi, byte [rsi + rdx]
    and eax, 7
    mov r11d, 8
    sub r11d, r10d
    sub r11d, eax
    push rcx
    mov ecx, r11d
    shr edi, cl
    mov ecx, r10d
    mov eax, 1
    shl eax, cl
    dec eax
    and edi, eax
    pop rcx
    mov edx, edi
.cidx_emit:
    lea r11d, [edx + edx * 2]   ; idx * 3
    movzx eax, byte [r9 + rdx]  ; A
    shl eax, 8
    mov al, [r8 + r11]          ; R
    shl eax, 8
    mov al, [r8 + r11 + 1]      ; G
    shl eax, 8
    mov al, [r8 + r11 + 2]      ; B
    mov [r12], eax
    add r12, 4
    inc ecx
    jmp .cidx_x

.conv_gray:
    mov r10d, [rbp - 164]       ; bit_depth
    xor ecx, ecx
.cgray_x:
    cmp ecx, r15d
    jge .conv_next_y
    cmp r10d, 8
    jne .cgray_sub
    movzx edx, byte [rsi + rcx]
    jmp .cgray_emit
.cgray_sub:
    mov eax, ecx
    imul eax, r10d
    mov edx, eax
    shr edx, 3
    movzx edi, byte [rsi + rdx]
    and eax, 7
    mov r11d, 8
    sub r11d, r10d
    sub r11d, eax
    push rcx
    mov ecx, r11d
    shr edi, cl
    mov ecx, r10d
    mov eax, 1
    shl eax, cl
    dec eax
    and edi, eax
    mov r8d, eax
    mov eax, 255
    xor edx, edx
    div r8d
    imul edi, eax
    pop rcx
    mov edx, edi
.cgray_emit:
    mov eax, 0xFF000000
    mov r8d, edx
    shl r8d, 16
    or eax, r8d
    mov r8d, edx
    shl r8d, 8
    or eax, r8d
    or eax, edx
    mov [r12], eax
    add r12, 4
    inc ecx
    jmp .cgray_x

.conv_next_y:
    mov eax, [rbp - 184]
    add r13, rax
    inc r14d
    jmp .conv_y

.conv_done:
    mov rdi, [rbp - 120]
    mov rsi, [rbp - 128]
    call mem_free_pages
    mov qword [rbp - 120], 0

    mov rdi, [rbp - 64]
    test rdi, rdi
    jz .o_w
    mov rax, [rbp - 136]
    mov [rdi], rax
.o_w:
    mov rdi, [rbp - 72]
    test rdi, rdi
    jz .o_h
    mov eax, [rbp - 156]
    mov [rdi], eax
.o_h:
    mov rdi, [rbp - 80]
    test rdi, rdi
    jz .o_sz
    mov eax, [rbp - 160]
    mov [rdi], eax
.o_sz:
    mov rdi, [rbp - 88]
    test rdi, rdi
    jz .ok
    mov rax, [rbp - 144]
    mov [rdi], rax
.ok:
    xor eax, eax
    jmp .cleanup_ret

.fail:
    mov rdi, [rbp - 96]
    test rdi, rdi
    jz .f_raw
    mov rsi, [rbp - 112]
    call mem_free_pages
.f_raw:
    mov rdi, [rbp - 120]
    test rdi, rdi
    jz .f_out
    mov rsi, [rbp - 128]
    call mem_free_pages
.f_out:
    mov rdi, [rbp - 136]
    test rdi, rdi
    jz .f_ret
    mov rsi, [rbp - 144]
    call mem_free_pages
.f_ret:
    mov rax, -1

.cleanup_ret:
    add rsp, 1208
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; _png_bitrev(eax=val, ecx=nbits) -> eax = bottom nbits reversed
; Clobbers only eax, ecx, edx.
; ----------------------------------------------------------------------------
_png_bitrev:
    xor edx, edx
.lp:
    shl edx, 1
    shr eax, 1
    adc edx, 0
    dec ecx
    jnz .lp
    mov eax, edx
    ret

; ----------------------------------------------------------------------------
; _png_enc_init_tables() - Lazily builds Fixed-Huffman literal & length tables
; in .bss (zero ELF disk footprint).
; ----------------------------------------------------------------------------
_png_enc_init_tables:
    push rbx
    push r12
    push r13
    push r14
    push r15

    ; 1. Build png_lit_code[0..255]
    lea r8, [rel png_lit_code]
    xor ebx, ebx
.lit_lp:
    cmp ebx, 144
    jae .lit9
    lea eax, [ebx + 0x30]
    mov ecx, 8
    jmp .lit_rev
.lit9:
    lea eax, [ebx + 0x100]      ; 0x190 + (i - 144)
    mov ecx, 9
.lit_rev:
    call _png_bitrev
    mov [r8 + rbx*2], ax
    inc ebx
    cmp ebx, 256
    jb .lit_lp

    ; 2. Build png_len_tbl[3..258]: (total_bits << 16) | (huff_rev | (ev << huff_nbits))
    lea r8, [rel png_len_tbl]
    lea r9, [rel inflate_len_base]
    lea r10, [rel inflate_len_extra]
    xor ebx, ebx                ; sym_idx = 0..28 (symbols 257..285)
.sym_lp:
    cmp ebx, 23
    jae .sym8
    lea eax, [ebx + 1]          ; sym - 256 = 1..23
    mov ecx, 7
    mov r12d, 7                 ; huff_nbits = 7
    jmp .sym_rev
.sym8:
    lea eax, [ebx + 0xC0 - 23]  ; 0xC0..0xC5 for syms 280..285
    mov ecx, 8
    mov r12d, 8                 ; huff_nbits = 8
.sym_rev:
    call _png_bitrev
    mov r13d, eax               ; r13d = huff_rev

    movzx r14d, word [r9 + rbx*2]   ; base
    movzx r15d, byte [r10 + rbx]    ; ebits (0..5)
    mov ecx, r15d
    mov edi, 1
    shl edi, cl                 ; count = 1 << ebits
    xor esi, esi                ; ev = 0..count-1
.ev_lp:
    mov eax, esi
    mov ecx, r12d
    shl eax, cl
    or eax, r13d                ; combined = huff_rev | (ev << huff_nbits)
    lea edx, [r12d + r15d]      ; total_bits = huff_nbits + ebits
    shl edx, 16
    or eax, edx
    lea ecx, [r14d + esi]       ; L = base + ev
    mov [r8 + rcx*4], eax
    inc esi
    cmp esi, edi
    jb .ev_lp

    inc ebx
    cmp ebx, 29
    jb .sym_lp

    mov byte [rel png_enc_inited], 1
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; png_encode(rdi=pixels_bgra, rsi=width, rdx=height, rcx=stride_bytes,
;            r8=out_buf_ptr_ptr, r9=out_len_ptr, [rsp+8]=out_alloc_size_ptr) -> rax
; Encodes 32-bit BGRA framebuffer to compact valid 24-bit RGB (color_type=2) PNG
; using fast BGRA->RGB packing and Fixed-Huffman LZ77/RLE DEFLATE (BFINAL=1, BTYPE=01).
; ============================================================================
png_encode:
    mov rax, [rsp + 8]          ; 7th arg: out_alloc_size_ptr
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 136                ; rsp = rbp - 176 (16-byte aligned)

    ; Locals:
    ; [rbp - 48]  = pixels_bgra
    ; [rbp - 56]  = width (u32)
    ; [rbp - 60]  = height (u32)
    ; [rbp - 64]  = stride_bytes (u32)
    ; [rbp - 72]  = out_buf_ptr_ptr
    ; [rbp - 80]  = out_len_ptr
    ; [rbp - 88]  = out_alloc_size_ptr
    ; [rbp - 96]  = raw_buf
    ; [rbp - 104] = raw_len
    ; [rbp - 112] = raw_cap
    ; [rbp - 120] = out_buf
    ; [rbp - 128] = out_alloc_size
    ; [rbp - 136] = adler32 (u32)
    ; [rbp - 140] = row_stride (u32 = width * 3 + 1)
    ; [rbp - 144] = row_dist_packed (u32: (dist_bits << 24) | dist_code)
    ; [rbp - 148] = cur_dist_packed (u32: scratch)
    ; [rbp - 160] = idat_hdr_ptr (qword)
    mov [rbp - 48], rdi
    mov [rbp - 56], esi
    mov [rbp - 60], edx
    mov [rbp - 64], ecx
    mov [rbp - 72], r8
    mov [rbp - 80], r9
    mov [rbp - 88], rax

    xor eax, eax
    mov [rbp - 96], rax
    mov [rbp - 120], rax

    test rdi, rdi
    jz .enc_fail
    test esi, esi
    jle .enc_fail
    cmp esi, 4096
    ja .enc_fail
    test edx, edx
    jle .enc_fail
    cmp edx, 4096
    ja .enc_fail

    ; Lazy-init Fixed-Huffman tables
    cmp byte [rel png_enc_inited], 0
    jne .tables_ok
    call _png_enc_init_tables
.tables_ok:

    ; row_stride = width * 3 + 1; raw_len = height * row_stride
    mov eax, [rbp - 56]
    lea eax, [eax + eax * 2 + 1]
    mov [rbp - 140], eax
    mov ecx, [rbp - 60]
    imul rax, rcx
    mov [rbp - 104], rax
    add rax, 4095
    and rax, ~4095
    mov [rbp - 112], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .enc_fail
    mov [rbp - 96], rax

    ; Fast 4-pixel-at-a-time BGRA -> RGB scanline packing (filter 0x00 + R,G,B)
    mov r12, rax                ; dst raw scanline ptr
    mov r13, [rbp - 48]         ; src BGRA row ptr
    xor r14d, r14d              ; y = 0
    mov r15d, [rbp - 56]        ; width
.build_y:
    cmp r14d, [rbp - 60]
    jge .build_done
    mov byte [r12], 0           ; filter byte = None
    inc r12
    mov rsi, r13
    mov ecx, r15d
    shr ecx, 2                  ; width / 4
    jz .build_x_tail
.build_x4:
    mov eax, [rsi]              ; pixel 0: BGRA
    bswap eax
    shr eax, 8                  ; 0x00B0G0R0
    mov edx, [rsi + 4]          ; pixel 1
    bswap edx
    shr edx, 8                  ; 0x00B1G1R1
    mov r8d, [rsi + 8]          ; pixel 2
    bswap r8d
    shr r8d, 8                  ; 0x00B2G2R2
    mov r9d, [rsi + 12]         ; pixel 3
    bswap r9d
    shr r9d, 8                  ; 0x00B3G3R3
    shl rdx, 24
    or rax, rdx                 ; [R0,G0,B0,R1,G1,B1,0,0]
    mov r10, r8
    shl r10, 48
    or rax, r10                 ; [R0,G0,B0,R1,G1,B1,R2,G2]
    mov [r12], rax
    shr r8d, 16                 ; B2
    shl r9d, 8                  ; [0,R3,G3,B3]
    or r8d, r9d                 ; [B2,R3,G3,B3]
    mov [r12 + 8], r8d
    add rsi, 16
    add r12, 12
    dec ecx
    jnz .build_x4
.build_x_tail:
    mov ecx, r15d
    and ecx, 3
    jz .build_next_y
.build_x1:
    mov eax, [rsi]
    bswap eax
    shr eax, 8
    mov [r12], ax               ; R, G
    shr eax, 16
    mov [r12 + 2], al           ; B
    add rsi, 4
    add r12, 3
    dec ecx
    jnz .build_x1
.build_next_y:
    mov eax, [rbp - 64]
    add r13, rax
    inc r14d
    jmp .build_y
.build_done:

    ; Fast Adler-32 over raw scanline buffer
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 104]
    call adler32_compute
    mov [rbp - 136], eax

    ; Precompute Fixed-Huffman distance encoding for dist = row_stride
    mov r10d, [rbp - 140]       ; row_stride (4..12289 <= 32768)
    lea r8, [rel inflate_dist_base]
    xor ecx, ecx                ; d = 0..29
.find_dist:
    cmp ecx, 29
    je .found_dist
    movzx eax, word [r8 + rcx*2 + 2]
    cmp eax, r10d
    ja .found_dist
    inc ecx
    jmp .find_dist
.found_dist:
    movzx r9d, word [r8 + rcx*2]
    sub r10d, r9d               ; r10d = extra_val
    lea r8, [rel inflate_dist_extra]
    movzx r11d, byte [r8 + rcx] ; r11d = extra_nbits
    mov eax, ecx
    mov ecx, 5
    call _png_bitrev            ; eax = bitrev5(d)
    shl r10d, 5
    or eax, r10d                ; dist_code
    add r11d, 5                 ; dist_bits (5..18)
    shl r11d, 24
    or eax, r11d
    mov [rbp - 144], eax        ; row_dist_packed = (dist_bits << 24) | dist_code

    ; Allocate output buffer (worst-case Fixed Huffman: raw_len * 9/8 + 256, demand-paged)
    mov rax, [rbp - 104]
    mov rcx, rax
    shr rcx, 3
    lea rax, [rax + rcx + 256]
    add rax, 4095
    and rax, ~4095
    mov [rbp - 128], rax
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .enc_fail
    mov [rbp - 120], rax
    mov rbx, rax

    ; 1. PNG signature
    mov rax, [rel png_sig]
    mov [rbx], rax
    add rbx, 8

    ; 2. IHDR chunk
    mov eax, 13
    bswap eax
    mov [rbx], eax
    mov dword [rbx + 4], "IHDR"
    mov eax, [rbp - 56]
    bswap eax
    mov [rbx + 8], eax
    mov eax, [rbp - 60]
    bswap eax
    mov [rbx + 12], eax
    mov byte [rbx + 16], 8
    mov byte [rbx + 17], 2
    mov byte [rbx + 18], 0
    mov byte [rbx + 19], 0
    mov byte [rbx + 20], 0
    lea rdi, [rbx + 4]
    mov esi, 17
    call crc32_compute
    bswap eax
    mov [rbx + 21], eax
    add rbx, 25

    ; 3. IDAT chunk header (length patched after DEFLATE completes)
    mov [rbp - 160], rbx        ; save idat_hdr_ptr
    mov dword [rbx + 4], "IDAT"
    add rbx, 8

    ; Zlib header (0x78 0x01)
    mov byte [rbx], 0x78
    mov byte [rbx + 1], 0x01
    add rbx, 2

    ; Fixed-Huffman LZ77/RLE DEFLATE encoder (BFINAL=1, BTYPE=01 -> 3 bits: 0b011)
    ; Hot registers:
    ;   rbx  = dst ptr
    ;   r11  = raw_buf start
    ;   r12  = cur ptr
    ;   r13  = raw_end ptr
    ;   r14  = 64-bit LSB-first bit accumulator
    ;   r15d = bit count (0..31 between symbols)
    ;   r8   = &png_lit_code
    ;   r9   = &png_len_tbl
    ;   r10  = row_stride (zero-extended)
    mov r11, [rbp - 96]
    mov r12, r11
    mov r13, r11
    add r13, [rbp - 104]
    mov r14d, 3                 ; BFINAL=1, BTYPE=01
    mov r15d, 3
    lea r8, [rel png_lit_code]
    lea r9, [rel png_len_tbl]
    mov r10d, [rbp - 140]

.deflate_loop:
    mov rdi, r13
    sub rdi, r12                ; rdi = rem = raw_end - cur
    jz .deflate_eob
    cmp rdi, 4
    jb .emit_lit

    ; pos = cur - raw_buf
    mov rax, r12
    sub rax, r11

    ; Strategy 1: Previous-row match (dist = row_stride, len >= 4)
    cmp rax, r10
    jb .try_dist3
    mov rsi, r12
    sub rsi, r10
    mov edx, [r12]
    cmp edx, [rsi]
    jne .try_dist3
    mov edx, [rbp - 144]        ; row_dist_packed
    mov [rbp - 148], edx
    mov ecx, 4
    jmp .match_scan

.try_dist3:
    ; Strategy 2: Horizontal RGB pixel RLE (dist = 3, len >= 3)
    cmp rax, 3
    jb .try_dist1
    lea rsi, [r12 - 3]
    mov edx, [r12]
    xor edx, [rsi]
    test edx, 0x00FFFFFF
    jnz .try_dist1
    mov dword [rbp - 148], (5 << 24) | 8    ; bitrev5(2)=8, 5 bits
    mov ecx, 3
    jmp .match_scan

.try_dist1:
    ; Strategy 3: Byte RLE (dist = 1, len >= 4)
    test rax, rax
    jz .emit_lit
    lea rsi, [r12 - 1]
    mov edx, [r12]
    cmp edx, [rsi]
    jne .emit_lit
    mov dword [rbp - 148], (5 << 24) | 0    ; bitrev5(0)=0, 5 bits
    mov ecx, 4

.match_scan:
    cmp rdi, 258
    jbe .ms_cap_ok
    mov edi, 258
.ms_cap_ok:
.ms_cmp8:
    lea rax, [rcx + 8]
    cmp rax, rdi
    ja .ms_cmp1
    mov rax, [r12 + rcx]
    xor rax, [rsi + rcx]
    jnz .ms_diff8
    add ecx, 8
    jmp .ms_cmp8
.ms_diff8:
    bsf rax, rax
    shr eax, 3
    add ecx, eax
    jmp .ms_emit
.ms_cmp1:
    cmp ecx, edi
    jae .ms_emit
    mov al, [r12 + rcx]
    cmp al, [rsi + rcx]
    jne .ms_emit
    inc ecx
    jmp .ms_cmp1
.ms_emit:
    add r12, rcx                ; advance cur by match_len
    mov eax, [r9 + rcx*4]       ; len_tbl[len]
    mov edx, eax
    and eax, 0xFFFF             ; len_code (zero-extended)
    shr edx, 16                 ; len_nbits (7..13)
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, edx
    ; Emit distance code + extra bits
    mov eax, [rbp - 148]
    mov edx, eax
    and eax, 0x00FFFFFF         ; dist_code (zero-extended)
    shr edx, 24                 ; dist_bits (5..18)
    mov ecx, r15d
    shl rax, cl
    or r14, rax
    add r15d, edx
    jmp .flush_bits

.emit_lit:
    movzx eax, byte [r12]
    inc r12
    movzx edx, word [r8 + rax*2]
    cmp eax, 144
    setae al
    movzx eax, al
    add eax, 8                  ; 8 bits (0..143) or 9 bits (144..255)
    mov ecx, r15d
    shl rdx, cl
    or r14, rdx
    add r15d, eax

.flush_bits:
    cmp r15d, 32
    jb .deflate_loop
    mov [rbx], r14d
    add rbx, 4
    shr r14, 32
    sub r15d, 32
    jmp .deflate_loop

.deflate_eob:
    ; Emit EOB symbol 256 (7 zero bits) and flush remaining bytes
    add r15d, 7
.flush_final:
    test r15d, r15d
    jle .deflate_done
    mov [rbx], r14b
    inc rbx
    shr r14, 8
    sub r15d, 8
    jmp .flush_final
.deflate_done:

    ; Adler-32 trailer (BE)
    mov eax, [rbp - 136]
    bswap eax
    mov [rbx], eax
    add rbx, 4

    ; Patch IDAT chunk length and compute IDAT CRC-32 (BE)
    mov r13, [rbp - 160]        ; idat_hdr_ptr
    lea rax, [r13 + 8]          ; idat_data_start
    mov r12, rbx
    sub r12, rax                ; r12 = idat_data_len
    mov eax, r12d
    bswap eax
    mov [r13], eax              ; patch IDAT length (BE)

    lea rdi, [r13 + 4]          ; start of "IDAT"
    lea rsi, [r12 + 4]          ; 4 + idat_data_len
    call crc32_compute
    bswap eax
    mov [rbx], eax
    add rbx, 4

    ; 4. IEND chunk
    mov rdi, rbx
    lea rsi, [rel png_iend]
    mov edx, 12
    call mem_copy
    add rbx, 12

    ; Free raw_buf
    mov rdi, [rbp - 96]
    mov rsi, [rbp - 112]
    call mem_free_pages
    mov qword [rbp - 96], 0

    sub rbx, [rbp - 120]

    mov rdi, [rbp - 72]
    test rdi, rdi
    jz .eo_len
    mov rax, [rbp - 120]
    mov [rdi], rax
.eo_len:
    mov rdi, [rbp - 80]
    test rdi, rdi
    jz .eo_sz
    mov [rdi], rbx
.eo_sz:
    mov rdi, [rbp - 88]
    test rdi, rdi
    jz .enc_ok
    mov rax, [rbp - 128]
    mov [rdi], rax
.enc_ok:
    xor eax, eax
    jmp .enc_ret

.enc_fail:
    mov rdi, [rbp - 96]
    test rdi, rdi
    jz .ef_out
    mov rsi, [rbp - 112]
    call mem_free_pages
.ef_out:
    mov rdi, [rbp - 120]
    test rdi, rdi
    jz .ef_ret
    mov rsi, [rbp - 128]
    call mem_free_pages
.ef_ret:
    mov rax, -1

.enc_ret:
    add rsp, 136
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
