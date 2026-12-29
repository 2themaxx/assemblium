// Translated from src/net/inflate.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/net/inflate.asm - Pure x86-64 Assembly CRC-32, Adler-32, DEFLATE/zlib/gzip
// Complete RFC 1951 (raw DEFLATE), RFC 1950 (zlib), RFC 1952 (gzip) decompressor.

.section .rodata, "a", %progbits
.balign 4
// RFC 1951 length base (symbols 257..285)
inflate_len_base:
len_base:
    .hword 3, 4, 5, 6, 7, 8, 9, 10
    .hword 11, 13, 15, 17, 19, 23, 27, 31
    .hword 35, 43, 51, 59, 67, 83, 99, 115
    .hword 131, 163, 195, 227, 258
// RFC 1951 length extra bits (symbols 257..285)
inflate_len_extra:
len_extra:
    .byte 0, 0, 0, 0, 0, 0, 0, 0
    .byte 1, 1, 1, 1, 2, 2, 2, 2
    .byte 3, 3, 3, 3, 4, 4, 4, 4
    .byte 5, 5, 5, 5, 0

// RFC 1951 distance base (codes 0..29)
inflate_dist_base:
dist_base:
    .hword 1, 2, 3, 4, 5, 7, 9, 13
    .hword 17, 25, 33, 49, 65, 97, 129, 193
    .hword 257, 385, 513, 769, 0x401, 0x601, 0x801, 0xc01
    .hword 0x1001, 0x1801, 0x2001, 0x3001, 0x4001, 0x6001
// RFC 1951 distance extra bits (codes 0..29)
inflate_dist_extra:
dist_extra:
    .byte 0, 0, 0, 0, 1, 1, 2, 2
    .byte 3, 3, 4, 4, 5, 5, 6, 6
    .byte 7, 7, 8, 8, 9, 9, 10, 10
    .byte 11, 11, 12, 12, 13, 13

// RFC 1951 code-length alphabet order (19 entries)
cl_order:
    .byte 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15

.section .bss, "aw", %nobits
.balign 16
.balign 16
crc32_table:
    .skip 4096    // Slice-by-4 CRC-32 tables (4 KB in .bss, 0 bytes on disk)
crc32_inited:
    .skip 1

.section .text, "ax", %progbits
.balign 16

.global crc32_compute
.global adler32_compute
.global inflate_raw
.global inflate_zlib
.global inflate_gzip
.global inflate_len_base
.global inflate_len_extra
.global inflate_dist_base
.global inflate_dist_extra

// ----------------------------------------------------------------------------
// crc32_compute(rdi=data, rsi=len) -> rax = IEEE 802.3 CRC-32
// Slice-by-4 reflected polynomial 0xEDB88320 with lazy .bss table init.
// ----------------------------------------------------------------------------
crc32_compute:
    adrp x4, crc32_table
    add x4, x4, :lo12:crc32_table
    adrp x16, crc32_inited
    ldrb w14, [x16, :lo12:crc32_inited]
    cbnz w14, crc32_compute.ready

// Lazily build T0[0..255]
    mov w3, #0
crc32_compute.init_t0:
    mov w8, w3
    mov w2, #8
crc32_compute.init_bit:
    ubfx w15, w8, #0, #1
    lsr w8, w8, #1
    negs wzr, w15
    b.hs crc32_compute.init_noxor
    movz w13, #0x8320
    movk w13, #0xedb8, lsl #16
    eor w8, w8, w13
crc32_compute.init_noxor:
    subs w2, w2, #1
    b.ne crc32_compute.init_bit
    str w8, [x4, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #256
    b.lo crc32_compute.init_t0

// Build T1, T2, T3 from previous slice: T[k][i] = (T[k-1][i] >> 8) ^ T0[T[k-1][i] & 0xFF]
    mov w3, #256
crc32_compute.init_t123:
    add x16, x4, x3, lsl #2
    sub x16, x16, #1024
    ldr w8, [x16]
    and w2, w8, #0xff
    lsr w8, w8, #8
    ldr w15, [x4, x2, lsl #2]
    eor w8, w8, w15
    str w8, [x4, x3, lsl #2]
    add w3, w3, #1
    cmp w3, #1024
    b.lo crc32_compute.init_t123
    mov w14, #1
    adrp x16, crc32_inited
    strb w14, [x16, :lo12:crc32_inited]

crc32_compute.ready:
    mov w8, #-1
    cmp x1, #4
    b.lo crc32_compute.tail_check
crc32_compute.loop4:
    ldr w15, [x0]
    eor w8, w8, w15
    and w3, w8, #0xff
    ubfx w2, w8, #8, #8
    lsr w8, w8, #16
    and w5, w8, #0xff
    lsr w8, w8, #8
    ldr w8, [x4, x8, lsl #2]
    add x16, x4, x5, lsl #2
    ldr w15, [x16, #1024]
    eor w8, w8, w15
    add x16, x4, x2, lsl #2
    ldr w15, [x16, #2048]
    eor w8, w8, w15
    add x16, x4, x3, lsl #2
    ldr w15, [x16, #3072]
    eor w8, w8, w15
    add x0, x0, #4
    sub x1, x1, #4
    cmp x1, #4
    b.hs crc32_compute.loop4
crc32_compute.tail_check:
    cbz x1, crc32_compute.done
crc32_compute.tail_loop:
    ldrb w3, [x0]
    eor w14, w3, w8
    bfi x3, x14, #0, #8
    lsr w8, w8, #8
    ldr w15, [x4, x3, lsl #2]
    eor w8, w8, w15
    add x0, x0, #1
    subs x1, x1, #1
    b.ne crc32_compute.tail_loop
crc32_compute.done:
    mvn w8, w8
    return

// ----------------------------------------------------------------------------
// adler32_compute(rdi=data, rsi=len) -> rax = RFC 1950 Adler-32
// NMAX=5552 chunked accumulation with 4x unrolled inner loop.
// ----------------------------------------------------------------------------
adler32_compute:
    mov w4, #1    // s1
    mov w5, #0    // s2
    mov w10, #65521
    cbz x1, adler32_compute.done
adler32_compute.chunk_loop:
    mov x3, x1
    mov x13, #5552
    cmp x3, x13
    b.ls adler32_compute.chunk_ok
    mov w3, #5552
adler32_compute.chunk_ok:
    sub x1, x1, x3
    mov x9, x3
    lsr x9, x9, #2
    cmp x9, #0
    b.eq adler32_compute.tail
adler32_compute.unroll4:
    ldrb w8, [x0]
    add w4, w4, w8
    add w5, w5, w4
    ldrb w8, [x0, #1]
    add w4, w4, w8
    add w5, w5, w4
    ldrb w8, [x0, #2]
    add w4, w4, w8
    add w5, w5, w4
    ldrb w8, [x0, #3]
    add w4, w4, w8
    add w5, w5, w4
    add x0, x0, #4
    subs x9, x9, #1
    b.ne adler32_compute.unroll4
adler32_compute.tail:
    ands w3, w3, #0x3
    b.eq adler32_compute.reduce
adler32_compute.tail_loop:
    ldrb w8, [x0]
    add w4, w4, w8
    add w5, w5, w4
    add x0, x0, #1
    subs w3, w3, #1
    b.ne adler32_compute.tail_loop
adler32_compute.reduce:
    mov w8, w4
    mov w2, #0
    mov w15, w10
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w4, w2
    mov w8, w5
    mov w2, #0
    mov w15, w10
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    mov w5, w2
    cbnz x1, adler32_compute.chunk_loop
adler32_compute.done:
    mov w8, w5
    lsl w8, w8, #16
    orr w8, w8, w4
    return

// ============================================================================
// InflateState layout (1168 bytes, stack-allocated in inflate_raw)
// ============================================================================
// Canonical Huffman trees: word count[16] (32B) + word symbol[N]

// ----------------------------------------------------------------------------
// bits_read(rdi=state, esi=nbits) -> rax = value (0..65535) or -1 on EOF
// Reads nbits (0..16) LSB-first. Preserves rdi and callee-saved registers.
// ----------------------------------------------------------------------------
bits_read:
    cbz w1, bits_read.zero
    ldr w3, [x0, #56]    // mov ecx, [rdi + INF_BITCNT]
    ldr x4, [x0, #48]    // mov r8, [rdi + INF_BITBUF]
bits_read.refill:
    cmp w3, w1
    b.hs bits_read.have
    ldr x5, [x0, #16]    // mov r9, [rdi + INF_SRC_POS]
    ldr x15, [x0, #8]    // cmp r9, [rdi + INF_SRC_LEN]
    cmp x5, x15
    b.hs bits_read.eof
    ldr x9, [x0]    // mov r10, [rdi + INF_SRC_PTR]
    ldrb w8, [x9, x5]
    add x5, x5, #1
    str x5, [x0, #16]    // mov [rdi + INF_SRC_POS], r9
    lsl x8, x8, x3
    orr x4, x4, x8
    add w3, w3, #8
    b bits_read.refill
bits_read.have:
    mov w12, w3    // cl = nbits, esi = bitcnt
    mov w3, w1
    mov w1, w12
    mov w5, #1
    lsl w5, w5, w3
    sub w5, w5, #1
    mov x8, x4
    and w8, w8, w5
    lsr x4, x4, x3
    sub w1, w1, w3
    str x4, [x0, #48]    // mov [rdi + INF_BITBUF], r8
    str w1, [x0, #56]    // mov [rdi + INF_BITCNT], esi
    return
bits_read.zero:
    mov w8, #0
    return
bits_read.eof:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// huff_build(rdi=tree, rsi=lengths_bytes, edx=num_syms) -> rax = 0 ok, -1 err
// Builds canonical Huffman tree (word count[16] + word symbol[N]).
// ----------------------------------------------------------------------------
huff_build:
    sub x28, x28, #40    // word offs[16] (32B) + align
// Zero count[0..15]
    mov w8, #0
    str x8, [x0]
    str x8, [x0, #8]
    str x8, [x0, #16]
    str x8, [x0, #24]

// Count code lengths
    mov w3, #0
huff_build.cnt_loop:
    cmp w3, w2
    b.hs huff_build.cnt_done
    ldrb w8, [x1, x3]
    cmp w8, #15
    b.hi huff_build.err
    ldrh w14, [x0, x8, lsl #1]
    add w14, w14, #1
    strh w14, [x0, x8, lsl #1]
    add w3, w3, #1
    b huff_build.cnt_loop
huff_build.cnt_done:
// Verify not oversubscribed
    mov w8, #1    // left = 1
    mov w3, #1    // len = 1..15
huff_build.ov_loop:
    lsl w8, w8, #1
    ldrh w4, [x0, x3, lsl #1]
    subs w8, w8, w4
    b.mi huff_build.err
    add w3, w3, #1
    cmp w3, #15
    b.ls huff_build.ov_loop

// Compute per-length symbol table offsets: offs[1]=0, offs[l+1]=offs[l]+count[l]
    strh wzr, [x28, #2]
    mov w3, #1
huff_build.off_loop:
    ldrh w8, [x28, x3, lsl #1]
    ldrh w15, [x0, x3, lsl #1]
    add w14, w8, w15
    bfi x8, x14, #0, #16
    add x16, x28, x3, lsl #1
    strh w8, [x16, #2]
    add w3, w3, #1
    cmp w3, #14
    b.ls huff_build.off_loop

// Fill symbol[] sorted by (length, symbol)
    mov w3, #0
huff_build.sym_loop:
    cmp w3, w2
    b.hs huff_build.ok
    ldrb w8, [x1, x3]
    cbz w8, huff_build.sym_next
    ldrh w4, [x28, x8, lsl #1]
    add x16, x0, x4, lsl #1
    strh w3, [x16, #32]
    add w4, w4, #1
    strh w4, [x28, x8, lsl #1]
huff_build.sym_next:
    add w3, w3, #1
    b huff_build.sym_loop
huff_build.ok:
    mov w8, #0
    add x28, x28, #40
    return
huff_build.err:
    mov x8, #-1
    add x28, x28, #40
    return

// ----------------------------------------------------------------------------
// huff_decode(rdi=state, rsi=tree) -> rax = symbol or -1 on error
// Fast canonical Huffman decoder reading 1 bit at a time from state.
// ----------------------------------------------------------------------------
huff_decode:
    ldr x4, [x0, #48]    // mov r8, [rdi + INF_BITBUF]
    ldr w3, [x0, #56]    // mov ecx, [rdi + INF_BITCNT]
    mov w5, #0    // d = code - first
    mov w10, #0    // index into symbol[]
    mov w2, #1    // bit length 1..15
huff_decode.loop:
    cbnz w3, huff_decode.have_bit
// Refill 1 byte (bitcnt==0 so bitbuf is empty)
    ldr x8, [x0, #16]    // mov rax, [rdi + INF_SRC_POS]
    ldr x15, [x0, #8]    // cmp rax, [rdi + INF_SRC_LEN]
    cmp x8, x15
    b.hs huff_decode.err
    ldr x9, [x0]    // mov r10, [rdi + INF_SRC_PTR]
    ldrb w4, [x9, x8]
    add x8, x8, #1
    str x8, [x0, #16]    // mov [rdi + INF_SRC_POS], rax
    mov w3, #8
huff_decode.have_bit:
    mov w8, w4
    and w8, w8, #0x1
    lsr x4, x4, #1
    sub w3, w3, #1
    lsl w5, w5, #1
    orr w5, w5, w8    // d = (d << 1) | bit
    ldrh w8, [x1, x2, lsl #1]    // count[len]
    cmp w5, w8
    b.lt huff_decode.found
    sub w5, w5, w8    // d -= count[len]
    add w10, w10, w8    // index += count[len]
    add w2, w2, #1
    cmp w2, #15
    b.ls huff_decode.loop
huff_decode.err:
    mov x8, #-1
    return
huff_decode.found:
    str x4, [x0, #48]    // mov [rdi + INF_BITBUF], r8
    str w3, [x0, #56]    // mov [rdi + INF_BITCNT], ecx
    add w10, w10, w5
    add x16, x1, x10, lsl #1
    ldrh w8, [x16, #32]
    return

// ----------------------------------------------------------------------------
// inflate_raw(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
// Returns 0 on success, -1 on error.
// ----------------------------------------------------------------------------
inflate_raw:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #1192    // sub rsp, INF_SIZE + 24  ; 40 + 1192 = 1232 (divisible by 16)

    mov x19, x28    // rbx = InflateState*
    str x4, [x20, #-48]    // save out_len_ptr

    str x0, [x19]    // mov [rbx + INF_SRC_PTR], rdi
    str x1, [x19, #8]    // mov [rbx + INF_SRC_LEN], rsi
    str xzr, [x19, #16]    // mov qword [rbx + INF_SRC_POS], 0
    str x2, [x19, #24]    // mov [rbx + INF_DST_PTR], rdx
    str x3, [x19, #32]    // mov [rbx + INF_DST_CAP], rcx
    str xzr, [x19, #40]    // mov qword [rbx + INF_DST_POS], 0
    str xzr, [x19, #48]    // mov qword [rbx + INF_BITBUF], 0
    str wzr, [x19, #56]    // mov dword [rbx + INF_BITCNT], 0

inflate_raw.block_loop:
// Read BFINAL (1 bit)
    mov x0, x19
    mov w1, #1
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    mov w24, w8    // r15d = bfinal

// Read BTYPE (2 bits)
    mov x0, x19
    mov w1, #2
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    cbz w8, inflate_raw.blk_stored
    cmp w8, #1
    b.eq inflate_raw.blk_fixed
    cmp w8, #2
    b.eq inflate_raw.blk_dynamic
    b inflate_raw.fail    // BTYPE == 3 reserved/invalid

// --- Block Type 0: Stored / Uncompressed ---
inflate_raw.blk_stored:
    str xzr, [x19, #48]    // mov qword [rbx + INF_BITBUF], 0
    str wzr, [x19, #56]    // mov dword [rbx + INF_BITCNT], 0
    ldr x4, [x19, #16]    // mov r8, [rbx + INF_SRC_POS]
    add x5, x4, #4
    ldr x15, [x19, #8]    // cmp r9, [rbx + INF_SRC_LEN]
    cmp x5, x15
    b.hi inflate_raw.fail
    ldr x9, [x19]    // mov r10, [rbx + INF_SRC_PTR]
    ldrh w8, [x9, x4]    // LEN
    add x16, x9, x4    // NLEN
    ldrh w3, [x16, #2]
    str x5, [x19, #16]    // mov [rbx + INF_SRC_POS], r9
    eor w3, w3, w8
    mov w13, #65535
    cmp w3, w13
    b.ne inflate_raw.fail
// Check source & destination bounds
    mov x10, x5
    add x10, x10, x8
    ldr x15, [x19, #8]    // cmp r11, [rbx + INF_SRC_LEN]
    cmp x10, x15
    b.hi inflate_raw.fail
    ldr x21, [x19, #40]    // mov r12, [rbx + INF_DST_POS]
    mov x22, x21
    add x22, x22, x8
    ldr x15, [x19, #32]    // cmp r13, [rbx + INF_DST_CAP]
    cmp x22, x15
    b.hi inflate_raw.fail
// Copy LEN bytes
    ldr x0, [x19, #24]    // mov rdi, [rbx + INF_DST_PTR]
    add x0, x0, x21
    add x1, x9, x5
    mov x3, x8
    bl __rep_movsb
    str x10, [x19, #16]    // mov [rbx + INF_SRC_POS], r11
    str x22, [x19, #40]    // mov [rbx + INF_DST_POS], r13
    b inflate_raw.blk_done

// --- Block Type 1: Fixed Huffman ---
inflate_raw.blk_fixed:
    add x0, x19, #840    // lea rdi, [rbx + INF_LENGTHS]
// 0..143 -> 8 bits
    mov w3, #144
    mov w14, #8
    bfi x8, x14, #0, #8
    bl __rep_stosb
// 144..255 -> 9 bits
    mov w3, #112
    mov w14, #9
    bfi x8, x14, #0, #8
    bl __rep_stosb
// 256..279 -> 7 bits
    mov w3, #24
    mov w14, #7
    bfi x8, x14, #0, #8
    bl __rep_stosb
// 280..287 -> 8 bits
    mov w3, #8
    mov w14, #8
    bfi x8, x14, #0, #8
    bl __rep_stosb

    add x0, x19, #64    // lea rdi, [rbx + INF_LIT_TREE]
    add x1, x19, #840    // lea rsi, [rbx + INF_LENGTHS]
    mov w2, #288
    call huff_build
    cmp x8, #0
    b.mi inflate_raw.fail

// Distance codes 0..31 -> 5 bits
    add x0, x19, #840    // lea rdi, [rbx + INF_LENGTHS]
    mov w3, #32
    mov w14, #5
    bfi x8, x14, #0, #8
    bl __rep_stosb
    add x0, x19, #672    // lea rdi, [rbx + INF_DIST_TREE]
    add x1, x19, #840    // lea rsi, [rbx + INF_LENGTHS]
    mov w2, #32
    call huff_build
    cmp x8, #0
    b.mi inflate_raw.fail
    b inflate_raw.decode_huff

// --- Block Type 2: Dynamic Huffman ---
inflate_raw.blk_dynamic:
    mov x0, x19
    mov w1, #5
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    add w21, w8, #257    // r12d = HLIT (257..286)
    cmp w21, #286
    b.hi inflate_raw.fail

    mov x0, x19
    mov w1, #5
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    add w22, w8, #1    // r13d = HDIST (1..32)
    cmp w22, #32
    b.hi inflate_raw.fail

    mov x0, x19
    mov w1, #4
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    add w23, w8, #4    // r14d = HCLEN (4..19)

// Zero code-length alphabet lengths[0..18]
    add x0, x19, #840    // lea rdi, [rbx + INF_LENGTHS]
    mov w8, #0
    mov w3, #19
    bl __rep_stosb

// Read HCLEN 3-bit code lengths in cl_order
    mov w3, #0
inflate_raw.cl_read:
    cmp w3, w23
    b.hs inflate_raw.cl_build
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #3
    call bits_read
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi inflate_raw.fail
    adrp x4, cl_order
    add x4, x4, :lo12:cl_order
    ldrb w5, [x4, x3]
    add x16, x19, x5    // mov [rbx + INF_LENGTHS + r9], al
    strb w8, [x16, #840]
    add w3, w3, #1
    b inflate_raw.cl_read

inflate_raw.cl_build:
    add x0, x19, #768    // lea rdi, [rbx + INF_CL_TREE]
    add x1, x19, #840    // lea rsi, [rbx + INF_LENGTHS]
    mov w2, #19
    call huff_build
    cmp x8, #0
    b.mi inflate_raw.fail

// Decode HLIT + HDIST code lengths into INF_LENGTHS
    add w23, w21, w22    // total = HLIT + HDIST
    mov w3, #0    // idx = 0
inflate_raw.len_dec:
    cmp w3, w23
    b.hs inflate_raw.dyn_build_trees
    str x3, [x28, #-8]!
    mov x0, x19
    add x1, x19, #768    // lea rsi, [rbx + INF_CL_TREE]
    call huff_decode
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi inflate_raw.fail
    cmp w8, #16
    b.lo inflate_raw.len_lit
    b.eq inflate_raw.len_rep_prev
    cmp w8, #17
    b.eq inflate_raw.len_zero3
// sym == 18: repeat 0 for 11..138 times
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #7
    call bits_read
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi inflate_raw.fail
    add w8, w8, #11
    mov w2, #0    // fill val = 0
    b inflate_raw.len_fill
inflate_raw.len_zero3:
// sym == 17: repeat 0 for 3..10 times
    str x3, [x28, #-8]!
    mov x0, x19
    mov w1, #3
    call bits_read
    ldr x3, [x28], #8
    cmp x8, #0
    b.mi inflate_raw.fail
    add w8, w8, #3
    mov w2, #0
    b inflate_raw.len_fill
inflate_raw.len_rep_prev:
// sym == 16: repeat previous length 3..6 times
    cbz w3, inflate_raw.fail
    add x16, x19, x3    // movzx edx, byte [rbx + INF_LENGTHS + rcx - 1]
    ldrb w2, [x16, #839]
    stp x2, x3, [x28, #-16]!
    mov x0, x19
    mov w1, #2
    call bits_read
    ldp x2, x3, [x28], #16
    cmp x8, #0
    b.mi inflate_raw.fail
    add w8, w8, #3
inflate_raw.len_fill:
    add w4, w3, w8
    cmp w4, w23
    b.hi inflate_raw.fail
inflate_raw.fill_lp:
    add x16, x19, x3    // mov [rbx + INF_LENGTHS + rcx], dl
    strb w2, [x16, #840]
    add w3, w3, #1
    subs w8, w8, #1
    b.ne inflate_raw.fill_lp
    b inflate_raw.len_dec
inflate_raw.len_lit:
    add x16, x19, x3    // mov [rbx + INF_LENGTHS + rcx], al
    strb w8, [x16, #840]
    add w3, w3, #1
    b inflate_raw.len_dec

inflate_raw.dyn_build_trees:
// EOB (256) must have non-zero code length
    // cmp byte [rbx + INF_LENGTHS + 256], 0
    ldrb w14, [x19, #1096]
    cbz w14, inflate_raw.fail
    add x0, x19, #64    // lea rdi, [rbx + INF_LIT_TREE]
    add x1, x19, #840    // lea rsi, [rbx + INF_LENGTHS]
    mov w2, w21
    call huff_build
    cmp x8, #0
    b.mi inflate_raw.fail
    add x0, x19, #672    // lea rdi, [rbx + INF_DIST_TREE]
    add x1, x19, x21    // lea rsi, [rbx + INF_LENGTHS + r12]
    add x1, x1, #840
    mov w2, w22
    call huff_build
    cmp x8, #0
    b.mi inflate_raw.fail

// --- Decode Huffman Symbols (shared by Fixed & Dynamic blocks) ---
inflate_raw.decode_huff:
    mov x0, x19
    add x1, x19, #64    // lea rsi, [rbx + INF_LIT_TREE]
    call huff_decode
    cmp x8, #0
    b.mi inflate_raw.fail
    cmp w8, #256
    b.eq inflate_raw.blk_done    // End of block
    b.hi inflate_raw.decode_len_dist

// Literal byte 0..255
    ldr x4, [x19, #40]    // mov r8, [rbx + INF_DST_POS]
    ldr x15, [x19, #32]    // cmp r8, [rbx + INF_DST_CAP]
    cmp x4, x15
    b.hs inflate_raw.fail
    ldr x5, [x19, #24]    // mov r9, [rbx + INF_DST_PTR]
    strb w8, [x5, x4]
    add x4, x4, #1
    str x4, [x19, #40]    // mov [rbx + INF_DST_POS], r8
    b inflate_raw.decode_huff

inflate_raw.decode_len_dist:
    sub w8, w8, #257
    cmp w8, #28
    b.hi inflate_raw.fail    // symbols 286..287 invalid
    adrp x4, len_base
    add x4, x4, :lo12:len_base
    ldrh w21, [x4, x8, lsl #1]
    adrp x4, len_extra
    add x4, x4, :lo12:len_extra
    ldrb w1, [x4, x8]
    cbz w1, inflate_raw.got_len
    mov x0, x19
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    add w21, w21, w8    // r12d = match length (3..258)
inflate_raw.got_len:
// Decode distance symbol
    mov x0, x19
    add x1, x19, #672    // lea rsi, [rbx + INF_DIST_TREE]
    call huff_decode
    cmp x8, #0
    b.mi inflate_raw.fail
    cmp w8, #29
    b.hi inflate_raw.fail    // dist codes 30..31 invalid
    adrp x4, dist_base
    add x4, x4, :lo12:dist_base
    ldrh w22, [x4, x8, lsl #1]
    adrp x4, dist_extra
    add x4, x4, :lo12:dist_extra
    ldrb w1, [x4, x8]
    cbz w1, inflate_raw.got_dist
    mov x0, x19
    call bits_read
    cmp x8, #0
    b.mi inflate_raw.fail
    add w22, w22, w8    // r13d = match distance (1..32768)
inflate_raw.got_dist:
// Validate distance & output capacity
    ldr x4, [x19, #40]    // mov r8, [rbx + INF_DST_POS]
    cmp x22, x4
    b.hi inflate_raw.fail    // distance reaches before start of output
    add x5, x4, x21
    ldr x15, [x19, #32]    // cmp r9, [rbx + INF_DST_CAP]
    cmp x5, x15
    b.hi inflate_raw.fail    // output buffer overflow

// Byte-by-byte LZ77 copy (handles overlapping dist < len safely)
    ldr x0, [x19, #24]    // mov rdi, [rbx + INF_DST_PTR]
    add x0, x0, x4    // write ptr
    mov x1, x0
    sub x1, x1, x22    // read ptr = write ptr - dist
    mov w3, w21
inflate_raw.lz_copy:
    ldrb w14, [x1]
    bfi x8, x14, #0, #8
    strb w8, [x0]
    add x1, x1, #1
    add x0, x0, #1
    subs w3, w3, #1
    b.ne inflate_raw.lz_copy
    str x5, [x19, #40]    // mov [rbx + INF_DST_POS], r9
    b inflate_raw.decode_huff

inflate_raw.blk_done:
    cbz w24, inflate_raw.block_loop

// Success! Store decompressed byte count
    ldr x4, [x20, #-48]
    cbz x4, inflate_raw.ok_ret
    ldr x8, [x19, #40]    // mov rax, [rbx + INF_DST_POS]
    str x8, [x4]
inflate_raw.ok_ret:
    mov w8, #0
    b inflate_raw.ret
inflate_raw.fail:
    mov x8, #-1
inflate_raw.ret:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

// ----------------------------------------------------------------------------
// inflate_zlib(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
// RFC 1950 zlib wrapper around raw DEFLATE.
// ----------------------------------------------------------------------------
inflate_zlib:
    cmp x1, #6
    b.lo inflate_zlib.fail
    ldrb w8, [x0]    // CMF
    mov w5, w8
    and w5, w5, #0xf
    cmp w5, #8    // CM == 8 (DEFLATE)
    b.ne inflate_zlib.fail
    mov w5, w8
    lsr w5, w5, #4
    cmp w5, #7    // CINFO <= 7 (32KB window)
    b.hi inflate_zlib.fail
    ldrb w9, [x0, #1]    // FLG
    lsl w8, w8, #8
    orr w8, w8, w9
// Check (CMF*256 + FLG) % 31 == 0
    str x2, [x28, #-8]!
    mov w2, #0
    mov w5, #31
    mov w15, w5
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    cmp w2, #0
    ldr x2, [x28], #8
    b.ne inflate_zlib.fail
// Reject preset dictionary (FDICT)
    tst w9, #0x20
    b.ne inflate_zlib.fail
    add x0, x0, #2
    sub x1, x1, #2
    b inflate_raw
inflate_zlib.fail:
    mov x8, #-1
    return

// ----------------------------------------------------------------------------
// inflate_gzip(rdi=src, rsi=src_len, rdx=dst, rcx=dst_cap, r8=out_len_ptr) -> rax
// RFC 1952 gzip wrapper around raw DEFLATE.
// ----------------------------------------------------------------------------
inflate_gzip:
    cmp x1, #18
    b.lo inflate_gzip.fail
    ldrb w14, [x0]
    cmp w14, #31
    b.ne inflate_gzip.fail
    ldrb w14, [x0, #1]
    cmp w14, #139
    b.ne inflate_gzip.fail
    ldrb w14, [x0, #2]    // CM == 8 (DEFLATE)
    cmp w14, #8
    b.ne inflate_gzip.fail
    ldrb w5, [x0, #3]    // FLG
    mov w9, #10    // header offset after fixed 10-byte header

// FEXTRA (bit 2)
    tst w5, #0x4
    b.eq inflate_gzip.chk_fname
    add x10, x9, #2
    cmp x10, x1
    b.hi inflate_gzip.fail
    ldrh w8, [x0, x9]
    add x9, x10, x8
    cmp x9, x1
    b.hi inflate_gzip.fail

inflate_gzip.chk_fname:
// FNAME (bit 3): NUL-terminated string
    tst w5, #0x8
    b.eq inflate_gzip.chk_fcomment
inflate_gzip.fn_loop:
    cmp x9, x1
    b.hs inflate_gzip.fail
    ldrb w14, [x0, x9]
    cbz w14, inflate_gzip.fn_end
    add x9, x9, #1
    b inflate_gzip.fn_loop
inflate_gzip.fn_end:
    add x9, x9, #1

inflate_gzip.chk_fcomment:
// FCOMMENT (bit 4): NUL-terminated string
    tst w5, #0x10
    b.eq inflate_gzip.chk_fhcrc
inflate_gzip.fc_loop:
    cmp x9, x1
    b.hs inflate_gzip.fail
    ldrb w14, [x0, x9]
    cbz w14, inflate_gzip.fc_end
    add x9, x9, #1
    b inflate_gzip.fc_loop
inflate_gzip.fc_end:
    add x9, x9, #1

inflate_gzip.chk_fhcrc:
// FHCRC (bit 1): 2-byte header CRC16
    tst w5, #0x2
    b.eq inflate_gzip.call_inflate
    add x9, x9, #2

inflate_gzip.call_inflate:
// Need at least 8 bytes left for CRC32 + ISIZE trailer
    add x10, x9, #8
    cmp x10, x1
    b.hi inflate_gzip.fail
    add x0, x0, x9
    sub x1, x1, x9
    sub x1, x1, #8
    b inflate_raw
inflate_gzip.fail:
    mov x8, #-1
    return
