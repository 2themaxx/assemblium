// Translated from src/render/woff.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/woff.asm - Pure x86-64 WOFF 1.0 Web Font Decoder & @font-face Loader
// Parses WOFF 1.0 headers + table directories, inflates zlib-compressed SFNT
// tables via inflate_zlib, rebuilds a valid big-endian SFNT (.ttf) buffer, and
// loads it directly into ttf.asm via ttf_load_memory. Also accepts raw .ttf.
// Zero C, zero libc, zero external libraries.

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_woff_active_buf:
    .skip 8
g_woff_active_cap:
    .skip 8

.section .text, "ax", %progbits
.balign 16

.global woff_load

// ============================================================================
// woff_load(rdi=data_ptr, rsi=data_len) -> rax = 1 ok, 0 err
// Accepts WOFF 1.0 ('wOFF') or raw TrueType (0x00010000 / 'true') web fonts.
// ============================================================================
woff_load:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #72    // 6 pushes + ret + 72 = 128 (16-byte aligned!)

// Locals:
// [rsp + 0]  = sfnt_buf (qword)
// [rsp + 8]  = sfnt_alloc_size (qword)
// [rsp + 16] = num_tables (dword)
// [rsp + 20] = total_sfnt_size (dword)
// [rsp + 24] = dst_off (qword)
// [rsp + 32] = out_len (qword)
// [rsp + 40] = orig_len (qword)
// [rsp + 48] = comp_len (qword)
// [rsp + 56] = src_off (qword)

    mov x19, x0    // data_ptr
    mov x21, x1    // data_len
    str xzr, [x28]
    str xzr, [x28, #8]

    cbz x19, woff_load.fail
    cmp x21, #64
    b.lo woff_load.fail
    mov x13, #0x2000000    // cmp r12, WOFF_MAX_SFNT_SIZE
    cmp x21, x13
    b.hi woff_load.fail

    ldr w8, [x19]    // magic (little-endian load of first 4 bytes)
    movz w13, #0x4f77    // cmp eax, WOFF_MAGIC_LE
    movk w13, #0x4646, lsl #16
    cmp w8, w13
    b.eq woff_load.decode_woff

// Check raw TrueType (.ttf): 0x00010000 BE or 'true'
    cmp w8, #256    // cmp eax, TTF_MAGIC_LE
    b.eq woff_load.load_raw_ttf
    movz w13, #0x7274    // cmp eax, TTF_TRUE_LE
    movk w13, #0x6575, lsl #16
    cmp w8, w13
    b.eq woff_load.load_raw_ttf
    b woff_load.fail

// ------------------------------------------------------------------------
// Raw .ttf path: copy into persistent mmap buffer and load via ttf_load_memory
// ------------------------------------------------------------------------
woff_load.load_raw_ttf:
    mov x8, x21
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #8]
    mov x0, x8
    call mem_alloc_pages
    cbz x8, woff_load.fail
    str x8, [x28]

    mov x0, x8
    mov x1, x19
    mov x2, x21
    call mem_copy

    ldr x0, [x28]
    mov x1, x21
    call ttf_load_memory
    cbz x8, woff_load.fail_free
    b woff_load.commit_buf

// ------------------------------------------------------------------------
// WOFF 1.0 path: parse 44-byte header + table directory, inflate tables
// ------------------------------------------------------------------------
woff_load.decode_woff:
// numTables at +12 (u16 BE)
    ldrh w22, [x19, #12]
    rev16 w14, w22
    bfi x22, x14, #0, #16
    cbz w22, woff_load.fail
    cmp w22, #256    // cmp r13d, WOFF_MAX_TABLES
    b.hi woff_load.fail
    str w22, [x28, #16]

// Verify directory fits in input buffer: 44 + numTables * 20 <= data_len
    mov x13, #20    // imul rax, r13, WOFF_DIR_SIZE
    mul x8, x22, x13
    add x8, x8, #44    // add rax, WOFF_HDR_SIZE
    cmp x8, x21
    b.hi woff_load.fail

// totalSfntSize at +16 (u32 BE)
    ldr w8, [x19, #16]
    rev w8, w8
    mov w3, w22
    lsl w3, w3, #4
    add w3, w3, #12    // min SFNT header + directory size
    cmp w8, w3
    b.lo woff_load.fail
    mov w13, #0x2000000    // cmp eax, WOFF_MAX_SFNT_SIZE
    cmp w8, w13
    b.hi woff_load.fail
    str w8, [x28, #20]

// Allocate page-aligned SFNT buffer with +4096 safety padding
    mov w2, w8
    add x2, x2, #4096
    add x2, x2, #4095
    and x2, x2, #0xfffffffffffff000
    str x2, [x28, #8]
    mov x0, x2
    call mem_alloc_pages
    cbz x8, woff_load.fail
    str x8, [x28]
    mov x23, x8    // sfnt_buf

// Zero SFNT header + directory area
    mov x0, x23
    mov w1, w22
    lsl w1, w1, #4
    add w1, w1, #12
    call mem_zero

// Write 12-byte SFNT Offset Table (big-endian)
    ldr w8, [x19, #4]    // flavor (already big-endian in WOFF header)
    str w8, [x23]

    mov w8, w22
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x23, #4]    // numTables (BE)

// Compute entrySelector = floor(log2(numTables)), searchRange = (1<<entrySelector)*16
    clz w3, w22    // entrySelector (numTables >= 1)
    eor w3, w3, #31
    mov w8, #1
    lsl w8, w8, w3
    lsl w8, w8, #4    // searchRange
    mov w2, w22
    lsl w2, w2, #4
    sub w2, w2, w8    // rangeShift = numTables*16 - searchRange

    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x23, #6]    // searchRange (BE)
    mov w8, w3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x23, #8]    // entrySelector (BE)
    mov w8, w2
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x23, #10]    // rangeShift (BE)

// Data payload begins immediately after SFNT table directory
    mov w8, w22
    lsl w8, w8, #4
    add w8, w8, #12
    str x8, [x28, #24]    // dst_off

// Loop over WOFF table directory entries i = 0 .. numTables-1
    mov w24, #0    // i = 0
woff_load.tbl_loop:
    cmp w24, w22
    b.hs woff_load.tbl_done

    mov x13, #20    // imul rax, r15, WOFF_DIR_SIZE
    mul x8, x24, x13
    add x4, x19, x8    // lea r8, [rbx + WOFF_HDR_SIZE + rax]  ; WoffTableEntry*
    add x4, x4, #44

    ldr w5, [x4]    // tag (4 bytes)
    ldr w8, [x4, #4]
    rev w8, w8
    str x8, [x28, #56]    // src_off
    ldr w3, [x4, #8]
    rev w3, w3
    str x3, [x28, #48]    // comp_len
    ldr w2, [x4, #12]
    rev w2, w2
    str x2, [x28, #40]    // orig_len
    ldr w9, [x4, #16]    // origChecksum (keep BE)

// Validate comp_len <= orig_len and src_off + comp_len <= data_len
    cmp x3, x2
    b.hi woff_load.fail_free
    add x10, x8, x3
    cmp x10, x21
    b.hi woff_load.fail_free

// Validate dst_off + orig_len fits in allocated SFNT buffer
    ldr x8, [x28, #24]    // dst_off
    add x10, x8, x2
    ldr x15, [x28, #8]
    cmp x10, x15
    b.hi woff_load.fail_free

// Write 16-byte SFNT table record at sfnt_buf + 12 + i*16
    mov x10, x24
    lsl x10, x10, #4
    add x10, x23, x10
    add x10, x10, #12
    str w5, [x10]    // tag
    str w9, [x10, #4]    // checkSum (BE)
    ldr w8, [x28, #24]
    rev w8, w8
    str w8, [x10, #8]    // offset (BE)
    ldr w8, [x28, #40]
    rev w8, w8
    str w8, [x10, #12]    // length (BE)

// Copy uncompressed table or inflate zlib-compressed table
    ldr x3, [x28, #48]    // comp_len
    ldr x2, [x28, #40]    // orig_len
    mov x0, x23
    ldr x15, [x28, #24]    // dst_ptr = sfnt_buf + dst_off
    add x0, x0, x15
    mov x1, x19
    ldr x15, [x28, #56]    // src_ptr = data_ptr + src_off
    add x1, x1, x15

    cmp x3, x2
    b.eq woff_load.tbl_copy

// Zlib-compressed table: inflate_zlib(src, comp_len, dst, orig_len, &out_len)
    str xzr, [x28, #32]
    mov x0, x1    // src
    mov x1, x3    // src_len
    mov x2, x23
    ldr x15, [x28, #24]    // dst
    add x2, x2, x15
    ldr x3, [x28, #40]    // dst_cap = orig_len
    add x4, x28, #32    // out_len_ptr
    call inflate_zlib
    cbnz x8, woff_load.fail_free
    ldr x8, [x28, #32]
    ldr x15, [x28, #40]
    cmp x8, x15
    b.ne woff_load.fail_free
    b woff_load.tbl_advance

woff_load.tbl_copy:
    cbz x2, woff_load.tbl_advance
    call mem_copy

woff_load.tbl_advance:
// Pad table payload to 4-byte boundary (zero-filled)
    ldr x8, [x28, #24]
    ldr x15, [x28, #40]
    add x8, x8, x15
    mov x3, x8
    add x3, x3, #3
    and x3, x3, #0xfffffffffffffffc
woff_load.pad_loop:
    cmp x8, x3
    b.hs woff_load.pad_done
    strb wzr, [x23, x8]
    add x8, x8, #1
    b woff_load.pad_loop
woff_load.pad_done:
    str x3, [x28, #24]
    add w24, w24, #1
    b woff_load.tbl_loop

woff_load.tbl_done:
// Load rebuilt SFNT buffer directly into ttf.asm
    mov x0, x23
    ldr x1, [x28, #24]
    call ttf_load_memory
    cbz x8, woff_load.fail_free

woff_load.commit_buf:
// Keep newly loaded SFNT buffer alive; free any previously loaded WOFF buffer
    adrp x16, g_woff_active_buf
    ldr x0, [x16, :lo12:g_woff_active_buf]
    adrp x16, g_woff_active_cap
    ldr x1, [x16, :lo12:g_woff_active_cap]
    ldr x8, [x28]
    ldr x3, [x28, #8]
    adrp x16, g_woff_active_buf
    str x8, [x16, :lo12:g_woff_active_buf]
    adrp x16, g_woff_active_cap
    str x3, [x16, :lo12:g_woff_active_cap]
    cbz x0, woff_load.ret_ok
    call mem_free_pages
woff_load.ret_ok:
    mov w8, #1
    b woff_load.epilogue

woff_load.fail_free:
    ldr x0, [x28]
    ldr x1, [x28, #8]
    cbz x0, woff_load.fail
    call mem_free_pages
woff_load.fail:
    mov w8, #0
woff_load.epilogue:
    add x28, x28, #72
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return
