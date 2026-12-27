; src/net/inflate.asm - Pure x86-64 Assembly CRC-32, Adler-32, DEFLATE/zlib/gzip
; Complete RFC 1951 (raw DEFLATE), RFC 1950 (zlib), RFC 1952 (gzip) decompressor.

%include "abi.inc"

section .rodata
; RFC 1951 length base (symbols 257..285)
inflate_len_base:
len_base:
    dw 3, 4, 5, 6, 7, 8, 9, 10
    dw 11, 13, 15, 17, 19, 23, 27, 31
    dw 35, 43, 51, 59, 67, 83, 99, 115
    dw 131, 163, 195, 227, 258
; RFC 1951 length extra bits (symbols 257..285)
inflate_len_extra:
len_extra:
    db 0, 0, 0, 0, 0, 0, 0, 0
    db 1, 1, 1, 1, 2, 2, 2, 2
    db 3, 3, 3, 3, 4, 4, 4, 4
    db 5, 5, 5, 5, 0

; RFC 1951 distance base (codes 0..29)
inflate_dist_base:
dist_base:
    dw 1, 2, 3, 4, 5, 7, 9, 13
    dw 17, 25, 33, 49, 65, 97, 129, 193
    dw 257, 385, 513, 769, 1025, 1537, 2049, 3073
    dw 4097, 6145, 8193, 12289, 16385, 24577
; RFC 1951 distance extra bits (codes 0..29)
inflate_dist_extra:
dist_extra:
    db 0, 0, 0, 0, 1, 1, 2, 2
    db 3, 3, 4, 4, 5, 5, 6, 6
    db 7, 7, 8, 8, 9, 9, 10, 10
    db 11, 11, 12, 12, 13, 13

; RFC 1951 code-length alphabet order (19 entries)
cl_order:
    db 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15

section .bss
align 16
crc32_table:    resd 1024       ; Slice-by-4 CRC-32 tables (4 KB in .bss, 0 bytes on disk)
crc32_inited:   resb 1

section .text

global crc32_compute, adler32_compute
global inflate_raw, inflate_zlib, inflate_gzip
global inflate_len_base, inflate_len_extra, inflate_dist_base, inflate_dist_extra

; ----------------------------------------------------------------------------
; crc32_compute(rdi=data, rsi=len) -> rax = IEEE 802.3 CRC-32
; Slice-by-4 reflected polynomial 0xEDB88320 with lazy .bss table init.
; ----------------------------------------------------------------------------
crc32_compute:
    lea r8, [rel crc32_table]
    cmp byte [rel crc32_inited], 0
    jne .ready

    ; Lazily build T0[0..255]
    xor ecx, ecx
.init_t0:
    mov eax, ecx
    mov edx, 8
.init_bit:
    shr eax, 1
    jnc .init_noxor
    xor eax, 0xEDB88320
.init_noxor:
    dec edx
    jnz .init_bit
    mov [r8 + rcx*4], eax
    inc ecx
    cmp ecx, 256
    jb .init_t0

    ; Build T1, T2, T3 from previous slice: T[k][i] = (T[k-1][i] >> 8) ^ T0[T[k-1][i] & 0xFF]
    mov ecx, 256
.init_t123:
    mov eax, [r8 + rcx*4 - 1024]
    movzx edx, al
    shr eax, 8
    xor eax, [r8 + rdx*4]
    mov [r8 + rcx*4], eax
    inc ecx
    cmp ecx, 1024
    jb .init_t123
    mov byte [rel crc32_inited], 1

.ready:
    mov eax, 0xFFFFFFFF
    cmp rsi, 4
    jb .tail_check
.loop4:
    xor eax, [rdi]
    movzx ecx, al
    movzx edx, ah
    shr eax, 16
    movzx r9d, al
    shr eax, 8
    mov eax, [r8 + rax*4]
    xor eax, [r8 + 1024 + r9*4]
    xor eax, [r8 + 2048 + rdx*4]
    xor eax, [r8 + 3072 + rcx*4]
    add rdi, 4
    sub rsi, 4
    cmp rsi, 4
    jae .loop4
.tail_check:
    test rsi, rsi
    jz .done
.tail_loop:
    movzx ecx, byte [rdi]
    xor cl, al
    shr eax, 8
    xor eax, [r8 + rcx*4]
    inc rdi
    dec rsi
    jnz .tail_loop
.done:
    not eax
    ret

; ----------------------------------------------------------------------------
; adler32_compute(rdi=data, rsi=len) -> rax = RFC 1950 Adler-32
; NMAX=5552 chunked accumulation with 4x unrolled inner loop.
; ----------------------------------------------------------------------------
adler32_compute:
    mov r8d, 1                  ; s1
    xor r9d, r9d                ; s2
    mov r11d, 65521
    test rsi, rsi
    jz .done
.chunk_loop:
    mov rcx, rsi
    cmp rcx, 5552
    jbe .chunk_ok
    mov ecx, 5552
.chunk_ok:
    sub rsi, rcx
    mov r10, rcx
    shr r10, 2
    jz .tail
.unroll4:
    movzx eax, byte [rdi]
    add r8d, eax
    add r9d, r8d
    movzx eax, byte [rdi + 1]
    add r8d, eax
    add r9d, r8d
    movzx eax, byte [rdi + 2]
    add r8d, eax
    add r9d, r8d
    movzx eax, byte [rdi + 3]
    add r8d, eax
    add r9d, r8d
    add rdi, 4
    dec r10
    jnz .unroll4
.tail:
    and ecx, 3
    jz .reduce
.tail_loop:
    movzx eax, byte [rdi]
    add r8d, eax
    add r9d, r8d
    inc rdi
    dec ecx
    jnz .tail_loop
.reduce:
    mov eax, r8d
    xor edx, edx
    div r11d
    mov r8d, edx
    mov eax, r9d
    xor edx, edx
    div r11d
    mov r9d, edx
    test rsi, rsi
    jnz .chunk_loop
.done:
    mov eax, r9d
    shl eax, 16
    or eax, r8d
    ret

; ============================================================================
; InflateState layout (1168 bytes, stack-allocated in inflate_raw)
; ============================================================================
%define INF_SRC_PTR     0       ; qword
%define INF_SRC_LEN     8       ; qword
%define INF_SRC_POS     16      ; qword
%define INF_DST_PTR     24      ; qword
%define INF_DST_CAP     32      ; qword
%define INF_DST_POS     40      ; qword
%define INF_BITBUF      48      ; qword
%define INF_BITCNT      56      ; dword
; Canonical Huffman trees: word count[16] (32B) + word symbol[N]
%define INF_LIT_TREE    64      ; 32 + 288*2 = 608 bytes (ends 672)
%define INF_DIST_TREE   672     ; 32 + 32*2  = 96 bytes  (ends 768)
%define INF_CL_TREE     768     ; 32 + 19*2  = 70 bytes  (ends 840)
%define INF_LENGTHS     840     ; 320 bytes code lengths (ends 1160)
%define INF_SIZE        1168

; ----------------------------------------------------------------------------
; bits_read(rdi=state, esi=nbits) -> rax = value (0..65535) or -1 on EOF
; Reads nbits (0..16) LSB-first. Preserves rdi and callee-saved registers.
; ----------------------------------------------------------------------------
bits_read:
    test esi, esi
    jz .zero
    mov ecx, [rdi + INF_BITCNT]
    mov r8, [rdi + INF_BITBUF]
.refill:
    cmp ecx, esi
    jae .have
    mov r9, [rdi + INF_SRC_POS]
    cmp r9, [rdi + INF_SRC_LEN]
    jae .eof
    mov r10, [rdi + INF_SRC_PTR]
    movzx eax, byte [r10 + r9]
    inc r9
    mov [rdi + INF_SRC_POS], r9
    shl rax, cl
    or r8, rax
    add ecx, 8
    jmp .refill
.have:
    xchg ecx, esi               ; cl = nbits, esi = bitcnt
    mov r9d, 1
    shl r9d, cl
    dec r9d
    mov rax, r8
    and eax, r9d
    shr r8, cl
    sub esi, ecx
    mov [rdi + INF_BITBUF], r8
    mov [rdi + INF_BITCNT], esi
    ret
.zero:
    xor eax, eax
    ret
.eof:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; huff_build(rdi=tree, rsi=lengths_bytes, edx=num_syms) -> rax = 0 ok, -1 err
; Builds canonical Huffman tree (word count[16] + word symbol[N]).
; ----------------------------------------------------------------------------
huff_build:
    sub rsp, 40                 ; word offs[16] (32B) + align
    ; Zero count[0..15]
    xor eax, eax
    mov [rdi + 0], rax
    mov [rdi + 8], rax
    mov [rdi + 16], rax
    mov [rdi + 24], rax

    ; Count code lengths
    xor ecx, ecx
.cnt_loop:
    cmp ecx, edx
    jae .cnt_done
    movzx eax, byte [rsi + rcx]
    cmp eax, 15
    ja .err
    inc word [rdi + rax*2]
    inc ecx
    jmp .cnt_loop
.cnt_done:
    ; Verify not oversubscribed
    mov eax, 1                  ; left = 1
    mov ecx, 1                  ; len = 1..15
.ov_loop:
    shl eax, 1
    movzx r8d, word [rdi + rcx*2]
    sub eax, r8d
    js .err
    inc ecx
    cmp ecx, 15
    jbe .ov_loop

    ; Compute per-length symbol table offsets: offs[1]=0, offs[l+1]=offs[l]+count[l]
    mov word [rsp + 2], 0
    mov ecx, 1
.off_loop:
    movzx eax, word [rsp + rcx*2]
    add ax, word [rdi + rcx*2]
    mov word [rsp + rcx*2 + 2], ax
    inc ecx
    cmp ecx, 14
    jbe .off_loop

    ; Fill symbol[] sorted by (length, symbol)
    xor ecx, ecx
.sym_loop:
    cmp ecx, edx
    jae .ok
    movzx eax, byte [rsi + rcx]
    test eax, eax
    jz .sym_next
    movzx r8d, word [rsp + rax*2]
    mov [rdi + 32 + r8*2], cx
    inc r8d
    mov [rsp + rax*2], r8w
.sym_next:
    inc ecx
    jmp .sym_loop
.ok:
    xor eax, eax
    add rsp, 40
    ret
.err:
    mov rax, -1
    add rsp, 40
    ret

; ----------------------------------------------------------------------------
; huff_decode(rdi=state, rsi=tree) -> rax = symbol or -1 on error
; Fast canonical Huffman decoder reading 1 bit at a time from state.
; ----------------------------------------------------------------------------
huff_decode:
    mov r8, [rdi + INF_BITBUF]
    mov ecx, [rdi + INF_BITCNT]
    xor r9d, r9d                ; d = code - first
    xor r11d, r11d              ; index into symbol[]
    mov edx, 1                  ; bit length 1..15
.loop:
    test ecx, ecx
    jnz .have_bit
    ; Refill 1 byte (bitcnt==0 so bitbuf is empty)
    mov rax, [rdi + INF_SRC_POS]
    cmp rax, [rdi + INF_SRC_LEN]
    jae .err
    mov r10, [rdi + INF_SRC_PTR]
    movzx r8d, byte [r10 + rax]
    inc rax
    mov [rdi + INF_SRC_POS], rax
    mov ecx, 8
.have_bit:
    mov eax, r8d
    and eax, 1
    shr r8, 1
    dec ecx
    shl r9d, 1
    or r9d, eax                 ; d = (d << 1) | bit
    movzx eax, word [rsi + rdx*2] ; count[len]
    cmp r9d, eax
    jl .found
    sub r9d, eax                ; d -= count[len]
    add r11d, eax               ; index += count[len]
    inc edx
    cmp edx, 15
    jbe .loop
.err:
    mov rax, -1
    ret
.found:
    mov [rdi + INF_BITBUF], r8
    mov [rdi + INF_BITCNT], ecx
    add r11d, r9d
    movzx eax, word [rsi + 32 + r11*2]
    ret

; ----------------------------------------------------------------------------
; inflate_raw(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
; Returns 0 on success, -1 on error.
; ----------------------------------------------------------------------------
inflate_raw:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, INF_SIZE + 24      ; 40 + 1192 = 1232 (divisible by 16)

    mov rbx, rsp                ; rbx = InflateState*
    mov [rbp - 48], r8          ; save out_len_ptr

    mov [rbx + INF_SRC_PTR], rdi
    mov [rbx + INF_SRC_LEN], rsi
    mov qword [rbx + INF_SRC_POS], 0
    mov [rbx + INF_DST_PTR], rdx
    mov [rbx + INF_DST_CAP], rcx
    mov qword [rbx + INF_DST_POS], 0
    mov qword [rbx + INF_BITBUF], 0
    mov dword [rbx + INF_BITCNT], 0

.block_loop:
    ; Read BFINAL (1 bit)
    mov rdi, rbx
    mov esi, 1
    call bits_read
    test rax, rax
    js .fail
    mov r15d, eax               ; r15d = bfinal

    ; Read BTYPE (2 bits)
    mov rdi, rbx
    mov esi, 2
    call bits_read
    test rax, rax
    js .fail
    cmp eax, 0
    je .blk_stored
    cmp eax, 1
    je .blk_fixed
    cmp eax, 2
    je .blk_dynamic
    jmp .fail                   ; BTYPE == 3 reserved/invalid

; --- Block Type 0: Stored / Uncompressed ---
.blk_stored:
    mov qword [rbx + INF_BITBUF], 0
    mov dword [rbx + INF_BITCNT], 0
    mov r8, [rbx + INF_SRC_POS]
    lea r9, [r8 + 4]
    cmp r9, [rbx + INF_SRC_LEN]
    ja .fail
    mov r10, [rbx + INF_SRC_PTR]
    movzx eax, word [r10 + r8]      ; LEN
    movzx ecx, word [r10 + r8 + 2]  ; NLEN
    mov [rbx + INF_SRC_POS], r9
    xor ecx, eax
    cmp ecx, 0xFFFF
    jne .fail
    ; Check source & destination bounds
    mov r11, r9
    add r11, rax
    cmp r11, [rbx + INF_SRC_LEN]
    ja .fail
    mov r12, [rbx + INF_DST_POS]
    mov r13, r12
    add r13, rax
    cmp r13, [rbx + INF_DST_CAP]
    ja .fail
    ; Copy LEN bytes
    mov rdi, [rbx + INF_DST_PTR]
    add rdi, r12
    lea rsi, [r10 + r9]
    mov rcx, rax
    cld
    rep movsb
    mov [rbx + INF_SRC_POS], r11
    mov [rbx + INF_DST_POS], r13
    jmp .blk_done

; --- Block Type 1: Fixed Huffman ---
.blk_fixed:
    lea rdi, [rbx + INF_LENGTHS]
    ; 0..143 -> 8 bits
    mov ecx, 144
    mov al, 8
    cld
    rep stosb
    ; 144..255 -> 9 bits
    mov ecx, 112
    mov al, 9
    rep stosb
    ; 256..279 -> 7 bits
    mov ecx, 24
    mov al, 7
    rep stosb
    ; 280..287 -> 8 bits
    mov ecx, 8
    mov al, 8
    rep stosb

    lea rdi, [rbx + INF_LIT_TREE]
    lea rsi, [rbx + INF_LENGTHS]
    mov edx, 288
    call huff_build
    test rax, rax
    js .fail

    ; Distance codes 0..31 -> 5 bits
    lea rdi, [rbx + INF_LENGTHS]
    mov ecx, 32
    mov al, 5
    cld
    rep stosb
    lea rdi, [rbx + INF_DIST_TREE]
    lea rsi, [rbx + INF_LENGTHS]
    mov edx, 32
    call huff_build
    test rax, rax
    js .fail
    jmp .decode_huff

; --- Block Type 2: Dynamic Huffman ---
.blk_dynamic:
    mov rdi, rbx
    mov esi, 5
    call bits_read
    test rax, rax
    js .fail
    lea r12d, [eax + 257]       ; r12d = HLIT (257..286)
    cmp r12d, 286
    ja .fail

    mov rdi, rbx
    mov esi, 5
    call bits_read
    test rax, rax
    js .fail
    lea r13d, [eax + 1]         ; r13d = HDIST (1..32)
    cmp r13d, 32
    ja .fail

    mov rdi, rbx
    mov esi, 4
    call bits_read
    test rax, rax
    js .fail
    lea r14d, [eax + 4]         ; r14d = HCLEN (4..19)

    ; Zero code-length alphabet lengths[0..18]
    lea rdi, [rbx + INF_LENGTHS]
    xor eax, eax
    mov ecx, 19
    cld
    rep stosb

    ; Read HCLEN 3-bit code lengths in cl_order
    xor ecx, ecx
.cl_read:
    cmp ecx, r14d
    jae .cl_build
    push rcx
    mov rdi, rbx
    mov esi, 3
    call bits_read
    pop rcx
    test rax, rax
    js .fail
    lea r8, [rel cl_order]
    movzx r9d, byte [r8 + rcx]
    mov [rbx + INF_LENGTHS + r9], al
    inc ecx
    jmp .cl_read

.cl_build:
    lea rdi, [rbx + INF_CL_TREE]
    lea rsi, [rbx + INF_LENGTHS]
    mov edx, 19
    call huff_build
    test rax, rax
    js .fail

    ; Decode HLIT + HDIST code lengths into INF_LENGTHS
    lea r14d, [r12d + r13d]     ; total = HLIT + HDIST
    xor ecx, ecx                ; idx = 0
.len_dec:
    cmp ecx, r14d
    jae .dyn_build_trees
    push rcx
    mov rdi, rbx
    lea rsi, [rbx + INF_CL_TREE]
    call huff_decode
    pop rcx
    test rax, rax
    js .fail
    cmp eax, 16
    jb .len_lit
    je .len_rep_prev
    cmp eax, 17
    je .len_zero3
    ; sym == 18: repeat 0 for 11..138 times
    push rcx
    mov rdi, rbx
    mov esi, 7
    call bits_read
    pop rcx
    test rax, rax
    js .fail
    add eax, 11
    xor edx, edx                ; fill val = 0
    jmp .len_fill
.len_zero3:
    ; sym == 17: repeat 0 for 3..10 times
    push rcx
    mov rdi, rbx
    mov esi, 3
    call bits_read
    pop rcx
    test rax, rax
    js .fail
    add eax, 3
    xor edx, edx
    jmp .len_fill
.len_rep_prev:
    ; sym == 16: repeat previous length 3..6 times
    test ecx, ecx
    jz .fail
    movzx edx, byte [rbx + INF_LENGTHS + rcx - 1]
    push rcx
    push rdx
    mov rdi, rbx
    mov esi, 2
    call bits_read
    pop rdx
    pop rcx
    test rax, rax
    js .fail
    add eax, 3
.len_fill:
    lea r8d, [ecx + eax]
    cmp r8d, r14d
    ja .fail
.fill_lp:
    mov [rbx + INF_LENGTHS + rcx], dl
    inc ecx
    dec eax
    jnz .fill_lp
    jmp .len_dec
.len_lit:
    mov [rbx + INF_LENGTHS + rcx], al
    inc ecx
    jmp .len_dec

.dyn_build_trees:
    ; EOB (256) must have non-zero code length
    cmp byte [rbx + INF_LENGTHS + 256], 0
    je .fail
    lea rdi, [rbx + INF_LIT_TREE]
    lea rsi, [rbx + INF_LENGTHS]
    mov edx, r12d
    call huff_build
    test rax, rax
    js .fail
    lea rdi, [rbx + INF_DIST_TREE]
    lea rsi, [rbx + INF_LENGTHS + r12]
    mov edx, r13d
    call huff_build
    test rax, rax
    js .fail

; --- Decode Huffman Symbols (shared by Fixed & Dynamic blocks) ---
.decode_huff:
    mov rdi, rbx
    lea rsi, [rbx + INF_LIT_TREE]
    call huff_decode
    test rax, rax
    js .fail
    cmp eax, 256
    je .blk_done                ; End of block
    ja .decode_len_dist

    ; Literal byte 0..255
    mov r8, [rbx + INF_DST_POS]
    cmp r8, [rbx + INF_DST_CAP]
    jae .fail
    mov r9, [rbx + INF_DST_PTR]
    mov [r9 + r8], al
    inc r8
    mov [rbx + INF_DST_POS], r8
    jmp .decode_huff

.decode_len_dist:
    sub eax, 257
    cmp eax, 28
    ja .fail                    ; symbols 286..287 invalid
    lea r8, [rel len_base]
    movzx r12d, word [r8 + rax*2]
    lea r8, [rel len_extra]
    movzx esi, byte [r8 + rax]
    test esi, esi
    jz .got_len
    mov rdi, rbx
    call bits_read
    test rax, rax
    js .fail
    add r12d, eax               ; r12d = match length (3..258)
.got_len:
    ; Decode distance symbol
    mov rdi, rbx
    lea rsi, [rbx + INF_DIST_TREE]
    call huff_decode
    test rax, rax
    js .fail
    cmp eax, 29
    ja .fail                    ; dist codes 30..31 invalid
    lea r8, [rel dist_base]
    movzx r13d, word [r8 + rax*2]
    lea r8, [rel dist_extra]
    movzx esi, byte [r8 + rax]
    test esi, esi
    jz .got_dist
    mov rdi, rbx
    call bits_read
    test rax, rax
    js .fail
    add r13d, eax               ; r13d = match distance (1..32768)
.got_dist:
    ; Validate distance & output capacity
    mov r8, [rbx + INF_DST_POS]
    cmp r13, r8
    ja .fail                    ; distance reaches before start of output
    lea r9, [r8 + r12]
    cmp r9, [rbx + INF_DST_CAP]
    ja .fail                    ; output buffer overflow

    ; Byte-by-byte LZ77 copy (handles overlapping dist < len safely)
    mov rdi, [rbx + INF_DST_PTR]
    add rdi, r8                 ; write ptr
    mov rsi, rdi
    sub rsi, r13                ; read ptr = write ptr - dist
    mov ecx, r12d
.lz_copy:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jnz .lz_copy
    mov [rbx + INF_DST_POS], r9
    jmp .decode_huff

.blk_done:
    test r15d, r15d
    jz .block_loop

    ; Success! Store decompressed byte count
    mov r8, [rbp - 48]
    test r8, r8
    jz .ok_ret
    mov rax, [rbx + INF_DST_POS]
    mov [r8], rax
.ok_ret:
    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; inflate_zlib(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
; RFC 1950 zlib wrapper around raw DEFLATE.
; ----------------------------------------------------------------------------
inflate_zlib:
    cmp rsi, 6
    jb .fail
    movzx eax, byte [rdi]       ; CMF
    mov r9d, eax
    and r9d, 0x0F
    cmp r9d, 8                  ; CM == 8 (DEFLATE)
    jne .fail
    mov r9d, eax
    shr r9d, 4
    cmp r9d, 7                  ; CINFO <= 7 (32KB window)
    ja .fail
    movzx r10d, byte [rdi + 1]  ; FLG
    shl eax, 8
    or eax, r10d
    ; Check (CMF*256 + FLG) % 31 == 0
    push rdx
    xor edx, edx
    mov r9d, 31
    div r9d
    test edx, edx
    pop rdx
    jnz .fail
    ; Reject preset dictionary (FDICT)
    test r10d, 0x20
    jnz .fail
    add rdi, 2
    sub rsi, 2
    jmp inflate_raw
.fail:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; inflate_gzip(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
; RFC 1952 gzip wrapper around raw DEFLATE.
; ----------------------------------------------------------------------------
inflate_gzip:
    cmp rsi, 18
    jb .fail
    cmp byte [rdi + 0], 0x1F
    jne .fail
    cmp byte [rdi + 1], 0x8B
    jne .fail
    cmp byte [rdi + 2], 8       ; CM == 8 (DEFLATE)
    jne .fail
    movzx r9d, byte [rdi + 3]   ; FLG
    mov r10, 10                 ; header offset after fixed 10-byte header

    ; FEXTRA (bit 2)
    test r9d, 0x04
    jz .chk_fname
    lea r11, [r10 + 2]
    cmp r11, rsi
    ja .fail
    movzx eax, word [rdi + r10]
    lea r10, [r11 + rax]
    cmp r10, rsi
    ja .fail

.chk_fname:
    ; FNAME (bit 3): NUL-terminated string
    test r9d, 0x08
    jz .chk_fcomment
.fn_loop:
    cmp r10, rsi
    jae .fail
    cmp byte [rdi + r10], 0
    je .fn_end
    inc r10
    jmp .fn_loop
.fn_end:
    inc r10

.chk_fcomment:
    ; FCOMMENT (bit 4): NUL-terminated string
    test r9d, 0x10
    jz .chk_fhcrc
.fc_loop:
    cmp r10, rsi
    jae .fail
    cmp byte [rdi + r10], 0
    je .fc_end
    inc r10
    jmp .fc_loop
.fc_end:
    inc r10

.chk_fhcrc:
    ; FHCRC (bit 1): 2-byte header CRC16
    test r9d, 0x02
    jz .call_inflate
    add r10, 2

.call_inflate:
    ; Need at least 8 bytes left for CRC32 + ISIZE trailer
    lea r11, [r10 + 8]
    cmp r11, rsi
    ja .fail
    add rdi, r10
    sub rsi, r10
    sub rsi, 8
    jmp inflate_raw
.fail:
    mov rax, -1
    ret
