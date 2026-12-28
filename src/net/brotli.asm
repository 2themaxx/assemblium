; src/net/brotli.asm - Pure x86-64 Assembly RFC 7932 Brotli Decompressor
; Complete RFC 7932 implementation: WBITS 10..24, meta-blocks (compressed,
; uncompressed, metadata), simple & complex prefix codes, context maps
; (RLE-zeros + inverse MTF), all 4 literal context modes (LSB6/MSB6/UTF8/Signed),
; distance short-code ring buffer, and full 122,784-byte static dictionary
; (lazily inflated via inflate_raw on first call) + all 121 Appendix B transforms.
; Zero C, zero libc, zero external libraries. System V AMD64 ABI.

%include "abi.inc"

extern mem_alloc_pages, mem_free_pages, mem_copy, mem_zero
extern inflate_raw

%define BR_DICT_RAW_SIZE    122784
%define BR_DICT_ALLOC_SIZE  122880              ; 30 pages (4096-aligned)
%define BR_INIT_OUT_CAP     (64 * 1024)
%define BR_MAX_OUT_CAP      (32 * 1024 * 1024)
%define BR_ARENA_SIZE       (1024 * 1024)       ; 1 MB demand-paged scratch arena

; Huffman tree slot sizes (32-byte count[16] + 2*N symbol table, 16-byte aligned)
%define BR_LTREE_STRIDE     544                 ; 32 + 256*2
%define BR_ITREE_STRIDE     1440                ; 32 + 704*2
%define BR_DTREE_STRIDE     1120                ; 32 + 544*2
%define BR_BTREE_STRIDE     576                 ; 32 + 272*2
%define BR_BLTREE_STRIDE    96                  ; 32 + 32*2

; Offsets inside 1 MB scratch arena (all aligned, total ~820 KB < 1 MB)
%define AR_LTREES           0                   ; 256 * 544  = 139,264
%define AR_ITREES           139264              ; 256 * 1440 = 368,640
%define AR_DTREES           507904              ; 256 * 1120 = 286,720
%define AR_BTREE_L          794624              ; 576
%define AR_BTREE_I          795200              ; 576
%define AR_BTREE_D          795776              ; 576
%define AR_BLTREE_L         796352              ; 96
%define AR_BLTREE_I         796448              ; 96
%define AR_BLTREE_D         796544              ; 96
%define AR_CMAP_TREE        796640              ; 576
%define AR_CL_TREE          797216              ; 80
%define AR_CMAPL            797312              ; 256 * 64 = 16,384
%define AR_CMAPD            813696              ; 256 * 4  = 1,024
%define AR_CTX_MODES        814720              ; 256
%define AR_TMP_LENS         814976              ; 1024

; BrotliState struct layout (stack-allocated, 256 bytes)
%define BR_SRC_PTR          0       ; qword
%define BR_SRC_LEN          8       ; qword
%define BR_SRC_POS          16      ; qword
%define BR_BITBUF           24      ; qword
%define BR_BITCNT           32      ; dword
%define BR_WBITS            36      ; dword
%define BR_MAX_BWD          40      ; qword: (1 << WBITS) - 16
%define BR_DST_PTR          48      ; qword
%define BR_DST_POS          56      ; qword
%define BR_DST_CAP          64      ; qword
%define BR_ARENA            72      ; qword: 1 MB scratch arena
%define BR_DIST_RB          80      ; 4 * dword (16 bytes: 80..95)
%define BR_DIST_RB_IDX      96      ; dword
%define BR_IS_LAST          100     ; dword
%define BR_MLEN             104     ; dword
%define BR_META_WRITTEN     108     ; dword
%define BR_NBLTYPES         112     ; 3 * dword (L, I, D: 112, 116, 120)
%define BR_BTYPE            124     ; 3 * dword (L, I, D: 124, 128, 132)
%define BR_BTYPE_PREV       136     ; 3 * dword (L, I, D: 136, 140, 144)
%define BR_BLEN             148     ; 3 * dword (L, I, D: 148, 152, 156)
%define BR_NPOSTFIX         160     ; dword
%define BR_NDIRECT          164     ; dword
%define BR_POSTFIX_MASK     168     ; dword
%define BR_NTREES_L         172     ; dword
%define BR_NTREES_D         176     ; dword
%define BR_NDIST_SYMS       180     ; dword
%define BR_INS_LEN          184     ; dword
%define BR_CPY_LEN          188     ; dword
%define BR_USE_LAST_DIST    192     ; dword
%define BR_DIST_VAL         196     ; dword
%define BR_STATE_SIZE       224

section .rodata

; Compressed RFC 7932 static dictionary (58,129 bytes raw DEFLATE -> 122,784 bytes)
%include "src/net/brotli_dict.inc"

; RFC 7932 Section 3.5: code-length-of-code-lengths symbol order (18 entries)
br_cl_order:
    db 1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15

; RFC 7932 Section 6: Block length prefix code base & extra bits (26 entries)
align 4
br_blen_base:
    dd 1, 5, 9, 13, 17, 25, 33, 41, 49, 65, 81, 97, 113, 145, 177, 209
    dd 241, 305, 369, 497, 753, 1265, 2289, 4337, 8433, 16625
br_blen_extra:
    db 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5
    db 6, 6, 7, 8, 9, 10, 11, 12, 13, 24

; RFC 7932 Section 5: Insert-and-copy 11 range blocks -> base insert/copy indices
br_cmd_ins_base:
    db 0, 0, 0, 0, 8, 8, 0, 16, 8, 16, 16
br_cmd_cpy_base:
    db 0, 8, 0, 8, 0, 8, 16, 0, 16, 8, 16

; RFC 7932 Section 5: Insert length base & extra bits (24 entries)
align 4
br_ins_base:
    dd 0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26
    dd 34, 50, 66, 98, 130, 194, 322, 578, 1090, 2114, 6210, 22594
br_ins_extra:
    db 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3
    db 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24

; RFC 7932 Section 5: Copy length base & extra bits (24 entries)
align 4
br_cpy_base:
    dd 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18
    dd 22, 30, 38, 54, 70, 102, 134, 198, 326, 582, 1094, 2118
br_cpy_extra:
    db 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2
    db 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24

; RFC 7932 Section 4: Distance short codes 0..15
; rb index = (dist_rb_idx + br_dshort_idx[code]) & 3; dist = rb[idx] + br_dshort_delta[code]
br_dshort_idx:
    db 3, 2, 1, 0, 3, 3, 3, 3, 3, 3, 2, 2, 2, 2, 2, 2
br_dshort_delta:
    db 0, 0, 0, 0, -1, 1, -2, 2, -3, 3, -1, 1, -2, 2, -3, 3

; RFC 7932 Section 8: Static dictionary word counts (log2) & byte offsets by length (0..24)
br_dict_bits:
    db 0, 0, 0, 0
    db 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5
align 4
br_dict_offs:
    dd 0, 0, 0, 0
    dd 0, 4096, 9216, 21504, 35840, 44032, 53248, 63488, 74752, 87040
    dd 93696, 100864, 104704, 106752, 108928, 113536, 115968, 118528, 119872, 121280, 122016

; RFC 7932 Section 7.1: UTF8 context lookup tables (p1, p2) and Signed table (p2; p1 = p2 << 3)
br_ctx_utf8_p1:
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  4,  4,  0,  0,  4,  0,  0
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0
    db  8, 12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12
    db 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12
    db 12, 48, 52, 52, 52, 48, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48
    db 52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28, 12, 12
    db 12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56
    db 60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60, 24, 12, 28, 12,  0
    ; 0x80..0xBF: alternating 0, 1
    times 32 db 0, 1
    ; 0xC0..0xFF: alternating 2, 3
    times 32 db 2, 3

br_ctx_utf8_p2:
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    db 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1
    db 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2
    db 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1
    db 1, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3
    db 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 1, 1, 1, 1, 0
    times 96 db 0
    times 32 db 2

br_ctx_signed_p2:
    db 0
    times 15 db 1
    times 48 db 2
    times 64 db 3
    times 64 db 4
    times 48 db 5
    times 15 db 6
    db 7

; RFC 7932 Appendix B: Prefix/Suffix string pool (217 bytes, length-prefixed entries)
br_xf_strings:
    db 1, ' '
    db 2, ',', ' '
    db 8, ' ', 'o', 'f', ' ', 't', 'h', 'e', ' '
    db 4, ' ', 'o', 'f', ' '
    db 2, 's', ' '
    db 1, '.'
    db 5, ' ', 'a', 'n', 'd', ' '
    db 4, ' ', 'i', 'n', ' '
    db 1, '"'
    db 4, ' ', 't', 'o', ' '
    db 2, '"', '>'
    db 1, 10
    db 2, '.', ' '
    db 1, ']'
    db 5, ' ', 'f', 'o', 'r', ' '
    db 3, ' ', 'a', ' '
    db 6, ' ', 't', 'h', 'a', 't', ' '
    db 1, 39
    db 6, ' ', 'w', 'i', 't', 'h', ' '
    db 6, ' ', 'f', 'r', 'o', 'm', ' '
    db 4, ' ', 'b', 'y', ' '
    db 1, '('
    db 6, '.', ' ', 'T', 'h', 'e', ' '
    db 4, ' ', 'o', 'n', ' '
    db 4, ' ', 'a', 's', ' '
    db 4, ' ', 'i', 's', ' '
    db 4, 'i', 'n', 'g', ' '
    db 2, 10, 9
    db 1, ':'
    db 3, 'e', 'd', ' '
    db 2, '=', '"'
    db 4, ' ', 'a', 't', ' '
    db 3, 'l', 'y', ' '
    db 1, ','
    db 2, '=', 39
    db 5, '.', 'c', 'o', 'm', '/'
    db 7, '.', ' ', 'T', 'h', 'i', 's', ' '
    db 5, ' ', 'n', 'o', 't', ' '
    db 3, 'e', 'r', ' '
    db 3, 'a', 'l', ' '
    db 4, 'f', 'u', 'l', ' '
    db 4, 'i', 'v', 'e', ' '
    db 5, 'l', 'e', 's', 's', ' '
    db 4, 'e', 's', 't', ' '
    db 4, 'i', 'z', 'e', ' '
    db 2, 0xC2, 0xA0
    db 4, 'o', 'u', 's', ' '
    db 5, ' ', 't', 'h', 'e', ' '
    db 2, 'e', ' '
    db 0                            ; index 49: empty string (offset 0xD8)

align 2
br_xf_str_map:
    dw 0x00, 0x02, 0x05, 0x0E, 0x13, 0x16, 0x18, 0x1E, 0x23, 0x25
    dw 0x2A, 0x2D, 0x2F, 0x32, 0x34, 0x3A, 0x3E, 0x45, 0x47, 0x4E
    dw 0x55, 0x5A, 0x5C, 0x63, 0x68, 0x6D, 0x72, 0x77, 0x7A, 0x7C
    dw 0x80, 0x83, 0x88, 0x8C, 0x8E, 0x91, 0x97, 0x9F, 0xA5, 0xA9
    dw 0xAD, 0xB2, 0xB7, 0xBD, 0xC2, 0xC7, 0xCA, 0xCF, 0xD5, 0xD8

; Transform op codes:
;   0 = IDENTITY, 1..9 = OMIT_LAST_1..9, 10 = UPPERCASE_FIRST,
;   11 = UPPERCASE_ALL, 12..20 = OMIT_FIRST_1..9
%define XF_ID       0
%define XF_OL1      1
%define XF_OL2      2
%define XF_OL3      3
%define XF_OL4      4
%define XF_OL5      5
%define XF_OL6      6
%define XF_OL7      7
%define XF_OL8      8
%define XF_OL9      9
%define XF_UC1      10
%define XF_UCA      11
%define XF_OF1      12
%define XF_OF2      13
%define XF_OF3      14
%define XF_OF4      15
%define XF_OF5      16
%define XF_OF6      17
%define XF_OF7      18
%define XF_OF8      19
%define XF_OF9      20

; RFC 7932 Appendix B: All 121 transforms (prefix_id, op, suffix_id)
br_xf_table:
    db 49, XF_ID,  49,  49, XF_ID,   0,   0, XF_ID,   0,  49, XF_OF1, 49
    db 49, XF_UC1,  0,  49, XF_ID,  47,   0, XF_ID,  49,   4, XF_ID,   0
    db 49, XF_ID,   3,  49, XF_UC1, 49,  49, XF_ID,   6,  49, XF_OF2, 49
    db 49, XF_OL1, 49,   1, XF_ID,   0,  49, XF_ID,   1,   0, XF_UC1,  0
    db 49, XF_ID,   7,  49, XF_ID,   9,  48, XF_ID,   0,  49, XF_ID,   8
    db 49, XF_ID,   5,  49, XF_ID,  10,  49, XF_ID,  11,  49, XF_OL3, 49
    db 49, XF_ID,  13,  49, XF_ID,  14,  49, XF_OF3, 49,  49, XF_OL2, 49
    db 49, XF_ID,  15,  49, XF_ID,  16,   0, XF_UC1, 49,  49, XF_ID,  12
    db  5, XF_ID,  49,   0, XF_ID,   1,  49, XF_OF4, 49,  49, XF_ID,  18
    db 49, XF_ID,  17,  49, XF_ID,  19,  49, XF_ID,  20,  49, XF_OF5, 49
    db 49, XF_OF6, 49,  47, XF_ID,  49,  49, XF_OL4, 49,  49, XF_ID,  22
    db 49, XF_UCA, 49,  49, XF_ID,  23,  49, XF_ID,  24,  49, XF_ID,  25
    db 49, XF_OL7, 49,  49, XF_OL1, 26,  49, XF_ID,  27,  49, XF_ID,  28
    db  0, XF_ID,  12,  49, XF_ID,  29,  49, XF_OF9, 49,  49, XF_OF7, 49
    db 49, XF_OL6, 49,  49, XF_ID,  21,  49, XF_UC1,  1,  49, XF_OL8, 49
    db 49, XF_ID,  31,  49, XF_ID,  32,  47, XF_ID,   3,  49, XF_OL5, 49
    db 49, XF_OL9, 49,   0, XF_UC1,  1,  49, XF_UC1,  8,   5, XF_ID,  21
    db 49, XF_UCA,  0,  49, XF_UC1, 10,  49, XF_ID,  30,   0, XF_ID,   5
    db 35, XF_ID,  49,  47, XF_ID,   2,  49, XF_UC1, 17,  49, XF_ID,  36
    db 49, XF_ID,  33,   5, XF_ID,   0,  49, XF_UC1, 21,  49, XF_UC1,  5
    db 49, XF_ID,  37,   0, XF_ID,  30,  49, XF_ID,  38,   0, XF_UCA,  0
    db 49, XF_ID,  39,   0, XF_UCA, 49,  49, XF_ID,  34,  49, XF_UCA,  8
    db 49, XF_UC1, 12,   0, XF_ID,  21,  49, XF_ID,  40,   0, XF_UC1, 12
    db 49, XF_ID,  41,  49, XF_ID,  42,  49, XF_UCA, 17,  49, XF_ID,  43
    db  0, XF_UC1,  5,  49, XF_UCA, 10,   0, XF_ID,  34,  49, XF_UC1, 33
    db 49, XF_ID,  44,  49, XF_UCA,  5,  45, XF_ID,  49,   0, XF_ID,  33
    db 49, XF_UC1, 30,  49, XF_UCA, 30,  49, XF_ID,  46,  49, XF_UCA,  1
    db 49, XF_UC1, 34,   0, XF_UC1, 33,   0, XF_UCA, 30,   0, XF_UCA,  1
    db 49, XF_UCA, 33,  49, XF_UCA, 21,  49, XF_UCA, 12,   0, XF_UCA,  5
    db 49, XF_UCA, 34,   0, XF_UCA, 12,   0, XF_UC1, 30,   0, XF_UCA, 34
    db  0, XF_UC1, 34

section .bss
align 8
g_brotli_dict_ptr:  resq 1

section .text

global brotli_decompress

; ----------------------------------------------------------------------------
; Internal: br_init_dict() -> rax = dict_ptr or 0 on error
; Lazily inflates RFC 7932 static dictionary into a 122,880-byte mmap on first use.
; ----------------------------------------------------------------------------
br_init_dict:
    mov rax, [rel g_brotli_dict_ptr]
    test rax, rax
    jnz .ready
    push rbx
    sub rsp, 16                     ; [0]=out_len, 16-byte aligned
    mov edi, BR_DICT_ALLOC_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov rbx, rax
    lea rdi, [rel brotli_dict_z]
    mov esi, brotli_dict_z_len
    mov rdx, rbx
    mov ecx, BR_DICT_ALLOC_SIZE
    lea r8, [rsp]
    call inflate_raw
    test rax, rax
    jnz .fail_free
    cmp qword [rsp], BR_DICT_RAW_SIZE
    jne .fail_free
    mov [rel g_brotli_dict_ptr], rbx
    mov rax, rbx
    add rsp, 16
    pop rbx
.ready:
    ret
.fail_free:
    mov rdi, rbx
    mov esi, BR_DICT_ALLOC_SIZE
    call mem_free_pages
.fail:
    xor eax, eax
    add rsp, 16
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: br_read_bits(rdi=st, esi=nbits) -> rax = value (0..2^nbits-1) or -1
; Reads 0..24 bits LSB-first. Maintains invariant 0 <= bitcnt <= 7.
; Preserves rdi and callee-saved registers.
; ----------------------------------------------------------------------------
br_read_bits:
    test esi, esi
    jz .zero
    mov ecx, [rdi + BR_BITCNT]
    mov r8, [rdi + BR_BITBUF]
.refill:
    cmp ecx, esi
    jae .have
    mov r9, [rdi + BR_SRC_POS]
    cmp r9, [rdi + BR_SRC_LEN]
    jae .eof
    mov r10, [rdi + BR_SRC_PTR]
    movzx eax, byte [r10 + r9]
    inc r9
    mov [rdi + BR_SRC_POS], r9
    shl rax, cl
    or r8, rax
    add ecx, 8
    jmp .refill
.have:
    xchg ecx, esi                   ; cl = nbits, esi = bitcnt
    mov r9d, 1
    shl r9d, cl
    dec r9d
    mov rax, r8
    and eax, r9d
    shr r8, cl
    sub esi, ecx
    mov [rdi + BR_BITBUF], r8
    mov [rdi + BR_BITCNT], esi
    ret
.zero:
    xor eax, eax
    ret
.eof:
    mov rax, -1
    ret

; ----------------------------------------------------------------------------
; Internal: br_read_varint256(rdi=st) -> rax = 1..256 or -1
; Decodes RFC 7932 NBLTYPES / NTREES variable-length integer (1..256).
; ----------------------------------------------------------------------------
br_read_varint256:
    push rbx
    mov rbx, rdi
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jz .one
    mov rdi, rbx
    mov esi, 3
    call br_read_bits
    test rax, rax
    js .err
    mov ecx, eax                    ; n = 0..7
    mov eax, 1
    shl eax, cl
    inc eax                         ; 1 + (1 << n)
    push rax
    mov rdi, rbx
    mov esi, ecx
    call br_read_bits
    pop rdx
    test rax, rax
    js .err
    add rax, rdx
    pop rbx
    ret
.one:
    mov eax, 1
    pop rbx
    ret
.err:
    mov rax, -1
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: br_huff_build(rdi=tree, rsi=lengths, edx=num_syms) -> rax (0 ok, -1 err)
; Builds canonical Huffman tree: word count[16] + word symbol[N].
; Note: count[0] is left 0 here (only set to 1 for 0-bit single-symbol trees).
; ----------------------------------------------------------------------------
br_huff_build:
    sub rsp, 40                     ; word offs[16] (32B) + 8B align
    xor eax, eax
    mov [rdi + 0], rax
    mov [rdi + 8], rax
    mov [rdi + 16], rax
    mov [rdi + 24], rax

    ; Count non-zero code lengths (1..15)
    xor ecx, ecx
.cnt_lp:
    cmp ecx, edx
    jae .cnt_done
    movzx eax, byte [rsi + rcx]
    test eax, eax
    jz .cnt_next
    cmp eax, 15
    ja .err
    inc word [rdi + rax*2]
.cnt_next:
    inc ecx
    jmp .cnt_lp

.cnt_done:
    ; Verify not oversubscribed
    mov eax, 1
    mov ecx, 1
.ov_lp:
    shl eax, 1
    movzx r8d, word [rdi + rcx*2]
    sub eax, r8d
    js .err
    inc ecx
    cmp ecx, 15
    jbe .ov_lp

    ; Compute per-length symbol offsets
    mov word [rsp + 2], 0
    mov ecx, 1
.off_lp:
    movzx eax, word [rsp + rcx*2]
    add ax, word [rdi + rcx*2]
    mov word [rsp + rcx*2 + 2], ax
    inc ecx
    cmp ecx, 14
    jbe .off_lp

    ; Populate symbol[] sorted by (length, symbol)
    xor ecx, ecx
.sym_lp:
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
    jmp .sym_lp
.ok:
    xor eax, eax
    add rsp, 40
    ret
.err:
    mov rax, -1
    add rsp, 40
    ret

; ----------------------------------------------------------------------------
; Internal: br_huff_decode(rdi=st, rsi=tree) -> rax = symbol or -1 on error
; Handles 0-bit single-symbol trees (count[0]==1) and canonical 1..15-bit trees.
; Preserves rdi and callee-saved registers.
; ----------------------------------------------------------------------------
br_huff_decode:
    cmp word [rsi], 1
    je .single_sym
    mov r8, [rdi + BR_BITBUF]
    mov ecx, [rdi + BR_BITCNT]
    xor r9d, r9d                    ; d = code - first
    xor r11d, r11d                  ; symbol table index
    mov edx, 1                      ; bit length 1..15
.loop:
    test ecx, ecx
    jnz .have_bit
    mov rax, [rdi + BR_SRC_POS]
    cmp rax, [rdi + BR_SRC_LEN]
    jae .err
    mov r10, [rdi + BR_SRC_PTR]
    movzx r8d, byte [r10 + rax]
    inc rax
    mov [rdi + BR_SRC_POS], rax
    mov ecx, 8
.have_bit:
    mov eax, r8d
    and eax, 1
    shr r8, 1
    dec ecx
    shl r9d, 1
    or r9d, eax
    movzx eax, word [rsi + rdx*2]   ; count[len]
    cmp r9d, eax
    jl .found
    sub r9d, eax
    add r11d, eax
    inc edx
    cmp edx, 15
    jbe .loop
.err:
    mov rax, -1
    ret
.found:
    mov [rdi + BR_BITBUF], r8
    mov [rdi + BR_BITCNT], ecx
    add r11d, r9d
    movzx eax, word [rsi + 32 + r11*2]
    ret
.single_sym:
    movzx eax, word [rsi + 32]
    ret

; ----------------------------------------------------------------------------
; Internal: br_read_cl_sym(rdi=st) -> rax = 0..5 or -1
; Decodes one symbol from the fixed RFC 7932 Section 3.5 CL-CL prefix code
; (lengths {2, 4, 3, 2, 2, 4} -> 00:0, 01:3, 10:4, 110:2, 1110:1, 1111:5).
; ----------------------------------------------------------------------------
br_read_cl_sym:
    push rbx
    mov rbx, rdi
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jnz .b0_1
    ; b0 == 0 -> read b1 (0->0, 1->3)
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jz .ret0
    mov eax, 3
    pop rbx
    ret
.ret0:
    xor eax, eax
    pop rbx
    ret
.b0_1:
    ; b0 == 1 -> read b1 (0->4, 1->read b2)
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jz .ret4
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jz .ret2
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .err
    jz .ret1
    mov eax, 5
    pop rbx
    ret
.ret4:
    mov eax, 4
    pop rbx
    ret
.ret2:
    mov eax, 2
    pop rbx
    ret
.ret1:
    mov eax, 1
    pop rbx
    ret
.err:
    mov rax, -1
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: br_read_prefix_code(rdi=st, rsi=tree_dst, edx=alphabet_size) -> rax
; Decodes a simple or complex RFC 7932 prefix code into tree_dst.
; Returns 0 on success, -1 on error.
; ----------------------------------------------------------------------------
br_read_prefix_code:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    ; Locals:
    ; [rsp + 0]  = cl_lengths[18] (bytes 0..17)
    ; [rsp + 24] = simple syms[4] (4 * dword: 24..39)
    ; [rsp + 40] = repeat (dword)
    ; [rsp + 44] = repeat_code_len (dword)
    ; [rsp + 48] = prev_code_len (dword)
    ; [rsp + 52] = space (dword)
    ; [rsp + 56] = tmp / nsym (dword)

    mov rbx, rdi                    ; st
    mov r12, rsi                    ; tree_dst
    mov r13d, edx                   ; alphabet_size

    test r13d, r13d
    jz .fail
    cmp r13d, 1024
    ja .fail

    ; Zero temporary lengths array in arena
    mov r14, [rbx + BR_ARENA]
    lea rdi, [r14 + AR_TMP_LENS]
    mov esi, r13d
    call mem_zero

    ; Read HSKIP (2 bits)
    mov rdi, rbx
    mov esi, 2
    call br_read_bits
    test rax, rax
    js .fail
    cmp eax, 1
    je .simple_code

    ; ========================================================================
    ; Complex Prefix Code (HSKIP = 0, 2, or 3)
    ; ========================================================================
    mov r15d, eax                   ; i = HSKIP
    ; Zero cl_lengths[0..17]
    xor eax, eax
    mov [rsp + 0], rax
    mov [rsp + 8], rax
    mov word [rsp + 16], 0

    mov dword [rsp + 52], 32        ; space = 32
    mov dword [rsp + 56], 0         ; num_cl_syms = 0
    mov dword [rsp + 40], 0         ; last_cl_sym = 0

.cl_read_lp:
    cmp r15d, 18
    jae .cl_read_done
    cmp dword [rsp + 52], 0
    jle .cl_read_done
    mov rdi, rbx
    call br_read_cl_sym
    test rax, rax
    js .fail
    lea rcx, [rel br_cl_order]
    movzx edx, byte [rcx + r15]     ; cl_sym = br_cl_order[i]
    mov [rsp + rdx], al
    test eax, eax
    jz .cl_read_next
    mov ecx, eax
    mov r8d, 32
    shr r8d, cl
    sub [rsp + 52], r8d             ; space -= (32 >> v)
    inc dword [rsp + 56]            ; num_cl_syms++
    mov [rsp + 40], edx             ; remember last non-zero cl_sym
.cl_read_next:
    inc r15d
    jmp .cl_read_lp

.cl_read_done:
    ; Valid iff (num_cl_syms == 1 && space >= 0) OR (num_cl_syms >= 2 && space == 0)
    cmp dword [rsp + 56], 1
    je .cl_single
    cmp dword [rsp + 52], 0
    jne .fail
    lea rdi, [r14 + AR_CL_TREE]
    mov rsi, rsp
    mov edx, 18
    call br_huff_build
    test rax, rax
    js .fail
    jmp .dec_sym_lens

.cl_single:
    ; Single CL symbol -> 0-bit tree
    lea rdi, [r14 + AR_CL_TREE]
    xor eax, eax
    mov [rdi + 0], rax
    mov [rdi + 8], rax
    mov [rdi + 16], rax
    mov [rdi + 24], rax
    mov word [rdi + 0], 1
    mov eax, [rsp + 40]
    mov [rdi + 32], ax

.dec_sym_lens:
    xor r15d, r15d                  ; symbol = 0
    mov dword [rsp + 48], 8         ; prev_code_len = 8 (RFC 7932 3.5)
    mov dword [rsp + 40], 0         ; repeat = 0
    mov dword [rsp + 44], 0         ; repeat_code_len = 0
    mov dword [rsp + 52], 32768     ; space = 32768

.slen_lp:
    cmp r15d, r13d
    jae .slen_done
    cmp dword [rsp + 52], 0
    jle .slen_done

    mov rdi, rbx
    lea rsi, [r14 + AR_CL_TREE]
    call br_huff_decode
    test rax, rax
    js .fail
    cmp eax, 16
    jae .slen_rep

    ; Literal code length 0..15
    mov dword [rsp + 40], 0         ; repeat = 0
    mov [r14 + AR_TMP_LENS + r15], al
    inc r15d
    test eax, eax
    jz .slen_lp
    mov [rsp + 48], eax             ; prev_code_len = code_len
    mov ecx, eax
    mov edx, 32768
    shr edx, cl
    sub [rsp + 52], edx
    jmp .slen_lp

.slen_rep:
    ; code_len == 16 (repeat prev_code_len, 2 extra bits) or 17 (repeat 0, 3 extra bits)
    mov ecx, eax
    sub ecx, 14                     ; extra_bits = 2 or 3
    xor edx, edx                    ; new_len = 0
    cmp eax, 16
    jne .rep_got_len
    mov edx, [rsp + 48]             ; new_len = prev_code_len
.rep_got_len:
    cmp [rsp + 44], edx
    je .rep_same
    mov dword [rsp + 40], 0         ; repeat = 0
    mov [rsp + 44], edx             ; repeat_code_len = new_len
.rep_same:
    mov r8d, [rsp + 40]             ; old_repeat
    mov r9d, r8d                    ; repeat
    test r9d, r9d
    jz .rep_read
    sub r9d, 2
    shl r9d, cl                     ; (repeat - 2) << extra_bits
.rep_read:
    push r8
    push r9
    mov rdi, rbx
    mov esi, ecx
    call br_read_bits
    pop r9
    pop r8
    test rax, rax
    js .fail
    add r9d, eax
    add r9d, 3                      ; repeat += read_bits(extra) + 3
    mov [rsp + 40], r9d
    sub r9d, r8d                    ; repeat_delta = repeat - old_repeat
    jle .fail
    lea eax, [r15d + r9d]
    cmp eax, r13d
    ja .fail

    mov edx, [rsp + 44]             ; repeat_code_len
    test edx, edx
    jz .rep_zeros
    ; Fill repeat_delta copies of repeat_code_len & subtract from space
    mov ecx, edx
    mov eax, 32768
    shr eax, cl
    imul eax, r9d
    sub [rsp + 52], eax
.rep_fill_lp:
    mov [r14 + AR_TMP_LENS + r15], dl
    inc r15d
    dec r9d
    jnz .rep_fill_lp
    jmp .slen_lp

.rep_zeros:
    add r15d, r9d                   ; AR_TMP_LENS already zero-initialized
    jmp .slen_lp

.slen_done:
    cmp dword [rsp + 52], 0
    jne .fail
    mov rdi, r12
    lea rsi, [r14 + AR_TMP_LENS]
    mov edx, r13d
    call br_huff_build
    test rax, rax
    js .fail
    jmp .ok

    ; ========================================================================
    ; Simple Prefix Code (HSKIP == 1)
    ; ========================================================================
.simple_code:
    mov rdi, rbx
    mov esi, 2
    call br_read_bits
    test rax, rax
    js .fail
    inc eax                         ; nsym = 1..4
    mov [rsp + 56], eax

    ; alphabet_bits = (alphabet_size <= 1) ? 0 : bsr(alphabet_size - 1) + 1
    xor r15d, r15d
    cmp r13d, 1
    jbe .got_abits
    lea eax, [r13d - 1]
    bsr r15d, eax
    inc r15d
.got_abits:
    ; Read nsym symbols of alphabet_bits bits each
    xor ecx, ecx
.sread_lp:
    cmp ecx, [rsp + 56]
    jae .sread_done
    push rcx
    mov rdi, rbx
    mov esi, r15d
    call br_read_bits
    pop rcx
    test rax, rax
    js .fail
    cmp eax, r13d
    jae .fail
    mov [rsp + 24 + rcx*4], eax
    ; Verify symbols are distinct
    xor edx, edx
.sdup_lp:
    cmp edx, ecx
    jae .sread_next
    cmp [rsp + 24 + rdx*4], eax
    je .fail
    inc edx
    jmp .sdup_lp
.sread_next:
    inc ecx
    jmp .sread_lp

.sread_done:
    mov eax, [rsp + 56]
    cmp eax, 1
    je .simp_1
    cmp eax, 2
    je .simp_2
    cmp eax, 3
    je .simp_3

    ; nsym == 4: read 1-bit tree_select
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jnz .simp_4_1233
    ; tree_select == 0: lengths {2, 2, 2, 2}
    mov eax, [rsp + 24]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    mov eax, [rsp + 28]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    mov eax, [rsp + 32]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    mov eax, [rsp + 36]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    jmp .simp_build
.simp_4_1233:
    ; tree_select == 1: lengths {1, 2, 3, 3}
    mov eax, [rsp + 24]
    mov byte [r14 + AR_TMP_LENS + rax], 1
    mov eax, [rsp + 28]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    mov eax, [rsp + 32]
    mov byte [r14 + AR_TMP_LENS + rax], 3
    mov eax, [rsp + 36]
    mov byte [r14 + AR_TMP_LENS + rax], 3
    jmp .simp_build

.simp_1:
    xor eax, eax
    mov [r12 + 0], rax
    mov [r12 + 8], rax
    mov [r12 + 16], rax
    mov [r12 + 24], rax
    mov word [r12 + 0], 1           ; 0-bit single-symbol tree
    mov eax, [rsp + 24]
    mov [r12 + 32], ax
    jmp .ok

.simp_2:
    mov eax, [rsp + 24]
    mov byte [r14 + AR_TMP_LENS + rax], 1
    mov eax, [rsp + 28]
    mov byte [r14 + AR_TMP_LENS + rax], 1
    jmp .simp_build

.simp_3:
    mov eax, [rsp + 24]
    mov byte [r14 + AR_TMP_LENS + rax], 1
    mov eax, [rsp + 28]
    mov byte [r14 + AR_TMP_LENS + rax], 2
    mov eax, [rsp + 32]
    mov byte [r14 + AR_TMP_LENS + rax], 2

.simp_build:
    mov rdi, r12
    lea rsi, [r14 + AR_TMP_LENS]
    mov edx, r13d
    call br_huff_build
    test rax, rax
    js .fail

.ok:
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

; ----------------------------------------------------------------------------
; Internal: br_decode_context_map(rdi=st, rsi=map_dst, edx=map_size, ecx=num_trees)
; -> rax (0 ok, -1 err)
; RFC 7932 Section 7.3 context map with RLE-zeros and optional inverse MTF.
; ----------------------------------------------------------------------------
br_decode_context_map:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 264                    ; 256B mtf[256] + 8B align

    mov rbx, rdi                    ; st
    mov r12, rsi                    ; map_dst
    mov r13d, edx                   ; map_size
    mov r14d, ecx                   ; num_trees

    cmp r14d, 1
    ja .decode
    mov rdi, r12
    mov esi, r13d
    call mem_zero
    xor eax, eax
    jmp .ret

.decode:
    ; Read use_rle (1 bit) -> max_rle = 0 or 1..16
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    xor r15d, r15d                  ; max_rle = 0
    test eax, eax
    jz .read_tree
    mov rdi, rbx
    mov esi, 4
    call br_read_bits
    test rax, rax
    js .fail
    lea r15d, [eax + 1]             ; max_rle = 1..16

.read_tree:
    mov rdi, rbx
    mov rsi, [rbx + BR_ARENA]
    add rsi, AR_CMAP_TREE
    lea edx, [r14d + r15d]          ; alphabet_size = num_trees + max_rle
    call br_read_prefix_code
    test rax, rax
    js .fail

    ; Decode map_size entries
    xor r14d, r14d                  ; i = 0
.map_lp:
    cmp r14d, r13d
    jae .chk_imtf
    mov rdi, rbx
    mov rsi, [rbx + BR_ARENA]
    add rsi, AR_CMAP_TREE
    call br_huff_decode
    test rax, rax
    js .fail
    test eax, eax
    jz .emit_zero
    cmp eax, r15d
    jbe .emit_rle
    sub eax, r15d
    mov [r12 + r14], al
    inc r14d
    jmp .map_lp

.emit_zero:
    mov byte [r12 + r14], 0
    inc r14d
    jmp .map_lp

.emit_rle:
    ; reps = (1 << code) + read_bits(code)
    mov ecx, eax
    mov edx, 1
    shl edx, cl
    push rdx
    mov rdi, rbx
    mov esi, ecx
    call br_read_bits
    pop rdx
    test rax, rax
    js .fail
    add eax, edx                    ; reps
    lea ecx, [r14d + eax]
    cmp ecx, r13d
    ja .fail
.rle_fill:
    mov byte [r12 + r14], 0
    inc r14d
    dec eax
    jnz .rle_fill
    jmp .map_lp

.chk_imtf:
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jz .ok

    ; Inverse Move-To-Front Transform
    xor ecx, ecx
.mtf_init:
    mov [rsp + rcx], cl
    inc ecx
    cmp ecx, 256
    jb .mtf_init

    xor r14d, r14d
.mtf_lp:
    cmp r14d, r13d
    jae .ok
    movzx ecx, byte [r12 + r14]     ; idx
    movzx eax, byte [rsp + rcx]     ; val = mtf[idx]
    mov [r12 + r14], al
    test ecx, ecx
    jz .mtf_next
.mtf_shift:
    mov dl, [rsp + rcx - 1]
    mov [rsp + rcx], dl
    dec ecx
    jnz .mtf_shift
    mov [rsp], al
.mtf_next:
    inc r14d
    jmp .mtf_lp

.ok:
    xor eax, eax
    jmp .ret
.fail:
    mov rax, -1
.ret:
    add rsp, 264
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; ----------------------------------------------------------------------------
; Internal: br_read_block_len(rdi=st, rsi=bltree) -> rax = block_len or -1
; ----------------------------------------------------------------------------
br_read_block_len:
    push rbx
    mov rbx, rdi
    call br_huff_decode
    test rax, rax
    js .err
    cmp eax, 26
    jae .err
    lea rcx, [rel br_blen_base]
    mov edx, [rcx + rax*4]
    lea rcx, [rel br_blen_extra]
    movzx esi, byte [rcx + rax]
    push rdx
    mov rdi, rbx
    call br_read_bits
    pop rdx
    test rax, rax
    js .err
    add rax, rdx
    pop rbx
    ret
.err:
    mov rax, -1
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: br_switch_block(rdi=st, esi=cat) -> rax (0 ok, -1 err)
; cat: 0=Literals, 1=Insert&Copy, 2=Distances.
; ----------------------------------------------------------------------------
br_switch_block:
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12d, esi
    mov r13, [rbx + BR_ARENA]

    ; Compute btype_tree = AR_BTREE_L + cat * BR_BTREE_STRIDE
    imul rax, r12, BR_BTREE_STRIDE
    lea rsi, [r13 + AR_BTREE_L + rax]
    mov rdi, rbx
    call br_huff_decode
    test rax, rax
    js .err

    mov ecx, [rbx + BR_BTYPE + r12*4]
    mov edx, [rbx + BR_BTYPE_PREV + r12*4]
    test eax, eax
    jz .use_prev
    cmp eax, 1
    je .use_next
    sub eax, 2
    jmp .set_type
.use_prev:
    mov eax, edx
    jmp .set_type
.use_next:
    lea eax, [ecx + 1]
    cmp eax, [rbx + BR_NBLTYPES + r12*4]
    jb .set_type
    xor eax, eax
.set_type:
    cmp eax, [rbx + BR_NBLTYPES + r12*4]
    jae .err
    mov [rbx + BR_BTYPE_PREV + r12*4], ecx
    mov [rbx + BR_BTYPE + r12*4], eax

    ; Decode next block length
    imul rax, r12, BR_BLTREE_STRIDE
    lea rsi, [r13 + AR_BLTREE_L + rax]
    mov rdi, rbx
    call br_read_block_len
    test rax, rax
    js .err
    mov [rbx + BR_BLEN + r12*4], eax
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret

; ----------------------------------------------------------------------------
; Internal: br_ensure_out(rdi=st, rsi=need_bytes) -> rax (0 ok, -1 err)
; Ensures BR_DST_POS + need_bytes + 1 <= BR_DST_CAP by growing mmap buffer.
; ----------------------------------------------------------------------------
br_ensure_out:
    mov rax, [rdi + BR_DST_POS]
    add rax, rsi
    inc rax
    cmp rax, [rdi + BR_DST_CAP]
    jbe .ok_fast

    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rax                    ; required cap
    cmp r12, BR_MAX_OUT_CAP
    ja .err
    mov r13, [rbx + BR_DST_CAP]
    test r13, r13
    jnz .grow_lp
    mov r13d, BR_INIT_OUT_CAP
.grow_lp:
    cmp r13, r12
    jae .alloc
    shl r13, 1
    cmp r13, BR_MAX_OUT_CAP
    jbe .grow_lp
    mov r13, BR_MAX_OUT_CAP
.alloc:
    add r13, 4095
    and r13, ~4095
    mov rdi, r13
    call mem_alloc_pages
    test rax, rax
    jz .err
    mov r8, [rbx + BR_DST_PTR]
    test r8, r8
    jz .set_new
    push rax
    mov rdi, rax
    mov rsi, r8
    mov rdx, [rbx + BR_DST_POS]
    call mem_copy
    mov rdi, [rbx + BR_DST_PTR]
    mov rsi, [rbx + BR_DST_CAP]
    call mem_free_pages
    pop rax
.set_new:
    mov [rbx + BR_DST_PTR], rax
    mov [rbx + BR_DST_CAP], r13
    xor eax, eax
    pop r13
    pop r12
    pop rbx
    ret
.err:
    mov rax, -1
    pop r13
    pop r12
    pop rbx
    ret
.ok_fast:
    xor eax, eax
    ret

; ----------------------------------------------------------------------------
; Internal: br_uppercase_char(rdi=ptr, esi=rem_len) -> eax = bytes_stepped (1..3)
; RFC 7932 Appendix B UTF-8 ToUpperCase helper.
; ----------------------------------------------------------------------------
br_uppercase_char:
    movzx eax, byte [rdi]
    cmp eax, 0xC0
    jae .utf8
    cmp eax, 'a'
    jb .ret1
    cmp eax, 'z'
    ja .ret1
    xor byte [rdi], 32
.ret1:
    mov eax, 1
    ret
.utf8:
    cmp eax, 0xE0
    jae .utf8_3
    cmp esi, 2
    jb .ret1
    xor byte [rdi + 1], 32
    mov eax, 2
    ret
.utf8_3:
    cmp esi, 3
    jb .ret_rem
    xor byte [rdi + 2], 5
    mov eax, 3
    ret
.ret_rem:
    mov eax, esi
    ret

; ----------------------------------------------------------------------------
; Internal: br_apply_transform(rdi=dst, rsi=word_ptr, edx=word_len, ecx=xf_id)
; -> rax = bytes written
; Applies RFC 7932 Appendix B dictionary word transform (xf_id in 0..120).
; ----------------------------------------------------------------------------
br_apply_transform:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov rbx, rdi                    ; dst
    mov r12, rsi                    ; word_ptr
    mov r13d, edx                   ; word_len
    imul eax, ecx, 3
    lea r8, [rel br_xf_table]
    movzx r9d, byte [r8 + rax + 0]  ; prefix_id
    movzx r14d, byte [r8 + rax + 1] ; op
    movzx r15d, byte [r8 + rax + 2] ; suffix_id

    ; 1. Emit prefix
    lea r10, [rel br_xf_str_map]
    movzx eax, word [r10 + r9*2]
    lea r11, [rel br_xf_strings]
    add r11, rax
    movzx ecx, byte [r11]           ; prefix_len
    inc r11
    xor r8d, r8d                    ; out_idx = 0
    test ecx, ecx
    jz .do_word
.pfx_lp:
    mov al, [r11]
    mov [rbx + r8], al
    inc r11
    inc r8
    dec ecx
    jnz .pfx_lp

    ; 2. Apply OMIT_LAST / OMIT_FIRST and emit word
.do_word:
    cmp r14d, XF_OL9
    ja .chk_of
    sub r13d, r14d                  ; OMIT_LAST_0..9 (0 = IDENTITY)
    jmp .copy_word
.chk_of:
    cmp r14d, XF_OF1
    jb .copy_word
    lea eax, [r14d - XF_OF1 + 1]    ; skip = 1..9
    add r12, rax
    sub r13d, eax
.copy_word:
    mov r9, r8                      ; word_dst_start
    test r13d, r13d
    jle .do_suffix
    xor ecx, ecx
.wcp_lp:
    mov al, [r12 + rcx]
    mov [rbx + r8], al
    inc r8
    inc ecx
    cmp ecx, r13d
    jb .wcp_lp

    ; 3. Optional UPPERCASE_FIRST / UPPERCASE_ALL
    cmp r14d, XF_UC1
    jne .chk_uca
    lea rdi, [rbx + r9]
    mov esi, r13d
    call br_uppercase_char
    jmp .do_suffix
.chk_uca:
    cmp r14d, XF_UCA
    jne .do_suffix
    lea r12, [rbx + r9]
.uca_lp:
    test r13d, r13d
    jle .do_suffix
    mov rdi, r12
    mov esi, r13d
    call br_uppercase_char
    add r12, rax
    sub r13d, eax
    jmp .uca_lp

    ; 4. Emit suffix
.do_suffix:
    lea r10, [rel br_xf_str_map]
    movzx eax, word [r10 + r15*2]
    lea r11, [rel br_xf_strings]
    add r11, rax
    movzx ecx, byte [r11]           ; suffix_len
    inc r11
    test ecx, ecx
    jz .done
.sfx_lp:
    mov al, [r11]
    mov [rbx + r8], al
    inc r11
    inc r8
    dec ecx
    jnz .sfx_lp

.done:
    mov rax, r8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

; ============================================================================
; brotli_decompress(rdi=src_ptr, rsi=src_len, rdx=dst_ptr_out, rcx=dst_len_out,
;                   r8=dst_cap_out) -> rax = 0 ok, -1 err
; ============================================================================
brotli_decompress:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, BR_STATE_SIZE + 40     ; 40 + 264 = 304 (16-byte aligned)

    ; Save output pointers at [rbp - 48, -56, -64]
    mov [rbp - 48], rdx             ; dst_ptr_out
    mov [rbp - 56], rcx             ; dst_len_out
    mov [rbp - 64], r8              ; dst_cap_out

    ; Clear caller outputs on entry
    test rdx, rdx
    jz .clr_l
    mov qword [rdx], 0
.clr_l:
    test rcx, rcx
    jz .clr_c
    mov qword [rcx], 0
.clr_c:
    test r8, r8
    jz .chk_args
    mov qword [r8], 0

.chk_args:
    mov rbx, rsp                    ; rbx = BrotliState*
    mov qword [rbx + BR_DST_PTR], 0
    mov qword [rbx + BR_DST_CAP], 0
    mov qword [rbx + BR_ARENA], 0

    test rdi, rdi
    jz .fail
    test rsi, rsi
    jz .fail

    mov [rbx + BR_SRC_PTR], rdi
    mov [rbx + BR_SRC_LEN], rsi
    mov qword [rbx + BR_SRC_POS], 0
    mov qword [rbx + BR_BITBUF], 0
    mov dword [rbx + BR_BITCNT], 0
    mov qword [rbx + BR_DST_POS], 0

    ; Initialize distance ring buffer (RFC 7932 Section 4: {16, 15, 11, 4})
    mov dword [rbx + BR_DIST_RB + 0], 16
    mov dword [rbx + BR_DIST_RB + 4], 15
    mov dword [rbx + BR_DIST_RB + 8], 11
    mov dword [rbx + BR_DIST_RB + 12], 4
    mov dword [rbx + BR_DIST_RB_IDX], 0

    ; Lazily inflate RFC 7932 static dictionary on first call
    call br_init_dict
    test rax, rax
    jz .fail

    ; Allocate 1 MB demand-paged scratch arena
    mov edi, BR_ARENA_SIZE
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + BR_ARENA], rax

    ; Allocate initial output buffer (max(64 KB, round_up(src_len * 4)), capped at 4 MB)
    mov rax, [rbx + BR_SRC_LEN]
    shl rax, 2
    cmp rax, BR_INIT_OUT_CAP
    jae .init_cap_hi
    mov eax, BR_INIT_OUT_CAP
.init_cap_hi:
    cmp rax, (4 * 1024 * 1024)
    jbe .init_cap_align
    mov eax, (4 * 1024 * 1024)
.init_cap_align:
    add rax, 4095
    and rax, ~4095
    mov r12, rax
    mov rdi, r12
    call mem_alloc_pages
    test rax, rax
    jz .fail
    mov [rbx + BR_DST_PTR], rax
    mov [rbx + BR_DST_CAP], r12

    ; ========================================================================
    ; 1. Stream Header: Decode WBITS (10..24) per RFC 7932 Section 9.1
    ; ========================================================================
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    jz .wbits_16
    mov rdi, rbx
    mov esi, 3
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jnz .wbits_18_24
    mov rdi, rbx
    mov esi, 3
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jz .wbits_17
    cmp eax, 1
    je .fail                        ; reserved in RFC 7932
    add eax, 8                      ; 2..7 -> 10..15
    jmp .set_wbits
.wbits_16:
    mov eax, 16
    jmp .set_wbits
.wbits_17:
    mov eax, 17
    jmp .set_wbits
.wbits_18_24:
    add eax, 17                     ; 1..7 -> 18..24
.set_wbits:
    mov [rbx + BR_WBITS], eax
    mov ecx, eax
    mov rax, 1
    shl rax, cl
    sub rax, 16
    mov [rbx + BR_MAX_BWD], rax

    ; ========================================================================
    ; 2. Meta-Block Loop (RFC 7932 Section 9.2)
    ; ========================================================================
.meta_loop:
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    mov [rbx + BR_IS_LAST], eax
    test eax, eax
    jz .read_mnibbles

    ; ISLAST == 1: read ISLASTEMPTY
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jnz .stream_done

.read_mnibbles:
    mov rdi, rbx
    mov esi, 2
    call br_read_bits
    test rax, rax
    js .fail
    cmp eax, 3
    je .meta_skip_block

    ; Data meta-block: MLEN = read_bits((mnibbles_code + 4) * 4) + 1
    add eax, 4
    shl eax, 2                      ; 16, 20, or 24 bits
    mov rdi, rbx
    mov esi, eax
    call br_read_bits
    test rax, rax
    js .fail
    inc eax
    mov [rbx + BR_MLEN], eax
    mov dword [rbx + BR_META_WRITTEN], 0

    ; If ISLAST == 0, check ISUNCOMPRESSED
    cmp dword [rbx + BR_IS_LAST], 0
    jne .compressed_meta
    mov rdi, rbx
    mov esi, 1
    call br_read_bits
    test rax, rax
    js .fail
    test eax, eax
    jz .compressed_meta

    ; --- Uncompressed Meta-Block ---
    ; Align to next byte boundary (unused bits in current byte must be 0)
    mov qword [rbx + BR_BITBUF], 0
    mov dword [rbx + BR_BITCNT], 0
    mov r12d, [rbx + BR_MLEN]
    mov rax, [rbx + BR_SRC_POS]
    lea rcx, [rax + r12]
    cmp rcx, [rbx + BR_SRC_LEN]
    ja .fail
    mov rdi, rbx
    mov rsi, r12
    call br_ensure_out
    test rax, rax
    js .fail
    mov rdi, [rbx + BR_DST_PTR]
    add rdi, [rbx + BR_DST_POS]
    mov rsi, [rbx + BR_SRC_PTR]
    add rsi, [rbx + BR_SRC_POS]
    mov rdx, r12
    call mem_copy
    add [rbx + BR_SRC_POS], r12
    add [rbx + BR_DST_POS], r12
    jmp .meta_next

    ; --- Metadata Block (MNIBBLES == 3) ---
.meta_skip_block:
    mov rdi, rbx
    mov esi, 1
    call br_read_bits               ; reserved bit (must be 0)
    test rax, rax
    jnz .fail
    mov rdi, rbx
    mov esi, 2
    call br_read_bits               ; MSKIPBYTES (0..3)
    test rax, rax
    js .fail
    xor r12d, r12d                  ; skip_len = 0
    test eax, eax
    jz .meta_skip_align
    shl eax, 3                      ; 8, 16, or 24 bits
    mov rdi, rbx
    mov esi, eax
    call br_read_bits
    test rax, rax
    js .fail
    lea r12d, [eax + 1]
.meta_skip_align:
    mov qword [rbx + BR_BITBUF], 0
    mov dword [rbx + BR_BITCNT], 0
    mov rax, [rbx + BR_SRC_POS]
    add rax, r12
    cmp rax, [rbx + BR_SRC_LEN]
    ja .fail
    mov [rbx + BR_SRC_POS], rax
    jmp .meta_next

    ; ========================================================================
    ; 3. Compressed Meta-Block Header
    ; ========================================================================
.compressed_meta:
    mov r14, [rbx + BR_ARENA]

    ; Read NBLTYPES, BTYPE_TREE, BLEN_TREE, and initial BLEN for cat = 0 (L), 1 (I), 2 (D)
    xor r12d, r12d
.cat_hdr_lp:
    mov rdi, rbx
    call br_read_varint256
    test rax, rax
    js .fail
    mov [rbx + BR_NBLTYPES + r12*4], eax
    mov dword [rbx + BR_BTYPE + r12*4], 0
    mov dword [rbx + BR_BTYPE_PREV + r12*4], 1
    mov dword [rbx + BR_BLEN + r12*4], 0x01000000   ; infinity if NBLTYPES == 1
    cmp eax, 2
    jb .cat_hdr_next

    ; Read BTYPE_TREE[cat] (alphabet_size = NBLTYPES + 2)
    mov r13d, eax
    add r13d, 2
    imul rax, r12, BR_BTREE_STRIDE
    lea rsi, [r14 + AR_BTREE_L + rax]
    mov rdi, rbx
    mov edx, r13d
    call br_read_prefix_code
    test rax, rax
    js .fail

    ; Read BLEN_TREE[cat] (alphabet_size = 26)
    imul rax, r12, BR_BLTREE_STRIDE
    lea rsi, [r14 + AR_BLTREE_L + rax]
    mov rdi, rbx
    mov edx, 26
    call br_read_prefix_code
    test rax, rax
    js .fail

    ; Read initial BLEN[cat]
    imul rax, r12, BR_BLTREE_STRIDE
    lea rsi, [r14 + AR_BLTREE_L + rax]
    mov rdi, rbx
    call br_read_block_len
    test rax, rax
    js .fail
    mov [rbx + BR_BLEN + r12*4], eax

.cat_hdr_next:
    inc r12d
    cmp r12d, 3
    jb .cat_hdr_lp

    ; Distance parameters: NPOSTFIX (2b), NDIRECT (4b << NPOSTFIX)
    mov rdi, rbx
    mov esi, 2
    call br_read_bits
    test rax, rax
    js .fail
    mov [rbx + BR_NPOSTFIX], eax
    mov ecx, eax
    mov edx, 1
    shl edx, cl
    dec edx
    mov [rbx + BR_POSTFIX_MASK], edx

    mov rdi, rbx
    mov esi, 4
    call br_read_bits
    test rax, rax
    js .fail
    mov ecx, [rbx + BR_NPOSTFIX]
    shl eax, cl
    mov [rbx + BR_NDIRECT], eax

    ; Distance alphabet size = 16 + NDIRECT + (48 << NPOSTFIX)
    mov edx, 48
    shl edx, cl
    add edx, eax
    add edx, 16
    mov [rbx + BR_NDIST_SYMS], edx

    ; Literal context modes (2 bits per literal block type)
    xor r12d, r12d
    mov r13d, [rbx + BR_NBLTYPES + 0]
.cmode_lp:
    cmp r12d, r13d
    jae .cmode_done
    mov rdi, rbx
    mov esi, 2
    call br_read_bits
    test rax, rax
    js .fail
    mov [r14 + AR_CTX_MODES + r12], al
    inc r12d
    jmp .cmode_lp
.cmode_done:

    ; NTREES_L + Literal Context Map (NBLTYPES_L * 64)
    mov rdi, rbx
    call br_read_varint256
    test rax, rax
    js .fail
    mov [rbx + BR_NTREES_L], eax
    mov rdi, rbx
    lea rsi, [r14 + AR_CMAPL]
    mov edx, [rbx + BR_NBLTYPES + 0]
    shl edx, 6
    mov ecx, eax
    call br_decode_context_map
    test rax, rax
    js .fail

    ; NTREES_D + Distance Context Map (NBLTYPES_D * 4)
    mov rdi, rbx
    call br_read_varint256
    test rax, rax
    js .fail
    mov [rbx + BR_NTREES_D], eax
    mov rdi, rbx
    lea rsi, [r14 + AR_CMAPD]
    mov edx, [rbx + BR_NBLTYPES + 8]
    shl edx, 2
    mov ecx, eax
    call br_decode_context_map
    test rax, rax
    js .fail

    ; Read NTREES_L literal prefix codes (alphabet 256)
    xor r12d, r12d
    mov r13d, [rbx + BR_NTREES_L]
.ltree_lp:
    cmp r12d, r13d
    jae .ltree_done
    imul rax, r12, BR_LTREE_STRIDE
    lea rsi, [r14 + AR_LTREES + rax]
    mov rdi, rbx
    mov edx, 256
    call br_read_prefix_code
    test rax, rax
    js .fail
    inc r12d
    jmp .ltree_lp
.ltree_done:

    ; Read NBLTYPES_I insert-and-copy prefix codes (alphabet 704)
    xor r12d, r12d
    mov r13d, [rbx + BR_NBLTYPES + 4]
.itree_lp:
    cmp r12d, r13d
    jae .itree_done
    imul rax, r12, BR_ITREE_STRIDE
    lea rsi, [r14 + AR_ITREES + rax]
    mov rdi, rbx
    mov edx, 704
    call br_read_prefix_code
    test rax, rax
    js .fail
    inc r12d
    jmp .itree_lp
.itree_done:

    ; Read NTREES_D distance prefix codes (alphabet NDIST_SYMS)
    xor r12d, r12d
    mov r13d, [rbx + BR_NTREES_D]
.dtree_lp:
    cmp r12d, r13d
    jae .dtree_done
    imul rax, r12, BR_DTREE_STRIDE
    lea rsi, [r14 + AR_DTREES + rax]
    mov rdi, rbx
    mov edx, [rbx + BR_NDIST_SYMS]
    call br_read_prefix_code
    test rax, rax
    js .fail
    inc r12d
    jmp .dtree_lp
.dtree_done:

    ; ========================================================================
    ; 4. Compressed Meta-Block Command Execution Loop
    ; ========================================================================
.cmd_loop:
    mov eax, [rbx + BR_META_WRITTEN]
    cmp eax, [rbx + BR_MLEN]
    je .meta_next
    ja .fail

    ; Check insert-and-copy block length (cat 1)
    cmp dword [rbx + BR_BLEN + 4], 0
    jne .dec_cmd
    mov rdi, rbx
    mov esi, 1
    call br_switch_block
    test rax, rax
    js .fail
.dec_cmd:
    dec dword [rbx + BR_BLEN + 4]

    ; Decode insert-and-copy symbol (0..703)
    mov eax, [rbx + BR_BTYPE + 4]
    imul rax, rax, BR_ITREE_STRIDE
    lea rsi, [r14 + AR_ITREES + rax]
    mov rdi, rbx
    call br_huff_decode
    test rax, rax
    js .fail

    ; Split cmd into block = cmd >> 6, ins_sub = (cmd >> 3) & 7, cpy_sub = cmd & 7
    mov ecx, eax
    cmp ecx, 128
    setb dl
    movzx edx, dl
    mov [rbx + BR_USE_LAST_DIST], edx

    mov r8d, ecx
    shr r8d, 6                      ; block 0..10
    mov r9d, ecx
    shr r9d, 3
    and r9d, 7                      ; ins_sub
    and ecx, 7                      ; cpy_sub

    lea r10, [rel br_cmd_ins_base]
    movzx r11d, byte [r10 + r8]
    add r11d, r9d                   ; ins_code 0..23
    lea r10, [rel br_cmd_cpy_base]
    movzx r12d, byte [r10 + r8]
    add r12d, ecx                   ; cpy_code 0..23

    ; Decode insert_length
    lea r10, [rel br_ins_base]
    mov r13d, [r10 + r11*4]
    lea r10, [rel br_ins_extra]
    movzx esi, byte [r10 + r11]
    mov rdi, rbx
    call br_read_bits
    test rax, rax
    js .fail
    add r13d, eax
    mov [rbx + BR_INS_LEN], r13d

    ; Decode copy_length
    lea r10, [rel br_cpy_base]
    mov r15d, [r10 + r12*4]
    lea r10, [rel br_cpy_extra]
    movzx esi, byte [r10 + r12]
    mov rdi, rbx
    call br_read_bits
    test rax, rax
    js .fail
    add r15d, eax
    mov [rbx + BR_CPY_LEN], r15d

    ; --- Step A: Emit insert_length literals ---
    test r13d, r13d
    jz .after_lits

    ; Ensure output capacity for all insert_length literals
    mov rdi, rbx
    mov rsi, r13
    call br_ensure_out
    test rax, rax
    js .fail

.lit_lp:
    cmp dword [rbx + BR_BLEN + 0], 0
    jne .lit_ctx
    mov rdi, rbx
    xor esi, esi
    call br_switch_block
    test rax, rax
    js .fail
.lit_ctx:
    dec dword [rbx + BR_BLEN + 0]

    ; Fetch p1 = dst[pos-1], p2 = dst[pos-2] (0 if out of range)
    mov r8, [rbx + BR_DST_PTR]
    mov r9, [rbx + BR_DST_POS]
    xor eax, eax                    ; p1
    xor edx, edx                    ; p2
    test r9, r9
    jz .got_p12
    movzx eax, byte [r8 + r9 - 1]
    cmp r9, 1
    je .got_p12
    movzx edx, byte [r8 + r9 - 2]
.got_p12:
    mov r10d, [rbx + BR_BTYPE + 0]  ; btype_L
    movzx ecx, byte [r14 + AR_CTX_MODES + r10]
    test ecx, ecx
    jz .ctx_lsb6
    cmp ecx, 1
    je .ctx_msb6
    cmp ecx, 2
    je .ctx_utf8
    ; Mode 3: Signed -> (lut[p1] << 3) | lut[p2]
    lea r11, [rel br_ctx_signed_p2]
    movzx ecx, byte [r11 + rax]
    shl ecx, 3
    movzx edx, byte [r11 + rdx]
    or ecx, edx
    jmp .got_lctx
.ctx_lsb6:
    mov ecx, eax
    and ecx, 0x3F
    jmp .got_lctx
.ctx_msb6:
    mov ecx, eax
    shr ecx, 2
    jmp .got_lctx
.ctx_utf8:
    lea r11, [rel br_ctx_utf8_p1]
    movzx ecx, byte [r11 + rax]
    lea r11, [rel br_ctx_utf8_p2]
    movzx edx, byte [r11 + rdx]
    or ecx, edx

.got_lctx:
    ; tree_idx = CMAPL[btype_L * 64 + ctx]
    shl r10d, 6
    add r10d, ecx
    movzx eax, byte [r14 + AR_CMAPL + r10]
    imul rax, rax, BR_LTREE_STRIDE
    lea rsi, [r14 + AR_LTREES + rax]
    mov rdi, rbx
    call br_huff_decode
    test rax, rax
    js .fail

    mov r8, [rbx + BR_DST_PTR]
    mov r9, [rbx + BR_DST_POS]
    mov [r8 + r9], al
    inc r9
    mov [rbx + BR_DST_POS], r9
    inc dword [rbx + BR_META_WRITTEN]

    dec r13d
    jnz .lit_lp

.after_lits:
    ; Meta-block may end right after literals without a copy (RFC 7932 9.2)
    mov eax, [rbx + BR_META_WRITTEN]
    cmp eax, [rbx + BR_MLEN]
    je .meta_next
    ja .fail

    ; --- Step B: Decode Distance ---
    cmp dword [rbx + BR_USE_LAST_DIST], 0
    je .dec_dist_sym

    ; Implicit distance code 0 (last distance in ring buffer, do NOT push)
    mov ecx, [rbx + BR_DIST_RB_IDX]
    dec ecx
    and ecx, 3
    mov eax, [rbx + BR_DIST_RB + rcx*4]
    mov [rbx + BR_DIST_VAL], eax
    xor r12d, r12d                  ; r12d = 0 (do not push to ring buffer)
    jmp .exec_copy

.dec_dist_sym:
    cmp dword [rbx + BR_BLEN + 8], 0
    jne .dist_ctx
    mov rdi, rbx
    mov esi, 2
    call br_switch_block
    test rax, rax
    js .fail
.dist_ctx:
    dec dword [rbx + BR_BLEN + 8]

    ; dctx = min(copy_len - 2, 3)
    mov ecx, [rbx + BR_CPY_LEN]
    sub ecx, 2
    cmp ecx, 3
    jbe .dctx_ok
    mov ecx, 3
.dctx_ok:
    mov eax, [rbx + BR_BTYPE + 8]
    shl eax, 2
    add eax, ecx
    movzx eax, byte [r14 + AR_CMAPD + rax]
    imul rax, rax, BR_DTREE_STRIDE
    lea rsi, [r14 + AR_DTREES + rax]
    mov rdi, rbx
    call br_huff_decode
    test rax, rax
    js .fail

    mov r12d, eax                   ; r12d = dcode (0 => do not push to RB)
    cmp eax, 16
    jae .dist_direct_or_extra

    ; Short distance code 0..15
    lea r8, [rel br_dshort_idx]
    movzx ecx, byte [r8 + rax]
    add ecx, [rbx + BR_DIST_RB_IDX]
    and ecx, 3
    mov edx, [rbx + BR_DIST_RB + rcx*4]
    lea r8, [rel br_dshort_delta]
    movsx eax, byte [r8 + rax]
    add edx, eax
    cmp edx, 1
    jl .fail
    mov [rbx + BR_DIST_VAL], edx
    jmp .exec_copy

.dist_direct_or_extra:
    sub eax, 16
    mov ecx, [rbx + BR_NDIRECT]
    cmp eax, ecx
    jae .dist_extra
    ; Direct distance 1..NDIRECT
    inc eax
    mov [rbx + BR_DIST_VAL], eax
    jmp .exec_copy

.dist_extra:
    ; Complex distance code:
    ;   ndcode = dcode - 16 - NDIRECT
    ;   hcode  = ndcode >> NPOSTFIX
    ;   lcode  = ndcode & POSTFIX_MASK
    ;   ndbits = 1 + (hcode >> 1)
    ;   offset = ((2 + (hcode & 1)) << ndbits) - 4
    ;   dist   = ((offset + extra) << NPOSTFIX) + lcode + NDIRECT + 1
    sub eax, ecx                    ; ndcode
    mov ecx, [rbx + BR_NPOSTFIX]
    mov r8d, eax
    shr r8d, cl                     ; hcode
    mov r9d, eax
    and r9d, [rbx + BR_POSTFIX_MASK]; lcode

    mov r10d, r8d
    shr r10d, 1
    inc r10d                        ; ndbits (1..24)

    push r8
    push r9
    push r10
    mov rdi, rbx
    mov esi, r10d
    call br_read_bits
    pop r10
    pop r9
    pop r8
    test rax, rax
    js .fail

    mov edx, r8d
    and edx, 1
    add edx, 2                      ; 2 + (hcode & 1)
    mov ecx, r10d
    shl rdx, cl                     ; (2 + (hcode & 1)) << ndbits
    sub rdx, 4                      ; offset
    add rdx, rax                    ; offset + extra
    mov ecx, [rbx + BR_NPOSTFIX]
    shl rdx, cl
    add rdx, r9
    mov eax, [rbx + BR_NDIRECT]
    add rdx, rax
    inc rdx
    mov [rbx + BR_DIST_VAL], edx

    ; --- Step C: Execute Backward Copy OR Static Dictionary Reference ---
.exec_copy:
    mov r13d, [rbx + BR_DIST_VAL]   ; distance (u32 zero-extended in r13)
    mov r15d, [rbx + BR_CPY_LEN]    ; copy_len

    ; max_distance = min(dst_pos, max_backward_distance)
    mov r8, [rbx + BR_DST_POS]
    mov r9, [rbx + BR_MAX_BWD]
    cmp r8, r9
    cmova r8, r9                    ; r8 = max_distance

    cmp r13, r8
    ja .dict_ref

    ; Normal backward LZ77 copy!
    ; Push distance into ring buffer iff dcode != 0
    test r12d, r12d
    jz .lz_no_push
    mov eax, [rbx + BR_DIST_RB_IDX]
    mov ecx, eax
    and ecx, 3
    mov [rbx + BR_DIST_RB + rcx*4], r13d
    inc eax
    mov [rbx + BR_DIST_RB_IDX], eax
.lz_no_push:
    mov rdi, rbx
    mov rsi, r15
    call br_ensure_out
    test rax, rax
    js .fail

    mov rdi, [rbx + BR_DST_PTR]
    mov r8, [rbx + BR_DST_POS]
    add rdi, r8                     ; write ptr
    mov rsi, rdi
    sub rsi, r13                    ; read ptr = write ptr - dist
    mov ecx, r15d
.lz_copy_lp:
    mov al, [rsi]
    mov [rdi], al
    inc rsi
    inc rdi
    dec ecx
    jnz .lz_copy_lp

    add [rbx + BR_DST_POS], r15
    add [rbx + BR_META_WRITTEN], r15d
    jmp .cmd_loop

.dict_ref:
    ; RFC 7932 Section 8: Static Dictionary Reference (does NOT modify dist_rb!)
    cmp r15d, 4
    jb .fail
    cmp r15d, 24
    ja .fail

    ; word_idx_raw = distance - max_distance - 1
    mov rax, r13
    sub rax, r8
    dec rax

    lea r9, [rel br_dict_bits]
    movzx ecx, byte [r9 + r15]      ; bits
    mov r10d, 1
    shl r10d, cl
    dec r10d                        ; mask = (1 << bits) - 1
    mov r11, rax
    and r11, r10                    ; word_index
    shr rax, cl                     ; transform_id
    cmp rax, 121
    jae .fail

    ; Ensure output capacity has room for transformed word (copy_len + max prefix/suffix <= 40)
    push rax
    push r11
    mov rdi, rbx
    lea rsi, [r15 + 32]
    call br_ensure_out
    pop r11
    pop rcx                         ; rcx = transform_id
    test rax, rax
    js .fail

    ; word_ptr = g_brotli_dict_ptr + br_dict_offs[copy_len] + word_index * copy_len
    lea r9, [rel br_dict_offs]
    mov edx, [r9 + r15*4]
    imul r11, r15
    add r11, rdx
    mov rsi, [rel g_brotli_dict_ptr]
    add rsi, r11

    mov rdi, [rbx + BR_DST_PTR]
    add rdi, [rbx + BR_DST_POS]
    mov edx, r15d                   ; word_len = copy_len
    call br_apply_transform         ; rax = actual emitted bytes

    add [rbx + BR_DST_POS], rax
    add [rbx + BR_META_WRITTEN], eax
    jmp .cmd_loop

.meta_next:
    cmp dword [rbx + BR_IS_LAST], 0
    je .meta_loop

    ; ========================================================================
    ; 5. Stream Complete: NUL-terminate, free arena, return outputs
    ; ========================================================================
.stream_done:
    mov r12, [rbx + BR_DST_PTR]
    mov r13, [rbx + BR_DST_POS]
    mov r14, [rbx + BR_DST_CAP]
    cmp r13, r14
    jae .free_arena_ok
    mov byte [r12 + r13], 0

.free_arena_ok:
    mov rdi, [rbx + BR_ARENA]
    mov esi, BR_ARENA_SIZE
    call mem_free_pages

    mov rdx, [rbp - 48]
    test rdx, rdx
    jz .out_l
    mov [rdx], r12
.out_l:
    mov rcx, [rbp - 56]
    test rcx, rcx
    jz .out_c
    mov [rcx], r13
.out_c:
    mov r8, [rbp - 64]
    test r8, r8
    jz .ret_ok
    mov [r8], r14
.ret_ok:
    xor eax, eax
    jmp .epilogue

.fail:
    mov rdi, [rbx + BR_ARENA]
    test rdi, rdi
    jz .fail_dst
    mov esi, BR_ARENA_SIZE
    call mem_free_pages
.fail_dst:
    mov rdi, [rbx + BR_DST_PTR]
    mov rsi, [rbx + BR_DST_CAP]
    test rdi, rdi
    jz .ret_err
    call mem_free_pages
.ret_err:
    mov rax, -1
.epilogue:
    lea rsp, [rbp - 40]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

%ifidn __OUTPUT_FORMAT__, elf64
section .note.GNU-stack noalloc noexec nowrite progbits
%endif
