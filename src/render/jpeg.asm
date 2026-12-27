; src/render/jpeg.asm - Pure x86-64 Assembly Baseline JPEG (SOF0) Decoder
; Supports: JFIF/EXIF/SOF0, 8-bit & 16-bit DQT, canonical DC/AC DHT,
;           4:4:4 (1x1), 4:2:2 (2x1), 4:4:0 (1x2), 4:2:0 (2x2), and grayscale,
;           DRI restart markers (RST0..RST7), 0xFF00 byte unstuffing,
;           exact integer 2D 8x8 LLM IDCT, and YCbCr -> 32-bit BGRA output.
; Zero C, zero libc, zero external libraries.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages

; ============================================================================
; JpegState Layout (allocated as 8192-byte zeroed page via mem_alloc_pages)
; ============================================================================
%define JS_SIZE                 8192

%define JS_DQT                  0       ; 4 * 64 * u16 = 512 bytes (0..511)
%define JS_DQT_VALID            512     ; 4 bytes (512..515)
%define JS_SRC_PTR              520     ; qword
%define JS_SRC_LEN              528     ; qword
%define JS_SRC_POS              536     ; qword
%define JS_BIT_BUF              544     ; qword (MSB-aligned)
%define JS_BIT_CNT              552     ; dword (0..64)
%define JS_HIT_MARKER           556     ; dword (0 or 1)
%define JS_WIDTH                560     ; dword
%define JS_HEIGHT               564     ; dword
%define JS_NCOMP                568     ; dword (1 or 3)
%define JS_MAX_H                572     ; dword (1 or 2)
%define JS_MAX_V                576     ; dword (1 or 2)
%define JS_DRI                  580     ; dword (restart interval)
%define JS_HAS_SOF              584     ; dword
%define JS_MCU_W                588     ; dword (8 or 16)
%define JS_MCU_H                592     ; dword (8 or 16)
%define JS_MCU_COLS             596     ; dword
%define JS_MCU_ROWS             600     ; dword

; Component array: 4 entries x 16 bytes = 64 bytes (608..671)
%define JS_COMP                 608
%define COMP_SIZE               16
%define COMP_ID                 0       ; byte
%define COMP_H_SAMP             1       ; byte
%define COMP_V_SAMP             2       ; byte
%define COMP_QT_ID              3       ; byte
%define COMP_DC_TBL             4       ; byte
%define COMP_AC_TBL             5       ; byte
%define COMP_H_SHIFT            6       ; byte (0 or 1)
%define COMP_V_SHIFT            7       ; byte (0 or 1)
%define COMP_DC_PRED            8       ; dword (int32)
%define COMP_STRIDE             12      ; dword (h_samp * 8)

; Scan component order: 4 dwords (672..687)
%define JS_SCAN_ORDER           672

; 8x8 DCT block (64 x int32 = 256 bytes: 688..943)
%define JS_BLOCK                688

; 1D IDCT intermediate buffer (64 x int32 = 256 bytes: 944..1199)
%define JS_IDCT_TMP             944

; Per-MCU decoded component planes: 3 x 256 bytes = 768 bytes (1200..1967)
%define JS_MCU_PLANES           1200

; 8 Huffman tables x 512 bytes = 4096 bytes (2048..6143)
; Indices 0..3 = DC tables, indices 4..7 = AC tables
%define JS_HUFF                 2048
%define HT_SIZE                 512
%define HT_MINCODE              0       ; 17 dwords (68 bytes)
%define HT_MAXCODE              68      ; 17 dwords (68 bytes, signed; -1 if empty)
%define HT_VALPTR               136     ; 17 dwords (68 bytes)
%define HT_VALID                204     ; dword
%define HT_HUFFVAL              208     ; 256 bytes

section .rodata
align 16
; Standard JPEG zigzag-to-natural index mapping (64 bytes)
jpeg_zigzag:
    db  0,  1,  8, 16,  9,  2,  3, 10
    db 17, 24, 32, 25, 18, 11,  4,  5
    db 12, 19, 26, 33, 40, 48, 41, 34
    db 27, 20, 13,  6,  7, 14, 21, 28
    db 35, 42, 49, 56, 57, 50, 43, 36
    db 29, 22, 15, 23, 30, 37, 44, 51
    db 58, 59, 52, 45, 38, 31, 39, 46
    db 53, 60, 61, 54, 47, 55, 62, 63

section .text

global jpeg_decode

; ============================================================================
; _jpeg_refill_bits(rbx=state)
; Refills MSB-aligned bit_buf up to 64 bits (while bit_cnt <= 56) with JPEG
; 0xFF 0x00 byte unstuffing. Stops cleanly before any real marker (0xFF xx).
; Preserves rbx, rdi, r12..r15, rbp. Clobbers rax, rcx, rdx, rsi, r8..r11.
; ============================================================================
_jpeg_refill_bits:
    cmp dword [rbx + JS_HIT_MARKER], 0
    jne .done
    mov r8, [rbx + JS_SRC_PTR]
    mov r9, [rbx + JS_SRC_LEN]
    mov r10, [rbx + JS_SRC_POS]
    mov r11, [rbx + JS_BIT_BUF]
    mov ecx, [rbx + JS_BIT_CNT]
.loop:
    cmp ecx, 56
    jg .save
    cmp r10, r9
    jae .eof
    movzx eax, byte [r8 + r10]
    inc r10
    cmp eax, 0xFF
    jne .push_byte
.skip_ff:
    cmp r10, r9
    jae .eof
    movzx edx, byte [r8 + r10]
    inc r10
    cmp edx, 0xFF
    je .skip_ff
    test edx, edx
    jz .push_byte               ; 0xFF 0x00 -> literal 0xFF (eax == 0xFF)
    ; Real marker encountered: back up 2 bytes to the 0xFF before marker
    sub r10, 2
    mov dword [rbx + JS_HIT_MARKER], 1
    jmp .save
.push_byte:
    mov esi, ecx                ; save bit_cnt
    mov ecx, 56
    sub ecx, esi
    shl rax, cl
    or r11, rax
    lea ecx, [esi + 8]
    jmp .loop
.eof:
    mov dword [rbx + JS_HIT_MARKER], 1
.save:
    mov [rbx + JS_SRC_POS], r10
    mov [rbx + JS_BIT_BUF], r11
    mov [rbx + JS_BIT_CNT], ecx
.done:
    ret

; ============================================================================
; _jpeg_huff_decode(rbx=state, rdi=huff_tbl_ptr) -> eax (0..255, or -1 err)
; Preserves rbx, rdi, r12..r15, rbp.
; ============================================================================
_jpeg_huff_decode:
    cmp dword [rbx + JS_BIT_CNT], 16
    jae .have_bits
    cmp dword [rbx + JS_HIT_MARKER], 0
    jne .have_bits
    call _jpeg_refill_bits
.have_bits:
    mov r8, [rbx + JS_BIT_BUF]
    mov r9d, [rbx + JS_BIT_CNT]
    xor eax, eax                ; code = 0
    mov ecx, 1                  ; len = 1..16
.loop:
    test r9d, r9d
    jle .pad_zero
    shl r8, 1
    rcl eax, 1
    dec r9d
    jmp .check
.pad_zero:
    shl eax, 1
.check:
    cmp eax, [rdi + HT_MAXCODE + rcx * 4]
    jle .found
    inc ecx
    cmp ecx, 16
    jle .loop
    mov [rbx + JS_BIT_BUF], r8
    mov [rbx + JS_BIT_CNT], r9d
    mov eax, -1
    ret
.found:
    mov [rbx + JS_BIT_BUF], r8
    mov [rbx + JS_BIT_CNT], r9d
    sub eax, [rdi + HT_MINCODE + rcx * 4]
    add eax, [rdi + HT_VALPTR + rcx * 4]
    cmp eax, 255
    ja .bad
    movzx eax, byte [rdi + HT_HUFFVAL + rax]
    ret
.bad:
    mov eax, -1
    ret

; ============================================================================
; _jpeg_get_bits_extend(rbx=state, edi=nbits 1..15) -> eax (signed EXTEND val)
; Reads edi bits from bitstream and applies JPEG EXTEND sign extension.
; Preserves rbx, r12..r15, rbp.
; ============================================================================
_jpeg_get_bits_extend:
    test edi, edi
    jz .zero
    cmp [rbx + JS_BIT_CNT], edi
    jae .have
    cmp dword [rbx + JS_HIT_MARKER], 0
    jne .have
    call _jpeg_refill_bits      ; preserves rdi
.have:
    mov r8, [rbx + JS_BIT_BUF]
    mov r9d, [rbx + JS_BIT_CNT]
    mov ecx, 64
    sub ecx, edi
    mov rax, r8
    shr rax, cl                 ; eax = unsigned n-bit value
    mov ecx, edi
    shl r8, cl
    sub r9d, edi
    jns .cnt_ok
    xor r9d, r9d
.cnt_ok:
    mov [rbx + JS_BIT_BUF], r8
    mov [rbx + JS_BIT_CNT], r9d

    ; EXTEND(eax, edi): if val < (1 << (t-1)), val -= (1 << t) - 1
    mov edx, 1
    lea ecx, [edi - 1]
    shl edx, cl                 ; 1 << (t - 1)
    cmp eax, edx
    jge .done
    shl edx, 1                  ; 1 << t
    sub eax, edx
    inc eax
.done:
    ret
.zero:
    xor eax, eax
    ret

; ============================================================================
; _jpeg_idct_1d(rdi=in8_i32_ptr, rsi=out8_i32_ptr, edx=bias, ecx=shift)
; Exact 12-bit scaled Loeffler/IJG 1D 8-point IDCT.
; Preserves rbx, r12..r15, rbp.
; ============================================================================
_jpeg_idct_1d:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 40
    ; Stack locals:
    ;   [rsp+0]  = x0
    ;   [rsp+4]  = x1
    ;   [rsp+8]  = x2
    ;   [rsp+12] = x3
    ;   [rsp+16] = shift
    ;   [rsp+20] = o0
    ;   [rsp+24] = o1
    ;   [rsp+28] = o2
    ;   [rsp+32] = o3
    mov [rsp + 16], ecx         ; save shift

    ; --- Even part: s0, s2, s4, s6 ---
    mov r8d, [rdi + 8]          ; p2 = s2
    mov r9d, [rdi + 24]         ; p3 = s6
    lea eax, [r8d + r9d]
    imul eax, eax, 2217         ; p1 = (p2 + p3) * 2217
    imul r10d, r9d, -7567
    add r10d, eax               ; t2 = p1 + p3 * -7567
    imul r11d, r8d, 3135
    add r11d, eax               ; t3 = p1 + p2 * 3135

    mov r8d, [rdi]              ; s0
    mov r9d, [rdi + 16]         ; s4
    lea r12d, [r8d + r9d]
    shl r12d, 12                ; t0 = (s0 + s4) << 12
    mov r13d, r8d
    sub r13d, r9d
    shl r13d, 12                ; t1 = (s0 - s4) << 12

    lea eax, [r12d + r11d]
    add eax, edx
    mov [rsp], eax              ; x0 = t0 + t3 + bias
    mov eax, r12d
    sub eax, r11d
    add eax, edx
    mov [rsp + 12], eax         ; x3 = t0 - t3 + bias
    lea eax, [r13d + r10d]
    add eax, edx
    mov [rsp + 4], eax          ; x1 = t1 + t2 + bias
    mov eax, r13d
    sub eax, r10d
    add eax, edx
    mov [rsp + 8], eax          ; x2 = t1 - t2 + bias

    ; --- Odd part: o0=s7, o1=s5, o2=s3, o3=s1 ---
    mov r8d, [rdi + 28]         ; o0 = s7
    mov r9d, [rdi + 20]         ; o1 = s5
    mov r10d, [rdi + 12]        ; o2 = s3
    mov r11d, [rdi + 4]         ; o3 = s1

    lea r12d, [r8d + r10d]      ; p3 = o0 + o2
    lea r13d, [r9d + r11d]      ; p4 = o1 + o3
    lea r14d, [r8d + r11d]      ; p1 = o0 + o3
    lea r15d, [r9d + r10d]      ; p2 = o1 + o2

    lea eax, [r12d + r13d]
    imul eax, eax, 4816         ; p5 = (p3 + p4) * 4816

    imul r8d, r8d, 1223         ; o0 *= 1223
    imul r9d, r9d, 8410         ; o1 *= 8410
    imul r10d, r10d, 12586      ; o2 *= 12586
    imul r11d, r11d, 6149       ; o3 *= 6149

    imul r14d, r14d, -3685
    add r14d, eax               ; p1 = p5 + p1 * -3685
    imul r15d, r15d, -10497
    add r15d, eax               ; p2 = p5 + p2 * -10497
    imul r12d, r12d, -8034      ; p3 *= -8034
    imul r13d, r13d, -1598      ; p4 *= -1598

    add r11d, r14d
    add r11d, r13d              ; o3 += p1 + p4
    add r10d, r15d
    add r10d, r12d              ; o2 += p2 + p3
    add r9d, r15d
    add r9d, r13d               ; o1 += p2 + p4
    add r8d, r14d
    add r8d, r12d               ; o0 += p1 + p3

    ; --- Combine & arithmetic right shift ---
    mov ecx, [rsp + 16]         ; shift

    mov eax, [rsp]              ; x0
    lea edx, [eax + r11d]
    sar edx, cl
    mov [rsi], edx              ; out[0] = (x0 + o3) >> shift
    sub eax, r11d
    sar eax, cl
    mov [rsi + 28], eax         ; out[7] = (x0 - o3) >> shift

    mov eax, [rsp + 4]          ; x1
    lea edx, [eax + r10d]
    sar edx, cl
    mov [rsi + 4], edx          ; out[1] = (x1 + o2) >> shift
    sub eax, r10d
    sar eax, cl
    mov [rsi + 24], eax         ; out[6] = (x1 - o2) >> shift

    mov eax, [rsp + 8]          ; x2
    lea edx, [eax + r9d]
    sar edx, cl
    mov [rsi + 8], edx          ; out[2] = (x2 + o1) >> shift
    sub eax, r9d
    sar eax, cl
    mov [rsi + 20], eax         ; out[5] = (x2 - o1) >> shift

    mov eax, [rsp + 12]         ; x3
    lea edx, [eax + r8d]
    sar edx, cl
    mov [rsi + 12], edx         ; out[3] = (x3 + o0) >> shift
    sub eax, r8d
    sar eax, cl
    mov [rsi + 16], eax         ; out[4] = (x3 - o0) >> shift

    add rsp, 40
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; _jpeg_idct_8x8(rbx=state, rdi=out_plane_ptr, esi=out_stride)
; Separable 2D 8x8 integer IDCT: rows from JS_BLOCK -> JS_IDCT_TMP,
; columns from JS_IDCT_TMP -> clamped uint8 [0..255] in out_plane_ptr.
; ============================================================================
_jpeg_idct_8x8:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72                 ; [rsp+0..31]=in8, [rsp+32..63]=out8 (16-aligned)

    mov r12, rdi                ; out_plane_ptr
    movsxd r13, esi             ; out_stride

    ; --- Pass 1: 8 rows (JS_BLOCK is already int32[8][8]) ---
    xor r14d, r14d              ; r = 0..7
.row_loop:
    mov eax, r14d
    shl eax, 5                  ; r * 32 bytes (8 int32s)
    lea rdi, [rbx + JS_BLOCK + rax]
    lea rsi, [rbx + JS_IDCT_TMP + rax]
    mov edx, 512                ; rounding bias for >> 10
    mov ecx, 10
    call _jpeg_idct_1d

    inc r14d
    cmp r14d, 8
    jb .row_loop

    ; --- Pass 2: 8 columns ---
    xor r14d, r14d              ; c = 0..7
.col_loop:
    lea r8, [rbx + JS_IDCT_TMP + r14 * 4]
    xor ecx, ecx
.col_load:
    mov edx, [r8]
    mov [rsp + rcx * 4], edx
    add r8, 32
    inc ecx
    cmp ecx, 8
    jb .col_load

    mov rdi, rsp                ; in8
    lea rsi, [rsp + 32]         ; out8
    mov edx, 0x01010000         ; 65536 + (128 << 17)
    mov ecx, 17
    call _jpeg_idct_1d

    ; Store clamped bytes down column c
    lea r8, [r12 + r14]         ; out_plane_ptr + c
    xor ecx, ecx
.col_store:
    mov eax, [rsp + 32 + rcx * 4]
    test eax, eax
    jns .chk_max
    xor eax, eax
    jmp .put_b
.chk_max:
    cmp eax, 255
    jle .put_b
    mov eax, 255
.put_b:
    mov [r8], al
    add r8, r13                 ; + out_stride
    inc ecx
    cmp ecx, 8
    jb .col_store

    inc r14d
    cmp r14d, 8
    jb .col_loop

    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; _jpeg_decode_blk(rbx=state, edi=comp_idx) -> eax (0 ok, -1 err)
; Decodes one 8x8 DCT block into JS_BLOCK (dequantized, natural order).
; ============================================================================
_jpeg_decode_blk:
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8                  ; 16-byte aligned

    ; r12 = &comp[comp_idx]
    mov eax, edi
    shl eax, 4
    lea r12, [rbx + JS_COMP + rax]

    ; Zero JS_BLOCK (256 bytes = 64 int32s)
    pxor xmm0, xmm0
    lea rax, [rbx + JS_BLOCK]
    xor ecx, ecx
.zero_blk:
    movdqu [rax + rcx], xmm0
    add ecx, 16
    cmp ecx, 256
    jb .zero_blk

    ; r13 = dqt table ptr (&dqt[qt_id][0])
    movzx eax, byte [r12 + COMP_QT_ID]
    shl eax, 7                  ; * 128 bytes (64 words)
    lea r13, [rbx + JS_DQT + rax]

    ; --- Decode DC coefficient ---
    movzx eax, byte [r12 + COMP_DC_TBL]
    shl eax, 9                  ; * 512 bytes
    lea rdi, [rbx + JS_HUFF + rax]
    call _jpeg_huff_decode
    test eax, eax
    js .fail
    cmp eax, 15
    ja .fail
    xor edx, edx                ; diff = 0
    test eax, eax
    jz .dc_apply
    mov edi, eax
    call _jpeg_get_bits_extend
    mov edx, eax
.dc_apply:
    add edx, [r12 + COMP_DC_PRED]
    mov [r12 + COMP_DC_PRED], edx
    movzx eax, word [r13]       ; dqt[0]
    imul edx, eax
    mov [rbx + JS_BLOCK], edx

    ; --- Decode AC coefficients (k = 1..63) ---
    movzx eax, byte [r12 + COMP_AC_TBL]
    add eax, 4                  ; AC tables are indices 4..7
    shl eax, 9
    lea r14, [rbx + JS_HUFF + rax]  ; r14 = AC huff table ptr
    mov r15d, 1                 ; k = 1

.ac_loop:
    cmp r15d, 64
    jae .ok
    mov rdi, r14
    call _jpeg_huff_decode
    test eax, eax
    js .fail
    mov ecx, eax
    and ecx, 0x0F               ; s = rs & 0x0F
    shr eax, 4                  ; r = rs >> 4
    test ecx, ecx
    jnz .ac_val
    ; s == 0: EOB (r==0) or ZRL (r==15)
    cmp eax, 15
    jne .ok                     ; EOB -> done with block
    add r15d, 16                ; ZRL -> skip 16 zeros
    jmp .ac_loop

.ac_val:
    add r15d, eax               ; k += r
    cmp r15d, 64
    jae .ok                     ; defensive guard
    mov edi, ecx                ; s bits
    call _jpeg_get_bits_extend
    movzx edx, word [r13 + r15 * 2] ; dqt[k]
    imul eax, edx
    lea rdx, [rel jpeg_zigzag]
    movzx ecx, byte [rdx + r15] ; natural index
    mov [rbx + JS_BLOCK + rcx * 4], eax
    inc r15d
    jmp .ac_loop

.ok:
    xor eax, eax
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    ret
.fail:
    mov eax, -1
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    ret

; ============================================================================
; jpeg_decode(rdi=jpeg_data, rsi=jpeg_len, rdx=out_pixels_ptr_ptr,
;             rcx=out_w_ptr, r8=out_h_ptr, r9=out_alloc_size_ptr) -> rax (0 ok, -1 err)
; ============================================================================
jpeg_decode:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 104                ; rbp - 144 (16-byte aligned)

    ; Stack frame:
    ;   [rbp - 48]  = jpeg_data
    ;   [rbp - 56]  = jpeg_len
    ;   [rbp - 64]  = out_pixels_ptr_ptr
    ;   [rbp - 72]  = out_w_ptr
    ;   [rbp - 80]  = out_h_ptr
    ;   [rbp - 88]  = out_alloc_size_ptr
    ;   [rbp - 96]  = out_buf
    ;   [rbp - 104] = out_alloc_size
    ;   [rbp - 108] = mcu_y
    ;   [rbp - 112] = mcu_x
    ;   [rbp - 116] = mcu_in_rst
    ;   [rbp - 120] = total_mcus
    ;   [rbp - 124] = mcu_done_cnt
    ;   [rbp - 128] = cur_bv
    ;   [rbp - 132] = cur_bh
    ;   [rbp - 136] = cur_scan_idx
    ;   [rbp - 140] = cur_dy
    mov [rbp - 48], rdi
    mov [rbp - 56], rsi
    mov [rbp - 64], rdx
    mov [rbp - 72], rcx
    mov [rbp - 80], r8
    mov [rbp - 88], r9
    xor eax, eax
    mov [rbp - 96], rax
    mov [rbp - 104], rax
    xor ebx, ebx                ; state = NULL

    ; Validate input & SOI marker (0xFF 0xD8)
    test rdi, rdi
    jz .fail
    cmp rsi, 4
    jb .fail
    cmp byte [rdi], 0xFF
    jne .fail
    cmp byte [rdi + 1], 0xD8
    jne .fail

    ; Allocate 8 KB zeroed JpegState
    mov edi, JS_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov rbx, rax                ; rbx = JpegState*

    mov rax, [rbp - 48]
    mov [rbx + JS_SRC_PTR], rax
    mov rax, [rbp - 56]
    mov [rbx + JS_SRC_LEN], rax
    mov qword [rbx + JS_SRC_POS], 2

    ; ========================================================================
    ; Marker Parsing Loop
    ; ========================================================================
    mov r12, [rbx + JS_SRC_PTR]
    mov r13, [rbx + JS_SRC_LEN]
    mov r14, 2                  ; pos = 2

.marker_loop:
    cmp r14, r13
    jae .fail
    movzx eax, byte [r12 + r14]
    inc r14
    cmp eax, 0xFF
    jne .marker_loop            ; skip any stray non-FF bytes between markers
.skip_ff_m:
    cmp r14, r13
    jae .fail
    movzx eax, byte [r12 + r14]
    inc r14
    cmp eax, 0xFF
    je .skip_ff_m
    test eax, eax
    jz .marker_loop             ; 0xFF 0x00 ignore

    ; Standalone markers (no 2-byte length)
    cmp eax, 0xD9               ; EOI before SOS -> error
    je .fail
    cmp eax, 0xD8               ; SOI
    je .marker_loop
    cmp eax, 0x01               ; TEM
    je .marker_loop
    cmp eax, 0xD0
    jb .has_len
    cmp eax, 0xD7
    jbe .marker_loop            ; RSTm

.has_len:
    ; Reject non-baseline SOF markers cleanly (progressive 0xC2, etc.)
    cmp eax, 0xC1
    je .fail
    cmp eax, 0xC2
    je .fail
    cmp eax, 0xC3
    je .fail
    cmp eax, 0xC5
    jb .read_len
    cmp eax, 0xCF
    ja .read_len
    cmp eax, 0xC8
    je .read_len                ; JPG reserved
    cmp eax, 0xCC               ; DAC (arithmetic coding unsupported)
    je .fail
    jmp .fail                   ; other SOF5..SOF15

.read_len:
    lea rcx, [r14 + 2]
    cmp rcx, r13
    ja .fail
    movzx edx, byte [r12 + r14]
    shl edx, 8
    mov dl, [r12 + r14 + 1]     ; seg_len (be16)
    cmp edx, 2
    jb .fail
    lea rcx, [r14 + rdx]
    cmp rcx, r13
    ja .fail

    lea r15, [r12 + r14 + 2]    ; seg_data
    sub edx, 2                  ; seg_payload_len (in rdx)
    mov r14, rcx                ; advance pos to next marker

    cmp eax, 0xDB               ; DQT
    je .parse_dqt
    cmp eax, 0xC4               ; DHT
    je .parse_dht
    cmp eax, 0xC0               ; SOF0 (Baseline DCT)
    je .parse_sof0
    cmp eax, 0xDD               ; DRI
    je .parse_dri
    cmp eax, 0xDA               ; SOS
    je .parse_sos
    jmp .marker_loop            ; skip APPn, COM, etc.

; --- DQT (0xDB): 1 or more quantization tables ---
.parse_dqt:
    mov r8, r15                 ; p
    mov r9, rdx                 ; rem
.dqt_lp:
    test r9, r9
    jz .marker_loop
    movzx eax, byte [r8]
    inc r8
    dec r9
    mov ecx, eax
    shr ecx, 4                  ; pq (0=8-bit, 1=16-bit)
    and eax, 0x0F               ; tq (0..3)
    cmp eax, 3
    ja .fail
    cmp ecx, 1
    ja .fail
    mov byte [rbx + JS_DQT_VALID + rax], 1
    shl eax, 7                  ; tq * 128 bytes
    lea r10, [rbx + JS_DQT + rax]
    test ecx, ecx
    jnz .dqt_16
    cmp r9, 64
    jb .fail
    xor ecx, ecx
.dqt_8_cp:
    movzx eax, byte [r8 + rcx]
    mov [r10 + rcx * 2], ax
    inc ecx
    cmp ecx, 64
    jb .dqt_8_cp
    add r8, 64
    sub r9, 64
    jmp .dqt_lp
.dqt_16:
    cmp r9, 128
    jb .fail
    xor ecx, ecx
.dqt_16_cp:
    movzx eax, byte [r8 + rcx * 2]
    shl eax, 8
    mov al, [r8 + rcx * 2 + 1]
    mov [r10 + rcx * 2], ax
    inc ecx
    cmp ecx, 64
    jb .dqt_16_cp
    add r8, 128
    sub r9, 128
    jmp .dqt_lp

; --- DHT (0xC4): 1 or more canonical Huffman tables ---
.parse_dht:
    mov r8, r15                 ; p
    mov r9, rdx                 ; rem
.dht_lp:
    test r9, r9
    jz .marker_loop
    cmp r9, 17
    jb .fail
    movzx eax, byte [r8]
    inc r8
    dec r9
    mov ecx, eax
    shr ecx, 4                  ; tc (0=DC, 1=AC)
    and eax, 0x0F               ; th (0..3)
    cmp ecx, 1
    ja .fail
    cmp eax, 3
    ja .fail
    shl ecx, 2
    or eax, ecx                 ; tbl_idx = 0..7
    shl eax, 9                  ; * 512 bytes
    lea r10, [rbx + JS_HUFF + rax]

    ; Sum BITS[1..16]
    xor eax, eax                ; total_syms
    xor ecx, ecx
.dht_sum:
    movzx esi, byte [r8 + rcx]
    add eax, esi
    inc ecx
    cmp ecx, 16
    jb .dht_sum
    cmp eax, 256
    ja .fail
    lea rsi, [rax + 16]
    cmp r9, rsi
    jb .fail

    ; Copy HUFFVAL[0..total_syms-1]
    xor ecx, ecx
.dht_val_cp:
    cmp ecx, eax
    jae .dht_build
    mov dl, [r8 + 16 + rcx]
    mov [r10 + HT_HUFFVAL + rcx], dl
    inc ecx
    jmp .dht_val_cp

.dht_build:
    ; Build mincode[1..16], maxcode[1..16], valptr[1..16]
    xor edi, edi                ; code = 0
    xor esi, esi                ; k = 0
    mov ecx, 1                  ; L = 1..16
.dht_canon:
    movzx edx, byte [r8 + rcx - 1] ; bits[L]
    test edx, edx
    jnz .dht_nonempty
    mov dword [r10 + HT_MAXCODE + rcx * 4], -1
    mov dword [r10 + HT_MINCODE + rcx * 4], 0
    mov dword [r10 + HT_VALPTR + rcx * 4], 0
    jmp .dht_next_l
.dht_nonempty:
    mov [r10 + HT_VALPTR + rcx * 4], esi
    mov [r10 + HT_MINCODE + rcx * 4], edi
    add edi, edx
    lea r11d, [edi - 1]
    mov [r10 + HT_MAXCODE + rcx * 4], r11d
    add esi, edx
.dht_next_l:
    shl edi, 1
    inc ecx
    cmp ecx, 16
    jle .dht_canon

    mov dword [r10 + HT_VALID], 1
    lea rsi, [rax + 16]
    add r8, rsi
    sub r9, rsi
    jmp .dht_lp

; --- SOF0 (0xC0): Baseline DCT Frame Header ---
.parse_sof0:
    cmp rdx, 6
    jb .fail
    cmp byte [r15], 8           ; precision must be 8
    jne .fail
    movzx eax, byte [r15 + 1]
    shl eax, 8
    mov al, [r15 + 2]           ; height
    test eax, eax
    jz .fail
    cmp eax, 4096
    ja .fail
    mov [rbx + JS_HEIGHT], eax

    movzx eax, byte [r15 + 3]
    shl eax, 8
    mov al, [r15 + 4]           ; width
    test eax, eax
    jz .fail
    cmp eax, 4096
    ja .fail
    mov [rbx + JS_WIDTH], eax

    movzx eax, byte [r15 + 5]   ; ncomp
    cmp eax, 1
    je .sof_nc_ok
    cmp eax, 3
    jne .fail
.sof_nc_ok:
    mov [rbx + JS_NCOMP], eax
    lea ecx, [eax + eax * 2 + 6]
    cmp rdx, rcx
    jb .fail

    mov dword [rbx + JS_MAX_H], 1
    mov dword [rbx + JS_MAX_V], 1
    xor ecx, ecx                ; i = 0..ncomp-1
.sof_comp_lp:
    cmp ecx, [rbx + JS_NCOMP]
    jae .sof_shifts
    lea r8, [r15 + 6]
    lea eax, [ecx + ecx * 2]
    add r8, rax
    mov eax, ecx
    shl eax, 4
    lea r9, [rbx + JS_COMP + rax]

    mov al, [r8]                ; id
    mov [r9 + COMP_ID], al
    movzx eax, byte [r8 + 1]    ; hv
    mov edx, eax
    shr eax, 4                  ; h_samp
    and edx, 0x0F               ; v_samp
    cmp eax, 1
    jb .fail
    cmp eax, 2
    ja .fail
    cmp edx, 1
    jb .fail
    cmp edx, 2
    ja .fail
    mov [r9 + COMP_H_SAMP], al
    mov [r9 + COMP_V_SAMP], dl
    lea esi, [eax * 8]
    mov [r9 + COMP_STRIDE], esi
    cmp eax, [rbx + JS_MAX_H]
    jle .sof_h_ok
    mov [rbx + JS_MAX_H], eax
.sof_h_ok:
    cmp edx, [rbx + JS_MAX_V]
    jle .sof_v_ok
    mov [rbx + JS_MAX_V], edx
.sof_v_ok:
    movzx eax, byte [r8 + 2]    ; qt_id
    cmp eax, 3
    ja .fail
    mov [r9 + COMP_QT_ID], al
    inc ecx
    jmp .sof_comp_lp

.sof_shifts:
    xor ecx, ecx
.sof_sh_lp:
    cmp ecx, [rbx + JS_NCOMP]
    jae .sof_done
    mov eax, ecx
    shl eax, 4
    lea r9, [rbx + JS_COMP + rax]
    xor edx, edx
    movzx eax, byte [r9 + COMP_H_SAMP]
    cmp eax, [rbx + JS_MAX_H]
    setb dl
    mov [r9 + COMP_H_SHIFT], dl
    xor edx, edx
    movzx eax, byte [r9 + COMP_V_SAMP]
    cmp eax, [rbx + JS_MAX_V]
    setb dl
    mov [r9 + COMP_V_SHIFT], dl
    inc ecx
    jmp .sof_sh_lp

.sof_done:
    mov eax, [rbx + JS_MAX_H]
    shl eax, 3
    mov [rbx + JS_MCU_W], eax
    mov eax, [rbx + JS_MAX_V]
    shl eax, 3
    mov [rbx + JS_MCU_H], eax
    mov dword [rbx + JS_HAS_SOF], 1
    jmp .marker_loop

; --- DRI (0xDD): Define Restart Interval ---
.parse_dri:
    cmp rdx, 2
    jb .fail
    movzx eax, byte [r15]
    shl eax, 8
    mov al, [r15 + 1]
    mov [rbx + JS_DRI], eax
    jmp .marker_loop

; --- SOS (0xDA): Start of Scan ---
.parse_sos:
    cmp dword [rbx + JS_HAS_SOF], 1
    jne .fail
    cmp rdx, 1
    jb .fail
    movzx eax, byte [r15]       ; ns
    cmp eax, [rbx + JS_NCOMP]
    jne .fail
    lea ecx, [eax * 2 + 4]
    cmp rdx, rcx
    jb .fail

    xor ecx, ecx                ; s = 0..ncomp-1
.sos_comp_lp:
    cmp ecx, [rbx + JS_NCOMP]
    jae .sos_ready
    movzx esi, byte [r15 + 1 + rcx * 2] ; Cs
    movzx edi, byte [r15 + 2 + rcx * 2] ; TdTa
    mov edx, edi
    shr edi, 4                  ; td (DC tbl 0..3)
    and edx, 0x0F               ; ta (AC tbl 0..3)
    cmp edi, 3
    ja .fail
    cmp edx, 3
    ja .fail

    ; Match Cs against comp[0..ncomp-1].id
    xor r8d, r8d
.sos_find:
    cmp r8d, [rbx + JS_NCOMP]
    jae .fail
    mov eax, r8d
    shl eax, 4
    cmp sil, [rbx + JS_COMP + rax + COMP_ID]
    je .sos_matched
    inc r8d
    jmp .sos_find

.sos_matched:
    lea r9, [rbx + JS_COMP + rax]
    ; Validate DQT and DC/AC Huffman tables are defined
    movzx r10d, byte [r9 + COMP_QT_ID]
    cmp byte [rbx + JS_DQT_VALID + r10], 1
    jne .fail
    mov r10d, edi
    shl r10d, 9
    cmp dword [rbx + JS_HUFF + r10 + HT_VALID], 1
    jne .fail
    lea r10d, [edx + 4]
    shl r10d, 9
    cmp dword [rbx + JS_HUFF + r10 + HT_VALID], 1
    jne .fail

    mov [r9 + COMP_DC_TBL], dil
    mov [r9 + COMP_AC_TBL], dl
    mov [rbx + JS_SCAN_ORDER + rcx * 4], r8d
    inc ecx
    jmp .sos_comp_lp

.sos_ready:
    ; Set bitstream position to first byte after SOS header
    mov [rbx + JS_SRC_POS], r14
    mov qword [rbx + JS_BIT_BUF], 0
    mov dword [rbx + JS_BIT_CNT], 0
    mov dword [rbx + JS_HIT_MARKER], 0

    ; ========================================================================
    ; Allocate 32-bit BGRA Output Pixel Buffer
    ; ========================================================================
    mov eax, [rbx + JS_WIDTH]
    mov ecx, [rbx + JS_HEIGHT]
    imul rax, rcx
    shl rax, 2
    add rax, 4095
    and rax, ~4095
    mov [rbp - 104], rax        ; out_alloc_size
    mov rdi, rax
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbp - 96], rax         ; out_buf

    ; Compute MCU grid dimensions
    mov eax, [rbx + JS_WIDTH]
    mov ecx, [rbx + JS_MCU_W]
    lea eax, [eax + ecx - 1]
    xor edx, edx
    div ecx
    mov [rbx + JS_MCU_COLS], eax

    mov eax, [rbx + JS_HEIGHT]
    mov ecx, [rbx + JS_MCU_H]
    lea eax, [eax + ecx - 1]
    xor edx, edx
    div ecx
    mov [rbx + JS_MCU_ROWS], eax

    imul eax, [rbx + JS_MCU_COLS]
    mov [rbp - 120], eax        ; total_mcus
    mov dword [rbp - 116], 0    ; mcu_in_rst = 0
    mov dword [rbp - 124], 0    ; mcu_done_cnt = 0

    ; ========================================================================
    ; MCU Decode & YCbCr -> BGRA Conversion Loop
    ; ========================================================================
    mov dword [rbp - 108], 0    ; mcu_y = 0
.mcu_y_lp:
    mov eax, [rbp - 108]
    cmp eax, [rbx + JS_MCU_ROWS]
    jge .decode_done

    mov dword [rbp - 112], 0    ; mcu_x = 0
.mcu_x_lp:
    mov eax, [rbp - 112]
    cmp eax, [rbx + JS_MCU_COLS]
    jge .next_mcu_y

    ; --- Decode all blocks in this MCU in SOS order ---
    mov dword [rbp - 136], 0    ; s = 0..ncomp-1
.mcu_comp_lp:
    mov eax, [rbp - 136]
    cmp eax, [rbx + JS_NCOMP]
    jge .mcu_emit

    mov r12d, [rbx + JS_SCAN_ORDER + rax * 4] ; comp_idx
    mov eax, r12d
    shl eax, 4
    lea r13, [rbx + JS_COMP + rax]            ; comp*

    mov dword [rbp - 128], 0    ; bv = 0
.bv_lp:
    movzx eax, byte [r13 + COMP_V_SAMP]
    cmp [rbp - 128], eax
    jge .next_mcu_comp

    mov dword [rbp - 132], 0    ; bh = 0
.bh_lp:
    movzx eax, byte [r13 + COMP_H_SAMP]
    cmp [rbp - 132], eax
    jge .next_bv

    ; Decode 8x8 DCT block for component r12d
    mov edi, r12d
    call _jpeg_decode_blk
    test eax, eax
    js .fail

    ; Compute destination pointer inside JS_MCU_PLANES[comp_idx]
    ; offset = (bv * 8) * stride + bh * 8
    mov eax, r12d
    shl eax, 8                  ; comp_idx * 256
    lea rdi, [rbx + JS_MCU_PLANES + rax]
    mov esi, [r13 + COMP_STRIDE]
    mov eax, [rbp - 128]        ; bv
    shl eax, 3                  ; bv * 8
    imul eax, esi
    mov edx, [rbp - 132]        ; bh
    shl edx, 3                  ; bh * 8
    add eax, edx
    add rdi, rax
    call _jpeg_idct_8x8

    inc dword [rbp - 132]
    jmp .bh_lp
.next_bv:
    inc dword [rbp - 128]
    jmp .bv_lp
.next_mcu_comp:
    inc dword [rbp - 136]
    jmp .mcu_comp_lp

    ; --- Emit MCU pixels to BGRA output buffer ---
.mcu_emit:
    mov r12d, [rbp - 112]
    imul r12d, [rbx + JS_MCU_W] ; px0 = mcu_x * mcu_w
    mov r13d, [rbp - 108]
    imul r13d, [rbx + JS_MCU_H] ; py0 = mcu_y * mcu_h

    mov dword [rbp - 140], 0    ; dy = 0..mcu_h-1
.emit_y_lp:
    mov r14d, [rbp - 140]
    cmp r14d, [rbx + JS_MCU_H]
    jge .after_emit
    lea eax, [r13d + r14d]      ; py = py0 + dy
    cmp eax, [rbx + JS_HEIGHT]
    jge .after_emit

    ; dst_row = out_buf + (py * width + px0) * 4
    mov eax, r13d
    add eax, r14d
    mov ecx, [rbx + JS_WIDTH]
    imul rax, rcx
    mov edx, r12d
    add rax, rdx
    shl rax, 2
    add rax, [rbp - 96]
    mov r15, rax                ; r15 = dst_px ptr

    ; Compute clipped width for this MCU row: min(mcu_w, width - px0)
    mov r8d, [rbx + JS_WIDTH]
    sub r8d, r12d
    cmp r8d, [rbx + JS_MCU_W]
    jle .ew_ok
    mov r8d, [rbx + JS_MCU_W]
.ew_ok:
    cmp dword [rbx + JS_NCOMP], 1
    je .emit_gray_row

    ; --- YCbCr 3-component row ---
    ; Precompute plane row pointers for Y (comp 0), Cb (comp 1), Cr (comp 2)
    ; Y row offset: (dy >> comp0.v_shift) * comp0.stride
    mov eax, r14d
    movzx ecx, byte [rbx + JS_COMP + COMP_V_SHIFT]
    shr eax, cl
    imul eax, [rbx + JS_COMP + COMP_STRIDE]
    lea r9, [rbx + JS_MCU_PLANES + rax]       ; r9 = Y row ptr

    mov eax, r14d
    movzx ecx, byte [rbx + JS_COMP + 16 + COMP_V_SHIFT]
    shr eax, cl
    imul eax, [rbx + JS_COMP + 16 + COMP_STRIDE]
    lea r10, [rbx + JS_MCU_PLANES + 256 + rax] ; r10 = Cb row ptr

    mov eax, r14d
    movzx ecx, byte [rbx + JS_COMP + 32 + COMP_V_SHIFT]
    shr eax, cl
    imul eax, [rbx + JS_COMP + 32 + COMP_STRIDE]
    lea r11, [rbx + JS_MCU_PLANES + 512 + rax] ; r11 = Cr row ptr

    xor esi, esi                ; dx = 0..r8d-1
.emit_x_lp:
    cmp esi, r8d
    jge .next_emit_y

    ; Fetch Y
    mov eax, esi
    movzx ecx, byte [rbx + JS_COMP + COMP_H_SHIFT]
    shr eax, cl
    movzx edi, byte [r9 + rax]  ; edi = Y (0..255)

    ; Fetch Cb - 128
    mov eax, esi
    movzx ecx, byte [rbx + JS_COMP + 16 + COMP_H_SHIFT]
    shr eax, cl
    movzx ecx, byte [r10 + rax]
    sub ecx, 128                ; ecx = cb

    ; Fetch Cr - 128
    mov eax, esi
    push rcx                    ; save cb
    movzx ecx, byte [rbx + JS_COMP + 32 + COMP_H_SHIFT]
    shr eax, cl
    movzx edx, byte [r11 + rax]
    sub edx, 128                ; edx = cr
    pop rcx                     ; restore cb

    ; R = clamp(Y + ((359 * cr + 128) >> 8), 0, 255)
    imul eax, edx, 359
    add eax, 128
    sar eax, 8
    add eax, edi
    test eax, eax
    jns .r_p
    xor eax, eax
    jmp .r_ok
.r_p:
    cmp eax, 255
    jle .r_ok
    mov eax, 255
.r_ok:
    shl eax, 16
    or eax, 0xFF000000
    push rax                    ; save 0xFFRR0000

    ; G = clamp(Y - ((88 * cb + 183 * cr + 128) >> 8), 0, 255)
    imul eax, ecx, 88
    imul edx, edx, 183
    add eax, edx
    add eax, 128
    sar eax, 8
    mov edx, edi
    sub edx, eax
    test edx, edx
    jns .g_p
    xor edx, edx
    jmp .g_ok
.g_p:
    cmp edx, 255
    jle .g_ok
    mov edx, 255
.g_ok:
    shl edx, 8
    pop rax
    or eax, edx                 ; 0xFFRRGG00
    push rax

    ; B = clamp(Y + ((454 * cb + 128) >> 8), 0, 255)
    imul eax, ecx, 454
    add eax, 128
    sar eax, 8
    add eax, edi
    test eax, eax
    jns .b_p
    xor eax, eax
    jmp .b_ok
.b_p:
    cmp eax, 255
    jle .b_ok
    mov eax, 255
.b_ok:
    pop rdx
    or eax, edx                 ; 0xFFRRGGBB (BGRA in LE)
    mov [r15 + rsi * 4], eax

    inc esi
    jmp .emit_x_lp

    ; --- Grayscale 1-component row ---
.emit_gray_row:
    mov eax, r14d
    imul eax, [rbx + JS_COMP + COMP_STRIDE]
    lea r9, [rbx + JS_MCU_PLANES + rax]
    xor esi, esi
.emit_gx_lp:
    cmp esi, r8d
    jge .next_emit_y
    movzx eax, byte [r9 + rsi]
    mov edx, eax
    shl edx, 8
    or eax, edx
    shl edx, 8
    or eax, edx
    or eax, 0xFF000000
    mov [r15 + rsi * 4], eax
    inc esi
    jmp .emit_gx_lp

.next_emit_y:
    inc dword [rbp - 140]
    jmp .emit_y_lp

    ; --- DRI Restart Interval Handling ---
.after_emit:
    inc dword [rbp - 124]       ; mcu_done_cnt++
    mov eax, [rbx + JS_DRI]
    test eax, eax
    jz .next_mcu_x
    mov ecx, [rbp - 124]
    cmp ecx, [rbp - 120]        ; last MCU of image? Don't seek RST!
    jge .next_mcu_x
    inc dword [rbp - 116]       ; mcu_in_rst++
    cmp [rbp - 116], eax
    jb .next_mcu_x

    ; Perform restart: reset predictors, bit buffer, and consume 0xFF RSTm
    mov dword [rbp - 116], 0
    mov dword [rbx + JS_COMP + COMP_DC_PRED], 0
    mov dword [rbx + JS_COMP + 16 + COMP_DC_PRED], 0
    mov dword [rbx + JS_COMP + 32 + COMP_DC_PRED], 0
    mov qword [rbx + JS_BIT_BUF], 0
    mov dword [rbx + JS_BIT_CNT], 0
    mov dword [rbx + JS_HIT_MARKER], 0

    mov r8, [rbx + JS_SRC_PTR]
    mov r9, [rbx + JS_SRC_LEN]
    mov r10, [rbx + JS_SRC_POS]
.rst_scan:
    cmp r10, r9
    jae .rst_done
    movzx eax, byte [r8 + r10]
    inc r10
    cmp eax, 0xFF
    jne .rst_scan
.rst_ff:
    cmp r10, r9
    jae .rst_done
    movzx eax, byte [r8 + r10]
    inc r10
    cmp eax, 0xFF
    je .rst_ff
    cmp eax, 0xD0
    jb .rst_chk_eoi
    cmp eax, 0xD7
    jbe .rst_done               ; consumed RST0..RST7!
.rst_chk_eoi:
    cmp eax, 0xD9
    je .decode_done
    jmp .rst_scan
.rst_done:
    mov [rbx + JS_SRC_POS], r10

.next_mcu_x:
    inc dword [rbp - 112]
    jmp .mcu_x_lp
.next_mcu_y:
    inc dword [rbp - 108]
    jmp .mcu_y_lp

    ; ========================================================================
    ; Success: populate output pointers, free state, return 0
    ; ========================================================================
.decode_done:
    mov rdi, [rbp - 64]
    test rdi, rdi
    jz .o_w
    mov rax, [rbp - 96]
    mov [rdi], rax
.o_w:
    mov rdi, [rbp - 72]
    test rdi, rdi
    jz .o_h
    mov eax, [rbx + JS_WIDTH]
    mov [rdi], eax
.o_h:
    mov rdi, [rbp - 80]
    test rdi, rdi
    jz .o_sz
    mov eax, [rbx + JS_HEIGHT]
    mov [rdi], eax
.o_sz:
    mov rdi, [rbp - 88]
    test rdi, rdi
    jz .free_ok
    mov rax, [rbp - 104]
    mov [rdi], rax
.free_ok:
    mov rdi, rbx
    mov esi, JS_SIZE
    call mem_free_pages
    xor eax, eax
    jmp .ret_clean

    ; ========================================================================
    ; Failure: free state & output buffer, return -1
    ; ========================================================================
.fail:
    test rbx, rbx
    jz .f_out
    mov rdi, rbx
    mov esi, JS_SIZE
    call mem_free_pages
.f_out:
    mov rdi, [rbp - 96]
    test rdi, rdi
    jz .f_ret
    mov rsi, [rbp - 104]
    call mem_free_pages
.f_ret:
    mov rax, -1

.ret_clean:
    add rsp, 104
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
