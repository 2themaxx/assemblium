// Translated from src/render/woff2.asm by arm64/tools/x2a.py. Do not edit: change the
// source, the translator or a file in arm64/overrides, then run "make arm64-gen".

.include "macros.inc"

// src/render/woff2.asm - Pure x86-64 W3C WOFF2 Web Font Decoder
// Parses 48-byte 'wOF2' header + compact table directory (63 known tags + custom),
// decompresses single Brotli stream via brotli_decompress, reconstructs transformed
// glyf + loca tables (255UInt16, signed triplet coordinates, simple + composite
// glyphs, bounding boxes) and optional transformed hmtx tables, builds a valid
// big-endian SFNT (.ttf) buffer, and loads it via ttf_load_memory.
// Zero C, zero libc, zero external libraries. System V AMD64 ABI.

// Directory entry layout (32 bytes each, up to 256 entries = 8192 bytes)

// Scratch workspace offsets (total 512 KB + dynamic glyph arrays)

.section .rodata, "a", %progbits
.balign 4

// W3C WOFF2 Section 5 Table 1: 63 Known SFNT Table Tags (4 bytes each = 252 bytes)
woff2_known_tags:
    .ascii "cmap"
    .ascii "head"
    .ascii "hhea"
    .ascii "hmtx"
    .ascii "maxp"
    .ascii "name"
    .ascii "OS/2"
    .ascii "post"
    .ascii "cvt "
    .ascii "fpgm"
    .ascii "glyf"
    .ascii "loca"
    .ascii "prep"
    .ascii "CFF "
    .ascii "VORG"
    .ascii "EBDT"
    .ascii "EBLC"
    .ascii "gasp"
    .ascii "hdmx"
    .ascii "kern"
    .ascii "LTSH"
    .ascii "PCLT"
    .ascii "VDMX"
    .ascii "vhea"
    .ascii "vmtx"
    .ascii "BASE"
    .ascii "GDEF"
    .ascii "GPOS"
    .ascii "GSUB"
    .ascii "EBSC"
    .ascii "JSTF"
    .ascii "MATH"
    .ascii "CBDT"
    .ascii "CBLC"
    .ascii "COLR"
    .ascii "CPAL"
    .ascii "SVG "
    .ascii "sbix"
    .ascii "acnt"
    .ascii "avar"
    .ascii "bdat"
    .ascii "bloc"
    .ascii "bsln"
    .ascii "cvar"
    .ascii "fdsc"
    .ascii "feat"
    .ascii "fmtx"
    .ascii "fvar"
    .ascii "gvar"
    .ascii "hsty"
    .ascii "just"
    .ascii "lcar"
    .ascii "mort"
    .ascii "morx"
    .ascii "opbd"
    .ascii "prop"
    .ascii "trak"
    .ascii "Zapf"
    .ascii "Silf"
    .ascii "Glat"
    .ascii "Gloc"
    .ascii "Feat"
    .ascii "Sill"

.section .bss, "aw", %nobits
.balign 8
.balign 8
g_woff2_active_buf:
    .skip 8
g_woff2_active_cap:
    .skip 8

.section .text, "ax", %progbits
.balign 16

.global woff2_load

// ----------------------------------------------------------------------------
// Internal: w2_read_u128(rdi=cur_ptr_ptr, rsi=end_ptr, rdx=val_out) -> rax (0 ok, -1 err)
// W3C WOFF2 Section 2.5.2 UIntBase128 decoder.
// ----------------------------------------------------------------------------
w2_read_u128:
    ldr x4, [x0]    // p
    mov w8, #0    // accum = 0
    mov w3, #0    // byte count 0..4
w2_read_u128.lp:
    cmp x4, x1
    b.hs w2_read_u128.err
    ldrb w5, [x4]
    add x4, x4, #1
// Leading 0x80 is invalid
    cbnz w3, w2_read_u128.chk_ovf
    cmp w5, #128
    b.eq w2_read_u128.err
w2_read_u128.chk_ovf:
// If top 7 bits of accum are non-zero, shifting left by 7 overflows u32
    tst w8, #0xfe000000
    b.ne w2_read_u128.err
    lsl w8, w8, #7
    mov w9, w5
    and w9, w9, #0x7f
    orr w8, w8, w9
    tst w5, #0x80
    b.eq w2_read_u128.ok
    add w3, w3, #1
    cmp w3, #5
    b.lo w2_read_u128.lp
w2_read_u128.err:
    mov x8, #-1
    return
w2_read_u128.ok:
    str x4, [x0]
    str w8, [x2]
    mov w8, #0
    return

// ----------------------------------------------------------------------------
// Internal: w2_read_255u16(rdi=cur_ptr_ptr, rsi=end_ptr, rdx=val_out) -> rax (0 ok, -1 err)
// W3C WOFF2 Section 2.5.1 255UInt16 decoder.
// ----------------------------------------------------------------------------
w2_read_255u16:
    ldr x4, [x0]
    cmp x4, x1
    b.hs w2_read_255u16.err
    ldrb w8, [x4]
    add x4, x4, #1
    cmp w8, #253
    b.eq w2_read_255u16.word_code
    cmp w8, #255
    b.eq w2_read_255u16.one_more_1
    cmp w8, #254
    b.eq w2_read_255u16.one_more_2
    str x4, [x0]
    str w8, [x2]
    mov w8, #0
    return
w2_read_255u16.word_code:
    add x5, x4, #2
    cmp x5, x1
    b.hi w2_read_255u16.err
    ldrh w8, [x4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    str x5, [x0]
    str w8, [x2]
    mov w8, #0
    return
w2_read_255u16.one_more_1:
    cmp x4, x1
    b.hs w2_read_255u16.err
    ldrb w8, [x4]
    add x4, x4, #1
    add w8, w8, #253
    str x4, [x0]
    str w8, [x2]
    mov w8, #0
    return
w2_read_255u16.one_more_2:
    cmp x4, x1
    b.hs w2_read_255u16.err
    ldrb w8, [x4]
    add x4, x4, #1
    add w8, w8, #506
    str x4, [x0]
    str w8, [x2]
    mov w8, #0
    return
w2_read_255u16.err:
    mov x8, #-1
    return

// ============================================================================
// woff2_load(rdi=data_ptr, rsi=data_len) -> rax = 1 ok, 0 err
// ============================================================================
// Stack frame locals (rbp-relative; rbx..r15 saved at [rbp-8..rbp-40]):
// Transformed glyf substream cursors & ends
// Per-glyph temps

woff2_load:
    str x20, [x28, #-8]!
    mov x20, x28
    stp x21, x19, [x28, #-16]!
    stp x23, x22, [x28, #-16]!
    str x24, [x28, #-8]!
    sub x28, x28, #376    // sub rsp, W2_FRAME

    str x0, [x20, #-48]    // mov [rbp - W2_DATA_PTR], rdi
    str x1, [x20, #-56]    // mov [rbp - W2_DATA_LEN], rsi
    str xzr, [x20, #-64]    // mov qword [rbp - W2_DECOMP_PTR], 0
    str xzr, [x20, #-80]    // mov qword [rbp - W2_DECOMP_CAP], 0
    str xzr, [x20, #-88]    // mov qword [rbp - W2_SFNT_PTR], 0
    str xzr, [x20, #-96]    // mov qword [rbp - W2_SFNT_CAP], 0
    str xzr, [x20, #-112]    // mov qword [rbp - W2_SCRATCH], 0
    str xzr, [x20, #-120]    // mov qword [rbp - W2_SCRATCH_CAP], 0
    mov w14, #-1    // mov dword [rbp - W2_GLYF_IDX], -1
    str w14, [x20, #-140]
    mov w14, #-1    // mov dword [rbp - W2_LOCA_IDX], -1
    str w14, [x20, #-144]
    mov w14, #-1    // mov dword [rbp - W2_HMTX_IDX], -1
    str w14, [x20, #-148]
    mov w14, #-1    // mov dword [rbp - W2_HEAD_IDX], -1
    str w14, [x20, #-152]
    mov w14, #-1    // mov dword [rbp - W2_HHEA_IDX], -1
    str w14, [x20, #-156]
    mov w14, #-1    // mov dword [rbp - W2_MAXP_IDX], -1
    str w14, [x20, #-160]
    str wzr, [x20, #-164]    // mov dword [rbp - W2_NUM_GLYPHS], 0
    str wzr, [x20, #-168]    // mov dword [rbp - W2_INDEX_FMT], 0
    str wzr, [x20, #-172]    // mov dword [rbp - W2_NUM_HMETRICS], 0

// 1. Validate 48-byte WOFF2 header
    cbz x0, woff2_load.fail
    cmp x1, #48    // cmp rsi, WOFF2_HDR_SIZE
    b.lo woff2_load.fail
    mov x13, #0x2000000    // cmp rsi, WOFF2_MAX_SFNT
    cmp x1, x13
    b.hi woff2_load.fail

    ldr w14, [x0]    // cmp dword [rdi + 0], WOFF2_MAGIC_LE
    movz w13, #0x4f77
    movk w13, #0x3246, lsl #16
    cmp w14, w13
    b.ne woff2_load.fail

    ldr w8, [x0, #4]    // flavor (keep big-endian)
    str w8, [x20, #-128]    // mov [rbp - W2_FLAVOR], eax

    ldr w8, [x0, #8]
    rev w8, w8    // length
    cmp x8, x1
    b.hi woff2_load.fail
    cmp w8, #48    // cmp eax, WOFF2_HDR_SIZE
    b.lo woff2_load.fail

    ldrh w8, [x0, #12]
    rev16 w14, w8    // numTables
    bfi x8, x14, #0, #16
    cbz w8, woff2_load.fail
    cmp w8, #256    // cmp eax, WOFF2_MAX_TABLES
    b.hi woff2_load.fail
    str w8, [x20, #-124]    // mov [rbp - W2_NUM_TABLES], eax

    ldr w8, [x0, #16]
    rev w8, w8    // totalSfntSize
    mov w13, #0x2000000    // cmp eax, WOFF2_MAX_SFNT
    cmp w8, w13
    b.hi woff2_load.fail
    str w8, [x20, #-132]    // mov [rbp - W2_TOTAL_SFNT], eax

    ldr w8, [x0, #20]
    rev w8, w8    // totalCompressedSize
    cbz w8, woff2_load.fail
    str w8, [x20, #-136]    // mov [rbp - W2_COMP_SIZE], eax

// Allocate initial scratch buffer (256 KB covers dir + points; grown if >16K glyphs)
    mov w0, #0x80000
    call mem_alloc_pages
    cbz x8, woff2_load.fail
    str x8, [x20, #-112]    // mov [rbp - W2_SCRATCH], rax
    mov x14, #0x80000    // mov qword [rbp - W2_SCRATCH_CAP], 512 * 1024
    str x14, [x20, #-120]

// 2. Parse WOFF2 Table Directory starting at offset 48
    ldr x19, [x20, #-48]    // mov rbx, [rbp - W2_DATA_PTR]
    add x8, x19, #48    // lea rax, [rbx + WOFF2_HDR_SIZE]
    sub x16, x20, #320    // mov [rbp - W2_CUR_PTR], rax
    str x8, [x16]
    ldr x1, [x20, #-56]    // mov rsi, [rbp - W2_DATA_LEN]
    add x21, x19, x1    // data_end
    ldr x22, [x20, #-112]    // mov r13, [rbp - W2_SCRATCH]  ; dir base (W2S_DIR == 0)
    mov w23, #0    // table index i = 0
    mov w24, #0    // running decompressed stream offset

woff2_load.dir_lp:
    ldr w15, [x20, #-124]    // cmp r14d, [rbp - W2_NUM_TABLES]
    cmp w23, w15
    b.hs woff2_load.dir_done

    sub x16, x20, #320    // mov r8, [rbp - W2_CUR_PTR]
    ldr x4, [x16]
    cmp x4, x21
    b.hs woff2_load.fail
    ldrb w8, [x4]    // flags byte
    add x4, x4, #1
    sub x16, x20, #320    // mov [rbp - W2_CUR_PTR], r8
    str x4, [x16]

    mov w3, w8
    and w3, w3, #0x3f    // tag_idx (0..63)
    mov w2, w8
    lsr w2, w2, #6    // xform_ver (0..3)

    cmp w3, #63
    b.eq woff2_load.custom_tag
    adrp x5, woff2_known_tags
    add x5, x5, :lo12:woff2_known_tags
    ldr w5, [x5, x3, lsl #2]    // 4-byte ASCII tag
    b woff2_load.got_tag
woff2_load.custom_tag:
    add x9, x4, #4
    cmp x9, x21
    b.hi woff2_load.fail
    ldr w5, [x4]
    sub x16, x20, #320    // mov [rbp - W2_CUR_PTR], r10
    str x9, [x16]
woff2_load.got_tag:
// Store tag & flags in directory entry
    mov x9, x23
    lsl x9, x9, #5    // * W2D_SIZE (32)
    add x9, x22, x9
    str w5, [x9]    // mov [r10 + W2D_TAG], r9d

// Determine if table is transformed:
//   glyf/loca: transformed iff xform_ver == 0 (3 = untransformed)
//   all others: transformed iff xform_ver != 0 (0 = untransformed)
    mov w10, #0    // is_xform = 0
    movz w13, #0x6c67
    movk w13, #0x6679, lsl #16
    cmp w5, w13
    b.eq woff2_load.chk_gl_xform
    movz w13, #0x6f6c
    movk w13, #0x6163, lsl #16
    cmp w5, w13
    b.eq woff2_load.chk_gl_xform
    cbz w2, woff2_load.set_dflags
    mov w10, #256    // transformed
    b woff2_load.set_dflags
woff2_load.chk_gl_xform:
    cmp w2, #3
    b.eq woff2_load.set_dflags
    cbnz w2, woff2_load.fail    // invalid xform_ver for glyf/loca
    mov w10, #256    // transformed
woff2_load.set_dflags:
    orr w8, w8, w10
    str w8, [x9, #4]    // mov [r10 + W2D_FLAGS], eax

// Record special table indices
    movz w13, #0x6c67
    movk w13, #0x6679, lsl #16
    cmp w5, w13
    b.ne woff2_load.chk_t_loca
    str w23, [x20, #-140]    // mov [rbp - W2_GLYF_IDX], r14d
    b woff2_load.read_lens
woff2_load.chk_t_loca:
    movz w13, #0x6f6c
    movk w13, #0x6163, lsl #16
    cmp w5, w13
    b.ne woff2_load.chk_t_hmtx
    str w23, [x20, #-144]    // mov [rbp - W2_LOCA_IDX], r14d
    b woff2_load.read_lens
woff2_load.chk_t_hmtx:
    movz w13, #0x6d68
    movk w13, #0x7874, lsl #16
    cmp w5, w13
    b.ne woff2_load.chk_t_head
    str w23, [x20, #-148]    // mov [rbp - W2_HMTX_IDX], r14d
    b woff2_load.read_lens
woff2_load.chk_t_head:
    movz w13, #0x6568
    movk w13, #0x6461, lsl #16
    cmp w5, w13
    b.ne woff2_load.chk_t_hhea
    str w23, [x20, #-152]    // mov [rbp - W2_HEAD_IDX], r14d
    b woff2_load.read_lens
woff2_load.chk_t_hhea:
    movz w13, #0x6868
    movk w13, #0x6165, lsl #16
    cmp w5, w13
    b.ne woff2_load.chk_t_maxp
    str w23, [x20, #-156]    // mov [rbp - W2_HHEA_IDX], r14d
    b woff2_load.read_lens
woff2_load.chk_t_maxp:
    movz w13, #0x616d
    movk w13, #0x7078, lsl #16
    cmp w5, w13
    b.ne woff2_load.read_lens
    str w23, [x20, #-160]    // mov [rbp - W2_MAXP_IDX], r14d

woff2_load.read_lens:
// Read origLength (UIntBase128)
    str x9, [x28, #-8]!
    sub x0, x20, #320    // lea rdi, [rbp - W2_CUR_PTR]
    mov x1, x21
    sub x2, x20, #328    // lea rdx, [rbp - W2_TMP_U32]
    call w2_read_u128
    ldr x9, [x28], #8
    cmp x8, #0
    b.mi woff2_load.fail
    sub x16, x20, #328    // mov eax, [rbp - W2_TMP_U32]
    ldr w8, [x16]
    str w8, [x9, #8]    // mov [r10 + W2D_ORIG_LEN], eax
    str w8, [x9, #12]    // mov [r10 + W2D_XFORM_LEN], eax

// If transformed, read transformLength (UIntBase128)
    ldr w14, [x9, #4]    // test dword [r10 + W2D_FLAGS], 0x100
    tst w14, #0x100
    b.eq woff2_load.set_src_off
    str x9, [x28, #-8]!
    sub x0, x20, #320    // lea rdi, [rbp - W2_CUR_PTR]
    mov x1, x21
    sub x2, x20, #328    // lea rdx, [rbp - W2_TMP_U32]
    call w2_read_u128
    ldr x9, [x28], #8
    cmp x8, #0
    b.mi woff2_load.fail
    sub x16, x20, #328    // mov eax, [rbp - W2_TMP_U32]
    ldr w8, [x16]
    str w8, [x9, #12]    // mov [r10 + W2D_XFORM_LEN], eax

woff2_load.set_src_off:
    str x24, [x9, #16]    // mov [r10 + W2D_SRC_OFF], r15
    ldr w8, [x9, #12]    // mov eax, [r10 + W2D_XFORM_LEN]
    add x24, x24, x8    // advance stream offset
    add w23, w23, #1
    b woff2_load.dir_lp

woff2_load.dir_done:
// 3. Decompress single Brotli stream starting at W2_CUR_PTR
    sub x16, x20, #320    // mov r8, [rbp - W2_CUR_PTR]
    ldr x4, [x16]
    ldr w3, [x20, #-136]    // mov ecx, [rbp - W2_COMP_SIZE]
    add x8, x4, x3
    cmp x8, x21
    b.hi woff2_load.fail

    mov x0, x4
    mov x1, x3
    sub x2, x20, #64    // lea rdx, [rbp - W2_DECOMP_PTR]
    sub x3, x20, #72    // lea rcx, [rbp - W2_DECOMP_LEN]
    sub x4, x20, #80    // lea r8,  [rbp - W2_DECOMP_CAP]
    call brotli_decompress
    cmp x8, #0
    b.mi woff2_load.fail

// Verify decompressed stream covers all table payloads
    ldr x15, [x20, #-72]    // cmp r15, [rbp - W2_DECOMP_LEN]
    cmp x24, x15
    b.hi woff2_load.fail

// Extract numGlyphs from maxp and numHMetrics from hhea if present
    ldr x23, [x20, #-64]    // mov r14, [rbp - W2_DECOMP_PTR]
    ldr w8, [x20, #-160]    // mov eax, [rbp - W2_MAXP_IDX]
    cmp w8, #0
    b.mi woff2_load.chk_hhea_meta
    lsl w8, w8, #5
    add x16, x22, x8    // cmp dword [r13 + rax + W2D_XFORM_LEN], 6
    ldr w14, [x16, #12]
    cmp w14, #6
    b.lo woff2_load.chk_hhea_meta
    add x16, x22, x8    // mov r8, [r13 + rax + W2D_SRC_OFF]
    ldr x4, [x16, #16]
    add x16, x23, x4
    ldrh w3, [x16, #4]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    str w3, [x20, #-164]    // mov [rbp - W2_NUM_GLYPHS], ecx

woff2_load.chk_hhea_meta:
    ldr w8, [x20, #-156]    // mov eax, [rbp - W2_HHEA_IDX]
    cmp w8, #0
    b.mi woff2_load.alloc_sfnt
    lsl w8, w8, #5
    add x16, x22, x8    // cmp dword [r13 + rax + W2D_XFORM_LEN], 36
    ldr w14, [x16, #12]
    cmp w14, #36
    b.lo woff2_load.alloc_sfnt
    add x16, x22, x8    // mov r8, [r13 + rax + W2D_SRC_OFF]
    ldr x4, [x16, #16]
    add x16, x23, x4
    ldrh w3, [x16, #34]
    rev16 w14, w3
    bfi x3, x14, #0, #16
    str w3, [x20, #-172]    // mov [rbp - W2_NUM_HMETRICS], ecx

woff2_load.alloc_sfnt:
// Allocate generous SFNT output buffer: max(totalSfntSize * 2 + 65536, 256 KB), capped 32 MB
    ldr w8, [x20, #-132]    // mov eax, [rbp - W2_TOTAL_SFNT]
    lsl x8, x8, #1
    add x8, x8, #65536
    cmp x8, #262144
    b.hs woff2_load.sfnt_cap_hi
    mov w8, #0x40000
woff2_load.sfnt_cap_hi:
    mov x13, #0x2000000    // cmp rax, WOFF2_MAX_SFNT
    cmp x8, x13
    b.ls woff2_load.sfnt_cap_align
    mov w8, #0x2000000    // mov eax, WOFF2_MAX_SFNT
woff2_load.sfnt_cap_align:
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x20, #-96]    // mov [rbp - W2_SFNT_CAP], rax
    mov x0, x8
    call mem_alloc_pages
    cbz x8, woff2_load.fail
    str x8, [x20, #-88]    // mov [rbp - W2_SFNT_PTR], rax
    mov x24, x8    // sfnt_buf

// Write 12-byte SFNT Offset Table
    ldr w3, [x20, #-124]    // mov ecx, [rbp - W2_NUM_TABLES]
    mov w0, w3
    lsl w0, w0, #4
    add w0, w0, #12    // header + directory size
    str x0, [x20, #-104]    // mov [rbp - W2_SFNT_POS], rdi  ; first table data offset
    str x0, [x28, #-8]!
    mov x0, x24
    ldr w1, [x20, #-104]    // mov esi, [rbp - W2_SFNT_POS]
    call mem_zero
    ldr x0, [x28], #8

    ldr w8, [x20, #-128]    // mov eax, [rbp - W2_FLAVOR]
    str w8, [x24]    // flavor (BE)
    ldr w3, [x20, #-124]    // mov ecx, [rbp - W2_NUM_TABLES]
    mov w8, w3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x24, #4]    // numTables (BE)
    clz w2, w3    // entrySelector
    eor w2, w2, #31
    mov w8, #1
    str x3, [x28, #-8]!
    mov w3, w2
    lsl w8, w8, w3
    ldr x3, [x28], #8
    lsl w8, w8, #4    // searchRange
    mov w4, w3
    lsl w4, w4, #4
    sub w4, w4, w8    // rangeShift
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x24, #6]
    mov w8, w2
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x24, #8]
    mov w8, w4
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x24, #10]

// 4. Copy all UNTRANSFORMED tables into SFNT buffer first
    mov w21, #0    // i = 0
woff2_load.copy_plain_lp:
    ldr w15, [x20, #-124]    // cmp r12d, [rbp - W2_NUM_TABLES]
    cmp w21, w15
    b.hs woff2_load.reconstruct_glyf
    mov x8, x21
    lsl x8, x8, #5
    add x19, x22, x8    // W2D entry
    ldr w14, [x19, #4]    // test dword [rbx + W2D_FLAGS], 0x100
    tst w14, #0x100
    b.ne woff2_load.copy_plain_next    // skip transformed tables for now

    ldr w8, [x19, #8]    // mov eax, [rbx + W2D_ORIG_LEN]
    ldr x4, [x20, #-104]    // mov r8, [rbp - W2_SFNT_POS]
    add x5, x4, x8
    add x5, x5, #4
    ldr x15, [x20, #-96]    // cmp r9, [rbp - W2_SFNT_CAP]
    cmp x5, x15
    b.hi woff2_load.fail

    str w4, [x19, #24]    // mov [rbx + W2D_SFNT_OFF], r8d
    str w8, [x19, #28]    // mov [rbx + W2D_SFNT_LEN], eax

    cbz w8, woff2_load.copy_plain_pad
    add x0, x24, x4
    ldr x1, [x20, #-64]    // mov rsi, [rbp - W2_DECOMP_PTR]
    ldr x15, [x19, #16]    // add rsi, [rbx + W2D_SRC_OFF]
    add x1, x1, x15
    mov w2, w8
    call mem_copy
woff2_load.copy_plain_pad:
    ldr x8, [x20, #-104]    // mov rax, [rbp - W2_SFNT_POS]
    ldr w3, [x19, #8]    // mov ecx, [rbx + W2D_ORIG_LEN]
    add x8, x8, x3
    add x8, x8, #3
    and x8, x8, #0xfffffffffffffffc
    str x8, [x20, #-104]    // mov [rbp - W2_SFNT_POS], rax
woff2_load.copy_plain_next:
    add w21, w21, #1
    b woff2_load.copy_plain_lp

// ========================================================================
// 5. Reconstruct Transformed 'glyf' and 'loca' Tables (W3C WOFF2 Section 5.1)
// ========================================================================
woff2_load.reconstruct_glyf:
    ldr w8, [x20, #-140]    // mov eax, [rbp - W2_GLYF_IDX]
    cmp w8, #0
    b.mi woff2_load.reconstruct_hmtx
    lsl w8, w8, #5
    add x19, x22, x8
    ldr w14, [x19, #4]    // test dword [rbx + W2D_FLAGS], 0x100
    tst w14, #0x100
    b.eq woff2_load.reconstruct_hmtx    // glyf was untransformed (already copied)

    ldr x4, [x20, #-64]    // mov r8, [rbp - W2_DECOMP_PTR]
    ldr x15, [x19, #16]    // add r8, [rbx + W2D_SRC_OFF]  ; glyf xform header ptr
    add x4, x4, x15
    ldr w5, [x19, #12]    // mov r9d, [rbx + W2D_XFORM_LEN]
    cmp w5, #36
    b.lo woff2_load.fail
    add x9, x4, x5    // glyf xform end

// Parse 36-byte transformed glyf header (BE)
    ldrh w8, [x4]
    rev16 w14, w8    // version (0 or 1)
    bfi x8, x14, #0, #16
    cmp w8, #1
    b.hi woff2_load.fail
    ldrh w3, [x4, #2]
    rev16 w14, w3    // optionFlags
    bfi x3, x14, #0, #16
    sub x16, x20, #384    // mov [rbp - W2_OPT_FLAGS], ecx
    str w3, [x16]
    ldrh w8, [x4, #4]
    rev16 w14, w8    // numGlyphs
    bfi x8, x14, #0, #16
    str w8, [x20, #-164]    // mov [rbp - W2_NUM_GLYPHS], eax
    ldrh w3, [x4, #6]
    rev16 w14, w3    // indexFormat (0 or 1)
    bfi x3, x14, #0, #16
    cmp w3, #1
    b.hi woff2_load.fail
    str w3, [x20, #-168]    // mov [rbp - W2_INDEX_FMT], ecx

// Ensure scratch has room for loca_offs ((numGlyphs+1)*4) + glyph_xmin (numGlyphs*2)
    ldr w8, [x20, #-164]    // mov eax, [rbp - W2_NUM_GLYPHS]
    add w8, w8, #1
    mov x13, #6
    mul x8, x8, x13
    add x8, x8, #167936    // add rax, W2S_FIXED_SIZE + 4096
    ldr x15, [x20, #-120]    // cmp rax, [rbp - W2_SCRATCH_CAP]
    cmp x8, x15
    b.ls woff2_load.setup_glyf_arrs
    add x8, x8, #4095
    and x8, x8, #0xfffffffffffff000
    str x8, [x28, #-8]!
    mov x0, x8
    call mem_alloc_pages
    ldr x3, [x28], #8
    cbz x8, woff2_load.fail
    stp x3, x8, [x28, #-16]!
    mov x0, x8
    mov x1, x22
    movz w2, #0x8000    // mov edx, W2S_FIXED_SIZE
    movk w2, #0x2, lsl #16
    call mem_copy
    mov x0, x22
    ldr x1, [x20, #-120]    // mov rsi, [rbp - W2_SCRATCH_CAP]
    call mem_free_pages
    ldp x3, x8, [x28], #16
    str x8, [x20, #-112]    // mov [rbp - W2_SCRATCH], rax
    str x3, [x20, #-120]    // mov [rbp - W2_SCRATCH_CAP], rcx
    mov x22, x8

woff2_load.setup_glyf_arrs:
    add x8, x22, #163840    // lea rax, [r13 + W2S_FIXED_SIZE]
    str x8, [x20, #-184]    // mov [rbp - W2_LOCA_ARR], rax
    ldr w3, [x20, #-164]    // mov ecx, [rbp - W2_NUM_GLYPHS]
    add w3, w3, #1
    lsl w3, w3, #2
    add x8, x8, x3
    str x8, [x20, #-192]    // mov [rbp - W2_XMIN_ARR], rax

// Compute the 7 substream pointers & ends from header[8..35]
    add x10, x4, #36    // cursor

// Substream 0: nContourStream
    ldr w8, [x4, #8]
    rev w8, w8
    str x10, [x20, #-200]    // mov [rbp - W2_S_NCONTOUR], r11
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    str x10, [x20, #-208]    // mov [rbp - W2_E_NCONTOUR], r11

// Substream 1: nPointsStream
    ldr w8, [x4, #12]
    rev w8, w8
    str x10, [x20, #-216]    // mov [rbp - W2_S_NPOINTS], r11
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    str x10, [x20, #-224]    // mov [rbp - W2_E_NPOINTS], r11

// Substream 2: flagStream
    ldr w8, [x4, #16]
    rev w8, w8
    str x10, [x20, #-232]    // mov [rbp - W2_S_FLAG], r11
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    str x10, [x20, #-240]    // mov [rbp - W2_E_FLAG], r11

// Substream 3: glyphStream
    ldr w8, [x4, #20]
    rev w8, w8
    str x10, [x20, #-248]    // mov [rbp - W2_S_GLYPH], r11
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    str x10, [x20, #-256]    // mov [rbp - W2_E_GLYPH], r11

// Substream 4: compositeStream
    ldr w8, [x4, #24]
    rev w8, w8
    sub x16, x20, #264    // mov [rbp - W2_S_COMP], r11
    str x10, [x16]
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    sub x16, x20, #272    // mov [rbp - W2_E_COMP], r11
    str x10, [x16]

// Substream 5: bboxStream (starts with bboxBitmap of ((numGlyphs+31)>>5)*4 bytes)
    ldr w8, [x4, #28]
    rev w8, w8
    sub x16, x20, #280    // mov [rbp - W2_S_BBOX_BM], r11
    str x10, [x16]
    mov x3, x10
    add x3, x3, x8
    cmp x3, x9
    b.hi woff2_load.fail
    sub x16, x20, #296    // mov [rbp - W2_E_BBOX], rcx
    str x3, [x16]
    ldr w2, [x20, #-164]    // mov edx, [rbp - W2_NUM_GLYPHS]
    add w2, w2, #31
    lsr w2, w2, #5
    lsl w2, w2, #2    // bboxBitmapSize
    add x10, x10, x2
    cmp x10, x3
    b.hi woff2_load.fail
    sub x16, x20, #288    // mov [rbp - W2_S_BBOX], r11
    str x10, [x16]
    mov x10, x3

// Substream 6: instructionStream
    ldr w8, [x4, #32]
    rev w8, w8
    sub x16, x20, #304    // mov [rbp - W2_S_INSTR], r11
    str x10, [x16]
    add x10, x10, x8
    cmp x10, x9
    b.hi woff2_load.fail
    sub x16, x20, #312    // mov [rbp - W2_E_INSTR], r11
    str x10, [x16]

// Optional overlapSimpleBitmap if optionFlags & 1
    sub x16, x20, #392    // mov qword [rbp - W2_OVERLAP_BM], 0
    str xzr, [x16]
    sub x16, x20, #384    // test dword [rbp - W2_OPT_FLAGS], 1
    ldr w14, [x16]
    tst w14, #0x1
    b.eq woff2_load.glyf_loop_start
    sub x16, x20, #392    // mov [rbp - W2_OVERLAP_BM], r11
    str x10, [x16]

woff2_load.glyf_loop_start:
    ldr x8, [x20, #-104]    // mov rax, [rbp - W2_SFNT_POS]
    sub x16, x20, #336    // mov [rbp - W2_GLYF_START], rax
    str x8, [x16]
    sub x16, x20, #344    // mov dword [rbp - W2_GLYPH_IDX], 0
    str wzr, [x16]

woff2_load.glyph_lp:
    sub x16, x20, #344    // mov r12d, [rbp - W2_GLYPH_IDX]
    ldr w21, [x16]
    ldr w15, [x20, #-164]    // cmp r12d, [rbp - W2_NUM_GLYPHS]
    cmp w21, w15
    b.hs woff2_load.glyf_done

// Record loca[g] = sfnt_pos - glyf_start
    ldr x8, [x20, #-104]    // mov rax, [rbp - W2_SFNT_POS]
    sub x16, x20, #336    // sub rax, [rbp - W2_GLYF_START]
    ldr x15, [x16]
    sub x8, x8, x15
    ldr x4, [x20, #-184]    // mov r8, [rbp - W2_LOCA_ARR]
    str w8, [x4, x21, lsl #2]

// Check bboxBitmap bit for glyph g (MSB-first within byte)
    sub x16, x20, #280    // mov r8, [rbp - W2_S_BBOX_BM]
    ldr x4, [x16]
    mov w8, w21
    lsr w8, w8, #3
    ldrb w2, [x4, x8]
    mov w3, #7
    mov w8, w21
    and w8, w8, #0x7
    sub w3, w3, w8
    lsr w2, w2, w3
    and w2, w2, #0x1
    sub x16, x20, #376    // mov [rbp - W2_HAS_BBOX], edx
    str w2, [x16]

// Read nContours (signed i16 BE) from nContourStream
    ldr x4, [x20, #-200]    // mov r8, [rbp - W2_S_NCONTOUR]
    add x5, x4, #2
    ldr x15, [x20, #-208]    // cmp r9, [rbp - W2_E_NCONTOUR]
    cmp x5, x15
    b.hi woff2_load.fail
    ldrh w8, [x4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    str x5, [x20, #-200]    // mov [rbp - W2_S_NCONTOUR], r9
    sub x16, x20, #348    // mov [rbp - W2_NCONTOURS], eax
    str w8, [x16]

    cmp w8, #0
    b.eq woff2_load.glyph_empty
    b.mi woff2_load.glyph_composite

// ------------------------------------------------------------------------
// Simple Glyph (nContours > 0)
// ------------------------------------------------------------------------
    cmp w8, #4096    // cmp eax, WOFF2_MAX_CONTOURS
    b.hi woff2_load.fail

// Read nContours point counts via 255UInt16 from nPointsStream
    mov w23, #0    // c = 0
    mov w19, #0    // totalPoints = 0
woff2_load.npts_lp:
    sub x16, x20, #348    // cmp r14d, [rbp - W2_NCONTOURS]
    ldr w15, [x16]
    cmp w23, w15
    b.hs woff2_load.npts_done
    sub x0, x20, #216    // lea rdi, [rbp - W2_S_NPOINTS]
    ldr x1, [x20, #-224]    // mov rsi, [rbp - W2_E_NPOINTS]
    sub x2, x20, #328    // lea rdx, [rbp - W2_TMP_U32]
    call w2_read_255u16
    cmp x8, #0
    b.mi woff2_load.fail
    sub x16, x20, #328    // add ebx, [rbp - W2_TMP_U32]
    ldr w15, [x16]
    add w19, w19, w15
    cmp w19, #16384    // cmp ebx, WOFF2_MAX_POINTS
    b.hi woff2_load.fail
    sub w8, w19, #1
    add x16, x22, x23, lsl #1    // mov [r13 + W2S_ENDPTS + r14*2], ax
    add x16, x16, #8192
    strh w8, [x16, #0]
    add w23, w23, #1
    b woff2_load.npts_lp
woff2_load.npts_done:
    sub x16, x20, #352    // mov [rbp - W2_TOTAL_PTS], ebx
    str w19, [x16]

// Decode totalPoints triplet coordinates from flagStream + glyphStream
    mov w23, #0    // p = 0
    mov w9, #0    // cur_x = 0
    mov w10, #0    // cur_y = 0
    mov w14, #0x7fffffff    // mov dword [rbp - W2_BBOX_XMIN], 0x7FFFFFFF
    sub x16, x20, #360
    str w14, [x16]
    mov w14, #0x7fffffff    // mov dword [rbp - W2_BBOX_YMIN], 0x7FFFFFFF
    sub x16, x20, #364
    str w14, [x16]
    mov w14, #0x80000001    // mov dword [rbp - W2_BBOX_XMAX], -0x7FFFFFFF
    sub x16, x20, #368
    str w14, [x16]
    mov w14, #0x80000001    // mov dword [rbp - W2_BBOX_YMAX], -0x7FFFFFFF
    sub x16, x20, #372
    str w14, [x16]

woff2_load.pt_lp:
    cmp w23, w19
    b.hs woff2_load.pts_done

    ldr x4, [x20, #-232]    // mov r8, [rbp - W2_S_FLAG]
    ldr x15, [x20, #-240]    // cmp r8, [rbp - W2_E_FLAG]
    cmp x4, x15
    b.hs woff2_load.fail
    ldrb w8, [x4]
    add x4, x4, #1
    str x4, [x20, #-232]    // mov [rbp - W2_S_FLAG], r8

// onCurve = !(flag >> 7)
    mov w2, w8
    lsr w2, w2, #7
    eor w2, w2, #0x1
    add x16, x22, x23    // mov [r13 + W2S_ONCURVE + r14], dl
    add x16, x16, #16384
    strb w2, [x16, #0]

    and w8, w8, #0x7f    // flag 0..127
    ldr x4, [x20, #-248]    // mov r8, [rbp - W2_S_GLYPH]  ; in ptr
    ldr x5, [x20, #-256]    // mov r9, [rbp - W2_E_GLYPH]  ; in end

    cmp w8, #10
    b.lo woff2_load.trip_0_9
    cmp w8, #20
    b.lo woff2_load.trip_10_19
    cmp w8, #84
    b.lo woff2_load.trip_20_83
    cmp w8, #120
    b.lo woff2_load.trip_84_119
    cmp w8, #124
    b.lo woff2_load.trip_120_123

// flag 124..127: 4 bytes
    add x3, x4, #4
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    ldrb w3, [x4]
    lsl w3, w3, #8
    ldrb w2, [x4, #1]
    orr w3, w3, w2    // |dx|
    ldrb w0, [x4, #2]
    lsl w0, w0, #8
    ldrb w1, [x4, #3]
    orr w0, w0, w1    // |dy|
    b woff2_load.trip_apply_signs

woff2_load.trip_0_9:
// 1 byte: dx=0, |dy| = ((flag & 14) << 7) + b0
    add x3, x4, #1
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    mov w0, w8
    and w0, w0, #0xe
    lsl w0, w0, #7
    ldrb w1, [x4]
    add w0, w0, w1
    tst w8, #0x1
    b.ne woff2_load.t09_pos
    neg w0, w0
woff2_load.t09_pos:
    mov w3, #0    // dx = 0
    b woff2_load.trip_store

woff2_load.trip_10_19:
// 1 byte: |dx| = (((flag - 10) & 14) << 7) + b0, dy=0
    add x3, x4, #1
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    sub w3, w8, #10
    and w3, w3, #0xe
    lsl w3, w3, #7
    ldrb w2, [x4]
    add w3, w3, w2
    tst w8, #0x1
    b.ne woff2_load.t10_pos
    neg w3, w3
woff2_load.t10_pos:
    mov w0, #0    // dy = 0
    b woff2_load.trip_store

woff2_load.trip_20_83:
// 1 byte: b0 = flag - 20, b1 = in[0]
// |dx| = 1 + (b0 & 0x30) + (b1 >> 4)
// |dy| = 1 + ((b0 & 0x0C) << 2) + (b1 & 0x0F)
    add x3, x4, #1
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    sub w2, w8, #20    // b0
    ldrb w1, [x4]    // b1
    mov w3, w2
    and w3, w3, #0x30
    add w3, w3, #1
    mov w0, w1
    lsr w0, w0, #4
    add w3, w3, w0    // |dx|
    and w2, w2, #0xc
    lsl w2, w2, #2
    add w2, w2, #1
    and w1, w1, #0xf
    add w0, w2, w1    // |dy|
    b woff2_load.trip_apply_signs

woff2_load.trip_84_119:
// 2 bytes: b0 = flag - 84
// |dx| = 1 + ((b0 / 12) << 8) + in[0]
// |dy| = 1 + (((b0 % 12) >> 2) << 8) + in[1]
    add x3, x4, #2
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    str x8, [x28, #-8]!
    sub w8, w8, #84    // b0 (0..35)
    mov w2, #0
    mov w3, #12
    mov w15, w3    // eax = b0 / 12 (0..2), edx = b0 % 12 (0..11)
    udiv w12, w8, w15
    msub w2, w12, w15, w8
    mov w8, w12
    lsl w8, w8, #8
    add w8, w8, #1
    ldrb w3, [x4]
    add w3, w3, w8    // |dx|
    lsr w2, w2, #2
    lsl w2, w2, #8
    add w2, w2, #1
    ldrb w0, [x4, #1]
    add w0, w0, w2    // |dy|
    ldr x8, [x28], #8
    b woff2_load.trip_apply_signs

woff2_load.trip_120_123:
// 3 bytes: b2 = in[1]
// |dx| = (in[0] << 4) + (b2 >> 4)
// |dy| = ((b2 & 0x0F) << 8) + in[2]
    add x3, x4, #3
    cmp x3, x5
    b.hi woff2_load.fail
    str x3, [x20, #-248]    // mov [rbp - W2_S_GLYPH], rcx
    ldrb w3, [x4]
    lsl w3, w3, #4
    ldrb w2, [x4, #1]    // b2
    mov w1, w2
    lsr w1, w1, #4
    add w3, w3, w1    // |dx|
    and w2, w2, #0xf
    lsl w2, w2, #8
    ldrb w0, [x4, #2]
    add w0, w0, w2    // |dy|

woff2_load.trip_apply_signs:
// dx sign = (flag & 1), dy sign = ((flag >> 1) & 1)
    tst w8, #0x1
    b.ne woff2_load.sgn_y
    neg w3, w3
woff2_load.sgn_y:
    tst w8, #0x2
    b.ne woff2_load.trip_store
    neg w0, w0

woff2_load.trip_store:
    add x16, x22, x23, lsl #2    // mov [r13 + W2S_DX + r14*4], ecx
    add x16, x16, #32768
    str w3, [x16, #0]
    add x16, x22, x23, lsl #2    // mov [r13 + W2S_DY + r14*4], edi
    add x16, x16, #98304
    str w0, [x16, #0]
    add w9, w9, w3    // cur_x += dx
    add w10, w10, w0    // cur_y += dy

// Track bounding box
    sub x16, x20, #360    // cmp r10d, [rbp - W2_BBOX_XMIN]
    ldr w15, [x16]
    cmp w9, w15
    b.ge woff2_load.chk_xmax
    sub x16, x20, #360    // mov [rbp - W2_BBOX_XMIN], r10d
    str w9, [x16]
woff2_load.chk_xmax:
    sub x16, x20, #368    // cmp r10d, [rbp - W2_BBOX_XMAX]
    ldr w15, [x16]
    cmp w9, w15
    b.le woff2_load.chk_ymin
    sub x16, x20, #368    // mov [rbp - W2_BBOX_XMAX], r10d
    str w9, [x16]
woff2_load.chk_ymin:
    sub x16, x20, #364    // cmp r11d, [rbp - W2_BBOX_YMIN]
    ldr w15, [x16]
    cmp w10, w15
    b.ge woff2_load.chk_ymax
    sub x16, x20, #364    // mov [rbp - W2_BBOX_YMIN], r11d
    str w10, [x16]
woff2_load.chk_ymax:
    sub x16, x20, #372    // cmp r11d, [rbp - W2_BBOX_YMAX]
    ldr w15, [x16]
    cmp w10, w15
    b.le woff2_load.pt_next
    sub x16, x20, #372    // mov [rbp - W2_BBOX_YMAX], r11d
    str w10, [x16]
woff2_load.pt_next:
    add w23, w23, #1
    b woff2_load.pt_lp

woff2_load.pts_done:
    cbnz w19, woff2_load.read_simple_ins
    sub x16, x20, #360    // mov dword [rbp - W2_BBOX_XMIN], 0
    str wzr, [x16]
    sub x16, x20, #364    // mov dword [rbp - W2_BBOX_YMIN], 0
    str wzr, [x16]
    sub x16, x20, #368    // mov dword [rbp - W2_BBOX_XMAX], 0
    str wzr, [x16]
    sub x16, x20, #372    // mov dword [rbp - W2_BBOX_YMAX], 0
    str wzr, [x16]

woff2_load.read_simple_ins:
// Read instructionLength via 255UInt16 from glyphStream
    sub x0, x20, #248    // lea rdi, [rbp - W2_S_GLYPH]
    ldr x1, [x20, #-256]    // mov rsi, [rbp - W2_E_GLYPH]
    sub x2, x20, #356    // lea rdx, [rbp - W2_INSTR_LEN]
    call w2_read_255u16
    cmp x8, #0
    b.mi woff2_load.fail

// Validate instruction bytes available in instructionStream
    sub x16, x20, #304    // mov r8, [rbp - W2_S_INSTR]
    ldr x4, [x16]
    sub x16, x20, #356    // mov ecx, [rbp - W2_INSTR_LEN]
    ldr w3, [x16]
    add x5, x4, x3
    sub x16, x20, #312    // cmp r9, [rbp - W2_E_INSTR]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail

// If explicit bbox bit set, override computed bbox from bboxStream
    // cmp dword [rbp - W2_HAS_BBOX], 0
    sub x16, x20, #376
    ldr w14, [x16]
    cbz w14, woff2_load.emit_simple_glyph
    sub x16, x20, #288    // mov r8, [rbp - W2_S_BBOX]
    ldr x4, [x16]
    add x5, x4, #8
    sub x16, x20, #296    // cmp r9, [rbp - W2_E_BBOX]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail
    ldrh w8, [x4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    sub x16, x20, #360    // mov [rbp - W2_BBOX_XMIN], eax
    str w8, [x16]
    ldrh w8, [x4, #2]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    sub x16, x20, #364    // mov [rbp - W2_BBOX_YMIN], eax
    str w8, [x16]
    ldrh w8, [x4, #4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    sub x16, x20, #368    // mov [rbp - W2_BBOX_XMAX], eax
    str w8, [x16]
    ldrh w8, [x4, #6]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    sxth w8, w8
    sub x16, x20, #372    // mov [rbp - W2_BBOX_YMAX], eax
    str w8, [x16]
    sub x16, x20, #288    // mov [rbp - W2_S_BBOX], r9
    str x5, [x16]

woff2_load.emit_simple_glyph:
// Record xMin for potential hmtx reconstruction
    ldr x4, [x20, #-192]    // mov r8, [rbp - W2_XMIN_ARR]
    sub x16, x20, #360    // mov eax, [rbp - W2_BBOX_XMIN]
    ldr w8, [x16]
    strh w8, [x4, x21, lsl #1]

// Worst-case simple glyph byte size: 12 + nContours*2 + instrLen + totalPoints*5 + 4
    sub x16, x20, #348    // mov eax, [rbp - W2_NCONTOURS]
    ldr w8, [x16]
    lsl w8, w8, #1
    add w8, w8, #16
    sub x16, x20, #356    // add eax, [rbp - W2_INSTR_LEN]
    ldr w15, [x16]
    add w8, w8, w15
    mov w13, #5
    mul w3, w19, w13
    add w8, w8, w3
    ldr x4, [x20, #-104]    // mov r8, [rbp - W2_SFNT_POS]
    add x5, x4, x8
    ldr x15, [x20, #-96]    // cmp r9, [rbp - W2_SFNT_CAP]
    cmp x5, x15
    b.hi woff2_load.fail

    add x0, x24, x4    // write cursor inside sfnt_buf

// 10-byte glyph header (BE)
    sub x16, x20, #348    // mov eax, [rbp - W2_NCONTOURS]
    ldr w8, [x16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    sub x16, x20, #360    // mov eax, [rbp - W2_BBOX_XMIN]
    ldr w8, [x16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0, #2]
    sub x16, x20, #364    // mov eax, [rbp - W2_BBOX_YMIN]
    ldr w8, [x16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0, #4]
    sub x16, x20, #368    // mov eax, [rbp - W2_BBOX_XMAX]
    ldr w8, [x16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0, #6]
    sub x16, x20, #372    // mov eax, [rbp - W2_BBOX_YMAX]
    ldr w8, [x16]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0, #8]
    add x0, x0, #10

// endPtsOfContours (BE u16)
    mov w3, #0
    sub x16, x20, #348    // mov edx, [rbp - W2_NCONTOURS]
    ldr w2, [x16]
woff2_load.ep_lp:
    cmp w3, w2
    b.hs woff2_load.ep_done
    add x16, x22, x3, lsl #1    // movzx eax, word [r13 + W2S_ENDPTS + rcx*2]
    add x16, x16, #8192
    ldrh w8, [x16, #0]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    add x0, x0, #2
    add w3, w3, #1
    b woff2_load.ep_lp
woff2_load.ep_done:

// instructionLength (BE u16) + instruction bytes
    sub x16, x20, #356    // mov ecx, [rbp - W2_INSTR_LEN]
    ldr w3, [x16]
    mov w8, w3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    add x0, x0, #2
    cbz w3, woff2_load.emit_flags
    str x0, [x28, #-8]!
    sub x16, x20, #304    // mov rsi, [rbp - W2_S_INSTR]
    ldr x1, [x16]
    mov w2, w3
    call mem_copy
    ldr x0, [x28], #8
    sub x16, x20, #356    // mov ecx, [rbp - W2_INSTR_LEN]
    ldr w3, [x16]
    add x0, x0, x3
    sub x16, x20, #304    // add [rbp - W2_S_INSTR], rcx
    ldr x14, [x16]
    add x14, x14, x3
    str x14, [x16]

woff2_load.emit_flags:
// Emit 1 TrueType flag byte per point (no RLE needed, 100% valid SFNT)
    mov w3, #0
woff2_load.fl_lp:
    cmp w3, w19
    b.hs woff2_load.emit_x
    add x16, x22, x3    // movzx eax, byte [r13 + W2S_ONCURVE + rcx]
    add x16, x16, #16384
    ldrb w8, [x16, #0]
// X encoding
    add x16, x22, x3, lsl #2    // mov edx, [r13 + W2S_DX + rcx*4]
    add x16, x16, #32768
    ldr w2, [x16, #0]
    cbz w2, woff2_load.fl_x0
    cmn w2, #255
    b.lt woff2_load.fl_y
    cmp w2, #255
    b.gt woff2_load.fl_y
    orr w8, w8, #0x2    // X_SHORT_VECTOR
    cmp w2, #0
    b.mi woff2_load.fl_y
    orr w8, w8, #0x10    // POSITIVE_X
    b woff2_load.fl_y
woff2_load.fl_x0:
    orr w8, w8, #0x10    // SAME_X (dx == 0)
woff2_load.fl_y:
    add x16, x22, x3, lsl #2    // mov edx, [r13 + W2S_DY + rcx*4]
    add x16, x16, #98304
    ldr w2, [x16, #0]
    cbz w2, woff2_load.fl_y0
    cmn w2, #255
    b.lt woff2_load.fl_st
    cmp w2, #255
    b.gt woff2_load.fl_st
    orr w8, w8, #0x4    // Y_SHORT_VECTOR
    cmp w2, #0
    b.mi woff2_load.fl_st
    orr w8, w8, #0x20    // POSITIVE_Y
    b woff2_load.fl_st
woff2_load.fl_y0:
    orr w8, w8, #0x20    // SAME_Y (dy == 0)
woff2_load.fl_st:
    strb w8, [x0]
    add x0, x0, #1
    add w3, w3, #1
    b woff2_load.fl_lp

woff2_load.emit_x:
    mov w3, #0
woff2_load.ex_lp:
    cmp w3, w19
    b.hs woff2_load.emit_y
    add x16, x22, x3, lsl #2    // mov eax, [r13 + W2S_DX + rcx*4]
    add x16, x16, #32768
    ldr w8, [x16, #0]
    cbz w8, woff2_load.ex_next
    cmn w8, #255
    b.lt woff2_load.ex_w
    cmp w8, #255
    b.gt woff2_load.ex_w
    cmp w8, #0
    b.pl woff2_load.ex_b
    neg w8, w8
woff2_load.ex_b:
    strb w8, [x0]
    add x0, x0, #1
    b woff2_load.ex_next
woff2_load.ex_w:
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    add x0, x0, #2
woff2_load.ex_next:
    add w3, w3, #1
    b woff2_load.ex_lp

woff2_load.emit_y:
    mov w3, #0
woff2_load.ey_lp:
    cmp w3, w19
    b.hs woff2_load.finish_glyph
    add x16, x22, x3, lsl #2    // mov eax, [r13 + W2S_DY + rcx*4]
    add x16, x16, #98304
    ldr w8, [x16, #0]
    cbz w8, woff2_load.ey_next
    cmn w8, #255
    b.lt woff2_load.ey_w
    cmp w8, #255
    b.gt woff2_load.ey_w
    cmp w8, #0
    b.pl woff2_load.ey_b
    neg w8, w8
woff2_load.ey_b:
    strb w8, [x0]
    add x0, x0, #1
    b woff2_load.ey_next
woff2_load.ey_w:
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    add x0, x0, #2
woff2_load.ey_next:
    add w3, w3, #1
    b woff2_load.ey_lp

woff2_load.finish_glyph:
// Pad glyph to 4-byte boundary & update W2_SFNT_POS
    sub x0, x0, x24
    mov x8, x0
    add x8, x8, #3
    and x8, x8, #0xfffffffffffffffc
woff2_load.gpad_lp:
    cmp x0, x8
    b.hs woff2_load.gpad_done
    strb wzr, [x24, x0]
    add x0, x0, #1
    b woff2_load.gpad_lp
woff2_load.gpad_done:
    str x8, [x20, #-104]    // mov [rbp - W2_SFNT_POS], rax
    sub x16, x20, #344    // inc dword [rbp - W2_GLYPH_IDX]
    ldr w14, [x16]
    add w14, w14, #1
    str w14, [x16]
    b woff2_load.glyph_lp

// ------------------------------------------------------------------------
// Empty Glyph (nContours == 0)
// ------------------------------------------------------------------------
woff2_load.glyph_empty:
    // cmp dword [rbp - W2_HAS_BBOX], 0
    sub x16, x20, #376
    ldr w14, [x16]
    cbnz w14, woff2_load.fail
    ldr x4, [x20, #-192]    // mov r8, [rbp - W2_XMIN_ARR]
    strh wzr, [x4, x21, lsl #1]
    sub x16, x20, #344    // inc dword [rbp - W2_GLYPH_IDX]
    ldr w14, [x16]
    add w14, w14, #1
    str w14, [x16]
    b woff2_load.glyph_lp

// ------------------------------------------------------------------------
// Composite Glyph (nContours == -1)
// ------------------------------------------------------------------------
woff2_load.glyph_composite:
    cmn w8, #1
    b.ne woff2_load.fail
    sub x16, x20, #376    // cmp dword [rbp - W2_HAS_BBOX], 1
    ldr w14, [x16]
    cmp w14, #1
    b.ne woff2_load.fail

// Read explicit 8-byte bbox from bboxStream
    sub x16, x20, #288    // mov r8, [rbp - W2_S_BBOX]
    ldr x4, [x16]
    add x5, x4, #8
    sub x16, x20, #296    // cmp r9, [rbp - W2_E_BBOX]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail
    sub x16, x20, #288    // mov [rbp - W2_S_BBOX], r9
    str x5, [x16]

// Record xMin for hmtx
    ldrh w8, [x4]
    rev16 w14, w8
    bfi x8, x14, #0, #16
    ldr x9, [x20, #-192]    // mov r10, [rbp - W2_XMIN_ARR]
    strh w8, [x9, x21, lsl #1]

// Check room for 10-byte header
    ldr x9, [x20, #-104]    // mov r10, [rbp - W2_SFNT_POS]
    add x8, x9, #16
    ldr x15, [x20, #-96]    // cmp rax, [rbp - W2_SFNT_CAP]
    cmp x8, x15
    b.hi woff2_load.fail
    add x0, x24, x9
    mov w14, #65535    // nContours = -1 (BE)
    strh w14, [x0]
    ldr x8, [x4]    // copy 8-byte BE bbox directly!
    str x8, [x0, #2]
    add x0, x0, #10

    sub x16, x20, #380    // mov dword [rbp - W2_COMP_HAS_INS], 0
    str wzr, [x16]

woff2_load.comp_lp:
    sub x16, x20, #264    // mov r8, [rbp - W2_S_COMP]
    ldr x4, [x16]
    add x5, x4, #4
    sub x16, x20, #272    // cmp r9, [rbp - W2_E_COMP]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail
    ldrh w8, [x4]
    rev16 w14, w8    // component flags (host)
    bfi x8, x14, #0, #16

// Track WE_HAVE_INSTRUCTIONS (0x0100)
    tst w8, #0x100
    b.eq woff2_load.comp_sz
    mov w14, #1    // mov dword [rbp - W2_COMP_HAS_INS], 1
    sub x16, x20, #380
    str w14, [x16]

woff2_load.comp_sz:
// Compute total component bytes: 4 (flags+gid) + args (2 or 4) + xform (0/2/4/8)
    mov w3, #6    // 4 + 2 (byte args)
    tst w8, #0x1    // ARG_1_AND_2_ARE_WORDS
    b.eq woff2_load.comp_xf
    add w3, w3, #2    // 4 + 4
woff2_load.comp_xf:
    tst w8, #0x8    // WE_HAVE_A_SCALE
    b.eq woff2_load.comp_xf2
    add w3, w3, #2
    b woff2_load.comp_copy
woff2_load.comp_xf2:
    tst w8, #0x40    // WE_HAVE_AN_X_AND_Y_SCALE
    b.eq woff2_load.comp_xf3
    add w3, w3, #4
    b woff2_load.comp_copy
woff2_load.comp_xf3:
    tst w8, #0x80    // WE_HAVE_A_TWO_BY_TWO
    b.eq woff2_load.comp_copy
    add w3, w3, #8

woff2_load.comp_copy:
    add x5, x4, x3
    sub x16, x20, #272    // cmp r9, [rbp - W2_E_COMP]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail
    mov x9, x0
    sub x9, x9, x24
    add x9, x9, x3
    add x9, x9, #4
    ldr x15, [x20, #-96]    // cmp r10, [rbp - W2_SFNT_CAP]
    cmp x9, x15
    b.hi woff2_load.fail

    stp x3, x8, [x28, #-16]!
    str x0, [x28, #-8]!
    mov x1, x4
    mov w2, w3
    call mem_copy
    ldp x0, x3, [x28], #16
    ldr x8, [x28], #8
    add x0, x0, x3
    sub x16, x20, #264    // add [rbp - W2_S_COMP], rcx
    ldr x14, [x16]
    add x14, x14, x3
    str x14, [x16]

    tst w8, #0x20    // MORE_COMPONENTS
    b.ne woff2_load.comp_lp

// Optional composite instructions
    // cmp dword [rbp - W2_COMP_HAS_INS], 0
    sub x16, x20, #380
    ldr w14, [x16]
    cbz w14, woff2_load.finish_glyph

    str x0, [x28, #-8]!
    sub x0, x20, #248    // lea rdi, [rbp - W2_S_GLYPH]
    ldr x1, [x20, #-256]    // mov rsi, [rbp - W2_E_GLYPH]
    sub x2, x20, #356    // lea rdx, [rbp - W2_INSTR_LEN]
    call w2_read_255u16
    ldr x0, [x28], #8
    cmp x8, #0
    b.mi woff2_load.fail

    sub x16, x20, #356    // mov ecx, [rbp - W2_INSTR_LEN]
    ldr w3, [x16]
    sub x16, x20, #304    // mov r8, [rbp - W2_S_INSTR]
    ldr x4, [x16]
    add x5, x4, x3
    sub x16, x20, #312    // cmp r9, [rbp - W2_E_INSTR]
    ldr x15, [x16]
    cmp x5, x15
    b.hi woff2_load.fail

    mov x9, x0
    sub x9, x9, x24
    add x8, x9, x3
    add x8, x8, #8
    ldr x15, [x20, #-96]    // cmp rax, [rbp - W2_SFNT_CAP]
    cmp x8, x15
    b.hi woff2_load.fail

    mov w8, w3
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0]
    add x0, x0, #2
    cbz w3, woff2_load.finish_glyph
    stp x3, x0, [x28, #-16]!
    mov x1, x4
    mov w2, w3
    call mem_copy
    ldp x3, x0, [x28], #16
    add x0, x0, x3
    sub x16, x20, #304    // add [rbp - W2_S_INSTR], rcx
    ldr x14, [x16]
    add x14, x14, x3
    str x14, [x16]
    b woff2_load.finish_glyph

woff2_load.glyf_done:
// Finalize glyf table offset & length + final loca sentinel entry
    ldr x8, [x20, #-104]    // mov rax, [rbp - W2_SFNT_POS]
    sub x16, x20, #336    // mov r8, [rbp - W2_GLYF_START]
    ldr x4, [x16]
    sub x8, x8, x4    // actual reconstructed glyf length
    ldr x5, [x20, #-184]    // mov r9, [rbp - W2_LOCA_ARR]
    ldr w3, [x20, #-164]    // mov ecx, [rbp - W2_NUM_GLYPHS]
    str w8, [x5, x3, lsl #2]

    ldr w2, [x20, #-140]    // mov edx, [rbp - W2_GLYF_IDX]
    lsl w2, w2, #5
    add x16, x22, x2    // mov [r13 + rdx + W2D_SFNT_OFF], r8d
    str w4, [x16, #24]
    add x16, x22, x2    // mov [r13 + rdx + W2D_SFNT_LEN], eax
    str w8, [x16, #28]

// If indexFormat==0 but reconstructed glyf > 131070 bytes, upgrade loca to 32-bit
// and patch head.indexToLocFormat (offset +50) to 1!
    // cmp dword [rbp - W2_INDEX_FMT], 0
    ldr w14, [x20, #-168]
    cbnz w14, woff2_load.emit_loca
    mov w13, #0x1fffe
    cmp w8, w13
    b.ls woff2_load.emit_loca
    mov w14, #1    // mov dword [rbp - W2_INDEX_FMT], 1
    str w14, [x20, #-168]
    ldr w2, [x20, #-152]    // mov edx, [rbp - W2_HEAD_IDX]
    cmp w2, #0
    b.mi woff2_load.emit_loca
    lsl w2, w2, #5
    add x16, x22, x2    // mov r8d, [r13 + rdx + W2D_SFNT_OFF]
    ldr w4, [x16, #24]
    mov w14, #256    // big-endian 1
    add x16, x24, x4
    strh w14, [x16, #50]

woff2_load.emit_loca:
    ldr w2, [x20, #-144]    // mov edx, [rbp - W2_LOCA_IDX]
    cmp w2, #0
    b.mi woff2_load.reconstruct_hmtx
    lsl w2, w2, #5
    add x19, x22, x2

    ldr x4, [x20, #-104]    // mov r8, [rbp - W2_SFNT_POS]
    str w4, [x19, #24]    // mov [rbx + W2D_SFNT_OFF], r8d
    ldr w3, [x20, #-164]    // mov ecx, [rbp - W2_NUM_GLYPHS]
    add w3, w3, #1    // numGlyphs + 1 entries

    // cmp dword [rbp - W2_INDEX_FMT], 0
    ldr w14, [x20, #-168]
    cbnz w14, woff2_load.loca_long

// Short loca: (numGlyphs + 1) * 2 bytes (offset >> 1, BE u16)
    mov w8, w3
    lsl w8, w8, #1
    str w8, [x19, #28]    // mov [rbx + W2D_SFNT_LEN], eax
    add x5, x4, x8
    add x5, x5, #4
    ldr x15, [x20, #-96]    // cmp r9, [rbp - W2_SFNT_CAP]
    cmp x5, x15
    b.hi woff2_load.fail
    add x0, x24, x4
    ldr x1, [x20, #-184]    // mov rsi, [rbp - W2_LOCA_ARR]
    mov w2, #0
woff2_load.ls_lp:
    cmp w2, w3
    b.hs woff2_load.loca_pad
    ldr w8, [x1, x2, lsl #2]
    lsr w8, w8, #1
    rev16 w14, w8
    bfi x8, x14, #0, #16
    strh w8, [x0, x2, lsl #1]
    add w2, w2, #1
    b woff2_load.ls_lp

woff2_load.loca_long:
// Long loca: (numGlyphs + 1) * 4 bytes (offset, BE u32)
    mov w8, w3
    lsl w8, w8, #2
    str w8, [x19, #28]    // mov [rbx + W2D_SFNT_LEN], eax
    add x5, x4, x8
    add x5, x5, #4
    ldr x15, [x20, #-96]    // cmp r9, [rbp - W2_SFNT_CAP]
    cmp x5, x15
    b.hi woff2_load.fail
    add x0, x24, x4
    ldr x1, [x20, #-184]    // mov rsi, [rbp - W2_LOCA_ARR]
    mov w2, #0
woff2_load.ll_lp:
    cmp w2, w3
    b.hs woff2_load.loca_pad
    ldr w8, [x1, x2, lsl #2]
    rev w8, w8
    str w8, [x0, x2, lsl #2]
    add w2, w2, #1
    b woff2_load.ll_lp

woff2_load.loca_pad:
    mov x8, x4
    ldr w15, [x19, #28]    // add eax, [rbx + W2D_SFNT_LEN]
    add w8, w8, w15
    add x8, x8, #3
    and x8, x8, #0xfffffffffffffffc
    str x8, [x20, #-104]    // mov [rbp - W2_SFNT_POS], rax

// ========================================================================
// 6. Reconstruct Optional Transformed 'hmtx' Table (W3C WOFF2 Section 5.4)
// ========================================================================
woff2_load.reconstruct_hmtx:
    ldr w8, [x20, #-148]    // mov eax, [rbp - W2_HMTX_IDX]
    cmp w8, #0
    b.mi woff2_load.write_sfnt_dir
    lsl w8, w8, #5
    add x19, x22, x8
    ldr w14, [x19, #4]    // test dword [rbx + W2D_FLAGS], 0x100
    tst w14, #0x100
    b.eq woff2_load.write_sfnt_dir    // hmtx was untransformed

    ldr x4, [x20, #-64]    // mov r8, [rbp - W2_DECOMP_PTR]
    ldr x15, [x19, #16]    // add r8, [rbx + W2D_SRC_OFF]
    add x4, x4, x15
    ldr w5, [x19, #12]    // mov r9d, [rbx + W2D_XFORM_LEN]
    cmp w5, #1
    b.lo woff2_load.fail
    add x9, x4, x5    // hmtx xform end

    ldrb w10, [x4]    // flags: bit0=omit prop LSBs, bit1=omit mono LSBs
    add x4, x4, #1
    ldr w3, [x20, #-172]    // mov ecx, [rbp - W2_NUM_HMETRICS]
    ldr w2, [x20, #-164]    // mov edx, [rbp - W2_NUM_GLYPHS]
    cmp w3, w2
    b.hi woff2_load.fail

// Output size = numHMetrics * 4 + (numGlyphs - numHMetrics) * 2
    mov w8, w2
    sub w8, w8, w3
    lsl w8, w8, #1
    mov w1, w3
    lsl w1, w1, #2
    add w8, w8, w1    // total hmtx bytes
    ldr x21, [x20, #-104]    // mov r12, [rbp - W2_SFNT_POS]
    add x23, x21, x8
    add x23, x23, #4
    ldr x15, [x20, #-96]    // cmp r14, [rbp - W2_SFNT_CAP]
    cmp x23, x15
    b.hi woff2_load.fail

    str w21, [x19, #24]    // mov [rbx + W2D_SFNT_OFF], r12d
    str w8, [x19, #28]    // mov [rbx + W2D_SFNT_LEN], eax

// Advance widths pointer = r8 (numHMetrics * 2 bytes)
    mov x23, x4    // adv_ptr
    add x4, x4, x3, lsl #1
    cmp x4, x9
    b.hi woff2_load.fail

// Write proportional longHorMetric[0..numHMetrics-1]: (advWidth, lsb)
    add x0, x24, x21
    mov w1, #0    // g = 0
woff2_load.hm_prop_lp:
    cmp w1, w3
    b.hs woff2_load.hm_mono
    ldrh w8, [x23, x1, lsl #1]    // advWidth (already BE)
    strh w8, [x0]
    tst w10, #0x1
    b.ne woff2_load.hm_prop_xmin
    add x8, x4, #2
    cmp x8, x9
    b.hi woff2_load.fail
    ldrh w8, [x4]    // lsb (already BE)
    add x4, x4, #2
    b woff2_load.hm_prop_st
woff2_load.hm_prop_xmin:
    ldr x8, [x20, #-192]    // mov rax, [rbp - W2_XMIN_ARR]
    ldrh w8, [x8, x1, lsl #1]
    rev16 w14, w8    // host -> BE
    bfi x8, x14, #0, #16
woff2_load.hm_prop_st:
    strh w8, [x0, #2]
    add x0, x0, #4
    add w1, w1, #1
    b woff2_load.hm_prop_lp

woff2_load.hm_mono:
// Write trailing leftSideBearing[numHMetrics..numGlyphs-1]
woff2_load.hm_mono_lp:
    cmp w1, w2
    b.hs woff2_load.hm_done
    tst w10, #0x2
    b.ne woff2_load.hm_mono_xmin
    add x8, x4, #2
    cmp x8, x9
    b.hi woff2_load.fail
    ldrh w8, [x4]
    add x4, x4, #2
    b woff2_load.hm_mono_st
woff2_load.hm_mono_xmin:
    ldr x8, [x20, #-192]    // mov rax, [rbp - W2_XMIN_ARR]
    ldrh w8, [x8, x1, lsl #1]
    rev16 w14, w8
    bfi x8, x14, #0, #16
woff2_load.hm_mono_st:
    strh w8, [x0]
    add x0, x0, #2
    add w1, w1, #1
    b woff2_load.hm_mono_lp

woff2_load.hm_done:
    mov x8, x21
    ldr w15, [x19, #28]    // add eax, [rbx + W2D_SFNT_LEN]
    add w8, w8, w15
    add x8, x8, #3
    and x8, x8, #0xfffffffffffffffc
    str x8, [x20, #-104]    // mov [rbp - W2_SFNT_POS], rax

// ========================================================================
// 7. Populate SFNT Table Directory & Load via ttf_load_memory
// ========================================================================
woff2_load.write_sfnt_dir:
    mov w3, #0
    ldr w2, [x20, #-124]    // mov edx, [rbp - W2_NUM_TABLES]
woff2_load.sdir_lp:
    cmp w3, w2
    b.hs woff2_load.load_ttf
    mov x8, x3
    lsl x8, x8, #5
    add x4, x22, x8    // W2D entry
    mov x8, x3
    lsl x8, x8, #4
    add x5, x24, x8    // 16-byte SFNT table record
    add x5, x5, #12
    ldr w8, [x4]    // mov eax, [r8 + W2D_TAG]
    str w8, [x5]
    str wzr, [x5, #4]    // checkSum
    ldr w8, [x4, #24]    // mov eax, [r8 + W2D_SFNT_OFF]
    rev w8, w8
    str w8, [x5, #8]
    ldr w8, [x4, #28]    // mov eax, [r8 + W2D_SFNT_LEN]
    rev w8, w8
    str w8, [x5, #12]
    add w3, w3, #1
    b woff2_load.sdir_lp

woff2_load.load_ttf:
// Free Brotli decompressed stream and scratch buffer before loading TTF
    ldr x0, [x20, #-64]    // mov rdi, [rbp - W2_DECOMP_PTR]
    ldr x1, [x20, #-80]    // mov rsi, [rbp - W2_DECOMP_CAP]
    call mem_free_pages
    str xzr, [x20, #-64]    // mov qword [rbp - W2_DECOMP_PTR], 0

    ldr x0, [x20, #-112]    // mov rdi, [rbp - W2_SCRATCH]
    ldr x1, [x20, #-120]    // mov rsi, [rbp - W2_SCRATCH_CAP]
    call mem_free_pages
    str xzr, [x20, #-112]    // mov qword [rbp - W2_SCRATCH], 0

    mov x0, x24
    ldr x1, [x20, #-104]    // mov rsi, [rbp - W2_SFNT_POS]
    call ttf_load_memory
    cbz x8, woff2_load.fail

// Persist rebuilt SFNT buffer (free any previously loaded WOFF2 buffer)
    adrp x16, g_woff2_active_buf
    ldr x0, [x16, :lo12:g_woff2_active_buf]
    adrp x16, g_woff2_active_cap
    ldr x1, [x16, :lo12:g_woff2_active_cap]
    ldr x8, [x20, #-88]    // mov rax, [rbp - W2_SFNT_PTR]
    ldr x3, [x20, #-96]    // mov rcx, [rbp - W2_SFNT_CAP]
    adrp x16, g_woff2_active_buf
    str x8, [x16, :lo12:g_woff2_active_buf]
    adrp x16, g_woff2_active_cap
    str x3, [x16, :lo12:g_woff2_active_cap]
    cbz x0, woff2_load.ret_ok
    call mem_free_pages
woff2_load.ret_ok:
    mov w8, #1
    b woff2_load.epilogue

woff2_load.fail:
    ldr x0, [x20, #-64]    // mov rdi, [rbp - W2_DECOMP_PTR]
    ldr x1, [x20, #-80]    // mov rsi, [rbp - W2_DECOMP_CAP]
    cbz x0, woff2_load.f_scr
    call mem_free_pages
woff2_load.f_scr:
    ldr x0, [x20, #-112]    // mov rdi, [rbp - W2_SCRATCH]
    ldr x1, [x20, #-120]    // mov rsi, [rbp - W2_SCRATCH_CAP]
    cbz x0, woff2_load.f_sfnt
    call mem_free_pages
woff2_load.f_sfnt:
    ldr x0, [x20, #-88]    // mov rdi, [rbp - W2_SFNT_PTR]
    ldr x1, [x20, #-96]    // mov rsi, [rbp - W2_SFNT_CAP]
    cbz x0, woff2_load.ret_err
    call mem_free_pages
woff2_load.ret_err:
    mov w8, #0
woff2_load.epilogue:
    sub x28, x20, #40
    ldp x24, x23, [x28], #16
    ldp x22, x21, [x28], #16
    ldp x19, x20, [x28], #16
    return

